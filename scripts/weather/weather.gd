class_name Weather
extends Node3D
## The weather in the valley: wind for the flight model and the door-gun rounds, the sky, fog
## and light, a low cloud deck that fills the valleys, airborne dust in a storm, the rotor's
## own dust cloud when landing on dirt (brownout), a whiteout inside cloud, and a windsock on
## the pad. WeatherDef has the numbers; this node only draws them.
##
## World builds it after the environment (setup) and hands it the aircraft and camera once
## those exist (attach). Co-op: the host's weather is copied into `forced_id`/`forced_seed`
## before the game scene loads, so every pilot flies in the same wind and cloud.

## The weather of the game being played (null in menus and tests).
static var current: Weather
## Co-op: the host's weather for this game ("" = the player's own setting).
static var forced_id := ""
static var forced_seed := 0
## The weather the last game started with (co-op host sends it to the others).
static var last_id := ""
static var last_seed := 0

const CLOUD_SCALE := 1100.0          # metres per repeat of the cloud pattern
const DUST_COLOR := Color(0.74, 0.62, 0.46)

var w: Dictionary = {}
## Steady wind, world m/s (the flight model adds the gusts).
var wind := Vector3.ZERO
## How thick the rotor's dust cloud round our aircraft is right now, 0..1.
var brownout := 0.0
## How much of the view the dust or cloud hides right now, 0..1 (what the overlay draws).
var whiteout := 0.0
## How bright the dust and cloud whiteout is (NightWorld dims it at dusk and night).
var light_k := 1.0

var heli: Helicopter
var camera: Camera3D
var terrain: Terrain
var env: Environment
var sun: DirectionalLight3D
var ground_height: Callable

var _cloud_img: Image
var _cloud_tex: ImageTexture
var _cloud_mats: Array[ShaderMaterial] = []
var _scroll := Vector2.ZERO
var _rotor_dust: GPUParticles3D
var _rotor_mat: ParticleProcessMaterial
var _air_dust: GPUParticles3D
var _snowfall: Snowfall
var _overlay: ColorRect
var _overlay_mat: ShaderMaterial
var _socks: Array[Node3D] = []
var _sock_t := 0.0
var _t := 0.0
var _base_sky_affect := 0.15


## Which weather a new game gets: co-op's forced one, else the player's setting (RANDOM rolls).
static func choose() -> Dictionary:
	var s := NetSession.session()
	var coop := forced_id != "" and s != null and s.active
	var id := forced_id if coop else GameSettings.weather()
	if not coop and MissionDirector.mission_weather() != "":
		id = MissionDirector.mission_weather()    # training lessons: always clear
	var seed := forced_seed if coop else randi() % 1000000
	last_id = id
	last_seed = seed
	return WeatherDef.resolve(id, seed)


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null
	Bullets.wind = Vector3.ZERO


## Sky, fog, light, cloud and the windsock. `weather` from choose() (or WeatherDef.resolve).
func setup(weather: Dictionary, environment: Environment, sun_light: DirectionalLight3D, t: Terrain, gh: Callable) -> void:
	w = weather
	env = environment
	sun = sun_light
	terrain = t
	ground_height = gh
	wind = WeatherDef.wind_vector(w)
	Bullets.wind = wind
	_sky_and_light()
	if float(w["cloud_base"]) > 0.0:
		_build_clouds()
	if float(w.get("snow", 0.0)) > 0.0:
		_snowfall = Snowfall.new()
		add_child(_snowfall)
		_snowfall.setup(float(w["snow"]), wind)
	elif float(w["haze"]) > 0.25:
		_build_air_dust()
	_build_rotor_dust()
	_build_windsock(Vector3(17.0, 0.0, 9.0))
	for side: String in GermanyLayout.AIRFIELDS:       # bigger ones beside both ends of the runways
		for u: float in [-0.5, 0.5]:
			var f: Dictionary = GermanyLayout.AIRFIELDS[side]
			var p := GermanyLayout.runway_spot(side, u * (float(f["runway_length"]) - 460.0), float(f["runway_width"]) * 0.5 + 26.0)
			_build_windsock(Vector3(p.x, 0.0, p.y), 2.2)
	print("Weather: %s, wind %s" % [w["name"], WeatherDef.report(wind)])


