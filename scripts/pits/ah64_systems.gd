class_name Ah64Systems
extends PitSystems
## The AH-64A's rear cockpit: the battery starts the APU, which gives start air, hydraulic pressure
## and turns the generators; two T700 engines with a power lever and a start switch each; columns of
## lamps for the engines and round dials for flying; a caution panel; the fire control panel. The
## order of things follows the Army's operator's manual (TM 55-1520-238-10); numbers are rounded, long
## waits shortened.

const QTY := [1, 2, 4]                    # pairs of rockets for the QTY settings 2, 4 and 8
const BEACON_BASE := 200                  # kilocycles; the landing zones follow, ten apart
const FWD_SHARE := 0.415                  # of the fuel in the forward cell

var batt := 1.0
var ext := false
var ac := false                           # a generator, or the ground cart
var gen := [false, false]
var apu := 0.0                            # per cent
var apu_lit := false
var apu_fail := false
var accum := 1.0                          # stored hydraulic pressure that turns the APU's starter
var eng: Array[PitTurbine] = [PitTurbine.new(), PitTurbine.new()]
var hyd := [false, false]
var align := 0.0                          # the heading and attitude reference, 0..1
var gyro := 0.0                           # the standby attitude's own gyro, seconds
var braked := true
var stab := 25.0
var stab_auto := true
var flir := 0.0                           # seconds the night sensor has cooled
var ircm := 0.0
var instant := false                      # started from the MENU: the platform waits for the generators
var black_hot := false                    # the heat picture turned round
var forward := FWD_SHARE
var places: Array = []                    # what sends on the ADF's band: [kilocycles, name, position]
var heard := ""                           # the beacon the ADF has now
var _apu_try := 0.0
var _said := {}
var _used := {}
var _was := {"fire_btl": 1, "apu_btl": 1, "att_hold": 1, "plrt": 1}
var _vel := Vector3.ZERO
var _spare: Array[String] = []


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["PARK BRAKE: pull it out", "pbrake", 1, ""],
		["ELEC PWR: BATT", "batt", 0, ""],
		["Hold PRESS TO TEST: every warning light comes on", "press_test", 1, "did"],
		["FIRE TEST: 1, all three FIRE PULL handles light up", "fire_test", 1, "did"],
		["FIRE TEST: 2, the other circuit", "fire_test", 2, "did"],
		["FIRE TEST: back to OFF", "fire_test", 0, ""],
		["APU: hold START, it falls back to RUN. Wait for APU ON", "apu_sw", 0, "apu"],
		["MASTER CAUTION: press to answer it", "p_mc", 1, "caution"],
		["GEN 1: on", "gen1", 0, ""],
		["GEN 2: on", "gen2", 0, ""],
		["HARS: NORM, the compass aligns", "hars", 2, ""],
		["STANDBY ATTITUDE: pull its cage knob", "sai_cage", 0, ""],
		["Engine gauges: hold TST, every segment lights", "inst_test", 2, "did"],
		["VDU: PLT, the pilot's picture", "vdu", 2, ""],
		["RADAR ALTIMETER: turn LO to 30, that switches it on", "lo_set", 1, ""],
		["ENG 1 fuel: ON", "fsel1", 0, ""],
		["ENG 2 fuel: ON", "fsel2", 0, ""],
		["RTR BK: OFF", "rbrake", 0, ""],
		["ANTI COL lights: WHT", "lt_anti", 0, ""],
		["MASTER IGN key: ON", "ign", 1, ""],
		["ENG 1: START. Wait for 20 % Ng", "start1", 0, "spin1"],
		["POWER LEVER 1: IDLE. Wait until the starter lets go", "pcl1", 1, "eng1"],
		["ENG 2: START. Wait for 20 % Ng", "start2", 0, "spin2"],
		["POWER LEVER 2: IDLE. Wait until the starter lets go", "pcl2", 1, "eng2"],
		["POWER LEVER 1: FLY", "pcl1", 2, ""],
		["POWER LEVER 2: FLY. Wait for 100 % rotor", "pcl2", 2, "rotor"],
		["APU: OFF", "apu_sw", 2, ""],
		["PITOT heat: ON", "pitot", 0, ""],
		["HARS: OPR, once it is aligned", "hars", 3, "aligned"],
		["ASE PITCH: ON", "ase_pitch", 0, ""],
		["ASE ROLL: ON", "ase_roll", 0, ""],
		["ASE YAW: ON", "ase_yaw", 0, ""],
		["RADAR WARNING: PWR ON", "rwr_pwr", 0, ""],
		["IRCM, the infrared jammer: ON", "ircm", 0, ""],
		["RDRCM, the radar jammer: ON", "rdrcm", 0, ""],
		["DISPENSER: ARM", "cm_arm", 0, ""],
		["MASTER CAUTION: press once more", "p_mc", 1, "caution"],
		["PARK BRAKE: push it in", "pbrake", 0, ""],
		["MASTER: ARM, when you are going to need it", "master_arm", 0, ""],
		["GUN: NORM", "gun", 0, ""],
		["RKT: NORM", "rkt", 0, ""],
		["MSL: ON", "msl", 0, ""],
	]


