class_name NightWorld
extends Node3D
## Dusk and night over the valley: the sun low and red or the moon and stars, the dark, lamps in
## the village windows and lights round the base, and what the pilot has against the dark:
##  - NVG: night vision goggles. The picture is brightened (the camera's exposure, so it costs
##    nothing) and turned green with grain by one full-screen pass; only while they are on.
##  - IR strobes on every friendly aircraft, only seen through the goggles.
##  - LANDING LT: a spotlight under the nose. Lights up the LZ, and every insurgent for miles
##    sees you.
##  - ILLUM FLARE: a parachute flare fired ahead that lights the ground for about a minute.
##    Four a sortie, the FOB crew reloads them.
## At night the enemy can't see an unlit aircraft as far (TimeOfDay.enemy_range); nav lights,
## the landing light or a flare overhead give you away. Tracers glow.
##
## The time of day is picked on the main menu (TIME), a mission may fix its own, and co-op flies
## in the host's. Phones: one extra full-screen pass with NVG on, a few cheap lights, no shadows
## at night (the moon doesn't cast any here, which saves the shadow pass).

## The time of day of the game being played (null in menus and tests).
static var current: NightWorld
## Co-op: the host's time of day ("" = the player's own setting).
static var forced_id := ""
## The time of day the last game started with (co-op host sends it to the others).
static var last_id := ""

const MAX_FLARES_LIT := 3            # live flare lights at once (phones)
const WINDOW_SHARE := 0.4            # share of house windows with a lamp in them
const STROBE_PERIOD := 1.1

var t: Dictionary = TimeOfDay.resolve("day")
var env: Environment
var sun: DirectionalLight3D
var heli: Helicopter
var controls: TouchControls
var nvg_on := false
var landing_light_on := false
var flares_left := TimeOfDay.FLARES
## Burning flares: {node, light, pos, vel, age}.
var flares: Array = []

var _base_exposure := 1.05
## What the sky, the fog and the light were before the night fell and after (set_dawn goes back between them).
var _day := {}
var _dark := {}
var _nvg_layer: CanvasLayer
var _nvg_rect: ColorRect
var _nvg_mat: ShaderMaterial
var _strobe_mesh: QuadMesh
var _strobe_mat: StandardMaterial3D
var _strobes := {}                    # Helicopter -> MeshInstance3D
var _landing: SpotLight3D
var _landing_lamp: MeshInstance3D
var _flare_mesh: SphereMesh
var _flare_mat: StandardMaterial3D
var _scan_t := 0.0
var _t := 0.0


## Which time of day a new game gets: co-op's forced one, else the mission's own, else the
## player's setting (RANDOM rolls).
static func choose() -> Dictionary:
	var s := NetSession.session()
	var coop := forced_id != "" and s != null and s.active
	var id := forced_id if coop else MissionDirector.mission_time()
	if id == "":
		id = GameSettings.time_of_day()
	last_id = TimeOfDay.pick(id, randi() % 1000000)
	return TimeOfDay.resolve(last_id)


func _enter_tree() -> void:
	current = self


func _exit_tree() -> void:
	if current == self:
		current = null
	Bullets.night_glow = 1.0


func is_dark() -> bool:
	return float(t["dark"]) > 0.0