## The aircraft that kicks up dust and feels the wind, the camera that sees through it, and the
## HUD layer the whiteout is drawn on (under the buttons).
func attach(h: Helicopter, cam: Camera3D, layer: CanvasLayer) -> void:
	heli = h
	camera = cam
	if _snowfall:
		_snowfall.heli = h
	if heli:
		heli.fm.wind = wind
		heli.fm.turbulence = float(w["turbulence"])
	_overlay = ColorRect.new()
	_overlay.name = "WeatherOverlay"
	_overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	_overlay_mat = ShaderMaterial.new()
	_overlay_mat.shader = _overlay_shader()
	_overlay_mat.set_shader_parameter("noise_tex", _noise_texture(128, 3, 0.03))
	_overlay_mat.set_shader_parameter("amount", 0.0)
	_overlay.material = _overlay_mat
	_overlay.visible = false
	layer.add_child(_overlay)
	layer.move_child(_overlay, 0)


## The enemy can't see an aircraft hidden inside the cloud deck.
func hides(p: Vector3) -> bool:
	var base := float(w.get("cloud_base", 0.0))
	if base <= 0.0:
		return false
	return p.y > base + 5.0 and p.y < base + float(w["cloud_depth"]) and cloud_density(p.x, p.z) > 0.45


## How far the enemy can see and engage the aircraft, as a share of a clear day.
func enemy_range() -> float:
	return float(w.get("enemy_range", 1.0))


## How thick the cloud deck is above world x, z: 0 a gap .. 1 solid.
func cloud_density(x: float, z: float) -> float:
	if _cloud_img == null:
		return 0.0
	var uv := (Vector2(x, z) + _scroll) / CLOUD_SCALE
	var n := _sample(uv) * 0.65 + _sample(uv * 2.7 + Vector2(0.31, 0.17)) * 0.35
	var cover := float(w["cloud_cover"])
	return smoothstep(1.0 - cover - 0.12, 1.0 - cover + 0.18, n)


## How dusty the ground is at x, z: nothing off water, less on the base's concrete.
func surface_dust(x: float, z: float) -> float:
	if terrain and terrain.is_water(x, z):
		return 0.0
	if WeatherDef.winter(w):                    # powder, swept off the base's concrete
		return 0.15 if MapLayout.FOB_WALL.has_point(Vector2(x, z)) else 0.8
	return 0.1 if MapLayout.FOB_WALL.has_point(Vector2(x, z)) else 0.45      # damp autumn grass


func _process(dt: float) -> void:
	_t += dt
	_scroll -= Vector2(wind.x, wind.z) * dt
	for m in _cloud_mats:
		m.set_shader_parameter("scroll", _scroll)
	_update_rotor_dust(dt)
	_update_air_dust()
	if _snowfall and camera:
		_snowfall.light_k = light_k
		_snowfall.follow(camera.global_transform, dt)
	_update_overlay(dt)
	_update_windsock(dt)


