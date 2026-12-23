class_name A10Touch
extends MenuCanvas
## Fingers in the A-10's cockpit. Drag on an empty place to look round, pinch to lean closer.
## Tap a switch to move it, tap or drag a knob, hold a button. What you touched, its setting and
## what it is doing are written along the top. A card at the bottom leads through the cold start.

const DRAG := 16.0                        # px a finger moves before it is a drag
const HOLD := 0.13                        # seconds before a resting finger presses a button
const REACH := 40.0                       # px round a small control that still count as touching it

var scene: A10Scene
var link := true                          # both throttles together
var names := false                        # touching only tells the name
var show_stick := true
var picked := ""                          # the control last touched
var card := true
var _fingers := {}                        # finger -> what it is doing
var _picked_t := 0.0
var _note := ""
var _note_t := 0.0
var _point_t := 0.0                       # the ring that points at a control from the checklist
var _pinch := 0.0
var _releases: Array = []                 # [seconds to go, control]: short taps on spring switches
var _eject_t := 0.0


func _ready() -> void:
	super()
	dim_background = 0.0


func say(t: String) -> void:
	_note = t
	_note_t = 5.0


# --- buttons on the glass ------------------------------------------------------------------------------
func _layout() -> void:
	var m := maxf(size.x * 0.03, 40.0)
	var h := 56.0
	buttons.append(["back", "BACK", Rect2(m, 22, 110, h), false])
	if scene.out:
		var y0 := 100.0
		for v: Array in [["all", "WHOLE"], ["nose", "NOSE"], ["gear", "GEAR"], ["load", "WEAPONS"], ["engine", "ENGINE"], ["tail", "TAIL"]]:
			buttons.append(["out_" + v[0], v[1], Rect2(m, y0, 130, 52), false])
			y0 += 62.0
		buttons.append(["outside", "COCKPIT", Rect2(size.x - m - 144.0, 22, 144, h), true])
		buttons.append(["night", "NIGHT", Rect2(size.x - m - 144.0, 88, 144, 52), scene.ramp.night])
		return
	var y := 100.0
	for v: Array in [["front", "FRONT"], ["left", "LEFT"], ["right", "RIGHT"], ["middle", "CENTRE"]]:
		buttons.append(["see_" + v[0], v[1], Rect2(m, y, 110, 52), false])
		y += 62.0
	var x := size.x - m - 124.0
	y = 22.0
	for v: Array in [["names", "NAMES", names], ["night", "NIGHT", scene.ramp.night], ["outside", "OUTSIDE", false], ["link", "THR LINK", link], ["stick", "STICK", show_stick], ["reset", "RESET", false]]:
		buttons.append([v[0], v[1], Rect2(x, y, 124, 52), v[2]])
		y += 62.0
	var c := _card_rect()
	if not card:
		buttons.append(["card", "COLD START", Rect2(size.x * 0.5 - 95.0, size.y - 70.0, 190, 54), false])
	else:
		if not scene.steps.over():
			buttons.append(["show", "SHOW ME", Rect2(c.end.x - 380.0, c.position.y + 12.0, 130, 52), true])
			buttons.append(["do", "DO IT", Rect2(c.end.x - 240.0, c.position.y + 12.0, 90, 52), false])
			buttons.append(["auto", "ALL", Rect2(c.end.x - 140.0, c.position.y + 12.0, 70, 52), false])
		buttons.append(["card", "X", Rect2(c.end.x - 60.0, c.position.y + 12.0, 48, 52), false])


func _card_rect() -> Rect2:
	var w := minf(size.x - 360.0, 1060.0)
	return Rect2((size.x - w) * 0.5, size.y - 90.0, w, 76.0)


