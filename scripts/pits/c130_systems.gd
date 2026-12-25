class_name C130Systems
extends PitSystems
## The C-130H's cockpit. The battery starts the APU, a small turbine that gives a generator and compressed
## air. That air turns the starters of the four T56 engines, one after the other; each lights by itself,
## drives its own generator and hydraulic pump, and its propeller then holds 100 % at any throttle.
## Engines 1 and 2 press the UTILITY system (gear, flaps, half of the boost), 3 and 4 the BOOSTER system,
## an electric pump the AUXILIARY one (the ramp). No flight manual was to be had: the order follows what
## is generally known of the type, numbers are rounded, long waits shortened.

const NDB_KHZ := 602                      # the base's beacon
const TACAN := 26                         # and channel 26X
const APU_FULL := 95.0
const E := [0, 1, 2, 3]
const FLAPS := [0.0, 0.5, 1.0]
const RADIOS := {"uhf": [225, 25], "vhf": [116, 25], "fm": [26, 50], "hf": [2, 50]}      # first MHz, kHz a click

var batt := 1.0
var ac := false                           # a generator, or the ground cart
var gen := [false, false, false, false, false]      # the APU's, then the engines'
var ext := false
var apu := 0.0                            # per cent
var apu_lit := false
var air_ok := false                       # pressure for the starters
var util := false
var booster := false
var aux := false
var eng: Array[PitTurboprop] = [PitTurboprop.new(), PitTurboprop.new(), PitTurboprop.new(), PitTurboprop.new()]
var gyro := 0.0
var nav_t := 0.0                          # seconds the navigation computer has run
var hold_hdg := 0.0
var hold_ft := 0.0
var warn := {}
var _said := {}
var _fire_was := 1
var _jump_was := 1
var _ramp_seen := false                   # as the aircraft had them at the last step
var _flap_seen := 0
var _gear_seen := false
var _asked := {}                          # a lever the aircraft has not followed yet -> since when


func _init() -> void:
	share = [0.0, 0.0, 0.0, 0.0]
	air["engine_ok"] = [true, true, true, true]
	air["engine_hurt"] = [false, false, false, false]
	air["fire"] = [false, false, false, false]
	air.merge({"flap": 0.0, "flap_to": 0.0, "gear": 1.0, "gear_up": false, "cargo_kg": 0.0, "dz": null, "dropping": false})


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	var out := [
		["PARKING BRAKE, left of your instruments: pull it out", "pbrake", 1, ""],
		["Overhead. BATTERY: ON", "batt", 1, ""],
		["Hold CAUTION TEST: every capsule lights", "ca_test", 0, "did"],
		["Hold FIRE DETECT TEST: all four fire handles light", "fire_test", 0, "did"],
		["Overhead. ANTI-COLLISION lights: ON", "anti", 1, ""],
		["APU: hold START until it lights, it stays at RUN by itself. Wait for 95 %", "app", 2, "apu"],
		["APU GENERATOR: ON", "gen0", 1, ""],
		["APU BLEED AIR: OPEN, its air turns the starters", "bleed0", 1, ""]]
	for n: int in [1, 2, 3, 4]:
		out.append(["BOOST PUMP, tank %d: ON" % n, "pump%d" % n, 1, ""])
	out.append(["Pedestal. NAVIGATION COMPUTER: ON", "dop_mode", 2, ""])
	for n: int in [3, 4, 2, 1]:               # the right side first: the crew door is on the left
		out.append(["CONDITION LEVER %d: forward to RUN" % n, "cond%d" % n, 2, ""])
		out.append(["START %d: hold START a moment. It lights at 16 %%, wait for 95 %%" % n, "st%d" % n, 2, "run%d" % n])
	for n: int in [1, 2, 3, 4]:
		out.append(["GENERATOR %d: ON" % n, "gen%d" % n, 1, ""])
	out.append_array([
		["SUCTION BOOST PUMP, UTILITY: ON", "sb_util", 0, ""],
		["SUCTION BOOST PUMP, BOOSTER: ON", "sb_boos", 0, ""],
		["AUXILIARY PUMP: ON, for the ramp", "sb_aux", 0, ""],
		["APU BLEED AIR: CLOSE", "bleed0", 0, ""],
		["APU: STOP, the engines give power and air now", "app", 0, ""],
		["AUTOPILOT: ON, it steadies the aeroplane as ASSIST does", "ap", 0, ""],
		["PITOT HEAT: ON", "pitot", 1, ""],
		["Radar altimeter: LOW SET to 100", "p_ra_lo", 1, ""],
		["TACAN: T/R, the single needle points to the base", "tcn_mode", 2, ""],
		["UHF RADIO: T/R", "uhf_mode", 1, ""],
		["FLAPS lever: 50 for take-off", "flaps", 1, ""],
		["PARKING BRAKE: push it in", "pbrake", 0, ""]])
	return out


