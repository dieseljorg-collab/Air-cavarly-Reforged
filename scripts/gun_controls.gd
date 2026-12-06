class_name GunControls
extends Control
## Door gun controls, drawn on top of the flight controls:
##   GUN button (top right): cycle flying -> left gun -> right gun -> flying
##   FIRE button (above the cyclic, only at a gun): hold to fire
##   Ammo count for both guns.
## Aiming has no crosshair: at a gun you look along the barrels, and swiping on any empty
## part of the screen turns and tilts the gun (the flight controls pass those swipes on).
##
## Desktop keys: Q cycles the gun station, F (held) fires, mouse drag aims.

signal station_changed(station: String)

var guns: DoorGuns
var _fire_touch := -1
var _font: Font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font


func _gun_rect() -> Rect2:
	var h := clampf(size.y * 0.08, 40.0, 64.0)
	return Rect2(size.x - 150.0, 12.0 + h + 14.0, 136.0, h)

func _fire_center() -> Vector2:
	return Vector2(size.x * 0.87, size.y * 0.34)

func _fire_radius() -> float:
	return size.y * 0.09


func _process(_dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	if guns:
		var key_fire := Input.is_physical_key_pressed(KEY_F)
		guns.trigger = guns.station != "" and (_fire_touch != -1 or key_fire)
	queue_redraw()


func _input(event: InputEvent) -> void:
	if guns == null or not guns.available():
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo and k.physical_keycode == KEY_Q:
			_cycle()
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _gun_rect().grow(6.0).has_point(t.position):
				_cycle()
				get_viewport().set_input_as_handled()
			elif guns.station != "" and _fire_touch == -1 and t.position.distance_to(_fire_center()) < _fire_radius() * 1.2:
				_fire_touch = t.index
				get_viewport().set_input_as_handled()
		elif t.index == _fire_touch:
			_fire_touch = -1
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if (event as InputEventScreenDrag).index == _fire_touch:
			get_viewport().set_input_as_handled()


func _cycle() -> void:
	var s := guns.next_station()
	_fire_touch = -1
	station_changed.emit(s)


func _draw() -> void:
	if guns == null or not guns.available():
		return
	var r := _gun_rect()
	var at_gun := guns.station != ""
	draw_rect(r, Color(0.95, 0.65, 0.15, 0.85) if at_gun else Color(0.1, 0.12, 0.1, 0.6), true)
	draw_rect(r, Color(1, 1, 1, 0.5), false, 2.0)
	var label := "GUN: PILOT"
	if guns.station == "L":
		label = "GUN: LEFT"
	elif guns.station == "R":
		label = "GUN: RIGHT"
	_centered(r.get_center() + Vector2(0, 5), label, 15, Color.BLACK if at_gun else Color.WHITE)

	var lines := []
	for s in ["L", "R"]:
		var g: DoorGuns.Gun = guns.guns.get(s)
		if g:
			lines.append("%s GUN %4d" % ["LEFT " if s == "L" else "RIGHT", g.ammo])
	var y := r.end.y + 26.0
	for line in lines:
		_text(Vector2(r.position.x, y), line, 17, Color(1, 0.85, 0.3) if line.ends_with(" 0") else Color.WHITE)
		y += 22.0

	if at_gun:
		var c := _fire_center()
		var fr := _fire_radius()
		var g := guns.current()
		var held := _fire_touch != -1 or guns.trigger
		var col := Color(0.85, 0.15, 0.1, 0.75 if held else 0.45)
		draw_circle(c, fr, col)
		draw_arc(c, fr, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
		_centered(c + Vector2(0, 6), "FIRE" if g.ammo > 0 else "EMPTY", 20, Color.WHITE)


func _centered(at: Vector2, s: String, fs: int, col: Color) -> void:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(at - Vector2(w * 0.5, 0), s, fs, col)


func _text(at: Vector2, s: String, fs: int, col: Color = Color.WHITE) -> void:
	draw_string_outline(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
