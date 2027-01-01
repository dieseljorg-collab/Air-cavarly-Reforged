shader_type spatial;
// Parachute nylon: both sides drawn, the sun shines through it, tapes and seams stay dark against the sky.
render_mode cull_disabled, diffuse_burley, specular_disabled;

uniform sampler2D cloth : filter_linear_mipmap, repeat_enable;     // red: lightness, green: how much light comes through
uniform vec3 dye : source_color = vec3(0.32, 0.37, 0.25);
uniform bool quarters = false;                                     // the coloured canopy of an ejection seat
uniform float flutter = 0.0;                                       // m, waves running up the cloth

const vec3 ORANGE = vec3(0.78, 0.15, 0.02);
const vec3 WHITE = vec3(0.72, 0.72, 0.68);
const vec3 GREEN = vec3(0.09, 0.14, 0.05);
const vec3 TAN = vec3(0.42, 0.32, 0.18);

varying float gore;

void vertex() {
	gore = COLOR.r;
	float loose = flutter * (1.0 - UV.y);
// by place alone, not by normal or gore: both sides of a seam must move the same way, or the cloth splits there
	float r = length(VERTEX.xz);
	vec3 out_ = vec3(VERTEX.x, 0.0, VERTEX.z) / max(r, 0.001) * smoothstep(0.0, 0.6, r);
	float wave = r > 0.001 ? sin(TIME * 9.0 + atan(VERTEX.x, VERTEX.z) * 12.0 + VERTEX.y * 2.5) : 0.0;
	VERTEX += out_ * loose * wave * 0.5;
}

void fragment() {
	vec2 t = texture(cloth, UV).rg;
	vec3 c = dye;
	if (quarters) {
		float q = fract(gore + 0.02) * 4.0;
		c = q < 1.0 ? ORANGE : (q < 2.0 ? WHITE : (q < 3.0 ? GREEN : TAN));
	}
	ALBEDO = c * t.r;
	BACKLIGHT = c * t.g * t.g * 1.15;
	ROUGHNESS = 0.75;
}
