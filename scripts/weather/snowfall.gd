class_name Snowfall
extends MeshInstance3D
## Falling snow round the camera: one mesh of small quads (one draw call, no particle system). The shader puts
## each flake somewhere in a box ahead of the camera that wraps round, so the flakes stay where they are in the
## world as the camera moves, and draws them out into streaks by how fast they pass the eye. None right at the eye or
## inside the aircraft.

const BOX := Vector3(34.0, 22.0, 34.0)
const AHEAD := 12.0
const FALL := 1.6                       # m/s

var wind := Vector3.ZERO
var heli: Helicopter
var light_k := 1.0
var _mat: ShaderMaterial
var _drift := [0.0, 0.0, 0.0]           # how far the air has moved, m (64 bit)
var _was := Vector3.INF
var _vel := Vector3.ZERO


## `amount` 0..1: 1 is a blizzard.
func setup(amount: float, p_wind: Vector3) -> void:
	name = "Snowfall"
	top_level = true
	wind = p_wind
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	layers = SightDisplay.MAP_LABEL_LAYER           # round this camera only, not in front of the gunner's sight
	extra_cull_margin = 60.0
	mesh = _flakes(int(1300.0 * amount * (0.5 if GraphicsQuality.current == "low" else 1.0)))
	_mat = ShaderMaterial.new()
	_mat.shader = Shader.new()
	_mat.shader.code = SHADER
	_mat.set_shader_parameter("box", BOX)
	material_override = _mat


## `eye`: the camera's place in the world.
func follow(eye: Transform3D, dt: float) -> void:
	var p := eye.origin
	if _was != Vector3.INF and dt > 0.0:
		var v := (p - _was) / dt
		# a cut to another view is no speed
		_vel = _vel.lerp(v, minf(1.0, dt * 12.0)) if v.length() < 400.0 else Vector3.ZERO
	_was = p
	var air := Vector3(wind.x, -FALL, wind.z)
	var centre := p - eye.basis.z * AHEAD
	transform = Transform3D(Basis.IDENTITY, centre)
	var shift := Vector3.ZERO
	for k in 3:
		_drift[k] = fposmod(_drift[k] + air[k] * dt, BOX[k])
		shift[k] = fposmod(_drift[k] - centre[k], BOX[k]) / BOX[k]
	_mat.set_shader_parameter("shift", shift)
	_mat.set_shader_parameter("passing", (air - _vel).limit_length(90.0))
	_mat.set_shader_parameter("light", light_k)
	if heli and p.distance_to(heli.global_position) < 40.0:
		_mat.set_shader_parameter("cabin", Projection(heli.global_transform.affine_inverse()))
		_mat.set_shader_parameter("cabin_half", cabin(heli.def))
	else:
		_mat.set_shader_parameter("cabin_half", Vector3.ZERO)


## Half the size of the aircraft's body, from the points it can crash on.
static func cabin(def: AircraftDef) -> Vector3:
	var half := Vector3(1.2, 3.0, 4.0)
	for p: Array in def.flight.get("contacts", []):
		if p[1] == "fuselage":
			half = half.max((p[0] as Vector3).abs())
	return half


static func _flakes(count: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 1224
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for i in count:
		var at := Vector3(rng.randf(), rng.randf(), rng.randf())
		for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			verts.append(at)
			uvs.append(c)
		idx.append_array([i * 4, i * 4 + 1, i * 4 + 2, i * 4, i * 4 + 2, i * 4 + 3])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	return m


const SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform vec3 box;
uniform vec3 shift;
uniform vec3 passing;           // the flakes' speed past the eye, m/s
uniform mat4 cabin;
uniform vec3 cabin_half;
uniform float light = 1.0;
varying float fade;

void vertex() {
	vec3 rel = fract(VERTEX + shift) - 0.5;
	vec3 at = MODEL_MATRIX[3].xyz + rel * box;
	vec4 eye = VIEW_MATRIX * vec4(at, 1.0);
	float d = length(eye.xyz);
	vec3 edge = smoothstep(vec3(0.5), vec3(0.38), abs(rel));
	fade = edge.x * edge.y * edge.z * smoothstep(1.6, 3.5, d);
	vec3 in_cabin = abs((cabin * vec4(at, 1.0)).xyz);
	if (all(lessThan(in_cabin, cabin_half))) fade = 0.0;
	// drawn out along the way it goes past in a fiftieth of a second
	vec2 streak = (VIEW_MATRIX * vec4(passing, 0.0)).xy * 0.02;
	float len = length(streak);
	vec2 along = len > 0.001 ? streak / len : vec2(0.0, 1.0);
	float pixel = 2.0 * max(-eye.z, 0.1) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float r = max(0.022 + 0.018 * fract(VERTEX.x * 91.0), pixel * 0.9);
	fade *= mix(0.95, 0.45, smoothstep(0.1, 1.2, len));
	r *= step(0.01, fade);
	eye.xy += along * UV.y * (r + len * 0.5 * step(0.01, fade)) + vec2(-along.y, along.x) * UV.x * r;
	POSITION = PROJECTION_MATRIX * eye;
}

void fragment() {
	ALBEDO = vec3(0.90, 0.93, 0.98) * light;
	ALPHA = (1.0 - smoothstep(0.3, 1.0, dot(UV, UV))) * fade;
}
"""
