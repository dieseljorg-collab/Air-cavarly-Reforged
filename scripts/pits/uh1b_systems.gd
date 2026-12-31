class_name Uh1bSystems
extends PitSystems
## The UH-1H's cockpit: one T53 engine started off the battery with a trigger and a twist throttle on
## the collective, two generators, inverters for the gyros and gauges, one hydraulic system, warnings,
## radios for finding the way home, lights and the armament panel. The order of things follows the
## aircraft's public operator's manual (TM 55-1520-210-10); numbers are rounded, long waits shortened.

const VOR_10KHZ := 11230.0                # the base's radio aids: 112.30 MHz ...
const NDB_KHZ := 602.0                    # ... and 602 kHz
const RPM_100 := 6600.0
const NR_100 := 324.0

var batt := 1.0                           # charge, 0..1
var ac := false                           # an inverter gives 115 volts
var main_gen := false
var stby_gen := false
var ness := false                         # the non-essential bus is alive
var eng := PitTurbine.new()
var gyro := 0.0                           # seconds the attitude and compass gyros have run
var beep := RPM_100                       # engine speed the governor is set for
var drift := 0.0                          # degrees the compass card has wandered off
var light_out := true                     # the landing light is swung out
var _thr_was := 0
var _idle_ok := -99.0                     # when the idle stop was last released
var _early := false                       # the starter was let go too soon
var _said := {}
var _spare: Array[String] = []


func _init() -> void:
	eng.idle = 70.0
	eng.idle_np = 58.0
	eng.light_at = 0.0                    # it lights whenever it turns; too much throttle is what burns it
	eng.cut_out = 999.0                   # the crew lets go of the trigger, nothing does it for them
	eng.hot = 1120.0
	val = {"brg1": 90.0, "brg2": 90.0}


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Overhead. ANTI COLL lights: ON", "lt_anti", 1, ""],
		["INVTR: OFF for the start", "invtr", 1, ""],
		["MAIN GEN: ON, its cover down", "main_gen", 2, ""],
		["VM knob: ESS BUS", "vm", 3, ""],
		["NON-ESS BUS: NORMAL", "ness", 0, ""],
		["STARTER GEN: START", "st_gen", 0, ""],
		["BAT: ON. The voltmeter shows about 24", "batt", 1, ""],
		["FIRE DETECTOR TEST: hold it, the red FIRE light comes on", "fire_test", 0, "did"],
		["Pedestal. GOV: AUTO", "gov", 0, ""],
		["DE-ICE: OFF", "deice", 1, ""],
		["MAIN FUEL: ON, listen for the boost pumps", "main_fuel", 0, ""],
		["START FUEL: ON", "start_fuel", 0, ""],
		["CAUTION panel: hold TEST, every light comes on", "ca_test", 2, "did"],
		["CAUTION panel: RESET puts MASTER CAUTION out", "ca_test", 0, "caution"],
		["HYD CONT: ON", "hyd", 0, ""],
		["FORCE TRIM: ON", "ftrim", 0, ""],
		["CHIP DET: BOTH", "chip", 1, ""],
		["ENGINE IGNITION key: ON", "ign_key", 1, ""],
		["THROTTLE, the collective's twist grip: START", "throttle", 1, ""],
		["Pull the START TRIGGER under the collective's box", "starter", 1, "spin"],
		["Wait for 40 % on GAS PROD, then START FUEL: OFF", "start_fuel", 1, "lit"],
		["START TRIGGER: let it go", "starter", 0, ""],
		["THROTTLE: IDLE. Wait for 70 % on GAS PROD", "throttle", 2, "idle"],
		["INVTR: MAIN ON, the gyros and gauges wake up", "invtr", 2, ""],
		["STARTER GEN: STBY GEN", "st_gen", 1, ""],
		["NAV-COMM radio: PWR", "nav_pwr", 1, ""],
		["ADF: on, needle 1 points to the base", "adf_mode", 1, ""],
		["Radar altimeter: LO SET to 50", "ra_lo", 1, ""],
		["THROTTLE: FULL. Wait for 6600 on the big tachometer", "throttle", 3, "rotor"],
		["PITOT HTR: ON", "pitot", 1, ""],
		["CAUTION panel: RESET once more", "ca_test", 0, "caution"],
		["ARMAMENT switch: ARMED, when you are going to need it", "arm", 0, ""],
	]