func ready_words() -> String:
	return "READY. POWER forward to roll, lift the nose at the speed shown."


func step_done(key: String) -> bool:
	match key:
		"apu": return apu > APU_FULL
		"run1", "run2", "run3", "run4": return eng[int(key.right(1)) - 1].rpm > (95.0 if not held("low" + key.right(1)) else 70.0)
	return false


func step_note(key: String) -> String:
	if key == "apu": return "   %d %%" % roundi(apu) if apu > 1.0 else ""
	if key.begins_with("run"):
		var x := eng[int(key.right(1)) - 1].rpm
		return "   %d %%" % roundi(x) if x > 1.0 else ""
	return ""


func cold() -> void:
	super()
	dc = false; ac = false; ext = false; gen = [false, false, false, false, false]; util = false; booster = false; aux = false; air_ok = false
	batt = 1.0; apu = 0.0; apu_lit = false; gyro = 0.0; nav_t = 0.0; _fire_was = 1; _jump_was = 1
	for e in eng:
		e.cold(float(air["oat"]))
	_ramp_seen = air["ramp"]
	_flap_seen = _notch()
	_gear_seen = air["gear_up"]
	put("ramp", "OPEN" if _ramp_seen else "CLOSED")
	put("flaps", _flap_seen)
	put("gear", "UP" if _gear_seen else "DOWN")
	_said.clear()
	_asked.clear()
	warn.clear()


const FLYING := {"pbrake": "OFF", "batt": "ON", "ext": "OFF", "app": "STOP", "bleed0": "CLOSE", "gen0": "OFF", "anti": "ON", "ap": "ON", "sb_util": "ON", "sb_boos": "ON", "sb_aux": "ON",
	"dop_mode": "ON", "pitot": "ON", "nesa": "ON", "tcn_mode": "T/R", "uhf_mode": "T/R", "vhf_mode": "T/R", "fm_mode": "T/R", "adf_mode": "ADF", "rad_mode": "MAP"}
## The same for every engine: its number goes behind the name.
const EACH := {"cond": "RUN", "st": "RUN", "gen": "ON", "pump": "ON", "hpump": "ON", "bleed": "OPEN", "fire_t": "IN", "low": 0}


func quick_start(speed: float) -> void:
	for id: String in FLYING:
		put(id, FLYING[id])
	for e: int in E:
		for id: String in EACH:
			put(id + str(e + 1), EACH[id])
		if (air["engine_ok"] as Array)[e]:
			eng[e].set_running(speed)
	for sd: String in ["p", "c"]:
		if at(sd + "_ra_lo") == 0: put(sd + "_ra_lo", 1)
	gyro = 30.0
	nav_t = 30.0
	batt = maxf(batt, 0.8)
	if air["night"]:
		for id: String in ["lt_pilot", "lt_cplt", "lt_centre", "lt_cons", "lt_over"]:
			if knob(id) < 0.1:
				put(id, 0.55)


func quick_stop() -> void:
	for e: int in E: put("cond%d" % (e + 1), "GRD STOP" if air["on_ground"] else "FEATHER")


# --- what the MENU's own buttons do to the switches -------------------------------------------------------
func set_lights(yes: bool, dark: bool) -> void:
	put("anti", "ON" if yes else "OFF")
	put("lt_pos", "BRT" if yes and dark else "OFF")


func set_landing(yes: bool) -> void:
	put("ldg", "ON" if yes else "OFF")
	if not yes: put("taxi", "OFF")


func unsteady() -> String:
	return "AUTOPILOT is off: you fly on the bare yoke"


