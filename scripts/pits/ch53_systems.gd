class_name Ch53Systems
extends PitSystems
## The CH-53G's cockpit: stored pressure starts the APP, a small turbine that turns the accessory
## gearbox, and with it both generators, the utility pump that feeds the starters and the two servo
## stages, all before a rotor blade moves. Then the rotor brake comes off and two T64 engines are
## started with a button and a speed control lever each. Once the rotor turns the gearbox itself the
## APP can stop. No flight manual was to be had: the order follows what is generally known of the
## CH-53A/D, numbers are rounded, long waits shortened.

const NDB_KHZ := 602                      # the base's beacon
const TACAN := 26                         # and channel 26X
const APP_FULL := 95.0
const RADIOS := {"uhf": [225, 25], "vhf": [116, 25], "fm": [26, 50], "fm2": [26, 50], "hf": [2, 50]}      # first MHz, kHz a click

var batt := 1.0
var ac := false                           # a generator, or the ground cart
var gen := [false, false]
var ext := false
var accu := 1.0                           # pressure stored for the APP's starter
var app := 0.0                            # per cent
var app_lit := false
var geared := false                       # something turns the accessory gearbox
var util := false
var servo := [false, false]
var braked := true                        # the rotor brake holds the rotor
var eng: Array[PitTurbine] = [PitTurbine.new(), PitTurbine.new()]
var gyro := 0.0
var dop := 0.0                            # seconds the Doppler has run
var beep := [0.0, 0.0]                    # speed trim, per cent
var hold_hdg := 0.0
var hold_ft := 0.0
var warn := {}
var _said := {}
var _fire_was := 1
var _jump_was := 1
var _rel_was := 0
var _ramp_seen := false                   # as the aircraft had it at the last step
var _hook_was := false
var _heat := 0.0


func _init() -> void:
	for e in eng:
		e.idle = 58.0
		e.light_at = 14.0
		e.cut_out = 50.0
		e.idle_np = 50.0
		e.hot = 980.0


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["PARKING BRAKE, under the engine gauges: pull it out", "pbrake", 1, ""],
		["Overhead. ROTOR BRAKE: pull it down, ON", "rbrake", 1, ""],
		["Overhead. BATTERY: ON", "batt", 1, ""],
		["Hold CAUTION PANEL TEST: every capsule lights", "ca_test", 0, "did"],
		["Hold FIRE DETECT TEST: both fire handles light", "fire_test", 0, "did"],
		["Press MASTER CAUTION to answer it", "p_mc", 1, "caution"],
		["Console. ANTI-COLLISION lights: ON", "anti", 0, ""],
		["APP: hold START until it lights, it stays at RUN by itself. Wait for 95 %", "app", 2, "app"],
		["GENERATOR 1: ON", "gen1", 1, ""],
		["GENERATOR 2: ON", "gen2", 1, ""],
		["AFCS 1: press it", "afcs1", 1, ""],
		["AFCS 2: press it", "afcs2", 1, ""],
		["DOPPLER NAVIGATOR: ON", "dop_mode", 2, ""],
		["FUEL SELECTOR 1: DIRECT", "fsel1", 1, ""],
		["FUEL SELECTOR 2: DIRECT", "fsel2", 1, ""],
		["BOOST PUMP 1: ON", "pump1", 1, ""],
		["BOOST PUMP 2: ON", "pump2", 1, ""],
		["IGNITION: NORMAL", "ign", 1, ""],
		["ROTOR BRAKE: push it up, OFF", "rbrake", 0, ""],
		["START 1: press it, the starter turns the engine. Wait for 14 % NG", "st1", 1, "spin1"],
		["SPEED CONTROL LEVER 1: GROUND IDLE. It lights, wait for 55 % NG", "scl1", 1, "idle1"],
		["START 2: press it. Wait for 14 % NG", "st2", 1, "spin2"],
		["SPEED CONTROL LEVER 2: GROUND IDLE. Wait for 55 % NG", "scl2", 1, "idle2"],
		["SPEED CONTROL LEVER 1: MAX GOV", "scl1", 3, ""],
		["SPEED CONTROL LEVER 2: MAX GOV. Wait for 100 % rotor", "scl2", 3, "rotor"],
		["APP: OFF, the rotor turns the accessory gearbox now", "app", 0, ""],
		["PITOT HEAT: ON", "pitot", 1, ""],
		["Radar altimeter: LOW SET to 50", "p_ra_lo", 1, ""],
		["TACAN: T/R, the single needle points to the base", "tcn_mode", 2, ""],
		["UHF RADIO: T/R", "uhf_mode", 1, ""],
		["PARKING BRAKE: push it in", "pbrake", 0, ""],
		["Press MASTER CAUTION once more", "p_mc", 1, "caution"],
	]


