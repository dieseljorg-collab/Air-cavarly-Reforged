shader_type spatial;
render_mode blend_mix, cull_back, depth_draw_never, shadows_disabled;
// A canopy or window seen from outside: clear when looked through, a mirror of the sky at its edges, with the sun's glint.
// One layer, no textures: about as cheap as the plain see-through material it replaces.

uniform vec3 tint : source_color = vec3(0.10, 0.13, 0.13);
uniform float dark = 0.20;       // how much of what lies behind it the glass swallows

void fragment() {
	float f = 0.085 + 0.80 * pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.2);
	float a = f + dark * (1.0 - f);
	METALLIC = 1.0;              // only what it mirrors is lit
	ROUGHNESS = 0.06;
	ALBEDO = mix(tint * 0.4, vec3(0.92, 0.96, 1.0), f / a);
	ALPHA = a;
}