func _on_pressed(id: String) -> void:
	Haptics.buzz(12, 0.3)
	match id:
		"back": scene.leave()
		"outside":
			scene.go_outside(not scene.out)
			_fingers.clear()
			_picked_t = 0.0
		"out_all": _walk(Vector3(35, 12, 21), Vector3(0, -0.2, 4.6))
		"out_nose": _walk(Vector3(48, 8, 7.0), Vector3(0, 0.1, -0.2))
		"out_gear": _walk(Vector3(60, -3, 5.0), Vector3(-2.6, -1.3, 5.6))
		"out_load": _walk(Vector3(28, 2, 8.0), Vector3(-3.6, -0.8, 5.0))
		"out_engine": _walk(Vector3(32, 10, 6.5), Vector3(-1.4, 0.8, 8.2))
		"out_tail": _walk(Vector3(140, 12, 11.0), Vector3(0, 0.6, 11.5))
		"see_front": _go(0, -24, 58)
		"see_left": _go(48, -50, 58)
		"see_right": _go(-48, -50, 58)
		"see_middle": _go(0, -48, 40)
		"names": names = not names; say("NAMES: touching only tells what a control is" if names else "Touching works the controls again")
		"night": scene.ramp.set_night(not scene.ramp.night)
		"link": link = not link
		"stick":
			show_stick = not show_stick
			scene.pit.stick_shown = show_stick
		"reset": scene.reset(); say("Cold and dark")
		"card": card = not card
		"show":
			scene.show_control(scene.steps.control())
			picked = scene.steps.control()
			_picked_t = 6.0
			_point_t = 6.0
		"do": _do_step()
		"auto":
			scene.s.warm_start()
			scene.steps.at = A10Checklist.count()
			say("Everything is started for you")


## From outside: where to stand, and what to look at.
func _walk(orbit: Vector3, aim: Vector3) -> void:
	orbit.x += roundf((scene.orbit.x - orbit.x) / 360.0) * 360.0      # the short way round
	scene.orbit = orbit
	scene.aim = aim


func _go(yaw: float, pitch: float, fov: float) -> void:
	scene.look = Vector2(yaw, pitch)
	scene.fov = fov


## The checklist's DO IT: works the control for the player, the same way a finger would.
func _do_step() -> void:
	var st: Array = A10Checklist.STEPS[scene.steps.at]
	var it: Dictionary = _item(st[1])
	picked = st[1]
	_picked_t = 5.0
	_point_t = 3.0
	if _springy(it, int(st[2])) or it["kind"] == "button":
		_work(it, st[2])
		_releases.append([2.4 if st[1] == "to_trim" else 0.8, it["id"]])
		if st[1] == "to_trim": _releases[-1][0] = 5.0
	else:
		_work(it, st[2])


# --- fingers ---------------------------------------------------------------------------------------------
func _input(event: InputEvent) -> void:
	var t := event as InputEventScreenTouch
	var d := event as InputEventScreenDrag
	if t and t.pressed:
		for b in buttons:
			if (b[2] as Rect2).has_point(t.position):
				super(event)
				return
		_press(t.index, t.position)
		get_viewport().set_input_as_handled()
	elif t and _fingers.has(t.index):
		_release(t.index, t.position)
		get_viewport().set_input_as_handled()
	elif d and _fingers.has(d.index):
		_drag(d.index, d.position, d.relative)
		get_viewport().set_input_as_handled()
	elif t:
		super(event)


func _item(id: String) -> Dictionary:
	return scene.pit.items[scene.pit.index[id]]


## The control under a finger: the nearest one that faces you, small ones before big ones.
func find(at: Vector2) -> String:
	var cam := scene.cam
	var best := ""
	var score := 1.0e9
	var px := size.y / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))      # px for one metre at one metre
	for it: Dictionary in scene.pit.items:
		if not it.has("reach") or it["kind"] in ["lamp", "needle", "drum", "flag", "canopy"]:
			continue
		var id: String = it["id"]
		if not show_stick and (id == "stick" or it.get("on", "") == "stick"):
			continue
		var p := scene.pit.grab_point(it)
		if cam.is_position_behind(p):
			continue
		var away := p - cam.position
		if it.get("on", "") == "" and it["kind"] not in ["throttle", "pull", "stick", "lever", "pedal"] and away.dot(it["n"]) > 0.0:
			continue
		var r: float = float(it["reach"]) * px / away.length()
		var dist := at.distance_to(cam.unproject_position(p))
		if dist > maxf(r * 1.1, REACH):
			continue
		var x := maxf(0.0, dist - r * 0.6) + r * 0.25 + (6.0 if it["kind"] == "screen" else 0.0)
		if it.has("on"): x -= 20.0                 # on the stick and throttles: in front of the panels
		if id == "jett_sel" and (r < 12.0 or dist > r): continue # it sits in the middle of a knob: lean closer for it
		if x < score:
			score = x
			best = id
	return best


