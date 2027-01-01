class_name RadarDefence
extends RefCounted
## What an aircraft has against radars and heat seekers besides its flares: the radar warning receiver,
## the radar jammer, chaff and the infrared jammer. Plain logic with no scene nodes (ports to Unity).
## AirDefense (or RadarPractice) tells it which radars it hears (`hear`); EnemyAntiAir asks it whether
## it is being jammed or has flown through chaff, Manpads whether the infrared jammer runs.
##
## Game rules, kept simple on purpose (not a simulation of any real set):
## - The receiver hears a radar that can see the aircraft long before the radar can shoot: SEARCH while
##   it looks round, TRACK while it follows this aircraft, LOCK once its guns are laid.
## - The jammer makes a radar further off than BURN_THROUGH slow to lock and lose a lock soon. It runs
##   for JAM_TIME seconds, then has to cool. AUTO switches it on by itself while a radar tracks us.
## - A bundle of chaff has one chance to break each radar's track.
## - The infrared jammer runs all the time and gives a homing missile one chance to miss.

enum Level {SEARCH, TRACK, LOCK}

## Fitted per aircraft id: [receiver, radar jammer, infrared jammer, bundles of chaff]. The Americans of
## 1988 after the lists of the APR-39, ALQ-136 and ALQ-144 on fas.org: of the helicopters flown here only
## the Apache jams radars. No source found for the Bo 105, CH-53G and C-130H of 1988 having any.
const FITTED := {
	"uh60": [true, false, true, 30], "ah64": [true, true, true, 30], "ch47": [true, false, false, 30], "uh1b": [true, false, false, 0],
	"uh1y": [true, false, false, 60], "ah1z": [true, false, false, 60], "ah6": [true, false, true, 0], "mh6": [true, false, true, 0],
	"mi8": [false, false, true, 0], "mi17": [false, false, true, 0], "mi35": [true, false, true, 0], "mi24a": [true, false, false, 0],
	"mi24v": [true, false, true, 0], "su25": [true, false, false, 0], "ah1f": [true, true, true, 30],
	"f16": [true, false, false, 60], "a10": [true, true, false, 60],
	"f15": [true, true, false, 90], "tornado": [true, true, false, 60], "rf4": [true, true, false, 30],
	"mig29": [true, false, false, 30], "su24": [true, true, false, 30], "su17": [true, false, false, 30],
	# as they flew in 1979
	"f104": [true, false, false, 0], "mig21": [true, false, false, 0], "mig23": [true, false, false, 0],
}
const HEARD_AT := 5000.0             # m: how far off a radar is heard
const BURN_THROUGH := 600.0          # m: closer than this the radar sees through the jamming
const JAM_TIME := 25.0               # s of jamming before it is too hot
const COOL_TIME := 40.0              # s from too hot to cold
const READY_AT := 0.4                # share of JAM_TIME it must have before it starts again
const JAM_LINGER := 1.5              # s AUTO goes on after the last track
const CHAFF_LIFE := 3.0              # s a bundle can break a track
const CHAFF_GAP := 0.6

signal new_radar                     # one we had not heard for a while
signal chaff_thrown

var receiver := false
var has_jammer := false
var has_ir := false
var chaff_capacity := 0
var chaff_left := 0
## The receiver has power (the full cockpits' switch).
var powered := true
## "auto", "manual" (JAM button only) or "off" (the switch in the cockpit).
var jam_mode := "auto"
var jam_on := false
var jam_left := JAM_TIME             # seconds of jamming left
var ir_on := true                    # its switch
var ir_warm := true                  # it has warmed up (the full cockpits)
## An AI crew flies: it looks after the chaff too.
var ai := false

var _heard := {}                     # who told us -> [{id, pos, tag, level}]
var _known := {}                     # radar id -> seconds since it was last heard
var _bundles := {}                   # chaff id -> age
var _next := 1
var _cd := 0.0
var _quiet := INF                    # seconds since a radar last tracked us
var _hot := false


func setup(id: String) -> void:
	var f: Array = FITTED.get(id, [false, false, false, 0])
	receiver = f[0]
	has_jammer = f[1]
	has_ir = f[2]
	chaff_capacity = f[3]
	powered = true
	jam_mode = "auto"
	ir_on = true
	ir_warm = true
	reset()


