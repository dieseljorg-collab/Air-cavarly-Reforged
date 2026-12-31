class_name Uh60Systems
extends PitSystems
## The UH-60L's cockpit: battery and generators, the APU, two T700 engines, warnings, flight
## controls, instruments, countermeasures and lights. The order of things follows the aircraft's
## public operator's manual (TM 1-1520-237-10); the numbers are rounded, the long waits shortened.

const START_OF := {"1": 0, "2": 1}

var batt := 1.0                           # charge, 0..1
var ac := false                           # a generator, or the ground cart
var gen := [false, false]
var gen_apu := false
var ext := false
var apu := 0.0                            # per cent
var apu_fail := false
var accum := 1.0                          # the APU's stored starting pressure
var eng: Array[PitTurbine] = [PitTurbine.new(), PitTurbine.new()]
var gyro := 0.0                           # seconds the attitude and compass gyros have run
var backup_pump := false
var stab := 40.0                          # degrees the stabilator hangs down
var stab_auto := true
var ircm := 0.0
var dest: Variant = null                  # a point typed into the navigation computer; null = the base
var page := "NAV"                         # of the navigation computer
var typed := ""
var bad_entry := 0.0
var map_page := "MAP"
var map_km := 5.0
var map_dim := 1.0
var baro := 29.92
var hdg_bug := {"p": 0.0, "c": 0.0}
var course := {"p": 0.0, "c": 0.0}
var hold_ft := 0.0
var fm1_khz := 0
var fm1_typed := ""
var fm1_set := [30000, 32500, 36050, 41275, 46900, 52100, 66000]
var _apu_try := 0.0
var _cranked := false
var _said := {}
var _spare: Array[String] = []
var _out_told := [false, false]
var _ripple := 0.0
var _ripple_n := 0
var _fire_was := 1


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["PARKING BRAKE: pull it out to SET", "pbrake", 1, ""],
		["BACKUP HYD PUMP: AUTO", "backup_hyd", 1, ""],
		["AIR SOURCE: APU, air for the starters", "air_src", 2, ""],
		["BATT: ON", "batt", 1, ""],
		["Press MASTER CAUTION to reset it", "p_mc", 1, "caution"],
		["FUEL PUMP: APU BOOST", "fuel_pump", 2, ""],
		["APU CONTR: ON, then wait for 100 %", "apu_contr", 1, "apu"],
		["GENERATOR APU: ON, the displays wake up", "gen_apu", 2, ""],
		["Hold the caution panel's switch at TEST", "ca_test", 0, "did"],
		["Fire detector test: turn to 1", "fire_test", 0, "did"],
		["Fire detector test: back to OPER", "fire_test", 1, ""],
		["SAS 2: press", "sas2", 1, ""],
		["TRIM: press", "trim", 1, ""],
		["FPS, flight path stabilization: press", "fps", 1, ""],
		["BOOST: press", "boost", 1, ""],
		["ANTICOLLISION LIGHTS: DAY", "lt_anti2", 0, ""],
		["ENGINE IGNITION key: ON", "ign_key", 1, ""],
		["ENG FUEL SYS No. 1: DIR", "fsel1", 1, ""],
		["ENG FUEL SYS No. 2: DIR", "fsel2", 1, ""],
		["Starter No. 1: tap the red button on its power lever", "starter1", 1, "spin1"],
		["ENG POWER No. 1: IDLE. Wait until the starter lets go", "pcl1", 1, "eng1"],
		["Starter No. 2: tap the red button on its power lever", "starter2", 1, "spin2"],
		["ENG POWER No. 2: IDLE. Wait until the starter lets go", "pcl2", 1, "eng2"],
		["ENG POWER No. 1: FLY", "pcl1", 2, ""],
		["ENG POWER No. 2: FLY. Wait for 100 % RPM", "pcl2", 2, "rotor"],
		["GENERATOR No. 1: ON", "gen1", 2, ""],
		["GENERATOR No. 2: ON", "gen2", 2, ""],
		["FUEL PUMP: OFF", "fuel_pump", 1, ""],
		["APU CONTR: OFF", "apu_contr", 0, ""],
		["GENERATOR APU: OFF", "gen_apu", 1, ""],
		["AIR SOURCE: OFF", "air_src", 1, ""],
		["SAS 1: press", "sas1", 1, ""],
		["PITOT HEAT: ON", "pitot", 1, ""],
		["Radar warning receiver: ON", "rwr_pwr", 0, ""],
		["Countermeasures: ARM", "cm_arm_sw", 0, ""],
		["VHF radio: TR", "vhf_mode", 1, ""],
		["Press MASTER CAUTION once more", "p_mc", 1, "caution"],
		["PARKING BRAKE: push it in", "pbrake", 0, ""],
	]


