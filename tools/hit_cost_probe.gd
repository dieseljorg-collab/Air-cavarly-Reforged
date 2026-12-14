extends SceneTree
## What a round hitting an aircraft costs (hit zones, armour, the hole it leaves): fires rounds
## at an enemy Mi-8 and at the player's aircraft and times Helicopter.take_round, first hits on a
## mesh (its triangles are read back and built) apart from later ones.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . \
##       --resolution 1280x720 --script res://tools/hit_cost_probe.gd

var world: Node3D
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _main() -> void:
	for i in 10:
		await process_frame
	var wing: EnemyAirWing = world.get_node("EnemyAir")
	wing.process_mode = Node.PROCESS_MODE_DISABLED
	var enemy: Helicopter = wing.crews[0].heli
	await _fire_at("enemy Mi-8", enemy, "762x51")
	await _fire_at("player UH-60 (cold)", world.get_node("BlackHawk"), "127x108")
	var h2: Helicopter = world.get_node("BlackHawk")
	h2.fx.repaired()
	for i in 900:
		await process_frame     # DamageMarks.warm() runs while the aircraft sits near the camera
	await _fire_at("player UH-60 (after 15 s near the camera)", h2, "127x108")
	quit()


func _fire_at(label: String, h: Helicopter, rid: String) -> void:
	_rng.seed = 5
	var c := h.aim_point()
	var times: Array[float] = []
	var hits := 0
	var worst := 0.0
	for i in 300:
		var dir := Vector3(_rng.randfn(0, 1), _rng.randf_range(-0.4, 0.4), _rng.randfn(0, 1)).normalized()
		var target := c + Vector3(_rng.randf_range(-6, 6), _rng.randf_range(-1.5, 1.5), _rng.randf_range(-6, 6))
		var a := target - dir * 12.0
		var t := Time.get_ticks_usec()
		var r: Dictionary = h.take_round(a, dir, 1.0, 16.0, rid, 700.0)
		var us := float(Time.get_ticks_usec() - t)
		times.append(us)
		worst = maxf(worst, us)
		if r["hit"]:
			hits += 1
		if i % 30 == 29:
			await process_frame
	var first := 0.0
	var last := 0.0
	for i in 50:
		first += times[i] / 50.0
		last += times[times.size() - 1 - i] / 50.0
	print("%s: %d of 300 rounds hit; first 50 %.0f us each, last 50 %.0f us each, worst %.1f ms, marks %d" % [
		label, hits, first, last, worst / 1000.0, h.fx.marks.count() if h.fx and h.fx.marks else -1])