func ready_words() -> String:
	return "READY. Rotor at 100 %, both generators on, weapons armed."


func step_done(key: String) -> bool:
	match key:
		"caution": return dc and not _master
		"apu": return apu > 95.0
		"spin1": return eng[0].starter and eng[0].ng > 20.0 or eng[0].driving()
		"spin2": return eng[1].starter and eng[1].ng > 20.0 or eng[1].driving()
		"eng1": return eng[0].driving() and not eng[0].starter
		"eng2": return eng[1].driving() and not eng[1].starter
		"rotor": return float(air["rpm"]) > 0.97 and at("pcl2") == 2
		"aligned": return is_at("hars", "OPR") and align >= 1.0
	return false


func step_note(key: String) -> String:
	match key:
		"apu": return "   %d %%" % roundi(apu) if apu > 1.0 else ""
		"spin1", "eng1": return "   Ng %d %%" % roundi(eng[0].ng) if eng[0].ng > 1.0 else ""
		"spin2", "eng2": return "   Ng %d %%" % roundi(eng[1].ng) if eng[1].ng > 1.0 else ""
		"rotor": return "   %d %%" % roundi(float(air["rpm"]) * 100.0)
		"aligned": return "   aligned %d %%" % roundi(align * 100.0) if align < 1.0 else ""
	return ""


func cold() -> void:
	super()
	dc = false; ac = false; ext = false; gen = [false, false]; hyd = [false, false]
	batt = 1.0; apu = 0.0; apu_lit = false; apu_fail = false; accum = 1.0; align = 0.0; gyro = 0.0
	for e in eng:
		e.cold(float(air["oat"]))
	stab = 25.0; stab_auto = true; flir = 0.0; ircm = 0.0; forward = FWD_SHARE
	_vel = air["vel"]
	_said.clear(); _used.clear()
	_was = {"fire_btl": 1, "apu_btl": 1, "att_hold": 1, "plrt": 1}
	black_hot = false; instant = false


const FLYING := {"pbrake": "OFF", "batt": "BATT", "gen1": "GEN 1", "gen2": "GEN 2", "ign": "ON", "rbrake": "OFF", "fsel1": "ON", "fsel2": "ON", "xfeed": "NORM", "boost": "OFF",
	"pcl1": "FLY", "pcl2": "FLY", "start1": "OFF", "start2": "OFF", "chop": "NORM", "apu_sw": "OFF", "fire_t1": "IN", "fire_t2": "IN", "apu_t": "IN", "fire_test": "OFF",
	"hars": "OPR", "sai_cage": 0, "vdu": "PLT", "lo_set": "30", "pitot": "ON", "ase_pitch": "ON", "ase_roll": "ON", "ase_yaw": "ON", "inst_test": "NORM", "canjet": "SAFE",
	"rwr_pwr": "ON", "ircm": "ON", "rdrcm": "ON", "cm_arm": "ARM", "master_arm": "ARM", "gun": "NORM", "rkt": "NORM", "msl": "ON", "uhf_mode": "MAIN", "vhf_mode": "TR", "tailwheel": "LOCK", "encu": "ON"}


func quick_start(rotor: float) -> void:
	for id: String in FLYING:
		put(id, FLYING[id])
	if at("lt_anti") == 1: put("lt_anti", 2 if air["night"] else 0)
	for e in 2:
		if (air["engine_ok"] as Array)[e]:
			eng[e].set_running(rotor)
	align = 1.0; gyro = 30.0; ircm = 60.0; instant = true
	stab_auto = true
	batt = maxf(batt, 0.8)
	if air["night"]:
		put("pnvs", "PNVS")
		for id: String in ["lt_inst", "lt_l", "lt_r"]:
			if knob(id) < 0.1: put(id, 0.55)


func quick_stop() -> void:
	instant = false
	put("pcl1", "OFF")
	put("pcl2", "OFF")


# --- what the MENU's own buttons do to the switches -------------------------------------------------------
func set_lights(yes: bool, dark: bool) -> void:
	put("lt_anti", (2 if dark else 0) if yes else 1)
	put("lt_nav", 2 if yes and dark else 1)


func set_landing(yes: bool) -> void:
	put("srch", "ON" if yes else "OFF")


func set_ir_jam(yes: bool) -> void:
	put("ircm", "ON" if yes else "OFF")


func set_radar_jam(mode: String) -> void:
	put("rdrcm", {"auto": "ON", "manual": "STBY", "off": "OFF"}[mode])


func arm_flares(yes: bool) -> void:
	put("cm_prog", "PGRM" if yes else "MAN")
	if yes: put("cm_arm", "ARM")


func unsteady() -> String:
	return "ASE: PITCH and ROLL are off, nothing steadies the aircraft"


