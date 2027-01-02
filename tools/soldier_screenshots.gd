extends SceneTree
## Preview pictures of the soldier models (writes /tmp/shots/soldiers_*.png):
## xvfb-run -a godot --rendering-driver opengl3 --path . --resolution 1600x900 --script res://tools/soldier_screenshots.gd
## SNOW=1 before the command: in winter camouflage.
## Arguments after --: lineup clips hold heads (default: all).
# variant: [team, role, id]
const MEN := {"F_Rifleman": [0, "rifleman", 0], "F_Rifleman2": [0, "rifleman", 1], "F_Medic": [0, "medic", 0], "F_Gunner": [0, "machine_gunner", 0],
	"F_Sniper": [0, "sniper", 0], "F_AT4": [0, "rpg", 0], "E_Rifleman": [1, "rifleman", 0], "E_Rifleman2": [1, "rifleman", 1], "E_Medic": [1, "medic", 0],
	"E_Gunner": [1, "machine_gunner", 0], "E_Sniper": [1, "sniper", 0], "E_Rocket": [1, "rpg", 0]}
var cam: Camera3D
var stage: Node3D

func _initialize() -> void:
	_main.call_deferred()

func _model(variant: String, clip: String, t: float, at: Vector3, yaw: float) -> Node3D:
	var m: Array = MEN[variant]
	var b := SoldierBrain.new(m[2], m[0], at)
	b.set_role(m[1])
	var s := Soldier.new(b)
	stage.add_child(s)
	s.position = at
	s.rotation.y = yaw
	s._play(clip, 0.0)
	s._anim.seek(t * s._anim.current_animation_length, true)
	if s._marker:
		s._marker.visible = false
	return s


func _shot(pos: Vector3, look: Vector3, name: String, fov := 40.0) -> void:
	cam.global_position = pos
	cam.fov = fov
	cam.look_at(look, Vector3.UP)
	for i in 6:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s.png" % name)
	print("saved ", name)

func _clear() -> void:
	for c in stage.get_children():
		c.free()

