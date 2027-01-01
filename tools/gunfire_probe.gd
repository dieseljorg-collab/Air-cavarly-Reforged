extends SceneTree
## Gunfire probe: how much the door-gun rounds of every aircraft (the player's crew, wingmen,
## enemy Mi-8s) cost per frame. Loads the real world, hovers south of Haimbach with the battle awake,
## then times Bullets.step for every Bullets node by hand while
##   1. every crew holds fire,
##   2. the crews fight as they would (GUNNERS FREE),
##   3. every door gun on every aircraft hoses the enemy (worst case: 50 rounds/s per M134).
##   godot --headless --fixed-fps 60 --path . --script res://tools/gunfire_probe.gd [-- frames=N near at=x,z]
## "near": hover 250 m off the nearest enemy so the player's own crew engages; "at=x,z": hover there.

var FRAMES := 300
var start := Vector3(-1187, 70, -310)
var near := false     # hover 250 m off the nearest enemy, 45 m up, so the crew engages
var world: Node3D
var heli: Helicopter
var bullets: Array = []
var step_us := 0.0
var force := false
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	OS.low_processor_usage_mode_sleep_usec = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("frames="):
			FRAMES = int(a.substr(7))
		elif a == "near":
			near = true
		elif a.begins_with("at="):
			var xz := a.substr(3).split(",")
			start = Vector3(float(xz[0]), 70.0, float(xz[1]))
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	physics_frame.connect(_tick)
	_main.call_deferred()


func _main() -> void:
	for i in 5:
		await process_frame
	heli = world.get_node("BlackHawk")
	var at := start
	var g: float = world.ground_height(at)
	var p := Vector3(at.x, g + at.y, at.z)
	var hdg := 0.0
	if near:
		var battle: Battlefield = world.get_node("Battlefield")
		var target: SoldierBrain = null
		for s in battle.soldiers:
			if s.team == SoldierBrain.ENEMY and s.alive() and (target == null or Vector2(s.pos.x, s.pos.z).length() < Vector2(target.pos.x, target.pos.z).length()):
				target = s
		world.settle_map(target.pos)
		for k in 24:
			var a := TAU * k / 24.0
			var q := target.pos + Vector3(sin(a), 0, cos(a)) * 250.0
			world.settle_map(q)
			q.y = world.ground_height(q) + 45.0
			if CombatMath.has_los(q, target.pos + Vector3.UP, battle.all_obstacles):
				p = q
				break
		var to := target.pos - p
		hdg = rad_to_deg(atan2(to.x, -to.z)) - 90.0
	heli.fm.reset(p, hdg)
	heli.fm.pos = p
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.fm.on_ground = false
	heli.global_transform = Transform3D(heli.fm.basis, p)
	heli._hover_on()
	world.settle_map(heli.global_position)
	for i in 300:
		await physics_frame
	for b in world.find_children("*", "Bullets", true, false):
		bullets.append(b)
		(b as Node).set_physics_process(false)
	print("Bullets nodes: %d" % bullets.size())
	_crews(false)
	_print("hold fire", await _measure())
	_crews(true)
	_print("gunners free", await _measure())
	force = true
	_print("every gun firing", await _measure())
	breakdown()
	quit()


func _crews(free: bool) -> void:
	for h: Helicopter in world.find_children("*", "Helicopter", true, false):
		if h.guns and h.guns.crew:
			h.guns.crew.weapons_free = free


func _tick() -> void:
	if bullets.is_empty():
		return
	if force:
		_force_fire(1.0 / 60.0)
	var t := Time.get_ticks_usec()
	for b: Bullets in bullets:
		if is_instance_valid(b):
			b.step(1.0 / 60.0)
	step_us += Time.get_ticks_usec() - t