func press(id: String) -> void:
	match id:
		"af_hdg": hold_hdg = float(air["hdg"])
		"af_alt": hold_ft = roundf(float(air["alt"]) / 10.0) * 10.0


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_power(dt)
	_apu(dt)
	_pressure()
	_engines(dt)
	_controls()
	_avionics(dt)
	_lamps()
	_readings(dt)


func _hint(key: String, when: bool, words: String) -> void:
	if when and not _said.has(key):
		say(words)
		_said[key] = true
	elif not when:
		_said.erase(key)


func _power(dt: float) -> void:
	ext = on("ext") and air["at_base"] and air["on_ground"]
	_hint("cart", on("ext") and not ext, "EXTERNAL POWER: the cart stands at the base")
	gen[0] = on("gen0") and apu > APU_FULL
	for e: int in E:
		gen[e + 1] = on("gen%d" % (e + 1)) and eng[e].rpm > 65.0 and eng[e].lit
	ac = ext or gen.has(true)
	var battery := on("batt") and batt > 0.02
	if ac and on("batt"):
		batt = minf(1.0, batt + dt / 300.0)
	elif battery and not ac:
		batt = maxf(0.0, batt - dt / 600.0)
	dc = battery or ac


func _apu(dt: float) -> void:
	var start := is_at("app", "START")
	_hint("appdc", start and not dc, "APU: no power. BATTERY to ON")
	_hint("appdoor", start and dc and not is_at("apu_door", "OPEN"), "APU: open its AIR DOOR first")
	if not is_at("app", "RUN") or apu_lit: _said.erase("_run_t")
	elif not _said.has("_run_t"): _said["_run_t"] = t
	_hint("appslow", _said.has("_run_t") and dc and t - float(_said["_run_t"]) > 3.0, "APU at RUN: now hold START for a moment")
	var want: bool = not is_at("app", "STOP") and dc and is_at("apu_door", "OPEN") and float(air["fuel_kg"]) > 0.0 and not air["crashed"]
	if start and want and not apu_lit:
		apu_lit = true
		sounds.append("relay")
	if want and apu_lit:
		var was := apu
		apu = minf(100.0, apu + dt * (9.0 if apu < 20.0 else 14.0))
		if was < 20.0 and apu >= 20.0: sounds.append("light")
	else:
		apu_lit = false
		apu = maxf(0.0, apu - dt * 14.0)


## Air for the starters, and the three hydraulic systems.
func _pressure() -> void:
	air_ok = apu > APU_FULL and is_at("bleed0", "OPEN")
	for e: int in E:
		if eng[e].driving() and is_at("bleed%d" % (e + 1), "OPEN"): air_ok = true
	var lines: Array = air["hyd"]
	util = lines[0] and _pump(0, 1)
	booster = lines[1] and _pump(2, 3)
	aux = lines[2] and ac and on("sb_aux")


func _pump(a: int, b: int) -> bool:
	return [a, b].any(func(e: int) -> bool: return eng[e].rpm > 25.0 and on("hpump%d" % (e + 1)))


## Fuel at an engine: from its own tank, or over the crossfeed line from another whose pump runs.
func fuel_at(e: int) -> bool:
	if not dc or float(air["fuel_kg"]) <= 0.0:
		return false
	if on("pump%d" % (e + 1)):
		return true
	return is_at("xf%d" % (e + 1), "OPEN") and E.any(func(k: int) -> bool: return on("pump%d" % (k + 1)) and is_at("xf%d" % (k + 1), "OPEN"))


