class_name MarineControls
extends Control
## Touch controls for the Marine (MarineDirector), drawn over the view while the flight
## controls hide:
##   MOVE stick (round, bottom left, on foot only): walk the way you look; RUN makes it a run
##   FIRE (round, red, right): your weapon at the enemy nearest the middle of the view; aboard,
##     out of the open door, or the door gun when you are on it
##   RUN, CROUCH, AIM (down the sights; the marksman's scope) and the class special
##     (GRENADE / 40MM / ROCKET / HEAL) round FIRE, RELOAD under it, and while aiming SIGHT
##     (RCO / RMR on the M4, 3.5X / 10X on the M110)
## Through a magnified sight the picture in the glass is drawn here (TA31 RCO: the red chevron
## and its bullet-drop ladder; the M110's Leupold: a mil-dot crosshair); 1x sights get their
## reticle on the glass where the weapon points (EOTech ring and dot, RMR dot).
## Red marks round the middle show where fire is coming from.
## In a ground vehicle (VehicleRide): the stick steers and gives gas in the driver's seat; on the gun
##   FIRE is its gun, with MISSILE, COAX and ZOOM round it; on the deck he keeps his own weapon.
##   Top right SEAT goes to the next place, VIEW to the outside and back, GET OUT when it stands.
##   On foot GET IN: <vehicle> shows up beside one of your side's.
##   Top right: RADIO (opens the radio list), VIEW, and aboard DOOR GUN and GET OUT (landed);
##     on foot BOARD when you stand by a landed transport's door
## Drag anywhere else to look around (or to swing the door gun).
## Top left: your class, the transport, the objective, the squad, health, kills.
## Top middle: a compass strip with the objective, RAVEN 1-1, the LZ and the mark on it.
## A hit marker when your rounds hit, ENEMY DOWN when one falls.
##
## Desktop keys: WASD walk, Shift run, C crouch, Q aim, F fire, G special, R radio,
## V view, E door gun, X reload, Z sight, B smoke, N first aid (bailed out).

var director: MarineDirector
var radio_open := false
var _stick_touch := -1
var _stick := Vector2.ZERO
var _fire_touch := -1
var _coax_touch := -1
var _running := false
var _crouch := false
var _font: Font


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()


func fire_held() -> bool:
	return _fire_touch != -1 or Input.is_physical_key_pressed(KEY_F)


func coax_held() -> bool:
	return _coax_touch != -1 or (_ride() != null and _ride().has_coax() and Input.is_physical_key_pressed(KEY_G))


## The vehicle he is in, or null.
func _ride() -> VehicleRide:
	return director.ride if director and director.ride and director.ride.riding() else null


## The stick is on the screen: on foot, and at the wheel.
func _has_stick() -> bool:
	var r := _ride()
	return r.post == "driver" if r else not director.aboard()


## FIRE is on the screen: always but at the wheel.
func _has_fire() -> bool:
	var r := _ride()
	return r == null or r.post == "rider" or (r.post == "gunner" and r.has_gun())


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


## The round buttons round FIRE: id -> centre (only the ones that apply now).
func _small_buttons() -> Dictionary:
	var f := _fire_center()
	var r := _fire_radius()
	var s := _small_radius()
	var out := {}
	var m := _m()
	if m == null:
		return out
	var ride := _ride()
	if ride and ride.post == "gunner":
		if ride.has_missiles():
			out["missile"] = f if not ride.has_gun() else f + Vector2(0, -r - s - size.y * 0.05)
		if ride.has_coax():
			out["coax"] = f + Vector2(0, -r - s - size.y * 0.05)
		out["zoom"] = f + Vector2(-r - s - size.x * 0.02, -r * 0.1)
		return out
	if ride and ride.post == "driver":
		return out
	if not director.aboard() and ride == null:
		out["run"] = f + Vector2(-r - s - size.x * 0.02, r * 0.55)
		out["crouch"] = f + Vector2(-r - s - size.x * 0.02, -r * 0.75)
	if m.special != "" and director.on_gun == "":
		out["special"] = f + Vector2(0, -r - s - size.y * 0.05)
	if director.on_gun == "":
		# AIM: down the sights (the marksman's scope), left of the RUN / CROUCH column
		out["aim"] = f + Vector2(-r - s * 3.0 - size.x * 0.045, -r * 0.1)
		# RELOAD under FIRE; SIGHT over AIM while aiming (weapons with two sights)
		out["reload"] = f + Vector2(r * 0.35, r + s + size.y * 0.012)
		var vm := _vm()
		if m.aiming and vm and vm.sights().size() > 1:
			out["sight"] = out["aim"] + Vector2(0, -s * 2.3)
	# the bailed-out pilot's SMOKE over the RUN / CROUCH column, AID over the grenades
	if ride == null:
		var k := 0
		for e: Array in director.extra_buttons():
			out[e[0]] = f + (Vector2(-r - s - size.x * 0.02, -r * 0.75 - s * 2.3) if k == 0 else Vector2(0, -r - s * 3.3 - size.y * 0.05))
			k += 1
	return out


