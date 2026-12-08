class_name MenuCanvas
extends Control
## A full-screen menu drawn in code with its own tap handling (touch, and the mouse through the
## project's touch emulation), like the flight controls. Subclasses fill `buttons` in _layout()
## and draw the rest in _paint(). Runs while the game is paused.

signal pressed(id: String)

const AMBER := Color(1.0, 0.8, 0.3)
const INK := Color(0.92, 0.93, 0.9)
const DIM := Color(0.7, 0.72, 0.7)
const GOOD := Color(0.45, 0.9, 0.45)
const BAD := Color(1.0, 0.4, 0.3)

var buttons: Array = []          # [id, text, Rect2, primary: bool, hidden: bool (tap area only)]
var dim_background := 0.7
var font: Font
var _down := ""


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	font = ui_font()


func _process(_dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	buttons.clear()
	_layout()
	queue_redraw()


func _layout() -> void:
	pass


func _paint() -> void:
	pass


func _input(event: InputEvent) -> void:
	var t := event as InputEventScreenTouch
	if t == null or not is_visible_in_tree():
		return
	var hit := ""
	for b in buttons:
		if (b[2] as Rect2).has_point(t.position):
			hit = b[0]
	if t.pressed:
		_down = hit
	elif hit != "" and hit == _down:
		_down = ""
		pressed.emit(hit)
		_on_pressed(hit)
	else:
		_down = ""
	get_viewport().set_input_as_handled()


func _on_pressed(_id: String) -> void:
	pass


func _draw() -> void:
	if buttons.is_empty():
		_layout()
	if dim_background > 0.0:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.03, 0.04, 0.05, dim_background))
	_paint()
	for b in buttons:
		if b.size() > 4 and b[4]:
			continue
		var r: Rect2 = b[2]
		var primary: bool = b.size() > 3 and b[3]
		var held: bool = _down == b[0]
		draw_rect(r, Color(AMBER, 0.95 if held else 0.85) if primary else Color(1, 1, 1, 0.22 if held else 0.1))
		draw_rect(r, AMBER if primary else Color(1, 1, 1, 0.5), false, 2.0)
		var fs := 34 if (b[1] as String).length() == 1 else 22
		var w := font.get_string_size(b[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		draw_string(font, Vector2(r.position.x + (r.size.x - w) * 0.5, r.position.y + r.size.y * 0.5 + fs * 0.35),
			b[1], HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color(0.08, 0.08, 0.08) if primary else INK)


## The game's UI typeface (Saira Condensed, SIL Open Font Licence), or Godot's own if missing.
static func ui_font() -> Font:
	const PATH := "res://assets/fonts/SairaCondensed-Bold.ttf"
	if ResourceLoader.exists(PATH):
		return load(PATH)
	return ThemeDB.fallback_font


## Text helpers.
func text(at: Vector2, s: String, fs: int, c: Color = INK) -> void:
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


## Wrapped text in a box `width` wide; returns the y below it.
func paragraph(at: Vector2, s: String, width: float, fs: int, c: Color = INK) -> float:
	draw_multiline_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, width, fs, -1, c)
	var lines := font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, width, fs)
	return at.y + lines.y


## Text with a dark outline, for text over the 3D scene.
func text_outlined(at: Vector2, s: String, fs: int, c: Color = INK, outline := 6) -> void:
	draw_string_outline(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, outline, Color(0, 0, 0, 0.75))
	draw_string(font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


## Centred text; returns its width.
func text_centered(cx: float, y: float, s: String, fs: int, c: Color = INK, outline := 0) -> float:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if outline > 0:
		text_outlined(Vector2(cx - w * 0.5, y), s, fs, c, outline)
	else:
		text(Vector2(cx - w * 0.5, y), s, fs, c)
	return w


static func clock(seconds: float) -> String:
	var s := int(seconds)
	return "%d:%02d" % [s / 60, s % 60]