func step_done(key: String) -> bool:
	match key:
		"caution": return dc and not _master
		"apu": return apu > 99.0
		"spin1": return eng[0].starter and eng[0].ng > 5.0 or eng[0].driving()
		"spin2": return eng[1].starter and eng[1].ng > 5.0 or eng[1].driving()
		"eng1": return eng[0].driving() and not eng[0].starter
		"eng2": return eng[1].driving() and not eng[1].starter
		"rotor": return float(air["rpm"]) > 0.97 and at("pcl2") == 2
	return false


func step_note(key: String) -> String:
	match key:
		"apu": return "   %d %%" % roundi(apu) if apu > 1.0 else ""
		"spin1", "eng1": return "   Ng %d %%" % roundi(eng[0].ng) if eng[0].ng > 1.0 else ""
		"spin2", "eng2": return "   Ng %d %%" % roundi(eng[1].ng) if eng[1].ng > 1.0 else ""
		"rotor": return "   %d %%" % roundi(float(air["rpm"]) * 100.0)
	return ""


func cold() -> void:
	super()
	dc = false; ac = false; ext = false; gen = [false, false]; gen_apu = false
	batt = 1.0; apu = 0.0; apu_fail = false; accum = 1.0; _cranked = false; gyro = 0.0; ircm = 0.0
	for e in eng:
		e.cold(float(air["oat"]))
	stab_auto = true
	dest = null
	page = "NAV"
	typed = ""
	_said.clear()


const FLYING := {"pbrake": "OFF", "backup_hyd": "AUTO", "air_src": "OFF", "batt": "ON", "fuel_pump": "OFF", "apu_contr": "OFF", "gen_apu": "OFF",
	"gen1": "ON", "gen2": "ON", "ign_key": "ON", "fsel1": "DIR", "fsel2": "DIR", "pcl1": "FLY", "pcl2": "FLY", "pitot": "ON", "rwr_pwr": "ON", "ircm": "ON",
	"vhf_mode": "TR", "fm1_mode": "SQ ON", "sas1": 1, "sas2": 1, "trim": 1, "fps": 1, "boost": 1, "fboost1": "ON", "fboost2": "ON", "fire_test": "OPER",
	"fire_t1": "IN", "fire_t2": "IN", "apu_t": "IN", "cm_arm_sw": "ARM", "iff_master": "NORM", "wai_c": "OFF", "wai_p": "OFF"}


func quick_start(rotor: float) -> void:
	for id: String in FLYING:
		put(id, FLYING[id])
	for e in 2:
		if (air["engine_ok"] as Array)[e]:
			eng[e].set_running(rotor)
	gyro = 30.0
	stab_auto = true
	batt = maxf(batt, 0.8)
	ircm = 60.0
	if air["night"]:
		for id: String in ["lt_pilot", "lt_cplt", "lt_nonflt", "lt_upper", "lt_lower"]:
			if knob(id) < 0.1:
				put(id, 0.55)


func quick_stop() -> void:
	put("pcl1", "OFF")
	put("pcl2", "OFF")


func set_lights(yes: bool, dark: bool) -> void:
	put("lt_anti2", (2 if dark else 0) if yes else 1)
	if not yes: put("lt_pos", 1)


func set_landing(yes: bool) -> void:
	put("lt_srch", 0 if yes else 1)


func set_ir_jam(yes: bool) -> void:
	put("ircm", "ON" if yes else "OFF")


func arm_flares(yes: bool) -> void:
	put("cm_prog", "PGRM" if yes else "MAN")
	if yes: put("cm_arm_sw", "ARM")


func unsteady() -> String:
	return "NO STABILITY SYSTEM: SAS 1, SAS 2 and FPS are all off"


func ready_words() -> String:
	return "READY. The rotor is at 100 % and both generators are on."


