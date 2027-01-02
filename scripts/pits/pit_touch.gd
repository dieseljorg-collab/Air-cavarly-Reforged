class_name PitTouch
extends Control
## Fingers in the full cockpit, while flying. TouchControls passes on what its own buttons, levers
## and sticks did not take: a tap on a switch moves it, a drag on a knob turns it, a resting finger
## holds a button in; a drag that starts anywhere else, or on a switch, looks round; two fingers
## zoom. What you touched and its setting are written at the top. A card leads through the cold start.

const DRAG := 16.0                        # px a finger moves before it is a drag
const HOLD := 0.13                        # seconds before a resting finger presses a button
const REACH := 34.0                       # px round a small control that still count as touching it
const AMBER := Color(1.0, 0.8, 0.3)
## Where the head goes: yaw, pitch (degrees), field of view, lean (m, aircraft frame), and the panels
## that only this view sees past the crew.
const VIEWS := {
	"uh60": {"FRONT": [0, -6, 85, Vector3.ZERO], "PANEL": [14, -33, 50, Vector3(-0.36, -0.06, 0.06)],
		"CONSOLE": [16, -62, 62, Vector3(-0.36, 0.0, 0.12)], "OVERHEAD": [6, 67, 54, Vector3(-0.50, -0.20, 0.22)]},
	"uh1b": {"FRONT": [0, -8, 80, Vector3.ZERO], "PANEL": [20, -42, 56, Vector3(-0.22, -0.12, 0.0)],
		"PEDESTAL": [16, -66, 62, Vector3(-0.42, 0.0, 0.10)], "OVERHEAD": [10, 62, 66, Vector3(-0.48, -0.26, 0.20)]},
	"uh1y": {"FRONT": [0, -10, 80, Vector3.ZERO], "PANEL": [22, -37, 62, Vector3(-0.22, -0.14, 0.02)],
		"CONSOLE": [16, -66, 62, Vector3(-0.42, -0.06, 0.06)], "OVERHEAD": [4, 66, 62, Vector3(-0.48, -0.34, 0.16)]},
	"ch47": {"FRONT": [0, -8, 80, Vector3.ZERO], "PANEL": [22, -36, 58, Vector3(-0.28, -0.18, -0.02)],
		"CONSOLE": [16, -66, 62, Vector3(-0.46, -0.06, 0.02)], "OVERHEAD": [0, 72, 66, Vector3(-0.54, -0.16, 0.26)]},
	"ch53": {"FRONT": [0, -8, 80, Vector3.ZERO], "PANEL": [22, -30, 60, Vector3(-0.30, -0.14, 0.0)],
		"CONSOLE": [10, -68, 62, Vector3(-0.50, -0.06, 0.06)], "OVERHEAD": [0, 84, 54, Vector3(-0.50, -0.30, 0.16)]},
	"c130": {"FRONT": [0, -8, 80, Vector3.ZERO], "PANEL": [-20, -32, 62, Vector3(0.34, -0.12, 0.0)],
		"QUADRANT": [-14, -66, 54, Vector3(0.44, -0.04, 0.10)], "RADIOS": [0, -84, 56, Vector3(0.62, 0.0, 0.50)],
		"OVERHEAD": [0, 67, 62, Vector3(0.62, -0.22, 0.08)]},
	"bo105": {"FRONT": [0, -10, 80, Vector3.ZERO], "PANEL": [24, -20, 66, Vector3(-0.26, -0.14, -0.04)],
		"CONSOLE": [16, -66, 62, Vector3(-0.38, -0.14, -0.10)], "OVERHEAD": [2, 84, 72, Vector3(-0.41, -0.26, 0.14)]},
	"ah64": {"FRONT": [0, -12, 80, Vector3.ZERO], "PANEL": [0, -34, 58, Vector3(0.0, -0.10, -0.10)],
		"CONSOLE": [28, -66, 62, Vector3(-0.22, -0.08, -0.12)], "RIGHT": [-30, -62, 62, Vector3(0.22, -0.10, -0.04)],
		"PEDESTAL": [-6, -52, 62, Vector3(0.02, -0.14, -0.22)], "BREAKERS": [90, 28, 66, Vector3(0.12, 0.02, -0.18)]},
	"mi8": {"FRONT": [0, -10, 84, Vector3.ZERO], "PANEL": [0, -26, 50, Vector3(0.0, 0.0, -0.08)],
		"PEDESTAL": [-22, -48, 56, Vector3(0.30, -0.02, 0.0)], "ROOF": [-4, 66, 76, Vector3(0.46, -0.18, 0.34)],
		"LEFT": [78, 22, 62, Vector3(0.24, 0.0, 0.10)], "RIGHT": [-84, 4, 62, Vector3(0.60, 0.20, 0.36), ["ac"]],
		"FLARES": [-68, -44, 56, Vector3(0.95, -0.10, -0.45), ["aso", "r828", "yadro"]]},
	"f16": {"FRONT": [0, -10, 74, Vector3.ZERO], "HUD": [0, -4, 32, Vector3.ZERO], "PANEL": [0, -33, 50, Vector3(0, -0.04, -0.08)],
		"LEFT": [40, -58, 60, Vector3(0.06, 0.02, 0.0)], "RIGHT": [-40, -58, 60, Vector3(-0.06, 0.02, 0.0)]},
	"f15": {"FRONT": [0, -12, 74, Vector3.ZERO], "HUD": [0, -4, 32, Vector3.ZERO], "PANEL": [0, -37, 52, Vector3(0, -0.06, -0.10)],
		"LEFT": [40, -60, 60, Vector3(0.02, 0.0, 0.0)], "RIGHT": [-40, -60, 60, Vector3(-0.02, 0.0, 0.0)]},
	"mig29": {"FRONT": [0, -14, 74, Vector3.ZERO], "HUD": [0, -5, 32, Vector3.ZERO], "PANEL": [0, -38, 56, Vector3(0, -0.06, -0.08)],
		"LEFT": [52, -48, 66, Vector3(0.04, 0.0, 0.0)], "RIGHT": [-52, -48, 66, Vector3(-0.04, 0.0, 0.0)]},
	"tornado": {"FRONT": [0, -14, 74, Vector3.ZERO], "HUD": [0, -5, 32, Vector3.ZERO], "PANEL": [0, -36, 52, Vector3(0, -0.06, -0.10)],
		"LEFT": [44, -56, 64, Vector3(0.04, 0.0, 0.0)], "RIGHT": [-44, -56, 64, Vector3(-0.04, 0.0, 0.0)]},
	"su24": {"FRONT": [-8, -16, 78, Vector3.ZERO], "HUD": [0, -5, 32, Vector3.ZERO], "PANEL": [0, -36, 56, Vector3(0, -0.06, -0.10)],
		"LEFT": [46, -56, 66, Vector3(0.04, 0.0, 0.0)], "CENTRE": [-26, -44, 56, Vector3(0.12, -0.04, -0.06)],
		"NAV": [0, -30, 62, Vector3(0.66, -0.06, -0.06)], "RIGHT": [-44, -56, 66, Vector3(0.60, 0.0, 0.0)]},
	"rf4": {"FRONT": [0, -18, 74, Vector3.ZERO], "PANEL": [0, -38, 56, Vector3(0, -0.04, -0.12)],
		"LEFT": [44, -56, 66, Vector3(0.04, 0.0, 0.0)], "RIGHT": [-44, -56, 66, Vector3(-0.04, 0.0, 0.0)]},
	"su17": {"FRONT": [0, -14, 74, Vector3.ZERO], "HUD": [0, -5, 32, Vector3.ZERO], "PANEL": [0, -38, 56, Vector3(0, -0.06, -0.08)],
		"LEFT": [52, -48, 66, Vector3(0.04, 0.0, 0.0)], "RIGHT": [-52, -48, 66, Vector3(-0.04, 0.0, 0.0)]},
	"f104": {"FRONT": [0, -14, 74, Vector3.ZERO], "HUD": [0, -5, 32, Vector3.ZERO], "PANEL": [0, -32, 56, Vector3(0, -0.06, -0.10)],
		"LEFT": [44, -56, 66, Vector3(0.04, 0.0, 0.0)], "RIGHT": [-44, -56, 66, Vector3(-0.04, 0.0, 0.0)]},
	"mig21": {"FRONT": [0, -14, 74, Vector3.ZERO], "HUD": [0, -5, 32, Vector3.ZERO], "PANEL": [0, -38, 56, Vector3(0, -0.06, -0.08)],
		"LEFT": [52, -48, 66, Vector3(0.04, 0.0, 0.0)], "RIGHT": [-52, -48, 66, Vector3(-0.04, 0.0, 0.0)]},
	"mig23": {"FRONT": [0, -14, 74, Vector3.ZERO], "HUD": [0, -5, 32, Vector3.ZERO], "PANEL": [0, -38, 56, Vector3(0, -0.06, -0.08)],
		"LEFT": [52, -48, 66, Vector3(0.04, 0.0, 0.0)], "RIGHT": [-52, -48, 66, Vector3(-0.04, 0.0, 0.0)]},
	"a10": {"FRONT": [0, -7, 78, Vector3.ZERO], "HUD": [0, -4, 32, Vector3.ZERO], "PANEL": [0, -35, 58, Vector3.ZERO],
		"LEFT": [48, -50, 62, Vector3.ZERO], "RIGHT": [-48, -50, 62, Vector3.ZERO]},
}