## Sun or moon, sky, stars, fog, ambient light, glow, window lamps and base lights.
## Call after the weather has set its sky (this darkens what the weather made).
func setup(tod: Dictionary, environment: Environment, sun_light: DirectionalLight3D, weather: Weather, settlements: Settlements) -> void:
	var weather_id := str(weather.w.get("id", "clear")) if weather else "clear"
	t = tod
	env = environment
	sun = sun_light
	if env:
		_base_exposure = env.tonemap_exposure
	if not is_dark():
		return
	_day = _light_now(weather)
	var dark := float(t["dark"])
	if sun:
		sun.rotation_degrees = Vector3(-float(t["sun_pitch"]), float(t["sun_yaw"]), 0.0)
		sun.light_energy *= float(t["sun"])
		sun.light_color = sun.light_color * Color(t["sun_colour"])
		sun.shadow_enabled = bool(t["shadows"]) and bool(GraphicsQuality.preset()["shadows"]) and FramePace.shadows()   # LOW: never
	if env:
		var k := float(t["sky_k"])
		var tint: Color = t["sky_tint"]
		var mat := env.sky.sky_material as ProceduralSkyMaterial if env.sky else null
		if mat:
			mat.sky_top_color = TimeOfDay.darken(mat.sky_top_color, k, tint)
			mat.sky_horizon_color = TimeOfDay.darken(mat.sky_horizon_color, minf(1.0, k * 1.6), tint)
			mat.ground_horizon_color = TimeOfDay.darken(mat.ground_horizon_color, k, tint)
			mat.ground_bottom_color = TimeOfDay.darken(mat.ground_bottom_color, k, tint)
			mat.sun_angle_max = lerpf(25.0, 4.0, dark)      # the moon is a small disc
			mat.sun_curve = lerpf(0.1, 0.02, dark)
			var clear_sky: bool = weather_id == "clear" or weather_id == "windy"
			if float(t["stars"]) > 0.3 and clear_sky:
				mat.sky_cover = _star_texture()
				mat.sky_cover_modulate = Color(1, 1, 1, float(t["stars"]))
			else:
				mat.sky_cover_modulate = mat.sky_cover_modulate.darkened(1.0 - k)
		env.fog_light_color = TimeOfDay.darken(env.fog_light_color, float(t["fog_k"]), tint)
		if weather:
			# the weather sets the fog colour every frame (brownout, cloud): dim its colours too
			weather.w["fog"] = env.fog_light_color
			weather.light_k = float(t["fog_k"])
		env.fog_sun_scatter *= 1.0 - dark * 0.8
		var amb: Color = t["ambient"]
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = Color(amb.r, amb.g, amb.b)
		env.ambient_light_energy = amb.a
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		# tracers, flares and lamps bloom a little (a few small glow levels only)
		env.glow_enabled = true
		for i in 7:
			env.set_glow_level(i, 1.0 if i in [1, 2, 3] else 0.0)
		env.glow_intensity = 0.7 * dark
		env.glow_bloom = 0.0
		env.glow_hdr_threshold = 1.2
		env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	_weather = weather
	_dark = _light_now(weather)
	Bullets.night_glow = 1.0 + dark * 1.2
	if dark >= 0.4 and settlements:
		_build_windows(settlements)
		_build_base_lights()
	print("Time of day: %s" % t["name"])


var _weather: Weather

func _light_now(weather: Weather) -> Dictionary:
	var mat := env.sky.sky_material as ProceduralSkyMaterial if env and env.sky else null
	return {"top": mat.sky_top_color, "low": mat.sky_horizon_color, "ground": mat.ground_horizon_color, "bottom": mat.ground_bottom_color,
		"cover": mat.sky_cover_modulate.a, "fog": env.fog_light_color, "k": weather.light_k if weather else 1.0} if mat else {}


## The night ends: `k` 0 is the night as it was, 1 the grey light just before the sun is up. The stars go out, the
## enemy sees further again and the goggles are worth less.
func set_dawn(k: float) -> void:
	if _dark.is_empty() or not is_dark():
		return
	var pale := Color(0.92, 0.80, 0.78)            # the sky over the hills in the first light
	var of := func(id: String, share: float) -> Color:
		return (_dark[id] as Color).lerp((_day[id] as Color) * pale, k * share)
	var mat := env.sky.sky_material as ProceduralSkyMaterial
	mat.sky_top_color = of.call("top", 0.6)
	mat.sky_horizon_color = of.call("low", 0.85)
	mat.ground_horizon_color = of.call("ground", 0.7)
	mat.ground_bottom_color = of.call("bottom", 0.6)
	mat.sky_cover_modulate.a = float(_dark["cover"]) * (1.0 - k)
	env.fog_light_color = of.call("fog", 0.6)
	if _weather:
		_weather.w["fog"] = env.fog_light_color
		_weather.light_k = lerpf(_dark["k"], _day["k"], k * 0.6)
	var preset: Dictionary = TimeOfDay.PRESETS[t["id"]]
	var amb: Color = preset["ambient"]
	env.ambient_light_color = Color(amb.r, amb.g, amb.b).lerp(Color(0.62, 0.62, 0.70), k)
	env.ambient_light_energy = lerpf(amb.a, 1.0, k)
	t["enemy_range"] = lerpf(preset["enemy_range"], 0.9, k)
	t["nvg_gain"] = lerpf(preset["nvg_gain"], 1.4, k)
	set_nvg(nvg_on)


