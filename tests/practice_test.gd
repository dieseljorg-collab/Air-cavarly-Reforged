extends SceneTree
## Free flight's practice enemies (scripts/practice), one part a run, or all without an argument:
## godot --headless --path . --fixed-fps 60 --script res://tests/practice_test.gd [-- panel | ground | convoy | gunships | fighters | bombers | duel | hold]

const PARTS := ["panel", "ground", "convoy", "hold", "gunships", "fighters", "bombers", "duel"]
var fails := 0
var world: Node3D
var heli: Helicopter
var battle: Battlefield
var practice: PracticeDirector
var md: MarineDirector
var hits := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	fails += int(not ok)


func _main() -> void:
	GameSettings.ensure_loaded()
	GameSettings.file = "user://practice_test.cfg"
	GameSettings.with_enemies = false
	GameSettings.practice = []
	GameSettings.practice_fire = true
	GameSettings.practice_size = 1
	GameSettings.wingmen = 0
	GameSettings.aircraft_id = "uh60"
	MissionDirector.selected = ""
	CampaignDirector.on = false
	MarineDirector.on = false
	DefenseDirector.on = false
	seed(3)
	_data()
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	current_scene = world
	for i in 5:
		await physics_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	practice = world.get_node("Practice")
	md = world.get_node("Marine")
	var want := OS.get_cmdline_user_args()
	for part: String in PARTS:
		if want.is_empty() or part in want:
			print("--- ", part)
			await call("_" + part)
			practice.stop()
			await physics_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.file))
	print("practice_test: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _until(what: Callable, seconds: float, hold := Callable()) -> bool:
	for i in int(seconds * 60.0):
		if hold.is_valid():
			hold.call()
		await physics_frame
		if what.call():
			return true
	return false


## The aircraft hangs in the air at `at`, whole.
func _hang(at: Vector3, vel := Vector3.ZERO) -> Callable:
	heli.fm.engine_on = true
	return func() -> void:
		heli.fm.on_ground = false
		heli.fm.crashed = false
		heli.fm.rpm = 1.0
		heli.fm.pos = at
		heli.fm.vel = vel
		heli.fm.basis = Basis.IDENTITY
		heli.fm.ang_vel = Vector3.ZERO
		hits += heli.damage.rounds_hit
		heli.damage.reset()


func _home() -> void:
	heli.fm.reset(heli.spawn, heli.spawn_heading)
	heli.damage.reset()
	await physics_frame


func _wreck(v: VehicleBrain) -> void:
	v.take_damage(99999.0, true, true)
	battle.motor_pool._destroyed(v)


# --- the parts ---------------------------------------------------------------------------------------------------------
func _data() -> void:
	for s: Dictionary in PracticeDefs.SETS:
		for k: Variant in s.get("kinds", []):
			var id: String = k if k is String else k[0]
			_check("%s: there is a %s" % [s["id"], id], VehicleBrain.KINDS.has(id) if s["how"] in ["ground", "convoy", "duel"] else AircraftDef.by_id(id).available())
		if s.has("number") and s.has("kinds"):
			_check("%s: enough kinds for MANY" % s["id"], s["how"] == "hunters" or (s["kinds"] as Array).size() >= int(s["number"][2]))
	for k: String in PracticeDefs.RIDES:
		_check("%s has a gun for the player" % k, RideSpots.can_gun(VehicleBrain.new(0, 0, k, Vector3.ZERO, 0.0)))


func _panel() -> void:
	_check("in the menu", not heli.controls.hidden_buttons.has("practice"))
	heli.controls.action.emit("practice")
	var p := practice._panel
	await process_frame
	_check("the game waits while it is open", p != null and paused)
	p._on_pressed("set:infantry")
	p._on_pressed("set:armour")
	p._process(0.0)
	var bad := false
	for a in p.buttons.size():
		bad = bad or not Rect2(Vector2.ZERO, p.size).encloses(p.buttons[a][2]) or (p.buttons[a][2] as Rect2).size.y < 44.0
		for b in a:
			bad = bad or (p.buttons[a][2] as Rect2).intersects(p.buttons[b][2])
	_check("every button on the screen, none over another", not bad)
	p._on_pressed("start")
	_check("START sends both and closes", practice.running() == ["armour", "infantry"] and practice._panel == null and not paused)
	GameSettings.practice = []
	GameSettings.load_settings()
	_check("and they are kept for the next flight", GameSettings.practice == ["armour", "infantry"])


func _ground() -> void:
	practice.start(["armour", "flak", "infantry"])
	var a: PracticeDirector.Group = practice.groups["armour"]
	var f: PracticeDirector.Group = practice.groups["flak"]
	var n: PracticeDirector.Group = practice.groups["infantry"]
	_check("four vehicles with crews", a.vehicles.size() == 4 and a.vehicles.all(func(v: VehicleBrain) -> bool: return v.gunner() != null and v.team == SoldierBrain.ENEMY))
	_check("ten men, a missile team with the guns", n.men.size() == 10 and f.men.any(func(s: SoldierBrain) -> bool: return s.manpads != ""))
	_check("the three apart, the guns far from the base", a.place.distance_to(f.place) > 850.0 and a.place.distance_to(n.place) > 850.0 and f.place.length() > 4500.0)
	_check("marked", practice.marks().size() == 3)
	await _until(func() -> bool: return false, 2.0)
	_check("nobody has fallen over by himself", n.men.all(func(s: SoldierBrain) -> bool: return s.alive()))
	var all := battle.motor_pool.vehicles.size()
	var was := a.place
	for round in 3:
		was = a.place
		for v in a.vehicles:
			_wreck(v)
		_check("beaten", await _until(func() -> bool: return a.state == "wait", 2.0))
		_check("new ones come", await _until(func() -> bool: return a.state == "out" and a.vehicles.size() == 4 and a.vehicles.all(func(v: VehicleBrain) -> bool: return not v.destroyed), 30.0))
	_check("somewhere else, out of the same vehicles (%d, %d)" % [all, battle.motor_pool.vehicles.size()], a.place != was and battle.motor_pool.vehicles.size() == all)
	_check("counted", practice.kills["vehicles"] == 12)
	# the guns fire at who comes near
	hits = 0
	var at := f.place + Vector3(500, 130, 0)
	var shots := [0]
	var count := func(_a: Vector3, _r: String, team: int) -> void: shots[0] += int(team == SoldierBrain.ENEMY)
	battle.shot.connect(count)
	await _until(func() -> bool: return shots[0] > 20, 30.0, _hang(at))
	battle.shot.disconnect(count)
	_check("the air defence fires (%d shots, %d hits)" % [shots[0], hits], shots[0] > 5)
	await _home()
	practice.stop()
	_check("END takes everything away", practice.groups.is_empty() and practice.marks().is_empty() and a.vehicles.is_empty()
		and not battle.motor_pool.vehicles.any(func(v: VehicleBrain) -> bool: return v.team == SoldierBrain.ENEMY and not v.drill and not v.slung)
		and not battle.soldiers.any(func(s: SoldierBrain) -> bool: return s.team == SoldierBrain.ENEMY and s.alive()))


func _hold() -> void:
	GameSettings.practice_fire = false
	practice.start(["flak", "infantry"])
	var f: PracticeDirector.Group = practice.groups["flak"]
	var shots := [0]
	var count := func(_a: Vector3, _r: String, team: int) -> void: shots[0] += int(team == SoldierBrain.ENEMY)
	battle.shot.connect(count)
	await _until(func() -> bool: return false, 15.0, _hang(f.place + Vector3(500, 130, 0)))
	await _until(func() -> bool: return false, 6.0, _hang(practice.groups["infantry"].place + Vector3(150, 60, 0)))
	battle.shot.disconnect(count)
	_check("THEY SHOOT: NO, and nobody does", shots[0] == 0 and heli.incoming_missile_m > 5000.0)
	GameSettings.practice_fire = true
	await _home()


func _convoy() -> void:
	practice.start(["convoy"])
	var g: PracticeDirector.Group = practice.groups["convoy"]
	var from := g.place
	await _until(func() -> bool: return false, 20.0)
	_check("it drives (%.0f m in 20 s), five of them" % g.place.distance_to(from), g.vehicles.size() == 5 and g.place.distance_to(from) > 120.0)
	var gaps := true
	for i in 4:
		var d := g.vehicles[i].pos.distance_to(g.vehicles[i + 1].pos)
		gaps = gaps and d > 15.0 and d < 40.0
	_check("one behind the other", gaps)
	_wreck(g.vehicles[1])
	var lies := g.vehicles[1].pos
	await _until(func() -> bool: return false, 3.0)
	_check("a wreck stays where it was hit", g.vehicles[1].pos == lies and g.vehicles[0].pos.distance_to(lies) > 50.0)
	g.head = float(g.road[2])
	await physics_frame
	await physics_frame
	_check("at the end of its road the next one is on its way", g.state == "wait" and g.vehicles.is_empty())


func _gunships() -> void:
	practice.start(["gunships"])
	var g: PracticeDirector.Group = practice.groups["gunships"]
	await _until(func() -> bool: return false, 10.0)
	_check("none while he stands at the base", g.state == "wait" and g.air == null)
	hits = 0
	var hang := _hang(Vector3(2200, CombatMath.ground_y(2200, -1200) + 120.0, -1200))
	_check("they come once he is up", await _until(func() -> bool: return g.air != null and g.air.live().size() == 2, 10.0, hang))
	_check("they can be shot at", battle.air_targets.size() == 2)
	_check("they shoot at him and hit (%d)" % hits, await _until(func() -> bool: return hits > 3, 100.0, hang))
	for h: Helicopter in g.air.live():
		h.fm.crashed = true
	_check("both down, counted", await _until(func() -> bool: return g.state == "wait", 5.0, hang) and practice.kills["air"] == 2)
	_check("the next two come", await _until(func() -> bool: return g.state == "out" and g.air.live().size() == 2, 45.0, hang))
	practice.stop()
	await physics_frame
	await physics_frame
	_check("END: an empty sky", battle.air_targets.is_empty() and world.get_node_or_null("Practice").get_child_count() == 0)
	await _home()


func _fighters() -> void:
	practice.start(["fighters"])
	var g: PracticeDirector.Group = practice.groups["fighters"]
	var warned := [false]
	heli.missile_warned.connect(func(_x: Variant = null, _y: Variant = null) -> void: warned[0] = true)
	var hang := _hang(Vector3(2200, CombatMath.ground_y(2200, -1200) + 500.0, -1200))
	_check("two MiG-29s", await _until(func() -> bool: return g.air != null and g.air.live().size() == 2, 10.0, hang))
	var fired := func() -> bool: return g.air.jets.any(func(j: AttackJet) -> bool: return (j as FighterJet).fired > 0)
	_check("they fire missiles at him", await _until(fired, 120.0, hang))
	await _home()


func _bombers() -> void:
	practice.start(["bombers"])
	var g: PracticeDirector.Group = practice.groups["bombers"]
	var hang := _hang(Vector3(2200, CombatMath.ground_y(2200, -1200) + 300.0, -1200))
	_check("two Su-25s and a Su-24", await _until(func() -> bool: return g.air != null and g.air.live().size() == 3, 10.0, hang))
	var full := [0]
	for j in g.air.jets:
		full[0] += j.bombs.left
	_check("they bomb the range", await _until(func() -> bool:
		var left := 0
		for j in g.air.jets:
			left += j.bombs.left
		return left < full[0], 200.0, hang))
	await _home()


func _duel() -> void:
	await _home()
	heli.fm.on_ground = false
	practice.start(["duel"])
	_check("refused in the air", not practice.on)
	heli.fm.on_ground = true
	await physics_frame
	practice.start(["duel"])
	var g: PracticeDirector.Group = practice.groups.get("duel")
	_check("on the gun of a Leopard 2 in the field", md.active and md.ride.riding() and md.ride.v.kind == "leo2" and md.ride.post == "gunner" and md.ride.v.pos.length() > 1500.0)
	_check("four attack, one mark on them", g.vehicles.size() == 4 and practice.marks().size() == 1)
	_check("the radio has the practice", md.radio_items().any(func(i: Array) -> bool: return i[0] == "practice"))
	var mine := md.ride.v
	var far := g.vehicles[0].pos.distance_to(mine.pos)
	mine.health = 1e9
	var shots := [0]
	var count := func(_a: Vector3, _r: String, team: int) -> void: shots[0] += int(team == SoldierBrain.ENEMY)
	battle.shot.connect(count)
	await _until(func() -> bool: return false, 80.0)
	battle.shot.disconnect(count)
	var near := INF
	for v in g.vehicles:
		near = minf(near, v.pos.distance_to(mine.pos))
	_check("they close in (%.0f m, then %.0f m) and hit or miss him (%.0f)" % [far, near, 1e9 - mine.health], near < 480.0 and (mine.health < 1e9 or shots[0] > 0))
	mine.health = 500.0
	for v in g.vehicles:
		if not v.destroyed:
			_wreck(v)
	_check("beaten: mended and armed for the next", await _until(func() -> bool: return g.state == "wait", 2.0) and mine.health == float(mine.stat("health")))
	_check("and they come again", await _until(func() -> bool: return g.state == "out" and g.vehicles.size() == 4, 30.0))
	practice.stop()
	await physics_frame
	_check("END: back in the cockpit, the tank gone", not md.active and mine.slung and heli.controls.on_foot == false)
	# the radio's way back
	practice.start(["duel"])
	md.radio("pilot")
	await _until(func() -> bool: return not practice.on, 1.0)
	_check("back to the pilot's seat ends it too", not practice.on)