# --- buttons ---------------------------------------------------------------------------------------------
func press(id: String) -> void:
	if id.begins_with("starter"):
		_starter(START_OF[id.right(1)])
	elif id.begins_with("fk_"):
		_key(id.substr(3))
	elif id.begins_with("fm_"):
		_fm_key(id.substr(3))
	elif id.begins_with("map_"):
		match id:
			"map_0": map_page = "MAP"
			"map_1": map_page = "FPLN"
			"map_2": map_km = minf(map_km * 2.0, 20.0)
			"map_3": map_km = maxf(map_km * 0.5, 1.25)
			"map_4": map_dim = 0.35 if map_dim > 0.9 else map_dim + 0.33
	match id:
		"p_mc", "c_mc": reset_master()
		"stab_auto":
			stab_auto = true
		"cm_fire":
			if not dc:
				say("COUNTERMEASURES: no power")
			elif not is_at("cm_arm_sw", "ARM"):
				say("COUNTERMEASURES: the switch stands at SAFE")
			else:
				asks.append("flare")
				if not (air["radars"] as Array).is_empty(): asks.append("chaff")
				if is_at("cm_prog", "PGRM"):
					_ripple_n = 2
					_ripple = 0.4
		"cis_alt": hold_ft = float(air["alt"])
		"gyro_er": gyro = maxf(gyro, 30.0) if dc else gyro
		"por1", "por2": say("FPS and STABILATOR failures cleared")
		"iff_ident": say("IDENT sent" if ac and is_at("iff_master", "NORM") else "TRANSPONDER: not on")
		"ice_test", "p_pdu_test", "c_pdu_test", "cdu_test":
			if not ac: say("No AC power: the displays are dark")


## A starter turns only with the battery bus alive and air to blow through it.
func _starter(e: int) -> void:
	if not dc:
		say("STARTER: no electrical power")
	elif not cb("cb_start%d" % (e + 1)):
		say("STARTER: its circuit breaker is out")
	elif eng[e].driving():
		say("ENGINE %d is already running" % (e + 1))
	elif not air_for(e):
		say("STARTER: no air. APU running and AIR SOURCE at APU?")
	else:
		eng[e].starter = true
		sounds.append("relay")


func air_for(e: int) -> bool:
	return (is_at("air_src", "APU") and apu > 90.0) or (is_at("air_src", "ENGINE") and eng[1 - e].driving() and eng[1 - e].ng > 80.0)


## The navigation computer's keys: pages, and a six figure grid for a point to steer to.
func _key(k: String) -> void:
	if not ac:
		return
	match k:
		"fly": page = "FLY"
		"pos": page = "POS"
		"nav": page = "NAV"
		"tst": page = "TST"
		"wpt":
			page = "WPT"
			typed = ""
		"clr": typed = typed.left(-1)
		"ent":
			if page != "WPT":
				return
			if typed == "":
				dest = null
				say("STEERING TO THE BASE")
			elif typed.length() == 6:
				dest = from_grid(typed)
				say("STEERING TO GRID %s" % typed)
			else:
				bad_entry = 2.0
				return
			page = "NAV"
			typed = ""
		_:
			if k.is_valid_int() and page == "WPT" and typed.length() < 6:
				typed += k


func _fm_key(k: String) -> void:
	if not dc or is_at("fm1_mode", "OFF"):
		return
	match k:
		"clr": fm1_typed = ""
		"sto":
			var khz := int(fm1_typed.rpad(5, "0")) if fm1_typed != "" else 0
			if khz >= 30000 and khz <= 87975:
				fm1_set[clampi(at("fm1_pre"), 0, 6)] = khz
			else:
				say("FM radio: 30.000 to 87.975 MHz")
			fm1_typed = ""
		_:
			if fm1_typed.length() < 5: fm1_typed += k


## Six figures: hundreds of metres east, then north, counted from 50 km west and south of the base.
static func to_grid(p: Vector3) -> String:
	return "%03d%03d" % [posmod(floori(p.x / 100.0) + 500, 1000), posmod(floori(-p.z / 100.0) + 500, 1000)]


static func from_grid(s: String) -> Vector3:
	return Vector3((int(s.left(3)) - 500) * 100.0 + 50.0, 0.0, -((int(s.right(3)) - 500) * 100.0 + 50.0))