func _press(finger: int, at: Vector2) -> void:
	var id := find(at) if not scene.out else ""
	if id == "" or names:
		if id != "": _pick(id)
		_fingers[finger] = {"look": true, "at": at}
		_pinch = 0.0
		return
	var it := _item(id)
	var from: float = scene.s.sw.get(id, 0.0)
	_fingers[finger] = {"id": id, "at": at, "from": from, "t": 0.0, "moved": false, "held": false}
	_pick(id)
	if it["kind"] == "stick": _fingers[finger]["held"] = true


func _pick(id: String) -> void:
	picked = id
	_picked_t = 6.0


func _drag(finger: int, at: Vector2, by: Vector2) -> void:
	var f: Dictionary = _fingers[finger]
	if f.has("look"):
		_look_by(finger, at, by)
		return
	if not f["moved"] and at.distance_to(f["at"]) < DRAG:
		return
	var it := _item(f["id"])
	var s := scene.s
	var gone: Vector2 = at - f["at"]
	_picked_t = 6.0
	if not f["moved"]:
		f["moved"] = true
		if not (it["kind"] in ["knob", "rotary", "throttle", "wheel", "stick"] or f["held"]):
			_fingers[finger] = {"look": true, "at": at}         # it was a look, not a tap
			return
	match it["kind"]:
		"knob":
			var x: float = f["from"] + (gone.x - gone.y) / 340.0
			_work(it, fposmod(x, 1.0) if it["id"].begins_with("hsi_") else clampf(x, 0.0, 1.0))
		"rotary":
			_work(it, clampf(roundf(f["from"] + (gone.x - gone.y) / 46.0), 0.0, it["pos"].size() - 1))
		"wheel":
			_work(it, fposmod(roundf(f["from"] - gone.y / 34.0), _digits(it)))
		"throttle":
			if s.sw[it["id"]] < -0.001:
				say("Tap the throttle to bring it out of OFF")
				return
			var x := clampf(maxf(f["from"], 0.0) - gone.y / 300.0, 0.0, 1.0)
			for id: String in (["thr_l", "thr_r"] if link else [it["id"]]):
				if s.sw[id] >= -0.001: _work(_item(id), x)
		"stick":
			scene.pit.stick = Vector2(clampf(gone.x / 170.0, -1, 1), clampf(gone.y / 170.0, -1, 1))


func _look_by(finger: int, at: Vector2, by: Vector2) -> void:
	_fingers[finger]["at"] = at
	var others: Array = _fingers.values().filter(func(f: Dictionary) -> bool: return f.has("look"))
	if others.size() >= 2:
		var gap: float = (others[0]["at"] as Vector2).distance_to(others[1]["at"])
		if _pinch > 10.0:
			if scene.out: scene.orbit.z *= _pinch / maxf(gap, 10.0)
			else: scene.fov *= _pinch / maxf(gap, 10.0)
		_pinch = gap
		by *= 0.5
	if scene.out:
		scene.orbit += Vector3(-by.x, by.y, 0) * (150.0 / size.y)
		return
	var k := scene.cam.fov / size.y
	scene.look += Vector2(by.x * k, by.y * k)


func _release(finger: int, at: Vector2) -> void:
	var f: Dictionary = _fingers[finger]
	_fingers.erase(finger)
	_pinch = 0.0
	if f.has("look"):
		return
	var it := _item(f["id"])
	if it["kind"] == "stick":
		scene.pit.stick = Vector2.ZERO
	elif f["held"]:
		_let_go(it)
	elif not f["moved"]:
		_tap(it, at)


