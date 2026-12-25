shader_type spatial;
// Cracks in a window (DamageMarks), seen from both sides. UV2: where in the sheet of cracks.
render_mode blend_mix, depth_draw_never, cull_disabled;

uniform sampler2D cracks : source_color, filter_linear_mipmap;

void vertex() {
	vec3 eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	VERTEX += (eye - VERTEX) * 0.002;
}

void fragment() {
	vec4 c = texture(cracks, UV2);
	ALBEDO = c.rgb;
	ROUGHNESS = 0.35;
	SPECULAR = 0.6;
	// broken edges glow with the light that comes through from behind
	BACKLIGHT = vec3(0.5) * c.rgb;
	// from further off the thin lines would fade out in the small mip levels
	ALPHA = clamp(c.a * 1.25, 0.0, 1.0);
}
