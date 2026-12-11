class_name TitleBackdrop
extends Node3D
## The 3D scene behind the title screen and main menu: the Black Hawk hovering over the valley
## at dusk, rotor turning, while the camera drifts slowly around it. `focus` (0..1) slides the
## aircraft from the centre (title) to the right-hand side of the screen (main menu, buttons on
## the left).

const MODEL_PATH := "res://models/blackhawk.glb"
const HOVER_AT := Vector3(-380.0, 0.0, 260.0)    # over the valley floor west of the FOB
const HOVER_AGL := 32.0
const START_ANGLE := 20.0                       # camera bearing round the aircraft at start
const ROTOR_CPS := 1.075                         # same rotor speed as the game (helicopter.gd)

var focus := 0.0
var _focus_shown := 0.0
var camera: Camera3D
var heli: Node3D
var _anim: HeliAnimator
var _phase := 0.0
var _t := 0.0
var _ground := 0.0
var _strobe: Array[StandardMaterial3D] = []
var build_ms := 0


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	_environment()
	var terrain := Terrain.new()
	MapLayout.apply(terrain)
	terrain.prepare()
	var view := TerrainView.new()
	add_child(view)
	view.setup(terrain)
	var streamer := MapStreamer.new()      # the camera stays put: this loads once, then idles
	add_child(streamer)
	streamer.setup(terrain, view, null, HOVER_AT)
	_ground = terrain.height(HOVER_AT.x, HOVER_AT.z)
	_helicopter()
	camera = Camera3D.new()
	camera.fov = 50.0
	camera.far = 6000.0
	add_child(camera)
	camera.make_current()
	build_ms = Time.get_ticks_msec() - t0
	_process(0.0)


func _environment() -> void:
	var env := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.09, 0.13, 0.25)
	mat.sky_horizon_color = Color(0.93, 0.55, 0.3)
	mat.sky_curve = 0.18
	mat.ground_horizon_color = Color(0.55, 0.36, 0.24)
	mat.ground_bottom_color = Color(0.08, 0.08, 0.08)
	mat.sun_angle_max = 12.0
	mat.sun_curve = 0.06
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.6
	env.ambient_light_energy = 1.0
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color(0.72, 0.5, 0.36)
	env.fog_sun_scatter = 0.6
	env.fog_density = 0.0006
	env.fog_aerial_perspective = 0.3
	env.fog_sky_affect = 0.2
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-9.0, 110.0, 0.0)    # low in the west
	sun.light_color = Color(1.0, 0.72, 0.48)
	sun.light_energy = 1.4
	sun.shadow_enabled = true
	sun.directional_shadow_max_distance = 120.0
	add_child(sun)


func _helicopter() -> void:
	heli = Node3D.new()
	add_child(heli)
	if ResourceLoader.exists(MODEL_PATH):
		var model := (load(MODEL_PATH) as PackedScene).instantiate() as Node3D
		heli.add_child(model)
		_anim = HeliAnimator.new(model)
		var blur := model.find_child("RotorBlur", true, false) as MeshInstance3D
		if blur and blur.mesh:
			for i in blur.mesh.get_surface_count():
				var m := blur.get_active_material(i)
				if m is StandardMaterial3D:
					var d := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
					d.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
					d.albedo_color.a = 0.2    # a lighter disc than in the game, so the sky shows through
					blur.set_surface_override_material(i, d)
		# position and anti-collision lights on, as on a dusk flight
		for n in ["NavLight_L", "NavLight_R"]:
			var mi := model.find_child(n, true, false) as MeshInstance3D
			if mi == null or mi.mesh == null:
				continue
			for i in mi.mesh.get_surface_count():
				var m := mi.get_active_material(i)
				if m is StandardMaterial3D:
					var d := (m as StandardMaterial3D).duplicate() as StandardMaterial3D
					d.emission_enabled = true
					d.emission = d.albedo_color
					d.emission_energy_multiplier = 3.0
					mi.set_surface_override_material(i, d)
					if String(m.resource_name).contains("LightWhite"):
						_strobe.append(d)


func _process(dt: float) -> void:
	_t += dt
	_focus_shown = lerpf(_focus_shown, focus, 1.0 - exp(-dt * 4.0))
	# the aircraft: a gentle hover with a little drift, nose slowly swinging
	var bob := Vector3(sin(_t * 0.31) * 1.2, sin(_t * 0.73) * 0.6, cos(_t * 0.27) * 0.9)
	heli.position = HOVER_AT + Vector3(0.0, _ground + HOVER_AGL, 0.0) + bob
	heli.rotation = Vector3(deg_to_rad(-2.0 + sin(_t * 0.5) * 1.5), deg_to_rad(-35.0 + sin(_t * 0.11) * 8.0),
		deg_to_rad(sin(_t * 0.37) * 2.5))
	if _anim:
		_phase = fposmod(_phase + ROTOR_CPS * dt, 1.0)
		_anim.set_value("Rotor_Spin", _phase)
		_anim.set_value("TailRotor_Spin", _phase)
		_anim.set_value("Collective", 0.5)
		_anim.set_value("Cyclic_Pitch", 0.5)
		_anim.set_value("Cyclic_Roll", 0.5)
		_anim.set_value("Pedals", 0.5)
		_anim.apply()
	var strobe_on := fposmod(_t, 1.2) < 0.12
	for m in _strobe:
		m.emission_energy_multiplier = 8.0 if strobe_on else 0.0
	# the camera circles slowly, a little below the aircraft so it stands against the sky
	var ang := deg_to_rad(START_ANGLE) + _t * 0.05
	var dist := lerpf(27.0, 21.0, _focus_shown)
	var target := heli.position + Vector3(0.0, 1.0, 0.0)
	camera.position = target + Vector3(sin(ang) * dist, -3.0 + sin(_t * 0.2) * 1.0, cos(ang) * dist)
	camera.look_at(target, Vector3.UP)
	# shift the picture so the aircraft sits low-centre on the title, right of the buttons in the menu
	camera.h_offset = lerpf(0.0, -5.5, _focus_shown)
	camera.v_offset = lerpf(5.5, 0.6, _focus_shown)
