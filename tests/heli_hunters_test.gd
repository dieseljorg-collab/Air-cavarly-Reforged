extends SceneTree
## Snipers and RPG teams hunting helicopters: godot --headless --path . --script res://tests/heli_hunters_test.gd
## Every insurgent position gets a sniper (on a village roof, or on a ridge above an outpost)
## and an RPG team (gunner + loader), not counted as its defenders. An aircraft that hangs about
## "settles": the snipers' shots bunch up on the pilot's seat, RPG teams within 900 m run to
## get within rocket range of it, and the crew hear about it. One that keeps moving is left alone.

const DT := 1.0 / 30.0

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var air: AirDefense = world.get_node("AirDefense")
	for n in [heli, battle, air, air.rounds, world.get_node("FobService"), world.get_node("RadioCalls")]:
		n.set_process(false)
		n.set_physics_process(false)
	var said: Array[String] = []
	battle.said.connect(func(t: String) -> void: said.append(t))

	# --- who is where -------------------------------------------------------------------
	var qalat := _site(battle, "Qalat")
	var hill := _site(battle, "Hill 412")
	var q_sniper := _hunter(battle, "Qalat sniper")
	var h_sniper := _hunter(battle, "Hill 412 sniper")
	var q_rpg := _hunter(battle, "Qalat RPG team")
	var q_loader := _hunter(battle, "Qalat RPG loader")
	_check("every awake position has a sniper and an RPG team (%d teams)" % battle.hunters.teams.size(),
		q_sniper != null and h_sniper != null and q_rpg != null and q_loader != null)
	if q_sniper == null or h_sniper == null or q_rpg == null:
		_finish(world)
		return
	var q_ground := CombatMath.ground_y(q_sniper.pos.x, q_sniper.pos.z)
	_check("the Qalat sniper is up on a roof (%.1f m above the ground)" % (q_sniper.pos.y - q_ground),
		q_sniper.pos.y - q_ground > 2.0 and q_sniper.perch and q_sniper.pos.distance_to(battle.site_position(qalat)) < 110.0)
	var hp := battle.site_position(hill)
	_check("the Hill 412 sniper is on a ridge above it (%.0f m higher, %.0f m out)" % [h_sniper.pos.y - hp.y,
		Vector2(h_sniper.pos.x - hp.x, h_sniper.pos.z - hp.z).length()], h_sniper.pos.y - hp.y > 6.0 and h_sniper.perch)
	_check("the RPG gunner has his loader", q_rpg.buddy == q_loader and q_loader.buddy == q_rpg and q_rpg.role == "rpg")
	_check("hunters are not the position's defenders", battle._site_of[q_sniper.id] == -3 and battle._site_of[q_rpg.id] == -3)
	_check("they shoot better than the insurgent riflemen (sniper skill %.2f)" % q_sniper.aim_skill(), q_sniper.aim_skill() > 1.2)

	# --- settle -----------------------------------------------------------------------------
	var hh := HeliHunters.new()
	for i in int(5.0 / DT):
		hh.track(1, Vector3(3, 0, 0), false, DT)
	_check("5 s hovering: half settled (%.2f)" % hh.settle(1), absf(hh.settle(1) - 0.5) < 0.05)
	for i in int(5.0 / DT):
		hh.track(1, Vector3(3, 0, 0), false, DT)
	_check("10 s: fully settled", hh.settle(1) > 0.99)
	for i in int(3.0 / DT):
		hh.track(1, Vector3(40, 0, 0), false, DT)
	_check("3 s at 40 m/s drains it fast (%.2f)" % hh.settle(1), hh.settle(1) < 0.45)

	# --- the sniper's aim: on the pilot, and much tighter on a hovering aircraft ------------
	var out_dir := Vector3(-sin(q_sniper.facing), 0, -cos(q_sniper.facing))
	var hover_at := q_sniper.pos + out_dir * 320.0
	hover_at.y = CombatMath.ground_y(hover_at.x, hover_at.z) + 40.0
	heli.global_transform = Transform3D(Basis(Vector3.UP, atan2(out_dir.x, out_dir.z)), hover_at)  # nose at the sniper
	heli.fm.on_ground = false
	heli.fm.vel = Vector3.ZERO
	var crew := heli.crew_point()
	_check("crew point is the pilot's seat (%.1f m ahead of the middle)" % (crew - heli.aim_point()).dot(-out_dir),
		(crew - heli.aim_point()).dot(-out_dir) > 1.0)
	var tight_hover := _aim_test(q_sniper, heli, battle, 1.0)
	var tight_moving := _aim_test(q_sniper, heli, battle, 0.0)
	_check("shots within 1 m of the pilot: hovering %d%%, moving %d%%" % [tight_hover, tight_moving],
		tight_hover > 2 * tight_moving and tight_hover >= 30)

	# --- hovering in sight of the sniper: he hits the cockpit, the crew call it ------------
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s != q_sniper:
			s.state = SoldierBrain.State.DEAD           # only him
	heli.damage.reset()
	said.clear()
	for i in int(60.0 / DT):
		air._physics_process(DT)
		air.rounds._physics_process(DT)
	var call := ""
	for s in said:
		if s.begins_with("SNIPER"):
			call = s
	print("  " + call)
	_check("crew call the sniper with a bearing and range", call.contains("keep moving") and call.contains(" m"))
	var pilot_hp := heli.damage.zone("pilot").hp + heli.damage.zone("copilot").hp
	_check("a minute hovering in front of him: the cockpit is hit (pilot %.0f, copilot %.0f hp; %d rounds hit)" % [
		heli.damage.zone("pilot").hp, heli.damage.zone("copilot").hp, heli.damage.rounds_hit], pilot_hp < 200.0)

	# --- an RPG team goes after a hovering aircraft, not a fast one -------------------------
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY:
			s.state = SoldierBrain.State.DEAD
	for b in [q_rpg, q_loader]:
		b.state = SoldierBrain.State.GUARD
		b.health = 100.0
		b.target = null
	var start := q_rpg.pos
	var away := Vector3(start.x - battle.site_position(qalat).x, 0, start.z - battle.site_position(qalat).z).normalized()
	var far_at := start + away * 600.0
	far_at.y = CombatMath.ground_y(far_at.x, far_at.z) + 25.0
	var fast := {"key": 77, "pos": far_at, "vel": Vector3(45, 0, 0), "on_ground": false}
	var h2 := battle.hunters
	for i in int(8.0 / DT):
		h2.track(77, fast["vel"], false, DT)
		h2.update(DT, [fast], battle)
	_check("a helicopter passing fast 600 m away: the RPG team stays put", not q_rpg.walking() and q_rpg.pos.distance_to(start) < 1.0)
	var hover := {"key": 77, "pos": far_at, "vel": Vector3.ZERO, "on_ground": false}
	var moved := false
	var got_close := false
	var events := []
	for i in int(150.0 / DT):
		h2.track(77, Vector3.ZERO, false, DT)
		events.append_array(h2.update(DT, [hover], battle))
		for b in [q_rpg, q_loader]:
			b.update(DT, battle)
		moved = moved or q_rpg.walking()
		var d := Vector2(q_rpg.pos.x - far_at.x, q_rpg.pos.z - far_at.z).length()
		if d < HeliHunters.SET_UP.y + 30.0 and not q_rpg.walking():
			got_close = true
			break
	_check("hovering there: the team sets off (%d call)" % events.size(), moved and events.size() == 1)
	_check("and gets within rocket range of it (%.0f m)" % Vector2(q_rpg.pos.x - far_at.x, q_rpg.pos.z - far_at.z).length(), got_close)
	_check("the loader keeps up (%.0f m from the gunner)" % q_loader.pos.distance_to(q_rpg.pos), q_loader.pos.distance_to(q_rpg.pos) < 25.0)
	_check("they never go near the FOB's safe zone", Vector2(q_rpg.pos.x - battle.safe_center.x, q_rpg.pos.z - battle.safe_center.z).length() > battle.safe_radius)

	# --- RPG: loader down = slower reloads ---------------------------------------------------
	var aa := EnemyAntiAir.new(5)
	q_rpg.pos = heli.global_position + Vector3(150, -40, 0)
	q_rpg.pos.y = CombatMath.ground_y(q_rpg.pos.x, q_rpg.pos.z)
	var with_loader := _rockets(aa, q_rpg, heli, 120.0)
	q_loader.state = SoldierBrain.State.DEAD
	var alone := _rockets(EnemyAntiAir.new(5), q_rpg, heli, 120.0)
	_check("rockets in 2 min: with loader %d, alone %d" % [with_loader, alone], with_loader > alone and with_loader >= 12)
	_finish(world)


