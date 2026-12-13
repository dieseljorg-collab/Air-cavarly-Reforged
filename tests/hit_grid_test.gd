extends SceneTree
## Rounds in flight look only at the walls and men in the grid cells they cross
## (Battlefield.bullet_step): this checks the grid answers exactly as checking every wall and
## every man did, on the real map, for steps through soldiers, walls and open ground, short
## and long. godot --headless --path . --script res://tests/hit_grid_test.gd

var fails := 0
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_main.call_deferred()


func _check(label: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if not ok:
		fails += 1


func _main() -> void:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 30:
		await physics_frame
	var battle: Battlefield = world.get_node("Battlefield")
	battle.mirror = true          # nobody gets hurt or pinned: only the answer counts
	if battle.motor_pool:
		battle.motor_pool.mirror = true
	battle.air_targets = []
	var men: Array = []
	for s in battle.soldiers:
		if s.alive() and s.on_ground():
			men.append(s)
	_check("soldiers on the ground to shoot at (%d)" % men.size(), men.size() > 5)
	_check("walls near the action (%d)" % battle.obstacles.size(), battle.obstacles.size() > 5)
	_rng.seed = 77
	var n := 0
	var same := 0
	var hits := 0
	for i in 4000:
		var a: Vector3
		var b: Vector3
		var kind := i % 4
		if kind == 0:      # through a man, from any side
			var s: SoldierBrain = men[_rng.randi() % men.size()]
			var c := s.pos + Vector3(_rng.randf_range(-0.5, 0.5), _rng.randf_range(0.2, 1.8), _rng.randf_range(-0.5, 0.5))
			var d := Vector3(_rng.randfn(0, 1), _rng.randf_range(-1.0, 0.2), _rng.randfn(0, 1)).normalized()
			a = c - d * _rng.randf_range(0.0, 14.0)
			b = a + d * 14.0
		elif kind == 1:    # through a wall
			var box: AABB = battle.obstacles[_rng.randi() % battle.obstacles.size()]
			var c := box.position + box.size * Vector3(_rng.randf(), _rng.randf(), _rng.randf())
			var d := Vector3(_rng.randfn(0, 1), _rng.randf_range(-1.0, 0.2), _rng.randfn(0, 1)).normalized()
			a = c - d * _rng.randf_range(0.0, 14.0)
			b = a + d * 14.0
		elif kind == 2:    # near misses round a man
			var s: SoldierBrain = men[_rng.randi() % men.size()]
			a = s.pos + Vector3(_rng.randf_range(-6, 6), _rng.randf_range(0, 5), _rng.randf_range(-6, 6))
			b = a + Vector3(_rng.randfn(0, 1), _rng.randf_range(-0.5, 0.1), _rng.randfn(0, 1)).normalized() * 14.0
		else:              # long steps (a missile's, a test's) across the area
			var s: SoldierBrain = men[_rng.randi() % men.size()]
			a = s.pos + Vector3(_rng.randf_range(-200, 200), _rng.randf_range(1, 30), _rng.randf_range(-200, 200))
			b = s.pos + Vector3(_rng.randf_range(-2, 2), _rng.randf_range(0.3, 1.5), _rng.randf_range(-2, 2))
		var want := _reference(battle, a, b)
		var got := battle.bullet_step(a, b, a)
		n += 1
		if want == got:
			same += 1
		if want:
			hits += 1
	_check("grid gives the same answer as every wall and man (%d of %d, %d hits)" % [same, n, hits], same == n)
	_check("and the steps do hit things (%d)" % hits, hits > 1000)
	# a step high over everything on the ground: only aircraft are checked
	var s0: SoldierBrain = men[0]
	Bullets.step_clear = true
	var high := battle.bullet_step(s0.pos + Vector3(-5, 1.0, 0), s0.pos + Vector3(5, 1.0, 0), s0.pos + Vector3(0, 0, 50))
	Bullets.step_clear = false
	_check("a step flagged clear of the ground skips troops and walls", not high)
	_check("the same step unflagged hits the man", battle.bullet_step(s0.pos + Vector3(-5, 1.0, 0), s0.pos + Vector3(5, 1.0, 0), s0.pos + Vector3(0, 0, 50)))
	print("hit grid test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


## The old bullet_step without the grid (the vehicles and aircraft parts unchanged).
func _reference(battle: Battlefield, a: Vector3, b: Vector3) -> bool:
	if battle.motor_pool and battle.motor_pool.bullet_step(a, b):
		return true
	var stop := false
	for box in battle.obstacles:
		if CombatMath.segment_hits_box(a, b, box):
			stop = true
			break
	var seg := b - a
	var len2 := seg.length_squared()
	if len2 < 1e-6:
		return stop
	for s in battle.soldiers:
		if not s.alive() or not s.on_ground():
			continue
		var top := CombatMath.EYE_CROUCHED + 0.15 if s.crouched else CombatMath.EYE_STANDING + 0.15
		var c := s.pos + Vector3(0, top * 0.5, 0)
		var t := clampf((c - a).dot(seg) / len2, 0.0, 1.0)
		var p := a + seg * t
		var flat := Vector2(p.x - s.pos.x, p.z - s.pos.z).length()
		if flat < 0.35 and p.y > s.pos.y and p.y < s.pos.y + top:
			return true
	return stop