func ready_words() -> String:
	return "READY. 6600 RPM, both generators on, weapons armed."


func step_done(key: String) -> bool:
	match key:
		"caution": return dc and not _master
		"spin": return eng.lit or eng.driving()
		"lit": return eng.ng >= 40.0 and at("start_fuel") == 1
		"idle": return eng.ng > 67.0 and at("throttle") >= 2
		"rotor": return float(air["rpm"]) > 0.97 and at("throttle") == 3
	return false


func step_note(key: String) -> String:
	match key:
		"spin", "lit", "idle": return "   %d %%" % roundi(eng.ng) if eng.ng > 1.0 else ""
		"rotor": return "   %d" % (roundi(float(air["rpm"]) * RPM_100 / 50.0) * 50)
	return ""


func cold() -> void:
	super()
	dc = false; ac = false; main_gen = false; stby_gen = false; ness = false
	batt = 1.0; gyro = 0.0; beep = RPM_100; drift = 0.0; light_out = true
	eng.cold(float(air["oat"]))
	_thr_was = 0
	_early = false
	_said.clear()


const FLYING := {"lt_anti": "ON", "invtr": "MAIN ON", "main_gen": "ON", "vm": 3, "ness": "NORMAL", "st_gen": "STBY GEN", "batt": "ON", "fire_test": 1, "gov": "AUTO", "deice": "OFF",
	"main_fuel": "ON", "start_fuel": "OFF", "ca_test": 1, "hyd": "ON", "ftrim": "ON", "chip": "BOTH", "ign_key": "ON", "throttle": "FULL", "starter": "OFF", "nav_pwr": "PWR", "adf_mode": "ADF",
	"pitot": "ON", "arm": "ARMED", "uhf_pwr": "T/R", "fm_mode": "T/R", "vhf_pwr": "PWR", "iff_master": "NORM", "low_audio": "AUDIO"}


func quick_start(rotor: float) -> void:
	for id: String in FLYING:
		put(id, FLYING[id])
	for id: String in items:                      # no breaker stays out
		if items[id]["kind"] == "breaker": put(id, 1.0)
	if at("ra_lo") == 0: put("ra_lo", 1)
	_thr_was = 3
	if (air["engine_ok"] as Array)[0]:
		eng.set_running(rotor)
	gyro = 30.0
	drift = 0.0
	beep = RPM_100
	batt = maxf(batt, 0.8)
	if air["night"]:
		for id: String in ["lt_pilot", "lt_cplt", "lt_engine", "lt_console", "lt_ped"]:
			if knob(id) < 0.1:
				put(id, 0.55)


func quick_stop() -> void:
	put("throttle", "OFF")
	_thr_was = 0


# --- what the MENU's own buttons do to the switches -------------------------------------------------------
func set_lights(yes: bool, dark: bool) -> void:
	put("lt_anti", "ON" if yes else "OFF")
	put("lt_pos", "STEADY" if yes and dark else "OFF")


func set_landing(yes: bool) -> void:
	put("ldg_sw", "ON" if yes else "OFF")
	if yes:
		put("ldg_ext", "EXT")
		light_out = true
	else:
		put("srch_sw", "OFF")


func unsteady() -> String:
	return "FORCE TRIM is off: nothing holds the stick for you"


# --- buttons ---------------------------------------------------------------------------------------------
func press(id: String) -> void:
	match id:
		"idle_rel":
			if not dc or not cb("cb_idle_stop_rel"): say("ENG IDLE REL: no power, the stop stays in")
			else: _idle_ok = t
		"rkt_reset": say("ROCKETS: the count starts at the first pair")
		"vhf_test": say("VHF: a hiss, the receiver works" if dc and on_pwr("vhf_pwr") else "VHF: not on")


func on_pwr(id: String) -> bool:
	return is_at(id, "PWR")


func _hint(key: String, when: bool, words: String) -> void:
	if when and not _said.has(key):
		say(words)
		_said[key] = true
	elif not when:
		_said.erase(key)


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_power(dt)
	_throttle()
	_engine(dt)
	_controls(dt)
	_avionics(dt)
	_lamps()
	_readings(dt)


