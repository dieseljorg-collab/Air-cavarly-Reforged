extends Node3D
## Test range: flat ground, a helipad, trees and buildings for a sense of speed and height.
## Builds the helicopter, camera and touch controls.

func _ready() -> void:
	_environment()
	_ground()
	_scenery()

	var heli := Helicopter.new()
	heli.name = "BlackHawk"
	add_child(heli)

	var layer := CanvasLayer.new()
	add_child(layer)
	var controls := TouchControls.new()
	layer.add_child(controls)
	heli.attach_controls(controls)

	var bullets := Bullets.new()
	bullets.name = "Bullets"
	add_child(bullets)
	heli.guns.bullets = bullets
	var gun_controls := GunControls.new()
	gun_controls.guns = heli.guns
	gun_controls.controls = controls
	if not heli.guns.available():
		controls.hidden_buttons["gunner"] = true
	controls.action.connect(func(id: String) -> void:
		if id == "gunner":
			gun_controls.cycle())
	layer.add_child(gun_controls)     # after the flight controls, so it sees touches first
	gun_controls.station_changed.connect(func(s: String) -> void:
		var names := {"": "PILOT", "L": "LEFT DOOR GUN: swipe to aim, hold FIRE", "R": "RIGHT DOOR GUN: swipe to aim, hold FIRE"}
		controls.show_message(names[s], 2.0))

	var cam := HeliCamera.new()
	add_child(cam)
	cam.gun_controls = gun_controls
	cam.setup(heli, controls)

	# the squad in the cabin and the enemy position they get dropped against
	var battle := Battlefield.new()
	battle.name = "Battlefield"
	add_child(battle)
	battle.setup(heli, controls, layer, self)
	bullets.hit_test = battle.bullet_step     # door-gun rounds hit soldiers and stop on cover

	# enemies shoot back at the aircraft; where they hit decides the damage
	var air_defense := AirDefense.new()
	air_defense.name = "AirDefense"
	add_child(air_defense)
	air_defense.setup(heli, battle)
	var dmg_hud := DamageHud.new()
	dmg_hud.heli = heli
	layer.add_child(dmg_hud)
	layer.move_child(dmg_hud, 0)              # under the buttons
	heli.damage_event.connect(func(e: Dictionary) -> void:
		if e["type"] == "passenger_hit":
			_hit_passenger(battle, heli))
	controls.show_message("Tap ENGINE, wait for the rotor, then raise the collective", 6.0)


## A round through the cabin hits one of the troops riding in it.
func _hit_passenger(battle: Battlefield, heli: Helicopter) -> void:
	var riding := []
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state == SoldierBrain.State.RIDING:
			riding.append(s)
	if riding.is_empty():
		return
	var s: SoldierBrain = riding[randi() % riding.size()]
	s.on_shot_at(heli.global_position, true, randf_range(40.0, 80.0))
	if not s.alive():
		s.pos = Vector3(heli.global_position.x, 0.0, heli.global_position.z)   # falls out of the aircraft
		heli.controls.show_message("%s HIT IN THE CABIN" % s.callsign.to_upper(), 2.0)


func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.32, 0.52, 0.82)
	mat.sky_horizon_color = Color(0.72, 0.8, 0.88)
	mat.ground_horizon_color = Color(0.6, 0.65, 0.6)
	mat.ground_bottom_color = Color(0.25, 0.3, 0.22)
	sky.sky_material = mat
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.fog_enabled = true
	env.fog_light_color = Color(0.7, 0.78, 0.86)
	env.fog_density = 0.0006
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, -35, 0)
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 150.0
	add_child(sun)


func _ground() -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(8000, 8000)
	g.mesh = pm
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.33, 0.42, 0.22)
	var noise := NoiseTexture2D.new()
	noise.noise = FastNoiseLite.new()
	noise.seamless = true
	m.albedo_texture = noise
	m.uv1_scale = Vector3(400, 400, 1)
	g.material_override = m
	add_child(g)

	# helipad
	var pad := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 12.0
	cm.bottom_radius = 12.0
	cm.height = 0.04
	pad.mesh = cm
	var pm2 := StandardMaterial3D.new()
	pm2.albedo_color = Color(0.2, 0.2, 0.22)
	pad.material_override = pm2
	pad.position.y = 0.01
	add_child(pad)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.9, 0.9, 0.9)
	for b in [Vector3(-2.5, 0, 0), Vector3(2.5, 0, 0)]:
		_box(b + Vector3(0, 0.03, 0), Vector3(1.0, 0.02, 8.0), white)
	_box(Vector3(0, 0.03, 0), Vector3(4.0, 0.02, 1.0), white)


func _scenery() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	# trees as one MultiMesh (cheap on phones)
	var tree := CylinderMesh.new()
	tree.top_radius = 0.0
	tree.bottom_radius = 2.2
	tree.height = 9.0
	var tm := StandardMaterial3D.new()
	tm.albedo_color = Color(0.16, 0.3, 0.14)
	tree.material = tm
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tree
	mm.instance_count = 1500
	for i in mm.instance_count:
		var p := Vector3(rng.randf_range(-1500, 1500), 0, rng.randf_range(-1500, 1500))
		if p.length() < 60.0:
			p = p.normalized() * 60.0 + p
		var s := rng.randf_range(0.7, 1.6)
		mm.set_instance_transform(i, Transform3D(Basis().scaled(Vector3(s, s, s)), p + Vector3(0, 4.5 * s, 0)))
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	add_child(mmi)

	var bm := StandardMaterial3D.new()
	bm.albedo_color = Color(0.55, 0.52, 0.48)
	for i in 60:
		var p := Vector3(rng.randf_range(-800, 800), 0, rng.randf_range(-800, 800))
		if p.length() < 80.0:
			continue
		var sz := Vector3(rng.randf_range(8, 25), rng.randf_range(6, 40), rng.randf_range(8, 25))
		_box(p + Vector3(0, sz.y * 0.5, 0), sz, bm)


func _box(at: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	add_child(mi)
