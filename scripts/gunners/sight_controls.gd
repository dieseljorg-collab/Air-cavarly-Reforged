class_name SightControls
extends Control
## What you see and touch while looking through the gunner sight camera (SIGHT button):
##   crosshair in the middle, range to the laser dot, zoom, missiles left, what the pilot does
##   FIRE (round, above the AIM stick): launch a missile; it flies to the laser dot
##   ZOOM (round, left of FIRE): 1x -> 3x -> 8x
##   GUN (round, below ZOOM; only where the sight also lays a gun, the Mi-24A's nose gun): hold
##     to fire it; the gun follows the crosshair by itself
##   ARTY (above DISPLAY, only on a reconnaissance): our artillery fires at the laser dot (FireSupport)
##   AIM stick / swipes: turn the sight (handled by TouchControls and HeliCamera)
## Aircraft with a gunner's screen (SightDisplay: Apache, Viper, Mi-35M, Gazelle) show the sight picture
## and its symbology on that screen in the cockpit instead of the whole view, and add:
##   DISPLAY (left of ZOOM): your eye up to the screen and back to the seat
##   NEXT (under DISPLAY, Apache only): the sight swings onto the next radar contact
##
## Desktop keys: K in and out of the sight, F fire, Z zoom, J gun, V display, N next, B artillery, mouse drag aims.

var heli: Helicopter
var controls: TouchControls
## The guns the ARTY button calls, null = no button.
var fire_support: FireSupport
var _fire_touch := -1
var _gun_touch := -1
var _font: Font
var _flash := 0.0           # "MISSILE AWAY" blink


func _ready() -> void:
	set_anchors_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()


func _on() -> bool:
	return heli != null and heli.sight != null and controls != null and controls.sight_mode \
		and heli.sight.active and controls.crash_dialog.is_empty()


func _fire_center() -> Vector2:
	return Vector2(size.x * 0.87, size.y * 0.34)

func _fire_radius() -> float:
	return size.y * 0.09

func _zoom_center() -> Vector2:
	return _fire_center() + Vector2(-_fire_radius() * 2.3, _fire_radius() * 0.25)

func _zoom_radius() -> float:
	return size.y * 0.065

func _has_gun() -> bool:
	return heli.sight_gun != null

func _gun_center() -> Vector2:
	return _zoom_center() + Vector2(-_zoom_radius() * 0.4, _zoom_radius() * 2.6)

func _gun_radius() -> float:
	return size.y * 0.075

func _display() -> SightDisplay:
	return heli.sight_display if heli else null

## DISPLAY and NEXT sit low on the left, where the collective slider is when you fly, clear of
## the screen when you zoom onto it
func _disp_center() -> Vector2:
	return Vector2(size.x * 0.065, size.y * 0.75)

func _next_center() -> Vector2:
	return _disp_center() + Vector2(0, _zoom_radius() * 2.25)

## FLIR / TV picture, right of DISPLAY
func _flir_center() -> Vector2:
	return _disp_center() + Vector2(_zoom_radius() * 2.25, 0)

func _arty_center() -> Vector2:
	return _disp_center() - Vector2(0, _zoom_radius() * 2.7)

func _arty_radius() -> float:
	return size.y * 0.08

func _has_next() -> bool:
	return _display() != null and _display().radar


const AIM_STICK_RATE := 0.9         # rad/s at full AIM stick, widest zoom

