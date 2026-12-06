extends SceneTree
## Headless check of fast-roping: godot --headless --path . --script res://tests/fastrope_test.gd
## Holds the Black Hawk in a hover by setting its state directly, then checks the rope drop.

const DT := 1.0 / 60.0

var heli: Helicopter
var battle: Battlefield
var hover_at := Vector3(60, 12, -40)


func _initialize() -> void:
	var world := Node3D.new()
	root.add_child(world)
	heli = Helicopter.new()
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)    # no fight: only the rope drop
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle]:
		n.set_process(false)
		n.set_physics_process(false)
	_main.call_deferred()


func _main() -> void:
	await process_frame
	var fails := 0
	_hover(Vector3(60, 40, -40))
	battle.request_drop()
	_run(3.0, true)
	fails += _check("refused at 40 m", battle.aboard() == 8 and not battle._rope_pending)
	_hover(hover_at)
	heli.fm.vel = Vector3(8, 0, 0)
	battle.request_drop()
	_run(0.5, false)
	fails += _check("refused while drifting at 8 m/s", not battle._rope_pending)

	_hover(hover_at)
	battle.request_drop()
	_run(2.0, true)
	fails += _check("ropes out once the doors open", battle._roping and battle._ropes.size() == 2 and battle._ropes[0].visible)
	var max_y := 0.0
	for i in 25 * 60:
		_run(DT, true)
		for s in battle.soldiers:
			if s.on_rope:
				max_y = maxf(max_y, s.pos.y)
	fails += _check("all 8 slid down (aboard %d)" % battle.aboard(), battle.aboard() == 0)
	fails += _check("they came down the rope from about 14 m (highest %.1f m)" % max_y, max_y > 10.0)
	var below := true
	for s in battle.soldiers:
		if s.team == 0 and (s.pos.y != 0.0 or Vector2(s.pos.x - hover_at.x, s.pos.z - hover_at.z).length() > 25.0):
			below = false
	fails += _check("everyone on the ground near the hover point", below)
	_run(3.0, true)
	fails += _check("ropes released", not battle._ropes[0].visible)

	# pick them up, rope out again and lose the hover halfway: the rest stay aboard
	heli.fm.reset(Vector3(hover_at.x, 0, hover_at.z))
	battle.request_drop()
	_run(40.0, false)
	fails += _check("picked up again (aboard %d)" % battle.aboard(), battle.aboard() == 8)
	_hover(hover_at)
	battle.request_drop()
	_run(3.5, true)
	heli.fm.vel = Vector3(10, 0, 0)       # pilot pulls away
	_run(0.2, false)
	var aboard := battle.aboard()
	fails += _check("losing the hover keeps the rest aboard (%d aboard)" % aboard, aboard > 0 and aboard < 8)
	_hover(hover_at + Vector3(2, 0, 0))    # (the test pilot steadies it again)
	_run(10.0, true)
	fails += _check("the ones already on the rope made it down", battle.soldiers.filter(func(s): return s.team == 0 and s.state != SoldierBrain.State.RIDING and s.state != SoldierBrain.State.DISMOUNT).size() == 8 - aboard)

	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _hover(at: Vector3) -> void:
	heli.fm.reset(at)
	heli.fm.on_ground = false
	heli.fm.vel = Vector3.ZERO


## hold: pin the helicopter in its hover (the test has no pilot)
func _run(seconds: float, hold: bool) -> void:
	var pin := heli.fm.pos
	for i in maxi(1, int(seconds / DT)):
		if hold:
			heli.fm.pos = pin
			heli.fm.vel = Vector3.ZERO
			heli.fm.on_ground = false
		heli._physics_process(DT)
		if hold:
			heli.fm.pos = pin
			heli.fm.vel = Vector3.ZERO
			heli.fm.on_ground = false
			heli.global_position = pin
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