## The player's aircraft, its controls, and the world (the goggles' layer goes on it).
func attach(h: Helicopter, c: TouchControls, parent: Node) -> void:
	heli = h
	controls = c
	if not is_dark():
		return
	controls.hidden_buttons.erase("nvg")
	controls.hidden_buttons.erase("landing_light")
	controls.hidden_buttons.erase("illum")
	controls.action.connect(_on_action)
	_update_labels()
	_build_nvg(parent)
	_build_landing_light()
	heli.aircraft_changed.connect(_place_landing_light)
	_scan_aircraft()
	if float(t["dark"]) >= 0.9:
		controls.show_message("NIGHT: MENU > NVG for the goggles, LANDING LT and ILLUM FLARE", 5.0)


## FOB rearm: new flares.
func rearm() -> void:
	if is_dark() and flares_left < TimeOfDay.FLARES:
		flares_left = TimeOfDay.FLARES
		_update_labels()


## How far the enemy sees aircraft `h`, as a share of a clear day.
func enemy_range(h: Helicopter) -> float:
	if not is_dark():
		return 1.0
	var nav := h.lights_on
	var landing := h == heli and landing_light_on
	return TimeOfDay.enemy_range(t, nav, landing, under_flare(h.global_position))


## Is `p` lit by a burning flare?
func under_flare(p: Vector3) -> bool:
	for f in flares:
		if TimeOfDay.flare_strength(f["age"]) > 0.3 and (f["pos"] as Vector3).distance_to(p) < TimeOfDay.FLARE_RADIUS:
			return true
	return false


func set_nvg(on: bool) -> void:
	nvg_on = on and is_dark()
	if env:
		env.tonemap_exposure = _base_exposure * (float(t["nvg_gain"]) if _nvg_wanted() else 1.0)
	if _nvg_rect:
		_nvg_rect.visible = _nvg_wanted()
	for h in _strobes:
		(_strobes[h] as Node3D).visible = nvg_on
	_update_labels()


## The goggles, or the gunner sight's own low-light camera at night.
func _nvg_wanted() -> bool:
	return nvg_on or (is_dark() and controls != null and controls.sight_mode)


func _on_action(id: String) -> void:
	match id:
		"nvg":
			set_nvg(not nvg_on)
			controls.show_message("NVG ON" if nvg_on else "NVG OFF", 1.2)
		"landing_light":
			landing_light_on = not landing_light_on
			if _landing:
				_landing.visible = landing_light_on
				_landing_lamp.visible = landing_light_on
			controls.show_message("LANDING LIGHT ON: THE ENEMY CAN SEE YOU" if landing_light_on else "LANDING LIGHT OFF", 1.8)
			_update_labels()
		"illum":
			fire_flare()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or not is_dark() or controls == null:
		return
	match k.keycode:
		KEY_J: _on_action("nvg")
		KEY_O: _on_action("landing_light")
		KEY_I: _on_action("illum")


func _update_labels() -> void:
	if controls == null:
		return
	controls.lit["nvg"] = nvg_on
	controls.lit["landing_light"] = landing_light_on
	controls.labels["illum"] = "ILLUM FLARE %d" % flares_left if flares_left > 0 else "NO FLARES"


