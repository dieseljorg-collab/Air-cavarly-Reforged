extends SceneTree
## Pictures of the crew in their seats, each man by himself and the view from the cockpit:
##   xvfb-run -a godot --path . --rendering-method gl_compatibility --fixed-fps 30 --script res://tools/crew_shots.gd -- <out folder> [aircraft ...] [wounded] [dead] [alone] [eyes]
## <id>_<man>_<state>.png: from the front quarter and from the side, side by side. alone: the man without the aircraft.
## eyes: from the pilot's seat and from behind each door gun as well.

const SIZE := Vector2i(560, 620)
var cam: Camera3D


func _initialize() -> void:
	_main.call_deferred()


func _shot() -> Image:
	await process_frame
	await process_frame
	return root.get_texture().get_image()


func _main() -> void:
	var args := Array(OS.get_cmdline_user_args())
	var out: String = args.pop_front() if not args.is_empty() else "/tmp/shots"
	DirAccess.make_dir_recursive_absolute(out)
	var states := ["fit"]
	for s: String in ["wounded", "dead"]:
		if args.has(s):
			args.erase(s)
			states.append(s)
	var alone := args.has("alone")
	args.erase("alone")
	var eyes := args.has("eyes")
	args.erase("eyes")
	root.size = SIZE
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.7, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color.WHITE
	env.environment.ambient_light_energy = 0.6
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-35, 150, 0)
	root.add_child(sun)
	cam = Camera3D.new()
	cam.fov = 40.0
	root.add_child(cam)
	cam.current = true
	for id: String in (args if not args.is_empty() else ["uh60"]):
		var h := Helicopter.new()
		h.def = AircraftDef.by_id(id)
		root.add_child(h)
		h.fm.ground_height = func(_p: Vector3) -> float: return 0.0
		if alone:
			for m: MeshInstance3D in h.model.find_children("*", "MeshInstance3D", true, false):
				if not String(m.name).begins_with("Man"):
					m.layers = 0
		for state: String in states:
			for z: HeliDamageModel.Zone in h.damage.zones:
				if z.system == "crew" and state != "fit":
					h.damage.damage_zone(z, z.max_hp * (0.5 if state == "wounded" else 2.0))
			cam.global_position = h.global_position + Vector3(0, 2, -4)
			for i in (10 if state == "fit" else 110):
				await process_frame
			for m: CrewMan in h.crew_men:
				var at := m.skel.global_transform * Vector3(0, 1.22, 0.15)
				var facing := m.skel.global_transform.basis
				var inward := -signf(m.skel.position.x) if absf(m.skel.position.x) > 0.1 else 1.0
				if m.gunner:
					inward = 1.0
				var sheet := Image.create(SIZE.x * 2, SIZE.y, false, Image.FORMAT_RGB8)
				var k := 0
				for from: Vector3 in [Vector3(0.62, 0.35, 1.0), Vector3(1.0, 0.12, 0.05)]:
					var way := facing * from if m.gunner else Vector3(inward * from.x, from.y, -from.z)
					cam.near = 1.25
					cam.look_at_from_position(at + way.normalized() * 2.0, at, Vector3.UP)
					var im: Image = await _shot()
					im.convert(Image.FORMAT_RGB8)
					sheet.blit_rect(im, Rect2i(Vector2i.ZERO, SIZE), Vector2i(SIZE.x * k, 0))
					k += 1
				sheet.save_png("%s/%s_%s_%s.png" % [out, id, String(m.name).trim_prefix("Crew").trim_prefix("_"), state])
			if eyes:
				var f := cam.fov
				cam.fov = 75.0
				cam.near = 0.05
				var hide := h.model.find_child(h.def.cockpit_hide[0], true, false) as Node3D if not h.def.cockpit_hide.is_empty() else null
				if hide:
					hide.visible = false
					cam.look_at_from_position(h.model.global_transform * h.def.cockpit_eye, h.model.global_transform * (h.def.cockpit_eye + Vector3(0, -0.75, -1.0)))
					(await _shot()).save_png("%s/%s_eyes_%s.png" % [out, id, state])
					hide.visible = true
				cam.cull_mask &= ~DoorGunner.BODY_HIDDEN_LAYER
				for side: String in h.guns.guns:
					var g: DoorGunner = h.guns.guns[side]
					g.set_first_person(true)
					cam.global_transform = g.eye_transform()
					(await _shot()).save_png("%s/%s_gun%s_%s.png" % [out, id, side, state])
					g.set_first_person(false)
				cam.fov = f
		h.queue_free()
		await process_frame
	quit()
