extends SceneTree
## Looks all over a jet's full cockpit from the pilot's seat, in the game's light and without a map.
## Without views: /tmp/shots/<id>_t/<seat>_<up>_<side>_<0|1>.png, enlarged tiles, each taken twice half a millimetre apart,
## so that tools/pits/flicker.py finds faces that lie in one plane. Views: name,yaw,pitch,field[,right,up,back] ->
## /tmp/shots/<id>_s_<name>.png. "hull": the aircraft's own triangles for tools/pits/hidden.py -> /tmp/hull_<id>.bin
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --resolution 1280x720 --script res://tools/pits/look.gd -- mig29 [views]
var id := "mig29"
var only: Array = []
var cam: Camera3D


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	only = Array(OS.get_cmdline_user_args())
	if not only.is_empty(): id = only.pop_front()
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	root.get_viewport().msaa_3d = Viewport.MSAA_2X
	var def := AircraftDef.by_id(id)
	var model := (load(def.model_path) as PackedScene).instantiate() as Node3D
	root.add_child(model)
	CrewSeats.clear_plain(model, def)        # the game puts its own seats and crew in, hidden in the cockpit view
	CanopyGlass.fit(model)
	var ap := model.find_child("AnimationPlayer", true, false) as AnimationPlayer
	var hidden: Array[Node3D] = []
	for n in def.full_pit_hides + Array(def.cockpit_hide):
		var h := model.find_child(n, true, false) as Node3D
		if h: hidden.append(h)
	var pit: PitModel
	if FullPit.fitted(def):
		pit = PitModel.new() if def.full_pit != "a10" else A10PitModel.new()
		root.add_child(pit)
		pit.setup(def.full_pit, load(PitModel.model_path(def.full_pit)), load(PitModel.art_path(def.full_pit)))
		pit.light(Vector3.ZERO, Vector3(0.62, 1.0, 0.72))
		pit.flush()
		if pit.screens:
			var dark := StandardMaterial3D.new()
			dark.albedo_color = Color(0.02, 0.05, 0.03)
			pit.screens.material_override = dark
	var w: Node3D = load("res://scripts/world.gd").new()
	w._environment()
	var sb := OS.get_environment("SUN_BIAS")
	if sb != "": (w.get_node("Sun") as DirectionalLight3D).shadow_normal_bias = float(sb)
	for c in w.get_children():
		w.remove_child(c)
		if c is WorldEnvironment: (c as WorldEnvironment).environment.fog_enabled = false
		root.add_child(c)
	cam = Camera3D.new()
	cam.near = 0.03
	cam.far = 200.0
	root.add_child(cam)
	cam.current = true
	if ap and ap.has_animation("Gear_Up"):
		ap.play("Gear_Up"); ap.seek(ap.get_animation("Gear_Up").length, true); ap.pause()
	for i in 6: await process_frame
	for h in hidden: h.visible = false
	cam.near = 0.05
	cam.far = 14000.0
	if only == ["hull"]:
		_hull(model, def)
		quit()
		return
	if only.size() > 0:
		for v: String in only:
			var q := v.split(",")
			var off := Vector3(float(q[4]), float(q[5]), float(q[6])) if q.size() > 6 else Vector3.ZERO
			_look(def.cockpit_eye + off, float(q[1]), float(q[2]), float(q[3]))
			for i in 3: await process_frame
			root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s_s_%s.png" % [id, q[0]])
		quit()
		return
	var out := "/tmp/shots/%s_t" % id
	DirAccess.make_dir_recursive_absolute(out)
	var eyes := {"m": def.cockpit_eye}
	if id == "su24": eyes["n"] = def.cockpit_eye + Vector3(0.66, 0, 0)
	for e: String in eyes:
		for p: int in [14, -12, -38, -64]:
			for y: int in ([40, 0, -40] if p != -64 else [55, 0, -55]) if absi(p) < 30 else [70, 35, 0, -35, -70]:
				var lo := 0
				for q in 2:
					_look(eyes[e] + Vector3(0.0004, 0.0003, 0.0002) * q, y, p, 30)
					for i in 3: await process_frame
					root.get_viewport().get_texture().get_image().save_png("%s/%s_%02d_%02d_%d.png" % [out, e, 64 + p, 70 - y, q])
	quit()


func _look(from: Vector3, yaw: float, pitch: float, fov: float) -> void:
	cam.position = from
	cam.rotation_degrees = Vector3(pitch, yaw, 0)
	cam.fov = fov


func _hull(model: Node3D, def: AircraftDef) -> void:
	var out := PackedFloat32Array([def.cockpit_eye.x, def.cockpit_eye.y, def.cockpit_eye.z])
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not m.is_visible_in_tree(): continue
		for s in m.mesh.get_surface_count():
			var mt := m.mesh.surface_get_material(s)
			var nm := (m.name + (mt.resource_name if mt else "")).to_lower()
			if "glass" in nm or "hud" in nm: continue
			var a := m.mesh.surface_get_arrays(s)
			var v: PackedVector3Array = a[0]
			for i: int in a[12]:
				var p := m.global_transform * v[i]
				out.append_array([p.x, p.y, p.z])
	var f := FileAccess.open("/tmp/hull_%s.bin" % id, FileAccess.WRITE)
	f.store_buffer(out.to_byte_array()); f.close()