func _process(dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	_flash = maxf(_flash - dt, 0.0)
	if controls:
		controls.sight_mask = _display() == null
	if _on():
		# the round AIM stick turns the sight at a steady rate (slower when zoomed in)
		var a := controls.aim_stick
		if a.length() > 0.05:
			var px := a * a.length() * AIM_STICK_RATE * dt / GunnerSight.SENSITIVITY
			heli.sight.aim(Vector2(px.x, -px.y))
	else:
		_fire_touch = -1
		_gun_touch = -1
	if heli and heli.sight_gun:
		heli.sight_gun_fire = _gun_touch != -1 and _on()
	queue_redraw()


## The game stops (pause menu, replay, another app in front): fingers lifted meanwhile are never
## reported here, so let go of everything now.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_fire_touch = -1
		_gun_touch = -1


func _input(event: InputEvent) -> void:
	if not _on():
		return
	if event is InputEventKey:
		var k := event as InputEventKey
		if k.pressed and not k.echo:
			if k.physical_keycode == KEY_F:
				_fire()
			elif k.physical_keycode == KEY_Z:
				_zoom()
			elif k.physical_keycode == KEY_V and _display():
				_toggle_display()
			elif k.physical_keycode == KEY_T and _display():
				heli.sight.flir = not heli.sight.flir
			elif k.physical_keycode == KEY_N and _has_next():
				_next()
			elif k.physical_keycode == KEY_B and fire_support:
				_artillery()
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if controls.menu_open:
				return
			if t.position.distance_to(_fire_center()) < _fire_radius() * 1.2:
				_fire_touch = t.index
				_fire()
				get_viewport().set_input_as_handled()
			elif t.position.distance_to(_zoom_center()) < _zoom_radius() * 1.25:
				_zoom()
				get_viewport().set_input_as_handled()
			elif fire_support and t.position.distance_to(_arty_center()) < _arty_radius() * 1.2:
				_artillery()
				get_viewport().set_input_as_handled()
			elif _display() and t.position.distance_to(_disp_center()) < _zoom_radius() * 1.25:
				_toggle_display()
				get_viewport().set_input_as_handled()
			elif _display() and t.position.distance_to(_flir_center()) < _zoom_radius() * 1.1:
				heli.sight.flir = not heli.sight.flir
				get_viewport().set_input_as_handled()
			elif _has_next() and t.position.distance_to(_next_center()) < _zoom_radius() * 1.25:
				_next()
				get_viewport().set_input_as_handled()
			elif _has_gun() and t.position.distance_to(_gun_center()) < _gun_radius() * 1.2:
				_gun_touch = t.index
				_gun_pressed()
				get_viewport().set_input_as_handled()
		elif t.index == _fire_touch:
			_fire_touch = -1
			get_viewport().set_input_as_handled()
		elif t.index == _gun_touch:
			_gun_touch = -1
			get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var di := (event as InputEventScreenDrag).index
		if di == _fire_touch or di == _gun_touch:
			get_viewport().set_input_as_handled()


func _fire() -> void:
	var why := heli.missiles.fire() if heli.missiles_safe == "" else heli.missiles_safe
	if why != "":
		controls.show_message(why, 1.5)
	else:
		_flash = 1.5
		if _display():
			_display().flash = 1.5


func _artillery() -> void:
	var why := fire_support.call_fire()
	if why != "":
		controls.show_message(why, 1.8)


func _toggle_display() -> void:
	_display().zoomed = not _display().zoomed


func _next() -> void:
	if not _display().next_target():
		controls.show_message("RADAR: NO TARGETS", 1.2)


func _gun_pressed() -> void:
	var g := heli.sight_gun
	if g.ammo <= 0:
		controls.show_message("GUN EMPTY", 1.5)
	elif not heli.sight_gun_in_arc:
		controls.show_message("GUN CAN'T REACH: turn the nose to the target", 1.5)


func _zoom() -> void:
	controls.show_message("ZOOM " + heli.sight.cycle_zoom(), 0.8)


func _draw() -> void:
	if not _on():
		return
	var s := heli.sight
	var c := size * 0.5
	var g := Color(0.6, 1.0, 0.55, 0.95)
	var m := heli.missiles
	if _display():
		_draw_buttons(s, m)     # the picture and its symbology are on the gunner's screen
		return
	# the round view (TouchControls darkens round it): tick marks round the edge
	var rad := size.y * 0.47
	for i in 36:
		var ang := TAU * i / 36.0
		var d := Vector2(cos(ang), sin(ang))
		var l := 14.0 if i % 9 == 0 else 7.0
		draw_line(c + d * (rad - l), c + d * rad, Color(g, 0.6), 2.0)

	# crosshair: four lines with a gap, a dot, a box when it is on a vehicle
	var gap := 12.0
	var arm := size.y * 0.12
	for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
		draw_line(c + d * gap, c + d * (gap + arm), Color(0, 0, 0, 0.6), 4.0)
		draw_line(c + d * gap, c + d * (gap + arm), g, 2.0)
	draw_circle(c, 2.0, Color(1.0, 0.25, 0.15))
	if s.on_vehicle:
		var b := 26.0
		draw_rect(Rect2(c - Vector2(b, b), Vector2(b, b) * 2.0), Color(1.0, 0.3, 0.2, 0.95), false, 2.0)

	# readouts left and right of the circle
	var lx := c.x - rad - 10.0
	var ty := c.y - rad * 0.55
	var rng := "RANGE ----" if s.point == Vector3.INF else "RANGE %4d m" % int(s.range_m)
	_right(Vector2(lx, ty), rng, 20, g)
	_right(Vector2(lx, ty + 26.0), "ZOOM " + s.zoom_names[s.zoom], 20, g)
	_right(Vector2(lx, ty + 52.0), ("TRACKING VEHICLE" if s.tracking() else "TARGET: VEHICLE") if s.on_vehicle else ("LASER ON" if s.point != Vector3.INF else "NO LASER DOT"), 18,
		Color(1.0, 0.45, 0.35) if s.on_vehicle else g)
	_right(Vector2(lx, ty + 90.0), "MISSILES %d" % m.left, 20, Color(1, 0.85, 0.3) if m.left == 0 else g)
	if m.in_flight() > 0:
		_right(Vector2(lx, ty + 116.0), "IN FLIGHT %d" % m.in_flight(), 18, Color(1, 0.9, 0.5))
	if _has_gun():
		var ng := heli.sight_gun
		var gt := "GUN %d" % ng.ammo
		var col := _gun_color(ng)
		if ng.ammo > 0:
			gt += "  ON TARGET" if heli.sight_gun_on_target else ("  LAYING" if heli.sight_gun_in_arc else "  OUT OF ARC")
		_right(Vector2(lx, ty + 142.0), gt, 18, col)
	var pilot := "PILOT: HOVERING %d FT" % int(heli.hover.target_height * HeliFlightModel.FT) if heli.hover.engaged \
		else ("PILOT: ON THE GROUND" if heli.fm.on_ground else "PILOT: NOT HOVERING")
	_right(Vector2(lx, c.y + rad * 0.55), pilot, 16, Color(1, 1, 1, 0.85))
	# how far the sight is swung off the nose
	var rel := rad_to_deg(wrapf(s.yaw - s.heli_heading(), -PI, PI))
	_right(Vector2(lx, c.y + rad * 0.55 + 22.0), "NOSE %+4d" % int(-rel), 16, Color(1, 1, 1, 0.85))
	if _flash > 0.0 and fmod(_flash, 0.5) > 0.2:
		var t := "MISSILE AWAY"
		var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		_text(Vector2(c.x - w * 0.5, c.y + arm + 60.0), t, 24, Color(1, 0.9, 0.5))

	_draw_buttons(s, m)


func _draw_buttons(s: GunnerSight, m: HeliMissiles) -> void:
	if controls.menu_open:
		return
	# FIRE and ZOOM
	var fc := _fire_center()
	var fr := _fire_radius()
	draw_circle(fc, fr, Color(0.85, 0.15, 0.1, 0.75 if _fire_touch != -1 else 0.45))
	draw_arc(fc, fr, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
	var fire_label := ("MISSILE" if _has_gun() else "FIRE") if m.left > 0 else "EMPTY"
	_centered(fc + Vector2(0, 2), fire_label, 20, Color.WHITE)
	_centered(fc + Vector2(0, 24), str(m.left), 16, Color(1, 0.85, 0.3) if m.left == 0 else Color.WHITE)
	var zc := _zoom_center()
	var zr := _zoom_radius()
	draw_circle(zc, zr, Color(0.1, 0.1, 0.1, 0.5))
	draw_arc(zc, zr, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
	_centered(zc + Vector2(0, 0), "ZOOM", 16, Color.WHITE)
	_centered(zc + Vector2(0, 20), s.zoom_names[s.zoom], 16, Color.WHITE)
	if _has_gun():
		var gc := _gun_center()
		var gr := _gun_radius()
		var ng := heli.sight_gun
		var held := _gun_touch != -1 or heli.guns.sight_trigger
		draw_circle(gc, gr, Color(0.8, 0.45, 0.1, 0.75 if held else 0.45))
		draw_arc(gc, gr, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
		_centered(gc + Vector2(0, 2), "GUN" if ng.ammo > 0 else "EMPTY", 20, Color.WHITE)
		_centered(gc + Vector2(0, 22), str(ng.ammo), 16, Color(1, 0.85, 0.3) if ng.ammo == 0 else Color.WHITE)
	if fire_support:
		var ac := _arty_center()
		var guided := fire_support.choice() == "guided"
		var lines := fire_support.label()
		draw_circle(ac, _arty_radius(), Color(0.85, 0.45, 0.05, 0.6) if guided else Color(0.35, 0.38, 0.12, 0.65))
		draw_arc(ac, _arty_radius(), 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
		_centered(ac + Vector2(0, 0), lines[0], 19, Color.WHITE)
		_centered(ac + Vector2(0, 21), lines[1], 15, Color(1, 0.9, 0.5))
		var eta := fire_support.guided_eta()
		if eta >= 0.0:
			_centered(size * 0.5 + Vector2(0, size.y * 0.29), "HOLD THE LASER ON IT: %d s" % ceili(eta), 22, Color(1.0, 0.75, 0.35))
	var sd := _display()
	if sd:
		var dc := _disp_center()
		draw_circle(dc, zr, Color(0.1, 0.3, 0.15, 0.7 if sd.zoomed else 0.45))
		draw_arc(dc, zr, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
		_centered(dc + Vector2(0, 0), "DISPLAY", 14, Color.WHITE)
		_centered(dc + Vector2(0, 20), "BACK" if sd.zoomed else "ZOOM IN", 13, Color.WHITE)
		var fc2 := _flir_center()
		draw_circle(fc2, zr, Color(0.15, 0.15, 0.15, 0.5))
		draw_arc(fc2, zr, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
		_centered(fc2 + Vector2(0, 0), "FLIR" if s.flir else "TV", 16, Color.WHITE)
		_centered(fc2 + Vector2(0, 20), "to TV" if s.flir else "to FLIR", 12, Color(1, 1, 1, 0.8))
		if sd.radar:
			var nc := _next_center()
			draw_circle(nc, zr, Color(0.35, 0.22, 0.05, 0.5))
			draw_arc(nc, zr, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
			_centered(nc + Vector2(0, 0), "NEXT", 16, Color.WHITE)
			_centered(nc + Vector2(0, 20), "FCR %d" % sd.contacts.size(), 13, Color(1.0, 0.75, 0.35))


## The gun readout's colour: green on target, amber while it swings or can't reach, red empty.
func _gun_color(g: DoorGunner) -> Color:
	if g.ammo <= 0:
		return Color(1.0, 0.45, 0.35)
	if heli.sight_gun_on_target:
		return Color(0.6, 1.0, 0.55, 0.95)
	return Color(1, 0.85, 0.3)


func _right(at: Vector2, t: String, fs: int, col: Color) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(Vector2(at.x - w, at.y), t, fs, col)


func _centered(at: Vector2, t: String, fs: int, col: Color) -> void:
	var w := _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(at - Vector2(w * 0.5, 0), t, fs, col)


func _text(at: Vector2, t: String, fs: int, col: Color = Color.WHITE) -> void:
	draw_string_outline(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, at, t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
