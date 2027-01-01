extends SceneTree
## Pictures of the parachutes (writes /tmp/shots/para_*.png):
## xvfb-run -a godot --rendering-driver opengl3 --path . --resolution 1600x900 --script res://tools/para_shots.gd
var cam: Camera3D


func _initialize() -> void:
	_main.call_deferred()


func _shot(pos: Vector3, look: Vector3, name: String, fov := 40.0) -> void:
	cam.global_position = pos
	cam.fov = fov
	cam.look_at(look, Vector3.UP if absf((look - pos).normalized().y) < 0.99 else Vector3.FORWARD)
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/para_%s.png" % name)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.55, 0.68, 0.84)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.78, 0.85)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	sun.light_energy = 1.3
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(400, 400)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Color(0.25, 0.32, 0.14)
	ground.material_override = gm
	root.add_child(ground)
	cam = Camera3D.new()
	cam.near = 0.05
	root.add_child(cam)
	cam.make_current()
	# the three looks, full
	var x := -14.0
	for look: String in ["t10", "mc1", "pilot"]:
		var f := ParachuteFall.make(look, Vector3(x, 90, 0), Vector3.ZERO)
		f.open()
		while f.age < 6.0 or f.stage != ParachuteFall.OPEN:
			f.step(1.0 / 60.0)
		f.pos = Vector3(x, 30, 0)
		f.up = Vector3.UP
		var p := Parachute.new(look)
		root.add_child(p)
		p.show_fall(f)
		x += 14.0
	await _shot(Vector3(0, 34, -40), Vector3(0, 37, 0), "looks")
	await _shot(Vector3(-22, 22, -22), Vector3(0, 40, 0), "looks_low", 50)
	await _shot(Vector3(0, 30.1, 0.1), Vector3(0, 40, 0), "mc1_up", 80)
	await _shot(Vector3(0, 52, 30), Vector3(0, 37, 0), "looks_back", 45)
	# an opening in eight steps
	x = -42.0
	for i in 8:
		var f := ParachuteFall.make("t10", Vector3(0, 244, 0), Vector3(67, 0, 0))
		f.open(0.0)
		f.heading = 0.0
		for n in int((0.35 + i * 0.38) * 60):
			f.step(1.0 / 60.0)
		f.pos = Vector3(x, 60, 0)
		var p := Parachute.new("t10")
		root.add_child(p)
		p.show_fall(f)
		x += 12.0
	await _shot(Vector3(0, 62, -62), Vector3(0, 63, 0), "opening", 50)
	# and sinking on the ground
	x = -48.0
	for i in 6:
		var f := ParachuteFall.make("t10", Vector3(x, 90, 0), Vector3.ZERO)
		f.open()
		for n in 500:
			f.step(1.0 / 60.0)
		f.pos = Vector3(x, 1.4, 0)
		var p := Parachute.new("t10")
		root.add_child(p)
		p.show_fall(f)
		p.touch_down(Vector3(x, 0, 0), Vector3(3, 0, 0))
		p.set_process(false)
		p.sink_to(i * 0.66)
		x += 17.0
	await _shot(Vector3(0, 10, -52), Vector3(0, 4, 0), "sinking", 50)
	await _shot(Vector3(44, 6, -12), Vector3(44, 0.5, 0), "down", 60)
	quit()
