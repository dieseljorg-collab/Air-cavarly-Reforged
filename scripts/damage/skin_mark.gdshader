shader_type spatial;
// Bullet holes, dents, soot and scrapes on an aircraft's skin (DamageMarks). The paint under the
// mark is drawn again from the aircraft's own texture with the bent metal's normals, so a dent
// catches the light like the skin round it and needs no second pass over the airframe.
// UV: where in the aircraft's paint texture; UV2: where in the sheet of marks; COLOR: plain paint;
// COLOR.a 0: the paint there isn't known (a seam of the texture), draw the mark alone.
render_mode blend_mix, depth_draw_never, cull_back;

uniform sampler2D paint : source_color, hint_default_white, filter_linear_mipmap, repeat_enable;
uniform sampler2D mark_color : source_color, filter_linear_mipmap;
uniform sampler2D mark_shape : hint_default_white, filter_linear_mipmap;

void vertex() {
	// a hair towards the eye, more from further off, so the skin never flickers through
	vec3 eye = (inverse(MODELVIEW_MATRIX) * vec4(0.0, 0.0, 0.0, 1.0)).xyz;
	vec3 to_eye = eye - VERTEX;
	VERTEX += to_eye * 0.002;
}

void fragment() {
	vec4 c = texture(mark_color, UV2);
	vec4 s = texture(mark_shape, UV2);
	ALBEDO = mix(texture(paint, UV).rgb * COLOR.rgb, c.rgb, c.a);
	NORMAL_MAP = vec3(s.rg, 1.0);
	METALLIC = s.b * 0.6;
	ROUGHNESS = mix(0.8, 0.42, s.b);
	SPECULAR = 0.4;
	ALPHA = s.a * mix(c.a, 1.0, step(0.99, COLOR.a));
}
