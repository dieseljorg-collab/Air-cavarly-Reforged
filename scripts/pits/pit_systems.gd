class_name PitSystems
extends RefCounted
## What the switches in a helicopter's full cockpit do. No drawing and no nodes in here, so it runs
## in tests on its own. One subclass per cockpit (Uh60Systems, ...).
##
## In:  `sw`   control id -> setting (place in the control's list of names, or 0..1 for a knob)
##      `air`  what the aircraft is doing (FullPit fills it in before every step)
## Out: `val`  instrument -> reading, `lit` lamp -> 0..1, and what the aircraft shall do:
##      `running`, `share`, `governor`, `stab_ok`, `asks`; `says`, `sounds` and `changed` are
##      emptied by the reader.

const LB := 2.20462
const KM_FT := 3280.84

var sw := {}
var val := {}
var lit := {}
var items := {}                           # control id -> its record
var changed: Array[String] = []           # controls these systems moved by themselves
var says: Array[String] = []
var sounds: Array[String] = []
var asks: Array[String] = []              # "fire_1", "flare", "handle_1_out" ...: FullPit carries them out
var t := 0.0
var dc := false                           # the cockpit has at least battery power

var air := {"on_ground": true, "at_base": true, "crashed": false, "rpm": 0.0, "collective": 0.0, "pedals": 0.0, "slip": 0.0,
	"ias": 0.0, "alt": 0.0, "agl": 0.0, "fpm": 0.0, "pitch": 0.0, "bank": 0.0, "hdg": 0.0, "stab": 0.0, "yaw_rate": 0.0,
	"pos": Vector3.ZERO, "vel": Vector3.ZERO, "base": Vector3.ZERO, "oat": 25.0, "night": false,
	"fuel_kg": 1100.0, "fuel_full": 1100.0, "leak": false, "engine_ok": [true, true], "engine_hurt": [false, false], "fire": [false, false],
	"hyd": [true, true, true], "xmsn": 1.0, "xmsn_dry": false, "tail": 1.0, "tail_leak": false, "bottles": 2, "flares": 0, "chaff": 0, "radars": [], "jam_hot": false,
	"doors": false, "ramp": false, "hook": false, "hook_kg": 0.0, "missile": false, "hour": 12, "minute": 0}

# what the aircraft makes of it
var running := false                      # an engine turns the rotor
var share: Array[float] = [0.0, 0.0]      # each engine's power, 0..1
var governor := 1.0                       # rotor speed the engines hold
var stab_ok := true                       # the flight control system steadies the aircraft
var boost := 1.0                          # how readily the controls answer
var nav_lights := false
var landing_light := false
var flares_auto := false
var rwr_on := true                        # the radar warning receiver works
var ir_jam := true                        # the infrared jammer's switch, and whether it is warm
var ir_warm := true
var radar_jam := "auto"                   # "auto", "manual" or "off"
var no_guns := ""                         # why the fixed guns will not fire ("" = they do)
var no_rockets := ""
var no_missiles := ""
var salvo := 1                            # pairs of rockets for one press
var horn_off := false                     # the low rotor horn is silenced
# an attack aeroplane's panel (the A-10)
var no_bombs := ""
var bomb_run := [2, 0.0]                  # bombs for one press, and the seconds between two pairs
var bombs_dud := false                    # dropped unarmed
var bombs_from: Array = []                # the pylons picked, empty = any
var trigger := false                      # a finger on the gun trigger in the cockpit
var toe_brakes := false
var power_lever := -1.0                   # where a finger pushed the engines' levers, -1 = nobody did

var _seen := {}                           # caution lights already answered by the master caution
var _master := false
var _asked := {}                          # a lever the aircraft has not followed yet -> since when


func setup(table: Array) -> void:
	for it: Dictionary in table:
		items[it["id"]] = it
		if it.has("start"):
			sw[it["id"]] = float(it["start"])
		elif it["kind"] == "button":
			sw[it["id"]] = 0.0
		if it["kind"] == "lamp" or it.has("lamp"):
			lit[it.get("lamp", it["id"])] = 0.0


## Every control as the last crew left it, engines cold.
func cold() -> void:
	for id: String in items:
		var it: Dictionary = items[id]
		if it.has("start"):
			put(id, float(it["start"]))
		elif it["kind"] == "button":
			put(id, 0.0)
	_seen.clear()
	_master = false


func at(id: String) -> int:
	return roundi(sw.get(id, 0.0))


## The control stands at the setting of this name.
func is_at(id: String, place: String) -> bool:
	var names: Array = items[id].get("pos", []) if items.has(id) else []
	var n := at(id)
	return n >= 0 and n < names.size() and String(names[n]).strip_edges() == place


func on(id: String) -> bool:
	return is_at(id, "ON")


func held(id: String) -> bool:
	return sw.get(id, 0.0) > 0.5


func knob(id: String) -> float:
	return sw.get(id, 0.0)


## Breakers count as pushed in where the cockpit has none of that name.
func cb(id: String) -> bool:
	return sw.get(id, 1.0) > 0.5


## Move a control from in here: to a number, or to the setting of that name.
func put(id: String, to: Variant) -> void:
	if not items.has(id):
		return
	var x := 0.0
	if to is String:
		var names: Array = items[id].get("pos", [])
		for k in names.size():
			if String(names[k]).strip_edges() == to:
				x = k
	else:
		x = float(to)
	if sw.get(id, 0.0) != x:
		sw[id] = x
		changed.append(id)


func say(s: String) -> void:
	says.append(s)


## The brake parachute's buttons. air["chute"]: 0 packed, 1 behind us, 2 gone. `no`: why this cockpit can't.
const CHUTE_USED := "BRAKE CHUTE: used up, a new one is packed at the base"

