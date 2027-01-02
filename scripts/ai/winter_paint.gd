class_name WinterPaint
extends RefCounted
## Winter camouflage, where the land lies under snow (Winter.on): white oversuits for the soldiers of both sides and
## whitewash over the paint of their vehicles. Only how it looks; what it is worth is in Sight.TONES.

const CLOTH := "res://textures/soldiers/%s_snow.png"     # tools/soldiers/snow.py

static var _mats := {}
static var _noise: ImageTexture


## The soldiers' material of a side ("us", "su"): the oversuit over their colours.
static func soldier(side: String, colour: Texture2D, normal: Texture2D) -> ShaderMaterial:
	var m := _new("suit_" + side, SUIT)
	m.set_shader_parameter("colour", colour)
	m.set_shader_parameter("relief", normal)
	m.set_shader_parameter("cloth", load(CLOTH % side))
	return m


## The player's own hands in first person: white sleeves. Skin is told from cloth by its colour.
static func sleeves(sheet: StandardMaterial3D) -> ShaderMaterial:
	var m := _new("sleeves_%s" % sheet.albedo_texture.resource_path, SLEEVES)
	m.set_shader_parameter("colour", sheet.albedo_texture)
	m.set_shader_parameter("relief", sheet.normal_texture)
	m.set_shader_parameter("tint", sheet.albedo_color)
	return m


## Whitewash over the paint of a vehicle's parts (not its tracks, wheels or the inside).
static func whitewash(model: Node3D, kind: String) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.name == "Track" or mi.name == "Open" or mi.name.begins_with("Wheel") or mi.mesh == null or mi.mesh.get_surface_count() != 1:
			continue
		var was := mi.mesh.surface_get_material(0) as BaseMaterial3D
		if was == null or was.albedo_texture == null:
			continue
		var key := "%s_%d" % [kind, was.get_instance_id()]
		if not _mats.has(key):
			var m := _new(key, WASH)
			m.set_shader_parameter("colour", was.albedo_texture)
			m.set_shader_parameter("orm", was.roughness_texture)
			m.set_shader_parameter("has_orm", was.roughness_texture != null)
			m.set_shader_parameter("noise", _patches())
			m.set_shader_parameter("seed", float(kind.hash() % 97) * 0.37)
		mi.material_override = _mats[key]


static func _new(key: String, code: String) -> ShaderMaterial:
	if not _mats.has(key):
		var m := ShaderMaterial.new()
		m.shader = Shader.new()
		m.shader.code = code
		_mats[key] = m
	return _mats[key]


static func _patches() -> ImageTexture:
	if _noise == null:
		var n := FastNoiseLite.new()
		n.seed = 88
		n.frequency = 0.035
		n.fractal_octaves = 4
		var im := n.get_seamless_image(128, 128)
		im.generate_mipmaps()
		_noise = ImageTexture.create_from_image(im)
	return _noise


const SUIT := """
shader_type spatial;
uniform sampler2D colour : source_color, filter_linear_mipmap;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform sampler2D cloth : filter_linear_mipmap;

// the Compatibility renderer works in screen colours, the phone's in light: count in light on both
vec3 in_light(vec3 c, bool screen) { return screen ? pow(c, vec3(2.2)) : c; }
vec3 back(vec3 c, bool screen) { return screen ? pow(c, vec3(1.0 / 2.2)) : c; }

void fragment() {
	vec3 c = in_light(texture(colour, UV).rgb, OUTPUT_IS_SRGB);
	vec3 s = texture(cloth, UV).rgb;
	// a red cross stays to be seen
	float cross_ = smoothstep(5.0, 9.0, c.r / max(c.g, 0.004)) * step(0.03, c.r);
	float shade = 0.30 + 0.70 * s.g;
	vec3 white = mix(vec3(0.13, 0.125, 0.115), vec3(0.42, 0.455, 0.49), shade) * pow(shade, 1.6);
	ALBEDO = back(mix(c, white, smoothstep(0.35, 0.65, s.r) * (1.0 - cross_)), OUTPUT_IS_SRGB);
	NORMAL_MAP = texture(relief, UV).rgb;
	ROUGHNESS = 0.9;
	SPECULAR = 0.25;
}
"""