var full: FullPit
var picked := ""
var card := false
var look_open := false                    # LOOK shows the places to look at, and the start-up card
var _fingers := {}
var _picked_t := 0.0
var _note := ""
var _note_t := 0.0
var _point_t := 0.0                       # the ring that points at a control from the checklist
var _releases: Array = []                 # [seconds to go, control]: short taps on spring switches
var _buttons: Array = []                  # [id, words, Rect2, lit]
var _font: Font
var _t := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var both := FontVariation.new()               # the Mi-8's names give the Russian word too
	both.base_font = MenuCanvas.ui_font()
	both.fallbacks = [ThemeDB.fallback_font]
	_font = both
	visible = false


func say(s: String) -> void:
	_note = s
	_note_t = 5.0


func on_shown(on: bool) -> void:
	visible = on
	look_open = false
	if not on:
		release_all()
	elif not card and not full.heli.fm.engine_on and full.sys and not full.sys.dc and full.heli.fm.on_ground:
		card = true


# --- buttons on the glass ------------------------------------------------------------------------------
func _free() -> bool:
	var c := full.controls
	return visible and full.pit != null and not c.menu_open and not c.calib_open and c.crash_dialog.is_empty()


func _lay_out() -> void:
	_buttons.clear()
	if not _free():
		return
	var h := 46.0
	var craft := full.controls.craft
	if look_open:                                  # a row at the bottom, over the flight readings, while you choose
		var x: float = size.x * 0.5 - 58.0 * (VIEWS[full.id].size() + 1) + 3.0
		var y := size.y - 82.0
		for v: String in VIEWS[full.id]:
			_buttons.append(["see_" + v, v, Rect2(x, y, 110, h), false])
			x += 116.0
		_buttons.append(["card", "START-UP", Rect2(x, y, 110, h), card])
	elif fire_control() != "":                      # where FIRE EXT is now: the head turns to the handle, then to the bottle
		_buttons.append(["fire", "FIRE", HudLayout.place(craft, "look", size), true])
	elif not HudLayout.hidden(craft, "look"):
		_buttons.append(["look", "LOOK", HudLayout.place(craft, "look", size), false])
	if card:
		var c := card_rect()
		if not full.steps.over():
			_buttons.append(["show", "SHOW ME", Rect2(c.end.x - 324.0, c.position.y + 8.0, 116, 44), true])
			_buttons.append(["do", "DO IT", Rect2(c.end.x - 202.0, c.position.y + 8.0, 82, 44), false])
			_buttons.append(["auto", "ALL", Rect2(c.end.x - 114.0, c.position.y + 8.0, 60, 44), false])
		_buttons.append(["card", "X", Rect2(c.end.x - 48.0, c.position.y + 8.0, 40, 44), false])