func ready_words() -> String:
	return "READY. The rotor is at 100 % and both generators are on."


func step_done(key: String) -> bool:
	var e := 1 if key.ends_with("2") else 0
	match key:
		"caution": return dc and not _master
		"app": return app > 99.0
		"spin1", "spin2": return eng[e].driving() or eng[e].starter and eng[e].ng > 14.0
		"idle1", "idle2": return eng[e].driving()
		"rotor": return float(air["rpm"]) > 0.97 and at("scl2") == 3
	return false


func step_note(key: String) -> String:
	match key:
		"app": return "   %d %%" % roundi(app) if app > 1.0 else ""
		"spin1", "idle1": return "   NG %d %%" % roundi(eng[0].ng) if eng[0].ng > 1.0 else ""
		"spin2", "idle2": return "   NG %d %%" % roundi(eng[1].ng) if eng[1].ng > 1.0 else ""
		"rotor": return "   %d %%" % roundi(float(air["rpm"]) * 100.0)
	return ""


func cold() -> void:
	super()
	dc = false; ac = false; ext = false; gen = [false, false]; geared = false; util = false; servo = [false, false]
	batt = 1.0; accu = 1.0; app = 0.0; app_lit = false; gyro = 0.0; dop = 0.0; braked = true; beep = [0.0, 0.0]; _heat = float(air["oat"])
	for e in eng:
		e.cold(float(air["oat"]))
	_ramp_seen = air["ramp"]
	put("ramp", "OPEN" if _ramp_seen else "CLOSED")
	_rel_was = 0
	_said.clear()
	warn.clear()


const FLYING := {"pbrake": "OFF", "rbrake": "OFF", "batt": "ON", "app": "OFF", "gen1": "ON", "gen2": "ON", "ext": "OFF", "anti": "ON", "afcs1": 1, "afcs2": 1, "servo": "BOTH",
	"dop_mode": "ON", "fsel1": "DIRECT", "fsel2": "DIRECT", "pump1": "ON", "pump2": "ON", "ign": "NORM", "scl1": "MAX GOV", "scl2": "MAX GOV", "pitot": "ON", "tcn_mode": "T/R",
	"uhf_mode": "T/R", "vhf_mode": "T/R", "fm_mode": "T/R", "adf_mode": "ADF", "fire_t1": "IN", "fire_t2": "IN", "hook_emer": "OFF"}


func quick_start(rotor: float) -> void:
	for id: String in FLYING:
		put(id, FLYING[id])
	for sd: String in ["p", "c"]:
		if at(sd + "_ra_lo") == 0: put(sd + "_ra_lo", 1)
	for e in 2:
		if (air["engine_ok"] as Array)[e]:
			eng[e].set_running(rotor)
	gyro = 30.0
	dop = 30.0
	beep = [0.0, 0.0]
	batt = maxf(batt, 0.8)
	if air["night"]:
		for id: String in ["lt_pilot", "lt_cplt", "lt_centre", "lt_cons", "lt_over"]:
			if knob(id) < 0.1:
				put(id, 0.55)


func quick_stop() -> void:
	for id: String in ["scl1", "scl2"]: put(id, "SHUT OFF")


# --- what the MENU's own buttons do to the switches -------------------------------------------------------
func set_lights(yes: bool, dark: bool) -> void:
	put("anti", "ON" if yes else "OFF")
	put("lt_pos", "BRT" if yes and dark else "OFF")


func set_landing(yes: bool) -> void:
	put("ldg", "ON" if yes else "OFF")
	if not yes: put("ldg_sw", "OFF")


func unsteady() -> String:
	return "AFCS is off: nothing steadies the aircraft"