# --- buttons ---------------------------------------------------------------------------------------------
func press(id: String) -> void:
	match id:
		"p_mc": reset_master()
		"stab_reset":
			stab_auto = true
			say("STABILATOR: automatic")
		"cm_fire":
			if not dc or not cb("cb_chaff"): say("DISPENSER: no power")
			elif not is_at("cm_arm", "ARM"): say("DISPENSER stands at SAFE")
			else:
				asks.append("flare")
				if not (air["radars"] as Array).is_empty(): asks.append("chaff")
		"jett_coll":
			say("JETTISON: no power" if not dc else "JETTISON: the ground pins are in, the stores stay on")
		"iff_ident": say("IDENT sent" if ac and is_at("iff_master", "NORM") else "TRANSPONDER: not on")
		"ext_reset": say("EXT PWR: reset" if ext else "EXT PWR: no ground power is connected")
		"rf_ovrd": say("RF OVRD: the radar jammer is quiet while you hold it")


## A bottle goes to whatever FIRE handle is out.
func _bottle(which: String, for_apu: bool) -> void:
	if not dc:
		say("FIRE BTL: no power")
	elif _used.has(which):
		say("FIRE BTL: the %s bottle is empty" % ("primary" if which == "PRI" else "reserve"))
	elif (at("apu_t") if for_apu else at("fire_t1") + at("fire_t2")) == 0:
		say("FIRE BTL: pull the FIRE handle first")
	elif for_apu or not (air["fire"] as Array).has(true):
		say("FIRE BTL: nothing is burning, it stays full")
	else:
		_used[which] = true
		asks.append("bottle")


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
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
	ext = is_at("batt", "EXT PWR") and air["on_ground"] and air["at_base"]
	_hint("noext", is_at("batt", "EXT PWR") and not ext, "EXT PWR: there is no ground power here")
	for e in 2:                                      # the APU and the rotor both turn the accessory gearbox
		gen[e] = is_at("gen%d" % (e + 1), "GEN %d" % (e + 1)) and ((nr > 0.88 and float(air["xmsn"]) > 0.0) or apu > 90.0)
	ac = ext or gen[0] or gen[1]
	var battery := is_at("batt", "BATT") and batt > 0.02
	if ac and is_at("batt", "BATT"): batt = minf(1.0, batt + dt / 300.0)
	elif battery: batt = maxf(0.0, batt - dt / 600.0)
	dc = battery or ac


func _apu(dt: float) -> void:
	if is_at("apu_sw", "OFF"):
		_apu_try = 0.0
		apu_fail = false
	elif is_at("apu_sw", "START") and _apu_try == 0.0:
		_apu_try = 1.0
		_hint("apudc", not dc, "APU: no power. ELEC PWR to BATT first")
		if dc: sounds.append("relay")
	var want := not is_at("apu_sw", "OFF") and at("apu_t") == 0 and dc and cb("cb_apuhold") and cb("cb_apufuel") and float(air["fuel_kg"]) > 0.0
	if want and not apu_lit and _apu_try > 0.0 and not apu_fail:
		if accum > 0.05:
			apu = minf(100.0, apu + dt * 11.0)
			accum = maxf(0.0, accum - dt * 0.2)
		else:
			apu_fail = true
			say("APU FAIL: the accumulator is empty. Switch to OFF and give it a moment")
		if apu > 15.0:
			apu_lit = true
			sounds.append("light")
	elif want and apu_lit:
		apu = minf(100.0, apu + dt * 14.0)
	else:
		apu_lit = false
		apu = maxf(0.0, apu - dt * 14.0)
		if not dc: _apu_try = 0.0
	accum = minf(1.0, accum + dt * (0.05 if hyd[1] else 0.005))


## Air to turn a starter: from the APU, or from the other engine.
func air_for(e: int) -> bool:
	return apu > 90.0 or (eng[1 - e].driving() and lever(1 - e) == 2)


## Where a power lever really stands: CHOP on the collective brings both engines to idle at once.
func lever(e: int) -> int:
	var x := mini(at("pcl%d" % (e + 1)), 2)
	return mini(x, 1) if is_at("chop", "CHOP") and dc and cb("cb_engcut") else x


## Fuel for an engine: its own valve, and a cell behind it that is not dry.
func fed(e: int) -> bool:
	return is_at("fsel%d" % (e + 1), "ON") and at("fire_t%d" % (e + 1)) == 0 and float(air["fuel_kg"]) > 0.0


