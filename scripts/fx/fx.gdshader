shader_type spatial;
// Every puff, flame, spark and trail of Fx: one picture each out of the atlas. The whole life of a puff is worked
// out here from what it was born with, so the game touches it once and never again.
// fog_disabled: the engine's fog would also fall on the empty corners of every picture, so it is mixed in here.
// blend_premul_alpha: smoke covers what is behind it and fire adds to it, both in the same draw call.
render_mode unshaded, blend_premul_alpha, depth_draw_never, cull_disabled, shadows_disabled, fog_disabled, skip_vertex_transform;

uniform sampler2D atlas : filter_linear_mipmap, repeat_disable;
uniform float now = 0.0;
uniform vec3 wind = vec3(0.0);
uniform vec3 to_sun = vec3(0.4, 0.7, 0.5);
uniform vec3 sun_light = vec3(0.8);
uniform vec3 sky_light = vec3(0.35);
uniform vec4 haze = vec4(0.68, 0.74, 0.82, 0.00017);       // the fog: its light, how thick

varying vec2 cell_uv;
varying flat vec4 col;
varying flat vec4 lit;             // how much of the light comes from the right, above, the left and the front
varying flat vec3 look;            // glow (1 = a picture of fire), heat, how far it has thinned out
varying flat vec3 glint;
varying float above;               // metres over the ground / softness
varying vec2 end_on;               // trail: how much it is seen from behind, and where along it
varying flat float hazy;
varying flat float through;        // sun behind it: the thin edges light up

const float TAU_ = 6.2831853;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 vel = MODEL_MATRIX[0].xyz;
	float birth = MODEL_MATRIX[1].x;
	float life = MODEL_MATRIX[1].y;
	float drag = MODEL_MATRIX[1].z;
	float s0 = MODEL_MATRIX[2].x;
	float s1 = MODEL_MATRIX[2].y;
	float rise = MODEL_MATRIX[2].z;
	float mode = floor(INSTANCE_CUSTOM.x / 16.0 + 0.001);
	float cell = INSTANCE_CUSTOM.x - mode * 16.0;
	float seed = INSTANCE_CUSTOM.y;
	float heat = INSTANCE_CUSTOM.z;
	float age = now - birth;
	float t = age / max(life, 0.001);
	vec2 q = vec2(UV.x * 2.0 - 1.0, 1.0 - UV.y * 2.0);
	col = COLOR;
	above = 1.0;
	end_on = vec2(0.0);
	if (t < 0.0 || t >= 1.0) {
		POSITION = vec4(0.0, 0.0, 0.0, 1.0);
		VERTEX = vec3(0.0);
	} else {
		vec3 cam = INV_VIEW_MATRIX[3].xyz;
		vec3 c = at;
		vec3 right;
		vec3 up;
		float size;
		float mine = age;
		float drift = age - (1.0 - exp(-1.2 * age)) / 1.2;      // the wind takes hold of it bit by bit
		if (mode == 1.0) {
			// a length of trail: vel = half of it, drag = how much older its far end is
			mine = max(age - q.x * drag * 0.5, 0.0);
			drift = mine - (1.0 - exp(-1.2 * mine)) / 1.2;
			c += vel * q.x;
			size = mix(s0, s1, sqrt(mine / life));
			c += size * 0.22 * vec3(sin(c.z * 0.21 + c.y * 0.13), sin(c.x * 0.17 + c.z * 0.11), sin(c.x * 0.19 + c.y * 0.15)) * min(mine * 1.5, 1.0);
			c += wind * drift + vec3(0.0, rise * mine, 0.0);
			right = normalize(vel + vec3(1e-5, 0.0, 0.0));
			vec3 eye = normalize(cam - c);
			up = normalize(cross(eye, right) + vec3(0.0, 1e-5, 0.0));
			// seen from behind a length of trail is a slit: there it becomes a round puff instead
			end_on = vec2(1.0 - smoothstep(0.12, 0.6, length(cross(eye, right))), q.x);
			VERTEX = c + (up * q.y + cross(up, eye) * q.x * end_on.x) * size * 0.5;
		} else {
			float gone = drag > 0.01 ? (1.0 - exp(-drag * age)) / drag : age;
			c += vel * gone;
			size = mix(s0, s1, pow(t, 0.45));
			if (mode == 2.0) {
				// drawn out along its way: sparks, flashes, burning bits. seed = length / width
				c.y += 0.5 * rise * age * age;
				vec3 v = vel * exp(-drag * age) + vec3(0.0, rise * age, 0.0);
				right = normalize(v + vec3(1e-5, 0.0, 0.0));
				vec3 eye = normalize(cam - c);
				up = normalize(cross(eye, right) + vec3(0.0, 1e-5, 0.0));
				VERTEX = c + (right * q.x * seed + up * q.y) * size * 0.5;
			} else if (mode == 3.0) {
				// stands on its foot: flames, earth thrown up
				c += wind * drift * 0.3;
				vec3 eye = normalize(cam - c);
				right = normalize(cross(vec3(0.0, 1.0, 0.0), eye) + vec3(1e-5, 0.0, 0.0));
				up = normalize(mix(vec3(0.0, 1.0, 0.0), normalize(cross(eye, right)), 0.35));
				float flip = seed > 0.5 ? -1.0 : 1.0;
				VERTEX = c + (right * q.x * flip + up * (q.y + 0.92)) * size * 0.5;
				VERTEX += right * (q.y + 0.9) * size * 0.06 * sin(age * 9.0 + seed * 40.0);
				right *= flip;
			} else if (mode == 4.0) {
				// flat on the ground
				float a = seed * TAU_;
				right = vec3(cos(a), 0.0, sin(a));
				up = vec3(-sin(a), 0.0, cos(a));
				VERTEX = c + (right * q.x + up * q.y) * size * 0.5;
			} else {
				c += wind * drift + vec3(0.0, rise * age, 0.0);
				float a = (fract(seed * 7.13) - 0.5) * 2.6 + (seed - 0.5) * 0.9 * sqrt(age);
				vec3 r = INV_VIEW_MATRIX[0].xyz;
				vec3 u = INV_VIEW_MATRIX[1].xyz;
				right = r * cos(a) + u * sin(a);
				up = u * cos(a) - r * sin(a);
				VERTEX = c + (right * q.x + up * q.y) * size * 0.5;
			}
		}
		// the sun as the picture sees it
		vec3 eye = normalize(cam - c);
		float x = dot(to_sun, right);
		float y = dot(to_sun, up);
		float z = dot(to_sun, eye);
		vec4 w = vec4(max(x, 0.0), max(y, 0.0), max(-x, 0.0), 0.0);
		w *= w;
		w.w = max(1.0 - w.x - w.y - w.z, 0.0);
		lit = w;
		through = pow(max(-z, 0.0), 3.0);
		bool fire = cell >= 8.0 && cell <= 13.0;
		look = vec3(fire ? 1.0 : 0.0, heat * exp(-(5.0 + 1.5 * heat) * t) - 0.12, t * t);
		float in_ = (fire || heat > 0.8) ? 1.0 : smoothstep(0.0, 0.07, t);
		float out_ = fire ? 1.0 - t * t : 1.0 - smoothstep(0.45, 1.0, t) * 0.999;
		if (mode == 1.0) {
			float te = clamp(mine / life, 0.0, 1.0);
			look.y = heat * exp(-16.0 * mine) - 0.15;
			out_ = pow(1.0 - te, 1.4);
			in_ = heat > 0.0 ? 1.0 : smoothstep(0.0, 0.12, mine);
		}
		// nothing may fill the screen from half a metre away
		float d = distance(cam, c);
		col.a *= in_ * out_ * smoothstep(0.4, 1.5 + size * 0.45, d);
		hazy = 1.0 - exp(-d * haze.a);
		glint = vec3(0.0);
		if (cell == 14.0) {
			glint = pow(abs(sin(now * vec3(9.0, 13.0, 11.0) + seed * vec3(50.0, 90.0, 70.0))), vec3(5.0)) * 1.5 + 0.10;
		}
		float floor_ = INSTANCE_CUSTOM.w;
		above = floor_ < 1000.0 ? (VERTEX.y - (at.y - floor_)) / (mode == 3.0 ? 0.05 * size : 0.15 + size * 0.30) + 0.05 : 1.0;
		vec2 pad = mode == 1.0 ? vec2(0.004, 0.03) : vec2(0.008);
		vec2 uv = mix(pad, 1.0 - pad, UV);
		if (mode == 1.0) {
			// seed: how often the picture is cut in two, and which piece this is (Fx.trail)
			uv.x = mix(pad.x, 1.0 - pad.x, fract(seed) + UV.x * exp2(-floor(seed)));
		}
		cell_uv = (vec2(mod(cell, 4.0), floor(cell / 4.0 + 0.001)) + uv) * 0.25;
		VERTEX = (VIEW_MATRIX * vec4(VERTEX, 1.0)).xyz;
		POSITION = PROJECTION_MATRIX * vec4(VERTEX, 1.0);
	}
}

