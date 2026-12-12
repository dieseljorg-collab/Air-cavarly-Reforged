class_name RadioMarkHud
extends Control
## Draws the targets the ground has called (RadioCalls.marks) over the 3D view: a red diamond on
## the target with what it is and how far, and a green ring on the caller. Off screen, an arrow
## at the edge points the way.

var calls: RadioCalls
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()


func _process(_dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	queue_redraw()


func _draw() -> void:
	if calls == null or calls.marks.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for m in calls.marks:
		var pulse := 0.6 + 0.4 * sin(Time.get_ticks_msec() * 0.008)
		var at: Vector3 = m["at"] + Vector3(0, 1.5, 0)
		var d := cam.global_position.distance_to(at)
		_mark(cam, m["from"] + Vector3(0, 1.0, 0), Color(SmokeMarker.GREEN, 0.8), "", false)
		_mark(cam, at, Color(SmokeMarker.RED, pulse), "%s  %d M" % [m["what"], int(d)], true)


func _mark(cam: Camera3D, p: Vector3, c: Color, label: String, diamond: bool) -> void:
	var behind := cam.is_position_behind(p)
	var sp := cam.unproject_position(p)
	var r := Rect2(Vector2(40, 40), size - Vector2(80, 80))
	if behind or not r.has_point(sp):
		if label == "":
			return
		# point the way from the middle of the screen, at the edge
		var mid := size * 0.5
		var dir := (sp - mid) * (-1.0 if behind else 1.0)
		if dir.length() < 1.0:
			dir = Vector2.UP
		dir = dir.normalized()
		var k := minf(absf((r.size.x * 0.5) / maxf(0.001, absf(dir.x))), absf((r.size.y * 0.5) / maxf(0.001, absf(dir.y))))
		var e := mid + dir * k
		var side := Vector2(-dir.y, dir.x)
		draw_colored_polygon(PackedVector2Array([e + dir * 16.0, e - dir * 8.0 + side * 11.0, e - dir * 8.0 - side * 11.0]), c)
		return
	if diamond:
		var s := 14.0
		var pts := PackedVector2Array([sp + Vector2(0, -s), sp + Vector2(s, 0), sp + Vector2(0, s), sp + Vector2(-s, 0), sp + Vector2(0, -s)])
		draw_polyline(pts, c, 3.0)
		draw_string_outline(_font, sp + Vector2(s + 6, 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 5, Color(0, 0, 0, 0.7))
		draw_string(_font, sp + Vector2(s + 6, 6), label, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, c)
	else:
		draw_arc(sp, 10.0, 0, TAU, 20, c, 2.5)
