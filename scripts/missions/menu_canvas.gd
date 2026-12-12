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

var buttons: Array = []          # [id, text, Rect2, primary: bool, hidden: bool (tap area only), in_list: bool]
var dim_background := 0.7
var font: Font
var _down := ""

## A scrolling list (optional). A subclass sets list_rect (the window on screen) and
## list_height (all its rows) in _layout(), adds each row's tap area with list_button() at
## list_top() + row y, and draws the rows in _paint_list(ci) with ci.draw_*: that drawing is
## clipped to list_rect. Drag up/down to scroll (with a flick it keeps going), or the mouse wheel.
var list_rect := Rect2()
var list_height := 0.0
var scroll := 0.0
const DRAG_START := 12.0          # px a finger moves before a tap turns into a scroll
var _vel := 0.0                   # px/s, flick momentum
var _touch_index := -1            # the finger on the list
var _touch_from := Vector2.ZERO
var _dragging := false
var _clip: Control


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	mouse_filter = Control.MOUSE_FILTER_STOP
	font = ui_font()


func _process(dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	if _touch_index < 0 and absf(_vel) > 1.0:
		scroll += _vel * dt
		_vel *= exp(-3.5 * dt)
		if scroll < 0.0 or scroll > max_scroll():
			_vel = 0.0
	else:
		_vel = 0.0 if _touch_index < 0 else _vel
	buttons.clear()
	list_rect = Rect2()
	_layout()
	scroll = clampf(scroll, 0.0, max_scroll())
	if list_rect.has_area():
		buttons.clear()          # again, with the clamped scroll
		_layout()
	_update_clip()
	queue_redraw()


func max_scroll() -> float:
	return maxf(0.0, list_height - list_rect.size.y)


## Screen y of the list's first row.
func list_top() -> float:
	return list_rect.position.y - scroll


## A tap area for a list row; taps only count inside the visible list window.
func list_button(id: String, r: Rect2) -> void:
	buttons.append([id, "", r, false, true, true])


## Scroll just enough to show the rows from y0 to y1 (offsets from the top of the list).
func scroll_to_show(y0: float, y1: float) -> void:
	if y0 < scroll:
		scroll = y0
	elif y1 > scroll + list_rect.size.y:
		scroll = y1 - list_rect.size.y
	scroll = clampf(scroll, 0.0, max_scroll())
	_vel = 0.0


func _paint_list(_ci: Control) -> void:
	pass


func _update_clip() -> void:
	if not list_rect.has_area():
		if _clip:
			_clip.visible = false
		return
	if _clip == null:
		_clip = Control.new()
		_clip.clip_contents = true
		_clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_clip.draw.connect(_draw_list)
		add_child(_clip)
		move_child(_clip, 0)     # under any panel this canvas holds
	_clip.visible = true
	_clip.position = list_rect.position
	_clip.size = list_rect.size
	_clip.queue_redraw()


func _draw_list() -> void:
	_clip.draw_set_transform(-list_rect.position)    # rows draw in screen coordinates
	_paint_list(_clip)
	_clip.draw_set_transform(Vector2.ZERO)
	if max_scroll() <= 0.5:
		return
	# fades where rows run on past the edge, and a scroll bar
	var w := list_rect.size.x
	var h := list_rect.size.y
	var fade := minf(36.0, h * 0.15)
	var shade := Color(0.04, 0.05, 0.05)
	if scroll > 1.0:
		_clip.draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(w, 0), Vector2(w, fade), Vector2(0, fade)]),
			PackedColorArray([Color(shade, 0.9), Color(shade, 0.9), Color(shade, 0.0), Color(shade, 0.0)]))
	if scroll < max_scroll() - 1.0:
		_clip.draw_polygon(PackedVector2Array([Vector2(0, h - fade), Vector2(w, h - fade), Vector2(w, h), Vector2(0, h)]),
			PackedColorArray([Color(shade, 0.0), Color(shade, 0.0), Color(shade, 0.9), Color(shade, 0.9)]))
	var bar_h := maxf(36.0, h * h / list_height)
	var bar_y := (h - bar_h) * scroll / max_scroll()
	_clip.draw_rect(Rect2(w - 6.0, 0.0, 6.0, h), Color(1, 1, 1, 0.08))
	_clip.draw_rect(Rect2(w - 6.0, bar_y, 6.0, bar_h), Color(AMBER, 0.75))


func _layout() -> void:
	pass


func _paint() -> void:
	pass


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var mb := event as InputEventMouseButton
	if mb and mb.pressed and list_rect.has_point(mb.position) \
			and mb.button_index in [MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_DOWN]:
		scroll = clampf(scroll + (-70.0 if mb.button_index == MOUSE_BUTTON_WHEEL_UP else 70.0), 0.0, max_scroll())
		get_viewport().set_input_as_handled()
		return
	var d := event as InputEventScreenDrag
	if d:
		if d.index == _touch_index:
			if not _dragging and absf(d.position.y - _touch_from.y) > DRAG_START:
				_dragging = true
				_down = ""       # it is a scroll, not a tap
			if _dragging:
				scroll = clampf(scroll - d.relative.y, 0.0, max_scroll())
				_vel = -d.velocity.y
		get_viewport().set_input_as_handled()
		return
	var t := event as InputEventScreenTouch
	if t == null:
		return
	if not t.pressed and t.index == _touch_index:
		_touch_index = -1
		if _dragging:
			_dragging = false
			_down = ""
			get_viewport().set_input_as_handled()
			return
	var hit := ""
	for b in buttons:
		if b.size() > 5 and b[5] and not list_rect.has_point(t.position):
			continue    # a row scrolled out of the window
		if (b[2] as Rect2).has_point(t.position):
			hit = b[0]
	if t.pressed:
		_down = hit
		if list_rect.has_point(t.position) and _touch_index < 0:
			_touch_index = t.index
			_touch_from = t.position
			_dragging = false
			_vel = 0.0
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
