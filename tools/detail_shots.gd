extends SceneTree
## Aircraft in the game on the Germany map, as AircraftDetails, CanopyGlass and SunGlint show them, one after the other:
## the cockpit view, and from outside close by with the sun in the glass. Writes /tmp/shots/detail_<id>_<view>.png.
##   xvfb-run -a -s "-screen 0 1280x720x24" godot --fixed-fps 60 --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/detail_shots.gd -- uh60 [f16 ...]
## Drawing is off while it waits (it needs --fixed-fps 60 then; no GPU particles in these pictures).
var world: Node3D


func _initialize() -> void:
	_main.call_deferred()


func _wait(n: int) -> void:
	RenderingServer.render_loop_enabled = false
	for i in n:
		await process_frame
	RenderingServer.render_loop_enabled = true


func _save(nm: String) -> void:
	for i in 5:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/detail_%s.png" % nm)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	GameSettings.ensure_loaded()
	for id in OS.get_cmdline_user_args():
		GameSettings.aircraft_id = id
		world = load("res://scenes/main.tscn").instantiate()
		root.add_child(world)
		await _wait(40)
		var h: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
		var cam: HeliCamera = world.find_children("*", "HeliCamera", true, false)[0]
		var ui := h.controls as CanvasItem
		if ui: ui.visible = false
		cam.cycle_view()
		await _wait(20)
		await _save(id + "_seat")
		cam.cycle_view(); cam.cycle_view()
		cam.set_process(false)
		var details := h.model.get_node("AircraftDetails") as AircraftDetails
		details.finish()
		print(id, " ", h.def.id, " joined ", AircraftJoin.of(h.model).joined(), " details ", details.shown.size())
		# from where the front of the cockpit glass mirrors the sun
		var x := h.global_transform
		var eye := x * (h.def.cockpit_eye + Vector3(0, 0.1, -0.3))
		var sun := (world.get_node("Sun") as Node3D).global_basis.z
		var best := Vector3.ZERO
		var most := -1.0
		for a in 24:
			var d := Vector3.FORWARD.rotated(Vector3.UP, TAU * a / 24.0) + Vector3.UP * 0.25
			var p := eye + d.normalized() * 4.6
			var s: float = 0.0
			for g: Array in (h.model.get_node("SunGlint") as SunGlint)._groups[0]:
				var inv := (g[0] as Node3D).global_transform.affine_inverse()
				s = maxf(s, SunGlint.mirrored(g[1], g[2], g[3], g[4], (inv.basis * sun).normalized(), inv * p)[0])
			s += 0.3 * (x.basis.inverse() * d).normalized().dot(Vector3(-0.6, 0, -0.8))
			if s > most:
				most = s
				best = p
		cam.global_position = best
		cam.near = 0.1
		cam.fov = 50.0
		cam.look_at(eye)
		await _wait(6)
		await _save(id + "_sun")
		world.queue_free()
		await process_frame
		await process_frame
	quit()
