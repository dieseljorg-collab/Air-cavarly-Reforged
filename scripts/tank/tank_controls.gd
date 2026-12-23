class_name TankControls
extends Control
## Touch controls for the tank (TankDirector), over the view while the flight controls hide:
##   DRIVE stick (bottom left): up drives, down reverses, sideways turns (on the spot at rest)
##   FIRE (red, right): the main gun; COAX beside it, held, for the machine gun
##   SABOT / HEAT: what the loader puts in next; SIGHT: the gunner's sight; ZOOM in it
##   VIEW (top right): the next seat: outside, hatch, commander, gunner, loader, driver
##   GET OUT (top right): back to the pilot's seat
## Drag anywhere else to aim: the gun swings round to the middle of the view, and the small
## circle shows where it points now.
## Desktop keys: WASD drive, F fire, Space coax, G ammunition, Q sight, Z zoom, V view.

const LAID := 0.003                  # rad: near enough to fire

var director: TankDirector
var _stick_touch := -1
var _stick := Vector2.ZERO
var _coax_touch := -1
var _fire_touch := -1
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()


func _stick_center() -> Vector2:
	return Vector2(size.x * 0.13, size.y * 0.72)


func _stick_radius() -> float:
	return size.y * 0.16


func _fire_center() -> Vector2:
	return Vector2(size.x * 0.88, size.y * 0.70)


func _fire_radius() -> float:
	return size.y * 0.11


func _small_radius() -> float:
	return size.y * 0.075


## The round buttons round FIRE: id -> centre.
func small_buttons() -> Dictionary:
	var f := _fire_center()
	var s := _small_radius()
	var left := -_fire_radius() - s - size.x * 0.02
	var out := {"coax": f + Vector2(left, s * 0.9), "ammo": f + Vector2(left, -s * 1.5),
		"sight": f + Vector2(0, -_fire_radius() - s * 1.5)}
	if director.cam and director.cam.sight:
		out["zoom"] = f + Vector2(left - s * 2.4, -s * 0.3)
	return out


func exit_rect() -> Rect2:
	var h := clampf(size.y * 0.075, 40.0, 60.0)
	var w := clampf(size.x * 0.1, 116.0, 170.0)
	return Rect2(size.x - w - h - 24.0, 12.0, w, h)


func view_rect() -> Rect2:
	var r := exit_rect()
	return Rect2(r.position - Vector2(r.size.x + 12.0, 0), r.size)


