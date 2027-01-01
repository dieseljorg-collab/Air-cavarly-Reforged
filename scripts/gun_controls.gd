class_name GunControls
extends Control
## Door gun controls, drawn on top of the flight controls:
##   GUNNER button (top right, drawn by TouchControls): cycle pilot -> left gun -> right gun
##   FIRE button (above the AIM stick, only at a gun): hold to fire
##   AIM stick (round, bottom right, drawn by TouchControls): turns the gun
##   Ammo count for both guns, under the top-right buttons.
## Aiming has no crosshair: at a gun you look along the barrels, and swiping on any empty
## part of the screen turns and tilts the gun (the flight controls pass those swipes on).
##
## Desktop keys: Q cycles the gun station, F (held) fires, mouse drag aims.

signal station_changed(station: String)

var guns: DoorGuns
var controls: TouchControls      # for the GUNNER button label and the functions menu
var _fire_touch := -1
var _font: Font


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()


func _fire_center() -> Vector2:
	return HudLayout.place("gun", "gun_fire", size).get_center()

func _fire_radius() -> float:
	return HudLayout.place("gun", "gun_fire", size).size.x * 0.5


const AIM_STICK_RATE := 1.4         # rad/s at full AIM stick

func _process(_dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	if guns:
		var key_fire := Input.is_physical_key_pressed(KEY_F)
		guns.trigger = guns.station != "" and (_fire_touch != -1 or key_fire)
		if controls:
			controls.gunner_mode = guns.station != "" or controls.sight_mode
			# the round AIM stick turns the gun at a steady rate (swiping still works too)
			var a := controls.aim_stick
			if guns.station != "" and a.length() > 0.05:
				var px := a * absf(a.length()) * AIM_STICK_RATE * _dt / DoorGuns.AIM_SENSITIVITY
				guns.aim(Vector2(px.x, -px.y))
	_redraw_t -= _dt
	if _redraw_t <= 0.0 or _fire_touch != -1:
		_redraw_t = TouchControls.REDRAW_EVERY
		queue_redraw()


var _redraw_t := 0.0


## The game stops (pause menu, replay, another app in front): fingers lifted meanwhile are never
## reported here, so let go of everything now.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_fire_touch = -1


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
			if guns.station != "" and not _menu_covers_fire() and _fire_touch == -1 \
					and t.position.distance_to(_fire_center()) < _fire_radius() * 1.2:
				_fire_touch = t.index
				get_viewport().set_input_as_handled()
		elif t.index == _fire_touch:
			_fire_touch = -1
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		if (event as InputEventScreenDrag).index == _fire_touch:
			get_viewport().set_input_as_handled()


func _cycle() -> void:
	if controls and controls.sight_mode:
		controls.sight_mode = false     # the helicopter notices and leaves the sight
	var s := guns.next_station()
	_fire_touch = -1
	if s != "" and controls:
		controls.menu_open = false     # the menu would cover FIRE
	station_changed.emit(s)


## GUNNER button: next station.
func cycle() -> void:
	if guns and guns.available():
		_cycle()


## Back to flying (CAMERA pressed while at a gun).
func to_pilot() -> void:
	if guns and guns.station != "":
		guns.set_station("")
		_fire_touch = -1
		station_changed.emit("")


func _menu_covers_fire() -> bool:
	return controls != null and controls.menu_open and controls.menu_rect().intersects(
		Rect2(_fire_center() - Vector2.ONE * _fire_radius(), Vector2.ONE * _fire_radius() * 2.0))


func _draw() -> void:
	if guns == null or not guns.available():
		return
	var at_gun := guns.station != ""
	if controls:
		var label := "GUNNER"
		if guns.station != "":
			label = "GUNNER: " + str(guns.labels.get(guns.station, guns.station))
		controls.labels["gunner"] = label
		controls.lit["gunner"] = at_gun

	var lines := []
	for s in ["L", "R"]:
		var g: DoorGunner = guns.guns.get(s)
		if g:
			# "AI" while the crew is on that gun (the player is flying or on the other one), "P2" for another player
			var who: String = guns.taken.get(s, "AI " if guns.crew_on(s) else "GUN")
			lines.append("%-5s %s %4d" % [guns.labels.get(s, s), who, g.ammo])
	# under the top-right buttons, or left of the menu panel when it is open
	var x := size.x - 150.0
	var y := clampf(size.y * 0.075, 40.0, 60.0) + 40.0
	if controls and controls.menu_open:
		x = controls.menu_rect().position.x - 150.0
	for line in lines:
		_text(Vector2(x, y), line, 20, Color(1, 0.85, 0.3) if line.ends_with(" 0") else Color.WHITE)
		y += 22.0

	if at_gun and not _menu_covers_fire():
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