func _power(dt: float) -> void:
	main_gen = on("main_gen") and float(air["rpm"]) > 0.45 and float(air["xmsn"]) > 0.0
	stby_gen = is_at("st_gen", "STBY GEN") and eng.driving() and cb("cb_stby_gen_field")
	var made := main_gen or stby_gen
	var battery := on("batt") and batt > 0.02
	if made and on("batt"):
		batt = minf(1.0, batt + dt / 300.0)
	elif battery and not made:
		batt = maxf(0.0, batt - dt / (60.0 if eng.starter else 600.0))
	dc = battery or made
	ness = dc and (main_gen or is_at("ness", "MANUAL") or air["on_ground"] and not made)
	ac = dc and ((is_at("invtr", "MAIN ON") and cb("cb_main_invtr")) or (is_at("invtr", "SPARE ON") and cb("cb_spare_invtr")))


## The idle stop keeps the grip from being rolled off by accident.
func _throttle() -> void:
	var now := at("throttle")
	if now == _thr_was:
		return
	if _thr_was >= 2 and now < 2 and eng.lit and t - _idle_ok > 6.0 and not held("idle_rel"):
		put("throttle", 2)
		now = 2
		say("Press ENG IDLE REL first, then roll the throttle past idle")
	_thr_was = now


func _engine(dt: float) -> void:
	var nr: float = air["rpm"]
	var pos := at("throttle")
	var pull := is_at("starter", "START")
	var ready := dc and batt > 0.15 and is_at("st_gen", "START") and cb("cb_starter_relay")
	_hint("nopower", pull and not dc, "STARTER: no power. BAT to ON")
	_hint("stbygen", pull and dc and not is_at("st_gen", "START"), "STARTER GEN stands at STBY GEN: set it to START")
	_hint("relay", pull and dc and is_at("st_gen", "START") and not cb("cb_starter_relay"), "STARTER: its circuit breaker is out")
	_hint("low", pull and dc and batt <= 0.15, "STARTER: the battery is too weak. Start from the MENU")
	var turning := pull and ready
	if turning and not eng.starter: sounds.append("relay")
	if eng.starter and not turning:
		sounds.append("relay")
		if eng.lit and eng.ng < 38.0: say("The trigger was let go before 40 %: the engine dies. Throttle OFF and start again")
	eng.starter = turning
	_hint("long", turning and eng.ng > 58.0, "The engine runs by itself: let the START TRIGGER go")
	var ok: bool = (air["engine_ok"] as Array)[0] and not air["crashed"]
	var fuel := ok and float(air["fuel_kg"]) > 0.0 and on("main_fuel") and cb("cb_fuel_valves")
	var spark := turning and on("ign_key") and cb("cb_ignition_sys") and on("start_fuel")
	var cranked := turning and pos > 0 and not eng.lit and eng.ng > 15.0
	_hint("key", cranked and not on("ign_key"), "No spark: turn the ENGINE IGNITION key ON")
	_hint("sfuel", cranked and on("ign_key") and not on("start_fuel"), "START FUEL is OFF: the igniters have nothing to light")
	_hint("mfuel", cranked and on("start_fuel") and not on("main_fuel"), "MAIN FUEL is OFF: no fuel reaches the engine")
	eng.idle = 63.0 if pos == 1 else 70.0
	var lever := 0 if pos == 0 else (2 if pos == 3 else 1)
	var load := float(air["collective"]) * 0.9
	var starting := eng.lit and eng.ng < 55.0 and not eng.quick
	if starting and pos == 3 and not eng.cooked:
		eng.cooked = true
		say("HOT START: the throttle was open too far. START is far enough until it runs")
	match eng.step(dt, true, spark, fuel, lever, load if lever == 2 else 0.0, nr, air["oat"]):
		"light": sounds.append("light")
		"out":
			if not air["on_ground"] and pos > 0: say("ENGINE OUT")
	eng.tgt = minf(eng.tgt, 1300.0)
	# one shaft of gas drives the rotor through the free turbine: it creeps round from 15 % on
	running = eng.lit and eng.ng > 15.0
	if not eng.driving():
		governor = eng.idle_np * 0.01 * clampf((eng.ng - 14.0) / 50.0, 0.02, 0.8)
	elif lever == 2:
		var set_rpm := beep
		if is_at("gov", "EMER"):                  # no governor: more pitch drags it down, less lets it race
			set_rpm = RPM_100 * (1.04 - 0.16 * clampf(float(air["collective"]) - 0.25, 0.0, 1.0))
		governor = set_rpm / RPM_100
	else:
		governor = eng.idle_np * 0.01
	if running: eng.np = nr * 100.0
	share[0] = (0.94 if on("deice") else 1.0) if running else 0.0
	share[1] = 0.0
	if dc and cb("cb_gov_cont") and lever == 2 and not is_at("gov", "EMER"):
		if is_at("gov_rpm", "INCR"): beep = minf(6700.0, beep + 120.0 * dt)
		elif is_at("gov_rpm", "DECR"): beep = maxf(6000.0, beep - 120.0 * dt)


