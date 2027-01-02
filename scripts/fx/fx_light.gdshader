shader_type spatial;
// A light that burns in the air (flare, rocket motor): always faces the eye, flickers, and never gets smaller on the
// screen than a point that can still be seen. kind 1: the streak of a tracer round, along the node's own z.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform vec4 colour : source_color = vec4(1.0);
uniform float power = 1.0;
uniform float size = 2.0;
uniform float least = 0.006;       // of its distance
uniform int kind = 0;

varying vec2 uv;
varying flat float flick;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 cam = INV_VIEW_MATRIX[3].xyz;
	float d = distance(cam, at);
	vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	flick = 1.0;
	if (kind == 1) {
		vec3 along = MODEL_MATRIX[2].xyz;
		vec3 c = at + along * q.x * 0.5;
		vec3 up = normalize(cross(cam - c, along) + vec3(0.0, 1e-5, 0.0));
		float w = max(size * length(MODEL_MATRIX[0].xyz), distance(cam, c) * least);
		VERTEX = c + up * q.y * w * 0.5;
		uv = UV;
	} else {
		float n = fract(sin(floor(TIME * 40.0) * 12.9898 + dot(floor(at), vec3(1.0, 7.0, 3.0))) * 43758.5);
		flick = 0.8 + 0.2 * n;
		float s = max(size * length(MODEL_MATRIX[0].xyz), d * least) * (0.9 + 0.2 * n);
		VERTEX = at + (INV_VIEW_MATRIX[0].xyz * q.x + INV_VIEW_MATRIX[1].xyz * q.y) * s * 0.5;
		uv = (vec2(0.0, 3.0) + mix(vec2(0.01), vec2(0.99), UV)) * 0.25;
	}
	VERTEX = (VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
	POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
}

void fragment() {
	float h;
	if (kind == 1) {
		// bright head (uv.x = 0), fading tail
		float y = abs(uv.y * 2.0 - 1.0);
		float tail = pow(1.0 - uv.x, 1.3) * smoothstep(0.0, 0.03, uv.x);
		h = (exp(-y * y * 30.0) + 0.35 * exp(-y * y * 5.0) * (1.0 - y)) * tail;
	} else {
		h = texture(atlas, uv).r;
	}
	vec3 c = colour.rgb * h * 2.0 + vec3(1.0, 0.95, 0.85) * smoothstep(0.55, 1.0, h) * 1.2;
	ALBEDO = c * power * flick;
	ALPHA = 1.0;
}
