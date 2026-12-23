class_name OilFires
extends Node3D
## The burning oil wells of the Burgan field (Gulf War map): a roaring flame on every wellhead and
## a column of black smoke that climbs, bends over with the wind and trails off for more than a
## kilometre, so the field is a landmark from anywhere on the map.
##
## Cheap enough for phones: all the smoke is one MultiMesh and all the flames another (two draw
## calls); the puffs are moved by the vertex shader, nothing runs per puff on the CPU.

const PUFFS := 24                  # per well
const RISE := 330.0                # metres the smoke climbs
const DRIFT := 1500.0              # ... and how far downwind it reaches before it has thinned out
const LIFE := 75.0                 # seconds a puff takes over it
const LIGHTS := 3                  # wells near the camera that light the ground round them

var terrain: Terrain
var _smoke_mat: ShaderMaterial
var _flame_mat: ShaderMaterial
var _lights: Array[OmniLight3D] = []
var _heads := PackedVector3Array()
var _t := 0.0


func setup(t: Terrain) -> void:
	name = "OilFires"
	terrain = t
	for w: Vector2 in GulfLayout.WELLS:
		_heads.append(Vector3(w.x, t.height(w.x, w.y) + 2.4, w.y))
	var rng := RandomNumberGenerator.new()
	rng.seed = 700
	_smoke_mat = _material(SMOKE)
	_smoke_mat.set_shader_parameter("rise", RISE)
	_smoke_mat.set_shader_parameter("drift", DRIFT)
	_smoke_mat.set_shader_parameter("life", LIFE)
	_flame_mat = _material(FLAME)
	var noise := NoiseTexture2D.new()
	noise.width = 128
	noise.height = 128
	noise.seamless = true
	var fn := FastNoiseLite.new()
	fn.seed = 12
	fn.frequency = 0.035
	fn.fractal_octaves = 3
	noise.noise = fn
	_smoke_mat.set_shader_parameter("noise_tex", noise)
	_flame_mat.set_shader_parameter("noise_tex", noise)
	var smoke := []
	var flames := []
	for i in _heads.size():
		var strength := rng.randf_range(0.75, 1.25)
		flames.append([_heads[i], Color(rng.randf(), rng.randf(), strength, 0.0)])
		for k in PUFFS:
			smoke.append([_heads[i], Color((k + rng.randf() * 0.6) / PUFFS, rng.randf(), strength, rng.randf())])
	add_child(_multimesh("Smoke", smoke, _smoke_mat, 1.0))
	add_child(_multimesh("Flames", flames, _flame_mat, 0.0))
	for k in LIGHTS:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.52, 0.18)
		l.omni_range = 130.0
		l.shadow_enabled = false
		l.visible = false
		add_child(l)
		_lights.append(l)


func _process(dt: float) -> void:
	var w := Weather.current
	if w:
		_smoke_mat.set_shader_parameter("wind", Vector2(w.wind.x, w.wind.z))
		if w.env:
			_smoke_mat.set_shader_parameter("haze", w.env.fog_light_color)
			_smoke_mat.set_shader_parameter("haze_density", w.env.fog_density)
		_smoke_mat.set_shader_parameter("light", clampf(w.light_k, 0.06, 1.0))
	_t += dt
	var cam := get_viewport().get_camera_3d()
	if cam == null or GraphicsQuality.current == "low":
		return
	# light up the ground round the nearest wells
	var at := cam.global_position
	var order := []
	for h in _heads:
		var d := h.distance_to(at)
		if d < 1400.0:
			order.append([d, h])
	order.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])
	for k in _lights.size():
		var l := _lights[k]
		l.visible = k < order.size()
		if l.visible:
			l.global_position = (order[k][1] as Vector3) + Vector3(0, 14.0, 0)
			l.light_energy = 5.0 + 0.9 * sin(_t * 11.0 + k * 2.0) + 0.6 * sin(_t * 17.3 + k)


func _multimesh(node_name: String, items: Array, mat: Material, spread: float) -> MultiMeshInstance3D:
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE
	quad.material = mat
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = quad
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, items[i][0]))
		mm.set_instance_custom_data(i, items[i][1])
	var mi := MultiMeshInstance3D.new()
	mi.name = node_name
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	# the shader moves the puffs a long way from their wells: tell the culling where they may be
	var box := AABB(_heads[0], Vector3.ZERO)
	for h in _heads:
		box = box.expand(h)
	mi.custom_aabb = box.grow(80.0 + spread * (DRIFT + 200.0))
	return mi