func hyd_good() -> bool:
	return on("hyd") and (air["hyd"] as Array)[0]


func _controls(_dt: float) -> void:
	# switched off by hand it can be switched on again; without current the valve stays open
	boost = 0.55 if not on("hyd") and dc else 1.0
	stab_ok = on("ftrim") and dc and cb("cb_force_trim")


func _avionics(dt: float) -> void:
	gyro = minf(gyro + dt, 60.0) if ac else maxf(gyro - dt * 0.3, 0.0)
	if held("adi_cage"): gyro = maxf(gyro, 8.0)
	if is_at("slave", "MAG"): drift = move_toward(drift, 0.0, dt * 2.0)
	elif ac: drift += dt * 0.03
	if is_at("ldg_ext", "EXT"): light_out = true
	elif is_at("ldg_ext", "RETR"): light_out = false
	nav_lights = dc and (on("lt_anti") and cb("cb_anti_coll_lt") or not is_at("lt_pos", "OFF") and cb("cb_nav_lights"))
	landing_light = dc and ((on("ldg_sw") and light_out and cb("cb_ldg_lt_pwr")) or (on("srch_sw") and cb("cb_search_lt_pwr")))
	horn_off = not on("low_audio") or not dc or not cb("cb_rpm_warn")
	if is_at("arm", "ARMED") and dc:
		no_guns = "" if cb("cb_gun_power") and cb("cb_gun_contr") else "GUNS: their circuit breaker is out"
		no_rockets = "" if cb("cb_rocket_contr") else "ROCKETS: their circuit breaker is out"
		if no_rockets == "" and at("rkt_pair") == 0: no_rockets = "RKT PAIR selector stands at 0"
	else:
		no_guns = "ARMAMENT switch stands at %s: set it to ARMED" % ("SAFE" if is_at("arm", "SAFE") else "OFF") if dc else "ARMAMENT: no electrical power"
		no_rockets = no_guns
	salvo = maxi(1, at("rkt_pair"))
	if at("rkt_jett") == 0: _hint("jett", true, "JETTISON: the ground pins are in, the launchers stay on")
	else: _hint("jett", false, "")
	_hint("cable", at("cable_cut") == 0, "CABLE CUT: no rescue hoist is fitted")


func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func fuel_lb() -> float:
	return float(air["fuel_kg"]) * LB