## Fire an illumination flare ahead of the aircraft: it climbs, pops its chute a few hundred
## metres out and sinks slowly, lighting the ground under it.
func fire_flare() -> bool:
	if heli == null or not is_dark():
		return false
	if flares_left <= 0:
		controls.show_message("NO FLARES LEFT: THE FOB CREW RELOADS THEM", 2.0)
		return false
	flares_left -= 1
	var fwd := -heli.global_transform.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	var p := heli.global_position + fwd * 6.0 + Vector3.UP * 2.0
	var v := heli.fm.vel + fwd * 75.0 + Vector3.UP * 55.0
	_launch_flare(p, v)
	controls.show_message("ILLUMINATION FLARE AWAY (%d LEFT)" % flares_left, 1.8)
	_update_labels()
	return true


func _launch_flare(p: Vector3, v: Vector3) -> void:
	if _flare_mesh == null:
		_flare_mesh = SphereMesh.new()
		_flare_mesh.radius = 0.6
		_flare_mesh.height = 1.2
		_flare_mesh.radial_segments = 8
		_flare_mesh.rings = 4
		_flare_mat = _lamp_mat(Color(1.0, 0.92, 0.75), 14.0)
	var n := MeshInstance3D.new()
	n.mesh = _flare_mesh
	n.material_override = _flare_mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	n.top_level = true
	add_child(n)
	n.global_position = p
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.93, 0.8)
	light.omni_range = TimeOfDay.FLARE_RADIUS
	light.omni_attenuation = 0.35         # nearly flat: one flare lights a whole village
	light.light_energy = 0.0
	light.shadow_enabled = false
	n.add_child(light)
	flares.append({"node": n, "light": light, "pos": p, "vel": v, "age": -3.0})
	# phones: only a few flare lights at once, the oldest gutters out
	var lit := 0
	for i in range(flares.size() - 1, -1, -1):
		if flares[i]["age"] < TimeOfDay.FLARE_BURN:
			lit += 1
			if lit > MAX_FLARES_LIT:
				flares[i]["age"] = TimeOfDay.FLARE_BURN - 1.0


func _process(dt: float) -> void:
	if not is_dark():
		return
	_t += dt
	_update_flares(dt)
	_update_strobes(dt)
	if _nvg_mat:
		_nvg_mat.set_shader_parameter("time", fmod(_t, 100.0))
		if _nvg_rect.visible != _nvg_wanted():
			set_nvg(nvg_on)


func _update_flares(dt: float) -> void:
	var i := 0
	while i < flares.size():
		var f: Dictionary = flares[i]
		f["age"] = float(f["age"]) + dt
		var age: float = f["age"]
		var v: Vector3 = f["vel"]
		if age < 0.0:
			# climbing out on its charge
			v += Vector3(0, -9.8, 0) * dt
			v *= 1.0 - 0.25 * dt
		else:
			# under the chute: sinks slowly, drifts with the wind
			var wind := Weather.current.wind if Weather.current else Vector3.ZERO
			v = v.lerp(Vector3(wind.x, -TimeOfDay.FLARE_SINK, wind.z), clampf(dt * 1.5, 0.0, 1.0))
		f["vel"] = v
		var p: Vector3 = f["pos"] + v * dt
		p += Vector3(sin(_t * 0.7 + i) * 0.4, 0, cos(_t * 0.5 + i) * 0.4) * dt
		f["pos"] = p
		var n: MeshInstance3D = f["node"]
		n.global_position = p
		var s := TimeOfDay.flare_strength(age)
		var light: OmniLight3D = f["light"]
		light.light_energy = s * (4.0 + sin(_t * 23.0 + i) * 0.3)    # it flickers
		light.visible = s > 0.01
		n.scale = Vector3.ONE * maxf(0.3, s)
		if age > TimeOfDay.FLARE_BURN or p.y < -50.0:
			n.queue_free()
			flares.remove_at(i)
			continue
		i += 1


# --- IR strobes ------------------------------------------------------------------------------
func _update_strobes(dt: float) -> void:
	_scan_t -= dt
	if _scan_t <= 0.0:
		_scan_t = 2.0
		_scan_aircraft()
	var on := fmod(_t, STROBE_PERIOD) < 0.07
	for h in _strobes.keys():
		var m: MeshInstance3D = _strobes[h]
		if not is_instance_valid(h):
			_strobes.erase(h)
			continue
		m.visible = nvg_on and on and h.visible