func goal() -> Vector3:
	return dest if dest is Vector3 else air["base"]


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	bad_entry = maxf(0.0, bad_entry - dt)
	_power(dt)
	_apu(dt)
	_engines(dt)
	_controls(dt)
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
	var nr: float = air["rpm"]
	ext = on("ext_pwr") and air["on_ground"] and air["at_base"]
	gen_apu = on("gen_apu") and apu > 95.0
	for e in 2:
		gen[e] = on("gen%d" % (e + 1)) and nr > 0.88 and float(air["xmsn"]) > 0.0
	ac = ext or gen_apu or gen[0] or gen[1]
	var battery := on("batt") and batt > 0.02
	if ac:
		batt = minf(1.0, batt + dt / 300.0)
	elif battery:
		batt = maxf(0.0, batt - dt / 600.0)       # ten minutes without a generator
	dc = battery or ac


func _apu(dt: float) -> void:
	var want := on("apu_contr") and dc and at("apu_t") == 0 and cb("cb_apucontr")
	var fed := is_at("fuel_pump", "APU BOOST") and float(air["fuel_kg"]) > 0.0
	if want and not apu_fail:
		if not _cranked and accum > 0.02:
			apu = minf(30.0, apu + dt * 12.0)      # the hydraulic starter turns it, once per try
			accum = maxf(0.0, accum - dt * 0.13)
			_cranked = apu >= 30.0
		if fed and apu > 15.0:
			if _apu_try < 1.0: sounds.append("light")
			_apu_try = 1.0
			apu = minf(100.0, apu + dt * 15.0)
		elif apu > 0.0:
			_apu_try -= dt * 0.25
			apu = maxf(0.0, apu - dt * 3.0)
			if _apu_try < -1.0:
				apu_fail = true
				say("APU FAIL: no fuel. FUEL PUMP to APU BOOST, then APU CONTR off and on")
	else:
		apu = maxf(0.0, apu - dt * 14.0)
		_apu_try = 0.0
	if not on("apu_contr"):
		apu_fail = false
		_cranked = false
	accum = minf(1.0, accum + dt * (0.04 if apu > 95.0 or backup_pump else 0.01))


func _engines(dt: float) -> void:
	var nr: float = air["rpm"]
	governor = 0.0
	var pulling := 0
	for e in 2:
		if eng[e].driving():
			governor = maxf(governor, 1.0 if at("pcl%d" % (e + 1)) == 2 else 0.62)
			pulling += 1
	running = false
	for e in 2:
		var n := str(e + 1)
		var ok: bool = (air["engine_ok"] as Array)[e] and not air["crashed"]
		var fuel := ok and float(air["fuel_kg"]) > 0.0 and at("fsel" + n) > 0 and at("fire_t" + n) == 0
		var lever := at("pcl" + n)
		var spark := on("ign_key") and (eng[e].starter or eng[e].ng > 40.0)
		var load := float(air["collective"]) * (1.0 if pulling > 1 else 1.7)
		var what := eng[e].step(dt, air_for(e) and dc, spark, fuel, lever, load if lever == 2 else 0.0, nr, air["oat"])
		if held("ovsp%sa" % n) and held("ovsp%sb" % n):
			eng[e].np = minf(eng[e].np, 92.0)
		match what:
			"light":
				sounds.append("light")
				if eng[e].cooked: say("HOT START No. %s: fuel came before the air. Wait for 12 %% Ng next time" % n)
			"cut": sounds.append("relay")
		_hint("nospark" + n, eng[e].starter and lever > 0 and not eng[e].lit and eng[e].ng > 24.0 and not on("ign_key"), "No spark: turn the ENGINE IGNITION key ON")
		_hint("nofuel" + n, eng[e].starter and lever > 0 and not eng[e].lit and eng[e].ng > 24.0 and on("ign_key") and at("fsel" + n) == 0, "No fuel: ENG FUEL SYS No. %s to DIR" % n)
		share[e] = 1.0 if eng[e].driving() and (lever == 2 or governor < 1.0) else 0.0
		running = running or eng[e].driving()
	if held("ovsp1a") and held("ovsp1b"): share[0] *= 0.6
	if held("ovsp2a") and held("ovsp2b"): share[1] *= 0.6