func _process(_dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	if director and director.active:
		var keys := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
		var v := (_stick + keys).limit_length(1.0)
		director.tank.throttle = _soft(v.y)
		director.tank.steer = _soft(v.x)
		director.coax_held = _coax_touch != -1 or Input.is_physical_key_pressed(KEY_SPACE)
	queue_redraw()


## A dead middle, so driving straight doesn't take a perfectly straight thumb.
static func _soft(x: float) -> float:
	return signf(x) * clampf((absf(x) - 0.15) / 0.8, 0.0, 1.0)


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or not director.active:
		return
	match k.physical_keycode:
		KEY_F: director.fire_main()
		KEY_G: press("ammo")
		KEY_Q: press("sight")
		KEY_Z: press("zoom")
		KEY_V: press("view")


func press(id: String) -> void:
	match id:
		"ammo":
			director.tank.choose("sabot" if director.tank.wanted == "heat" else "heat")
		"sight":
			director.cam.toggle_sight()
		"view":
			director.cam.next_seat()
		"zoom":
			director.cam.zoom = (director.cam.zoom + 1) % TankCamera.SIGHT_FOVS.size()


## The game stops (pause menu, replay, another app in front): fingers lifted meanwhile are never
## reported here, so let go of everything now.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_stick_touch = -1
		_stick = Vector2.ZERO
		_coax_touch = -1
		_fire_touch = -1


func _input(event: InputEvent) -> void:
	if director == null or not director.active:
		return
	var used := false
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		used = _down(t.index, t.position) if t.pressed else _up(t.index)
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_touch:
			_move_stick(d.position)
			used = true
		else:
			used = d.index == _coax_touch or d.index == _fire_touch
	if used and is_inside_tree():
		get_viewport().set_input_as_handled()


func _down(index: int, p: Vector2) -> bool:
	if exit_rect().grow(5.0).has_point(p):
		director.get_out()
		return true
	if view_rect().grow(5.0).has_point(p):
		press("view")
		return true
	if p.distance_to(_fire_center()) < _fire_radius() * 1.15:
		_fire_touch = index
		director.fire_main()
		return true
	var smalls := small_buttons()
	for id: String in smalls:
		if p.distance_to(smalls[id]) < _small_radius() * 1.15:
			if id == "coax":
				_coax_touch = index
			else:
				press(id)
			return true
	if _stick_touch == -1 and p.distance_to(_stick_center()) < _stick_radius() * 1.5:
		_stick_touch = index
		_move_stick(p)
		return true
	return false


func _up(index: int) -> bool:
	if index == _stick_touch:
		_stick_touch = -1
		_stick = Vector2.ZERO
	elif index == _coax_touch:
		_coax_touch = -1
	elif index == _fire_touch:
		_fire_touch = -1
	else:
		return false
	return true


func _move_stick(p: Vector2) -> void:
	var v := ((p - _stick_center()) / _stick_radius()).limit_length(1.0)
	_stick = Vector2(v.x, -v.y)


# --- drawing -------------------------------------------------------------------------------------
func _draw() -> void:
	if director == null or not director.active:
		return
	var t := director.tank
	if director.cam.sight:
		_draw_sight()
	elif director.cam.laying():
		_draw_aim()
	var sc := _stick_center()
	var sr := _stick_radius()
	draw_circle(sc, sr, Color(0, 0, 0, 0.25))
	draw_arc(sc, sr, 0, TAU, 48, Color(1, 1, 1, 0.35), 2.0)
	draw_circle(sc + Vector2(_stick.x, -_stick.y) * sr, sr * 0.38, Color(1, 1, 1, 0.6))
	_centered(sc + Vector2(0, sr + 24.0), "DRIVE", 16, Color(1, 1, 1, 0.7))
	# FIRE, filling up while the loader works
	var fc := _fire_center()
	var fr := _fire_radius()
	var ready := t.loaded != ""
	draw_circle(fc, fr, Color(0.85, 0.15, 0.1, 0.6) if ready else Color(0.2, 0.2, 0.2, 0.5))
	draw_arc(fc, fr, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
	if not ready and t.load_left > 0.0:
		draw_arc(fc, fr, -PI * 0.5, -PI * 0.5 + TAU * (1.0 - t.load_left / TankBrain.LOAD_TIME), 40, Color(1.0, 0.75, 0.25), 6.0)
	_centered(fc + Vector2(0, 4), "FIRE" if ready else ("LOADING" if t.load_left > 0.0 else "EMPTY"), 20, Color.WHITE)
	_centered(fc + Vector2(0, 26), (t.loaded if ready else t.wanted).to_upper(), 14, Color(1, 1, 1, 0.85))
	var smalls := small_buttons()
	var words := {"coax": ["COAX", str(t.coax_left)], "sight": ["SIGHT", ""],
		"ammo": [t.wanted.to_upper(), "%d LEFT" % int(t.shells[t.wanted])], "zoom": ["ZOOM", TankCamera.SIGHT_NAMES[director.cam.zoom]]}
	for id: String in smalls:
		var on: bool = (id == "coax" and _coax_touch != -1) or (id == "sight" and director.cam.sight)
		draw_circle(smalls[id], _small_radius(), Color(0.95, 0.7, 0.25, 0.55) if on else Color(0, 0, 0, 0.4))
		draw_arc(smalls[id], _small_radius(), 0, TAU, 32, Color(1, 1, 1, 0.5), 2.0)
		_centered(smalls[id] + Vector2(0, 0 if words[id][1] != "" else 6), words[id][0], 16, Color.WHITE)
		_centered(smalls[id] + Vector2(0, 19), words[id][1], 13, Color(1, 1, 1, 0.8))
	for b: Array in [[exit_rect(), "GET OUT", ""], [view_rect(), "VIEW", director.cam.seat_name()]]:
		var r: Rect2 = b[0]
		draw_rect(r, Color(0, 0, 0, 0.45))
		draw_rect(r, Color(1, 1, 1, 0.4), false, 2.0)
		_centered(r.get_center() + Vector2(0, 6 if b[2] == "" else -2), b[1], 17, Color.WHITE)
		_centered(r.get_center() + Vector2(0, 16), b[2], 13, Color(1.0, 0.75, 0.3))
	_draw_state(t)


## Top left: the tank, speed, the next position. Bottom middle: which way hull and turret point.
func _draw_state(t: TankBrain) -> void:
	var hp := t.health / float(t.stat("health"))
	_text(Vector2(18, 32), "M1A1 ABRAMS", 20, Color.WHITE)
	draw_rect(Rect2(18, 42, 180, 9), Color(0, 0, 0, 0.5))
	draw_rect(Rect2(18, 42, 180 * hp, 9), Color(0.45, 0.85, 0.4) if hp > 0.5 else (Color(1.0, 0.7, 0.2) if hp > 0.25 else Color(1.0, 0.3, 0.2)))
	_text(Vector2(18, 74), "%d km/h%s" % [roundi(absf(t.speed) * 3.6), "  R" if t.speed < -0.2 else ""], 18)
	var why: String = {"water": "TOO DEEP TO FORD", "slope": "TOO STEEP", "": ""}[t.blocked]
	_text(Vector2(18, 98), why if why != "" else director.objective_line(), 16, Color(1.0, 0.75, 0.3))
	var c := Vector2(size.x * 0.5, size.y - 58.0)
	# the hull as seen from above, the view straight up
	var hull := (director.cam.yaw if director.cam.laying() else t.heading + t.turret) - t.heading
	draw_set_transform(c, hull)
	draw_rect(Rect2(-13, -24, 26, 48), Color(0, 0, 0, 0.4))
	draw_rect(Rect2(-13, -24, 26, 48), Color(1, 1, 1, 0.6), false, 2.0)
	draw_line(Vector2(-7, -18), Vector2(7, -18), Color(1, 1, 1, 0.8), 3.0)
	draw_set_transform(c, hull - t.turret)
	draw_circle(Vector2.ZERO, 9.0, Color(1.0, 0.75, 0.3, 0.9))
	draw_line(Vector2.ZERO, Vector2(0, -38), Color(1.0, 0.75, 0.3), 3.0)
	draw_set_transform(Vector2.ZERO)


## Outside: a cross where the player aims, a circle where the gun points now.
func _draw_aim() -> void:
	var c := size * 0.5
	var col := Color(1, 1, 1, 0.85)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * 6.0, c + d * 16.0, col, 2.0)
	var laid := director.tank.lay_error() < LAID
	var p := director.bore_point()
	if not director.cam.is_position_behind(p):
		var at := director.cam.unproject_position(p)
		draw_arc(at, 11.0, 0, TAU, 28, Color(0.5, 1.0, 0.5) if laid else Color(1.0, 0.75, 0.3), 2.5)
	_centered(c + Vector2(0, 44), _range(), 15, Color(1, 1, 1, 0.8))


## The gunner's sight: round picture, stadia lines, range and the ready light under it.
func _draw_sight() -> void:
	var c := size * 0.5
	var rad := size.y * 0.47
	var w := size.length()
	draw_arc(c, rad + w * 0.5, 0, TAU, 72, Color(0.02, 0.025, 0.02, 0.93), w)
	var col := Color(1.0, 0.45, 0.25, 0.95)
	draw_circle(c, 2.0, col)
	for s: float in [-1.0, 1.0]:
		draw_line(c + Vector2(s * 14.0, 0), c + Vector2(s * rad * 0.42, 0), col, 1.5)
		draw_line(c + Vector2(0, s * 14.0), c + Vector2(0, s * rad * 0.24), col, 1.5)
	var laid := director.tank.lay_error() < LAID
	_centered(c + Vector2(0, rad * 0.72), _range(), 20, col)
	_centered(c + Vector2(0, rad * 0.82), "ON TARGET" if laid else "GUN MOVING", 15, Color(0.5, 1.0, 0.5) if laid else col)


func _range() -> String:
	return "%d m" % (roundi(director.range_m / 10.0) * 10) if director.range_m > 0.0 else "- - - -"


func _centered(at: Vector2, s: String, fs: int, col: Color) -> void:
	_text(at - Vector2(_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x * 0.5, 0), s, fs, col)


func _text(at: Vector2, s: String, fs: int, col := Color.WHITE) -> void:
	draw_string_outline(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
