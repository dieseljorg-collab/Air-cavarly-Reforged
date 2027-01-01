extends SceneTree
## Makes the aircraft menu's pictures (assets/ui/aircraft/<id>.webp) from the game's models, all of them or the
## ids after "--":
## xvfb-run -a -s "-screen 0 640x480x24" godot --rendering-driver opengl3 --path . --script res://tools/aircraft_pictures.gd -- uh60 f15
## Then once: godot --headless --path . --import

const SIZE := Vector2i(560, 280)
const FROM := Vector3(-0.78, 0.26, -1.0)      # ahead of it on its left, a little above


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var ids := Array(OS.get_cmdline_user_args())
	if ids.is_empty():
		ids = AircraftDef.ORDER
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(AircraftPictures.DIR))
	# drawn at twice the size and scaled down; nothing is drawn while the models load
	RenderingServer.render_loop_enabled = false
	var vp := SubViewport.new()
	vp.size = SIZE * 2
	vp.transparent_bg = true
	vp.own_world_3d = true
	vp.msaa_3d = Viewport.MSAA_4X
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	root.add_child(vp)
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(0.72, 0.8, 0.95)
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.25
	var we := WorldEnvironment.new()
	we.environment = env
	vp.add_child(we)
	for l: Array in [[Vector3(-38, -150, 0), Color(1.0, 0.93, 0.82), 2.0], [Vector3(-12, 60, 0), Color(1.0, 0.75, 0.5), 1.1]]:
		var sun := DirectionalLight3D.new()
		sun.rotation_degrees = l[0]
		sun.light_color = l[1]
		sun.light_energy = l[2]
		vp.add_child(sun)
	var cam := Camera3D.new()
	cam.projection = Camera3D.PROJECTION_ORTHOGONAL
	cam.far = 400.0
	vp.add_child(cam)
	cam.look_at_from_position(FROM.normalized() * 150.0, Vector3.ZERO)
	for id: String in ids:
		var def := AircraftDef.by_id(id)
		var model := (load(def.model_path) as PackedScene).instantiate() as Node3D
		vp.add_child(model)
		for n in def.hide_nodes:
			var h := model.find_child(n, true, false) as Node3D
			if h: h.visible = false
		for n in model.find_children("*", "Node3D", true, false):
			if String(n.name).contains("Flash") or String(n.name).contains("Blur"):
				(n as Node3D).visible = false
		_fit(cam, model)
		await process_frame
		RenderingServer.render_loop_enabled = true
		for i in 3:
			await process_frame
		RenderingServer.render_loop_enabled = false
		var img := vp.get_texture().get_image()
		img.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_LANCZOS)
		img.save_webp(AircraftPictures.DIR + id + ".webp", true, 0.9)
		print("made ", id)
		model.free()
	quit()


## Everything that shows, in the middle of the picture and as large as it goes.
func _fit(cam: Camera3D, model: Node3D) -> void:
	var box := Rect2()
	var first := true
	var inv := cam.global_basis.inverse()
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		for s in m.mesh.get_surface_count():
			for v: Vector3 in m.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var q := inv * (m.global_transform * v)
				if first:
					box = Rect2(q.x, q.y, 0, 0)
					first = false
				box = box.expand(Vector2(q.x, q.y))
	var c := box.get_center()
	cam.global_position = FROM.normalized() * 150.0 + cam.global_basis.x * c.x + cam.global_basis.y * c.y
	cam.size = maxf(box.size.y, box.size.x * SIZE.y / SIZE.x) * 1.04      # its height