# --- sky, fog and light ------------------------------------------------------------------------
func _sky_and_light() -> void:
	if env == null:
		return
	var haze := float(w["haze"])
	var fog_col: Color = w["fog"]
	var mat := env.sky.sky_material as ProceduralSkyMaterial if env.sky else null
	if mat:
		mat.sky_top_color = w["sky_top"]
		mat.sky_horizon_color = w["sky_horizon"]
		mat.ground_horizon_color = fog_col.lerp(w["sky_horizon"], 0.5)
		if w["id"] == "low_cloud":
			mat.sky_cover_modulate = Color(0.86, 0.88, 0.9, 1.0)   # grey overcast overhead
			mat.sun_curve = 0.4
		elif w["id"] == "dust":
			mat.sky_cover_modulate = Color(0.85, 0.72, 0.55, 0.35)
			mat.sun_curve = 0.6
		elif w["id"] == "windy":
			mat.sky_cover_modulate = Color(1, 1, 1, 0.7)
		elif w["id"] == "winter":
			mat.sky_cover_modulate = Color(0.95, 0.97, 1.0, 0.6)
		elif WeatherDef.winter(w):                  # snow clouds from edge to edge
			mat.sky_cover_modulate = Color(0.80, 0.82, 0.86, 0.35)
			mat.ground_bottom_color = fog_col
			mat.sun_curve = 0.6
			mat.sun_angle_max = 2.0
	env.fog_light_color = fog_col
	env.fog_density = WeatherDef.fog_density(float(w["visibility"]))
	env.fog_sky_affect = lerpf(0.15, 0.9, haze)
	_base_sky_affect = env.fog_sky_affect
	env.fog_aerial_perspective = lerpf(0.18, 0.05, haze)
	env.fog_sun_scatter = lerpf(0.25, 0.05, haze)
	env.fog_height = -130.0                  # the valleys lie far below the airfield
	if w["id"] == "low_cloud":
		# mist lying in the valleys under the deck
		env.fog_height = 35.0
		env.fog_height_density = 0.006
	env.ambient_light_color = fog_col.lerp(Color(0.78, 0.74, 0.66), 0.5)
	var sun_k := float(w["sun"]) / 1.15
	env.ambient_light_energy = lerpf(1.1, 0.95, sun_k)
	if sun:
		sun.light_energy = float(w["sun"])
		if w["id"] == "dust":
			sun.light_color = Color(1.0, 0.82, 0.62)
		elif w["id"] == "low_cloud":
			sun.light_color = Color(0.9, 0.93, 1.0)
		elif w["id"] == "winter":
			sun.rotation_degrees.x = -24.0          # a low sun and long shadows
			sun.light_color = Color(1.0, 0.94, 0.84)
		elif WeatherDef.winter(w):
			sun.light_color = Color(1.0, 0.98, 0.95)


# --- low cloud --------------------------------------------------------------------------------
func _build_clouds() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = int(w.get("wind_from", 0.0) * 13.0)
	noise.frequency = 0.012
	noise.fractal_octaves = 4
	noise.fractal_gain = 0.5
	_cloud_img = noise.get_seamless_image(256, 256)
	_cloud_img.convert(Image.FORMAT_L8)
	_cloud_tex = ImageTexture.create_from_image(_cloud_img)
	var base := float(w["cloud_base"])
	var depth := float(w["cloud_depth"])
	var size := terrain.size if terrain else 6144.0
	# three sheets make the deck: a grey underside, the middle, and a bright top in the sun
	for layer in [[0.0, 0.8, Color(0.70, 0.72, 0.76), Color(0.50, 0.53, 0.58)],
			[0.5, 0.55, Color(0.86, 0.87, 0.9), Color(0.68, 0.70, 0.74)],
			[1.0, 0.9, Color(0.97, 0.97, 0.99), Color(0.74, 0.76, 0.8)]]:
		var mi := MeshInstance3D.new()
		var pm := PlaneMesh.new()
		pm.size = Vector2(size, size)
		mi.mesh = pm
		var m := ShaderMaterial.new()
		m.shader = _cloud_shader()
		m.set_shader_parameter("cloud_tex", _cloud_tex)
		m.set_shader_parameter("cover", float(w["cloud_cover"]) - 0.08 * absf(float(layer[0]) - 0.5))
		m.set_shader_parameter("scale", CLOUD_SCALE)
		m.set_shader_parameter("layer_alpha", layer[1])
		m.set_shader_parameter("col_top", layer[2])
		m.set_shader_parameter("col_bottom", layer[3])
		mi.material_override = m
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var middle := terrain.origin + Vector2(size, size) * 0.5 if terrain else Vector2.ZERO
		mi.position = Vector3(middle.x, base + depth * float(layer[0]), middle.y)
		mi.name = "CloudDeck"
		add_child(mi)
		_cloud_mats.append(m)