## Every door gun on every aircraft: 50 rounds/s at the nearest live enemy soldier.
func _force_fire(dt: float) -> void:
	var battle: Battlefield = world.get_node("Battlefield")
	var targets: Array[Vector3] = []
	for s in battle.soldiers:
		if s.team != SoldierBrain.FRIENDLY and s.alive():
			targets.append(s.pos)
	if targets.is_empty():
		targets.append(heli.global_position + Vector3(300, -60, 0))
	for h: Helicopter in world.find_children("*", "Helicopter", true, false):
		if h.guns == null or h.guns.bullets == null:
			continue
		for g: DoorGunner in h.guns.guns.values():
			var n := int(50.0 * dt + _rng.randf())
			for k in n:
				var at := g.pitch_node.global_transform * g.muzzle
				var to: Vector3 = targets[_rng.randi() % targets.size()]
				var dir := (to + Vector3(_rng.randfn(0, 6), 1.0, _rng.randfn(0, 6)) - at).normalized()
				h.guns.bullets.fire(at, dir, h.fm.vel, _rng.randf() < 0.2, g.round_id, g.muzzle_velocity)


func _measure() -> Dictionary:
	step_us = 0.0
	var rounds := 0
	var t0 := Time.get_ticks_usec()
	for i in FRAMES:
		await physics_frame
		for b: Bullets in bullets:
			if is_instance_valid(b):
				rounds += b.count()
	var wall := (Time.get_ticks_usec() - t0) / 1000.0 / FRAMES
	var crew_rounds := 0
	for h: Helicopter in world.find_children("*", "Helicopter", true, false):
		if h.guns and h.guns.crew:
			for side in h.guns.crew.rounds:
				crew_rounds += int(h.guns.crew.rounds[side])
	print("    crew rounds fired so far: %d" % crew_rounds)
	return {"wall": wall, "step": step_us / 1000.0 / FRAMES, "rounds": float(rounds) / FRAMES}


func _print(label: String, m: Dictionary) -> void:
	print("  %-17s wall %6.2f ms/frame, Bullets.step %6.2f ms/frame, %5.0f rounds in flight" % [
		label, m["wall"], m["step"], m["rounds"]])


## Where a round's step goes: times each part of it over `n` sample steps near the battle.
func breakdown(n := 2000) -> void:
	var battle: Battlefield = world.get_node("Battlefield")
	var b: Bullets = bullets[0]
	var space := b.get_world_3d().direct_space_state
	var segs := []
	for i in n:
		var a := heli.global_position + Vector3(_rng.randf_range(-300, 300), _rng.randf_range(-50, 0), _rng.randf_range(-300, 300))
		segs.append([a, a + Vector3(_rng.randfn(0, 1), -0.5, _rng.randfn(0, 1)).normalized() * 14.0])
	print("  obstacles active %d / all %d, soldiers %d, vehicles %d, air targets %d" % [battle.obstacles.size(),
		battle.all_obstacles.size(), battle.soldiers.size(), battle.motor_pool.vehicles.size() if battle.motor_pool else 0,
		battle.air_targets.size()])
	var t := Time.get_ticks_usec()
	for s in segs:
		b.ground_height.call(s[1])
	print("  ground_height    %5.1f us/step" % [(Time.get_ticks_usec() - t) / float(n)])
	t = Time.get_ticks_usec()
	for s in segs:
		battle.bullet_step(s[0], s[1])
	print("  bullet_step      %5.1f us/step" % [(Time.get_ticks_usec() - t) / float(n)])
	t = Time.get_ticks_usec()
	for s in segs:
		battle.motor_pool.bullet_step(s[0], s[1])
	print("   motor_pool      %5.1f us/step" % [(Time.get_ticks_usec() - t) / float(n)])
	t = Time.get_ticks_usec()
	for s in segs:
		battle._air_step(s[0], s[1], heli.global_position)
	print("   air_step        %5.1f us/step" % [(Time.get_ticks_usec() - t) / float(n)])
	t = Time.get_ticks_usec()
	for s in segs:
		for box in battle.obstacles:
			if CombatMath.segment_hits_box(s[0], s[1], box):
				break
	print("   obstacles       %5.1f us/step" % [(Time.get_ticks_usec() - t) / float(n)])
	t = Time.get_ticks_usec()
	for s in segs:
		space.intersect_ray(PhysicsRayQueryParameters3D.create(s[0], s[1]))
	print("  intersect_ray    %5.1f us/step" % [(Time.get_ticks_usec() - t) / float(n)])