func _chute_out(no := "") -> void:
	match int(air.get("chute", 0)):
		0:
			if no != "": say(no)
			else: asks.append("chute_pull")
		1: say("BRAKE CHUTE: it is out already")
		_: say(CHUTE_USED)


func _chute_off(no := "") -> void:
	match int(air.get("chute", 0)):
		0: say("BRAKE CHUTE: it is not out")
		1:
			if no != "": say(no)
			else: asks.append("chute_drop")
		_: say(CHUTE_USED)


## A handle (or a cover with the button under it) that opens it, and with `drops` lets it go when it is put back. It goes
## along when the MENU did it and when a new one is packed.
var _chute_was := 0
var _chute_at := 0

func _chute_handle(id: String, drops := false) -> void:
	var now: int = air.get("chute", 0)
	if now != _chute_was:
		put(id, 1 if now == 1 or now == 2 and not drops else 0)
		_chute_was = now
	elif at(id) != _chute_at:
		if at(id) == 1: _chute_out()
		elif drops and now == 1: _chute_off()
		if at(id) == 1 and now == 2 and drops: put(id, 0.0)
	_chute_at = at(id)


## How the cockpit lets it go, for the message when it opens.
func chute_tip() -> String:
	return "pull the handle again to let it go"


## The ejection handle: the first pull is only a warning, the second within three seconds throws the crew out. With
## the seat's own lever or pin on SAFE nothing happens.
var _pulled := -1.0e9

func pull_seat(armed: bool) -> void:
	if not armed:
		say("The seat is safe: arm it first")
		return
	var now := Time.get_ticks_msec() * 0.001
	sounds.append("clunk")
	if now - _pulled < 3.0:
		_pulled = -1.0e9
		asks.append("eject")
	else:
		_pulled = now
		say("Pull it again to eject")


## A finger went down on a button, or a switch reached a setting.
func press(_id: String) -> void:
	pass


## Every switch where it stands in flight. Called when the engines are started from the MENU,
## and for an aircraft that begins its mission in the air.
func quick_start(_rotor: float) -> void:
	pass


## The engines are to stop, everything else stays as it is.
func quick_stop() -> void:
	pass


## The MENU, or the game, switched something that has a switch in here too.
func set_lights(_yes: bool, _dark: bool) -> void:
	pass


func set_landing(_yes: bool) -> void:
	pass


func set_ir_jam(_yes: bool) -> void:
	pass


func set_radar_jam(_mode: String) -> void:
	pass


## The radar jammer has its switch in here.
func jammer() -> bool:
	return items.has("rdrcm")


func arm_flares(_yes: bool) -> void:
	pass


## What to say when the aircraft flies on the bare stick (stab_ok is false).
func unsteady() -> String:
	return "NOTHING STEADIES THE AIRCRAFT"


## The checklist's last word.
func ready_words() -> String:
	return "READY."


## The cold start: [words, control, setting, how to tell that it is done ("" = the control stands there)].
func steps() -> Array:
	return []


func step_done(_key: String) -> bool:
	return false


func step_note(_key: String) -> String:
	return ""


func step(dt: float) -> void:
	t += dt


## The fire handle of an engine, as the table calls it.
func fire_handle(e: int) -> String:
	return "fire_t%d" % (e + 1)


## Where no handle shuts an engine's fuel: what has to be moved before the bottle, "" = nothing.
func fire_first() -> String:
	return ""


func brakes_set() -> bool:
	return at("pbrake") == 1


## One line on what a control does at this moment, when its name does not tell.
func note(_id: String) -> String:
	return ""


## Panel lighting, circuit 1..6.
func circuits() -> Array:
	return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]


## The colour of the panel lighting.
func lamp_tint() -> Vector3:
	return Vector3(0.62, 1.0, 0.72)


## Flood lights in the cockpit: a colour.
func flood() -> Vector3:
	return Vector3.ZERO


# --- helpers the cockpits share ----------------------------------------------------------------------
## A lever that moves something of the aircraft: it asks for it, follows when the MENU did it, and goes
## back when nothing came of it.
func _lever(id: String, is_now: int, was: int, ask: String, no: String) -> void:
	if is_now != was:
		put(id, is_now)
		_asked.erase(id)
	elif at(id) == is_now:
		_asked.erase(id)
	elif not _asked.has(id):
		_asked[id] = t
		if no != "": say(no)
		else: asks.append(ask)
	elif t - float(_asked[id]) > 0.6:
		put(id, is_now)
		_asked.erase(id)


## New cautions call the master caution; it goes out when pressed and comes back with the next one.
func master_caution(cautions: Dictionary, powered: bool) -> bool:
	for k: String in _seen.keys():
		if float(cautions.get(k, 0.0)) <= 0.0:
			_seen.erase(k)
	for k: String in cautions:
		if float(cautions[k]) > 0.0 and not _seen.has(k):
			_seen[k] = true
			if powered:
				_master = true
	return _master and powered


func reset_master() -> void:
	_master = false


## Degrees and metres to a place on the map.
func to_place(p: Vector3) -> Array:
	var d: Vector3 = p - (air["pos"] as Vector3)
	return [fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0), Vector2(d.x, d.z).length()]


## Turn (degrees) a command bar asks for, for a course to steer: full scale at 1.
func steer(course: float) -> float:
	var off := wrapf(course - float(air["hdg"]), -180.0, 180.0)
	return clampf((clampf(off * 0.7, -25.0, 25.0) - float(air["bank"])) / 25.0, -1.0, 1.0)


func follow(id: String, to: float, dt: float, seconds: float) -> float:
	var x: float = lerpf(val.get(id, to), to, 1.0 - exp(-dt / seconds))
	val[id] = x
	return x