## Friendly aircraft are direct children of the world (the player, wingmen, co-op players); the
## enemy's live under EnemyAir and get no strobe.
func _scan_aircraft() -> void:
	var world := get_parent()
	if world == null:
		return
	for c in world.get_children():
		if c is Helicopter and not _strobes.has(c):
			_add_strobe(c as Helicopter)


func _add_strobe(h: Helicopter) -> void:
	if _strobe_mesh == null:
		_strobe_mesh = QuadMesh.new()
		_strobe_mesh.size = Vector2(1.1, 1.1)
		_strobe_mat = StandardMaterial3D.new()
		_strobe_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_strobe_mat.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		_strobe_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_strobe_mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		_strobe_mat.albedo_texture = _dot_texture()
		_strobe_mat.albedo_color = Color(1, 1, 1)
		_strobe_mat.disable_fog = true
		_strobe_mat.no_depth_test = false
	var m := MeshInstance3D.new()
	m.name = "IRStrobe"
	m.mesh = _strobe_mesh
	m.material_override = _strobe_mat
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	m.visible = false
	h.add_child(m)
	var box := _model_box(h)
	m.position = Vector3(0.0, box.end.y - box.size.y * 0.35, box.end.z - box.size.z * 0.12)
	_strobes[h] = m
	h.aircraft_changed.connect(func() -> void:
		var b := _model_box(h)
		m.position = Vector3(0.0, b.end.y - b.size.y * 0.35, b.end.z - b.size.z * 0.12))


# --- landing light ---------------------------------------------------------------------------
func _build_landing_light() -> void:
	_landing = SpotLight3D.new()
	_landing.name = "LandingLight"
	_landing.light_color = Color(1.0, 0.96, 0.88)
	_landing.light_energy = 9.0
	_landing.spot_range = 230.0
	_landing.spot_angle = 20.0
	_landing.spot_attenuation = 0.9
	_landing.shadow_enabled = false
	_landing.visible = false
	heli.add_child(_landing)
	var lamp_mesh := SphereMesh.new()
	lamp_mesh.radius = 0.16
	lamp_mesh.height = 0.32
	lamp_mesh.radial_segments = 8
	lamp_mesh.rings = 4
	var lm := _lamp_mat(Color(1, 0.97, 0.9), 10.0)
	_landing_lamp = MeshInstance3D.new()
	_landing_lamp.mesh = lamp_mesh
	_landing_lamp.material_override = lm
	_landing_lamp.visible = false
	heli.add_child(_landing_lamp)
	_place_landing_light()


## Under the nose, pointing ahead and down at the ground the pilot is landing on.
func _place_landing_light() -> void:
	if _landing == null:
		return
	var box := _model_box(heli)
	var at := Vector3(0.0, box.position.y + box.size.y * 0.22, box.position.z + box.size.z * 0.12)
	_landing.position = at
	_landing.rotation_degrees = Vector3(-28.0, 0.0, 0.0)
	_landing_lamp.position = at


## The aircraft model's bounds in the aircraft's own frame (-Z the nose).
func _model_box(h: Helicopter) -> AABB:
	var out := AABB(Vector3(-1.5, -1.0, -6.0), Vector3(3.0, 3.5, 13.0))
	if h.model == null:
		return out
	var first := true
	var inv := h.global_transform.affine_inverse()
	for n in h.model.find_children("*", "MeshInstance3D", true, false):
		var mi := n as MeshInstance3D
		if mi.mesh == null or not mi.is_visible_in_tree():
			continue
		var b := (inv * mi.global_transform) * mi.get_aabb()
		if b.size.length() > 40.0:
			continue
		out = b if first else out.merge(b)
		first = false
	return out