func _controls(dt: float) -> void:
	var hyd: Array = air["hyd"]
	var turning: bool = float(air["rpm"]) > 0.3
	var short: bool = not turning or not hyd[0] or not hyd[1]
	backup_pump = ac and hyd[2] and (on("backup_hyd") or (is_at("backup_hyd", "AUTO") and short and not (air["on_ground"] and not turning and apu < 95.0)))
	# the battery alone keeps SAS 1 alive; the rest needs a generator
	var sas1 := held("sas1") and dc
	var sas2 := held("sas2") and ac
	var fps := held("fps") and ac
	stab_ok = sas1 or sas2 or fps
	boost = 1.0 if held("boost") and dc else 0.72
	# stabilator: by itself, or by the switch once it was moved
	if ac:
		if not is_at("stab_slew", "OFF"):
			stab_auto = false
			stab = clampf(stab + dt * (-6.0 if is_at("stab_slew", "UP") else 6.0), -8.0, 39.0)
		elif held("stab_test"):
			stab = move_toward(stab, 25.0, dt * 6.0)
		elif stab_auto:
			stab = move_toward(stab, float(air["stab"]), dt * 12.0)
	for id: String in ["por1", "por2"]:
		if held(id) and ac: stab_auto = true


func _avionics(dt: float) -> void:
	gyro = minf(gyro + dt, 60.0) if ac else maxf(gyro - dt * 0.3, 0.0)
	ircm = minf(ircm + dt, 60.0) if ac and on("ircm") else maxf(0.0, ircm - dt * 2.0)
	if _ripple_n > 0:
		_ripple -= dt
		if _ripple <= 0.0:
			_ripple_n -= 1
			_ripple = 0.4
			asks.append("flare")
	# fire bottles: the switch fires one into whatever T-handle is pulled
	var fx := at("fire_ext")
	if fx != 1 and _fire_was == 1:
		if not dc:
			say("FIRE EXTGH: no power")
		elif at("fire_t1") + at("fire_t2") + at("apu_t") == 0:
			say("FIRE EXTGH: pull the burning engine's T-handle first")
		else:
			asks.append("bottle")
	_fire_was = fx
	nav_lights = dc and (not is_at("lt_pos", "OFF") or not is_at("lt_anti2", "OFF"))
	landing_light = dc and on("lt_srch")
	rwr_on = dc and on("rwr_pwr")
	ir_jam = on("ircm")
	ir_warm = ircm >= 8.0
	flares_auto = dc and is_at("cm_arm_sw", "ARM") and is_at("cm_prog", "PGRM")
	for sd: String in ["p", "c"]:
		hdg_bug[sd] = knob(sd + "_hdg_set") * 360.0
		course[sd] = knob(sd + "_crs_set") * 360.0