func _engines(dt: float) -> void:
	var pulling := 0
	var slow := 0
	for e: int in E:
		var n := str(e + 1)
		var T := eng[e]
		var ok: bool = (air["engine_ok"] as Array)[e] and not air["crashed"] and at("fire_t" + n) == 0
		var ready := not is_at("st" + n, "STOP")
		var lever := at("cond" + n)
		if at("fire_t" + n) == 1: lever = PitTurboprop.FEATHER
		# a running engine sucks its fuel up by itself; to light one takes the pump
		var fuel: bool = ok and float(air["fuel_kg"]) > 0.0 and (T.lit or fuel_at(e))
		if is_at("st" + n, "START"):
			if not dc: _hint("st" + n, true, "START: no electrical power. BATTERY to ON")
			elif not air_ok: _hint("st" + n, true, "START: no air. APU to RUN and its BLEED AIR to OPEN")
			elif lever < PitTurboprop.RUN: _hint("st" + n, true, "START: CONDITION LEVER %s to RUN first" % n)
			elif not T.lit and not T.starter and T.rpm < PitTurboprop.CUT_OUT and ok:
				T.starter = true
				sounds.append("relay")
		elif not is_at("st" + n, "START"):
			_said.erase("st" + n)
		_hint("nofuel" + n, T.starter and T.rpm > PitTurboprop.LIGHT_AT + 2.0 and not T.lit and ok, "ENGINE %s has no fuel pressure: BOOST PUMP %s to ON" % [n, n])
		match T.step(dt, air_ok and dc, ready, fuel, lever, held("low" + n), float(air["collective"]), air["on_ground"], float(air["ias"]), float(air["oat"])):
			"light": sounds.append("light")
			"hung": say("ENGINE %s: it lost the starter's air before it could carry itself" % n)
			"out":
				if not air["on_ground"] and lever >= PitTurboprop.RUN: say("ENGINE %s OUT" % n)
		share[e] = 0.0
		if T.driving():
			pulling += 1
			if held("low" + n) and air["on_ground"]: slow += 1
			share[e] = 1.0 - (0.03 if on("eice") else 0.0) - (0.04 if on("wice") else 0.0)
	running = pulling > 0
	governor = PitTurboprop.LOW / 100.0 if pulling > 0 and slow == pulling else 1.0
	_hint("low", slow > 0 and float(air["collective"]) > 0.35, "LOW SPEED GROUND IDLE is on: press it off before you take off")


func _controls() -> void:
	stab_ok = ac and on("ap")
	boost = 1.0 if util and booster else (0.8 if util or booster else 0.5)
	_hint("boost", not air["on_ground"] and not util and not booster, "NO HYDRAULIC PRESSURE: the controls are heavy")
	_hint("pbrake", at("pbrake") == 1 and air["on_ground"] and float(air["collective"]) > 0.25, "PARKING BRAKE is set: push it in")


## The notch of the flap lever that fits the flaps' setting.
func _notch() -> int:
	return roundi(float(air["flap_to"]) * 2.0)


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


func _avionics(dt: float) -> void:
	gyro = minf(gyro + dt, 60.0) if ac else maxf(gyro - dt * 0.3, 0.0)
	nav_t = minf(nav_t + dt, 60.0) if ac and is_at("dop_mode", "ON") else 0.0
	# fire bottles: the switch fires one into the engine whose handle is out
	var fx := at("fire_ext")
	if fx != 1 and _fire_was == 1:
		if not dc: say("AGENT DISCHARGE: no power")
		elif not E.any(func(e: int) -> bool: return at("fire_t%d" % (e + 1)) == 1): say("AGENT DISCHARGE: pull the burning engine's FIRE handle first")
		else: asks.append("bottle")
	_fire_was = fx
	nav_lights = dc and (on("anti") or not is_at("lt_pos", "OFF"))
	landing_light = dc and (on("ldg") or on("taxi"))
	# ramp, flaps and gear
	var open: bool = air["ramp"]
	_lever("ramp", 0 if open else 1, 0 if _ramp_seen else 1, "door_rear", "" if aux else "RAMP: no AUXILIARY pressure. AUX PUMP to ON")
	_ramp_seen = open
	var notch := _notch()
	_lever("flaps", notch, _flap_seen, "flaps_%d" % at("flaps"), "" if util else "FLAPS: no UTILITY pressure. It takes engine 1 or 2")
	_flap_seen = notch
	var up: bool = air["gear_up"]
	_lever("gear", 0 if up else 1, 0 if _gear_seen else 1, "gear", "" if util or at("gear") == 1 else "LANDING GEAR: no UTILITY pressure")
	_gear_seen = up
	# the jump light
	var j := at("jump")
	if j != _jump_was and dc:
		if j == 0: asks.append("drop")
		elif _jump_was == 0: asks.append("drop_stop")
		if j == 2: say("HOLD: RED light, stand by for the drop")
	_jump_was = j
	_hint("alt", held("af_alt") and dc and not air["on_ground"] and absf(float(air["alt"]) - hold_ft) > 100.0, "ALTITUDE: 100 feet off the height you set")


