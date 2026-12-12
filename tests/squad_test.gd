extends SceneTree
## Headless check of the infantry AI: godot --headless --path . --script res://tests/squad_test.gd
## Lands nothing: the Black Hawk sits on the pad, the squad drops, fights the enemy position,
## and is picked up again.

const DT := 1.0 / 60.0

var heli: Helicopter
var battle: Battlefield
var seen := {}


func _initialize() -> void:
	var world := Node3D.new()
	root.add_child(world)
	heli = Helicopter.new()
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(10, 0, -150)     # a training fight right next to the pad
	battle.safe_radius = 0.0
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle]:
		n.set_process(false)
		n.set_physics_process(false)
	_main.call_deferred()


func _main() -> void:
	await process_frame
	var fails := 0

	fails += _check("8 soldiers ride in the cabin", battle.aboard() == 8)
	heli.fm.on_ground = false
	battle.request_drop()
	_run(1.0)
	fails += _check("no drop while airborne", battle.aboard() == 8)
	heli.fm.on_ground = true
	battle.request_drop()
	_run(8.0)
	fails += _check("everyone is out after 8 s (aboard %d)" % battle.aboard(), battle.aboard() == 0)
	var clear := true
	for s in _friends():
		if Vector2(s.pos.x, s.pos.z).distance_to(Vector2(heli.global_position.x, heli.global_position.z)) < 1.6:
			clear = false
	fails += _check("they stepped clear of the cabin", clear)
	_run(20.0)
	fails += _check("squad moves out after regrouping (order %s)" % battle.order(0), battle.order(0) == "advance" or seen.has("engage"))

	for i in 24:
		_run(10.0)
		print("t=%3ds  friendlies %d alive  enemies %d alive  %s" % [38 + i * 10, _alive(0), _alive(1), _states()])
		if _alive(1) == 0 or _alive(0) == 0:
			break
	fails += _check("friendlies took cover", seen.has("f:take cover"))
	fails += _check("friendlies fought from cover", seen.has("f:engage"))
	fails += _check("enemies reacted", seen.has("e:engage"))
	fails += _check("someone won (friendly %d, enemy %d)" % [_alive(0), _alive(1)], _alive(0) == 0 or _alive(1) == 0)
	var inside := 0
	for s in battle.soldiers:
		for b in battle.obstacles:
			if b.has_point(Vector3(s.pos.x, 0.3, s.pos.z)):
				inside += 1
	fails += _check("nobody ended up inside a wall or building (%d)" % inside, inside == 0)

	if _alive(0) > 0 and _alive(1) == 0:
		fails += _check("the position is not taken before the flag is up", not battle.site_taken(0))
		for i in 12:
			_run(5.0)
			if battle.site_taken(0):
				break
		fails += _check("the squad raised the coalition flag (%d%%)" % int(battle.flag_progress(0) * 100.0), battle.site_taken(0))
	if _alive(0) > 0:
		battle.request_drop()     # empty cabin: calls them back
		_run(120.0)
		fails += _check("survivors boarded again (%d of %d)" % [battle.aboard(), _alive(0)], battle.aboard() == _alive(0))

	# door-gun rounds: aimed from 40 m up and 60 m back at a soldier standing in the open
	var bullets := Bullets.new()
	root.add_child(bullets)
	bullets.hit_test = battle.bullet_step
	var victim: SoldierBrain = null
	for s in battle.soldiers:
		if s.alive():
			victim = s
			break
	if victim:
		victim.pos = Vector3(300, 0, 300)    # out in the open, away from any cover
		victim.state = SoldierBrain.State.GUARD
		victim.crouched = false
		victim.health = 100.0
		var from := victim.pos + Vector3(0, 40, 60)
		for k in 3:
			var aim := (victim.pos + Vector3(0, 1.0, 0) - from).normalized()
			bullets.fire(from, aim, Vector3.ZERO, false)
			for j in 60:
				bullets.step(DT)
		fails += _check("door-gun rounds hit a soldier (health %d)" % victim.health, victim.health < 100.0)
		var wall_hit := battle.bullet_step(Vector3(0, 0.5, -20), Vector3(0, 0.5, -400))
		fails += _check("rounds stop on cover along the field", wall_hit)

	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _run(seconds: float) -> void:
	for i in int(seconds / DT):
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)
		for s in battle.soldiers:
			seen[("f:" if s.team == 0 else "e:") + s.state_name()] = true
			if s.state == SoldierBrain.State.ENGAGE:
				seen["engage"] = true


func _friends() -> Array:
	return battle.soldiers.filter(func(s): return s.team == 0)


func _alive(team: int) -> int:
	return battle.soldiers.filter(func(s): return s.team == team and s.alive()).size()


func _states() -> String:
	var d := {}
	for s in battle.soldiers:
		if s.alive():
			var k := ("F " if s.team == 0 else "E ") + s.state_name()
			d[k] = d.get(k, 0) + 1
	return str(d)


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
