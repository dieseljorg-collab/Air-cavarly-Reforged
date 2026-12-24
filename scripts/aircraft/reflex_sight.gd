class_name ReflexSight
extends RefCounted
## The pilot's reflex gunsight: a slanted glass with a lit reticle that stands out in the distance, so
## it stays on the target when the pilot's head moves. Patterns after the DCS manuals: the Huey's XM60,
## the Mi-8's PKV, the Hind's ASP-17V; a plain ring for the Gazelle. The reticle's middle is raised and
## lowered to where the rounds strike, as the pilot does with the elevation knob; it never moves sideways.

const EYE_REACH := 0.45              # the camera is at the pilot's eye when it is this near to it (m)
const MIL := 0.001
const KNOB := Vector2(-160.0, 20.0)  # what the elevation knob can do (mils)

const PATTERNS := ["xm60", "pkv", "asp17", "sfom"]
const CODE := "
shader_type spatial;
render_mode unshaded, blend_mix, cull_disabled, depth_draw_never, shadows_disabled;
uniform int pattern = 0;
uniform vec3 ahead = vec3(0.0, 0.0, -1.0);
uniform vec3 right = vec3(1.0, 0.0, 0.0);
uniform vec3 up = vec3(0.0, 1.0, 0.0);
uniform vec3 tint : source_color = vec3(0.45, 0.55, 0.62);
uniform vec3 amber : source_color = vec3(1.0, 0.55, 0.18);

float line(float d, float half_width, float px) {
	return 1.0 - smoothstep(half_width, half_width + px, abs(d));
}

void fragment() {
	// where this ray of light points, in mils from the reticle's middle
	vec3 ray = (INV_VIEW_MATRIX * vec4(-VIEW, 0.0)).xyz;
	float f = dot(ray, ahead);
	vec2 p = vec2(dot(ray, right), dot(ray, up)) / max(f, 0.001) * 1000.0;
	float px = max(length(fwidth(p)) * 0.8, 0.01);
	float w = max(0.45, px * 0.5);
	float r = length(p);
	vec2 q = abs(p);
	vec2 along = vec2(max(q.x, q.y), min(q.x, q.y));
	float on = line(along.y, w, px);
	float a = 0.0;
	if (pattern == 0) {          // XM60: 50 and 10 mil rings, broken cross
		a = max(line(r - 25.0, w, px), line(r - 5.0, w, px));
		a = max(a, 1.0 - smoothstep(max(0.7, px), max(0.7, px) + px, r));
		a = max(a, on * step(2.5, along.x) * step(along.x, 7.0));
		a = max(a, on * step(10.0, along.x) * step(along.x, 15.0));
		a = max(a, on * step(21.0, along.x) * step(along.x, 25.0));
		a = max(a, line(along.x - 10.0, w, px) * step(along.y, 2.6));
	} else if (pattern == 1) {   // PKV: 40, 120 and 200 mil rings, a cross with a mark every 10 mils
		a = max(max(line(r - 20.0, w, px), line(r - 60.0, w, px)), line(r - 100.0, w, px));
		a = max(a, on * step(along.x, 100.0));
		float mark = abs(fract(along.x / 10.0 + 0.5) - 0.5) * 10.0;
		a = max(a, line(mark, w, px) * step(along.y, 3.5) * step(5.0, along.x) * step(along.x, 95.0));
	} else if (pattern == 2) {   // ASP-17: 30 and 80 mil rings, long cross with marks, and a centre dot
		a = max(line(r - 15.0, w, px), line(r - 40.0, w, px));
		a = max(a, 1.0 - smoothstep(max(1.0, px), max(1.0, px) + px, r));
		a = max(a, on * step(6.0, along.x) * step(along.x, 80.0) * step(p.y, 40.0));
		float mark = abs(fract(along.x / 10.0 + 0.5) - 0.5) * 10.0;
		a = max(a, line(mark, w, px) * step(along.y, 3.5) * step(45.0, along.x) * step(along.x, 75.0) * step(p.y, 40.0));
	} else {                     // SFOM: one ring, four stubs, a dot
		a = max(line(r - 25.0, w, px), 1.0 - smoothstep(max(1.0, px), max(1.0, px) + px, r));
		a = max(a, on * step(15.0, along.x) * step(along.x, 35.0));
	}
	a *= step(0.9, f);
	ALBEDO = mix(tint, amber, a);
	ALPHA = mix(0.10, 0.95, a);
}
"

static var _shader: Shader

var glass: MeshInstance3D
var seen := false                    # the pilot has the reticle in the glass now
var knob := -20.0                    # the reticle's middle, mils above the aircraft's nose line
var _model: Node3D
var _def: AircraftDef
var _mat: ShaderMaterial
var _middle := Vector3.ZERO          # the glass, in the model
var _reach := 0.05                   # its radius


func _init(model: Node3D, def: AircraftDef) -> void:
	if model == null or def.reflex_sight == "":
		return
	glass = model.find_child(def.reflex_sight, true, false) as MeshInstance3D
	if glass == null:
		return
	_model = model
	_def = def
	if _shader == null:
		_shader = Shader.new()
		_shader.code = CODE
	_mat = ShaderMaterial.new()
	_mat.shader = _shader
	_mat.set_shader_parameter("pattern", maxi(PATTERNS.find(def.reticle), 0))
	glass.material_override = _mat
	var box := glass.get_aabb()
	_middle = model.global_transform.affine_inverse() * (glass.global_transform * box.get_center())
	_reach = maxf(box.size.x, 0.02) * 0.5


func fitted() -> bool:
	return glass != null


## Is the camera at the pilot's eye? The game's own camera follows a frame behind the aircraft, so it is
## asked rather than measured.
static func at_eye(cam: Camera3D, model: Node3D, def: AircraftDef) -> bool:
	if cam is HeliCamera:
		return (cam as HeliCamera).pilot_view()
	return cam != null and model != null and (model.global_transform.affine_inverse() * cam.global_position).distance_to(def.cockpit_eye) < EYE_REACH


## Sets the reticle for rounds striking at `strike` (in the aircraft's frame, INF = out of range).
## True when the camera sits at the pilot's eye and has the reticle in the glass.
func update(cam: Camera3D, strike: Vector3, dt: float) -> bool:
	seen = false
	if glass == null or not at_eye(cam, _model, _def):
		return false
	var eye := _def.cockpit_eye
	if strike != Vector3.INF:
		var to := strike - eye
		var want := clampf(to.y / maxf(-to.z, 1.0) / MIL, KNOB.x, KNOB.y)
		knob = lerpf(knob, want, 1.0 - exp(-8.0 * dt))
	var b := _model.global_transform.basis.orthonormalized()
	var ahead := (-b.z + b.y * knob * MIL).normalized()
	_mat.set_shader_parameter("ahead", ahead)
	_mat.set_shader_parameter("right", b.x)
	_mat.set_shader_parameter("up", b.x.cross(ahead))
	# does the line from the eye to the reticle go through the glass?
	var at := eye + Vector3(0, knob * MIL, -1.0) * (eye.z - _middle.z)
	seen = eye.z > _middle.z and at.distance_to(_middle) < _reach * 0.8
	return seen