## What to work next while an engine burns: its handle, then the bottle. "" = nothing burns, or the MENU has FIRE EXT.
func fire_control() -> String:
	var z := full.heli.damage.burning() if full.heli.damage and full.controls.in_pit.has("fire_ext") else null
	if z == null or full.heli.damage.bottles_left <= 0:
		return ""
	for e in full.sys.share.size():
		var handle := full.sys.fire_handle(e)
		if full.heli.damage.zone(FullPit.ENGINES[e]) == z and full.sys.items.has(handle) and full.sys.at(handle) == 0:
			return handle
	var first := full.sys.fire_first()
	return first if first != "" else String(full.controls.in_pit["fire_ext"])


func card_rect() -> Rect2:
	var x := 590.0                                  # between the squad's lines and the buttons
	if full.heli.def.sight_gun != "":              # a gunship has one button more up there: the card goes under them
		return Rect2(x, 80.0, 500.0, 96.0)
	return Rect2(x, 10.0, clampf(size.x - 526.0 - x, 480.0, 640.0), 96.0)


func _press_button(id: String) -> void:
	Haptics.buzz(12, 0.3)
	look_open = id == "look"
	if id.begins_with("see_"):
		var v: Array = VIEWS[full.id][id.substr(4)]
		full.cam.look_to(deg_to_rad(v[0]), deg_to_rad(v[1]), v[2], v[3])
		return
	match id:
		"card": card = not card
		"fire": show_control(fire_control())
		"show": show_control(full.steps.control())
		"do": _do_step()
		"auto":
			full.sys.quick_start(full.heli.fm.rpm)
			full.steps.finish()
			say("Everything is started for you")