# --- buttons ---------------------------------------------------------------------------------------------
func press(id: String) -> void:
	match id:
		"p_mc", "c_mc": reset_master()
		"st1", "st2": _start(int(id.right(1)) - 1)
		"abort1", "abort2": eng[int(id.right(1)) - 1].starter = false
		"af_hdg", "p_hdgset", "c_hdgset": hold_hdg = float(air["hdg"])
		"af_alt": hold_ft = roundf(float(air["alt"]) / 10.0) * 10.0
		"af_hov":
			if not stab_ok: say("HOVER: AFCS 1 or 2 has to work first")
			elif not air["on_ground"]: asks.append("hover")
			else: say("HOVER: only in the air")
		"hook_rel":
			if not dc or not is_at("hook_m", "ARM"): say("CARGO RELEASE: MASTER to ARM first")
			else: _drop_load(1)


func _start(e: int) -> void:
	var n := str(e + 1)
	if not dc: say("START: no electrical power. BATTERY to ON")
	elif not util: say("START: the starters are hydraulic. The APP has to run first")
	elif not on_ign(): say("START: IGNITION to NORMAL first")
	elif at("scl" + n) > 0 and not eng[e].lit: say("START: lever %s to SHUT OFF first, fuel comes at 14 %% NG" % n)
	elif not eng[e].driving():
		eng[e].starter = true
		sounds.append("relay")


func on_ign() -> bool:
	return is_at("ign", "NORM")


## times: the hook asks for a second press with a load high up; the emergency lever does not.
func _drop_load(times: int) -> void:
	if float(air["hook_kg"]) < 50.0:
		say("CARGO HOOK: nothing hangs on it")
		return
	for k in times: asks.append("release")


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_power(dt)
	_app(dt)
	_pressure(dt)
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


## The gearbox behind the rotor head that turns pumps and generators: the APP drives it, or the rotor.
func _power(dt: float) -> void:
	var nr: float = air["rpm"]
	var there: bool = float(air["xmsn"]) > 0.0
	geared = there and (app > APP_FULL or nr > 0.3)
	ext = on("ext") and air["at_base"] and air["on_ground"]
	_hint("cart", on("ext") and not ext, "EXTERNAL POWER: the cart stands at the base")
	for e in 2:
		gen[e] = on("gen%d" % (e + 1)) and there and (app > APP_FULL or nr > 0.85)
	ac = gen[0] or gen[1] or ext
	var battery := on("batt") and batt > 0.02
	if ac and on("batt"):
		batt = minf(1.0, batt + dt / 300.0)
	elif battery and not ac:
		batt = maxf(0.0, batt - dt / 600.0)
	dc = battery or ac


func _app(dt: float) -> void:
	var start := is_at("app", "START")
	_hint("appdc", start and not dc, "APP: no power. BATTERY to ON")
	_hint("appp", start and dc and accu < 0.5 and not app_lit, "APP: the start pressure is used up, the crew chief pumps it up again")
	_hint("appslow", is_at("app", "RUN") and dc and app < 5.0 and not app_lit and t - float(_said.get("_run_t", t)) > 3.0, "APP at RUN: now hold START for a moment")
	if not is_at("app", "RUN"): _said.erase("_run_t")
	elif not _said.has("_run_t"): _said["_run_t"] = t
	var want: bool = not is_at("app", "OFF") and dc and float(air["fuel_kg"]) > 0.0 and not air["crashed"]
	if start and want and not app_lit and accu >= 0.5:
		app_lit = true
		accu = 0.0
		sounds.append("relay")
	if want and app_lit:
		var was := app
		app = minf(100.0, app + dt * (9.0 if app < 20.0 else 14.0))
		if was < 20.0 and app >= 20.0: sounds.append("light")
	else:
		app_lit = false
		app = maxf(0.0, app - dt * 14.0)


func _pressure(dt: float) -> void:
	var lines: Array = air["hyd"]
	util = geared
	accu = minf(1.0, accu + dt * (0.2 if util else 0.03))
	for e in 2:
		servo[e] = lines[e] and geared and not is_at("servo", "1ST OFF" if e == 0 else "2ND OFF")


## Fuel at an engine: its selector takes it from its own tank or the other's, that tank's pump presses it.
func fuel_at(e: int) -> bool:
	var sel := at("fsel%d" % (e + 1))
	return dc and sel > 0 and float(air["fuel_kg"]) > 0.0 and on("pump%d" % ((e if sel == 1 else 1 - e) + 1))