func _lamps() -> void:
	var nr: float = air["rpm"]
	var c := {}
	var pumps: bool = on("main_fuel") and dc and float(air["fuel_kg"]) > 0.0
	c["ENGINE_OIL_PRESS"] = eng.oil_psi < 18.0
	c["ENGINE_CHIP_DET"] = (air["engine_hurt"] as Array)[0]
	c["LEFT_FUEL_BOOST"] = not pumps or not cb("cb_lh_fuel_boost")
	c["RIGHT_FUEL_BOOST"] = not pumps or not cb("cb_rh_fuel_boost")
	c["ENG_FUEL_PUMP"] = eng.ng < 30.0
	c["20_MINUTE_FUEL"] = fuel_lb() < 185.0
	c["GOV_EMER"] = is_at("gov", "EMER")
	c["AUX_FUEL_LOW"] = on("aux_left") or on("aux_right")
	c["XMSN_OIL_PRESS"] = nr < 0.3 or air["xmsn_dry"]
	c["XMSN_OIL_HOT"] = air["xmsn_dry"]
	c["HYD_PRESSURE"] = nr < 0.3 or not hyd_good()
	c["INST_INVERTER"] = not ac
	c["DC_GENERATOR"] = not main_gen
	var chip_x: bool = float(air["xmsn"]) < 0.6
	c["CHIP_DETECTOR"] = (chip_x and not is_at("chip", "TAIL RTR")) or (air["tail_leak"] and not is_at("chip", "XMSN"))
	c["IFF"] = on("iff_4") and dc and is_at("iff_master", "STBY")
	var test := is_at("ca_test", "TEST") and dc
	var powered := dc and cb("cb_caution_lights")
	if is_at("ca_test", "RESET"): reset_master()
	var dim := 0.4 if is_at("ca_dim", "DIM") else 1.0
	for k: String in c:
		lit["C_" + k] = dim if powered and (test or c[k]) else 0.0
	if _spare.is_empty():
		for id: String in items:
			if id.begins_with("C_") and not c.has(id.substr(2)): _spare.append(id)
	for id in _spare:                         # capsules nothing in the game can set off
		lit[id] = dim if test and powered else 0.0
	_lamp("MC", master_caution(c, powered) or (test and powered))
	_lamp("FIRE", dc and cb("cb_fire_det") and ((air["fire"] as Array)[0] or at("fire_test") == 0))
	_lamp("RPM", dc and cb("cb_rpm_warn") and (nr < 0.94 or nr > 1.045))
	var armed := dc and is_at("arm", "ARMED")
	_lamp("ARMED", armed)
	_lamp("SAFE", dc and is_at("arm", "SAFE"))
	_lamp("CARGO_ARM", dc and is_at("cargo_rel", "ARM"))
	_lamp("IFF_HOLD", dc and is_at("iff_hold", "HOLD"))
	var sq := dc and not is_at("iff_master", "OFF") and not is_at("iff_master", "STBY")
	_lamp("IFF_TEST", sq and [0, 1, 2, 3, 4].any(func(k: int) -> bool: return at("iff_t%d" % k) == 0))
	_lamp("IFF_REPLY", sq and fmod(t, 4.0) < 0.25)
	var near: float = to_place(air["base"])[1]
	_lamp("MB", dc and cb("cb_marker_beacon") and knob("mb_vol") > 0.02 and near < (300.0 if is_at("mb_sens", "HIGH") else 150.0))
	var alt: float = air["agl"]
	var lo: int = [0, 50, 100, 200][clampi(at("ra_lo"), 0, 3)]
	var hi: int = [500, 1000, 1500][clampi(at("ra_hi"), 0, 2)]
	_lamp("RA_LO", ac and lo > 0 and alt < lo)
	_lamp("RA_HI", ac and lo > 0 and alt > hi and alt < 1500.0)


func _volts(which: int) -> float:
	var b := (21.0 + 3.5 * batt - (6.0 if eng.starter else 0.0)) if on("batt") else 0.0
	var bus := 28.0 if main_gen or stby_gen else (b if dc else 0.0)
	match which:
		0: return maxf(b, bus if on("batt") else 0.0) if batt > 0.0 else 0.0
		1: return 28.0 if main_gen else 0.0
		2: return 28.0 if stby_gen else 0.0
		3: return bus
	return bus if ness else 0.0


func _tuned() -> void:
	val["vhf_khz"] = (116.0 + at("vhf_mhz")) * 1000.0 + at("vhf_dec") * 25.0
	val["nav_khz"] = (108.0 + at("nav_mhz")) * 100.0 + at("nav_dec") * 5.0
	val["uhf_ch"] = at("uhf_pre") + 1.0
	var preset := 226.0 + at("uhf_pre") * 7.35
	val["uhf_khz"] = 24300.0 if is_at("uhf_mode", "GD XMIT") else (roundf(preset * 20.0) * 5.0 if is_at("uhf_mode", "PRESET") else (at("uhf_k10") + 22.0) * 1000.0 + at("uhf_k1") * 100.0 + at("uhf_k05") * 5.0)
	val["fm_d0"] = at("fm_10") + 3.0
	val["fm_d1"] = float(at("fm_1"))
	val["fm_d2"] = float(at("fm_01"))
	val["fm_d3"] = at("fm_005") * 5.0
	var band := at("adf_band")
	val["adf_khz"] = roundf([190.0, 400.0, 850.0][band] + [210.0, 450.0, 900.0][band] * knob("adf_f"))