func _main() -> void:
	Winter.on = OS.get_environment("SNOW") != ""
	var env := WorldEnvironment.new()
	var e := Environment.new()
	e.background_mode = Environment.BG_COLOR
	e.background_color = Color(0.62, 0.7, 0.78)
	e.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	e.ambient_light_color = Color(0.75, 0.75, 0.8)
	e.ambient_light_energy = 0.6
	e.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.environment = e
	root.add_child(env)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.3
	root.add_child(sun)
	var ground := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(60, 60)
	ground.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Winter.LIT if Winter.on else Color(0.30, 0.34, 0.20)
	ground.material_override = gm
	root.add_child(ground)
	stage = Node3D.new()
	root.add_child(stage)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	var what := OS.get_cmdline_user_args()
	var all := what.is_empty()
	var names := MEN.keys()
	if all or "lineup" in what:
		for i in names.size():
			_model(names[i], "Idle", 0.2, Vector3((i % 6 - 2.5) * 1.0, 0, 0 if i < 6 else -40), PI)
		for side in 2:
			var z := -40.0 * side
			await _shot(Vector3(0, 1.35, z + 6.4), Vector3(0, 0.95, z), "soldiers_%s" % ["us", "su"][side], 32.0)
			await _shot(Vector3(0, 1.6, z - 6.4), Vector3(0, 0.95, z), "soldiers_%s_back" % ["us", "su"][side], 32.0)
		_clear()
	if all or "heads" in what:
		for i in names.size():
			_model(names[i], "Idle", 0.2, Vector3((i % 6 - 2.5) * 3.0, 0, 0 if i < 6 else -40), PI)
		for n in ["F_Rifleman", "F_Rifleman2", "E_Rifleman", "E_Rifleman2"]:
			var at: Vector3 = Vector3((names.find(n) % 6 - 2.5) * 3.0, 0, 0 if names.find(n) < 6 else -40)
			await _shot(at + Vector3(0.25, 1.62, 1.35), at + Vector3(0, 1.38, 0), "soldiers_head_" + n, 40.0)
		_clear()
	if all or "hold" in what:
		var row := ["F_Rifleman", "F_Gunner", "F_Sniper", "F_AT4", "E_Rifleman", "E_Gunner", "E_Sniper", "E_Rocket"]
		for i in row.size():
			_model(row[i], "Aim", 0.3, Vector3((i % 4 - 1.5) * 1.7, 0, 0 if i < 4 else -40), -PI * 0.5)
		for k in 2:
			await _shot(Vector3(0, 1.5, -40.0 * k + 5.0), Vector3(0, 1.1, -40.0 * k), "soldiers_hold_%d" % k, 42.0)
			await _shot(Vector3(0, 1.6, -40.0 * k - 5.0), Vector3(0, 1.1, -40.0 * k), "soldiers_hold_%d_left" % k, 42.0)
			for i in 4:
				var x := (i - 1.5) * 1.7
				await _shot(Vector3(x + 0.9, 1.45, -40.0 * k - 1.0), Vector3(x + 0.1, 1.4, -40.0 * k), "soldiers_grip_%d" % (k * 4 + i), 44.0)
		_clear()
	if all or "clips" in what:
		var clips := ["Idle", "Aim", "Walk", "Run", "Crouch", "CrouchWalk", "Sit", "SitLean", "JumpOut", "Land", "JumpIn", "StandUp", "Death", "Wounded", "Carried", "Treat", "Rope", "RopeGrab"]
		for i in clips.size():
			var m := _model("F_Rifleman" if i % 2 == 0 else "E_Rifleman", clips[i], 0.35 if clips[i] != "Death" else 1.0, Vector3((i % 6 - 2.5) * 1.7, 0, (i / 6) * -40.0), PI * 0.72)
			if clips[i] == "Carried":
				m.position.y = 0.6
		for k in 3:
			await _shot(Vector3(0, 1.7, k * -40.0 + 6.5), Vector3(0, 0.85, k * -40.0), "soldiers_clips_%d" % k, 46.0)
		_clear()
	if "close" in what:                          # one clip from near by: -- close Sit SitLean Rope ...
		for c in what.slice(what.find("close") + 1):
			for i in 2:
				_model(["F_Rifleman", "E_Rifleman"][i], c, 0.35, Vector3(i * 1.6 - 0.8, 0, 0), PI * 0.8)
			await _shot(Vector3(0, 1.3, 3.0), Vector3(0, 0.75, 0), "soldiers_close_" + c, 40.0)
			_clear()
	if "far" in what:                            # the light versions beside the full ones, seen from where they change
		for i in 6:
			_model(["F_Rifleman", "F_Gunner", "F_Sniper", "E_Rifleman", "E_Rocket", "E_Sniper"][i], "Aim", 0.3, Vector3(i * 1.3 - 3.25, 0, 0), PI * 0.8)
		await _shot(Vector3(0, 1.3, 29.5), Vector3(0, 0.9, 0), "soldiers_far_0", 9.0)
		await _shot(Vector3(0, 1.3, 31.5), Vector3(0, 0.9, 0), "soldiers_far_1", 8.5)
		_clear()
	if "field" in what:
		await _field()
	quit()


## The men in the game's own light, on the map.
func _field() -> void:
	for c in root.get_children():
		if c is Node3D or c is WorldEnvironment:
			c.free()
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "uh60"
	var w: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(w)
	current_scene = w
	for i in 8:
		await process_frame
	var heli: Node3D = w.get_node("BlackHawk")
	var layer := w.find_children("*", "CanvasLayer", true, false)
	for l in layer:
		l.visible = false
	var b := heli.global_transform
	stage = Node3D.new()
	w.add_child(stage)
	cam = Camera3D.new()
	cam.far = 9000.0
	w.add_child(cam)
	cam.current = true
	var mid := b * Vector3(7.5, 0, 1.0)
	var names := ["F_Rifleman", "F_Medic", "F_Gunner", "F_Rifleman2", "E_Rifleman", "E_Gunner", "E_Rocket", "E_Sniper"]
	for i in names.size():
		var at := mid + b.basis * Vector3(0.6 * (i % 2), 0, (i - 3.5) * 0.95)
		at.y = w.ground_height(at)
		_model(names[i], "Idle" if i % 3 else "Walk", 0.2 + 0.1 * i, at, b.basis.get_euler().y - PI * 0.5)
	var eye := mid + b.basis * Vector3(5.6, 1.7, 0.6)
	await _shot(eye, mid + Vector3(0, 0.9, 0), "soldiers_field", 52.0)
