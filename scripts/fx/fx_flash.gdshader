shader_type spatial;
// A gun's muzzle flash (Fx.flash_node): a star across the muzzle and two tongues along it, another size and roll every
// shot, out between the shots.
render_mode unshaded, blend_add, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled;

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform float flicker = 1.0;       // 0: lit as long as the node shows
varying flat float on;

void vertex() {
	float n = floor(TIME * 30.0) + dot(floor(MODEL_MATRIX[3].xyz * 4.0), vec3(3.0, 5.0, 7.0));
	float r = fract(sin(n * 12.9898) * 43758.5453);
	float r2 = fract(r * 91.7);
	on = mix(1.0, step(0.4, r), flicker) * (0.75 + 0.25 * r2);
	float a = r2 * 6.2831853;
	VERTEX.xy = mat2(vec2(cos(a), sin(a)), vec2(-sin(a), cos(a))) * VERTEX.xy * (0.75 + 0.5 * r2);
	VERTEX.z *= 0.7 + 0.6 * r;
}

void fragment() {
	float h = texture(atlas, UV).r;
	ALBEDO = vec3(2.2, 1.7, 1.0) * smoothstep(vec3(0.02, 0.10, 0.35), vec3(0.5, 0.85, 1.2), vec3(h)) * on;
	ALPHA = 1.0;
}