static func _material(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = code
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


## INSTANCE_CUSTOM: phase, seed, strength, spin.
const SMOKE := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, world_vertex_coords, shadows_disabled, fog_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;
uniform vec3 haze : source_color = vec3(0.7, 0.66, 0.58);
uniform float haze_density = 0.0003;
uniform vec2 wind = vec2(2.0, 2.0);
uniform float light = 1.0;
uniform float rise = 330.0;
uniform float drift = 1500.0;
uniform float life = 75.0;

varying float age;
varying float seed;
varying float near_fade;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	age = fract(TIME / life + c.x);
	seed = c.y;
	float speed = length(wind);
	vec2 dir = speed > 0.1 ? wind / speed : vec2(0.7, 0.7);
	// it shoots up out of the flame, then the wind lays it over
	float up = rise * c.z * (1.0 - exp(-age * 4.5));
	float away = drift * pow(age, 1.35) * clamp(0.45 + speed * 0.09, 0.45, 1.4);
	vec3 centre = MODEL_MATRIX[3].xyz + vec3(dir.x * away, up + 16.0, dir.y * away);
	centre.xz += vec2(-dir.y, dir.x) * (c.w - 0.5) * 150.0 * age;
	float size = mix(20.0, 270.0, pow(age, 0.62)) * (0.85 + 0.3 * c.w);
	float a = (c.w - 0.5) * 5.0 + age * (c.y - 0.5) * 3.0;
	vec2 q = UV - 0.5;
	q = vec2(q.x * cos(a) - q.y * sin(a), q.x * sin(a) + q.y * cos(a));
	VERTEX = centre + (INV_VIEW_MATRIX[0].xyz * q.x - INV_VIEW_MATRIX[1].xyz * q.y) * size;
	near_fade = smoothstep(15.0, 110.0, distance(centre, INV_VIEW_MATRIX[3].xyz) - size * 0.2);
}

void fragment() {
	vec2 d = UV - 0.5;
	float r = length(d) * 2.0;
	float n = texture(noise_tex, UV * 0.8 + vec2(seed * 7.0, seed * 3.0 - TIME * 0.01)).r;
	float body = smoothstep(1.0, 0.25, r + (n - 0.5) * 0.9);
	float fade = smoothstep(0.0, 0.03, age) * pow(1.0 - age, 0.8);
	ALPHA = body * fade * mix(0.92, 0.62, age) * near_fade;
	vec3 black = vec3(0.022, 0.020, 0.019);
	vec3 brown = vec3(0.16, 0.135, 0.11);
	vec3 col = mix(black, brown, clamp(age * 0.8 + (n - 0.5) * 0.35, 0.0, 1.0)) * light;
	// lit from below by its own fire just above the well
	col += vec3(0.75, 0.24, 0.04) * (1.0 - smoothstep(0.0, 0.05, age)) * (0.4 + n);
	// its own haze, thinner than the fog on the ground: the columns stay black against the sky
	col = mix(col, haze, 1.0 - exp(-length(VERTEX) * haze_density * 0.4));
	ALBEDO = col;
}
"""

const FLAME := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, world_vertex_coords, shadows_disabled;

uniform sampler2D noise_tex : repeat_enable, filter_linear_mipmap;

varying float seed;

void vertex() {
	vec4 c = INSTANCE_CUSTOM;
	seed = c.x;
	vec3 base = MODEL_MATRIX[3].xyz;
	vec3 right = normalize(vec3(INV_VIEW_MATRIX[0].x, 0.0, INV_VIEW_MATRIX[0].z));
	VERTEX = base + right * (UV.x - 0.5) * 24.0 * c.z + vec3(0.0, (1.0 - UV.y) * 46.0 * c.z - 1.0, 0.0);
}

void fragment() {
	float y = 1.0 - UV.y;
	float n = texture(noise_tex, vec2(UV.x * 0.9 + seed * 5.0, UV.y * 0.6 + TIME * 0.95)).r;
	float n2 = texture(noise_tex, vec2(UV.x * 2.1 - seed * 3.0, UV.y * 1.4 + TIME * 1.7)).r;
	float x = abs(UV.x - 0.5 + (n - 0.5) * 0.5 * y) * 2.0;
	// a narrow jet at the wellhead that opens out into a ragged ball
	float width = mix(0.07, 0.75, smoothstep(0.0, 0.55, y)) * (1.0 - smoothstep(0.5, 1.0, y + (n2 - 0.5) * 0.35));
	float f = smoothstep(width, width * 0.25, x);
	vec3 hot = vec3(1.0, 0.62, 0.16);
	vec3 red = vec3(0.85, 0.16, 0.015);
	ALBEDO = mix(red, hot, clamp(f * 1.3 - y * 0.7 + (n2 - 0.5) * 0.6, 0.0, 1.0)) * (1.1 + 0.5 * n2);
	ALPHA = f * (0.8 + 0.2 * n2);
}
"""
