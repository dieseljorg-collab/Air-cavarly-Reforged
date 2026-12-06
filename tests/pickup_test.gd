extends SceneTree
## Headless check of picking the squad up: godot --headless --path . --script res://tests/pickup_test.gd
## The squad is spread over the field with two wounded; the Black Hawk lands away from the pad,
## everyone in range comes back carrying the wounded, and the wounded are treated at the pad.
## With more wounded than carriers, the fit ones go back for the rest.

const DT := 1.0 / 60.0

var heli: Helicopter
var battle: Battlefield


func _initialize() -> void:
	var world := Node3D.new()
	root.add_child(world)
	heli = Helicopter.new()
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)    # no fight: this test is only about the pickup
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle]:
		n.set_process(false)
		n.set_physics_process(false)
	_main.call_deferred()


func _main() -> void:
	await process_frame
	var fails := 0
	battle.request_drop()
	_run(8.0)
	fails += _check("all 8 out", battle.aboard() == 0)

	# spread them out: 5 fit and 2 wounded within range, 1 fit too far away
	var spots := [Vector3(60, 0, -40), Vector3(90, 0, -70), Vector3(120, 0, -20), Vector3(40, 0, -110),
		Vector3(150, 0, -90), Vector3(80, 0, -60), Vector3(130, 0, -50), Vector3(-900, 0, 0)]
	var f: Array = battle.soldiers.filter(func(s): return s.team == SoldierBrain.FRIENDLY)
	for i in f.size():
		var s: SoldierBrain = f[i]
		s.pos = spots[i]
		s.state = SoldierBrain.State.REGROUP
	var hurt: Array = [f[5], f[6]]
	for w in hurt:
		while w.state != SoldierBrain.State.WOUNDED:
			w.health = 100.0
			w.on_shot_at(Vector3.ZERO, true, 150.0)
			if w.is_dead():
				w.state = SoldierBrain.State.REGROUP   # the roll killed them: try again
	fails += _check("two soldiers are wounded", hurt.all(func(w): return w.state == SoldierBrain.State.WOUNDED))

	# lift off, fly over and land near the squad, away from the pad
	heli.fm.reset(Vector3(100, 0, -30))
	_run(0.5)
	fails += _check("PICK UP in the air is refused", (func():
		heli.fm.on_ground = false
		battle.request_drop()
		var ok := battle._count_state(SoldierBrain.State.BOARD) == 0
		heli.fm.on_ground = true
		return ok).call())
	var r := battle.in_pickup_range()
	fails += _check("in range: %d fit, %d wounded" % [r[0], r[1]], r[0] == 5 and r[1] == 2)
	battle.request_drop()
	var carriers: Array = battle.soldiers.filter(func(s): return s.carrying != null)
	fails += _check("each wounded soldier has a carrier", carriers.size() == 2)
	_run(90.0)
	fails += _check("7 aboard, including the wounded (aboard %d)" % battle.aboard(), battle.aboard() == 7)
	fails += _check("the far one stayed on the ground", f[7].state != SoldierBrain.State.RIDING and f[7].alive())
	fails += _check("2 wounded riders", battle.aboard() - battle.fit_aboard() == 2)

	# drop here again: only the fit get out
	battle.request_drop()
	_run(10.0)
	fails += _check("drop leaves the wounded aboard (aboard %d)" % battle.aboard(), battle.aboard() == 2)
	# pick the rest up again, then lift off halfway: the ones still running are left behind
	battle.request_drop()
	_run(1.5)
	heli.fm.on_ground = false
	heli.fm.vel = Vector3(0, 3, 0)
	_run(0.2)
	fails += _check("lifting off leaves the runners behind", battle._count_state(SoldierBrain.State.BOARD) == 0 and not battle._boarding)
	heli.fm.reset(Vector3(100, 0, -30))
	battle.request_drop()
	_run(60.0)

	# back to the pad: the wounded get treated
	heli.fm.reset(Vector3.ZERO)
	_run(1.0)
	fails += _check("wounded treated at the pad (fit aboard %d of %d)" % [battle.fit_aboard(), battle.aboard()], battle.aboard() > 0 and battle.fit_aboard() == battle.aboard())

	# more wounded than hands: one fit soldier makes trips until everyone is in
	battle.request_drop()
	_run(10.0)
	var out: Array = battle.soldiers.filter(func(s): return s.team == SoldierBrain.FRIENDLY and s.on_ground() and s.alive())
	var lone: SoldierBrain = out[0]
	var many: Array = out.slice(1, 4)
	for i in many.size():
		var w: SoldierBrain = many[i]
		w.pos = Vector3(110 + i * 8, 0, -50)
		w.wound()
	lone.pos = Vector3(100, 0, -50)
	for i in range(4, out.size()):
		out[i].pos = Vector3(-900, 0, i * 5.0)     # everyone else out of range
	heli.fm.reset(Vector3(100, 0, -30))
	_run(0.5)
	var before := battle.aboard()
	battle.request_drop()
	_run(120.0)
	fails += _check("one carrier brings in all 3 wounded (%d boarded)" % (battle.aboard() - before), battle.aboard() - before == 4 and \
		many.all(func(w): return w.state == SoldierBrain.State.RIDING) and lone.state == SoldierBrain.State.RIDING)

	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _run(seconds: float) -> void:
	for i in int(seconds / DT):
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
