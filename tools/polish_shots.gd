extends SceneTree
## Close looks at an aircraft and its full cockpit in the game's light, without a map, for finding gaps, corners and
## loose parts. Writes /tmp/shots/<id>_<view>.png:
##   eye        what the pilot sees; e00 .. e23 the same in 12 tiles, enlarged (row, column), h00 .. from a raised, shifted head
##   o_...      from outside
##   look,yaw,pitch,field[,right,up,back]   any other look from the pilot's eye, degrees and metres; "open" before it opens the canopy
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --resolution 1280x720 --script res://tools/polish_shots.gd -- mig29 [views]
var id := "mig29"
var only: Array = []
var cam: Camera3D


func _initialize() -> void:
	_go.call_deferred()


func _save(nm: String) -> void:
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s_%s.png" % [id, nm])


func _wants(nm: String) -> bool:
	return only.is_empty() or nm in only


func _go() -> void:
	only = Array(OS.get_cmdline_user_args())
	if not only.is_empty(): id = only.pop_front()
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	root.get_viewport().msaa_3d = Viewport.MSAA_2X
	var def := AircraftDef.by_id(id)
	var model := (load(def.model_path) as PackedScene).instantiate() as Node3D
	root.add_child(model)
	CanopyGlass.fit(model)
	if OS.get_environment("PLAIN") == "":
		var small := AircraftDetails.fit(model, def.model_path)
		if small: small.finish()
		SunGlint.fit(model, def.model_path)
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
	if _wants("eye"):
		_look(def.cockpit_eye, 0, -8, 62)
		await _save("eye")
	for r in 3:
		for c in 4:
			for h in 2:
				var nm := "%s%d%d" % ["eh"[h], r, c]
				if _wants(nm):
					_look(def.cockpit_eye + (Vector3.ZERO if h == 0 else Vector3(0.10, 0.07, -0.10)), 36 - c * 24, 8 - r * 14, 15)
					await _save(nm)
	if "open" in only and ap and ap.has_animation("Canopy_Open"):
		ap.play("Canopy_Open"); ap.seek(ap.get_animation("Canopy_Open").length, true); ap.pause()
	for nm: String in only:
		if not nm.begins_with("look,"): continue
		var q := nm.split_floats(",")
		q.resize(7)
		_look(def.cockpit_eye + Vector3(q[4], q[5], q[6]), q[1], q[2], q[3])
		await _save(nm.replace(",", "_"))
	if pit: pit.visible = false
	for h in hidden: h.visible = true
	var eye := def.cockpit_eye
	for v: Array in [["o_front", Vector3(-7.5, 1.6, -12.5), Vector3(0, 0.0, -1), 40], ["o_rear", Vector3(-8, 3.2, 12), Vector3(0, 0, 1.0), 42], ["o_canopy", eye + Vector3(-2.7, 0.7, -2.3), eye + Vector3(0, -.1, 0), 46],
			["o_nose", eye + Vector3(-3.2, 0.2, -4.6), eye + Vector3(0, -.8, -1.6), 48], ["o_side", Vector3(-17, 2.5, 0), Vector3(0, 2, 0), 46], ["o_under", Vector3(-5, -1.5, -8), Vector3(0, 1.4, 0.5), 50], ["o_top", Vector3(-6, 13, 6), Vector3(0, 2, 0), 50], ["o_tail", Vector3(-3.6, 3.6, 13), Vector3(0, 1.8, 5), 46]]:
		if _wants(v[0]):
			cam.position = v[1]
			cam.fov = v[3]
			cam.look_at(v[2])
			await _save(v[0])
	quit()


func _look(from: Vector3, yaw: float, pitch: float, fov: float) -> void:
	cam.position = from
	cam.rotation_degrees = Vector3(pitch, yaw, 0)
	cam.fov = fov