func _sample(uv: Vector2) -> float:
	var s := _cloud_img.get_width()
	var x := posmod(int(floor(uv.x * s)), s)
	var y := posmod(int(floor(uv.y * s)), s)
	return _cloud_img.get_pixel(x, y).r


# --- dust --------------------------------------------------------------------------------------
## Blowing dust round the camera in a storm (and a little on a windy day).
func _build_air_dust() -> void:
	var haze := float(w["haze"])
	_air_dust = GPUParticles3D.new()
	_air_dust.name = "AirDust"
	_air_dust.amount = int(lerpf(24.0, 64.0, haze))   # few: each soft puff costs fill rate on a phone
	_air_dust.lifetime = 3.0
	_air_dust.local_coords = false
	_air_dust.visibility_aabb = AABB(Vector3(-80, -40, -80), Vector3(160, 80, 160))
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(45, 14, 45)
	var spd := wind.length()
	pm.direction = wind.normalized() if spd > 0.1 else Vector3.RIGHT
	pm.spread = 12.0
	pm.initial_velocity_min = spd * 0.8
	pm.initial_velocity_max = spd * 1.3
	pm.gravity = Vector3(0, -0.3, 0)
	pm.scale_min = 0.6
	pm.scale_max = 1.6
	pm.color_ramp = _fade_ramp(0.12 + 0.16 * haze)
	_air_dust.process_material = pm
	_air_dust.draw_pass_1 = _puff_quad(8.0, (w["fog"] as Color).lightened(0.08))
	_air_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_air_dust)


## The cloud the rotor wash raises off dirt below about one and a half rotor diameters.
func _build_rotor_dust() -> void:
	_rotor_dust = GPUParticles3D.new()
	_rotor_dust.name = "RotorDust"
	_rotor_dust.amount = 80
	_rotor_dust.lifetime = 3.4
	_rotor_dust.local_coords = false
	_rotor_dust.amount_ratio = 0.0
	_rotor_dust.emitting = false
	_rotor_dust.visibility_aabb = AABB(Vector3(-70, -10, -70), Vector3(140, 60, 140))
	_rotor_mat = ParticleProcessMaterial.new()
	_rotor_mat.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_RING
	_rotor_mat.emission_ring_axis = Vector3.UP
	_rotor_mat.emission_ring_radius = 7.0
	_rotor_mat.emission_ring_inner_radius = 2.0
	_rotor_mat.emission_ring_height = 0.6
	_rotor_mat.direction = Vector3.UP
	_rotor_mat.spread = 35.0
	_rotor_mat.initial_velocity_min = 3.0
	_rotor_mat.initial_velocity_max = 7.0
	_rotor_mat.radial_velocity_min = 7.0
	_rotor_mat.radial_velocity_max = 13.0
	_rotor_mat.damping_min = 2.0
	_rotor_mat.damping_max = 3.5
	_rotor_mat.gravity = Vector3(0, 0.9, 0)
	_rotor_mat.scale_min = 0.8
	_rotor_mat.scale_max = 1.5
	var grow := Curve.new()
	grow.add_point(Vector2(0.0, 0.35))
	grow.add_point(Vector2(1.0, 1.0))
	var gt := CurveTexture.new()
	gt.curve = grow
	_rotor_mat.scale_curve = gt
	_rotor_mat.color_ramp = _fade_ramp(0.95)
	_rotor_dust.process_material = _rotor_mat
	# lighter than the ground it comes off: fine dust lit by the sun stands out against the dirt
	var tint := Color(0.88, 0.79, 0.65).lerp(DUST_COLOR, 1.0 - float(w["sun"]) / 1.15)
	if WeatherDef.winter(w):
		tint = Winter.POWDER
	_rotor_dust.draw_pass_1 = _puff_quad(18.0, tint)
	_rotor_dust.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_rotor_dust)


