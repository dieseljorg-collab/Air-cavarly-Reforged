extends SceneTree
## Pictures of the flying screen with its buttons, in the air (writes /tmp/shots/hud_<id>_<view>.png):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/hud_screenshots.gd -- uh60 [chase cockpit radar list menu edit]
## radar = with CHAFF and JAM out, list = the weapon list open, edit = the layout editor.
var world: Node3D
var cam: HeliCamera
var heli: Helicopter
var tc: TouchControls


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false
	var args := OS.get_cmdline_user_args()
	GameSettings.aircraft_id = args[0] if not args.is_empty() else "uh60"
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _view(mode: int) -> void:
	cam.mode = mode as HeliCamera.Mode
	if mode == HeliCamera.Mode.COCKPIT: cam.look_to(0.0, deg_to_rad(-10.0), 74.0)
	for i in 60:
		cam._process(0.1)
		world.get_node("FullPit")._physics_process(0.05)
		await process_frame
	heli._update_hud()


func _save(what: String) -> void:
	for i in 4: await process_frame
	tc.message = ""
	tc.queue_redraw()
	await process_frame
	await process_frame
	var f := "/tmp/shots/hud_%s_%s.png" % [heli.def.id, what]
	root.get_viewport().get_texture().get_image().save_png(f)
	print("saved ", f)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 10: await process_frame
	heli = world.get_node("BlackHawk")
	for c in world.get_children():
		if c is HeliCamera: cam = c
	tc = heli.controls
	tc.set_tilt(true)
	tc.tilt_available = true
	heli.set_physics_process(false)
	var fm := heli.fm
	fm.engine_on = true
	fm.rpm = 1.0
	if heli.def.plane:
		heli.wings().start_flying(fm.pos + Vector3(900, 400, 200), 40.0, 150.0)
		heli.gear_target = 1.0
	else:
		fm.pos += Vector3(300, 60, 100)
		fm.vel = Vector3(20, 0, 10)
		fm.on_ground = false
	heli.global_transform = Transform3D(fm.basis, fm.pos)
	tc.collective = 0.6
	world.settle_map(heli.global_position)
	var want := Array(OS.get_cmdline_user_args()).slice(1)
	if want.is_empty(): want = ["chase", "cockpit"]
	for w: String in want:
		await _view(HeliCamera.Mode.COCKPIT if w == "cockpit" else HeliCamera.Mode.CHASE)
		if w == "radar":
			for id: String in ["chaff", "jam"]:
				heli._radar_button(id, heli.radar.has_jammer if id == "jam" else heli.radar.chaff_capacity > 0, {"label": id.to_upper(), "count": 30 if id == "chaff" else -1, "hue": Color(0.35, 0.72, 1.0)})
		if w == "menu": tc._open_menu()
		if w == "list": tc.arms_open = true
		if w == "edit": 
			var e := LayoutEditor.new()
			e.page = tc.craft
			e.gone = tc.hidden_buttons
			tc.get_parent().add_child(e)
		await _save(w)
		tc.menu_open = false
	quit()