func _engines(dt: float) -> void:
	var nr: float = air["rpm"]
	for e in 2:
		var n := str(e + 1)
		if not is_at("start" + n, "START") and not is_at("start" + n, "OVRD"):
			_said.erase("st" + n)
			continue
		if eng[e].driving(): _hint("st" + n, true, "ENGINE %s is already running" % n)
		elif not dc or not cb("cb_engstart"): _hint("st" + n, true, "STARTER: no electrical power")
		elif is_at("ign", "OFF") and is_at("start" + n, "START"): _hint("st" + n, true, "STARTER: turn the MASTER IGN key ON")
		elif not air_for(e): _hint("st" + n, true, "STARTER: no air. The APU has to run first")
		elif not eng[e].starter:
			eng[e].starter = true
			sounds.append("relay")
	var pulling := 0
	governor = 0.0
	for e in 2:
		if eng[e].driving():
			governor = maxf(governor, 1.0 if lever(e) == 2 else 0.62)
			if is_at("pcl" + str(e + 1), "LOCKOUT") and lever(e) == 2: governor = 1.03
			pulling += 1
	_hint("lockout", governor > 1.02, "LOCKOUT: nothing governs that engine, the rotor runs fast. Lever back to FLY")
	if not is_at("rbrake", "OFF") and nr > 0.5:
		put("rbrake", "OFF")
		say("RTR BK: only below 50 % rotor speed")
	braked = not is_at("rbrake", "OFF") and cb("cb_rtrbrk")
	_hint("brk", braked and governor > 0.9, "RTR BK is on: power levers back to IDLE, then let it go")
	running = pulling > 0 and not braked
	if braked: governor = minf(governor, 0.62)
	for e in 2:
		var n := str(e + 1)
		var ok: bool = (air["engine_ok"] as Array)[e] and not air["crashed"]
		var spark := dc and is_at("ign", "ON") and (eng[e].starter or eng[e].ng > 40.0) and not is_at("start" + n, "OVRD")
		var load := float(air["collective"]) * (1.0 if pulling > 1 else 1.7)
		match eng[e].step(dt, air_for(e) and dc, spark, ok and fed(e), lever(e), load if lever(e) == 2 else 0.0, nr, air["oat"]):
			"light":
				sounds.append("light")
				if eng[e].cooked: say("HOT START No. %s: fuel came before the air. Wait for 20 %% Ng next time" % n)
			"cut": sounds.append("relay")
			"out":
				if not air["on_ground"] and lever(e) > 0: say("ENGINE %s OUT" % n)
		var waits := eng[e].starter and lever(e) > 0 and not eng[e].lit and eng[e].ng > 24.0
		_hint("nospark" + n, waits and is_at("start" + n, "OVRD"), "IGN OVRD: no spark. Start switch to OFF, then START")
		_hint("nofuel" + n, waits and is_at("fsel" + n, "OFF"), "No fuel: ENG %s to ON on the FUEL panel" % n)
		if is_at("ovsp_a", "ENG " + n) and is_at("ovsp_b", "ENG " + n): eng[e].np = minf(eng[e].np, 95.0)
		share[e] = (0.95 if on("inlet") and ac else 1.0) if running and eng[e].driving() and (lever(e) == 2 or governor < 1.0) else 0.0


func _controls(dt: float) -> void:
	var lines: Array = air["hyd"]
	var turning := float(air["rpm"]) > 0.3 or apu > 90.0
	for e in 2:
		hyd[e] = turning and lines[e]
	# the stabilisation channels hold by magnets: without power, pressure or the platform they fall OFF
	var why := ""
	if not ac or not cb("cb_aseac") or not cb("cb_asedc"): why = "no generator"
	elif not hyd[0]: why = "no primary hydraulic pressure"
	elif align < 1.0: why = "HARS is not aligned"
	for id: String in ["ase_pitch", "ase_roll", "ase_yaw", "noe", "att_hold"]:
		if on(id) and why != "" and not instant:
			put(id, "OFF")
			say("ASE drops out: " + why)
	stab_ok = on("ase_pitch") or on("ase_roll")
	boost = (1.0 if on("ase_yaw") else 0.92) if hyd[0] or hyd[1] else 0.7
	# ATTD/HOVER HOLD is the game's own hover hold
	var holds: bool = air.get("hover", false)
	if at("att_hold") != int(_was["att_hold"]):
		if on("att_hold") != holds: asks.append("hover")
	elif on("att_hold") != holds:
		put("att_hold", "ON" if holds else "OFF")
	_was["att_hold"] = at("att_hold")
	# stabilator: by itself; by hand once its switch was moved; NOE/APRCH holds it down for the view
	if (ac or dc) and hyd[1]:
		if at("stab_man") != 1:
			stab_auto = false
			stab = clampf(stab + dt * (6.0 if is_at("stab_man", "ND") else -6.0), -5.0, 35.0)
		elif stab_auto and cb("cb_stabac") and cb("cb_stabdc"):
			stab = move_toward(stab, 25.0 if on("noe") and float(air["ias"]) < 80.0 else clampf(float(air["stab"]), -5.0, 35.0), dt * 10.0)
	_hint("emhyd", on("em_hyd") and not hyd[0] and not hyd[1], "EMER HYD: the stored pressure lasts half a minute. Land now")