func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var hurt: Array = air["engine_hurt"]
	var fires: Array = air["fire"]
	var c := {}
	for e: int in E:
		var n := str(e + 1)
		c["ENG_%s_OIL" % n] = eng[e].oil_psi < 20.0
		c["FUEL_%s_PRESS" % n] = not fuel_at(e)
		c["GEN_%s" % n] = not gen[e + 1]
	c["PROP_LOW_OIL"] = hurt.has(true)
	c["FIRE_HANDLE"] = E.any(func(e: int) -> bool: return at("fire_t%d" % (e + 1)) == 1)
	c["FUEL_LOW"] = float(air["fuel_kg"]) < float(air["fuel_full"]) * 0.2
	c["BATTERY_LOW"] = batt < 0.3
	c["UTILITY_HYD"] = not util
	c["BOOSTER_HYD"] = not booster
	c["AUTOPILOT"] = not stab_ok
	c["PITOT_HEAT"] = not on("pitot")
	c["AUX_HYD"] = not aux
	warn = c.duplicate()
	# these only tell how things stand
	c["DOOR_OPEN"] = air["doors"]
	c["RAMP_OPEN"] = air["ramp"]
	c["START_VALVE"] = E.any(func(e: int) -> bool: return eng[e].starter)
	c["XFEED_OPEN"] = E.any(func(e: int) -> bool: return is_at("xf%d" % (e + 1), "OPEN"))
	c["APU_GEN"] = gen[0]
	c["PARK_BRAKE"] = at("pbrake") == 1
	var test := is_at("ca_test", "TEST") and dc
	var bright := 1.0 if is_at("ca_dim", "BRT") else 0.4
	for id: String in items:
		if id.begins_with("C_"):
			lit[id] = bright if dc and (test or c.get(id.substr(2), false)) else 0.0
	var ft := is_at("fire_test", "TEST")
	for e: int in E:
		var n := str(e + 1)
		_lamp("T" + n, dc and (fires[e] or ft))
		_lamp("ST" + n, dc and eng[e].starter)
		_lamp("PUMP" + n, fuel_at(e))
		_lamp("LOW" + n, dc and held("low" + n))
	for sd: String in ["p", "c"]:
		_lamp(sd + "_FIRE", dc and (fires.has(true) or ft))
		_lamp(sd + "_LO", ac and at(sd + "_ra_lo") > 0 and not air["on_ground"] and float(air["agl"]) < [0.0, 100.0, 300.0, 600.0][at(sd + "_ra_lo")])
	var g: float = air["gear"]
	for k: String in ["G_NOSE", "G_LEFT", "G_RIGHT"]:
		_lamp(k, dc and g > 0.98)
	_lamp("GEAR_HANDLE", dc and g > 0.02 and g < 0.98)
	_lamp("AIR", dc and air_ok)
	_lamp("AP_ON", dc and stab_ok)
	_lamp("AP_OFF", dc and not stab_ok)
	_lamp("AF_HDG", dc and held("af_hdg"))
	_lamp("AF_ALT", dc and held("af_alt"))
	_lamp("JGREEN", dc and is_at("jump", "GREEN"))
	_lamp("JRED", dc and is_at("jump", "RED"))
	_lamp("JLOAD", dc and float(air["cargo_kg"]) > 1.0)
	_lamp("MB", dc and Vector2(float(air["pos"].x) - float(air["base"].x), float(air["pos"].z) - float(air["base"].z)).length() < 250.0 and not air["on_ground"] and knob("mb_vol") > 0.05)
	_lamp("IFF_REPLY", ac and at("iff_master") >= 2 and (is_at("iff_ident", "IDENT") or fmod(t, 4.0) < 0.3))


# --- navigation ---------------------------------------------------------------------------------------------
func adf_khz() -> int:
	return (at("adf_100") + 2) * 100 + at("adf_10") * 10 + at("adf_1")


func tacan_channel() -> int:
	return at("tcn_10") * 10 + at("tcn_1")


func _tacan() -> bool:
	return ac and at("tcn_mode") > 0 and tacan_channel() == TACAN


func _adf() -> bool:
	return dc and is_at("adf_mode", "ADF") and absi(adf_khz() - NDB_KHZ) <= 2


## The navigation computer knows where it is once it has settled.
func nav_up() -> bool:
	return nav_t > 3.0


func radar_on() -> bool:
	return ac and is_at("rad_mode", "MAP")


