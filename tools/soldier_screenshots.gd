extends SceneTree
## Preview pictures of the soldier models (writes /tmp/shots/soldiers_*.png):
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x900 --script res://tools/soldier_screenshots.gd
const VARIANTS := ["F_Rifleman", "F_Medic", "F_Gunner", "F_Sniper", "E_Turban", "E_Pakol", "E_Shemagh", "E_Rocket"]
var cam: Camera3D
var stage: Node3D

func _initialize() -> void:
	_main.call_deferred()

const ROLE_OF := {"F_Rifleman": "rifleman", "F_Medic": "medic", "F_Gunner": "machine_gunner", "F_Sniper": "sniper",
	"E_Turban": "rifleman", "E_Pakol": "machine_gunner", "E_Shemagh": "sniper", "E_Rocket": "rpg"}

func _model(variant: String, clip: String, t: float, at: Vector3, yaw: float) -> Node3D:
	var team := SoldierBrain.FRIENDLY if variant.begins_with("F") else SoldierBrain.ENEMY
	var b := SoldierBrain.new(ENEMY_IDS.get(variant, 0), team, at)
	b.set_role(ROLE_OF[variant])
	var s := Soldier.new(b)
	stage.add_child(s)
	s.position = at
	s.rotation.y = yaw
	s._play(clip, 0.0)
	s._anim.seek(t * s._anim.current_animation_length, true)
	if s._marker:
		s._marker.visible = false
	return s

const ENEMY_IDS := {"E_Turban": 0, "E_Pakol": 1, "E_Shemagh": 2, "E_Rocket": 3}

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
	gm.albedo_color = Color(0.6, 0.52, 0.4)
	ground.material_override = gm
	root.add_child(ground)
	stage = Node3D.new()
	root.add_child(stage)
	cam = Camera3D.new()
	root.add_child(cam)
	cam.current = true
	# 1. all eight variants standing (Idle), facing the camera
	for i in VARIANTS.size():
		_model(VARIANTS[i], "Idle", 0.2, Vector3((i - 3.5) * 1.1, 0, 0), PI)
	await _shot(Vector3(0, 1.4, 8.0), Vector3(0, 0.95, 0), "soldiers_lineup")
	await _shot(Vector3(-2.6, 1.7, 3.2), Vector3(-2.2, 1.2, 0), "soldiers_friendly_close", 35.0)
	await _shot(Vector3(2.6, 1.7, 3.2), Vector3(2.2, 1.2, 0), "soldiers_enemy_close", 35.0)
	# back view
	for c in stage.get_children():
		c.rotation.y = 0.0
	await _shot(Vector3(0, 1.4, 8.0), Vector3(0, 0.95, 0), "soldiers_lineup_back")
	_clear()
	# 2. every clip, side-on and three-quarter
	var clips := ["Idle", "Aim", "Walk", "Run", "Crouch", "CrouchWalk", "Sit", "Death", "Wounded", "Carried", "Treat", "Rope"]
	for i in clips.size():
		var v: String = VARIANTS[0] if i % 2 == 0 else VARIANTS[4 + (i / 2) % 4]
		var row := i / 6
		var m := _model(v, clips[i], 0.3 if clips[i] != "Death" else 1.0, Vector3((i % 6 - 2.5) * 1.6, 0, row * -2.5), PI * 0.75)
		if clips[i] == "Carried":
			m.position.y = 0.6
	await _shot(Vector3(0, 3.2, 8.5), Vector3(0, 0.6, -1.3), "soldiers_clips", 45.0)
	for c in stage.get_children():
		c.rotation.y = -PI * 0.5
	await _shot(Vector3(0, 3.2, 8.5), Vector3(0, 0.6, -1.3), "soldiers_clips_side", 45.0)
	quit()