func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var nr: float = air["rpm"]
	var kg: float = air["fuel_kg"]
	var low := kg < float(air["fuel_full"]) * 0.16
	var hyd: Array = air["hyd"]
	var c := {}
	var ground: bool = air["on_ground"]
	for e in 2:
		var n := str(e + 1)
		var T := eng[e]
		c["%s_FUEL_LOW" % n] = low
		c["%s_FUEL_PRESS" % n] = T.ng < 40.0 and not on("fboost" + n)
		c["%s_GEN" % n] = not gen[e]
		c["%s_CONV" % n] = not gen[e]
		c["%s_ENGINE_OIL_PRESS" % n] = T.oil_psi < 20.0
		c["%s_ENGINE_OIL_TEMP" % n] = T.oil_c > 135.0
		c["CHIP_%s_ENGINE" % n] = (air["engine_hurt"] as Array)[e]
		c["%s_ENGINE_STARTER" % n] = T.starter
		c["%s_HYD_PUMP" % n] = nr < 0.3 or not hyd[e]
		c["%s_PRI_SERVO_PRESS" % n] = (nr < 0.3 or not hyd[e]) and not backup_pump
		c["%s_RSVR_LOW" % n] = not hyd[e]
		c["%s_ENG_ANTI_ICE_ON" % n] = on("aice" + n)
		c["%s_ENG_INLET_ANTI_ICE_ON" % n] = on("aice" + n) and T.driving()
	c["AC_ESS_BUS_OFF"] = not ac
	c["DC_ESS_BUS_OFF"] = false
	c["BATT_LOW_CHARGE"] = batt < 0.4
	c["IRCM_INOP"] = on("ircm") and ircm < 8.0
	c["1_TAIL_RTR_SERVO"] = at("tail_servo") == 1 or (nr < 0.3 and not backup_pump)
	c["TAIL_ROTOR_QUADRANT"] = float(air["tail"]) < 0.35
	c["MAIN_XMSN_OIL_TEMP"] = air["xmsn_dry"]
	c["MAIN_XMSN_OIL_PRESS"] = nr < 0.3 or air["xmsn_dry"]
	c["TAIL_XMSN_OIL_TEMP"] = air["tail_leak"]
	c["CHIP_TAIL_XMSN"] = air["tail_leak"]
	c["CHIP_MAIN_MDL_SUMP"] = float(air["xmsn"]) < 0.6
	c["BOOST_SERVO_OFF"] = not held("boost")
	c["STABILATOR"] = not stab_auto or not ac
	c["SAS_OFF"] = not held("sas1") and not held("sas2")
	c["TRIM_FAIL"] = not held("trim")
	c["FLT_PATH_STAB"] = not held("fps")
	c["LFT_PITOT_HEAT"] = not on("pitot")
	c["RT_PITOT_HEAT"] = not on("pitot")
	c["APU_FAIL"] = apu_fail
	c["APU_ACCUM_LOW"] = accum < 0.6
	c["BACK_UP_RSVR_LOW"] = not hyd[2]
	c["ICE_DETECTED"] = held("ice_test")
	c["GUST_LOCK"] = false
	c["AUX_FUEL"] = false
	var warn := c.duplicate()
	for k: String in ["1_ENG_ANTI_ICE_ON", "2_ENG_ANTI_ICE_ON", "1_ENG_INLET_ANTI_ICE_ON", "2_ENG_INLET_ANTI_ICE_ON", "APU_ACCUM_LOW", "1_ENGINE_STARTER", "2_ENGINE_STARTER"]:
		warn.erase(k)
	# green ones, which do not call the master caution
	c["APU_ON"] = apu > 95.0
	c["APU_GEN_ON"] = gen_apu and not (gen[0] and gen[1])
	c["PRIME_BOOST_PUMP_ON"] = dc and not is_at("fuel_pump", "OFF")
	c["BACK_UP_PUMP_ON"] = backup_pump
	c["LDG_LT_ON"] = landing_light
	c["SEARCH_LT_ON"] = false
	c["2_TAIL_RTR_SERVO_ON"] = at("tail_servo") == 1
	c["CARGO_HOOK_OPEN"] = false
	c["HOOK_ARMED"] = is_at("hook_arm", "ARMED")
	c["PARKING_BRAKE_ON"] = at("pbrake") == 1
	c["EXT_PWR_CONNECTED"] = air["on_ground"] and air["at_base"] and not is_at("ext_pwr", "OFF")
	var test := is_at("ca_test", "TEST") and dc
	var dim := 0.4 if at("ca_test") == 2 else 1.0
	for k: String in c:
		lit["C_" + k] = dim if dc and (test or c[k]) else 0.0
	if _spare.is_empty():
		for id: String in items:
			if id.begins_with("C_") and not c.has(id.substr(2)): _spare.append(id)
	for id in _spare:                         # capsules nothing in the game can set off
		lit[id] = dim if test else 0.0
	var mc := master_caution(warn, dc) or test
	var fires: Array = air["fire"]
	var ft := at("fire_test")
	var trial := dc and ft != 1
	var f1: bool = dc and (fires[0] or trial)
	var f2: bool = dc and (fires[1] or trial)
	_lamp("T1", f1)
	_lamp("T2", f2)
	_lamp("APU_T", trial)
	for sd: String in ["p_", "c_"]:
		_lamp(sd + "MC", mc)
		_lamp(sd + "ENG1_OUT", dc and (eng[0].ng < 55.0 or test))
		_lamp(sd + "ENG2_OUT", dc and (eng[1].ng < 55.0 or test))
		_lamp(sd + "FIRE", f1 or f2 or test)
		_lamp(sd + "LOW_RPM", dc and (nr < 0.955 or test))
		var alt: float = air["agl"]
		var lo: int = [0, 50, 100, 200][clampi(at(sd + "lo_set"), 0, 3)]
		var hi: int = [500, 1000, 1500][clampi(at(sd + "hi_set"), 0, 2)]
		var ra := ac and lo > 0
		_lamp(sd + "LO", ra and alt < lo)
		_lamp(sd + "HI", ra and alt > hi and alt < 1500.0)
		_lamp(sd + "DH", ra and alt < lo and not ground)
		_lamp(sd + "GA", false)
		_lamp(sd + "MB", ac and at("vor_mb") == 0 and (to_place(air["base"])[1] as float) < 150.0)
		for m: String in ["dplr", "vor", "bcrs", "fmh", "turn", "crshdg", "vgyro", "brg2"]:
			lit[sd + "M_" + m] = knob("lt_sw") if ac and held(sd + "m_" + m) else 0.0
	var sws := lerpf(0.3, 1.0, knob("lt_sw"))
	for m: String in ["SAS1", "SAS2", "TRIM", "FPS", "BOOST", "TWHEEL"]:
		lit[m] = sws if (dc if m in ["SAS1", "BOOST"] else ac) and held(m.to_lower()) else 0.0
	lit["STAB_AUTO"] = sws if ac and stab_auto else 0.0
	for m: String in ["HDG", "NAV", "ALT"]:
		lit["CIS_" + m] = sws if ac and held("cis_" + m.to_lower()) else 0.0
	for k in 3:
		lit["NAV_%d" % k] = sws if ac and held("nav_%d" % k) else 0.0
	_lamp("ircm_on", ac and on("ircm") and ircm >= 8.0)
	_lamp("ircm_warm", ac and on("ircm") and ircm < 8.0)
	_lamp("FB1", ac and on("fboost1"))
	_lamp("FB2", ac and on("fboost2"))
	_lamp("cm_arm", dc and is_at("cm_arm_sw", "ARM"))
	var dt_ := ac and at("dice_test") > 0
	_lamp("DI_MAIN", dt_)
	_lamp("DI_TAIL", dt_)
	_lamp("DI_TEST", ac and is_at("dice_pwr", "TEST"))