func _avionics(dt: float) -> void:
	gyro = minf(gyro + dt, 60.0) if dc and cb("cb_stbyatt") and at("sai_cage") == 0 else maxf(gyro - dt * 0.3, 0.0)
	var platform := ac and cb("cb_harsac") and cb("cb_harsdc") and not is_at("hars", "OFF")
	if platform or is_at("hars", "OFF"): instant = false
	if instant: pass
	elif not platform: align = 0.0
	elif is_at("hars", "FAST"): align = minf(1.0, align + dt / 8.0)
	elif is_at("hars", "NORM"): align = minf(1.0, align + dt / 25.0)
	_hint("hars", platform and is_at("hars", "OPR") and align < 1.0, "HARS: not aligned yet. Back to NORM or FAST until it is")
	_hint("harsopr", align >= 1.0 and not is_at("hars", "OPR") and not air["on_ground"], "HARS still stands at ALIGN: turn it to OPR")
	flir = minf(flir + dt, 20.0) if ac and is_at("pnvs", "PNVS") and cb("cb_pnvsac") and cb("cb_pnvsdc") else maxf(0.0, flir - dt)
	ircm = minf(ircm + dt, 60.0) if ac and on("ircm") and cb("cb_irjampwr") else maxf(0.0, ircm - dt * 2.0)
	for id: String in ["fire_btl", "apu_btl"]:
		if at(id) != 1 and _was[id] == 1: _bottle("PRI" if at(id) == 0 else "RES", id == "apu_btl")
		_was[id] = at(id)
	if at("plrt") == 0 and int(_was["plrt"]) != 0: black_hot = not black_hot
	_was["plrt"] = at("plrt")
	if at("trans") != 1 and ac and cb("cb_trans"):          # the transfer pump moves fuel between the cells
		forward = clampf(forward + dt * (0.004 if at("trans") == 0 else -0.004), 0.1, 0.8)
	nav_lights = dc and ((at("lt_anti") != 1 and cb("cb_anticol")) or (at("lt_nav") != 1 and cb("cb_navlt")))
	landing_light = dc and on("srch") and cb("cb_srchlt")
	rwr_on = dc and on("rwr_pwr") and cb("cb_rdrwarn")
	ir_jam = on("ircm")
	ir_warm = ircm >= 5.0
	# RDRCM: ON jams by itself when a radar tracks you, STBY waits for JAM; RF OVRD keeps it quiet
	radar_jam = "off" if not ac or not cb("cb_rdrjamac") or not cb("cb_rdrjamdc") or held("rf_ovrd") else ["auto", "manual", "off"][clampi(at("rdrcm"), 0, 2)]
	flares_auto = dc and cb("cb_chaff") and is_at("cm_arm", "ARM") and is_at("cm_prog", "PGRM")
	horn_off = not dc or not cb("cb_engwarn")
	salvo = QTY[clampi(at("rkt_qty"), 0, 2)]
	var held_back := ""
	if not dc or not cb("cb_fcdc"): held_back = "FIRE CONTROL has no power"
	elif not is_at("master_arm", "ARM"): held_back = "MASTER stands at %s: switch it to ARM" % ("SAFE" if is_at("master_arm", "SAFE") else "OFF")
	no_guns = held_back if held_back != "" else ("GUN stands at OFF: switch it to NORM" if is_at("gun", "OFF") else "")
	no_rockets = held_back if held_back != "" else ("RKT stands at %s: switch it to NORM" % ("OFF" if is_at("rkt", "OFF") else "GND STOW") if not is_at("rkt", "NORM") else ("" if cb("cb_rktelex") else "The rockets' circuit breaker is out"))
	no_missiles = held_back if held_back != "" else ("MSL stands at OFF: switch it ON" if not on("msl") else "")
	_hint("canjet", is_at("canjet", "TURNED"), "CANOPY JETTISON is turned, not pushed. The canopy stays on")
	_hint("jett", dc and ["j_lo", "j_li", "j_ri", "j_ro"].any(func(k: String) -> bool: return is_at(k, "JETT")), "JETTISON: the ground pins are in, the stores stay on")


# --- radios -------------------------------------------------------------------------------------------------
const UHF := ["251.000", "243.000", "278.400", "305.000"]
const VHF := ["36.050", "41.275", "124.000", "46.900"]

func uhf_freq() -> String:
	if is_at("uhf_sel", "GUARD"): return "243.000"
	if is_at("uhf_sel", "PRESET"): return UHF[clampi(at("uhf_pre"), 0, 3)]
	return "%d%d%d.%d%s" % [at("uhf_1") + 2, at("uhf_2"), at("uhf_3"), at("uhf_4"), ["00", "25", "50", "75"][clampi(at("uhf_5"), 0, 3)]]


## The ADF hears a beacon on its frequency: the base, or a landing zone.
func beacon() -> Array:
	var kc := (at("adf_c") + 1) * 100 + at("adf_f1") * 10
	if kc == BEACON_BASE: return ["BASE", air["base"]]
	for p: Array in places:
		if int(p[0]) == kc: return [p[1], p[2]]
	return []


func _find_places() -> void:
	places.clear()
	for z: Dictionary in MapLayout.LANDING_ZONES:
		places.append([BEACON_BASE + 10 * (places.size() + 1), String(z.get("name", "LZ")), Vector3(z["center"].x, 0.0, z["center"].y)])


