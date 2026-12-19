class_name EnemyAirHud
extends Control
## Red brackets over enemy helicopters in sight within MARK_RANGE, with the range, so the crew can
## find a Mi-8 against the hills (in the real thing, the door gunners calling it out). Takes no
## touches.

const MARK_RANGE := 3000.0

var wing: EnemyAirWing
var camera: Camera3D                 # unused when the viewport has another camera current
var heli: Helicopter
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_FULL_RECT)
	_font = ThemeDB.fallback_font


func _process(_dt: float) -> void:
	queue_redraw()


func _draw() -> void:
	if wing == null:
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var col := Color(1.0, 0.25, 0.2, 0.9)
	for h: Helicopter in wing.live():
		var p := h.global_position + Vector3(0, 2.0, 0)
		var d := p.distance_to(cam.global_position)
		if d > MARK_RANGE or d < 30.0 or cam.is_position_behind(p):
			continue
		var s := cam.unproject_position(p)
		var r := clampf(4000.0 / d, 14.0, 60.0)
		var k := r * 0.4
		for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			var corner: Vector2 = s + c * r
			draw_line(corner, corner - Vector2(c.x, 0) * k, col, 2.0)
			draw_line(corner, corner - Vector2(0, c.y) * k, col, 2.0)
		var kind := h.def.display_name.split(" ")[0]
		var txt := ("%s  %.1f km" % [kind, d / 1000.0]) if d >= 1000.0 else "%s  %d m" % [kind, int(d)]
		draw_string(_font, s + Vector2(-r, r + 18.0), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, 16, col)
