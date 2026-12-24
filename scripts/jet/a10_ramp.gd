class_name A10Ramp
extends Node3D
## Where the A-10 stands: a concrete apron at a desert air base, with shelters, a runway, a target
## tank out on the range for the Maverick to look at, a sun and a sky. Light enough for a phone:
## one ground plane with its markings in the shader, and a few simple buildings.

const GROUND := -2.2                      # metres below the cockpit floor

var sun: DirectionalLight3D
var env: Environment
var night := false
var _ground: ShaderMaterial
var _sky: ProceduralSkyMaterial
var _stars: ImageTexture
var _lamps := {}                          # exterior light name -> Array of lights


func _ready() -> void:
	sun = DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-38, 23, 0)
	add_child(sun)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	_sky = ProceduralSkyMaterial.new()        # the same kind of sky as over the maps, which every phone draws
	_sky.sky_curve = 0.12
	_sky.sun_angle_max = 6.0
	_sky.sun_curve = 0.08
	var dots := Image.create(1024, 512, false, Image.FORMAT_RGBA8)
	dots.fill(Color(1, 1, 1, 0))
	var dice := RandomNumberGenerator.new()
	dice.seed = 5
	for k in 420:
		dots.set_pixel(dice.randi() % 1024, dice.randi() % 250, Color(0.85, 0.9, 1.0, dice.randf_range(0.2, 0.9)))
	_stars = ImageTexture.create_from_image(dots)
	env.sky = Sky.new()
	env.sky.sky_material = _sky
	env.sky.radiance_size = Sky.RADIANCE_SIZE_64      # and the same settings: the sky's own QUALITY mode is used nowhere else
	if A10Loader.plain.has("sky"):            # a phone that went down drawing it gets one flat colour
		env.background_mode = Environment.BG_COLOR
		env.sky = null
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_white = 1.4
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	set_night(false)


## The apron, the buildings and the aircraft's lights on them.
func lay_ground() -> void:
	var less: int = A10Loader.plain.get("ground", 0)
	if less > 1: return
	if less > 0:
		_plain_ground()
		return
	_make_ground()
	_make_base()
	_make_lamps()
	set_night(night)


func set_night(on: bool) -> void:
	night = on
	sun.light_color = Color(0.62, 0.72, 1.0) if on else Color(1.0, 0.93, 0.82)
	sun.light_energy = 0.09 if on else 1.55
	env.ambient_light_color = Color(0.25, 0.32, 0.5) if on else Color(0.86, 0.88, 0.92)
	env.ambient_light_energy = 0.16 if on else 0.95
	var low := Color(0.03, 0.03, 0.05) if on else Color(0.80, 0.76, 0.68)
	env.background_color = Color(0.03, 0.03, 0.05) if on else Color(0.42, 0.55, 0.70)
	_sky.sky_top_color = Color(0.006, 0.01, 0.03) if on else Color(0.16, 0.36, 0.66)
	_sky.sky_horizon_color = low
	_sky.ground_horizon_color = low
	_sky.ground_bottom_color = low
	_sky.sky_cover = _stars if on else null
	if _ground: _ground.set_shader_parameter("haze", Color(0.03, 0.03, 0.05) if on else Color(0.80, 0.76, 0.68))


## Bare concrete to the horizon, for a phone that can't draw the painted one.
func _plain_ground() -> void:
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.24, 0.225, 0.19)
	m.roughness = 0.95
	_lay(m)


func _lay(mat: Material) -> void:
	var g := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(16000, 16000)
	g.mesh = pm
	g.material_override = mat
	g.position.y = GROUND
	g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(g)


