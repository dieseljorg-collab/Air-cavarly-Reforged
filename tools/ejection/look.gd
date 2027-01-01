extends SceneTree
## Close-up pictures of the real seats and crew in the player's jets.
##   xvfb-run -a godot --path . --resolution 900x600 -s tools/ejection/look.gd -- <folder> <jet,jet> <view,view> [open]
## Views: front, side, top, left34, right34, rear, in (the pilot's own eye, CrewSeats shown).

const VIEWS := {
	"side": [Vector3(3.2, 0.1, 0.1), Vector3(0, -0.15, 0.1), 32.0], "left34": [Vector3(-1.9, 0.7, -2.0), Vector3(0, -0.2, 0.05), 32.0],
	"right34": [Vector3(1.7, 1.1, -1.5), Vector3(0, -0.25, 0.05), 34.0], "top": [Vector3(0.0, 3.0, -0.3), Vector3(0, 0, 0.15), 30.0],
	"front": [Vector3(0.0, 0.5, -3.4), Vector3(0, -0.1, 0), 22.0], "rear": [Vector3(1.3, 0.9, 2.4), Vector3(0, -0.1, 0.3), 32.0],
	"close": [Vector3(1.6, 0.35, -1.9), Vector3(0, -0.5, -0.5), 32.0],
	"far": [Vector3(9, 2.5, -8), Vector3(0, -0.8, 1), 32.0]}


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
	sun.rotation_degrees = Vector3(-48, 150, 0)
	sun.light_energy = 1.3
	sun.shadow_enabled = true
	root.add_child(sun)
	var cam := Camera3D.new()
	cam.near = 0.03
	root.add_child(cam)
	cam.current = true
	for id in a[1].split(","):
		var h := Helicopter.new()
		h.def = AircraftDef.by_id(id)
		root.add_child(h)
		h.set_physics_process(false)
		await process_frame
		if a.has("open"):
			for n: String in h.def.ejection["canopy"]:
				(h.model.find_child(n, true, false) as Node3D).visible = false
		for m in h.crew_seats.men.size():
			var man := h.crew_seats.men[m]
			var bone := man.skel.find_bone("head")
			var at := h.global_transform.affine_inverse() * man.skel.global_transform * man.skel.get_bone_global_pose(bone)
			print(id, " head ", at.origin, " eye ", h.def.cockpit_eye)
		for v in a[2].split(","):
			var e := h.global_transform * (h.def.cockpit_eye * Vector3(0.0 if v in ["front", "top", "far"] else 1.0, 1, 1))
			cam.fov = VIEWS[v][2]
			cam.look_at_from_position(e + VIEWS[v][0], e + VIEWS[v][1], Vector3.FORWARD if v == "top" else Vector3.UP)
			for i in 3:
				await process_frame
			await RenderingServer.frame_post_draw
			root.get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [a[0], id, v], 0.92)
		h.free()
	quit()