func _vm() -> MarineViewModel:
	return director.cam.vm if director and director.cam else null


func _button_h() -> float:
	return clampf(size.y * 0.075, 40.0, 60.0)


## Top-right row (right to left, clear of the pause button): [id, label, lit].
func _top_items() -> Array:
	var out := [["radio", "RADIO", radio_open]]
	out.append_array(director.extra_top())
	var fp := director.cam == null or director.cam.first_person
	var ride := _ride()
	if ride:
		out.append(["view", "VIEW: OUTSIDE" if ride.outside else ("VIEW: SIGHT" if ride.sighted() else "VIEW: INSIDE"), false])
		if ride.can_change():
			out.append(["seat", {"driver": "SEAT: DRIVER", "gunner": "SEAT: GUNNER", "rider": "SEAT: RIDER"}[ride.post], false])
		if absf(ride.v.speed) < 2.0:
			out.append(["leave", "GET OUT", false])
		return out
	out.append(["view", "VIEW: 1ST" if fp else "VIEW: 3RD", false])
	var by := director.ride.at_hand() if director.ride else null
	if by:
		out.append(["getin", "GET IN: %s" % by.display_name(), true])
	if director.aboard():
		if director.can_take_gun():
			out.append(["gun", "LEAVE GUN" if director.on_gun != "" else "DOOR GUN", director.on_gun != ""])
		if director.heli.is_landed():
			out.append(["out", "GET OUT", false])
	elif director.heli.is_landed() and director.marine.alive() and director._door_distance() < 14.0 \
			and director.marine.state != SoldierBrain.State.WOUNDED:
		out.append(["board", "FLY AGAIN" if director.walking else "BOARD", false])
	return out


