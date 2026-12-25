extends SceneTree
## Pictures of the crew fit, wounded and dead in their seats:
##   xvfb-run godot --path . --rendering-method gl_compatibility --script res://tools/crew_shots.gd -- <out folder> [aircraft ...]

var cam: Camera3D


func _initialize() -> void:
	_main.call_deferred()


func _clear() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1, 1, 1, 0)
	return m


func _main() -> void:
	var args := OS.get_cmdline_user_args()
	var out: String = args[0] if args.size() > 0 else "/tmp/shots"
	DirAccess.make_dir_recursive_absolute(out)
	root.size = Vector2i(900, 700)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.7, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.8
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 150, 0)
	root.add_child(sun)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.fov = 45.0
	root.add_child(cam)
	cam.current = true
	for id in (args.slice(1) if args.size() > 1 else ["uh60"]):
		var h := Helicopter.new()
		h.def = AircraftDef.by_id(id)
		root.add_child(h)
		h.fm.ground_height = func(_p: Vector3) -> float: return 0.0
		for n in h.model.find_children("*", "MeshInstance3D", true, false):       # look in through the glass
			for s in (n as MeshInstance3D).mesh.get_surface_count():
				var m := (n as MeshInstance3D).get_active_material(s) as BaseMaterial3D
				if m and m.transparency != BaseMaterial3D.TRANSPARENCY_DISABLED:
					(n as MeshInstance3D).set_surface_override_material(s, _clear())
		for state in ["fit", "wounded", "dead"]:
			for z: HeliDamageModel.Zone in h.damage.zones:
				if z.system == "crew" and state != "fit":
					h.damage.damage_zone(z, z.max_hp * (0.5 if state == "wounded" else 2.0))
			for i in 110:
				await process_frame
			for z: HeliDamageModel.Zone in h.damage.zones:
				if z.system != "crew":
					continue
				var c := h.global_transform * z.center
				var side := signf(z.center.x) if absf(z.center.x) > 0.1 else 1.0
				# from the middle of the aircraft, cutting away what stands in front of him
				var gunner := z.id.begins_with("gunner")
				var from := c + (Vector3(-side * 0.25, 0.3, 1.6) if gunner else Vector3(-side * 1.5, 0.45, -1.1))
				cam.near = 1.1 if gunner else 1.15
				cam.look_at_from_position(from, c, Vector3.UP)
				await process_frame
				await process_frame
				root.get_texture().get_image().save_png("%s/%s_%s_%s.png" % [out, id, z.id, state])
		h.queue_free()
		await process_frame
	quit()
