class_name TouchControls
extends Control
## On-screen controls for Android, fully multi-touch: two thumbsticks, a button bar for every
## toggleable animation, and drag-anywhere-else to look around. Everything is drawn here, so
## a thumb can hold a stick while another taps a button.
##
## Throttle slider (far left): collective. Put your thumb anywhere on it; it stays where you leave it.
## Pedal bar (bottom left): slide left or right to yaw; springs back to centre.
## Right stick: cyclic (springs back to centre)
## Tilt: with TILT on, tilting the phone also moves the cyclic. Turning TILT on takes the way
## you are holding the phone right then as centre.

signal action(id: String)

const BUTTONS := [
	["engine", "ENGINE"],
	["door_cockpit_l", "COCKPIT L"],
	["door_cockpit_r", "COCKPIT R"],
	["door_cabin_l", "CABIN L"],
	["door_cabin_r", "CABIN R"],
	["doors_all", "ALL DOORS"],
	["drop", "DROP"],
	["lights", "LIGHTS"],
	["assist", "ASSIST"],
	["tilt", "TILT"],
	["view", "VIEW"],
	["reset", "RESET"],
]

# Outputs, read every frame by the helicopter and the camera.
var collective := 0.0
var pedals := 0.0
var cyclic := Vector2.ZERO
var look_delta := Vector2.ZERO

# Tilt steering.
var tilt_enabled := true
var tilt_max_deg := 25.0          # phone tilt for full cyclic
var tilt_deadzone_deg := 2.5
var tilt_pitch_sign := 1.0        # flip if tilting the top of the phone away pitches the nose up
var tilt_roll_sign := 1.0         # flip if tilting right rolls left
var tilt := Vector2.ZERO          # current tilt input, same axes as cyclic
var _tilt_ref := Vector3.ZERO
var _tilt_calibrate := true

## Which buttons show as lit: id -> bool. Set by the helicopter.
var lit := {}
## Lines of HUD text shown along the bottom centre. Set by the helicopter.
var hud_lines: PackedStringArray = []
var message := ""
var _message_time := 0.0

var _slider_touch := -1
var _pedal_touch := -1
var _right_touch := -1
var _look_touches := {}            # index -> last position
var _pressed_button := {}          # touch index -> button id
var _font: Font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = ThemeDB.fallback_font


## Cyclic from the phone's tilt relative to how it was held when TILT was turned on.
## x: +1 right roll (right edge down), y: +1 forward (top edge tipped away from you).
func _update_tilt(delta: float) -> void:
	if not tilt_enabled:
		tilt = Vector2.ZERO
		return
	var g := Input.get_gravity()
	if g.length() < 1.0:
		g = Input.get_accelerometer()
	if g.length() < 1.0:
		tilt = Vector2.ZERO        # no sensor (desktop)
		return
	g = g.normalized()
	if _tilt_calibrate:
		_tilt_ref = g
		_tilt_calibrate = false
	# angles in the screen's frame: x right, y up, z out of the screen
	var pitch := atan2(g.y, -g.z) - atan2(_tilt_ref.y, -_tilt_ref.z)
	var roll := asin(clampf(g.x, -1.0, 1.0)) - asin(clampf(_tilt_ref.x, -1.0, 1.0))
	pitch = wrapf(pitch, -PI, PI)
	var want := Vector2(_shape(roll) * tilt_roll_sign, _shape(pitch) * tilt_pitch_sign)
	tilt = tilt.lerp(want, 1.0 - exp(-delta * 12.0))


func _shape(angle: float) -> float:
	var d := rad_to_deg(angle)
	var mag := maxf(absf(d) - tilt_deadzone_deg, 0.0) / (tilt_max_deg - tilt_deadzone_deg)
	return clampf(signf(d) * mag, -1.0, 1.0)


## Combined cyclic: the right stick plus the phone's tilt.
func cyclic_input() -> Vector2:
	return (cyclic + tilt).limit_length(1.0)