func radar_km() -> float:
	return [5.0, 10.0, 20.0][at("rad_range")]


## The place on the navigation computer's knob: 0 the base, then the landing zones, last the drop zone.
func goal() -> Vector3:
	var n := at("dop_dest") - 1
	if is_at("dop_dest", "DZ"):
		return air["dz"] if air["dz"] != null else air["base"]
	var all: Array = MapLayout.LANDING_ZONES
	if n < 0 or n >= all.size():
		return air["base"]
	return Vector3(all[n]["center"].x, 0.0, all[n]["center"].y)


## Some radio is on.
func on_air() -> bool:
	return RADIOS.keys().any(func(k: String) -> bool: return at(k + "_mode") > 0)


func _dark_if(x: float, seen: bool) -> float:
	return x if seen else -1.0


func _readings(dt: float) -> void:
	var v := val
	v["app_rpm"] = apu
	var lb := float(air["fuel_kg"]) * LB
	var gens := maxf(gen.count(true), 1.0)
	for e: int in E:
		var n := str(e + 1)
		var T := eng[e]
		v["rpm" + n] = T.rpm
		follow("tit" + n, T.tit / 100.0 if dc else 0.0, dt, 0.4)
		v["tq" + n] = T.torque if ac else 0.0
		v["ff" + n] = T.flow if ac else 0.0
		follow("oilt" + n, T.oil_c if dc else -50.0, dt, 0.5)
		follow("oilp" + n, T.oil_psi if dc else 0.0, dt, 0.5)
		follow("oilq" + n, T.oil_gal if dc else 0.0, dt, 0.6)
		follow("fuel" + n, lb / 4000.0 if ac and not is_at("fuel_test", "TEST") else 0.0, dt, 0.6)
	for k in 5:
		follow("amps%d" % k, 150.0 / gens if gen[k] and gens > 1.0 else (90.0 if gen[k] else 0.0), dt, 0.4)
	v["fuel_tot"] = roundf(lb / 10.0) * 10.0
	follow("util", 3.0 if util and dc else 0.0, dt, 0.5)
	follow("boos", 3.0 if booster and dc else 0.0, dt, 0.5)
	follow("aux", 2.95 if aux else 0.0, dt, 0.5)
	follow("brakep", 3.0 if (util or aux) and dc else (1.6 if at("pbrake") == 1 and dc else 0.0), dt, 0.5)
	follow("flap", float(air["flap"]) * 100.0 if dc else 0.0, dt, 0.3)
	follow("trim_e", clampf(-float(air["fpm"]) / 800.0 + (float(air["flap"]) - 0.2) * 3.0, -5.5, 5.5) if dc else 0.0, dt, 2.0)
	follow("cargo", float(air["cargo_kg"]) * LB / 1000.0 if dc else 0.0, dt, 0.5)
	follow("cabin", float(air["alt"]) / 1000.0 * (0.3 if is_at("acon", "AUTO") and air_ok and not air["ramp"] and not air["doors"] else 1.0), dt, 6.0)
	v["oat"] = float(air["oat"]) - float(air["alt"]) * 0.00198
	# flight instruments: air data needs no electricity
	v["ias"] = float(air["ias"])
	v["alt"] = float(air["alt"]) + (knob("p_baro_set") - 0.5) * 1000.0
	v["baro"] = roundf(2992.0 + (knob("p_baro_set") - 0.5) * 100.0)
	follow("vvi", clampf(float(air["fpm"]) / 1000.0, -6.0, 6.0), dt, 0.6)
	v["slip"] = clampf(float(air["slip"]), -1.0, 1.0)
	follow("turn", clampf(float(air["yaw_rate"]) / 1.5, -2.0, 2.0) if dc else 0.0, dt, 0.3)
	var up := gyro > 6.0
	v["att_flag"] = 0.0 if ac and up else 1.0
	v["hsi_flag"] = 0.0 if ac and gyro > 3.0 else 1.0
	if ac:
		var settle := clampf(gyro / 6.0, 0.0, 1.0)
		v["_pitch"] = lerpf(v.get("_pitch", 12.0), float(air["pitch"]), settle)
		v["_roll"] = lerpf(v.get("_roll", 18.0), float(air["bank"]), settle)
		v["hsi_card"] = float(air["hdg"])
	else:
		v["_pitch"] = move_toward(v.get("_pitch", 12.0), 12.0, dt * 2.0)
		v["_roll"] = move_toward(v.get("_roll", 18.0), 18.0, dt * 2.0)
	v["pitch"] = float(v["_pitch"]) + (knob("adi_pitch") - 0.5) * 20.0
	v["roll"] = float(v["_roll"]) + (knob("adi_roll") - 0.5) * 20.0
	v["mag_hdg"] = float(air["hdg"])
	var card: float = v.get("hsi_card", 0.0)
	var home: Array = to_place(air["base"])
	var there: Array = to_place(goal())
	var nav := nav_up()
	_swing("brg2", float(there[0]) - card if nav else 270.0, dt)
	for sd: String in ["p", "c"]:
		var beacon := _tacan() if is_at(sd + "_n1sel", "TCN") else _adf()
		_swing(sd + "_brg1", float(home[0]) - card if beacon else 90.0, dt)
		if at(sd + "_hdgset") == 0: hold_hdg = float(air["hdg"])
		var bar := 1.0                        # out of sight at the edge
		if ac and up:
			match at(sd + "_bar"):
				0: bar = steer(hold_hdg) * 0.72
				1: bar = steer(home[0]) * 0.72 if _tacan() and not air["on_ground"] else 1.0
				2: bar = steer(there[0]) * 0.72 if nav and not air["on_ground"] else 1.0
		follow(sd + "_cmd", bar, dt, 0.3)
		var ra: bool = ac and at(sd + "_ra_lo") > 0 and float(air["agl"]) < 1500.0
		follow("ralt" if sd == "p" else "c_ralt", clampf(float(air["agl"]), 0.0, 1500.0) if ra else 0.0, dt, 0.25)
	# the navigation computer's lit figures
	var vel: Vector3 = air["vel"]
	var kt: float = Vector2(vel.x, vel.z).length() * 1.944
	var test := ac and is_at("dop_mode", "TEST")
	var seen := (nav or test) and knob("dop_dim") > 0.05
	v["dop_brg"] = _dark_if(888.0 if test else roundf(there[0]), seen)
	v["dop_km"] = _dark_if(888.0 if test else minf(roundf(float(there[1]) / 100.0), 999.0), seen)
	v["dop_kt"] = _dark_if(888.0 if test else roundf(kt), seen)
	v["dop_trk"] = _dark_if(888.0 if test else roundf(fposmod(rad_to_deg(atan2(vel.x, -vel.z)), 360.0) if kt > 5.0 else float(air["hdg"])), seen)
	v["tcn_km"] = _dark_if(minf(roundf(float(home[1]) / 100.0), 999.0), _tacan() and is_at("tcn_mode", "T/R"))
	v["tcn_ch"] = tacan_channel()
	v["adf_khz"] = adf_khz()
	for id: String in RADIOS:
		v[id + "_khz"] = (int(RADIOS[id][0]) + at(id + "_mhz")) * 1000 + at(id + "_dec") * int(RADIOS[id][1])
	var sec := fposmod(Time.get_unix_time_from_system(), 60.0)
	v["clk_m"] = float(air["minute"]) + floorf(sec) / 60.0
	v["clk_h"] = fmod(float(air["hour"]) + float(air["minute"]) / 60.0, 12.0)


## A bearing needle turns the short way.
func _swing(id: String, to: float, dt: float) -> void:
	var x: float = val.get(id, 90.0)
	val[id] = fposmod(x + wrapf(to - x, -180.0, 180.0) * (1.0 - exp(-dt / 0.35)), 360.0)


func circuits() -> Array:
	var p := (1.0 if ac else 0.6) if dc else 0.0
	return [0.0, knob("lt_pilot") * p, knob("lt_cplt") * p, knob("lt_centre") * p, knob("lt_cons") * p, knob("lt_over") * p, 0.0]


func flood() -> Vector3:
	if not dc:
		return Vector3.ZERO
	var x := Vector3(0.12, 0.13, 0.12) * knob("lt_flood")
	if is_at("dome", "WHITE"): x += Vector3(0.24, 0.23, 0.21)
	elif is_at("dome", "RED"): x += Vector3(0.10, 0.02, 0.015)
	return x


## What the ear hears: loop -> 0..1.
func hum() -> Dictionary:
	return {"apu": apu / 100.0}