func _top_rects() -> Array:
	var h := _button_h()
	var w := clampf(size.x * 0.095, 112.0, 160.0)
	var gap := 8.0
	var x := size.x - 8.0 - h - 16.0     # the pause button sits at the far right
	var out := []
	for it: Array in _top_items():
		var w0 := w
		w = maxf(w, _font.get_string_size(it[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 16).x + 22.0)
		x -= w
		out.append([it[0], it[1], it[2], Rect2(x, 12.0, w, h)])
		x -= gap
		w = w0
	return out


## The radio list: a column of big buttons in the middle, under the top row.
func _radio_rects() -> Array:
	var items := director.radio_items()
	var w := clampf(size.x * 0.3, 300.0, 440.0)
	var h := clampf(size.y * 0.075, 42.0, 58.0)
	var gap := 6.0
	var x := size.x * 0.5 - w * 0.25           # middle of the screen, clear of the round buttons
	var y := 12.0 + _button_h() + 14.0
	var max_h := size.y * 0.92 - y
	h = minf(h, (max_h - gap * (items.size() - 1)) / maxf(items.size(), 1.0))
	var out := []
	for i in items.size():
		out.append([items[i][0], items[i][1], Rect2(x, y + i * (h + gap), w, h)])
	return out


func _process(_dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	var m := _m()
	if m:
		var keys := Vector2(float(Input.is_physical_key_pressed(KEY_D)) - float(Input.is_physical_key_pressed(KEY_A)),
			float(Input.is_physical_key_pressed(KEY_W)) - float(Input.is_physical_key_pressed(KEY_S)))
		var ride := _ride()
		m.move = Vector2.ZERO if director.aboard() or ride else (_stick + keys).limit_length(1.0)
		if ride and ride.post == "driver":
			# a thumb pushed about straight means straight
			var h := (_stick + keys).limit_length(1.0)
			ride.v.hand = Vector2(signf(h.x) * maxf(absf(h.x) - 0.12, 0.0) / 0.88, signf(h.y) * maxf(absf(h.y) - 0.1, 0.0) / 0.9)
		m.running = _running or Input.is_physical_key_pressed(KEY_SHIFT)
		m.hiding = _crouch
		m.trigger = fire_held() and director.on_gun == "" and (ride == null or ride.post == "rider")
	queue_redraw()


func _m() -> MarineBrain:
	if director == null or director.marine == null or director.result != "":
		return null
	return director.marine


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or _m() == null:
		return
	match k.physical_keycode:
		KEY_C:
			_press("crouch")
		KEY_Q:
			_press("zoom" if _ride() and _ride().post == "gunner" else "aim")
		KEY_G:
			if _ride() == null or _ride().post == "rider":
				_press("special")
		KEY_R:
			_press("radio")
		KEY_V:
			_press("view")
		KEY_E:
			_press("leave" if _ride() else ("getin" if director.ride and director.ride.at_hand() else "gun"))
		KEY_T:
			_press("seat")
		KEY_H:
			_press("missile")
		KEY_X:
			_press("reload")
		KEY_Z:
			_press("sight")
		KEY_B, KEY_N:
			var id := "smoke" if k.physical_keycode == KEY_B else "aid"
			if director.extra_buttons().any(func(e: Array) -> bool: return e[0] == id):
				_press(id)
		KEY_1, KEY_2, KEY_3, KEY_4, KEY_5, KEY_6, KEY_7, KEY_8, KEY_9:
			if radio_open:
				var items := director.radio_items()
				var i: int = k.physical_keycode - KEY_1
				if i < items.size():
					_press("r:" + String(items[i][0]))


func _press(id: String) -> void:
	var m := _m()
	if m == null:
		return
	if id.begins_with("r:"):
		radio_open = false
		director.radio(id.substr(2))
		return
	match id:
		"run":
			_running = not _running
			if _running:
				_crouch = false
		"crouch":
			_crouch = not _crouch
			if _crouch:
				_running = false
		"aim":
			m.aiming = not m.aiming
			if m.aiming:
				_running = false
		"special":
			var at := Vector3.ZERO
			if m.special in ["frag", "launcher", "rocket"]:
				at = director.aim_point()
				var eye := get_viewport().get_camera_3d()
				if at == Vector3.INF and eye:
					at = eye.global_position - eye.global_basis.z * 2000.0      # at the sky: as far as it goes that way
			var msg := m.use_special(director.battle, at)
			if msg != "":
				director._say(msg, 2.0)
		"radio":
			radio_open = not radio_open
		"smoke", "aid", "give_up":
			director.extra_press(id)
		"reload":
			if not m.reload():
				director._say("NO SPARE MAGAZINES" if m.spare <= 0 else "", 1.2)
		"sight":
			var vm := _vm()
			if vm:
				vm.next_sight()
				director._say(String(vm.sight_def()["name"]), 1.0)

		"seat":
			if _ride():
				_let_go()
				_ride().next_post()
		"leave":
			if _ride():
				_let_go()
				_ride().leave()
		"getin":
			var by := director.ride.at_hand()
			if by:
				_let_go()
				_running = false
				_crouch = false
				director.ride.enter(by)
		"zoom":
			if _ride():
				_ride().zoomed = not _ride().zoomed
		"missile":
			if _ride():
				_ride().fire_missile()
		"view":
			if _ride():
				_ride().toggle_view()
			elif director.cam:
				director.cam.toggle_view()
		"gun":
			if director.on_gun != "":
				director.leave_gun()
			else:
				director.take_gun()
		"out":
			director.get_out()
		"board":
			if director._door_distance() < MarineDirector.BOARD_REACH * 2.0:
				director.board_marine()
			else:
				director._say("WALK UP TO THE DOOR", 1.5)


## The game stops (pause menu, replay, another app in front): fingers lifted meanwhile are never
## reported here, so let go of everything now.
func _notification(what: int) -> void:
	if what == NOTIFICATION_PAUSED or what == NOTIFICATION_DISABLED or what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_let_go()


func _let_go() -> void:
	_stick_touch = -1
	_stick = Vector2.ZERO
	_fire_touch = -1
	_coax_touch = -1


func _input(event: InputEvent) -> void:
	if _m() == null:
		return
	if event is InputEventScreenTouch:
		var t := event as InputEventScreenTouch
		if t.pressed:
			for b: Array in _top_rects():
				if (b[3] as Rect2).grow(5.0).has_point(t.position):
					get_viewport().set_input_as_handled()
					_press(b[0])
					return
			if radio_open:
				for b: Array in _radio_rects():
					if (b[2] as Rect2).grow(3.0).has_point(t.position):
						get_viewport().set_input_as_handled()
						_press("r:" + String(b[0]))
						return
			if _has_fire() and _fire_touch == -1 and t.position.distance_to(_fire_center()) < _fire_radius() * 1.15:
				_fire_touch = t.index
				get_viewport().set_input_as_handled()
				return
			var smalls := _small_buttons()
			for id: String in smalls:
				if t.position.distance_to(smalls[id]) < _small_radius() * 1.2:
					if id == "coax":
						_coax_touch = t.index
					else:
						_press(id)
					get_viewport().set_input_as_handled()
					return
			if _has_stick() and _stick_touch == -1 and t.position.distance_to(_stick_center()) < _stick_radius() * 1.5:
				_stick_touch = t.index
				_move_stick(t.position)
				get_viewport().set_input_as_handled()
				return
		else:
			if t.index == _fire_touch:
				_fire_touch = -1
				get_viewport().set_input_as_handled()
			elif t.index == _coax_touch:
				_coax_touch = -1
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
		elif d.index == _fire_touch or d.index == _coax_touch:
			get_viewport().set_input_as_handled()


func _move_stick(p: Vector2) -> void:
	var v := (p - _stick_center()) / _stick_radius()
	if v.length() > 1.0:
		v = v.normalized()
	_stick = Vector2(v.x, -v.y)


# --- drawing -------------------------------------------------------------------------------------
func _draw() -> void:
	var m := _m()
	if m == null:
		return
	var aboard := director.aboard()
	var ride := _ride()
	if ride and ride.post == "gunner":
		_draw_gun_sight(ride)
	elif director.on_gun == "" and m.aiming:
		_draw_sight(m)          # first: the scope's black tube must not cover FIRE and the other buttons
	var ring := Color(1, 1, 1, 0.35)
	var fill := Color(0, 0, 0, 0.25)
	if _has_stick():
		var sc := _stick_center()
		var sr := _stick_radius()
		draw_circle(sc, sr, fill)
		draw_arc(sc, sr, 0, TAU, 48, ring, 2.0)
		draw_circle(sc + Vector2(_stick.x, -_stick.y) * sr, sr * 0.38, Color(1, 1, 1, 0.6))
		_centered(sc + Vector2(0, sr + 24.0), "DRIVE" if ride else "MOVE", 16, Color(1, 1, 1, 0.7))
	# fire
	var fc := _fire_center()
	var fr := _fire_radius()
	var held := _fire_touch != -1
	if _has_fire():
		draw_circle(fc, fr, Color(0.85, 0.15, 0.1, 0.75 if held else 0.45))
		draw_arc(fc, fr, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
	var ammo := m.ammo_text()
	var label := "FIRE"
	if director.on_gun != "":
		var g: DoorGunner = director.heli.guns.guns.get(director.on_gun)
		ammo = "GUN %d" % (g.ammo if g else 0)
	elif ride and ride.post == "gunner":
		ammo = str(ride.rounds())
		if ride.reload_left() > 0.0:
			label = "LOADING"
	elif ride and not m.door_open:
		label = "NO VIEW"
	elif aboard and not m.door_open:
		label = "DOOR SHUT"
	elif m.mag <= 0 and m.spare <= 0:
		label = "EMPTY"
	if _has_fire():
		_centered(fc + Vector2(0, 2), label, 20, Color.WHITE)
		_centered(fc + Vector2(0, 24), ammo, 14, Color(1, 1, 1, 0.85))
	# round toggles
	var smalls := _small_buttons()
	var extras := director.extra_buttons()
	for id: String in smalls:
		var c: Vector2 = smalls[id]
		var on: bool = (id == "run" and _running) or (id == "crouch" and _crouch) or (id == "aim" and m.aiming) \
			or (id == "zoom" and ride and ride.zoomed) or (id == "coax" and _coax_touch != -1)
		var bg := Color(0.95, 0.65, 0.15, 0.85) if on else Color(0.08, 0.1, 0.09, 0.62)
		var vmn := _vm()
		var txt: String = {"run": "RUN", "crouch": "CROUCH", "aim": "SCOPE" if m.class_id == "marksman" else "AIM",
			"reload": "RELOAD", "zoom": "ZOOM", "coax": "COAX", "missile": "MISSILE", "sight": String(vmn.sight_def()["name"]) if vmn else "SIGHT"}.get(id, "")
		if id == "reload" and m.reload_progress() >= 0.0:
			on = true
		if id == "special":
			txt = MarineClass.special_label(m.class_id, m.special_left)
			if m.heal_left > 0.0:
				txt = "%.0f S" % m.heal_left
			if m.special_left <= 0 and m.special not in ["zoom"]:
				bg.a = 0.3
		for e: Array in extras:
			if e[0] == id:
				txt = e[1]
				bg = e[2]
		if id == "missile":
			var wait := ride.missile_wait()
			txt = "%d S" % ceili(wait) if wait > 0.0 and ride.missiles() > 0 else "MISSILE"
			bg = Color(0.7, 0.3, 0.08, 0.75 if wait <= 0.0 and ride.missiles() > 0 else 0.3)
		draw_circle(c, _small_radius(), bg)
		draw_arc(c, _small_radius(), 0, TAU, 32, Color(1, 1, 1, 0.55), 2.0)
		_centered(c + Vector2(0, 6), txt, 14 if txt.length() > 7 else 15, Color.WHITE)
	_draw_top_row()
	_draw_compass()
	if radio_open:
		for b: Array in _radio_rects():
			var r: Rect2 = b[2]
			MenuCanvas.box(self, r, Color(0.06, 0.12, 0.08, 0.85), Color(0.55, 1.0, 0.6, 0.55), 2, 12)
			_text(Vector2(r.position.x + 14.0, r.get_center().y + 6.0), b[1], 17, Color(0.85, 1.0, 0.85))
	# status, top left (under the radio messages' line)
	var x := 18.0
	var y := 34.0
	_text(Vector2(x, y), director.title_line(), 21, Color(1, 0.85, 0.3))
	y += 26.0
	if ride:
		for l: String in ride.status_lines():
			_text(Vector2(x, y), l, 16, Color(1, 0.45, 0.35) if l.begins_with("TOO ") else Color(0.75, 0.92, 1.0))
			y += 22.0
	_text(Vector2(x, y), director.transport_line(), 16, Color(0.6, 1.0, 0.65))
	y += 22.0
	if director.objective_line() != "":
		_text(Vector2(x, y), director.objective_line(), 16, Color(1.0, 0.7, 0.45))
		y += 22.0
	_text(Vector2(x, y), director.squad_line(), 16, Color(0.85, 0.9, 0.85))
	y += 22.0
	var hid := director.hidden_line()
	if not hid.is_empty() and ride == null:
		# how hard he is to spot, with a bar for how well hidden he is
		_text(Vector2(x, y), hid[0], 16, hid[1])
		var bar := Rect2(x + 130.0, y - 12.0, 110.0, 11.0)
		draw_rect(bar, Color(0, 0, 0, 0.45))
		draw_rect(Rect2(bar.position, Vector2(bar.size.x * float(hid[2]), bar.size.y)), hid[1])
		y += 22.0
	var hp := m.health / m.max_health()
	var htxt := "HEALTH %d%%" % int(round(maxf(hp, 0.0) * 100.0))
	if m.state == SoldierBrain.State.WOUNDED:
		htxt = "DOWN, BLEEDING: %d S" % int(m.bleed)
	_text(Vector2(x, y), htxt, 16, Color.WHITE if hp > 0.5 and m.state != SoldierBrain.State.WOUNDED else Color(1, 0.45, 0.35))
	y += 22.0
	_text(Vector2(x, y), "KILLS %d" % director._kills(), 16, Color(0.85, 0.9, 0.85))
	# aim brackets on the enemy the weapon will go for, else a dot
	var cam := get_viewport().get_camera_3d()
	if ride and ride.post != "rider":
		pass
	elif director.on_gun != "":
		draw_arc(size * 0.5, 9.0, 0, TAU, 20, Color(1, 1, 1, 0.6), 1.5)
	elif cam and m.target and is_instance_valid(cam):
		var at := m.target.pos + Vector3(0, 1.1, 0)
		if not cam.is_position_behind(at):
			var sp := cam.unproject_position(at)
			var k := 16.0
			var col := Color(1, 0.3, 0.25, 0.9)
			for sx in [-1.0, 1.0]:
				for sy in [-1.0, 1.0]:
					var corner := sp + Vector2(sx, sy) * k
					draw_line(corner, corner - Vector2(sx * 7.0, 0), col, 2.0)
					draw_line(corner, corner - Vector2(0, sy * 7.0), col, 2.0)
	elif not m.aiming:
		draw_circle(size * 0.5, 2.5, Color(1, 1, 1, 0.6))
	_draw_hit_marks(m)

	# hit marker and ENEMY DOWN
	if m.hit_flash > 0.0 or m.kill_flash > 1.3:
		var c := size * 0.5
		var hc := Color(1, 0.25, 0.2, 0.95) if m.kill_flash > 1.3 else Color(1, 1, 1, 0.9)
		for sx in [-1.0, 1.0]:
			for sy in [-1.0, 1.0]:
				var dv := Vector2(sx, sy).normalized()
				draw_line(c + dv * 7.0, c + dv * 15.0, hc, 2.5)
	if m.kill_flash > 0.0:
		var a := clampf(m.kill_flash / 0.5, 0.0, 1.0)
		_centered(Vector2(size.x * 0.5, size.y * 0.5 + 58.0), "ENEMY DOWN", 24, Color(1, 0.35, 0.25, a))


func _draw_top_row() -> void:
	for b: Array in _top_rects():
		var r: Rect2 = b[3]
		MenuCanvas.box(self, r, Color(0.95, 0.65, 0.15, 0.9) if b[2] else Color(0.08, 0.1, 0.09, 0.62), Color(1, 1, 1, 0.35), 2, 12)
		_centered(Vector2(r.get_center().x, r.get_center().y + 6.0), b[1], 16, Color.WHITE)


## The compass strip, top middle: 120 degrees either side of where you look, with the
## objective (orange), RAVEN 1-1 (green), the LZ (yellow) and the mark (red) on it.
func _draw_compass() -> void:
	var rects := _top_rects()
	var right := size.x * 0.56
	if not rects.is_empty():
		right = (rects[rects.size() - 1][3] as Rect2).position.x - 16.0
	var left := size.x * 0.22
	if right - left < 200.0:
		return
	var w := minf(right - left, size.x * 0.3)
	var cx := (left + right) * 0.5
	var y := 12.0
	var h := 30.0
	var yaw := director.cam._world_yaw() if director.cam else director.marine.view_yaw
	var head := fposmod(-rad_to_deg(yaw), 360.0)       # 0 = north (-Z), clockwise
	var half := 60.0
	var px := w / (half * 2.0)
	draw_rect(Rect2(cx - w * 0.5, y, w, h), Color(0, 0, 0, 0.35))
	var names := {0: "N", 45: "NE", 90: "E", 135: "SE", 180: "S", 225: "SW", 270: "W", 315: "NW"}
	var d0 := int(floorf((head - half) / 15.0)) * 15
	var d := d0
	while d <= head + half:
		var x := cx + (float(d) - head) * px
		var dn := posmod(d, 360)
		if names.has(dn):
			_centered(Vector2(x, y + 22.0), names[dn], 16 if dn % 90 == 0 else 13, Color(1, 0.85, 0.3) if dn == 0 else Color.WHITE)
		else:
			draw_line(Vector2(x, y + 4.0), Vector2(x, y + (12.0 if dn % 45 == 0 else 8.0)), Color(1, 1, 1, 0.6), 1.5)
		d += 15
	draw_line(Vector2(cx, y + h), Vector2(cx, y + h + 7.0), Color(1, 0.85, 0.3), 2.0)
	_centered(Vector2(cx, y + h + 22.0), "%03d" % (int(round(head)) % 360), 13, Color(1, 1, 1, 0.8))
	# what's out there
	for mk: Dictionary in director.hud_marks():
		var at: Vector3 = mk["at"]
		var v := Vector3(at.x - director.marine.pos.x, 0.0, at.z - director.marine.pos.z)
		if v.length() < 3.0:
			continue
		var b := fposmod(rad_to_deg(atan2(v.x, -v.z)), 360.0)
		var off := wrapf(b - head, -180.0, 180.0)
		var col: Color = mk["colour"]
		var x := cx + clampf(off, -half, half) * px
		var tri := PackedVector2Array([Vector2(x, y + h - 2.0), Vector2(x - 6.0, y + h - 12.0), Vector2(x + 6.0, y + h - 12.0)])
		draw_colored_polygon(tri, col if absf(off) <= half else Color(col, 0.4))


func _centered(at: Vector2, s: String, fs: int, col: Color) -> void:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(at - Vector2(w * 0.5, 0), s, fs, col)


func _text(at: Vector2, s: String, fs: int, col: Color = Color.WHITE) -> void:
	draw_string_outline(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


# --- sights ---------------------------------------------------------------------------------------
const RETICLE_RED := Color(1.0, 0.16, 0.08, 0.95)
const RETICLE_AMBER := Color(1.0, 0.42, 0.1, 0.95)

## Pixels per radian at the middle of the view now.
func _px_per_rad() -> float:
	var cam := get_viewport().get_camera_3d()
	var f := deg_to_rad(cam.fov if cam else 70.0)
	return size.y * 0.5 / tan(f * 0.5)


func _draw_sight(m: MarineBrain) -> void:
	var vm := _vm()
	if vm == null or vm.mesh == null:
		return
	var ov := vm.overlay()
	if ov == "rco":
		_draw_eyepiece(size.y * 0.43)
		_draw_rco_reticle(size * 0.5)
	elif ov == "mildot":
		_draw_eyepiece(size.y * 0.47)
		_draw_mildot(size * 0.5)
	elif vm.ads > 0.85 and vm.sight_def()["overlay"] == "":
		# 1x sights: the reticle on the glass, where the weapon points
		var cam := get_viewport().get_camera_3d()
		if cam == null:
			return
		var at := cam.global_transform * vm.aim_point_local()
		if cam.is_position_behind(at):
			return
		var c := cam.unproject_position(at)
		var moa := deg_to_rad(1.0 / 60.0) * _px_per_rad()
		if vm.sight() == "holo":
			# EOTech 68 MOA ring, 1 MOA dot (the ring drawn no smaller than a thumb's width)
			var rr := maxf(34.0 * moa, size.y * 0.035)
			draw_arc(c, rr, 0, TAU, 48, RETICLE_RED, 2.0)
			draw_circle(c, maxf(moa, 2.0), RETICLE_RED)
			for a in [0.0, PI * 0.5, PI, PI * 1.5]:
				var d := Vector2(cos(a), sin(a))
				draw_line(c + d * rr, c + d * (rr - maxf(4.0, rr * 0.12)), RETICLE_RED, 2.0)
		else:
			# RMR 3.25 MOA dot
			draw_circle(c, maxf(1.6 * moa, 2.6), RETICLE_RED)
			draw_circle(c, maxf(1.6 * moa, 2.6) + 2.0, Color(1, 0.2, 0.1, 0.25))


## The dark tube round the glass: black outside the eyepiece, a soft edge and the housing's rim.
func _draw_eyepiece(r: float) -> void:
	var c := size * 0.5
	var big := size.length()
	draw_arc(c, r + big * 0.5, 0, TAU, 96, Color(0, 0, 0, 1), big)
	for i in 6:
		var k := float(i) / 6.0
		draw_arc(c, r - k * r * 0.1, 0, TAU, 96, Color(0, 0, 0, 0.32 * (1.0 - k)), r * 0.02)
	draw_arc(c, r + 2.0, 0, TAU, 96, Color(0.12, 0.12, 0.12, 1.0), 4.0)


## TA31RCO-M4CP: the red chevron (tip on the 300 m point, here the zero), the bullet-drop post
## under it with stadia lines for 400 to 800 m, thin black crosshair lines either side.
func _draw_rco_reticle(c: Vector2) -> void:
	# a milliradian in pixels (drawn no smaller than a phone screen can show)
	var mr := maxf(_px_per_rad() * 0.001, size.y * 0.0042)
	var blk := Color(0.02, 0.02, 0.02, 0.9)
	var w := maxf(2.0, mr * 0.35)
	# horizontal line: heavy outside, thin towards the middle, a gap round the chevron
	draw_line(c + Vector2(-size.y * 0.43, 0), c + Vector2(-mr * 12.0, 0), blk, w * 1.6)
	draw_line(c + Vector2(-mr * 12.0, 0), c + Vector2(-mr * 4.0, 0), blk, w * 0.6)
	draw_line(c + Vector2(mr * 4.0, 0), c + Vector2(mr * 12.0, 0), blk, w * 0.6)
	draw_line(c + Vector2(mr * 12.0, 0), c + Vector2(size.y * 0.43, 0), blk, w * 1.6)
	# the chevron: tip at the aim point, arms down and out
	var arm := mr * 3.2
	var pts := PackedVector2Array([c + Vector2(-arm, arm * 0.95), c, c + Vector2(arm, arm * 0.95)])
	draw_polyline(pts, Color(0, 0, 0, 0.6), w * 2.4)
	draw_polyline(pts, RETICLE_AMBER, w * 1.5)
	# bullet-drop post and its stadia (shoulder widths at 400, 500, 600, 700, 800 m)
	var top := c + Vector2(0, arm * 1.1)
	draw_line(top, c + Vector2(0, mr * 22.0), blk, w * 0.6)
	var drops := [[5.0, 1.2], [8.0, 0.95], [11.5, 0.8], [15.5, 0.67], [20.0, 0.58]]
	for i in drops.size():
		var y: float = drops[i][0] * mr
		var hw: float = drops[i][1] * mr * 1.6
		draw_line(c + Vector2(-hw, y), c + Vector2(hw, y), blk, w * 0.55)
		if i < 3:
			_centered(c + Vector2(hw + mr * 2.2, y + 4.0), str(4 + i), 11, Color(0, 0, 0, 0.75))
	draw_line(c + Vector2(0, mr * 26.0), c + Vector2(0, size.y * 0.43), blk, w * 1.6)


## The M110's Leupold Mk 4: mil-dot crosshair with heavy posts out to the tube.
func _draw_mildot(c: Vector2) -> void:
	var mr := _px_per_rad() * 0.001
	var vm := _vm()
	if vm and vm.sight() == "scope_lo":
		mr *= 10.0 / 3.5 * 0.35                  # second focal plane: the dots are right at 10x
	var blk := Color(0.0, 0.0, 0.0, 0.95)
	var r := size.y * 0.47
	var thin := 1.4
	var post := maxf(5.0, r * 0.03)
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
		draw_line(c + d * mr * 5.0, c + d * r, blk, thin)
		draw_line(c + d * maxf(mr * 5.0, r * 0.45), c + d * r, blk, post)
		for i in range(1, 5):
			draw_circle(c + d * mr * float(i), maxf(mr * 0.12, 1.6), blk)
	draw_circle(c, 1.2, blk)


## Red marks round the middle of the view: where the rounds came from (bright for hits).
func _draw_hit_marks(m: MarineBrain) -> void:
	if m.hits_from.is_empty():
		return
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	var f := -cam.global_basis.z
	var view_yaw := atan2(-f.x, -f.z)
	var c := size * 0.5
	var r := size.y * 0.2
	for h: Dictionary in m.hits_from:
		var to: Vector3 = (h["from"] as Vector3) - m.pos
		var a := atan2(-to.x, -to.z) - view_yaw
		# screen angle: 0 = up (ahead), clockwise to the right
		var sa := -a - PI * 0.5
		var alpha := clampf(float(h["t"]) / MarineBrain.HIT_MARK_TIME, 0.0, 1.0)
		var col := Color(1.0, 0.12, 0.08, 0.85 * alpha) if h["hit"] else Color(1.0, 0.6, 0.2, 0.5 * alpha)
		draw_arc(c, r, sa - 0.22, sa + 0.22, 12, col, 7.0 if h["hit"] else 4.0)


## The vehicle's gun: a crosshair in the middle (where he looks), a ring where the barrel points now,
## the laser range and what the sight is on.
func _draw_gun_sight(ride: VehicleRide) -> void:
	var c := size * 0.5
	var laid := ride.laid()
	var col := Color(0.35, 1.0, 0.45, 0.95) if laid else Color(1.0, 0.85, 0.3, 0.9)
	if ride.in_sight():
		_draw_eyepiece(size.y * 0.47)
		var r := size.y * 0.47
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(c + d * size.y * 0.02, c + d * size.y * 0.09, col, 2.0)
			draw_line(c + d * size.y * 0.3, c + d * r, Color(0, 0, 0, 0.85), 3.0)
	else:
		for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]:
			draw_line(c + d * 7.0, c + d * 16.0, col, 2.0)
	var cam := get_viewport().get_camera_3d()
	if cam and not laid:
		var at := ride.bore_point()
		if not cam.is_position_behind(at):
			var p := cam.unproject_position(at)
			if not ride.in_sight() or p.distance_to(c) < size.y * 0.44:
				draw_arc(p, 11.0, 0, TAU, 24, col, 2.0)
	var says := "%d M" % int(ride.range_m) if ride.range_m > 0.0 else "---- M"
	if ride.aim_vehicle and not ride.aim_vehicle.destroyed:
		var ours: bool = ride.aim_vehicle.team == SoldierBrain.FRIENDLY and not ride.aim_vehicle.drill
		says += "   " + ("OURS: " if ours else "") + ride.aim_vehicle.display_name()
	_centered(c + Vector2(0, size.y * 0.15), says, 16, col)