func _make_ground() -> void:
	_ground = ShaderMaterial.new()
	_ground.shader = Shader.new()
	_ground.shader.code = """
shader_type spatial;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform vec3 haze : source_color;
varying vec3 w;
float line(float d, float wide) { return 1.0 - smoothstep(wide, wide + 0.03 + fwidth(d), abs(d)); }
void vertex() { w = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	float n = texture(noise, w.xz * 0.004).r;
	float f = texture(noise, w.xz * 0.11).r;
	vec3 sand = mix(vec3(0.46, 0.35, 0.22), vec3(0.62, 0.50, 0.34), n * 0.7 + f * 0.3);
	float edge = (f - 0.5) * 3.0;
	float apron = step(abs(w.x + 10.0), 130.0 + edge) * step(-150.0 + edge, w.z) * step(w.z, 70.0 + edge);
	float taxi = step(abs(w.x), 12.0 + edge * 0.3) * step(w.z, -140.0) * step(-420.0, w.z);
	float runway = step(abs(w.z + 440.0), 25.0 + edge * 0.3) * step(abs(w.x), 1500.0);
	vec3 slab = vec3(0.50, 0.485, 0.45) * (0.86 + 0.22 * n + 0.10 * f);
	vec2 j = abs(fract(w.xz / 7.6) - 0.5) * 7.6;
	float joint = max(1.0 - smoothstep(0.02, 0.05 + fwidth(w.x), 3.8 - j.x), 1.0 - smoothstep(0.02, 0.05 + fwidth(w.z), 3.8 - j.y));
	slab *= 1.0 - 0.35 * joint * exp(-length(w.xz) * 0.02);
	float oil = smoothstep(0.55, 0.8, texture(noise, w.xz * 0.05 + 0.3).r) * exp(-length(w.xz) * 0.06);
	slab *= 1.0 - 0.35 * oil;
	slab = mix(slab, vec3(0.72, 0.53, 0.05), line(w.x, 0.09) * step(w.z, 30.0) * 0.85);
	slab = mix(slab, vec3(0.7), line(w.z - 6.0, 0.06) * step(abs(w.x), 2.5) * 0.7);
	vec3 tar = vec3(0.17, 0.165, 0.16) * (0.8 + 0.4 * n);
	tar = mix(tar, vec3(0.75), line(w.z + 440.0, 0.3) * step(fract(w.x / 60.0), 0.6));
	vec3 c = mix(sand, slab, max(apron, taxi));
	c = mix(c, tar, runway);
	float far = length(w.xz);
	float h = 1.0 - exp(-far * 0.00055);
	c = c * c * 0.9;                       // the colours above are as the eye sees them
	ALBEDO = c * (1.0 - h);
	EMISSION = haze * h;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}"""
	var n := FastNoiseLite.new()
	n.frequency = 0.018
	n.fractal_octaves = 4
	var im := n.get_seamless_image(256, 256)
	im.generate_mipmaps()
	_ground.set_shader_parameter("noise", ImageTexture.create_from_image(im))
	_lay(_ground)


func _make_base() -> void:
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.50, 0.45, 0.37)
	paint.roughness = 0.95
	var dark := StandardMaterial3D.new()
	dark.albedo_color = Color(0.10, 0.10, 0.095)
	dark.roughness = 0.9
	var arch := _arch_mesh(13.0, 34.0)
	for k in 4:
		for side: float in [-1.0, 1.0]:
			var at := Vector3(side * 92.0 - 10.0, GROUND, 20.0 - k * 46.0)
			_put(arch, paint, at, Vector3(0, side * 90.0, 0))
			var door := BoxMesh.new()
			door.size = Vector3(19.0, 8.0, 0.4)
			_put(door, dark, at + Vector3(-side * 17.2, 4.0, 0), Vector3(0, side * 90.0, 0))
	for k in 6:                               # sand-filled blast walls on both sides of the stand
		var wall := BoxMesh.new()
		wall.size = Vector3(1.6, 3.0, 7.0)
		_put(wall, paint, Vector3(-24.0 if k < 3 else 24.0, GROUND + 1.5, 6.0 - (k % 3) * 7.3), Vector3.ZERO)
	var shaft := BoxMesh.new()
	shaft.size = Vector3(6, 19, 6)
	_put(shaft, paint, Vector3(-150, GROUND + 9.5, -300), Vector3.ZERO)
	var cab := BoxMesh.new()
	cab.size = Vector3(9.5, 3.6, 9.5)
	_put(cab, dark, Vector3(-150, GROUND + 20.5, -300), Vector3(0, 45, 0))
	for v: Array in [["humvee", Vector3(-16.0, GROUND, -17.0), 205.0], ["t72", Vector3(26.0, GROUND, -940.0), 60.0]]:
		var path := "res://models/vehicles/%s.glb" % v[0]
		if ResourceLoader.exists(path):
			var car: Node3D = (load(path) as PackedScene).instantiate()
			car.position = v[1]
			car.rotation_degrees.y = v[2]
			add_child(car)