## Turn the head to a control, lean towards it and put a ring round it.
func show_control(id: String) -> void:
	var it := full.pit.item(id)
	if it.is_empty():
		return
	picked = id
	_picked_t = 7.0
	_point_t = 7.0
	var eye := full.cam.cockpit_eye
	var p: Vector3 = full.pit.grab_point(it)
	var lean := Vector3.ZERO
	var fov := 40.0
	for v: Array in VIEWS[full.id].values():       # from the seat position that sees it best
		var from: Vector3 = eye + v[3]
		if (from - p).normalized().dot(it["n"]) > (eye + lean - p).normalized().dot(it["n"]) + 0.02:
			lean = v[3]
	for v: Array in VIEWS[full.id].values():
		if v.size() > 4 and it.get("panel", "") in v[4]: lean = v[3]
	var d := p - (eye + lean)
	full.cam.look_to(atan2(-d.x, -d.z), asin(clampf(d.y / d.length(), -1.0, 1.0)), fov, lean)


func _do_step() -> void:
	if full.steps.over():
		return
	var st: Array = full.steps.list[full.steps.at]
	var it := full.pit.item(st[1])
	picked = st[1]
	_picked_t = 5.0
	_point_t = 3.0
	_work(it, st[2])
	if _springy(it, int(st[2])) or it["kind"] in ["button", "spot"] and not it.get("latch", false):
		_releases.append([0.8, it["id"]])


# --- fingers ---------------------------------------------------------------------------------------------
## True when this touch is the cockpit's.
func touch_down(finger: int, at: Vector2) -> bool:
	if not _free():
		return false
	_lay_out()
	for b: Array in _buttons:
		if (b[2] as Rect2).grow(4.0).has_point(at):
			_press_button(b[0])
			_fingers[finger] = {"id": "", "t": 0.0, "moved": true, "held": false}
			return true
	look_open = false
	if card and card_rect().has_point(at):
		return true
	if not full.controls._look_touches.is_empty():
		return false                              # the second finger of a pinch
	var id := find(at)
	if id == "":
		return false
	_fingers[finger] = {"id": id, "at": at, "from": full.sys.sw.get(id, 0.0), "t": 0.0, "moved": false, "held": false}
	picked = id
	_picked_t = 6.0
	return true


func touch_move(finger: int, at: Vector2) -> void:
	if not _fingers.has(finger):
		return
	var f: Dictionary = _fingers[finger]
	if f["id"] == "" or (not f["moved"] and at.distance_to(f["at"]) < DRAG):
		return
	var it := full.pit.item(f["id"])
	var gone: Vector2 = at - f["at"]
	_picked_t = 6.0
	if not f["moved"]:
		f["moved"] = true
		if not (it["kind"] in ["knob", "rotary", "wheel", "lever", "throttle"] or f["held"]):
			_fingers.erase(finger)                # it was a look, not a tap
			full.controls.look_with(finger, at)
			return
	match String(it["kind"]):
		"knob":
			var x: float = f["from"] + (gone.x - gone.y) / 340.0
			_work(it, fposmod(x, 1.0) if _endless(it) else clampf(x, 0.0, 1.0))
		"rotary":
			_work(it, clampf(roundf(f["from"] + (gone.x - gone.y) / 46.0), 0.0, it["pos"].size() - 1))
		"wheel":
			_work(it, fposmod(roundf(f["from"] - gone.y / 34.0), _digits(it)))
		"throttle":
			if f["from"] < -0.001:
				say("Tap the throttle to bring it out of OFF")
			else:
				_work(it, clampf(f["from"] - gone.y / 300.0, 0.0, 1.0))
		"lever":
			var along := _screen_dir(it, it["up"])
			if it.get("away", false): along = -along      # its first setting is the one away from you
			_work(it, clampf(roundf(f["from"] - gone.dot(along) / 60.0), 0.0, it["pos"].size() - 1))


