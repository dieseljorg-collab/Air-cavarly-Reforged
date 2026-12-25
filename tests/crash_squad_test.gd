extends SceneTree
## Headless check of what a crash does to the squad in the cabin: who lives, who is hurt, and
## that the survivors get out of the wreck once it stops.
## godot --headless --path . --script res://tests/crash_squad_test.gd

const DT := 1.0 / 60.0

var heli: Helicopter
var battle: Battlefield
var world: Node3D


func _initialize() -> void:
	_main.call_deferred()


func _setup() -> void:
	if world:
		world.queue_free()
		await process_frame
	world = Node3D.new()
	root.add_child(world)
	heli = Helicopter.new()
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(10, 0, -900)
	battle.safe_radius = 0.0
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle]:
		n.set_process(false)
		n.set_physics_process(false)
	await process_frame


func _main() -> void:
	var fails := 0
	# the odds
	var mild := Battlefield.crash_severity(6.0)
	var hard := Battlefield.crash_severity(14.0)
	var awful := Battlefield.crash_severity(30.0)
	print("crash odds (die, hurt): 6 m/s %s  14 m/s %s  30 m/s %s" % [mild, hard, awful])
	fails += _check("a 6 m/s wreck kills nobody", mild.x == 0.0)
	fails += _check("a 30 m/s one kills nearly everyone", awful.x > 0.9)
	fails += _check("odds never add past 1", hard.x + hard.y <= 1.0 and awful.x + awful.y <= 1.0)

	# a survivable crash: 12 m/s straight down onto flat ground, rotor turning
	await _setup()
	fails += _check("8 aboard to start", battle.aboard() == 8)
	_drop(Vector3(0, -12.0, -3.0))
	_run(1.0)
	fails += _check("wrecked (%s, worst %.1f m/s)" % [heli.fm.crash_reason, heli.fm.worst_impact], heli.fm.crashed)
	fails += _check("nobody gets out while it is still moving (aboard %d)" % battle.aboard(), battle.aboard() + _dead() == 8)
	# where each man stands once he is out (after that they walk about: the medic goes to the wounded)
	var out_at := {}
	for i in 24:
		_run(0.5)
		for s in _friends():
			if not out_at.has(s.id) and not s.state in [SoldierBrain.State.RIDING, SoldierBrain.State.DISMOUNT, SoldierBrain.State.DEAD]:
				out_at[s.id] = Vector2(s.pos.x, s.pos.z).distance_to(Vector2(heli.global_position.x, heli.global_position.z))
	var sq := battle.local_squad()
	fails += _check("then the survivors are out (aboard %d, dead %d, wounded %d, fit %d)" % [battle.aboard(), _dead(), _wounded(), _fit()], sq.crash_out and battle.aboard() == 0)
	fails += _check("most lived through a 12 m/s crash (dead %d)" % _dead(), _dead() <= 3)
	fails += _check("the hurt are on the ground, wounded (%d)" % _wounded(), _wounded() >= 1)
	var nearest := INF
	for d: float in out_at.values():
		nearest = minf(nearest, d)
	fails += _check("everyone alive got out clear of the wreck (nearest %.1f m)" % nearest, not out_at.is_empty() and nearest >= 2.0)

	# a high-speed one
	await _setup()
	_drop(Vector3(0, -30.0, -20.0))
	_run(12.0)
	fails += _check("a 30 m/s crash: few or none survive (dead %d)" % _dead(), _dead() >= 6)
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)


func _drop(v: Vector3) -> void:
	var fm := heli.fm
	fm.engine_on = true
	fm.rpm = 1.0
	fm.on_ground = false
	fm.pos = Vector3(0, 0.6, 0)
	fm.vel = v
	fm.collective = 0.3
	fm._thrust_frac = 0.3


func _run(seconds: float) -> void:
	for i in int(seconds / DT):
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)


func _friends() -> Array:
	return battle.soldiers.filter(func(s): return battle._in_squad(s, battle.local_squad()))


func _dead() -> int:
	return _friends().filter(func(s): return s.state == SoldierBrain.State.DEAD).size()


func _wounded() -> int:
	return _friends().filter(func(s): return s.state == SoldierBrain.State.WOUNDED).size()


func _fit() -> int:
	return _friends().filter(func(s): return s.alive()).size()


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