func _update_rotor_dust(dt: float) -> void:
	if heli == null or _rotor_dust == null:
		return
	var fm := heli.fm
	var p := heli.global_position
	var gh: float = ground_height.call(p) if ground_height.is_valid() else 0.0
	var agl := p.y - gh
	var thrust := fm.collective * fm.rpm * fm.rpm if fm.engine_on and not fm.crashed else 0.0
	var want := WeatherDef.brownout(agl, fm.rotor_diameter, thrust, Vector2(fm.vel.x, fm.vel.z).length(),
		surface_dust(p.x, p.z), float(w["dust"]))
	# the cloud builds up in a couple of seconds and takes longer to settle
	brownout = move_toward(brownout, want, dt * (0.5 if want > brownout else 0.25))
	_rotor_dust.emitting = brownout > 0.02
	# from inside the cloud the fog does the work, and every puff would cover the whole screen:
	# draw only a few there (phones run out of fill rate long before particle count)
	var ratio := clampf(brownout * 1.3, 0.0, 1.0)
	if camera and Vector2(camera.global_position.x - p.x, camera.global_position.z - p.z).length() < fm.rotor_diameter * 1.6:
		ratio *= 0.35
	# big soft puffs are what a small graphics chip is slowest at: half of them once the pace dropped
	_rotor_dust.amount_ratio = ratio * (0.5 if FramePace.now() > 0 else 1.0)
	_rotor_dust.global_position = Vector3(p.x, gh + 0.3, p.z)
	var r := fm.rotor_diameter * 0.5
	_rotor_mat.emission_ring_radius = r * 0.9
	_rotor_mat.emission_ring_inner_radius = r * 0.3
	# the wash is stronger the closer the rotor is to the ground, and the wind carries it off
	var close := 1.0 - smoothstep(0.0, fm.rotor_diameter * 1.5, agl)
	_rotor_mat.radial_velocity_min = 5.0 + 6.0 * close
	_rotor_mat.radial_velocity_max = 9.0 + 9.0 * close
	var gust := fm.wind_now()
	_rotor_mat.gravity = Vector3(gust.x * 0.7, 0.9, gust.z * 0.7)


func _update_air_dust() -> void:
	if _air_dust and camera:
		var f := -camera.global_transform.basis.z
		# centre the box a little ahead of the camera and upwind, so there's always dust in view
		_air_dust.global_position = camera.global_position + Vector3(f.x, 0.0, f.z).normalized() * 18.0 - wind.normalized() * 20.0


# --- whiteout ----------------------------------------------------------------------------------
func _update_overlay(dt: float) -> void:
	if _overlay == null or camera == null:
		return
	var cp := camera.global_position
	var want := 0.0
	var tint := Winter.POWDER if WeatherDef.winter(w) else DUST_COLOR
	# inside the rotor's dust cloud: how close the camera is to its middle and how low it is
	if heli and brownout > 0.0:
		var hp := heli.global_position
		var r := heli.fm.rotor_diameter
		var gh: float = ground_height.call(hp) if ground_height.is_valid() else 0.0
		var horiz := Vector2(cp.x - hp.x, cp.z - hp.z).length()
		var inside := (1.0 - smoothstep(r * 1.0, r * 2.2, horiz)) * (1.0 - smoothstep(r * 0.9, r * 1.8, cp.y - gh))
		want = brownout * inside * 0.92
	# inside the cloud deck
	var base := float(w["cloud_base"])
	if base > 0.0:
		var depth := float(w["cloud_depth"])
		var band := smoothstep(base - 6.0, base + 8.0, cp.y) * (1.0 - smoothstep(base + depth - 8.0, base + depth + 6.0, cp.y))
		var c := band * cloud_density(cp.x, cp.z)
		if c > want:
			tint = Color(0.86, 0.87, 0.9)
			want = c * 0.97
	whiteout = move_toward(whiteout, want, dt * 1.5)
	# the fog closes in round the camera: the cockpit and instruments stay readable, the
	# ground and the horizon a few rotor lengths away vanish
	if env:
		var near := camera.global_position.distance_to(heli.global_position) < 6.0 if heli else true
		var vis := lerpf(float(w["visibility"]), 32.0 if near else 60.0, smoothstep(0.0, 1.0, whiteout))
		env.fog_density = WeatherDef.fog_density(vis)
		var dim := Color(tint.r * light_k, tint.g * light_k, tint.b * light_k)
		env.fog_light_color = (w["fog"] as Color).lerp(dim, smoothstep(0.0, 0.6, whiteout))
		env.fog_sky_affect = lerpf(_base_sky_affect, 1.0, smoothstep(0.0, 0.5, whiteout))
	# and a faint swirl of dust or mist over the view
	_overlay.visible = whiteout > 0.01
	if _overlay.visible:
		_overlay_mat.set_shader_parameter("amount", whiteout * 0.3)
		_overlay_mat.set_shader_parameter("tint", Color(tint.r * light_k, tint.g * light_k, tint.b * light_k))
		var sw := Vector2(wind.x, wind.z) * 0.004
		_overlay_mat.set_shader_parameter("drift", sw + Vector2(0.03, 0.01))