# --- the goggles ----------------------------------------------------------------------------
func _build_nvg(parent: Node) -> void:
	_nvg_layer = CanvasLayer.new()
	_nvg_layer.name = "NVG"
	_nvg_layer.layer = 0                 # over the 3D view, under the HUD (layer 1)
	parent.add_child(_nvg_layer)
	_nvg_rect = ColorRect.new()
	_nvg_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_nvg_rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	_nvg_mat = ShaderMaterial.new()
	_nvg_mat.shader = nvg_shader()
	_nvg_rect.material = _nvg_mat
	_nvg_rect.visible = false
	_nvg_layer.add_child(_nvg_rect)


static func nvg_shader() -> Shader:
	var s := Shader.new()
	s.code = """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear_mipmap;
uniform float time = 0.0;
uniform float grain = 0.09;
void fragment() {
	vec3 c = textureLod(screen_tex, SCREEN_UV, 0.0).rgb;
	float l = dot(c, vec3(0.30, 0.59, 0.11));
	// image intensifier: lifts the shadows, soft-clips bright lights into a halo
	l = pow(l, 0.8);
	l = l / (1.0 + l * 0.45);
	vec2 px = floor(SCREEN_UV / SCREEN_PIXEL_SIZE * 0.5);
	float n = fract(sin(dot(px + floor(time * 30.0) * 7.31, vec2(12.9898, 78.233))) * 43758.5453);
	l += (n - 0.5) * grain;
	// the tube's round edge, kept wide so the phone's corners only darken
	vec2 d = (SCREEN_UV - 0.5) * vec2(SCREEN_PIXEL_SIZE.y / SCREEN_PIXEL_SIZE.x, 1.0);
	float vig = mix(0.3, 1.0, smoothstep(0.95, 0.5, length(d)));
	vec3 phosphor = mix(vec3(0.02, 0.09, 0.03), vec3(0.62, 1.0, 0.55), clamp(l, 0.0, 1.0));
	COLOR = vec4(phosphor * vig, 1.0);
}
"""
	return s


