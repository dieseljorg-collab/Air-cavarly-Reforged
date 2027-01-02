class_name GView
extends ColorRect
## What the player sees of the g on his jet's pilot (PilotG): the colours fade, the picture narrows to a tunnel and goes
## dark, or red when he pushes. One blended rectangle under the buttons, drawn only while there is something to see.

var heli: Helicopter
var _mat := ShaderMaterial.new()


func setup(h: Helicopter) -> void:
	heli = h
	name = "GView"
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	visible = false
	var sh := Shader.new()
	sh.code = """
shader_type canvas_item;
uniform float grey;
uniform float tunnel;
uniform float red;
void fragment() {
	float d = length((UV - 0.5) * vec2(2.0, 1.7));
	float edge = mix(2.3, -0.45, tunnel);
	float dark = smoothstep(edge - 0.15, edge + 0.55, d);
	float veil = grey * 0.38;
	float a = 1.0 - (1.0 - dark) * (1.0 - veil);
	vec3 c = mix(vec3(0.0), vec3(0.42), clamp((1.0 - dark) * veil / max(a, 0.001), 0.0, 1.0));
	float r = red * (0.55 + 0.35 * clamp(d, 0.0, 1.0));
	COLOR = vec4(mix(c, vec3(0.55, 0.0, 0.0), r / max(r + a * (1.0 - r), 0.001)), r + a * (1.0 - r));
}"""
	_mat.shader = sh
	material = _mat


func _process(_dt: float) -> void:
	if heli == null or not is_instance_valid(heli):
		return
	var p := heli.pilot_g
	var on := heli.feels_g() and (p.grey() > 0.01 or p.tunnel() > 0.01 or p.red > 0.01)
	visible = on
	if on:
		_mat.set_shader_parameter("grey", p.grey())
		_mat.set_shader_parameter("tunnel", p.tunnel())
		_mat.set_shader_parameter("red", p.red)
