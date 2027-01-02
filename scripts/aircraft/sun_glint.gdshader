shader_type spatial;
render_mode blend_add, unshaded, cull_disabled, depth_draw_never, shadows_disabled, fog_disabled;
// kind 0: the sun's flash on glass or metal, a small bright heart with four thin rays; kind 1: the haze of fine scratches
// that lights up in a windscreen round the sun, seen from the seat.

uniform vec3 colour = vec3(1.0, 0.95, 0.85);
uniform float strength = 0.0;
uniform float kind = 0.0;

void fragment() {
	vec2 p = UV * 2.0 - 1.0;
	float r = length(p);
	float edge = clamp(1.0 - r, 0.0, 1.0);
	float l;
	if (kind < 0.5) {
		vec2 a = abs(p);
		float rays = 0.010 / (a.y + 0.010) * pow(max(1.0 - a.x, 0.0), 3.0) + 0.010 / (a.x + 0.010) * pow(max(1.0 - a.y, 0.0), 3.0) * 0.7;
		l = (rays * 0.55 + 0.022 / (r * r + 0.012)) * edge * edge;
	} else {
		float turn = atan(p.y, p.x);
		float ring = floor(r * 46.0);
		float h = fract(sin(ring * 91.7) * 4375.5);
		float arc = smoothstep(0.82, 1.0, sin(turn * (2.0 + floor(h * 4.0)) + h * 40.0)) * smoothstep(0.5, 0.1, abs(fract(r * 46.0) - 0.5));
		l = edge * edge * (0.20 + 0.45 * pow(edge, 5.0) + arc * 0.22);
	}
	ALBEDO = colour * l * strength;
}
