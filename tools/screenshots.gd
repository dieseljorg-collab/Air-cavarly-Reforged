extends SceneTree
## Screenshots of the map from set spots, with draw-call counts (writes /tmp/shots/*.png):
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/screenshots.gd
var world: Node3D
var cam: Camera3D

func _initialize() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()

func _shot(pos: Vector3, look: Vector3, name: String, frames := 30) -> void:
	cam.global_position = pos
	cam.look_at(look, Vector3.UP)
	for i in frames:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/shots/%s.png" % name)
	print("saved %s: %d draw calls, %d k primitives, %d objects" % [name,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000,
		RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_OBJECTS_IN_FRAME)])

func _main() -> void:
	for i in 5:
		await process_frame
	var hc: Camera3D = null
	for c in world.get_children():
		if c is Camera3D:
			hc = c
	hc.set_process(false)
	cam = hc
	var t: Terrain = world.terrain
	await _shot(Vector3(-40, 25, 60), Vector3(10, 0, -120), "fob_to_objective")
	await _shot(Vector3(300, 220, 400), Vector3(0, 0, -200), "overview_base")
	var q := Vector3(1150, 0, -420)
	await _shot(Vector3(1030, t.height(1030, -320) + 60, -300), q, "village_qalat")
	await _shot(Vector3(-600, t.height(-600, 560) + 40, 420), Vector3(-500, -6, 560), "river_bridge")
	await _shot(Vector3(0, 400, 600), Vector3(0, 100, -1500), "panorama_north")
	await _shot(Vector3(1150, t.height(1150, -1100) + 30, -1080), Vector3(1300, t.height(1300, -1250), -1250), "hill_outpost")
	await _shot(Vector3(1130, t.height(1130,-400) + 2.0, -390), Vector3(1170, t.height(1170,-440) + 2, -450), "village_street")
	await _shot(Vector3(-200, t.height(-200, -700) + 40, -650), Vector3(-300, t.height(-300, -900), -900), "forest_low")
	await _shot(Vector3(0, 6, 20), Vector3(0, 3, -50), "chase_on_pad")
	quit()
