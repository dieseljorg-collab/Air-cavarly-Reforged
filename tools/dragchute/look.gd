extends SceneTree
## Pictures of a drag chute on its aircraft, each shape by itself.
##   xvfb-run -a godot --path . --resolution 960x540 -s res://tools/dragchute/look.gd -- <folder> <shape,shape> <view,view> [aircraft]

const VIEWS := {"tail": [Vector3(-3.2, 2.9, 13.0), Vector3(0, 2.3, 7.0), 26.0], "petal": [Vector3(-1.9, 3.1, 10.6), Vector3(0, 2.6, 7.2), 26.0], "far": [Vector3(-14, 4.2, 22.0), Vector3(0.3, 2.0, 9.0), 36.0], "wide": [Vector3(-11, 9.5, 27.0), Vector3(0.0, 1.6, 12.5), 36.0], "heap": [Vector3(-5.5, 2.6, 19.0), Vector3(0, 0.8, 13.5), 36.0], "high": [Vector3(-2.6, 4.4, 14.5), Vector3(0, 3.1, 9.3), 26.0], "tside": [Vector3(-9, 2.4, 6.5), Vector3(0, 2.4, 6.5), 30.0], "dcs": [Vector3(-10.5, 3.2, 17.0), Vector3(0.6, 1.5, 6.5), 34.0], "side": [Vector3(-19, 1.6, 8.0), Vector3(0, 1.7, 8.0), 36.0], "rear": [Vector3(3.5, 2.4, 21.0), Vector3(0, 1.7, 10.0), 32.0],
	"in": [Vector3(0.9, 1.5, 7.2), Vector3(0, 1.9, 12.0), 60.0], "close": [Vector3(-3.6, 3.0, 15.5), Vector3(0.0, 1.7, 12.2), 44.0], "bay": [Vector3(-2.2, 0.35, 5.3), Vector3(-0.1, 0.95, 3.6), 32.0], "hook": [Vector3(-3.5, 0.6, 7.5), Vector3(0, 0.9, 4.5), 30.0],
	"under": [Vector3(-0.9, 0.05, 3.0), Vector3(-0.1, 1.0, 3.7), 50.0]}


func _init() -> void:
	_go.call_deferred()


func _go() -> void:
	var a := OS.get_cmdline_user_args()
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.65, 0.76)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.6
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-48, -130, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(200, 200)
	ground.material_override = StandardMaterial3D.new()
	ground.material_override.albedo_color = Color(0.32, 0.32, 0.31)
	root.add_child(ground)
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.current = true
	var h := Helicopter.new()
	h.def = AircraftDef.by_id(a[3] if a.size() > 3 else "f104")
	root.add_child(h)
	h.set_physics_process(false)
	await process_frame
	h.position = Vector3.ZERO
	h.set_process(false)
	var c: DragChute = h.drag_chute
	for s in a[1].split(","):
		if s != "packed": c.pose(s)
		for v in a[2].split(","):
			cam.fov = VIEWS[v][2]
			cam.look_at_from_position(VIEWS[v][0], VIEWS[v][1])
			for i in 3: await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_png("%s/%s_%s.png" % [a[0], s, v])
	quit()