func _process(dt: float) -> void:
	super(dt)
	_picked_t = maxf(0.0, _picked_t - dt)
	_note_t = maxf(0.0, _note_t - dt)
	_point_t = maxf(0.0, _point_t - dt)
	_eject_t = maxf(0.0, _eject_t - dt)
	for k in _fingers:
		var f: Dictionary = _fingers[k]
		if f.has("look") or f["held"] or f["moved"]:
			continue
		f["t"] += dt
		if f["t"] > HOLD:
			var it := _item(f["id"])
			var goal := _goal(it, f["at"])
			if it["kind"] in ["button", "pedal", "hat"] or _springy(it, int(goal)):
				f["held"] = true
				_work(it, goal)
	for k in range(_releases.size() - 1, -1, -1):
		_releases[k][0] -= dt
		if _releases[k][0] <= 0.0:
			_let_go(_item(_releases[k][1]))
			_releases.remove_at(k)


## Transponder codes only have the digits 0 to 7.
static func _digits(it: Dictionary) -> float:
	return 8.0 if it["id"].begins_with("iff_") else 10.0


## Does this control spring back from that setting?
static func _springy(it: Dictionary, goal: int) -> bool:
	if it["kind"] in ["button", "pedal", "hat"] or it["id"] in ["pickle", "trim_hat", "trigger", "nws", "mic", "dispense"]:
		return true
	return it.has("spring") and it["spring"] != null and goal != 1 and it["spring"].has(float(goal))


func _let_go(it: Dictionary) -> void:
	var home: float = 1.0 if it.has("spring") and it["spring"] != null else 0.0
	if scene.s.sw.get(it["id"], home) != home:
		scene.s.sw[it["id"]] = home
		scene.sound.play("click")
	_pedals()


## Where a touch at `at` would put this control.
func _goal(it: Dictionary, at: Vector2) -> float:
	var now: float = scene.s.sw.get(it["id"], 0.0)
	var c := scene.cam.unproject_position(scene.pit.grab_point(it))
	var base: Vector3 = it["p"]
	var up := (scene.cam.unproject_position(base + it["up"] * 0.02) - scene.cam.unproject_position(base)).normalized()
	var rt := (scene.cam.unproject_position(base + it["rt"] * 0.02) - scene.cam.unproject_position(base)).normalized()
	var off := at - c
	match it["kind"]:
		"button", "pedal":
			return 1.0
		"hat":
			return _hat(off, up, rt)
		"wheel":
			return fposmod(now + (1.0 if off.dot(up) >= 0.0 else -1.0), _digits(it))
		"rotary":
			return clampf(now + (1.0 if off.dot(rt) >= 0.0 else -1.0), 0.0, it["pos"].size() - 1)
		"knob":
			return clampf(now + (0.1 if off.dot(rt) >= 0.0 else -0.1), 0.0, 1.0)
		"throttle":
			return 0.0 if now < -0.001 else (-0.2 if now < 0.02 else now)
		"breaker", "pull", "knob_pull":
			return 1.0 - roundf(now)
	if it["id"] == "trim_hat":
		return _hat(off, up, rt)
	var n: int = it.get("pos", [0, 1]).size()
	if n == 2:
		return 1.0 - roundf(now)
	var first := off.dot(-rt) if it.get("ax", "x") == "y" else off.dot(up)      # towards the first setting
	return clampf(roundf(now) + (-1.0 if first >= 0.0 else 1.0), 0.0, n - 1)


static func _hat(off: Vector2, up: Vector2, rt: Vector2) -> float:
	var a := off.dot(up)
	var b := off.dot(rt)
	if absf(a) > absf(b): return 1.0 if a > 0.0 else 3.0
	return 2.0 if b > 0.0 else 4.0


