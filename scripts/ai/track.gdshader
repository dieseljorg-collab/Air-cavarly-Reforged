shader_type spatial;
// A tracked vehicle's two tracks (mesh "Track" from tools/coldwar): every vertex carries in UV2 the
// way to the same corner of the next shoe, (forward, up) in metres. Moving all of them part of that way
// runs the track; after a whole shoe it looks the same again.
render_mode cull_back;

uniform sampler2D albedo_tex : source_color, filter_linear_mipmap, repeat_disable;
uniform sampler2D orm_tex : filter_linear_mipmap, repeat_disable;
// how far along to the next shoe, 0 to 1: left, right
uniform vec2 phase = vec2(0.0);

void vertex() {
	float k = VERTEX.x < 0.0 ? phase.x : phase.y;
	VERTEX.z -= UV2.x * k;
	VERTEX.y += UV2.y * k;
}

void fragment() {
	ALBEDO = texture(albedo_tex, UV).rgb;
	vec3 orm = texture(orm_tex, UV).rgb;
	ROUGHNESS = orm.g;
	METALLIC = orm.b;
}