func set_tilt(on: bool) -> void:
	tilt_enabled = on
	_tilt_calibrate = on
	tilt = Vector2.ZERO


func show_message(text: String, seconds: float = 3.0) -> void:
	message = text
	_message_time = seconds


func _process(delta: float) -> void:
	_update_tilt(delta)
	# a Control under a CanvasLayer has no parent Control to size it, so fill the screen here
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	if _message_time > 0.0:
		_message_time -= delta
		if _message_time <= 0.0:
			message = ""
	queue_redraw()


# --- layout ------------------------------------------------------------------------------
func _stick_radius() -> float:
	return size.y * 0.15

## The collective slider's track, as a rect. 0 % at the bottom, 100 % at the top.
func _slider_rect() -> Rect2:
	var w := clampf(size.x * 0.05, 56.0, 90.0)
	var top := size.y * 0.24
	var bottom := size.y * 0.90
	return Rect2(size.x * 0.035, top, w, bottom - top)

## The pedal bar: centre and half-length.
func _pedal_center() -> Vector2:
	var sr := _slider_rect()
	return Vector2(sr.end.x + size.x * 0.12, size.y * 0.84)

func _pedal_half() -> float:
	return size.x * 0.085

func _right_center() -> Vector2:
	return Vector2(size.x * 0.87, size.y * 0.70)

func _button_rects() -> Array:
	var rects := []
	var n := BUTTONS.size()
	var gap := 8.0
	var w := minf(132.0, (size.x - gap * (n + 1)) / n)
	var h := clampf(size.y * 0.08, 40.0, 64.0)
	var x := (size.x - (w * n + gap * (n - 1))) * 0.5
	for i in n:
		rects.append(Rect2(x + i * (w + gap), gap * 1.5, w, h))
	return rects