func _put(mesh: Mesh, mat: Material, at: Vector3, turn: Vector3) -> void:
	var m := MeshInstance3D.new()
	m.mesh = mesh
	m.material_override = mat
	m.position = at
	m.rotation_degrees = turn
	m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(m)


## A hardened aircraft shelter: a flattened concrete arch, closed at the back.
static func _arch_mesh(half: float, deep: float) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 14
	for k in n:
		var a := PI * k / n
		var b := PI * (k + 1) / n
		var p := Vector3(-cos(a) * half, sin(a) * half * 0.75, 0)
		var q := Vector3(-cos(b) * half, sin(b) * half * 0.75, 0)
		var f := Vector3(0, 0, deep * 0.5)
		for v: Vector3 in [p - f, q - f, p + f, q - f, q + f, p + f]:
			st.set_normal(Vector3(v.x, v.y / 0.75, 0).normalized())
			st.add_vertex(v)
		for z: float in [-1.0, 1.0]:
			var c := f * z
			for v: Vector3 in ([c, p + c, q + c] if z > 0.0 else [c, q + c, p + c]):
				st.set_normal(Vector3(0, 0, z))
				st.add_vertex(v)
	return st.commit()


# --- the aircraft's own lights, seen on the ground around it ----------------------------------------------
func _make_lamps() -> void:
	var omni := func(at: Vector3, col: Color, far: float, power: float) -> OmniLight3D:
		var l := OmniLight3D.new()
		l.position = at
		l.light_color = col
		l.omni_range = far
		l.light_energy = power
		l.shadow_enabled = false
		l.light_specular = 0.0
		return l
	var spot := func(at: Vector3, turn: Vector3, wide: float, far: float, power: float) -> SpotLight3D:
		var l := SpotLight3D.new()
		l.position = at
		l.rotation_degrees = turn
		l.spot_angle = wide
		l.spot_range = far
		l.light_energy = power
		l.light_color = Color(1.0, 0.95, 0.84)
		l.shadow_enabled = false
		l.light_specular = 0.0
		return l
	_lamps = {
		"position": [omni.call(Vector3(-8.9, 0.1, 5.7), Color(1.0, 0.08, 0.04), 9.0, 2.0), omni.call(Vector3(8.9, 0.1, 5.7), Color(0.05, 1.0, 0.25), 9.0, 2.0)],
		"formation": [omni.call(Vector3(-4.0, -1.2, 1.0), Color(0.5, 1.0, 0.3), 5.0, 0.7), omni.call(Vector3(4.0, -1.2, 1.0), Color(0.5, 1.0, 0.3), 5.0, 0.7)],
		"anti": [omni.call(Vector3(0, 1.8, 3.0), Color(1.0, 0.95, 0.9), 30.0, 5.0)],
		"nose": [spot.call(Vector3(0.0, -1.0, -2.4), Vector3(-25, 0, 0), 30.0, 14.0, 4.0)],
		"landing": [spot.call(Vector3(0.34, -0.87, 0.2), Vector3(-7, 0, 0), 22.0, 120.0, 70.0)],
		"taxi": [spot.call(Vector3(0.34, -1.3, 0.2), Vector3(-13, 0, 0), 38.0, 60.0, 30.0)],
		"receiver": [spot.call(Vector3(0.0, 0.9, -1.2), Vector3(-30, 0, 0), 40.0, 5.0, 2.0)],
	}
	for k: String in _lamps:
		for l: Light3D in _lamps[k]:
			l.set_meta("full", l.light_energy)
			l.visible = false
			add_child(l)


func show_lights(on: Dictionary) -> void:
	for k: String in _lamps:
		var x: float = on.get(k, 0.0)
		for l: Light3D in _lamps[k]:
			l.visible = x > 0.01 and night      # by day they are too weak to see on the ground
			l.light_energy = float(l.get_meta("full")) * x