# --- lamps ----------------------------------------------------------------------------------------------------
func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var nr: float = air["rpm"]
	var fires: Array = air["fire"]
	var hurt: Array = air["engine_hurt"]
	var lbs := float(air["fuel_kg"]) * LB
	var c := {}
	c["FUEL_LOW_FWD"] = lbs * forward < 200.0
	c["FUEL_LOW_AFT"] = lbs * (1.0 - forward) < 250.0
	c["PRI_HYD_PSI"] = not hyd[0]
	c["UTIL_HYD_PSI"] = not hyd[1]
	c["OIL_LOW_PRI_HYD"] = not (air["hyd"] as Array)[0]
	c["OIL_LOW_UTIL_HYD"] = not (air["hyd"] as Array)[1]
	c["OIL_PSI_ACC_PUMP"] = nr < 0.3 and apu < 90.0
	c["MAN_STAB"] = not stab_auto
	c["ASE"] = not (on("ase_pitch") and on("ase_roll") and on("ase_yaw"))
	c["ADS"] = not on("pitot")
	c["CHIPS_MAIN_XMSN"] = float(air["xmsn"]) < 0.6
	c["VIB_GRBX"] = float(air["tail"]) < 0.35
	c["TEMP_TR"] = air["tail_leak"]
	c["SHAFT_DRIVEN_COMP"] = nr < 0.3 and apu < 90.0
	c["CHARGER"] = not ac
	c["RTR_BK"] = braked
	c["CANOPY"] = is_at("canjet", "TURNED")
	c["EXT_PWR"] = ext
	c["ENG_ICE"] = held("ice_test") and ac
	c["PNVS"] = is_at("pnvs", "PNVS") and flir < 8.0
	c["IR_JAM"] = on("ircm") and ircm < 5.0
	c["APU_FAIL"] = apu_fail
	c["ECS"] = is_at("encu", "OFF")
	c["MISSILE"] = false; c["ROCKET"] = not cb("cb_rktelex"); c["GUN"] = false
	c["RDR_JAM"] = air["jam_hot"]
	c["IFF"] = is_at("iff_code", "ZERO")
	c["BLADE_ANTI_ICE_FAIL"] = is_at("blade", "TEST")
	for e in 2:
		var n := str(e + 1)
		c["CHIPS_ENG_" + n] = hurt[e]
		c["OIL_PSI_ENG_" + n] = eng[e].oil_psi < 22.0
		c["OIL_PSI_NOSE_GRBX_" + n] = eng[e].np < 20.0
		c["OIL_PSI_MAIN_XMSN_" + n] = nr < 0.3 or air["xmsn_dry"]
		c["OIL_HOT_MAIN_XMSN_" + n] = air["xmsn_dry"]
		c["GEN_" + n] = not gen[e]
		c["RECT_" + n] = not gen[e]
		c["FUEL_PSI_ENG_" + n] = eng[e].ng < 40.0
	var calls := c.duplicate()
	for k: String in ["EXT_PWR", "PNVS", "IR_JAM"]: calls.erase(k)
	# the green ones only tell
	c["APU_ON"] = apu > 95.0
	c["BOOST_PMP_ON"] = on("boost") and is_at("xfeed", "AFT TK") and ac
	c["ENG_1_ANTI_ICE"] = on("inlet") and ac and eng[0].driving()
	c["ENG_2_ANTI_ICE"] = on("inlet") and ac and eng[1].driving()
	c["EXT_EMP"] = on("ext_tk")
	c["FUEL_XFR"] = at("trans") != 1 and ac
	_hint("boost", on("boost") and not is_at("xfeed", "AFT TK"), "BOOST runs only with CROSSFEED at AFT TK")
	var test := held("press_test") and dc
	var dim := 1.0 if knob("lt_inst") < 0.05 else 0.45       # INST lights on: the warning lights are dimmed
	var lamps := dc and cb("cb_caut")
	for k: String in c:
		lit["C_" + k] = dim if lamps and (c[k] or test) else 0.0
	if _spare.is_empty():
		for id: String in items:
			if id.begins_with("C_") and not c.has(id.substr(2)): _spare.append(id)
	for id in _spare: lit[id] = dim if test and lamps else 0.0
	var warned := dc and cb("cb_engwarn")
	_lamp("MC", master_caution(calls, dc) and fmod(t, 0.7) < 0.45 or test)
	_lamp("LOW_RPM", warned and nr < 0.94 or test)
	_lamp("HIGH_RPM", warned and nr > 1.04 or test)
	_lamp("ENG1_OUT", warned and eng[0].ng < 55.0 or test)
	_lamp("ENG2_OUT", warned and eng[1].ng < 55.0 or test)
	_lamp("CHOP", dc and is_at("chop", "CHOP") or test)
	_lamp("FIRE_APU", test)
	_lamp("BUCS", dc and at("bucs") != 1 or test)
	var ft := dc and at("fire_test") != 0 and cb("cb_fire1")
	_lamp("T1", dc and fires[0] or ft)
	_lamp("T2", dc and fires[1] or ft)
	_lamp("APU_T", ft)
	_lamp("BD_PRI", dc and _used.has("PRI") or test)
	_lamp("BD_RES", dc and _used.has("RES") or test)
	var hot := dc and is_at("master_arm", "ARM")
	_lamp("ARM", hot or test)
	_lamp("SAFE", dc and is_at("master_arm", "SAFE") or test)
	_lamp("TWHEEL", dc and is_at("tailwheel", "UNLOCK") and cb("cb_twhllock") or test)
	_lamp("FUEL_XFER", c["FUEL_XFR"] or test)
	_lamp("RDR_JAM", ac and is_at("rdrcm", "ON") and not held("rf_ovrd") or test)
	_lamp("CM_ARM", dc and is_at("cm_arm", "ARM") and cb("cb_chaff"))
	_lamp("EMER_PWR", dc and (eng[0].tgt > 867.0 or eng[1].tgt > 867.0))
	for e in 2:
		_lamp("START%d" % (e + 1), dc and eng[e].starter)
		_lamp("INLET%d" % (e + 1), c["ENG_%d_ANTI_ICE" % (e + 1)])
	_lamp("BLADE_ON", ac and on("blade"))
	var iff := ac and cb("cb_iff") and is_at("iff_master", "NORM")
	var trial := range(5).any(func(k: int) -> bool: return at("iff_m%d" % k) == 0)
	_lamp("iff_go", iff and trial); _lamp("iff_nogo", ac and not iff and trial); _lamp("iff_reply", iff and held("iff_ident"))
	for k in 3: _lamp("RTS%d" % k, dc and at("ics_sel") == k + 2)
	for k in 5: _lamp("Z%d" % k, hot and is_at("rkt", "NORM") and held("zsel_%d" % k))
	var ra := ac and cb("cb_rdralt") and at("lo_set") > 0
	_lamp("LO", ra and float(air["agl"]) < [0, 30, 80, 200][clampi(at("lo_set"), 0, 3)])
	_lamp("HI", ra and float(air["agl"]) > [500, 800, 1400][clampi(at("hi_set"), 0, 2)])