func _readings(dt: float) -> void:
	var nr: float = air["rpm"]
	var v := val
	v["displays"] = 1.0 if ac else 0.0
	v["collective"] = float(air["collective"])
	v["nr"] = nr * NR_100
	v["n2"] = eng.np * RPM_100 / 10000.0
	v["n1"] = eng.ng
	v["egt"] = eng.tgt * 0.74 / 100.0
	# pressures and torque come through transmitters on the inverter, temperatures off the battery
	var tq := (5.0 + 44.0 * float(air.get("pull", air["collective"]))) if governor > 0.9 and running else (4.0 if running else 0.0)
	follow("torque", tq * clampf(nr / 0.9, 0.0, 1.0) if ac else 0.0, dt, 0.35)
	follow("eng_psi", eng.oil_psi * 1.36 if ac else 0.0, dt, 0.5)
	follow("xm_psi", (0.0 if nr < 0.05 else (52.0 * clampf(nr / 0.6, 0.0, 1.0) if not air["xmsn_dry"] else 8.0)) if ac else 0.0, dt, 0.8)
	follow("fuel_psi", (17.0 if on("main_fuel") and float(air["fuel_kg"]) > 0.0 else 0.0) if ac else 0.0, dt, 0.5)
	follow("fuel_lb", (0.0 if held("fuel_test") else fuel_lb() / 100.0) if ac else 0.0, dt, 0.6)
	follow("_xm_heat", (72.0 if not air["xmsn_dry"] else 145.0) if nr > 0.3 else float(air["oat"]), dt, 60.0)
	var warm := dc and cb("cb_temp_ind")
	follow("xm_c", v["_xm_heat"] if warm else -70.0, dt, 0.5)
	follow("eng_c", eng.oil_c * 0.86 if warm else -70.0, dt, 0.5)
	follow("volt_dc", _volts(at("vm")) if at("vm") < 4 or cb("cb_vm_non_ess_bus") else 0.0, dt, 0.15)
	follow("volt_ac", 115.0 if ac else 0.0, dt, 0.15)
	follow("load_m", 0.38 + 0.15 * float(landing_light) if main_gen else 0.0, dt, 0.3)
	follow("load_s", (0.06 if main_gen else 0.55) if stby_gen else (1.2 if eng.starter else 0.0), dt, 0.3)
	# flight instruments: air data needs no electricity
	v["ias"] = float(air["ias"])
	v["alt"] = float(air["alt"]) + (knob("p_baro_set") - 0.5) * 1000.0
	v["baro"] = roundf(2992.0 + (knob("p_baro_set") - 0.5) * 100.0)
	follow("vvi", clampf(float(air["fpm"]) / 1000.0, -6.0, 6.0), dt, 0.6)
	v["slip"] = clampf(float(air["slip"]), -1.0, 1.0)
	follow("turn", clampf(float(air["yaw_rate"]) / 3.0, -2.0, 2.0) if dc and cb("cb_turn_slip_ind") else 0.0, dt, 0.3)
	var up := gyro > 6.0
	v["att_flag"] = 0.0 if ac and up else 1.0
	var compass: bool = ac and gyro > 3.0 and cb("cb_j_2_compass")
	v["hsi_flag"] = 0.0 if compass else 1.0
	if ac:
		var settle := clampf(gyro / 6.0, 0.0, 1.0)
		v["c_pitch"] = lerpf(v.get("c_pitch", 12.0), float(air["pitch"]), settle)
		v["c_roll"] = lerpf(v.get("c_roll", 18.0), float(air["bank"]), settle)
	else:
		v["c_pitch"] = move_toward(v.get("c_pitch", 12.0), 12.0, dt * 2.0)
		v["c_roll"] = move_toward(v.get("c_roll", 18.0), 18.0, dt * 2.0)
	v["pitch"] = float(v["c_pitch"]) + (knob("adi_pitch") - 0.5) * 20.0
	v["roll"] = float(v["c_roll"]) + (knob("adi_roll") - 0.5) * 20.0
	if compass: v["hsi_card"] = fposmod(float(air["hdg"]) + drift, 360.0)
	v["mag_hdg"] = float(air["hdg"])
	_tuned()
	_radio_aids(dt)
	var ra: bool = ac and at("ra_lo") > 0 and float(air["agl"]) < 1500.0
	follow("ralt", clampf(float(air["agl"]), 0.0, 1500.0) if ra else 0.0, dt, 0.25)
	v["ralt_dig"] = roundf(float(air["agl"]) / 2.0) * 2.0 if ra else -1.0
	var sec := fposmod(Time.get_unix_time_from_system(), 60.0)
	v["clk_s"] = floorf(sec)
	v["clk_m"] = float(air["minute"])
	v["clk_h"] = fmod(float(air["hour"]) + float(air["minute"]) / 60.0, 12.0)