func _tap(it: Dictionary, at: Vector2) -> void:
	if it["kind"] == "screen":
		return
	var goal := _goal(it, at)
	if it["id"].begins_with("eject") or it["id"] == "canopy_jett":
		if (it["id"] == "canopy_jett" or scene.s.at("seat_arm") == 0) and _eject_t <= 0.0:
			_eject_t = 3.0
			say("PULL AGAIN TO " + ("BLOW THE CANOPY OFF" if it["id"] == "canopy_jett" else "EJECT"))
			return
		scene.s.press(it["id"])
		return
	if it["kind"] == "throttle" and goal == scene.s.sw[it["id"]]:
		say("Slide the throttle back to IDLE, then tap it for OFF")
		return
	_work(it, goal)
	if _springy(it, int(goal)):
		_releases.append([0.18, it["id"]])


func _work(it: Dictionary, x: float) -> void:
	var s := scene.s
	var id: String = it["id"]
	var was: float = s.sw.get(id, 0.0)
	if is_equal_approx(was, x):
		return
	s.sw[id] = x
	scene.steps.used(id)
	if (it["kind"] == "button" or id in ["pickle", "nws", "mic", "dispense"]) and x == 1.0:
		s.press(id)
	if it["kind"] in ["knob", "throttle"]:
		if floorf(was * 20.0) != floorf(x * 20.0): Haptics.buzz(8, 0.15)
	else:
		Haptics.buzz(16, 0.45)
		scene.sound.play("click")
	_pedals()


func _pedals() -> void:
	scene.pit.pedals = scene.s.sw.get("pedal_r", 0.0) - scene.s.sw.get("pedal_l", 0.0)


# --- drawing -----------------------------------------------------------------------------------------------
func _paint() -> void:
	var cx := size.x * 0.5
	if not scene.out and _picked_t > 0.0 and picked != "":
		var it := _item(picked)
		var state := A10Effects.place(it, scene.s.sw.get(picked, 0.0))
		var title: String = it["name"]
		var note := A10Effects.note(scene.s, picked)
		var fs := fit_size(title + "   " + state, 32, size.x - 420.0)
		var w := font.get_string_size(title + "   " + state, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		var w2 := font.get_string_size(note, HORIZONTAL_ALIGNMENT_LEFT, -1, 24).x
		var bw := maxf(w, w2) + 48.0
		box(self, Rect2(cx - bw * 0.5, 14, bw, 84.0 if note != "" else 54.0), Color(0.04, 0.05, 0.05, 0.82), Color(1, 1, 1, 0.18), 2, 12)
		text(Vector2(cx - w * 0.5, 52), title, fs)
		text(Vector2(cx - w * 0.5 + font.get_string_size(title + "   ", HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 52), state, fs, AMBER)
		if note != "": text(Vector2(cx - w2 * 0.5, 84), note, 24, DIM)
		var p := scene.pit.grab_point(it)
		if not scene.cam.is_position_behind(p):
			var px := size.y / (2.0 * tan(deg_to_rad(scene.cam.fov) * 0.5))
			var r := maxf(float(it.get("reach", 0.01)) * px / p.distance_to(scene.cam.position) * 1.15, 16.0)
			if _point_t > 0.0: r *= 1.35 + 0.25 * sin(_point_t * 9.0)
			draw_arc(scene.cam.unproject_position(p), r, 0, TAU, 40, Color(AMBER, 0.9 if _point_t > 0.0 else 0.55), 4.0 if _point_t > 0.0 else 2.5, true)
	if _note_t > 0.0:
		var a := minf(1.0, _note_t)
		var fs := fit_size(_note, 27, size.x - 420.0)
		text_centered(cx, 134.0, _note, fs, Color(1, 1, 1, a), 7)
	if card and not scene.out:
		var c := _card_rect()
		box(self, c, Color(0.04, 0.05, 0.05, 0.86), Color(1, 1, 1, 0.18), 2, 14)
		var room := c.size.x - (420.0 if not scene.steps.over() else 100.0)
		var head := "COLD START   %d / %d" % [mini(scene.steps.at + 1, A10Checklist.count()), A10Checklist.count()]
		text(c.position + Vector2(24, 28), head, 19, AMBER)
		var line := scene.steps.words(scene.s)
		text(c.position + Vector2(24, 60), line, fit_size(line, 29, room))