# --- readings ---------------------------------------------------------------------------------------------------
static func _shown(x: float, power: bool, test: bool) -> float:
	return -1.0 if not power else (-2.0 if test else roundf(x))


func _readings(dt: float) -> void:
	var v := val
	var gauges := dc and cb("cb_enginst")
	var test := gauges and is_at("inst_test", "TST")
	var digits := gauges and not is_at("inst_test", "DGT OFF")
	v["displays"] = 1.0 if gauges else 0.0
	v["all_segments"] = 1.0 if test else 0.0
	v["collective"] = float(air["collective"])
	var nr := float(air["rpm"]) * 100.0
	v["nr"] = nr
	var pulling := share[0] + share[1]
	for e in 2:
		var n := str(e + 1)
		var tq := (12.0 + 78.0 * float(air.get("pull", air["collective"]))) * minf(2.0 / maxf(pulling, 1.0), 1.4) * share[e] if governor > 0.9 else (9.0 if share[e] > 0.0 else 0.0)
		follow("tq" + n, tq * clampf(nr / 90.0, 0.0, 1.0), dt, 0.35)
		v["tgt" + n] = eng[e].tgt; v["ng" + n] = eng[e].ng; v["np" + n] = eng[e].np; v["op" + n] = eng[e].oil_psi
		v["tgt%s_dig" % n] = _shown(eng[e].tgt, digits, test)
		v["ng%s_dig" % n] = _shown(eng[e].ng, digits, test)
		v["tq%s_dig" % n] = _shown(v["tq" + n], digits, test)
		follow("hyd" + n, 3000.0 if hyd[e] else 0.0, dt, 0.8)
	var lbs := float(air["fuel_kg"]) * LB
	v["fuel1"] = lbs * forward; v["fuel2"] = lbs * (1.0 - forward)
	v["fuel_ten"] = _shown(lbs / 10.0, digits, test)
	v["accum_psi"] = 3000.0 * accum
	v["oat"] = float(air["oat"])
	v["stab"] = stab
	v["ice"] = move_toward(v.get("ice", 0.0), 1.5 if held("ice_test") and ac else 0.0, dt * 2.0)
	# air data needs no electricity
	v["ias"] = float(air["ias"])
	var ft := maxf(0.0, float(air["alt"]) + (knob("baro") - 0.5) * 1000.0)
	v["alt_100"] = fmod(ft, 1000.0); v["alt_drum"] = floorf(ft / 100.0)
	v["baro"] = roundf((29.92 + (knob("baro") - 0.5)) * 100.0)
	follow("vvi", clampf(float(air["fpm"]) / 1000.0, -6.0, 6.0), dt, 0.6)
	v["slip"] = clampf(float(air["slip"]), -1.0, 1.0)
	var vel: Vector3 = air["vel"]
	var lift := clampf(((vel.y - _vel.y) / maxf(dt, 0.001) / 9.81 + 1.0) / maxf(cos(deg_to_rad(float(air["bank"]))) * cos(deg_to_rad(float(air["pitch"]))), 0.35), -1.5, 3.5)
	_vel = vel
	follow("g", 1.0 if air["on_ground"] else lift, dt, 0.35)
	v["clock_m"] = float(air["minute"]) + fmod(t, 60.0) / 60.0
	v["clock_h12"] = fmod(float(air["hour"]), 12.0) + float(air["minute"]) / 60.0
	# the standby ball: caged it stands level, without power it slowly falls over
	if at("sai_cage") == 1:
		v["sai_pitch"] = move_toward(v.get("sai_pitch", 0.0), 0.0, dt * 40.0)
		v["sai_roll"] = move_toward(v.get("sai_roll", 0.0), 0.0, dt * 40.0)
	elif gyro > 0.5:
		var settle := 1.0 - exp(-dt * 6.0)
		v["sai_pitch"] = lerpf(v.get("sai_pitch", 0.0), float(air["pitch"]), settle)
		v["sai_roll"] = lerpf(v.get("sai_roll", 0.0), float(air["bank"]), settle)
	else:
		v["sai_pitch"] = move_toward(v.get("sai_pitch", 0.0), 9.0, dt)
		v["sai_roll"] = move_toward(v.get("sai_roll", 0.0), 24.0, dt * 2.0)
	# compass and what points somewhere
	v["mag"] = float(air["hdg"])
	var compass := align >= 1.0 and ac and cb("cb_hsi")
	v["hsi_flag"] = 0.0 if compass else 1.0
	if compass: v["hsi"] = float(air["hdg"])
	elif ac and align > 0.0: v["hsi"] = fposmod(float(v.get("hsi", 0.0)) + dt * 14.0, 360.0)      # it hunts while it aligns
	var card: float = v.get("hsi", 0.0)
	v["hdg_bug"] = fposmod(knob("hdg_set") * 360.0 - card, 360.0)
	v["course"] = fposmod(knob("crs_set") * 360.0 - card, 360.0)
	v["course_dig"] = _shown(knob("crs_set") * 359.0, compass, false)
	var home := to_place(air["base"])
	if compass and cb("cb_dplr"): v["brg1"] = fposmod(float(home[0]) - card, 360.0)
	else: v["brg1"] = v.get("brg1", 90.0)
	v["dme10"] = _shown(minf(float(home[1]) / 100.0, 999.0), compass and cb("cb_dplr"), false)
	if places.is_empty(): _find_places()
	v["adf_kc"] = float((at("adf_c") + 1) * 100 + at("adf_f1") * 10)
	var got := beacon() if dc and cb("cb_adf") and not is_at("adf_mode", "OFF") else []
	if not got.is_empty() and got[0] != heard: say("ADF: " + String(got[0]).to_upper())
	heard = "" if got.is_empty() else String(got[0])
	v["brg2"] = v.get("brg2", 90.0)
	if not got.is_empty() and is_at("adf_mode", "COMP"):
		v["brg2"] = fposmod(float(v["brg2"]) + wrapf(float(to_place(got[1])[0]) - card - float(v["brg2"]), -180.0, 180.0) * (1.0 - exp(-dt * 3.0)), 360.0)
	elif is_at("adf_mode", "LOOP"):
		v["brg2"] = fposmod(float(v["brg2"]) + (at("adf_loop") - 1) * 40.0 * dt, 360.0)
	var ra := ac and cb("cb_rdralt") and at("lo_set") > 0
	follow("ralt", clampf(float(air["agl"]), 0.0, 1500.0) if ra else 0.0, dt, 0.25)
	v["ralt_dig"] = _shown(roundf(float(air["agl"]) / 2.0) * 2.0, ra and float(air["agl"]) < 1500.0, false)
	# counters
	v["flares_left"] = float(air["flares"]) if dc else -1.0
	v["chaff_left"] = float(air["chaff"]) if dc else -1.0
	var rockets := int(air.get("rockets", 0))
	var panel := dc and cb("cb_rktelex") and not is_at("master_arm", "OFF")
	v["zone0"] = _shown(mini(rockets, 24), panel, false)
	v["zone1"] = _shown(maxi(rockets - 24, 0), panel, false)
	for k in [2, 3, 4]: v["zone%d" % k] = _shown(0, panel, false)
	v["uhf_chan"] = at("uhf_pre") + 1; v["vhf_chan"] = at("vhf_pre") + 1
	v["uhf_dig1"] = at("uhf_1") + 2; v["uhf_dig2"] = at("uhf_2"); v["uhf_dig3"] = at("uhf_3"); v["uhf_dig4"] = at("uhf_4"); v["uhf_dig5"] = at("uhf_5") * 25
	v["vhf_dig1"] = at("vhf_1") + 3; v["vhf_dig2"] = at("vhf_2"); v["vhf_dig3"] = at("vhf_3"); v["vhf_dig4"] = at("vhf_4") * 25


## INST, the two consoles, the engine gauges' own lettering and the grip.
func circuits() -> Array:
	var p := (1.0 if ac else 0.6) if dc and cb("cb_prilt") else 0.0
	var inst := knob("lt_inst") * p
	return [0.0, inst, knob("lt_l") * p, knob("lt_r") * p, maxf(inst, 0.25 * knob("inst_dim") if dc else 0.0), knob("lt_l") * p, 0.0]


func flood() -> Vector3:
	if not dc or is_at("lt_flood", "OFF"): return Vector3.ZERO
	return Vector3(0.09, 0.19, 0.17) * (1.0 if is_at("lt_flood", "BRT") else 0.4)


## What the ear hears: loop -> 0..1.
func hum() -> Dictionary:
	return {"apu": apu / 100.0}
