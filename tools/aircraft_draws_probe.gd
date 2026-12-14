extends SceneTree
## Draw calls one aircraft costs at a range of distances from the camera (needs the renderer):
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . \
##       --resolution 1280x720 --script res://tools/aircraft_draws_probe.gd [-- quality=medium]
## Puts an enemy Mi-8 (AI off) ahead of the chase camera at each distance and counts what it adds.

var world: Node3D


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("quality="):
			GameSettings.graphics_id = a.substr(8)
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _draws(frames := 4) -> Vector2:
	var d := 0.0
	var p := 0.0
	for i in frames:
		await process_frame
		d += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		p += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	return Vector2(d, p) / frames


func _main() -> void:
	for i in 10:
		await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var wing: EnemyAirWing = world.get_node("EnemyAir")
	wing.process_mode = Node.PROCESS_MODE_DISABLED
	var enemy: Helicopter = null
	for c in wing.crews:
		if c.heli:
			enemy = c.heli
			break
	for c in wing.crews:
		if c.heli and c.heli != enemy:
			c.heli.visible = false
	enemy.process_mode = Node.PROCESS_MODE_DISABLED
	var cam := root.get_viewport().get_camera_3d()
	for i in 30:
		await process_frame
	print("quality %s" % GameSettings.graphics_id)
	for dist in [1200.0, 600.0, 400.0, 340.0, 300.0, 200.0, 120.0, 60.0]:
		var fwd := -cam.global_basis.z
		fwd.y = 0.0
		fwd = fwd.normalized()
		var at: Vector3 = cam.global_position + fwd * dist
		at.y = world.ground_height(at) + 40.0
		enemy.global_transform = Transform3D(Basis(Vector3.UP, randf() * TAU), at)
		enemy.visible = true
		var on := await _draws()
		enemy.visible = false
		var off := await _draws()
		print("  Mi-8 at %5.0f m: +%4d draw calls, +%6d triangles" % [dist, int(on.x - off.x), int(on.y - off.y)])
	quit()
