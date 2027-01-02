extends SceneTree
## Insurgent morale: godot --headless --path . --script res://tests/insurgent_nerve_test.gd
## A fighter whose comrades are down gives up when the squad is close and runs when it is far;
## a man who gave up is out of the fight (not shot at, not hit, not counted as a defender) and
## a man who runs no longer holds his position but can still be shot until he is clear. Nobody breaks before his side loses someone,
## and friendlies never break. Also checks the poor-training numbers: insurgent bursts lose
## accuracy round by round, their SVD men aim worse than ours, and steady troops shrug off more
## suppression.

const DT := 1.0 / 60.0

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	await process_frame
	# close: gives up
	var r := _scene(20.0, 3)
	var e: SoldierBrain = r["e"]
	var battle: Battlefield = r["battle"]
	_run(r, 6.0)
	fails += _check("comrades down and the squad 20 m away: he gives up (%s)" % e.state_name(), e.state == SoldierBrain.State.SURRENDER)
	fails += _check("a man who gave up is not a target", not battle.enemies_of(SoldierBrain.FRIENDLY).has(e))
	fails += _check("and no defender is left at his position (%d)" % battle._enemies_left(0), battle._enemies_left(0) == 0)
	var hp := e.health
	battle.bullet_step(e.pos + Vector3(-5, 1.0, 0), e.pos + Vector3(5, 1.0, 0))
	fails += _check("door-gun rounds pass him by", e.health == hp)
	fails += _check("the squad calls it out", int(battle.tally.get("E surrendered", 0)) == 1)
	_end(r)
	# far: runs, then stops counting
	r = _scene(50.0, 3)
	e = r["e"]
	battle = r["battle"]
	var start := e.pos
	_run(r, 4.0)
	fails += _check("comrades down and the squad 50 m off: he runs (%s)" % e.state_name(), e.state == SoldierBrain.State.FLEE)
	fails += _check("a running man no longer holds the position (%d)" % battle._enemies_left(0), battle._enemies_left(0) == 0)
	fails += _check("but he is still fair game while he runs with his rifle", battle.enemies_of(SoldierBrain.FRIENDLY).has(e))
	_run(r, 60.0)
	fails += _check("once clear he lies low, out of the fight (%s, fled %s, %d m away)" % [e.state_name(), e.fled, int(e.pos.distance_to(start))],
		e.fled and e.pos.distance_to(start) > 80.0)
	fails += _check("and is no longer a defender (%d)" % battle._enemies_left(0), battle._enemies_left(0) == 0)
	_end(r)
	# nobody down: holds
	r = _scene(20.0, 0)
	e = r["e"]
	_run(r, 6.0)
	fails += _check("no comrades down: he keeps fighting (%s)" % e.state_name(), e.fighting())
	_end(r)
	# friendlies never break
	var f := SoldierBrain.new(1, SoldierBrain.FRIENDLY, Vector3.ZERO)
	fails += _check("friendlies never break (nerve %.0f)" % f.nerve, f.nerve >= 5.0)

	# poor training in numbers
	var ins := SoldierBrain.new(2, SoldierBrain.ENEMY, Vector3.ZERO)
	var ours := SoldierBrain.new(3, SoldierBrain.FRIENDLY, Vector3.ZERO)
	ins._burst_n = 4
	ours._burst_n = 4
	fails += _check("5th round of an insurgent burst keeps %.0f%% of the aim, ours %.0f%%" % [100 * ins.burst_aim(), 100 * ours.burst_aim()],
		ins.burst_aim() < 0.4 and ours.burst_aim() > 0.65)
	ins.set_role("sniper")
	ours.set_role("sniper")
	ins.skill = 1.0
	ours.skill = 1.0
	fails += _check("an insurgent SVD man aims worse than our sniper (%.2f v %.2f)" % [ins.aim_skill(), ours.aim_skill()], ins.aim_skill() < ours.aim_skill() * 0.7)
	ins.suppress(0.5)
	ours.suppress(0.5)
	fails += _check("our men take less suppression from near misses (%.2f v %.2f)" % [ours.suppression, ins.suppression], ours.suppression < ins.suppression)
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


## One insurgent at a bare spot with `down` dead comrades by him and a friendly `dist` m away.
func _scene(dist: float, down: int) -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	world.add_child(heli)
	var battle := Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)
	battle.default_enemies = false
	battle.safe_radius = 0.0
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle]:
		n.set_process(false)
		n.set_physics_process(false)
	battle.obstacles.clear()
	battle._cover = PackedVector3Array()
	var keep: Array[SoldierBrain] = []
	for s in battle.soldiers:
		if keep.is_empty():
			keep.append(s)
		else:
			battle.nodes[s.id].queue_free()
			battle.nodes.erase(s.id)
	battle.soldiers = keep
	var at := Vector3(-500, 0, 260)
	var f := keep[0]
	f.state = SoldierBrain.State.GUARD
	f.holds_post = true
	f.pos = at + Vector3(0, 0, dist)
	f.guard_post = f.pos
	f.mag = 0              # just there to be seen, not shooting
	f._reload = 999.0
	var e := _enemy(battle, at, SoldierBrain.State.GUARD)
	e.guard_facing = PI
	e.facing = PI      # he watches the side they come from
	e.nerve = 0.7
	e.mag = 0
	e._reload = 999.0
	for i in down:
		var c := _enemy(battle, at + Vector3(4.0 * (i + 1), 0, -2), SoldierBrain.State.DEAD)
		c.health = 0.0
	return {"world": world, "heli": heli, "battle": battle, "e": e, "f": f}


func _enemy(battle: Battlefield, at: Vector3, st: int) -> SoldierBrain:
	var e := SoldierBrain.new(battle.soldiers.size(), SoldierBrain.ENEMY, at)
	e.state = st
	e.guard_facing = 0.0
	e.facing = 0.0
	battle.group_of[e.id] = "enemy"
	battle._site_of[e.id] = 0
	battle._add(e)
	return e


func _run(r: Dictionary, seconds: float) -> void:
	var battle: Battlefield = r["battle"]
	var f: SoldierBrain = r["f"]
	for i in int(seconds / DT):
		f._reload = 999.0
		battle._physics_process(DT)


func _end(r: Dictionary) -> void:
	(r["world"] as Node).free()


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