# --- input -------------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			_touch_down(t.index, t.position)
		else:
			_touch_up(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		_touch_move(d.index, d.position)


func _touch_down(index: int, p: Vector2) -> void:
	var rects := _button_rects()
	for i in rects.size():
		if (rects[i] as Rect2).grow(6.0).has_point(p):
			_pressed_button[index] = BUTTONS[i][0]
			action.emit(BUTTONS[i][0])
			return
	var r := _stick_radius()
	if _slider_touch == -1 and _slider_rect().grow_individual(30, 20, 40, 20).has_point(p):
		_slider_touch = index
		_touch_move(index, p)
		return
	var pc := _pedal_center()
	if _pedal_touch == -1 and absf(p.y - pc.y) < 60.0 and absf(p.x - pc.x) < _pedal_half() + 30.0:
		_pedal_touch = index
		_touch_move(index, p)
		return
	if _right_touch == -1 and p.distance_to(_right_center()) < r * 1.6:
		_right_touch = index
		_touch_move(index, p)
		return
	_look_touches[index] = p


func _touch_move(index: int, p: Vector2) -> void:
	var r := _stick_radius()
	if index == _slider_touch:
		var sr := _slider_rect()
		collective = clampf((sr.end.y - p.y) / sr.size.y, 0.0, 1.0)
	elif index == _pedal_touch:
		pedals = clampf((p.x - _pedal_center().x) / _pedal_half(), -1.0, 1.0)
	elif index == _right_touch:
		var v := (p - _right_center()) / r
		if v.length() > 1.0:
			v = v.normalized()
		cyclic = Vector2(v.x, -v.y)
	elif _look_touches.has(index):
		look_delta += p - (_look_touches[index] as Vector2)
		_look_touches[index] = p


func _touch_up(index: int) -> void:
	if index == _slider_touch:
		_slider_touch = -1
	elif index == _pedal_touch:
		_pedal_touch = -1
		pedals = 0.0
	elif index == _right_touch:
		_right_touch = -1
		cyclic = Vector2.ZERO
	_look_touches.erase(index)
	_pressed_button.erase(index)


func take_look_delta() -> Vector2:
	var d := look_delta
	look_delta = Vector2.ZERO
	return d


func is_looking() -> bool:
	return not _look_touches.is_empty()


# --- drawing -----------------------------------------------------------------------------
func _draw() -> void:
	var r := _stick_radius()
	var ring := Color(1, 1, 1, 0.35)
	var fill := Color(0, 0, 0, 0.25)
	var knob := Color(1, 1, 1, 0.7)

	# throttle (collective) slider
	var sr := _slider_rect()
	draw_rect(sr, fill, true)
	draw_rect(sr, ring, false, 2.0)
	var fill_h := sr.size.y * collective
	draw_rect(Rect2(sr.position.x, sr.end.y - fill_h, sr.size.x, fill_h), Color(0.95, 0.65, 0.15, 0.35), true)
	for k in range(1, 10):
		var ty := sr.end.y - sr.size.y * k / 10.0
		var tick := 0.45 if k == 5 else 0.25
		draw_line(Vector2(sr.position.x, ty), Vector2(sr.position.x + sr.size.x * tick, ty), ring, 2.0)
	var thumb_y := sr.end.y - fill_h
	var thumb := Rect2(sr.position.x - 8.0, thumb_y - 14.0, sr.size.x + 16.0, 28.0)
	draw_rect(thumb, Color(1, 1, 1, 0.85) if _slider_touch != -1 else knob, true)
	draw_rect(thumb, Color(0, 0, 0, 0.5), false, 2.0)
	_text(Vector2(sr.position.x - 4.0, sr.position.y - 12.0), "COLLECTIVE %d%%" % int(collective * 100.0), 16)

	# pedal bar
	var pc := _pedal_center()
	var ph := _pedal_half()
	draw_rect(Rect2(pc.x - ph, pc.y - 14.0, ph * 2.0, 28.0), fill, true)
	draw_rect(Rect2(pc.x - ph, pc.y - 14.0, ph * 2.0, 28.0), ring, false, 2.0)
	draw_line(pc + Vector2(0, -18), pc + Vector2(0, 18), ring, 2.0)
	draw_circle(pc + Vector2(pedals * ph, 0), 22.0, knob)
	_text(pc + Vector2(-ph, -24.0), "PEDALS", 14)

	# right: cyclic
	var rc := _right_center()
	draw_circle(rc, r, fill)
	draw_arc(rc, r, 0, TAU, 48, ring, 2.0)
	var cy := cyclic_input()
	draw_circle(rc + Vector2(cy.x, -cy.y) * r, r * 0.32, knob)
	_text(rc + Vector2(-r, r + 22), "CYCLIC + TILT" if tilt_enabled else "CYCLIC", 16)

	# buttons
	var rects := _button_rects()
	for i in rects.size():
		var id: String = BUTTONS[i][0]
		var on: bool = lit.get(id, false)
		var held := _pressed_button.values().has(id)
		var bg := Color(0.95, 0.65, 0.15, 0.85) if on else Color(0.1, 0.12, 0.1, 0.6)
		if held:
			bg = bg.lightened(0.25)
		var rect: Rect2 = rects[i]
		draw_rect(rect, bg, true)
		draw_rect(rect, Color(1, 1, 1, 0.5), false, 2.0)
		var label: String = BUTTONS[i][1]
		var fs := 15
		var tw := _font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		_text(rect.position + Vector2((rect.size.x - tw) * 0.5, rect.size.y * 0.5 + fs * 0.35), label, fs,
			Color.BLACK if on else Color.WHITE)

	# HUD text
	var y := size.y - 18.0 - 22.0 * (hud_lines.size() - 1)
	for line in hud_lines:
		var w := _font.get_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		_text(Vector2((size.x - w) * 0.5, y), line, 18)
		y += 22.0
	if message != "":
		var w2 := _font.get_string_size(message, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
		_text(Vector2((size.x - w2) * 0.5, size.y * 0.3), message, 28, Color(1, 0.85, 0.3))


func _text(at: Vector2, s: String, fs: int, col: Color = Color.WHITE) -> void:
	draw_string_outline(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