func touch_up(finger: int) -> void:
	if not _fingers.has(finger):
		return
	var f: Dictionary = _fingers[finger]
	_fingers.erase(finger)
	if f["id"] == "":
		return
	var it := full.pit.item(f["id"])
	if f["held"]:
		_let_go(it)
	elif not f["moved"]:
		var goal := _goal(it, f["at"])
		_work(it, goal)
		if _springy(it, int(goal)) or (it["kind"] in ["button", "spot"] and not it.get("latch", false)):
			_releases.append([0.18, it["id"]])
		var now := full.sys.note(it["id"])
		if now != "": say(now)


func release_all() -> void:
	for k: int in _fingers.keys():
		var f: Dictionary = _fingers[k]
		if f["held"] and full.pit: _let_go(full.pit.item(f["id"]))
	_fingers.clear()


## The control under a finger: the nearest one that faces you, small ones before big ones.
func find(at: Vector2) -> String:
	var cam := full.cam
	var pit := full.pit
	var from := pit.global_transform.affine_inverse() * cam.global_position
	var px := size.y / (2.0 * tan(deg_to_rad(cam.fov) * 0.5))      # px for one metre at one metre
	var best := ""
	var score := 1.0e9
	for it: Dictionary in pit.items:
		if not it.has("reach") or not (it.has("pos") or it["kind"] in ["button", "knob", "wheel", "throttle"]):
			continue
		var p := pit.grab_point(it)
		var away := p - from
		var dist_m := away.length()
		if dist_m > 1.6 or (it["kind"] not in ["pull", "lever", "spot", "throttle"] and away.dot(it["n"]) > 0.0):
			continue
		var w := pit.global_transform * p
		if cam.is_position_behind(w):
			continue
		var r: float = float(it["reach"]) * px / dist_m
		var dist := at.distance_to(cam.unproject_position(w))
		if dist > maxf(r * 1.1, REACH) or r < 3.0:        # too far away to mean it: zoom in first
			continue
		var x := maxf(0.0, dist - r * 0.6) + r * 0.25
		if it.has("on"): x -= 12.0                 # a button on a lever: in front of it
		if x < score:
			score = x
			best = it["id"]
	return best


func _screen_dir(it: Dictionary, along: Vector3) -> Vector2:
	var xf := full.pit.global_transform
	var base: Vector3 = it["p"]
	return (full.cam.unproject_position(xf * (base + along * 0.02)) - full.cam.unproject_position(xf * base)).normalized()


static func _digits(it: Dictionary) -> int:
	return int(it.get("size", 10))


static func _endless(it: Dictionary) -> bool:
	return String(it["id"]).ends_with("_set") and not String(it["id"]).ends_with("baro_set")


static func _springy(it: Dictionary, goal: int) -> bool:
	return it.get("spring") != null and it.has("spring") and (it["spring"] as Array).any(func(k: Variant) -> bool: return int(k) == goal)