func reset() -> void:
	chaff_left = chaff_capacity
	jam_on = false
	jam_left = JAM_TIME
	_hot = false
	_heard.clear()
	_known.clear()
	_bundles.clear()


func hears() -> bool:
	return receiver and powered


## The radars `who` knows of that reach this aircraft: [{id, pos, tag, level}].
func hear(who: String, radars: Array) -> void:
	_heard[who] = radars
	for r: Dictionary in radars:
		if not _known.has(r["id"]) and hears():
			new_radar.emit()
		_known[r["id"]] = 0.0


## Everything the receiver shows now.
func contacts() -> Array:
	var out := []
	if hears():
		for list: Array in _heard.values():
			out.append_array(list)
	return out


## The most dangerous of them, {} when it is quiet.
func worst() -> Dictionary:
	var best := {}
	for r: Dictionary in contacts():
		if best.is_empty() or int(r["level"]) > int(best["level"]):
			best = r
	return best


## -1 when it hears nothing, else a Level.
func level() -> int:
	return int(worst().get("level", -1))


func jamming() -> bool:
	return jam_on and has_jammer


func ir_jamming() -> bool:
	return has_ir and ir_on and ir_warm


func too_hot() -> bool:
	return _hot


## JAM pressed: on or off. Returns why not ("" = done).
func press_jam() -> String:
	if not has_jammer:
		return "NO RADAR JAMMER"
	if jam_on:
		jam_on = false
		return ""
	if jam_mode == "off":
		return "RADAR JAMMER: its switch stands at OFF"
	if _hot:
		return "JAMMER TOO HOT: let it cool"
	jam_on = true
	_quiet = 0.0
	return ""


func throw_chaff() -> String:
	if chaff_capacity <= 0:
		return "NO CHAFF"
	if chaff_left <= 0:
		return "CHAFF EMPTY"
	if _cd > 0.0:
		return "BUSY"
	_cd = CHAFF_GAP
	chaff_left -= 1
	_bundles[_next] = 0.0
	_next += 1
	chaff_thrown.emit()
	return ""


## Co-op: another player's aircraft threw one on their screen (their game counts them).
func copy_chaff() -> void:
	chaff_left = chaff_capacity
	_cd = 0.0
	throw_chaff()


## Bundles that can still break a track.
func chaff_near() -> Array:
	return _bundles.keys()


## `remote`: another player's aircraft, whose own game works the jammer.
func step(dt: float, remote := false) -> void:
	_cd = maxf(0.0, _cd - dt)
	for id: int in _bundles.keys():
		_bundles[id] += dt
		if _bundles[id] > CHAFF_LIFE:
			_bundles.erase(id)
	for id: Variant in _known.keys():
		_known[id] += dt
		if _known[id] > 12.0:
			_known.erase(id)
	if remote:
		return
	var now := level()
	_quiet = 0.0 if now >= Level.TRACK else _quiet + dt
	if ai and now == Level.LOCK and chaff_left > 0 and _bundles.is_empty():
		throw_chaff()
	if not has_jammer:
		return
	if jam_mode == "off":
		jam_on = false
	elif jam_mode == "auto":
		if now >= Level.TRACK and not _hot:
			jam_on = true
		elif _quiet > JAM_LINGER:
			jam_on = false
	jam_left = clampf(jam_left + (-dt if jam_on else dt * JAM_TIME / COOL_TIME), 0.0, JAM_TIME)
	if jam_left <= 0.0:
		_hot = true
		jam_on = false
	elif jam_left > JAM_TIME * READY_AT:
		_hot = false


## Where a radar stands on a scope: x right and y down, 0.25 (close) .. 0.9 (at HEARD_AT), nose up.
static func on_scope(at: Vector3, heading: Basis, radar: Vector3) -> Vector2:
	var d := radar - at
	var nose := -heading.z
	var a := atan2(d.x, -d.z) - atan2(nose.x, -nose.z)
	return Vector2(sin(a), -cos(a)) * lerpf(0.25, 0.9, clampf(Vector2(d.x, d.z).length() / HEARD_AT, 0.0, 1.0))


## "2 O'CLOCK" of the nose.
static func clock(at: Vector3, heading: Basis, radar: Vector3) -> String:
	var p := on_scope(at, heading, radar)
	var h := posmod(roundi(rad_to_deg(atan2(p.x, -p.y)) / 30.0), 12)
	return "%d O'CLOCK" % (12 if h == 0 else h)