func _engines(dt: float) -> void:
	var nr: float = air["rpm"]
	governor = 0.0
	var pulling := 0
	for e in 2:
		if eng[e].driving(): pulling += 1
	# the brake holds the rotor against one or two engines at idle, but cannot catch a turning one
	if on("rbrake") and nr > 0.4:
		put("rbrake", "OFF")
		say("ROTOR BRAKE: the rotor turns too fast, it lets go")
	braked = on("rbrake")
	for e in 2:
		var n := str(e + 1)
		var lever := at("scl" + n)
		var ok: bool = (air["engine_ok"] as Array)[e] and not air["crashed"]
		# a running engine sucks its fuel up by itself; to light one takes the pump
		var fuel: bool = ok and float(air["fuel_kg"]) > 0.0 and at("fire_t" + n) == 0 and at("fsel" + n) > 0 and (eng[e].lit or fuel_at(e))
		_hint("early" + n, lever > 0 and not eng[e].lit and not eng[e].starter and eng[e].ng < 4.0 and ok, "ENGINE %s: press START first, then give it fuel with the lever" % n)
		_hint("nofuel" + n, lever > 0 and eng[e].starter and not eng[e].lit and not fuel, "No fuel pressure: FUEL SELECTOR to DIRECT, BOOST PUMP to ON")
		var load := float(air["collective"]) * (1.0 if pulling > 1 else 1.7)
		match eng[e].step(dt, util and dc, on_ign() and dc and eng[e].starter, fuel, mini(lever, 2), load if lever >= 2 else 0.0, nr, air["oat"]):
			"light":
				sounds.append("light")
				if eng[e].cooked: say("HOT START No. %s: too little air. Wait for 14 %% NG next time" % n)
			"out":
				if not air["on_ground"] and lever > 0: say("ENGINE %s OUT" % n)
		if dc and lever >= 2:                     # the trim on the collective
			if at("beep" + n) == 0: beep[e] = minf(3.0, float(beep[e]) + dt * 1.5)
			elif at("beep" + n) == 2: beep[e] = maxf(-4.0, float(beep[e]) - dt * 1.5)
		share[e] = 0.0
		if eng[e].driving():
			governor = maxf(governor, [0.0, 0.50, 0.95, 1.0][lever] + (float(beep[e]) * 0.01 if lever >= 2 else 0.0))
			if lever >= 2: share[e] = 0.96 if on("ice" + n) and dc else 1.0
	_hint("brk", braked and governor > 0.9, "ROTOR BRAKE is ON: levers back to GROUND IDLE, then let it go")
	running = pulling > 0 and not braked
	if governor < 0.6 and running:                # at ground idle they turn the rotor slowly
		for e in 2: share[e] = 1.0 if eng[e].driving() else 0.0


func _controls() -> void:
	stab_ok = dc and (held("afcs1") and servo[0] or held("afcs2") and servo[1])
	boost = 1.0 if servo[0] and servo[1] else (0.8 if servo[0] or servo[1] else 0.5)
	_hint("servo", not air["on_ground"] and not servo[0] and not servo[1], "NO PRESSURE in either servo stage: the controls are heavy")


func _avionics(dt: float) -> void:
	gyro = minf(gyro + dt, 60.0) if ac else maxf(gyro - dt * 0.3, 0.0)
	dop = minf(dop + dt, 60.0) if ac and is_at("dop_mode", "ON") else 0.0
	# fire bottles: the switch fires one into the engine whose handle is out
	var fx := at("fire_ext")
	if fx != 1 and _fire_was == 1:
		if not dc: say("FIRE BOTTLE: no power")
		elif at("fire_t1") + at("fire_t2") == 0: say("FIRE BOTTLE: pull the burning engine's FIRE handle first")
		else: asks.append("bottle")
	_fire_was = fx
	nav_lights = dc and (on("anti") or not is_at("lt_pos", "OFF"))
	landing_light = dc and (on("ldg") or on("ldg_sw"))
	# the ramp: its switch moves it, and follows when the crew or the MENU did
	var open: bool = air["ramp"]
	if open != _ramp_seen:
		put("ramp", "OPEN" if open else "CLOSED")
		_said.erase("_ramp")
	elif is_at("ramp", "OPEN") != open:
		if not _said.has("_ramp"):
			asks.append("door_rear")
			_said["_ramp"] = true
	else:
		_said.erase("_ramp")
	_ramp_seen = open
	var rel := at("hook_emer")
	if rel == 1 and _rel_was == 0: _drop_load(2)
	_rel_was = rel
	_hint("bell", on("bell") and dc, "ALARM BELL rings in the hold")
	var j := at("jump")
	if j != _jump_was and dc and j != 1: say("HOLD: the %s light is on" % ("GREEN" if j == 0 else "RED"))
	_jump_was = j
	_hint("alt", held("af_alt") and dc and not air["on_ground"] and absf(float(air["alt"]) - hold_ft) > 100.0, "ALTITUDE: 100 feet off the height you set")