## Where a touch at `at` would put this control.
func _goal(it: Dictionary, at: Vector2) -> float:
	var now: float = full.sys.sw.get(it["id"], 0.0)
	var off := at - full.cam.unproject_position(full.pit.global_transform * full.pit.grab_point(it))
	var up := _screen_dir(it, it["up"])
	var rt := _screen_dir(it, it["rt"])
	match String(it["kind"]):
		"button":
			return 1.0 - roundf(now) if it.get("latch", false) else 1.0
		"spot":
			return 1.0
		"wheel":
			return fposmod(now + (1.0 if off.dot(up) >= 0.0 else -1.0), _digits(it))
		"rotary":
			return clampf(now + (1.0 if off.dot(rt) >= 0.0 else -1.0), 0.0, it["pos"].size() - 1)
		"knob":
			return clampf(now + (0.1 if off.dot(rt) >= 0.0 else -0.1), 0.0, 1.0)
		"breaker", "pull":
			if it.has("turns"): return minf(roundf(now) + 1.0, 2.0)      # further out every time; it springs back by itself
			return 1.0 - roundf(now)
		"throttle":
			if now < -0.001: return 0.0
			if now < 0.02 and full.heli.fm.on_ground: return -0.2
			say("Slide it back to IDLE on the ground, then tap it for OFF")
			return now
		"hat":
			return A10Touch._hat(off, up, rt)
	var n: int = it.get("pos", [0, 1]).size()
	if n == 2:
		return 1.0 - roundf(now)
	if it["kind"] == "lever":                     # its first setting is the one towards you
		return clampf(roundf(now) + (-1.0 if (off.dot(up) >= 0.0) != bool(it.get("away", false)) else 1.0), 0.0, n - 1)
	var first := off.dot(-rt) if it.get("ax", "x") == "y" else off.dot(up)      # towards the first setting
	return clampf(roundf(now) + (-1.0 if first >= 0.0 else 1.0), 0.0, n - 1)


func _work(it: Dictionary, x: float) -> void:
	var s := full.sys
	var id: String = it["id"]
	var was: float = s.sw.get(id, 0.0)
	if is_equal_approx(was, x):
		return
	s.sw[id] = x
	full.pit.moved(id)
	full.steps.used(id)
	if it.get("look") == "eject" and it["kind"] == "spot":
		if x == 1.0: s.pull_seat(s.at("seat_arm") == 1)
	elif it["kind"] in ["button", "spot"] and (x == 1.0 or it.get("latch", false)):
		s.press(id)
	if it["kind"] in ["knob", "throttle"]:
		if floorf(was * 20.0) != floorf(x * 20.0): Haptics.buzz(8, 0.15)
	else:
		Haptics.buzz(16, 0.45)
		full.play("click")


func _let_go(it: Dictionary) -> void:
	var home := 1.0 if it.get("spring") != null else 0.0
	if it.get("latch", false) or full.sys.sw.get(it["id"], home) == home:
		return
	full.sys.sw[it["id"]] = home
	full.pit.moved(it["id"])
	full.play("click")


func _process(dt: float) -> void:
	if not visible:
		return
	size = get_viewport_rect().size
	_picked_t = maxf(0.0, _picked_t - dt)
	_note_t = maxf(0.0, _note_t - dt)
	_point_t = maxf(0.0, _point_t - dt)
	if full.pit:
		for k: int in _fingers:
			var f: Dictionary = _fingers[k]
			if f["id"] == "" or f["held"] or f["moved"]:
				continue
			f["t"] += dt
			if f["t"] > HOLD:
				var it := full.pit.item(f["id"])
				var goal := _goal(it, f["at"])
				if (it["kind"] in ["button", "spot"] and not it.get("latch", false)) or _springy(it, int(goal)):
					f["held"] = true
					_work(it, goal)
		for k in range(_releases.size() - 1, -1, -1):
			_releases[k][0] -= dt
			if _releases[k][0] <= 0.0:
				_let_go(full.pit.item(_releases[k][1]))
				_releases.remove_at(k)
	_t -= dt
	if _t <= 0.0 or _point_t > 0.0 or not _fingers.is_empty():
		_t = 0.05
		_lay_out()
		queue_redraw()


# --- drawing -----------------------------------------------------------------------------------------------
static func place_name(it: Dictionary, x: float) -> String:
	if it["kind"] == "breaker":
		return "IN" if x > 0.5 else "OUT"
	if it.has("pos"):
		return String(it["pos"][clampi(roundi(x), 0, it["pos"].size() - 1)]).strip_edges().replace("\n", " ")
	if it["kind"] == "throttle":
		return A10Effects.place(it, x)
	if it["kind"] == "knob":
		return "%d°" % roundi(x * 360.0) if _endless(it) else "%d %%" % roundi(x * 100.0)
	if it["kind"] == "wheel":
		return str(int(x))
	return ("ON" if x > 0.5 else "OFF") if it.get("latch", false) else ""