## Percentage of 200 sniper shots that pass within 1 m of the pilot's seat (straight line, drop
## taken out by comparing with the perfect holdover).
func _aim_test(b: SoldierBrain, heli: Helicopter, battle: Battlefield, settle: float) -> int:
	var aa := EnemyAntiAir.new(11)
	var crew := heli.crew_point()
	var eye := b.pos + Vector3(0, CombatMath.EYE_STANDING, 0)
	var ideal := Ballistics.aim_dir(eye, crew, "762x54r", Vector3.ZERO, 1)
	var dist := eye.distance_to(crew)
	var n := 0
	var close := 0
	var t := 0.0
	while n < 200 and t < 2000.0:
		t += 0.25
		for shot: Dictionary in aa.update(0.25, [b], heli.aim_point(), Vector3.ZERO, true, battle.obstacles, crew, settle):
			n += 1
			var dir: Vector3 = shot["dir"]
			if dir.angle_to(ideal) * dist < 1.0:
				close += 1
	return 100 * close / maxi(n, 1)


func _rockets(aa: EnemyAntiAir, b: SoldierBrain, heli: Helicopter, seconds: float) -> int:
	var n := 0
	var t := 0.0
	var no_obstacles: Array[AABB] = []
	while t < seconds:
		t += DT
		n += aa.update(DT, [b], heli.aim_point(), Vector3.ZERO, true, no_obstacles, heli.crew_point(), 1.0).size()
	return n


func _site(battle: Battlefield, name: String) -> int:
	for i in battle.site_count():
		if battle.site_name(i) == name:
			return i
	return -1


func _hunter(battle: Battlefield, callsign: String) -> SoldierBrain:
	for s in battle.soldiers:
		if s.callsign == callsign:
			return s
	return null


func _finish(world: Node) -> void:
	world.queue_free()
	await process_frame
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