func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var nr: float = air["rpm"]
	var hurt: Array = air["engine_hurt"]
	var low := float(air["fuel_kg"]) < float(air["fuel_full"]) * 0.2
	var c := {}
	for e in 2:
		var n := str(e + 1)
		c["ENG_%s_OIL" % n] = eng[e].oil_psi < 20.0
		c["ENG_%s_CHIP" % n] = hurt[e]
		c["FUEL_%s_LOW" % n] = low
		c["FUEL_%s_PRESS" % n] = not fuel_at(e)
		c["GEN_%s" % n] = not gen[e]
		c["RECT_%s" % n] = not ac
		c["AFCS_%s" % n] = not (dc and held("afcs" + n) and servo[e])
	c["1ST_STG_SERVO"] = not servo[0]
	c["2ND_STG_SERVO"] = not servo[1]
	c["UTILITY_HYD"] = not util
	c["MGB_OIL_PRESS"] = nr < 0.3 or air["xmsn_dry"]
	c["MGB_OIL_HOT"] = air["xmsn_dry"]
	c["MGB_CHIP"] = float(air["xmsn"]) < 0.6
	c["TGB_CHIP"] = float(air["tail"]) < 0.6
	c["BATTERY_LOW"] = batt < 0.3
	c["PITOT_HEAT"] = not on("pitot") and not air["on_ground"]
	warn = c.duplicate()
	# these only tell, they do not call the master caution
	c["APP_ON"] = app > APP_FULL
	c["ROTOR_BRAKE"] = braked
	c["PARK_BRAKE"] = at("pbrake") == 1
	c["RAMP_OPEN"] = air["ramp"]
	c["HOOK_OPEN"] = is_at("hook_emer", "RELEASE")
	c["NO_1_ANTI_ICE"] = on("ice1")
	c["NO_2_ANTI_ICE"] = on("ice2")
	var test := is_at("ca_test", "TEST") and dc
	var bright := 1.0 if is_at("ca_dim", "BRT") else 0.4
	for id: String in items:
		if id.begins_with("C_"):
			lit[id] = bright if dc and (test or c.get(id.substr(2), false)) else 0.0
	_lamp("MC", master_caution(warn, dc) or test)
	var fires: Array = air["fire"]
	var ft := is_at("fire_test", "TEST")
	_lamp("T1", dc and (fires[0] or ft))
	_lamp("T2", dc and (fires[1] or ft))
	for sd: String in ["p", "c"]:
		_lamp(sd + "_FIRE", dc and (fires[0] or fires[1] or ft))
		_lamp(sd + "_LO", ac and at(sd + "_ra_lo") > 0 and not air["on_ground"] and float(air["agl"]) < [0.0, 50.0, 100.0, 200.0][at(sd + "_ra_lo")])
	for n: String in ["1", "2"]:
		_lamp("ST" + n, dc and eng[int(n) - 1].starter)
		_lamp("PUMP" + n, fuel_at(int(n) - 1))
		_lamp("SERVO" + n, dc and servo[int(n) - 1])
		_lamp("AF_" + n, dc and held("afcs" + n))
	_lamp("AF_HDG", dc and held("af_hdg"))
	_lamp("AF_ALT", dc and held("af_alt"))
	_lamp("AF_HOV", dc and air.get("hover", false))
	_lamp("HOOK_ARM", dc and is_at("hook_m", "ARM"))
	_lamp("HOOK_LOAD", dc and float(air["hook_kg"]) > 50.0)
	_lamp("OV_RAMP", dc and air["ramp"])
	_lamp("OV_BRAKE", dc and braked)
	_lamp("ACCU", dc and accu >= 0.5)
	_lamp("MB", dc and Vector2(float(air["pos"].x) - float(air["base"].x), float(air["pos"].z) - float(air["base"].z)).length() < 150.0 and not air["on_ground"] and knob("mb_vol") > 0.05)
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


