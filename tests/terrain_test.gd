extends SceneTree
## Headless check of the map and of the infantry on it:
## godot --headless --path . --script res://tests/terrain_test.gd
## Builds the whole world (terrain, towns, trees), checks the ground where it matters, that
## hills block sight, that the aircraft lands on roofs, then drops the squad at LZ FALCON and
## lets them fight their way into Haimbach over uneven ground. Also checks the medic.

const DT := 1.0 / 30.0

var world: Node3D
var heli: Helicopter
var battle: Battlefield


func _initialize() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _main() -> void:
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	for n in [heli, battle, world.get_node("AirDefense")]:
		n.set_process(false)
		n.set_physics_process(false)
	var t: Terrain = world.terrain
	var fails := 0

	# --- the ground ---------------------------------------------------------------------------
	fails += _check("the pad is at height 0 (%.2f)" % t.height(0, 0), absf(t.height(0, 0)) < 0.05)
	var flat := true
	for c: Vector2 in [MapLayout.OBJECTIVE, MapLayout.LANDING_ZONES[0]["center"]]:
		var h0 := t.height(c.x, c.y)
		for k in 16:
			var p: Vector2 = c + Vector2.from_angle(TAU * k / 16.0) * 25.0
			flat = flat and absf(t.height(p.x, p.y) - h0) < 2.5
	fails += _check("objective and LZ are level fields within 25 m", flat)
	var hilly := 0.0
	for k in 80:
		var p := Vector2.from_angle(TAU * k / 40.0) * (2500.0 if k < 40 else 6000.0)
		hilly = maxf(hilly, t.height(p.x, p.y))
	fails += _check("hills round the town (highest %.0f m)" % hilly, hilly > 40.0)

	# --- hills block sight --------------------------------------------------------------------
	var blocked := _find_hidden_pair(t)
	fails += _check("found two points with a hill between them", blocked.size() == 2)
	if blocked.size() == 2:
		fails += _check("a hill blocks line of sight", not CombatMath.has_los(blocked[0], blocked[1], [] as Array[AABB]))
	var a := Vector3(0, 1.6, -20)
	fails += _check("open ground does not", CombatMath.has_los(a, Vector3(10, t.height(10, -60) + 1.6, -60), [] as Array[AABB]))

	# --- roofs ----------------------------------------------------------------------------------
	var roof := -INF
	var roof_at := Vector3.ZERO
	for box in world.settlements.obstacles:
		var r: float = world.settlements.roof_height(box.get_center().x, box.get_center().z)
		if r > box.end.y - 0.01 and r > t.height(box.get_center().x, box.get_center().z) + 2.5:
			roof = r
			roof_at = box.get_center()
			break
	fails += _check("there are flat roofs to land on", roof > -INF)
	fails += _check("the aircraft's ground is the roof there", absf(world.ground_height(roof_at) - roof) < 0.01)

	# --- a drop at LZ FALCON against Haimbach ------------------------------------------------------
	var lz: Vector2 = MapLayout.LANDING_ZONES[0]["center"]
	heli.fm.reset(Vector3(lz.x, t.height(lz.x, lz.y), lz.y), 90.0)
	_run(0.5)
	battle.request_drop()
	_run(10.0)
	fails += _check("everyone is out at the LZ (aboard %d)" % battle.aboard(), battle.aboard() == 0)
	fails += _check("the squad goes for Haimbach", battle.site_name(battle._site) == "Haimbach")
	var roles := {}
	for s in battle.soldiers:
		roles[s.role] = true
	fails += _check("all five roles are on the map", roles.size() == 5)
	var on_ground := true
	var engaged := false
	var qalat_hit := false
	for step in 6:
		_run(25.0)
		for s in battle.soldiers:
			if s.on_ground() and not s.perch and s.state != SoldierBrain.State.WOUNDED and not s.is_dead() and absf(s.pos.y - t.height(s.pos.x, s.pos.z)) > 0.05:
				on_ground = false
			if s.team == SoldierBrain.FRIENDLY and s.state == SoldierBrain.State.ENGAGE:
				engaged = true
		qalat_hit = battle._enemies_left(battle._site) < MapLayout.SITES[0]["roles"].size()
		print("  t=%3ds  squad %s   Haimbach enemies left %d" % [(step + 1) * 25, _squad_line(), battle._enemies_left(battle._site)])
		if OS.get_environment("DEBUG_SQUAD") != "":
			var sp := battle.site_position(battle._site)
			print("    site ", sp, " objective ", battle._objective, " order ", battle.order(0), " contacts ", battle.contacts(0).size())
			for s in battle.soldiers:
				if (s.team == 0 or battle._site_of.get(s.id, -1) == battle._site) and not s.is_dead():
					print("    %s %-14s %-10s d=%5.1f tgt=%s goal=%s cover=%s" % ["F" if s.team == 0 else "E", s.role, s.state_name(), Vector2(s.pos.x - sp.x, s.pos.z - sp.z).length(), s.target != null, s._has_goal, s.has_cover])
	fails += _check("soldiers walk on the ground, not under or over it", on_ground)
	fails += _check("the squad made contact", engaged)
	fails += _check("the squad killed or wounded someone in Haimbach", qalat_hit)
	var inside := 0
	for s in battle.soldiers:
		if s.state == SoldierBrain.State.RIDING or s.is_dead():
			continue
		for b in battle.all_obstacles:
			var g := b.grow(-0.1)
			if s.pos.x > g.position.x and s.pos.x < g.end.x and s.pos.z > g.position.z and s.pos.z < g.end.z \
					and s.pos.y + 0.5 > g.position.y and s.pos.y < g.end.y:
				inside += 1
				print("  inside: %s %s site %d at %s, post %s, box %s" % [s.callsign, s.state_name(), battle._site_of.get(s.id, -1), s.pos, s.guard_post, b])
	fails += _check("nobody ended up inside a wall or building (%d)" % inside, inside == 0)

	# --- the medic ------------------------------------------------------------------------------
	var medic: SoldierBrain = null
	var buddy: SoldierBrain = null
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.role == "medic":
			medic = s
		elif s.team == SoldierBrain.FRIENDLY and buddy == null and s.role != "medic":
			buddy = s
	# a quiet spot by the pad, away from the fighting
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY:
			s.health = 0.0
			s.state = SoldierBrain.State.DEAD
	medic.state = SoldierBrain.State.REGROUP
	medic.health = 100.0
	medic.pos = Vector3(30, t.height(30, -20), -20)
	buddy.state = SoldierBrain.State.REGROUP
	buddy.pos = Vector3(45, t.height(45, -30), -30)
	buddy.health = 100.0
	while buddy.state != SoldierBrain.State.WOUNDED:
		buddy.health = 100.0
		buddy.state = SoldierBrain.State.REGROUP
		buddy.on_shot_at(Vector3.ZERO, true, 150.0)
	_run(20.0)
	fails += _check("the medic patched up a wounded buddy (%s, %d hp)" % [buddy.state_name(), int(buddy.health)],
		buddy.alive() and not buddy.wounded)

	print("FAILURES: ", fails)
	quit(fails)


func _squad_line() -> String:
	var counts := {}
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY:
			counts[s.state_name()] = counts.get(s.state_name(), 0) + 1
	return str(counts)


## Two eye-height points ~500 m apart with ground at least 8 m above the line between them.
func _find_hidden_pair(t: Terrain) -> Array:
	for k in 400:
		var c := Vector2.from_angle(k * 0.37) * (1000.0 + k * 12.0)
		var hc := t.height(c.x, c.y)
		var d := Vector2.from_angle(k * 1.3) * 250.0
		var p := c - d
		var q := c + d
		var a := Vector3(p.x, t.height(p.x, p.y) + 1.6, p.y)
		var b := Vector3(q.x, t.height(q.x, q.y) + 1.6, q.y)
		if hc > (a.y + b.y) * 0.5 + 8.0:
			return [a, b]
	return []


func _run(seconds: float) -> void:
	for i in int(seconds / DT):
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
	battle._process(DT)


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
