class_name EvadeControls
extends Control
## Touch controls on foot (EvadeDirector), drawn over the view while the flight controls hide:
##   MOVE stick (round, bottom left): walk the way the camera looks; push it all the way to jog
##     if RUN is on
##   FIRE (round, red, right): the carbine, at the enemy nearest the middle of the view
##   RUN and HIDE (round, beside FIRE): toggles. HIDE crouches: slow, but hard to spot
##   SMOKE: violet smoke to mark the pickup for the rescue
##   GIVE UP (top right): back to the base in a new aircraft
##   VIEW (left of GIVE UP): first person (default) or over the shoulder
## Drag anywhere else to look around (the flight controls pass those drags to the camera).
## Top left: the rescue, how hidden you are, health and ammunition.
##
## Desktop keys: WASD walk, Shift run, Z hide, F fire, X smoke.

var director: EvadeDirector
var _stick_touch := -1
var _stick := Vector2.ZERO
var _fire_touch := -1
var _running := false
var _hiding := false
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()


func _stick_center() -> Vector2:
	return Vector2(size.x * 0.13, size.y * 0.72)

func _stick_radius() -> float:
	return size.y * 0.15

func _fire_center() -> Vector2:
	return Vector2(size.x * 0.88, size.y * 0.70)

func _fire_radius() -> float:
	return size.y * 0.105

func _small_radius() -> float:
	return size.y * 0.072

## The round toggles round FIRE: id -> centre.
func _small_buttons() -> Dictionary:
	var f := _fire_center()
	var r := _fire_radius()
	var s := _small_radius()
	return {
		"run": f + Vector2(-r - s - size.x * 0.02, r * 0.55),
		"hide": f + Vector2(-r - s - size.x * 0.02, -r * 0.75),
		"smoke": f + Vector2(0, -r - s - size.y * 0.05),
	}

func _give_up_rect() -> Rect2:
	var w := clampf(size.x * 0.1, 120.0, 170.0)
	var h := clampf(size.y * 0.075, 40.0, 60.0)
	return Rect2(size.x - w - 12.0, 12.0, w, h)


func _view_rect() -> Rect2:
	var g := _give_up_rect()
	return Rect2(g.position.x - g.size.x * 0.75 - 10.0, g.position.y, g.size.x * 0.75, g.size.y)


