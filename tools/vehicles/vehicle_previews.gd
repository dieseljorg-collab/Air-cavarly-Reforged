extends SceneTree
## Studio previews of the ground vehicle models (writes /tmp/shots/vehicle_*.png):
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x900 --script res://tools/vehicles/vehicle_previews.gd
const KINDS := ["gun_truck", "matv", "technical", "brdm2", "btr70"]
var cam: Camera3D


func _initialize() -> void:
	var w := Node3D.new()
	root.add_child(w)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.62, 0.7, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.62, 0.66, 0.72)
	env.environment.ambient_light_energy = 0.7
	env.environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	w.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	w.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(200, 200)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.58, 0.5, 0.38)
	ground.material_override = gm
	w.add_child(ground)
	cam = Camera3D.new()
	cam.fov = 40
	w.add_child(cam)
	_main.call_deferred(w)


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/vehicle_%s.png" % name)
	print("saved ", name)


func _look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)


func _main(w: Node3D) -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var only := OS.get_cmdline_user_args()
	var models := {}
	var x := 0.0
	for kind in KINDS:
		var m: Node3D = load("res://models/vehicles/%s.glb" % kind).instantiate()
		w.add_child(m)
		models[kind] = m
		m.position = Vector3(x, 0, 0)
		x += 5.0
		var t := m.find_child("Turret", true, false) as Node3D
		if t:
			t.rotation.y = 0.5
		var g := m.find_child("Gun", true, false) as Node3D
		if g:
			g.rotation.x = 0.08
	# line-up
	_look(Vector3(-6, 7, -16), Vector3(9, 0.5, 0))
	await _shot("lineup")
	for kind in KINDS:
		if not only.is_empty() and not only.has(kind):
			continue
		var p: Vector3 = models[kind].position
		var L := 8.5 if kind != "btr70" else 10.5
		for k in KINDS:
			models[k].visible = k == kind
		_look(p + Vector3(-L * 0.55, 2.6, -L * 0.75), p + Vector3(0, 1.0, 0))
		await _shot(kind + "_front")
		_look(p + Vector3(L * 0.6, 3.2, L * 0.7), p + Vector3(0, 1.0, 0))
		await _shot(kind + "_rear")
		_look(p + Vector3(L * 1.05, 1.2, 0), p + Vector3(0, 1.1, 0))
		await _shot(kind + "_side")
		for k in KINDS:
			models[k].visible = true
	quit()