# --- lights on the ground ---------------------------------------------------------------------
## Lamps in some of the village windows: one multimesh (one draw call) for the whole map.
func _build_windows(st: Settlements) -> void:
	var picks: Array[Transform3D] = []
	var lamp_of := {}                # window index -> lamp instance
	for i in st.windows.size():
		var p := st.windows[i]
		# the same windows lit every night
		var hsh := absi(int(p.x * 13.0) * 73856093 ^ int(p.z * 13.0) * 19349663)
		if float(hsh % 1000) / 1000.0 >= WINDOW_SHARE:
			continue
		var basis := Basis.IDENTITY if st.window_facing[i] > 0.0 else Basis(Vector3.UP, PI)
		lamp_of[i] = picks.size()
		picks.append(Transform3D(basis, p))
	if picks.is_empty():
		return
	var q := QuadMesh.new()
	q.size = Vector2(1.2, 0.7)         # a little big, so a lit village shows from a few km
	q.material = _lamp_mat(Color(1.0, 0.66, 0.3), 6.0)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = q
	mm.instance_count = picks.size()
	for i in picks.size():
		mm.set_instance_transform(i, picks[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "WindowLamps"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)
	if st.destructibles:
		# a house that falls in: its lamps go out
		st.destructibles.windows_gone.connect(func(w0: int, w1: int) -> void:
			for w in range(w0, w1):
				if lamp_of.has(w):
					mm.set_instance_transform(lamp_of[w], Transform3D(Basis.from_scale(Vector3.ZERO), Vector3(0, -1000, 0))))


## The base at night: edge lights round the three pads, lamps on the guard towers, and one
## floodlight over the main pad so you can find it and land on it.
func _build_base_lights() -> void:
	var dot := SphereMesh.new()
	dot.radius = 0.18
	dot.height = 0.36
	dot.radial_segments = 6
	dot.rings = 3
	var green := _lamp_mat(Color(0.35, 1.0, 0.45), 6.0)
	var amber := _lamp_mat(Color(1.0, 0.8, 0.45), 5.0)
	var mm_green: Array[Vector3] = []
	for pad in [Vector3(0, 0, 0), Vector3(-62, 0, 30), Vector3(62, 0, 30)]:
		var r := 12.5 if pad == Vector3.ZERO else 11.5
		for i in 12:
			var a := TAU * i / 12.0
			mm_green.append(pad + Vector3(cos(a) * r, 0.15, sin(a) * r))
	_dots("PadLights", dot, green, mm_green)
	var w := MapLayout.FOB_WALL
	var towers: Array[Vector3] = []
	for c in [Vector2(w.position.x, w.position.y), Vector2(w.end.x, w.position.y), Vector2(w.position.x, w.end.y), Vector2(w.end.x, w.end.y)]:
		var at: Vector2 = c + (Vector2.ZERO - c).normalized() * 4.0
		var g := CombatMath.ground_y(at.x, at.y) if CombatMath.ground else 0.0
		towers.append(Vector3(at.x, g + 7.6, at.y))
	if MapLayout.germany():
		towers.clear()                     # no guard towers there: the runway's edges instead
		var along := Vector2(cos(GermanyLayout.RUNWAY_YAW), -sin(GermanyLayout.RUNWAY_YAW))
		for k in 13:
			for s: float in [-0.5, 0.5]:
				var q := GermanyLayout.RUNWAY_CENTRE + along * (k - 6) * GermanyLayout.RUNWAY_LENGTH / 12.0 + Vector2(-along.y, along.x) * s * (GermanyLayout.RUNWAY_WIDTH + 2.0)
				towers.append(Vector3(q.x, 0.4, q.y))
	_dots("TowerLamps", dot, amber, towers)
	var flood := OmniLight3D.new()
	flood.name = "PadFlood"
	flood.position = Vector3(0, 14, 18)
	flood.light_color = Color(1.0, 0.9, 0.75)
	flood.light_energy = 2.0
	flood.omni_range = 60.0
	flood.omni_attenuation = 0.5
	flood.shadow_enabled = false
	add_child(flood)


## A light source seen from afar: black and lit only by its own emission, so it is brighter
## than white (HDR) and the night's glow blooms it. Fog off: lamps show through the haze.
static func _lamp_mat(c: Color, e: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color.BLACK
	m.roughness = 1.0
	m.disable_fog = true
	m.emission_enabled = true
	m.emission = c
	m.emission_energy_multiplier = e
	return m


func _dots(n: String, mesh: Mesh, mat: Material, at: Array[Vector3]) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = at.size()
	for i in at.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, at[i]))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = n
	mmi.multimesh = mm
	mmi.material_override = mat
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


# --- textures -------------------------------------------------------------------------------
## Stars on the sky dome (the sky cover texture, so no extra pass): a few hundred dots, brighter
## and denser overhead than at the horizon.
static func _star_texture() -> ImageTexture:
	var w := 2048
	var h := 1024
	var img := Image.create(w, h, false, Image.FORMAT_LA8)      # 2 MB: the stars stay pin-points
	img.fill(Color(1, 1, 1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 1971
	for i in 2600:
		var x := rng.randi() % w
		var y := int(pow(rng.randf(), 1.3) * h * 0.47)    # the upper half is the sky
		var b := pow(rng.randf(), 3.0) * 0.75 + 0.12
		img.set_pixel(x, y, Color(1, 1, 1, b))
	# the Milky Way: a faint band of haze across the sky
	var rng2 := RandomNumberGenerator.new()
	rng2.seed = 7
	for i in 30000:
		var u := rng2.randf()
		var y := int((0.12 + 0.18 * sin(u * TAU) * 0.5 + rng2.randfn(0.0, 0.035)) * h)
		var x := int(u * w)
		if y >= 0 and y < h / 2:
			var c := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(1, 1, 1, minf(1.0, c.a + 0.05)))
	return ImageTexture.create_from_image(img)


static func _dot_texture() -> ImageTexture:
	var n := 32
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	for y in n:
		for x in n:
			var d := Vector2(x - n * 0.5 + 0.5, y - n * 0.5 + 0.5).length() / (n * 0.5)
			var a := clampf(1.0 - d, 0.0, 1.0)
			img.set_pixel(x, y, Color(1, 1, 1, a * a))
	return ImageTexture.create_from_image(img)