// What burns at heat h: dark red, orange, yellow, nearly white.
vec3 burning(float h) {
	return vec3(2.4, 1.7, 1.0) * smoothstep(vec3(0.26, 0.28, 0.52), vec3(0.90, 1.00, 1.45), vec3(h));
}

void fragment() {
	vec4 tex = texture(atlas, cell_uv);
	if (look.x > 0.5) {
		// fire: only adds light
		float h = tex.r * look.y;
		ALBEDO = (burning(tex.r * 1.25) * col.rgb) * col.a * min(tex.a * 3.0, 1.0);
		ALPHA = clamp(h, 0.0, 1.0) * 0.5 * col.a;
	} else {
		float a = clamp(tex.a * (1.0 + look.z) - look.z * 0.85, 0.0, 1.0) * col.a * clamp(above, 0.0, 1.0);
		if (end_on.x > 0.0) {
			a *= 1.0 - end_on.x * smoothstep(0.2, 1.0, abs(end_on.y));
		}
		if (glint.x > 0.0) {
			float g = dot(tex.rgb, glint);
			ALBEDO = (sun_light * 1.5 + sky_light) * col.rgb * g * a;
			ALPHA = a * 0.25;
		} else {
			float mean_ = (tex.r + tex.g + tex.b) * 0.3333;
			float l = dot(vec4(tex.rgb, mean_ * 1.05), lit);
			l += through * (1.0 - tex.a) * 0.9;
			vec3 c = col.rgb * (sun_light * l + sky_light * (0.45 + 0.55 * mean_));
			// the fire inside shows in the folds first, the outside is soot already
			float h = look.y * (1.30 - 0.75 * mean_);
			c = c * (1.0 - 0.6 * clamp(h * 2.0, 0.0, 1.0)) + burning(h);
			ALBEDO = c * a;
			ALPHA = a;
		}
	}
	ALBEDO = mix(ALBEDO, haze.rgb * ALPHA, hazy);
}