func _words(at: Vector2, s: String, fs: int, col: Color) -> void:
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)


func _wide(s: String, fs: int) -> float:
	return _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x


func _fit(s: String, fs: int, room: float) -> int:
	return maxi(13, mini(fs, int(fs * room / maxf(_wide(s, fs), 1.0))))


func _draw() -> void:
	if not _free():
		return
	for b: Array in _buttons:
		var r: Rect2 = b[2]
		var back := Color(0.35, 0.28, 0.08, 0.8) if b[3] else Color(0.04, 0.05, 0.05, 0.55)
		if b[0] == "fire": back = Color(0.85, 0.12, 0.05, 0.9 if fmod(_t, 0.7) < 0.4 else 0.45)
		MenuCanvas.box(self, r, back, Color(1, 1, 1, 0.25), 2, 10)
		var fs := _fit(b[1], 19, r.size.x - 12.0)
		_words(Vector2(r.get_center().x - _wide(b[1], fs) * 0.5, r.get_center().y + fs * 0.36), b[1], fs, Color.WHITE)
	if card:
		var c := card_rect()
		MenuCanvas.box(self, c, Color(0.04, 0.05, 0.05, 0.80), Color(1, 1, 1, 0.18), 2, 12)
		for b: Array in _buttons:                 # its own buttons again, over it
			if b[0] in ["show", "do", "auto"] or b[1] == "X":
				var r: Rect2 = b[2]
				MenuCanvas.box(self, r, Color(0.45, 0.36, 0.10, 0.95) if b[3] else Color(0.16, 0.18, 0.18, 0.95), Color(1, 1, 1, 0.25), 2, 10)
				_words(Vector2(r.get_center().x - _wide(b[1], 19) * 0.5, r.get_center().y + 7.0), b[1], 19, Color.WHITE)
		var n := full.steps.list.size()
		_words(c.position + Vector2(18, 36), "START-UP   %d / %d" % [mini(full.steps.at + 1, n), n], 17, AMBER)
		var line := full.steps.words()
		_words(c.position + Vector2(18, 82), line, _fit(line, 24, c.size.x - 36.0), Color.WHITE)
	var cx := size.x * 0.5
	if _picked_t > 0.0 and picked != "" and full.pit.index.has(picked):
		var it := full.pit.item(picked)
		var state := place_name(it, full.sys.sw.get(picked, 0.0))
		var title: String = it["name"]
		var over := card_rect()
		var fs := _fit(title + "   " + state, 24, over.size.x - 30.0)
		var w := _wide(title + "   " + state, fs)
		var y := over.end.y + 8.0 if card else over.position.y
		cx = over.get_center().x
		MenuCanvas.box(self, Rect2(cx - w * 0.5 - 18.0, y, w + 36.0, 42.0), Color(0.04, 0.05, 0.05, 0.82), Color(1, 1, 1, 0.18), 2, 12)
		_words(Vector2(cx - w * 0.5, y + 29.0), title, fs, Color.WHITE)
		_words(Vector2(cx - w * 0.5 + _wide(title + "   ", fs), y + 29.0), state, fs, AMBER)
		var p := full.pit.global_transform * full.pit.grab_point(it)
		if not full.cam.is_position_behind(p):
			var px := size.y / (2.0 * tan(deg_to_rad(full.cam.fov) * 0.5))
			var r := maxf(float(it.get("reach", 0.01)) * px / p.distance_to(full.cam.global_position) * 1.15, 14.0)
			if _point_t > 0.0: r *= 1.35 + 0.25 * sin(_point_t * 9.0)
			draw_arc(full.cam.unproject_position(p), r, 0, TAU, 40, Color(AMBER, 0.9 if _point_t > 0.0 else 0.55), 4.0 if _point_t > 0.0 else 2.5, true)
	cx = size.x * 0.5
	if _note_t > 0.0:
		var fs := _fit(_note, 24, size.x * 0.7)
		var w := _wide(_note, fs)
		draw_string_outline(_font, Vector2(cx - w * 0.5, size.y - 98.0), _note, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 7, Color(0, 0, 0, minf(1.0, _note_t)))
		_words(Vector2(cx - w * 0.5, size.y - 98.0), _note, fs, Color(1, 1, 1, minf(1.0, _note_t)))