## The Doppler knows where it is once it has settled.
func nav_up() -> bool:
	return dop > 3.0


## The place on the Doppler's knob: 0 is the base, then the landing zones.
func goal() -> Vector3:
	var n := at("dop_dest") - 1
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
	var nr := float(air["rpm"]) * 100.0
	var v := val
	v["nr"] = nr
	v["app_rpm"] = app
	var pulling := share[0] + share[1]
	var lb := float(air["fuel_kg"]) * LB
	for e in 2:
		var n := str(e + 1)
		var T := eng[e]
		v["ng" + n] = T.ng
		v["np" + n] = T.np
		follow("t5" + n, T.tgt * 0.92 / 100.0 if dc else 0.0, dt, 0.4)
		follow("oilp" + n, T.oil_psi * 0.95 if dc else 0.0, dt, 0.5)
		follow("oilt" + n, T.oil_c if dc else -50.0, dt, 0.5)
		var tq := (12.0 + 78.0 * float(air.get("pull", air["collective"]))) * minf(2.0 / maxf(pulling, 1.0), 1.7) * share[e] if governor > 0.9 else (6.0 if T.driving() else 0.0)
		follow("tq" + n, tq * clampf(nr / 90.0, 0.0, 1.0) if ac else 0.0, dt, 0.35)
		follow("hyd" + n, (3.0 if servo[e] else 0.0) if dc else 0.0, dt, 0.5)
		follow("fuel" + n, lb / 2000.0 if ac and not is_at("fuel_test", "TEST") else 0.0, dt, 0.6)
	v["fuel_tot"] = roundf(lb / 10.0) * 10.0
	follow("hydu", 3.05 if util and dc else 0.0, dt, 0.5)
	follow("hook", float(air["hook_kg"]) * LB / 1000.0 if ac else 0.0, dt, 0.5)
	var dry: bool = air["xmsn_dry"]
	follow("xm_psi", ((6.0 if dry else 52.0) * clampf(nr / 60.0, 0.0, 1.0)) if ac else 0.0, dt, 0.6)
	_heat = lerpf(_heat, (150.0 if dry else 84.0) if nr > 30.0 else float(air["oat"]), 1.0 - exp(-dt / 60.0))
	follow("xm_c", _heat if ac else -50.0, dt, 0.6)
	# flight instruments: air data needs no electricity
	v["ias"] = float(air["ias"])
	v["alt"] = float(air["alt"]) + (knob("p_baro_set") - 0.5) * 1000.0
	v["baro"] = roundf(2992.0 + (knob("p_baro_set") - 0.5) * 100.0)
	follow("vvi", clampf(float(air["fpm"]) / 1000.0, -3.0, 3.0), dt, 0.6)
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
		var bar := 1.0                        # out of sight at the edge
		if ac and up:
			match at(sd + "_bar"):
				0: bar = steer(hold_hdg) * 0.72
				1: bar = steer(home[0]) * 0.72 if _tacan() and not air["on_ground"] else 1.0
				2: bar = steer(there[0]) * 0.72 if nav and not air["on_ground"] else 1.0
		follow(sd + "_cmd", bar, dt, 0.3)
		var ra: bool = ac and at(sd + "_ra_lo") > 0 and float(air["agl"]) < 1500.0
		follow("ralt" if sd == "p" else "c_ralt", clampf(float(air["agl"]), 0.0, 1500.0) if ra else 0.0, dt, 0.25)
	# the Doppler's lit figures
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
	var x := Vector3(0.10, 0.03, 0.02) * knob("lt_flood")
	if is_at("dome", "WHITE"): x += Vector3(0.30, 0.29, 0.26) * knob("lt_dome")
	elif is_at("dome", "RED"): x += Vector3(0.12, 0.02, 0.015) * knob("lt_dome")
	return x


## What the ear hears: loop -> 0..1.
func hum() -> Dictionary:
	return {"apu": app / 100.0}