func _process(_dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	var p := _pilot()
	if p:
		var keys := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
		p.move = (_stick + keys).limit_length(1.0)
		p.running = _running or Input.is_physical_key_pressed(KEY_SHIFT)
		p.hiding = _hiding
		p.trigger = _fire_touch != -1 or Input.is_physical_key_pressed(KEY_F)
	queue_redraw()


func _pilot() -> PilotBrain:
	if director == null or director.pilot == null or not director.active:
		return null
	return director.pilot


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_Z:
			_toggle("hide")
		KEY_X:
			_toggle("smoke")
		KEY_V:
			if director and director.cam:
				director.cam.toggle_view()


func _toggle(id: String) -> void:
	match id:
		"run":
			_running = not _running
			if _running:
				_hiding = false
		"hide":
			_hiding = not _hiding
			if _hiding:
				_running = false
		"smoke":
			if director:
				director.pop_smoke()


## The game stops (pause menu, replay, another app in front): fingers lifted meanwhile are never
## reported here, so let go of everything now.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_stick_touch = -1
		_stick = Vector2.ZERO
		_fire_touch = -1


func _input(event: InputEvent) -> void:
	if _pilot() == null:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			if _give_up_rect().grow(6.0).has_point(t.position):
				get_viewport().set_input_as_handled()
				director.controls.action.emit("crash_ok")
				return
			if _view_rect().grow(6.0).has_point(t.position):
				get_viewport().set_input_as_handled()
				if director.cam:
					director.cam.toggle_view()
				return
			if _fire_touch == -1 and t.position.distance_to(_fire_center()) < _fire_radius() * 1.15:
				_fire_touch = t.index
				get_viewport().set_input_as_handled()
				return
			var smalls := _small_buttons()
			for id: String in smalls:
				if t.position.distance_to(smalls[id]) < _small_radius() * 1.2:
					_toggle(id)
					get_viewport().set_input_as_handled()
					return
			if _stick_touch == -1 and t.position.distance_to(_stick_center()) < _stick_radius() * 1.5:
				_stick_touch = t.index
				_move_stick(t.position)
				get_viewport().set_input_as_handled()
				return
		else:
			if t.index == _fire_touch:
				_fire_touch = -1
				get_viewport().set_input_as_handled()
			elif t.index == _stick_touch:
				_stick_touch = -1
				_stick = Vector2.ZERO
				get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var d := event as InputEventScreenDrag
		if d.index == _stick_touch:
			_move_stick(d.position)
			get_viewport().set_input_as_handled()
		elif d.index == _fire_touch:
			get_viewport().set_input_as_handled()


func _move_stick(p: Vector2) -> void:
	var v := (p - _stick_center()) / _stick_radius()
	if v.length() > 1.0:
		v = v.normalized()
	_stick = Vector2(v.x, -v.y)


# --- drawing -------------------------------------------------------------------------------------
func _draw() -> void:
	var p := _pilot()
	if p == null:
		return
	var ring := Color(1, 1, 1, 0.35)
	var fill := Color(0, 0, 0, 0.25)
	# move stick
	var sc := _stick_center()
	var sr := _stick_radius()
	draw_circle(sc, sr, fill)
	draw_arc(sc, sr, 0, TAU, 48, ring, 2.0)
	draw_circle(sc + Vector2(_stick.x, -_stick.y) * sr, sr * 0.38, Color(1, 1, 1, 0.6))
	_centered(sc + Vector2(0, sr + 24.0), "MOVE", 16, Color(1, 1, 1, 0.7))
	# fire
	var fc := _fire_center()
	var fr := _fire_radius()
	var held := _fire_touch != -1
	draw_circle(fc, fr, Color(0.85, 0.15, 0.1, 0.75 if held else 0.45))
	draw_arc(fc, fr, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
	_centered(fc + Vector2(0, 2), "FIRE" if p.mag > 0 or p.spare > 0 else "EMPTY", 20, Color.WHITE)
	_centered(fc + Vector2(0, 24), p.ammo_text(), 14, Color(1, 1, 1, 0.85))
	# toggles
	var lit := {"run": _running, "hide": _hiding, "smoke": false}
	var labels := {"run": "RUN", "hide": "HIDE", "smoke": "SMOKE %d" % director.smokes_left}
	var smalls := _small_buttons()
	for id: String in smalls:
		var c: Vector2 = smalls[id]
		var on: bool = lit[id]
		var bg := Color(0.95, 0.65, 0.15, 0.85) if on else Color(0.08, 0.1, 0.09, 0.62)
		if id == "smoke":
			bg = Color(0.55, 0.3, 0.75, 0.75 if director.smokes_left > 0 else 0.3)
		draw_circle(c, _small_radius(), bg)
		draw_arc(c, _small_radius(), 0, TAU, 32, Color(1, 1, 1, 0.55), 2.0)
		_centered(c + Vector2(0, 6), labels[id], 15, Color.WHITE)
	# give up
	var gr := _give_up_rect()
	draw_rect(gr, Color(0.08, 0.1, 0.09, 0.62))
	draw_rect(gr, Color(1, 1, 1, 0.4), false, 2.0)
	_centered(Vector2(gr.get_center().x, gr.get_center().y + 6.0), "GIVE UP", 17, Color.WHITE)
	var vr := _view_rect()
	draw_rect(vr, Color(0.08, 0.1, 0.09, 0.62))
	draw_rect(vr, Color(1, 1, 1, 0.4), false, 2.0)
	var fp := director.cam == null or director.cam.first_person
	_centered(Vector2(vr.get_center().x, vr.get_center().y + 6.0), "VIEW: 1ST" if fp else "VIEW: 3RD", 15, Color.WHITE)
	# status, top left
	var x := 18.0
	var y := 34.0
	_text(Vector2(x, y), "ON FOOT: EVADE", 22, Color(1, 0.85, 0.3))
	y += 28.0
	_text(Vector2(x, y), director.rescue_line(), 17, Color(0.6, 1.0, 0.65))
	y += 24.0
	var hidden := p.concealment
	var seen := director.seen_by()
	var vis := "SEEN BY %d" % seen if seen > 0 else ("HIDDEN" if hidden >= 0.5 else ("HARD TO SEE" if hidden >= 0.25 else "EXPOSED"))
	var vcol := Color(1, 0.35, 0.3) if seen > 0 else (Color(0.6, 1, 0.6) if hidden >= 0.5 else Color(1, 0.85, 0.3))
	_text(Vector2(x, y), vis, 17, vcol)
	# a bar for how hidden he is
	var bar := Rect2(x + 150.0, y - 13.0, 120.0, 12.0)
	draw_rect(bar, Color(0, 0, 0, 0.45))
	draw_rect(Rect2(bar.position, Vector2(bar.size.x * clampf(hidden / 0.85, 0.0, 1.0), bar.size.y)), vcol)
	y += 24.0
	var hp := p.health / p.max_health()
	var htxt := "HEALTH %d%%" % int(round(maxf(hp, 0.0) * 100.0))
	if p.state == SoldierBrain.State.WOUNDED:
		htxt = "DOWN, BLEEDING: %d S" % int(p.bleed)
	_text(Vector2(x, y), htxt, 17, Color.WHITE if hp > 0.5 and p.state != SoldierBrain.State.WOUNDED else Color(1, 0.45, 0.35))
	# the aim: brackets on the enemy the carbine will go for
	var cam := get_viewport().get_camera_3d()
	if cam and p.target and is_instance_valid(cam):
		var at := p.target.pos + Vector3(0, 1.1, 0)
		if not cam.is_position_behind(at):
			var sp := cam.unproject_position(at)
			var k := 16.0
			var col := Color(1, 0.3, 0.25, 0.9)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var corner := sp + Vector2(sx, sy) * k
					draw_line(corner, corner - Vector2(sx * 7.0, 0), col, 2.0)
					draw_line(corner, corner - Vector2(0, sy * 7.0), col, 2.0)
	else:
		# a small dot in the middle: where a shot would go
		draw_circle(size * 0.5, 2.5, Color(1, 1, 1, 0.6))


func _centered(at: Vector2, s: String, fs: int, col: Color) -> void:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(at - Vector2(w * 0.5, 0), s, fs, col)


func _text(at: Vector2, s: String, fs: int, col: Color = Color.WHITE) -> void:
	draw_string_outline(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
