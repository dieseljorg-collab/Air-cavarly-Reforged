shader_type spatial;
// The nylon of a brake parachute: both sides drawn, the sun shines through it. Its axis is Z, the apex far out.
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D cloth : filter_linear_mipmap, repeat_enable;     // red: lightness, green: how much light comes through
uniform vec3 dye : source_color = vec3(0.8, 0.5, 0.03);

void vertex() {
// by place alone, not by normal: both sides of a seam must move the same way
	float r = length(VERTEX.xy);
	float wave = sin(TIME * 13.0 + atan(VERTEX.x, VERTEX.y + 0.0001) * 10.0 + VERTEX.z * 5.0);
	VERTEX.xy += VERTEX.xy / max(r, 0.001) * smoothstep(0.3, 1.2, r) * (1.0 - UV.y) * wave * 0.012;
}

void fragment() {
	vec2 t = texture(cloth, UV).rg;
	ALBEDO = dye * mix(1.0, t.r, 0.7);
	BACKLIGHT = dye * t.g * t.g * 0.65;
	ROUGHNESS = 0.75;
}