const SLEEVES := """
shader_type spatial;
uniform sampler2D colour : source_color, filter_linear_mipmap;
uniform sampler2D relief : hint_normal, filter_linear_mipmap;
uniform vec3 tint : source_color;

vec3 in_light(vec3 c, bool screen) { return screen ? pow(c, vec3(2.2)) : c; }
vec3 back(vec3 c, bool screen) { return screen ? pow(c, vec3(1.0 / 2.2)) : c; }

void fragment() {
	vec3 c = in_light(texture(colour, UV).rgb, OUTPUT_IS_SRGB);
	float skin = smoothstep(0.15, 0.21, c.r) * smoothstep(1.5, 1.75, c.r / max(c.g, 0.004));
	ALBEDO = back(mix(vec3(0.40, 0.43, 0.46), c * in_light(tint, OUTPUT_IS_SRGB), skin), OUTPUT_IS_SRGB);
	NORMAL_MAP = texture(relief, UV).rgb;
	ROUGHNESS = mix(0.9, 0.6, skin);
	SPECULAR = 0.25;
}
"""

const WASH := """
shader_type spatial;
// Lime wash brushed over the paint in the field: in patches, worn thin, none on rubber, glass and bare steel.
uniform sampler2D colour : source_color, filter_linear_mipmap;
uniform sampler2D orm : filter_linear_mipmap;
uniform sampler2D noise : filter_linear_mipmap, repeat_enable;
uniform bool has_orm = true;
uniform float seed = 0.0;
varying vec2 at;
varying float up;

void vertex() {
	at = vec2(VERTEX.z + VERTEX.x * 0.45, VERTEX.y * 1.15 + VERTEX.x * 0.75);
	up = normalize((MODEL_MATRIX * vec4(NORMAL, 0.0)).xyz).y;
}

// the Compatibility renderer works in screen colours, the phone's in light: count in light on both
vec3 in_light(vec3 c, bool screen) { return screen ? pow(c, vec3(2.2)) : c; }
vec3 back(vec3 c, bool screen) { return screen ? pow(c, vec3(1.0 / 2.2)) : c; }

void fragment() {
	vec3 c = in_light(texture(colour, UV).rgb, OUTPUT_IS_SRGB);
	vec3 o = has_orm ? texture(orm, UV).rgb : vec3(1.0, 0.85, 0.0);
	float big = texture(noise, at * 0.21 + seed).r;
	float fine = texture(noise, at * 1.9 + seed).r;
	float top = max(max(c.r, c.g), c.b);
	// paint has colour in it; rubber, glass, steel and the black of the pattern have next to none
	float paint = smoothstep(0.16, 0.30, (top - min(min(c.r, c.g), c.b)) / max(top, 0.004)) * smoothstep(0.006, 0.016, top) * (1.0 - smoothstep(0.20, 0.30, top));
	float wash = smoothstep(0.34, 0.42, big + (fine - 0.5) * 0.16) * (0.80 + 0.20 * smoothstep(0.3, 0.6, fine));
	float snow = smoothstep(0.80, 0.97, up) * smoothstep(0.46, 0.58, fine * 0.5 + big * 0.5) * 0.8;
	// what the paint's own shading says about dirt and corners
	float wear = clamp(top / 0.050, 0.55, 1.12);
	vec3 white = vec3(0.35, 0.37, 0.38) * wear;
	ALBEDO = back(mix(mix(c, white, wash * paint * 0.94), vec3(0.42, 0.46, 0.52), snow * (1.0 - o.b * 0.6)), OUTPUT_IS_SRGB);
	ROUGHNESS = mix(o.g, 0.92, max(wash * paint, snow));
	METALLIC = o.b * (1.0 - max(wash * paint, snow));
}
"""