## Needle 1 of the compasses hears the beacon at the base, needle 2 and the course indicator its VOR.
func _radio_aids(dt: float) -> void:
	var v := val
	var to := to_place(air["base"])
	var bearing: float = to[0]
	var heard := clampf(1.0 - absf(float(v["adf_khz"]) - NDB_KHZ) / 25.0, 0.0, 1.0) if dc and at("adf_mode") > 0 and cb("cb_lf_nav_arn_83") else 0.0
	follow("adf_tune", heard, dt, 0.3)
	if heard > 0.2 and is_at("adf_mode", "ADF"):
		_swing("brg1", bearing - float(air["hdg"]), dt)
	elif at("adf_loop") != 1 and heard > 0.0:
		v["brg1"] = fposmod(float(v.get("brg1", 90.0)) + (at("adf_loop") - 1) * 40.0 * dt, 360.0)
	var vor: bool = ac and at("nav_pwr") > 0 and absf(float(v["nav_khz"]) - VOR_10KHZ) < 1.0 and cb("cb_vhf_nav_arn_82")
	if vor:
		_swing("brg2", bearing - float(air["hdg"]), dt)
	var obs := fposmod(knob("obs_set") * 360.0, 360.0)
	v["obs"] = obs
	var off := wrapf(bearing - obs, -180.0, 180.0)
	var toward := absf(off) <= 90.0
	if not toward: off = -wrapf(bearing + 180.0 - obs, -180.0, 180.0)
	follow("cdi", clampf(off / 10.0, -1.0, 1.0) if vor else 0.0, dt, 0.4)
	v["cdi_to"] = 1.0 if vor and toward else 0.0
	v["cdi_from"] = 1.0 if vor and not toward else 0.0
	v["cdi_off"] = 0.0 if vor else 1.0
	var far: float = to[1]
	var slope := rad_to_deg(atan2(float(air["agl"]) / 3.28084, maxf(far, 1.0)))
	follow("gs", clampf((5.0 - slope) / 2.0, -1.0, 1.0) if vor and toward and far < 10000.0 else 0.0, dt, 0.4)


## A bearing needle turns the short way.
func _swing(id: String, to: float, dt: float) -> void:
	var x: float = val.get(id, 90.0)
	val[id] = fposmod(x + wrapf(to - x, -180.0, 180.0) * (1.0 - exp(-dt / 0.35)), 360.0)


func circuits() -> Array:
	var p := 1.0 if dc else 0.0
	var panel := p if cb("cb_inst_pnl_lights") else 0.0
	var con := p if cb("cb_console_ped_lts") else 0.0
	return [0.0, knob("lt_pilot") * panel, knob("lt_cplt") * panel, knob("lt_engine") * panel, knob("lt_console") * con, knob("lt_ped") * con, 0.0]


func flood() -> Vector3:
	if not dc:
		return Vector3.ZERO
	var x := Vector3.ZERO
	if cb("cb_dome_lights"):
		if is_at("dome", "GREEN"): x += Vector3(0.05, 0.20, 0.09)
		elif is_at("dome", "WHITE"): x += Vector3(0.30, 0.29, 0.26)
	if cb("cb_inst_sec_lights"): x += Vector3(0.20, 0.05, 0.03) * knob("lt_sec")
	return x