# --- windsock --------------------------------------------------------------------------------
func _build_windsock(at: Vector3, big := 1.0) -> void:
	var sock := Node3D.new()
	_socks.append(sock)
	sock.name = "Windsock"
	var gh: float = ground_height.call(at) if ground_height.is_valid() else 0.0
	sock.position = Vector3(at.x, gh + 5.0 * big, at.z)
	sock.scale = Vector3.ONE * big
	add_child(sock)
	var pole := MeshInstance3D.new()
	var pc := CylinderMesh.new()
	pc.top_radius = 0.05
	pc.bottom_radius = 0.07
	pc.height = 5.0
	pole.mesh = pc
	var grey := StandardMaterial3D.new()
	grey.albedo_color = Color(0.55, 0.56, 0.55)
	pole.material_override = grey
	pole.position = Vector3(0, -2.5, 0)
	sock.add_child(pole)
	# the sock: a tapering cone along -Z of the swivel, in orange and white bands
	var swivel := Node3D.new()
	swivel.name = "Swivel"
	sock.add_child(swivel)
	for i in 4:
		var band := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		var r0 := 0.38 - 0.06 * i
		cm.top_radius = r0
		cm.bottom_radius = r0 - 0.06
		cm.height = 0.62
		cm.radial_segments = 10
		cm.cap_top = false
		cm.cap_bottom = false
		band.mesh = cm
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.95, 0.42, 0.1) if i % 2 == 0 else Color(0.95, 0.95, 0.92)
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		band.material_override = m
		band.rotation_degrees = Vector3(-90, 0, 0)    # the cylinder's axis along -Z
		band.position = Vector3(0, 0, -0.35 - 0.62 * i)
		swivel.add_child(band)


func _update_windsock(dt: float) -> void:
	_sock_t += dt
	# it points downwind, and droops when the wind is light; gusts make it swing and flutter
	var t := _sock_t
	var gust := Vector3(sin(t * 0.37) + 0.5 * sin(t * 1.13 + 2.0), 0.0, sin(t * 0.29 + 4.0) + 0.5 * sin(t * 0.97))
	var v := wind + gust * (0.6 + 0.12 * wind.length()) * float(w["turbulence"]) * 0.6
	var speed := Vector2(v.x, v.z).length()
	var droop := lerpf(deg_to_rad(-75.0), 0.0, clampf(speed / 7.5, 0.0, 1.0))
	droop += sin(t * 9.0) * 0.03 * clampf(speed / 5.0, 0.0, 1.0)
	for sock in _socks:
		var sw := sock.get_node("Swivel") as Node3D
		var yaw := atan2(-v.x, -v.z) if speed > 0.2 else sw.rotation.y
		sw.rotation = Vector3(droop, lerp_angle(sw.rotation.y, yaw, 1.0 - exp(-dt * 2.0)), 0.0)


