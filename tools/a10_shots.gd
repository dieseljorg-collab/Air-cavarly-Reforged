extends SceneTree
## Pictures of the A-10 cockpit: xvfb-run godot --path . -s tools/a10_shots.gd -- [view ...]
## Views: name, or name=yaw,pitch,fov (degrees; yaw left positive). Saved to /tmp/shots/a10_<name>.png
## plan_left, plan_right: a side console from straight above, to lay beside a drawing.

const VIEWS := {
	"front": Vector3(0, -22, 72), "panel": Vector3(0, -27, 46), "left": Vector3(52, -48, 62), "right": Vector3(-52, -48, 62),
	"armament": Vector3(12, -30, 26), "engine": Vector3(-13, -29, 26), "pedestal": Vector3(0, -48, 34), "hud": Vector3(0, -4, 60),
	"left_aft": Vector3(75, -62, 55), "right_aft": Vector3(-75, -62, 55), "seat": Vector3(180, -20, 80), "wide": Vector3(0, -14, 100),
}


func _initialize() -> void:
	_run()


func _run() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	root.size = Vector2i(2000, 1125)
	root.content_scale_size = Vector2i(2000, 1125)
	await process_frame
	var ramp := A10Ramp.new()
	root.add_child(ramp)
	ramp.sun.shadow_enabled = true
	ramp.sun.directional_shadow_max_distance = 8.0
	ramp.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	var pit := A10Cockpit.new()
	root.add_child(pit)
	await process_frame
	var sys := A10Systems.new()
	sys.setup(pit.items)
	var scr := A10Screens.new()
	root.add_child(scr)
	scr.build(sys, pit)
	scr.tv_cam.look_at_from_position(Vector3(0, -1.2, -3), Vector3(26, -1.0, -940))
	scr.tv_cam.fov = 1.6
	var live := OS.get_environment("A10_LIVE") != ""      # engines running, everything on
	if live:
		sys.warm_start()
		for k in 60 * 60: sys.step(1.0 / 60.0)
	if OS.get_environment("A10_SET") != "":               # more switches: id=setting,id=setting
		for kv in OS.get_environment("A10_SET").split(","):
			if "=" in kv: sys.sw[kv.get_slice("=", 0)] = kv.get_slice("=", 1).to_float()
			else: sys.press(kv)
		for k in 60 * 40: sys.step(1.0 / 60.0)
	if OS.get_environment("A10_NIGHT") != "":
		ramp.set_night(true)
	var cam := Camera3D.new()
	cam.near = 0.03
	root.add_child(cam)
	cam.position = pit.eye
	var want := OS.get_cmdline_user_args()
	for w in (want if want.size() else PackedStringArray(["front", "left", "right"])):
		var v: Vector3 = VIEWS.get(w.get_slice("=", 0), Vector3(0, -20, 60))
		if "=" in w:
			var n := w.get_slice("=", 1).split_floats(",")
			v = Vector3(n[0], n[1], n[2])
		cam.rotation_degrees = Vector3(v.y, v.x, 0)
		cam.projection = Camera3D.PROJECTION_PERSPECTIVE
		cam.position = pit.eye
		cam.fov = v.z
		if w.begins_with("plan"):             # a console from straight above, the nose to the left
			cam.set_orthogonal(0.74, 0.01, 3.0)
			cam.position = Vector3(-0.43 if w == "plan_left" else 0.43, 0.64, 0.62)
			cam.rotation_degrees = Vector3(-90, 0, -90)
		for i in 8:
			sys.step(1.0 / 60.0)
			pit.circuits = sys.circuits()
			pit.body.set_shader_parameter("flood", Vector3(1.0, 0.86, 0.62) * sys.flood() * 0.4)
			pit.pose(sys.sw, sys.val, sys.lit, 0.0)
			scr.step(0.2)
			ramp.show_lights(A10Effects.lights(sys))
			await process_frame
		root.get_texture().get_image().save_png("/tmp/shots/a10_%s.png" % w.get_slice("=", 0))
	quit()