func _readings(dt: float) -> void:
	var nr: float = float(air["rpm"]) * 100.0
	var v := val
	v["displays"] = 1.0 if ac else 0.0
	v["all_segments"] = 1.0 if held("cdu_test") or held("p_pdu_test") or held("c_pdu_test") else 0.0
	var digits: bool = ac and on("cdu_dig")
	var tests := held("cdu_test")
	v["nr"] = nr
	var pulling := (share[0] + share[1])
	for e in 2:
		var n := str(e + 1)
		v["np" + n] = eng[e].np
		v["ng" + n] = eng[e].ng
		v["tgt" + n] = eng[e].tgt
		v["ot" + n] = eng[e].oil_c
		v["op" + n] = eng[e].oil_psi
		var tq := (12.0 + 78.0 * float(air.get("pull", air["collective"]))) * minf(2.0 / maxf(pulling, 1.0), 1.7) * share[e] if governor > 0.9 else (9.0 if eng[e].driving() else 0.0)
		follow("tq" + n, tq * clampf(nr / 90.0, 0.0, 1.0), dt, 0.35)
		v["fuel" + n] = float(air["fuel_kg"]) * LB * 0.5
	follow("xm_t", (75.0 if not air["xmsn_dry"] else 145.0) if nr > 30.0 else float(air["oat"]), dt, 60.0)
	follow("xm_p", 0.0 if nr < 5.0 else (52.0 * clampf(nr / 60.0, 0.0, 1.0) if not air["xmsn_dry"] else 12.0), dt, 1.5)
	var both: float = v["fuel1"] + v["fuel2"]
	v["fuel_total"] = _shown(roundf(both / 10.0) * 10.0, digits, tests)
	v["aux_zero"] = _shown(0.0, ac, false)
	v["tgt1_dig"] = _shown(roundf(eng[0].tgt), digits, tests)
	v["tgt2_dig"] = _shown(roundf(eng[1].tgt), digits, tests)
	v["ng1_dig"] = _shown(roundf(eng[0].ng), digits, tests)
	v["ng2_dig"] = _shown(roundf(eng[1].ng), digits, tests)
	# flight instruments: air data needs no electricity
	v["ias"] = float(air["ias"])
	v["alt"] = float(air["alt"]) + (knob("p_baro_set") - 0.5) * 1000.0
	baro = 29.92 + (knob("p_baro_set") - 0.5) * 1.0
	v["baro"] = roundf(baro * 100.0)
	follow("vvi", clampf(float(air["fpm"]) / 1000.0, -6.0, 6.0), dt, 0.6)
	v["slip"] = clampf(float(air["slip"]), -1.0, 1.0)
	var up := gyro > 6.0
	v["att_flag"] = 0.0 if ac and up else 1.0
	v["hsi_flag"] = 0.0 if ac and gyro > 3.0 else 1.0
	if ac:
		var settle := clampf(gyro / 6.0, 0.0, 1.0)
		v["pitch"] = lerpf(v.get("pitch", 12.0), float(air["pitch"]) + (knob("p_vsi_pitch") - 0.5) * 20.0, settle)
		v["roll"] = lerpf(v.get("roll", 18.0), float(air["bank"]) + (knob("p_vsi_roll") - 0.5) * 20.0, settle)
		v["hsi_card"] = float(air["hdg"])
	else:
		v["pitch"] = move_toward(v.get("pitch", 12.0), 12.0, dt * 2.0)
		v["roll"] = move_toward(v.get("roll", 18.0), 18.0, dt * 2.0)
	var card: float = v.get("hsi_card", 0.0)
	var to := to_place(goal())
	v["brg1"] = fposmod(float(to[0]) - card, 360.0)
	var km10 := roundf(float(to[1]) / 100.0)
	v["dme10"] = _shown(minf(km10, 999.0), ac, false)
	for sd: String in ["p", "c"]:
		v[sd + "_hdg_bug"] = fposmod(float(hdg_bug[sd]) - card, 360.0)
		v[sd + "_course"] = fposmod(float(course[sd]) - card, 360.0)
	var ra: bool = ac and at("p_lo_set") > 0 and float(air["agl"]) < 1500.0
	follow("ralt", clampf(float(air["agl"]), 0.0, 1500.0) if ra else 1500.0, dt, 0.25)
	v["ralt_dig"] = _shown(roundf(float(air["agl"]) / 2.0) * 2.0, ra, false)
	v["stab"] = stab
	# command bars
	var bank_bar := 1.0
	var pitch_bar := 1.0
	if ac and held("cis_hdg"): bank_bar = steer(hdg_bug["p"])
	elif ac and held("cis_nav"): bank_bar = steer(to[0])
	if ac and held("cis_alt"):
		pitch_bar = clampf((hold_ft - float(air["alt"])) / 300.0 - float(air["fpm"]) / 1500.0, -1.0, 1.0)
	follow("cmd_roll", bank_bar * 0.72 if bank_bar < 1.0 or held("cis_hdg") or held("cis_nav") else 1.0, dt, 0.3)
	follow("cmd_pitch", pitch_bar * 0.72 if held("cis_alt") else 1.0, dt, 0.3)
	v["clock_h"] = float(air["hour"]) if dc else -1.0
	v["clock_m"] = float(air["minute"]) if dc else -1.0
	v["flares_left"] = float(air["flares"]) if dc else -1.0
	v["chaff_left"] = float(air["chaff"]) if dc else -1.0
	v["ice"] = 1.0 if held("ice_test") and ac else 0.0


static func _shown(x: float, power: bool, test: bool) -> float:
	return -1.0 if not power else (-2.0 if test else x)


func circuits() -> Array:
	var p := 1.0 if ac else (0.6 if dc else 0.0)
	return [0.0, knob("lt_pilot") * p, knob("lt_nonflt") * p, knob("lt_upper") * p, knob("lt_lower") * p, knob("lt_cplt") * p, 0.0]


func flood() -> Vector3:
	if not dc:
		return Vector3.ZERO
	var x := Vector3.ZERO
	if is_at("lt_dome", "BLUE"): x += Vector3(0.05, 0.12, 0.22)
	elif is_at("lt_dome", "WHITE"): x += Vector3(0.30, 0.29, 0.26)
	x += Vector3(0.10, 0.16, 0.14) * knob("lt_glare")
	return x


## What the ear hears: loop -> 0..1.
func hum() -> Dictionary:
	return {"apu": apu / 100.0, "rwr": 1.0 if air["missile"] and dc and on("rwr_pwr") else 0.0}
