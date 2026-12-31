class_name Su17Screens
extends Rf4Screens
## The Su-17M4R's television screen (ИТ-23): what the camera pod's forward camera sees, black and white. The picture of
## the ground is the RF-4C's viewfinder, cut to the screen's shape.

const TV := Rect2(0, 0, 480, 390)
const BIG := 1.5                          # how much larger than the viewfinder's own circle
const INK := Color(0.9, 0.95, 0.9)


func _init() -> void:
	super()
	var sh := Shader.new()
	sh.code = """shader_type canvas_item;
varying vec4 tint;
void vertex() { tint = COLOR; }
void fragment() { float g = dot(COLOR.rgb, vec3(0.30, 0.59, 0.11)); g *= 0.4 + 1.4 * g; COLOR = vec4(g * vec3(0.88, 1.0, 0.92), COLOR.a); }"""
	material = ShaderMaterial.new()
	(material as ShaderMaterial).shader = sh


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 480), Color(0.004, 0.006, 0.005))
	if s == null or heli == null or s.tv_light() <= 0.0:
		return
	var a: float = s.tv_light()
	var mid := TV.get_center()
	if s.pod_ready():
		draw_rect(TV, Color(Color(0.62, 0.68, 0.72) * a * (0.10 if s.air["night"] and not s.is_at("kk_night", "ВКЛ") else 1.0), 1.0))
		draw_set_transform(mid - VF * BIG, 0.0, Vector2.ONE * BIG)
		_finder(a)
		draw_set_transform(Vector2.ZERO)
		put(Vector2(20, 40), "%d" % int(s.air.get("camera_left", 0)), 30, INK * a)
		var h: float = float(s.air["agl"]) / FEET
		put(Vector2(380, 40), "%d" % (roundi(h / 10.0) * 10), 30, INK * a)
		if h < float(JetWeapons.PHOTO["low"]) or h > float(JetWeapons.PHOTO["high"]) or absf(float(s.air["bank"])) > float(JetWeapons.PHOTO["bank"]): draw_rect(Rect2(170, 352, 140, 6), INK * a)      # too low, high or slanting for a picture
	else:                                                     # no picture yet: only the lines of the tube
		for k in 26: draw_rect(Rect2(0, k * 15.0 + fmod(s.t * 40.0, 15.0), 480, 3), Color(0.5, 0.5, 0.5) * a * 0.35)
		centre(mid + Vector2(0, 12), "ККР" if s.is_at("kk_pwr", "ОТКЛ") else "ПОДГОТОВКА", 44, INK * a)


## The screen's shape, in the viewfinder's own measure.
func _round() -> PackedVector2Array:
	if _ring.is_empty():
		var h := TV.size * 0.5 / BIG
		_ring = PackedVector2Array([VF - h, VF + Vector2(h.x, -h.y), VF + h, VF + Vector2(-h.x, h.y)])
	return _ring