# --- resources ---------------------------------------------------------------------------------
func _fade_ramp(peak: float) -> GradientTexture1D:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.2, 0.65, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, peak), Color(1, 1, 1, peak * 0.7), Color(1, 1, 1, 0)])
	var t := GradientTexture1D.new()
	t.gradient = g
	return t


## A camera-facing quad with a soft, lumpy puff on it, tinted `col` (alpha from the ramp).
func _puff_quad(size: float, col: Color) -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(size, size)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.vertex_color_use_as_albedo = true
	m.albedo_color = Color(col, 1.0)
	m.albedo_texture = _puff_texture()
	m.depth_draw_mode = BaseMaterial3D.DEPTH_DRAW_DISABLED
	q.material = m
	return q


static var _puff_tex: ImageTexture

func _puff_texture() -> ImageTexture:
	if _puff_tex:
		return _puff_tex
	var s := 64
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	var n := FastNoiseLite.new()
	n.frequency = 0.08
	n.seed = 3
	for y in s:
		for x in s:
			var d := Vector2(x - s * 0.5 + 0.5, y - s * 0.5 + 0.5).length() / (s * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			a = a * a * (3.0 - 2.0 * a)
			a *= 0.65 + 0.35 * n.get_noise_2d(x, y)
			img.set_pixel(x, y, Color(1, 1, 1, clampf(a, 0.0, 1.0)))
	_puff_tex = ImageTexture.create_from_image(img)
	return _puff_tex


func _noise_texture(size: int, octaves: int, freq: float) -> ImageTexture:
	var n := FastNoiseLite.new()
	n.frequency = freq
	n.fractal_octaves = octaves
	n.seed = 17
	var img := n.get_seamless_image(size, size)
	return ImageTexture.create_from_image(img)


static func _cloud_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled;
uniform sampler2D cloud_tex : repeat_enable, filter_linear_mipmap;
uniform vec2 scroll;
uniform float cover = 0.7;
uniform float scale = 1100.0;
uniform float layer_alpha = 1.0;
uniform vec4 col_top : source_color;
uniform vec4 col_bottom : source_color;
varying vec3 wpos;
void vertex() {
	wpos = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz;
}
void fragment() {
	vec2 uv = (wpos.xz + scroll) / scale;
	float n = texture(cloud_tex, uv).r * 0.65 + texture(cloud_tex, uv * 2.7 + vec2(0.31, 0.17)).r * 0.35;
	float a = smoothstep(1.0 - cover - 0.12, 1.0 - cover + 0.18, n);
	// fade right next to the camera, so flying through a sheet isn't a hard line
	a *= smoothstep(6.0, 70.0, length(VERTEX));
	float shade = 0.85 + 0.3 * n;
	ALBEDO = (FRONT_FACING ? col_top.rgb : col_bottom.rgb) * shade;
	ALPHA = a * layer_alpha;
}
"""
	return s


static func _overlay_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type canvas_item;
uniform vec4 tint : source_color = vec4(0.74, 0.62, 0.46, 1.0);
uniform float amount = 0.0;
uniform sampler2D noise_tex : repeat_enable, filter_linear;
uniform vec2 drift = vec2(0.03, 0.01);
void fragment() {
	vec2 uv = UV * vec2(1.8, 1.0);
	float n = texture(noise_tex, uv * 0.6 + drift * TIME).r * 0.6 + texture(noise_tex, uv * 1.7 - drift * TIME * 1.9).r * 0.4;
	vec2 c = UV - 0.5;
	float a = amount * (0.7 + 0.6 * n) * (0.9 + 0.5 * dot(c, c));
	COLOR = vec4(tint.rgb * (0.85 + 0.3 * n), clamp(a, 0.0, 0.96));
}
"""
	return s
