shader_type spatial;
// A helicopter's whole full cockpit in one material (the A-10's method, see tools/pits/). UV2.x is
// the number of the moving part a corner belongs to: its turn and shift come from the `parts` table,
// so every switch, needle and lamp costs one draw call. UV2.y = kind + roughness.
uniform sampler2D art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D parts : filter_nearest, repeat_disable;   // rows: pivot + picture shift, turn, shift + lamp
uniform vec4 circuits_a = vec4(0.0);                         // panel lighting 1..4 and 5..6
uniform vec2 circuits_b = vec2(0.0);
uniform vec3 flood = vec3(0.0);
uniform vec3 backlight = vec3(0.62, 1.0, 0.72);
// no flat or integer varyings, no arrays picked by a varying number: some phone drivers choke on them
varying float lamp;
varying float kind;
varying float panel;
varying float rough;

vec3 spin(vec4 q, vec3 v) { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }

void vertex() {
	int id = int(UV2.x + 0.5);
	kind = floor(UV2.y + 0.004);
	rough = clamp(UV2.y - kind, 0.03, 1.0);
	panel = kind < 0.5 ? 0.0 : kind < 1.5 ? circuits_a.x : kind < 2.5 ? circuits_a.y : kind < 3.5 ? circuits_a.z : kind < 4.5 ? circuits_a.w
			: kind < 5.5 ? circuits_b.x : kind < 6.5 ? circuits_b.y : 0.0;
	vec4 a = texelFetch(parts, ivec2(id, 0), 0);
	vec4 q = texelFetch(parts, ivec2(id, 1), 0);
	vec4 t = texelFetch(parts, ivec2(id, 2), 0);
	VERTEX = spin(q, VERTEX - a.xyz) + a.xyz + t.xyz;
	NORMAL = spin(q, NORMAL);
	UV.y += a.w;
	lamp = t.w;
}

void fragment() {
	vec3 pic = texture(art, UV).rgb;
	vec3 col = COLOR.rgb * COLOR.rgb * pic;
	float metal = COLOR.a;
	if (kind > 8.5) {                                // lit columns and digits: on once the reading reaches them
		float on = step(COLOR.a, lamp) * pic.g;
		vec3 glow = COLOR.rgb * COLOR.rgb;
		col = vec3(0.012) + glow * 0.035 * pic.g;
		EMISSION = glow * on * 1.9;
		metal = 0.0;
	} else if (kind > 6.5 && kind < 7.5) {           // lamps: letters light up in the lamp's colour
		vec3 glow = COLOR.rgb;
		col = mix(vec3(0.012), vec3(0.16) + glow * 0.04, pic.g);
		EMISSION = glow * glow * (0.05 + pic.g * 2.6) * lamp;
	} else if (kind > 0.5 && kind < 6.5) {           // panel lettering lit from behind; blue-green paint stays dark
		EMISSION = backlight * smoothstep(0.22, 0.75, min(col.r, col.g)) * panel * 1.3;
	}
	ALBEDO = col;
	EMISSION += col * flood;
	ROUGHNESS = rough;
	METALLIC = metal;
	SPECULAR = 0.2;                                  // deep in the cockpit little sky is mirrored
}
