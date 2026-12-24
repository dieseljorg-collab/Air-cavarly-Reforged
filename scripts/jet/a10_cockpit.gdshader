shader_type spatial;
// The whole A-10 cockpit in one material. UV2.x is the number of the moving part a corner belongs
// to: its turn and shift come from the `parts` table, so 500 switches, needles and number drums
// cost one draw call. UV2.y = lighting circuit + roughness. See tools/a10/.
uniform sampler2D art : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D grime : filter_linear_mipmap, repeat_enable;
uniform sampler2D parts : filter_nearest, repeat_disable;   // rows: pivot + picture shift, turn, shift + lamp
uniform vec4 circuits_a = vec4(0.0);                         // panel lighting 1..4 and 5..6, by LIGHTS in layout.py
uniform vec2 circuits_b = vec2(0.0);
uniform vec3 flood = vec3(0.0);
uniform vec3 backlight = vec3(0.62, 1.0, 0.72);
// no flat or integer varyings, no arrays picked by a varying number: some phone drivers choke on them
varying float lamp;
varying float kind;
varying float panel;
varying float rough;
varying vec3 at;

vec3 spin(vec4 q, vec3 v) { return v + 2.0 * cross(q.xyz, cross(q.xyz, v) + q.w * v); }

void vertex() {
	int id = int(UV2.x + 0.5);
	kind = floor(UV2.y + 0.004);
	rough = clamp(UV2.y - kind, 0.03, 1.0);
	panel = kind < 0.5 ? 0.0 : kind < 1.5 ? circuits_a.x : kind < 2.5 ? circuits_a.y : kind < 3.5 ? circuits_a.z : kind < 4.5 ? circuits_a.w
			: kind < 5.5 ? circuits_b.x : kind < 6.5 ? circuits_b.y : 0.0;
	at = VERTEX;
	vec4 a = texelFetch(parts, ivec2(id, 0), 0);
	vec4 q = texelFetch(parts, ivec2(id, 1), 0);
	vec4 t = texelFetch(parts, ivec2(id, 2), 0);
	VERTEX = spin(q, VERTEX - a.xyz) + a.xyz + t.xyz;
	NORMAL = spin(q, NORMAL);
	UV.y += a.w;
	lamp = t.w;
}

void fragment() {
	vec3 paint = COLOR.rgb * COLOR.rgb;
	vec3 pic = texture(art, UV).rgb;
	vec3 col = paint * pic;
	float r = rough;
	if (kind > 6.5 && kind < 7.5) {                     // lamps: letters light up in the lamp's colour
		float lum = pic.g;
		vec3 glow = COLOR.rgb;
		col = mix(vec3(0.012), vec3(0.17) + glow * 0.05, lum);
		EMISSION = glow * glow * (0.05 + lum * 2.6) * lamp;
	} else if (kind > 7.5) {              // painted metal and cloth: a little wear
		vec3 n = abs(normalize(cross(dFdx(at), dFdy(at))));
		vec2 w = n.x > 0.6 ? at.yz : (n.y > 0.6 ? at.xz : at.xy);
		float g = texture(grime, w * 3.1).r * 0.6 + texture(grime, w * 0.9).r * 0.4;
		col *= 0.78 + 0.44 * g;
		r = clamp(r + (0.5 - g) * 0.3, 0.05, 1.0);
	} else if (kind > 0.5) {               // panel lettering lit from behind
		EMISSION = backlight * smoothstep(0.22, 0.75, col.g) * panel * 1.3;
	}
	ALBEDO = col;
	EMISSION += col * flood;
	ROUGHNESS = r;
	METALLIC = COLOR.a;
	SPECULAR = 0.2;                        // deep in the cockpit little sky is mirrored
}
