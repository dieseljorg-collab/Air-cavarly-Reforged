class_name Mi8Systems
extends PitSystems
## The Mi-8MT's cockpit: two batteries start the AI-9V auxiliary unit, its air turns the starters of two
## TV3-117 engines, the START button runs the starter by itself and the crew opens the stop-cock when
## there is air enough; two generators and three rectifiers on the rotor, inverters for the gyros until
## then, two hydraulic systems, the AP-34 autopilot, a Doppler navigator, and the weapons panel. The
## order of things follows the published flight manual; numbers are rounded, long waits shortened.
## Breakers here are small switches in rows, with a bar under each row that pushes them all up.

const NDB_KHZ := 602                      # the base's beacon
const FULL_NR := 95.0                     # what the rotor gauge shows at the governed speed
const APU_FULL := 95.0
const LITRE := 0.775                      # kg
const FUEL_LOW := 300.0                   # litres
const START_TIME := 55.0                  # seconds before the starter gives up

var batt := 1.0
var ac := false                           # generators, or the inverter
var gen := [false, false]
var rect := [false, false, false]
var gen_apu := false
var apu := 0.0                            # per cent
var apu_run := false
var apu_lit := false
var eng: Array[PitTurbine] = [PitTurbine.new(), PitTurbine.new()]
var prog := [0.0, 0.0]                    # seconds each engine's automatic start has run (0 = none)
var main_hyd := false
var stby_hyd := false
var gyro_l := 0.0
var gyro_r := 0.0
var compass := 0.0                        # seconds the compass system has run
var trim := 1.0                           # rotor speed asked of the governor
var ap_rp := false
var ap_yaw := false
var held_hdg := 0.0
var spuu_out := false
var dr := false                           # the Doppler computer counts
var way := 0.0                            # km along the course, and to its side
var side := 0.0
var track := 0.0                          # course, degrees
var heater := 0.0
var r863_khz := 127500
var gangs := {}
var _gang_was := {}
var _said := {}
var _wipers := [0, 0]
var _tick := 0


func _init() -> void:
	for e in eng:
		e.idle = 74.0
		e.light_at = 16.0
		e.cut_out = 63.0
		e.idle_np = 52.0
		e.hot = 960.0


func setup(table: Array) -> void:
	super(table)
	gangs = PitModel.record("mi8").get("gangs", {})
	_bars()


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Right side panel. BATTERY I: ON", "batt1", 0, ""],
		["BATTERY II: ON", "batt2", 0, ""],
		["Roof, breakers: push the bar under the first row UP", "cb1", 0, ""],
		["Second bar UP", "cb2", 0, ""],
		["Third bar UP", "cb3", 0, ""],
		["Fourth bar UP", "cb4", 0, ""],
		["Fifth bar UP", "cb5", 0, ""],
		["Sixth bar UP", "cb6", 0, ""],
		["Behind the right seat. INVERTER 115 V: up, HAND", "inv115", 0, ""],
		["Roof. FIRE SYSTEM: up, the extinguishers are armed", "fire_pwr", 0, ""],
		["Roof, left corner. HORIZON AGB-3K: ON, its gyro runs up", "agb_l", 0, ""],
		["Roof, right corner. Right HORIZON: ON", "agb_r", 0, ""],
		["COMPASS SYSTEM GMK-1: ON", "gmk_pwr", 0, ""],
		["Pedestal. Hold LAMP TEST: every lamp lights", "lamp_test", 0, "did"],
		["Roof. Fuel pump of the SERVICE tank: ON", "fp_s", 0, ""],
		["Fuel pump of the LEFT tank: ON", "fp_l", 0, ""],
		["Fuel pump of the RIGHT tank: ON", "fp_r", 0, ""],
		["ROTOR BRAKE: lever down", "rbrake", 0, ""],
		["Collective. THROTTLE grip: left, idle", "throttle", 0, ""],
		["APU START button. Wait for its OIL and SPEED lamps", "apu_start", 1, "apu"],
		["Engine selector: LEFT", "eng_sel", 0, ""],
		["ENGINE START button. Wait for 20 % on the engine tachometer", "eng_start", 1, "spin1"],
		["LEFT STOP-COCK behind the roof panel: OPEN. Wait for 70 %", "cut1", 0, "lit1"],
		["Engine selector: RIGHT", "eng_sel", 1, ""],
		["ENGINE START button. Wait for 20 % on needle 2", "eng_start", 1, "spin2"],
		["RIGHT STOP-COCK: OPEN. Wait for 70 %", "cut2", 0, "lit2"],
		["Dust filter LEFT: ON", "pzu1", 0, ""],
		["Dust filter RIGHT: ON", "pzu2", 0, ""],
		["THROTTLE grip: right. Wait for 95 % rotor", "throttle", 1, "rotor"],
		["Behind the right seat. GENERATOR I: ON", "gen1", 0, ""],
		["GENERATOR II: ON", "gen2", 0, ""],
		["Right side panel. RECTIFIER I: ON", "rect1", 0, ""],
		["RECTIFIER II: ON", "rect2", 0, ""],
		["RECTIFIER III: ON", "rect3", 0, ""],
		["Roof. APU STOP button", "apu_stop", 1, "apu_off"],
		["INVERTER 115 V: down, AUTO", "inv115", 2, ""],
		["INVERTER 36 V: down, AUTO", "inv36", 2, ""],
		["Gyro correction VK-53: ON", "vk53", 0, ""],
		["Tail rotor limiter SPUU-52: ON", "spuu_pwr", 0, ""],
		["Voice warning RI-65: ON", "ri65", 0, ""],
		["Doppler DISS-15: ON", "diss_pwr", 0, ""],
		["Radar altimeter, power: ON", "rv_pwr", 0, ""],
		["Radar altimeter, on the panel: ON", "ra_on", 0, ""],
		["Pedestal, autopilot: press ROLL AND PITCH", "ap_rp", 1, "ap"],
		["Press HEADING", "ap_yaw", 1, "yaw"],
		["Right side panel. BEACON: ON", "beacon", 0, ""],
		["Warning FLASHER: ON", "flasher", 0, ""],
		["PITOT HEAT left: ON", "pvd1", 0, ""],
		["PITOT HEAT right: ON", "pvd2", 0, ""],
		["Roof, left. MASTER SWITCH of rockets and guns: ON, when you are going to need them", "arm", 0, ""],
	]


func ready_words() -> String:
	return "READY. Rotor at 95 %, both generators on, weapons live."


func step_done(key: String) -> bool:
	var e := 1 if key.ends_with("2") else 0
	match key:
		"apu": return apu > 99.0
		"apu_off": return not apu_run
		"spin1", "spin2": return eng[e].driving() or eng[e].ng >= 20.0
		"lit1", "lit2": return eng[e].driving() and eng[e].ng > 70.0
		"rotor": return float(air["rpm"]) > 0.97 and is_at("throttle", "RIGHT")
		"ap": return ap_rp
		"yaw": return ap_yaw
	return false


func step_note(key: String) -> String:
	match key:
		"apu": return "   %d %%" % roundi(apu) if apu > 1.0 else ""
		"spin1", "lit1": return "   %d %%" % roundi(eng[0].ng) if eng[0].ng > 1.0 else ""
		"spin2", "lit2": return "   %d %%" % roundi(eng[1].ng) if eng[1].ng > 1.0 else ""
		"rotor": return "   %d %%" % roundi(float(air["rpm"]) * FULL_NR)
	return ""


func cold() -> void:
	super()
	dc = false; ac = false; gen = [false, false]; rect = [false, false, false]; gen_apu = false
	batt = 1.0; apu = 0.0; apu_run = false; apu_lit = false; prog = [0.0, 0.0]
	main_hyd = false; stby_hyd = false
	gyro_l = 0.0; gyro_r = 0.0; compass = 0.0; trim = 1.0; heater = 0.0
	ap_rp = false; ap_yaw = false; held_hdg = 0.0; spuu_out = false
	dr = false; way = 0.0; side = 0.0; track = 0.0
	for e in eng:
		e.cold(float(air["oat"]))
	_said.clear()
	_bars()


func _bars() -> void:
	for g: String in gangs: _gang_was[g] = at(g)


const FLYING := {"batt1": "ON", "batt2": "ON", "inv115": "AUTO", "inv36": "AUTO", "fire_pwr": "EXTINGUISH", "lamp_test": 1, "fp_s": "ON", "fp_l": "ON", "fp_r": "ON", "rbrake": "OFF",
	"throttle": "RIGHT", "apu_mode": "START", "eng_mode": "START", "cut1": "OPEN", "cut2": "OPEN", "ecl1": "MIDDLE", "ecl2": "MIDDLE", "erd1": "ON", "erd2": "ON", "pzu1": "ON", "pzu2": "ON",
	"gen1": "ON", "gen2": "ON", "rect1": "ON", "rect2": "ON", "rect3": "ON", "gen_apu": "OFF", "agb_l": "ON", "agb_r": "ON", "vk53": "ON", "spuu_pwr": "ON", "ri65": "ON", "gmk_pwr": "ON",
	"diss_pwr": "ON", "rv_pwr": "ON", "ra_on": "ON", "beacon": "ON", "flasher": "ON", "pvd1": "ON", "pvd2": "ON", "arm": "ON", "hyd_main": "ON", "hyd_stby": "READY", "fire_t1": "OPEN",
	"fire_t2": "OPEN", "aso_pwr": "ON", "ark9_mode": "COMPASS", "ark9_bd": "MAIN", "ark9_b": "4", "ark9_d": "6", "fuel_sel": "ALL", "gun_sel": "UPK", "pitot_sel": "BOTH", "n2_trim": 1}


func quick_start(rotor: float) -> void:
	for id: String in FLYING:
		put(id, FLYING[id])
	for g: String in gangs:
		put(g, "UP")
		for id: String in gangs[g]: put(id, "ON")
	_bars()
	for e in 2:
		prog[e] = 0.0
		if (air["engine_ok"] as Array)[e]:
			eng[e].set_running(rotor)
	apu_run = false
	gyro_l = 30.0; gyro_r = 30.0; compass = 30.0
	trim = 1.0
	spuu_out = false
	ap_rp = true
	if not ap_yaw: held_hdg = float(air["hdg"])
	ap_yaw = true
	batt = maxf(batt, 0.8)
	if air["night"]:
		put("lamp_dim", "NIGHT")
		for id: String in ["lt_l1", "lt_l2", "lt_r1", "lt_r2"]:
			if knob(id) < 0.1:
				put(id, 0.6)


func quick_stop() -> void:
	put("cut1", "SHUT"); put("cut2", "SHUT")
	prog = [0.0, 0.0]


# --- what the MENU's own buttons do to the switches -------------------------------------------------------
func set_lights(yes: bool, dark: bool) -> void:
	put("beacon", "ON" if yes else "OFF")
	put("ano", ("DIM" if dark else "BRIGHT") if yes else "OFF")


func set_landing(yes: bool) -> void:
	put("land_p", "LIGHT" if yes else "FOLDED")
	if not yes: put("land_c", "FOLDED")


func arm_flares(yes: bool) -> void:
	put("aso_ser", "AUTO" if yes else "HAND")
	if yes: put("aso_pwr", "ON")


func unsteady() -> String:
	return "AUTOPILOT AP-34 is off: nothing steadies the aircraft"


## The cockpit is lit red.
func lamp_tint() -> Vector3:
	return Vector3(1.0, 0.13, 0.05)


# --- buttons ---------------------------------------------------------------------------------------------
func press(id: String) -> void:
	match id:
		"apu_start": _start_apu()
		"apu_stop": apu_run = false
		"eng_start": _start_engine()
		"eng_abort":
			for e in 2:
				if prog[e] > 0.0: say("ENGINE START stopped")
				prog[e] = 0.0
		"fb1_1", "fb1_2", "fb1_3", "fb1_4", "fb2_1", "fb2_2", "fb2_3", "fb2_4":
			if not _fed("cb_fwarn"): say("FIRE BOTTLE: no power. Batteries and the fire breakers")
			elif not is_at("fire_pwr", "EXTINGUISH"): say("FIRE BOTTLE: the FIRE SYSTEM switch only tests now. Put it up")
			else: asks.append("bottle")
		"flare":
			if not _fed("cb_flare") or not on("aso_pwr"): say("FLARES: the ASO-2V set behind the right seat has to be ON")
			else: asks.append("flare")
		"ap_rp":
			if ap_rp: ap_rp = false
			else:
				var why := _ap_bar()
				if why == "": ap_rp = true
				else: say("AUTOPILOT: " + why)
		"ap_yaw":
			var why := _ap_bar()
			if why != "": say("AUTOPILOT: " + why)
			elif compass < 3.0: say("AUTOPILOT: heading needs the compass system GMK-1")
			else:
				ap_yaw = true
				held_hdg = float(air["hdg"])
		"ap_yaw_off": ap_yaw = false
		"ap_alt":
			if not ap_rp: say("AUTOPILOT: ROLL AND PITCH first, then HEIGHT")
			elif not air.get("hover", false): asks.append("hover")
		"ap_alt_off":
			if air.get("hover", false): asks.append("hover")
		"spuu_off": spuu_out = not spuu_out
		"p_adi_cage": if _gyro_fed("agb_l"): gyro_l = 30.0
		"c_adi_cage": if _gyro_fed("agb_r"): gyro_r = 30.0
		"dr_on":
			if not doppler(): say("DOPPLER COMPUTER: DISS-15 is off or has no signal")
			dr = dc and on("diss_pwr")
		"dr_off": dr = false
		"dr_l": side -= 1.0
		"dr_r": side += 1.0
		"dr_f": way += 1.0
		"dr_b": way -= 1.0
		"slt_key": put("land_p", "FOLDED" if is_at("land_p", "LIGHT") else "LIGHT")
		"hook_em", "hook_rel": say("LOAD HOOK: nothing hangs on it")
		"pus": if weapons_live(): say("ROCKETS: back to the first pair")
		"ko_start":
			if not _fed("cb_ko") or not on("ko_fan"): say("HEATER KO-50: its FAN has to be ON")
			else: heater = maxf(heater, 0.05)
		"horn": if dc: say("The horn sounds outside")
		"ud_test": if not _fed("cb_arku") or is_at("ud_mode", "OFF"): say("ARK-UD is off")


func _fed(breaker: String) -> bool:
	return dc and on(breaker)


func _start_apu() -> void:
	if apu_run: return
	if not dc: say("APU: no power. Both BATTERIES to ON")
	elif not on("cb_apu"): say("APU: its breaker is down. Push the first bar in the roof UP")
	elif not is_at("apu_mode", "START"): say("APU: the mode switch does not stand at START, it only turns")
	elif not _fed("cb_fps") or not on("fp_s"): say("APU: no fuel. SERVICE tank pump to ON")
	elif not on("cb_apu_ign"): say("APU: no spark, its ignition breaker is down")
	if dc and on("cb_apu"):
		apu_run = true
		sounds.append("relay")


func _start_engine() -> void:
	var e := 1 if is_at("eng_sel", "RIGHT") else 0
	var why := ""
	if not dc: why = "no electrical power"
	elif prog[0] > 0.0 or prog[1] > 0.0: why = "one start at a time, wait for the lamp to go out"
	elif eng[e].driving(): why = "this engine runs, turn the selector to the other"
	elif not on("cb_start"): why = "the breaker is down. First bar in the roof UP"
	elif apu < APU_FULL: why = "no air. The APU has to run first"
	elif on("gen_apu"): why = "the APU feeds its generator. APU GENERATOR to OFF, the starter needs all its air"
	elif not is_at("rbrake", "OFF"): why = "the ROTOR BRAKE is on"
	elif not is_at("throttle", "LEFT"): why = "THROTTLE grip to the left first"
	if why != "":
		say("ENGINE START: " + why)
		return
	prog[e] = 0.001
	sounds.append("relay")


## Why the autopilot will not hold ("" = it does).
func _ap_bar() -> String:
	if not dc or not ac: return "no power, generators or inverter"
	if not on("cb_ap"): return "its breaker is down"
	if not main_hyd: return "no pressure in the main hydraulic system"
	if gyro_l < 3.0: return "the left horizon has to run"
	return ""


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_breakers()
	_power(dt)
	_auxiliary(dt)
	_engines(dt)
	_controls(dt)
	_avionics(dt)
	_tick += 1
	if _tick % 3 == 0:                        # a tenth of a second is soon enough for these
		_weapons()
		_lamps()
	_readings(dt)


func _hint(key: String, when: bool, words: String) -> void:
	if when and not _said.has(key):
		say(words)
		_said[key] = true
	elif not when:
		_said.erase(key)


## A bar moves its whole row of breakers.
func _breakers() -> void:
	for g: String in gangs:
		var now := at(g)
		if now != _gang_was.get(g, now):
			for id: String in gangs[g]: put(id, now)
			sounds.append("click")
		_gang_was[g] = now


func _power(dt: float) -> void:
	var nr: float = air["rpm"]
	for e in 2:
		gen[e] = on("gen%d" % (e + 1)) and nr > 0.88 and float(air["xmsn"]) > 0.0
	var mains: bool = gen[0] or gen[1]
	var fed := false
	for k in 3:
		rect[k] = mains and on("rect%d" % (k + 1))
		fed = fed or rect[k]
	gen_apu = on("gen_apu") and apu > APU_FULL
	fed = fed or gen_apu
	var battery: bool = (on("batt1") or on("batt2")) and batt > 0.02
	if fed and (on("batt1") or on("batt2")): batt = minf(1.0, batt + dt / 300.0)
	elif battery: batt = maxf(0.0, batt - dt / 900.0)
	dc = fed or battery
	ac = mains or (dc and (is_at("inv115", "HAND") or is_at("inv115", "AUTO")))
	_hint("low", dc and not fed and not air["on_ground"], "ONLY THE BATTERIES feed the aircraft")


func _auxiliary(dt: float) -> void:
	var fuel: bool = float(air["fuel_kg"]) > 0.0 and _fed("cb_fps") and on("fp_s")
	if not dc or not on("cb_apu"): apu_run = false
	if apu_run:
		if not apu_lit and apu > 18.0 and fuel and on("cb_apu_ign") and is_at("apu_mode", "START"):
			apu_lit = true
			sounds.append("light")
		if not fuel: apu_lit = false
		apu = minf(100.0 if apu_lit else 25.0, apu + dt * (9.0 if apu < 25.0 else 14.0))
		if not apu_lit and apu >= 25.0:
			if t - float(_said.get("_crank_t", t)) > 6.0: apu_run = false
			elif not _said.has("_crank_t"): _said["_crank_t"] = t
	else:
		apu_lit = false
		_said.erase("_crank_t")
		apu = maxf(0.0, apu - dt * 14.0)


func _engines(dt: float) -> void:
	var nr: float = air["rpm"]
	governor = 0.0
	var pulling := 0
	for e in 2:
		if eng[e].driving(): pulling += 1
	running = pulling > 0
	if dc:                                        # the trim switch on the collective
		if at("n2_trim") == 0: trim = minf(1.03, trim + dt * 0.015)
		elif at("n2_trim") == 2: trim = maxf(0.96, trim - dt * 0.015)
	for e in 2:
		var n := str(e + 1)
		var who := "LEFT" if e == 0 else "RIGHT"
		if prog[e] > 0.0:
			prog[e] += dt
			var stop := ""
			if not dc or not on("cb_start"): stop = "no power"
			elif apu < 60.0: stop = "the APU gave no more air"
			elif prog[e] > START_TIME: stop = "time is up"
			if stop != "":
				prog[e] = 0.0
				say("%s ENGINE: start stopped, %s" % [who, stop])
		eng[e].starter = prog[e] > 0.0
		var ok: bool = (air["engine_ok"] as Array)[e] and not air["crashed"]
		var valve := ok and float(air["fuel_kg"]) > 0.0 and at("fire_t" + n) == 0
		var open := is_at("cut" + n, "OPEN")
		# a running engine draws its fuel by itself; lighting one takes the service tank's pump
		var fuel := valve and open and (eng[e].lit or (_fed("cb_fps") and on("fp_s")))
		var fly := is_at("throttle", "RIGHT") and not is_at("ecl" + n, "BACK")
		var lever := (2 if fly else 1) if open else 0
		var spark: bool = prog[e] > 0.0 and is_at("eng_mode", "START") and on("cb_ign")
		_hint("cut" + n, prog[e] > 9.0 and not open, "%s ENGINE turns: open its STOP-COCK now" % who)
		_hint("nofuel" + n, prog[e] > 3.0 and open and not fuel and not eng[e].lit, "%s ENGINE: no fuel. SERVICE tank pump and shut-off valve" % who)
		_hint("nospark" + n, prog[e] > 9.0 and open and fuel and not spark and not eng[e].lit, "%s ENGINE: no spark. Mode switch to START, ignition breaker up" % who)
		var load := float(air["collective"]) * (1.0 if pulling > 1 else 1.7)
		match eng[e].step(dt, prog[e] > 0.0, spark, fuel, lever, load if lever == 2 else 0.0, nr, air["oat"]):
			"light":
				sounds.append("light")
				if eng[e].cooked: say("HOT START, %s engine: too little air. Open the stop-cock at 20 %% next time" % who.to_lower())
			"cut":
				prog[e] = 0.0
				sounds.append("relay")
			"out":
				if not air["on_ground"] and open: say("%s ENGINE OUT" % who)
		if eng[e].driving():
			governor = maxf(governor, trim if lever == 2 else 0.52)
			share[e] = (1.0 - 0.04 * float(ice(e))) if lever == 2 else 0.0
		else: share[e] = 0.0
	if governor < 0.6 and running:                # both at idle turn the rotor slowly
		for e in 2: share[e] = 1.0 if eng[e].driving() else 0.0


## Hot air for this engine's intake takes a little of its power.
func ice(e: int) -> bool:
	return _fed("cb_ice1" if e == 0 else "cb_ice2") and on("ice_e%d" % (e + 1))


func _controls(_dt: float) -> void:
	var lines: Array = air["hyd"]
	var turning: bool = float(air["rpm"]) > 0.3
	main_hyd = turning and lines[0] and on("hyd_main")
	stby_hyd = turning and not main_hyd and lines[2] and is_at("hyd_stby", "READY") and not held("hyd_off")
	boost = 1.0 if main_hyd or stby_hyd else 0.5
	_hint("hyd", not air["on_ground"] and stby_hyd, "MAIN HYDRAULICS lost: the standby system works, without the autopilot")
	_hint("hyd0", not air["on_ground"] and turning and not main_hyd and not stby_hyd, "NO PRESSURE in both hydraulic systems")
	if _ap_bar() != "":
		ap_rp = false
		ap_yaw = false
	stab_ok = ap_rp


func _gyro_fed(id: String) -> bool:
	return dc and ac and on(id)


## The Doppler sees the ground.
func doppler() -> bool:
	return _fed("cb_diss") and ac and on("diss_pwr") and not air["on_ground"] and absf(float(air["bank"])) < 45.0 and absf(float(air["pitch"])) < 45.0


## Forward and right, metres a second over the ground.
func over_ground() -> Vector2:
	var v: Vector3 = air["vel"]
	var h := deg_to_rad(float(air["hdg"]))
	return Vector2(v.x * sin(h) - v.z * cos(h), v.x * cos(h) + v.z * sin(h))


func ark9_khz(set_: String) -> int:
	return (at("ark9_" + set_) + 1) * 100 + roundi(knob("ark9_%st" % set_) * 90.0)


## The medium wave radio compass hears the base's beacon.
func adf() -> bool:
	return _fed("cb_ark") and ac and is_at("ark9_mode", "COMPASS") and is_at("ark_sel", "MW") \
			and absi(ark9_khz("d" if is_at("ark9_bd", "MAIN") else "b") - NDB_KHZ) <= 8


func _avionics(dt: float) -> void:
	gyro_l = minf(gyro_l + dt, 60.0) if _gyro_fed("agb_l") else maxf(gyro_l - dt * 0.3, 0.0)
	gyro_r = minf(gyro_r + dt, 60.0) if _gyro_fed("agb_r") else maxf(gyro_r - dt * 0.3, 0.0)
	compass = minf(compass + dt, 60.0) if _gyro_fed("gmk_pwr") else 0.0
	heater = move_toward(heater, 1.0, dt * 0.1) if heater > 0.0 and _fed("cb_ko") and on("ko_fan") else 0.0
	var hand := is_at("r863_src", "HAND")
	r863_khz = 100000 + at("r863_w0") * 10000 + at("r863_w1") * 1000 + at("r863_w2") * 100 + at("r863_w3") * 25 if hand else 124000 + at("r863_ch") * 500
	if held("dr_m"): track = fposmod(track - dt * 25.0, 360.0)
	if held("dr_p"): track = fposmod(track + dt * 25.0, 360.0)
	if dr and not on("diss_pwr"): dr = false
	if dr and dc:
		var v: Vector3 = air["vel"]
		var c := deg_to_rad(track)
		way += (v.x * sin(c) - v.z * cos(c)) * dt * 0.001
		side += (v.x * cos(c) + v.z * sin(c)) * dt * 0.001
	nav_lights = dc and (on("beacon") or (on("cb_ano") and not is_at("ano", "OFF")))
	landing_light = (_fed("cb_ll1") and is_at("land_p", "LIGHT")) or (_fed("cb_lr1") and is_at("land_c", "LIGHT")) or (_fed("cb_ll1") and on("taxi"))
	_hint("light", dc and (is_at("land_p", "LIGHT") and not on("cb_ll1") or is_at("land_c", "LIGHT") and not on("cb_lr1")), "LANDING LIGHT: its breaker in the roof is down")
	flares_auto = _fed("cb_flare") and on("aso_pwr") and is_at("aso_ser", "AUTO")
	_hint("gauge", dc and is_at("ud_mode", "RADIO") and _fed("cb_arku"), "ARK-UD: nobody transmits on this channel")
	_hint("drop", at("em_live") + at("em_drop") > 0, "EMERGENCY DROP: no bombs hang on this aircraft")
	_hint("fumes", dc and at("fire_t1") + at("fire_t2") > 0 and not running and not air["on_ground"], "SHUT-OFF VALVES are shut: no fuel for the engines")
	for k in 2:
		var w := at("wip_l" if k == 0 else "wip_r")
		if w > 2 and _wipers[k] <= 2 and not _fed("cb_wip%d" % (k + 1)): say("WIPERS: no power, or the breaker is down")
		_wipers[k] = w


func weapons_live() -> bool:
	return dc and on("arm")


func _weapons() -> void:
	no_guns = ""
	no_rockets = ""
	if not dc: no_guns = "NO POWER FOR THE WEAPONS"
	elif not on("arm"): no_guns = "WEAPONS SAFE: roof, left, MASTER SWITCH to ON"
	no_rockets = no_guns
	if no_guns == "":
		if is_at("gun_sel", "PKT"): no_guns = "GUN SELECTOR stands at PKT: no machine guns fitted"
		elif not on("cb_go1") and not on("cb_go2"): no_guns = "GUNS: their breakers in the roof are down"
		if not on("cb_rs"): no_rockets = "ROCKETS: their breaker in the roof is down"
	salvo = [2, 4, 1][clampi(at("rkt_n"), 0, 2)]


func litres() -> float:
	return float(air["fuel_kg"]) / LITRE


func _lamps() -> void:
	var nr: float = air["rpm"]
	var hurt: Array = air["engine_hurt"]
	var fires: Array = air["fire"]
	var fire: bool = fires[0] or fires[1]
	var fire_test := is_at("fire_pwr", "TEST") and at("fire_ch") > 1
	var armed := weapons_live()
	var low := litres() < FUEL_LOW
	var wrong: bool = low or fire
	var gun: int = air.get("gun", 0)
	var rkt: int = air.get("rockets", 0)
	var side_kmh := absf(over_ground().y) * 3.6
	var fwd_kmh := absf(over_ground().x) * 3.6
	var doors: bool = air["doors"]
	var bottles: int = air["bottles"]
	var auto: bool = prog[0] > 0.0 or prog[1] > 0.0
	var c := {
		"OPB_L": false, "OPB_R": false, "L_BATT": not (rect[0] or rect[1] or rect[2] or gen_apu), "L_6201": false, "L_FIRE": fire or fire_test, "L_FUEL": low,
		"L_XCHIP": float(air["xmsn"]) < 0.6, "L_ICHIP": false, "L_TCHIP": float(air["tail"]) < 0.6, "L_DISS": on("diss_pwr") and not doppler(),
		"DISS_P": on("diss_pwr") and not doppler(), "HOV_OFF": not doppler() or fwd_kmh > 50.0 or side_kmh > 25.0, "LAT_L": side < 0.0, "WAY_B": way < 0.0, "DR_ON": dr,
		"DH": radar() and float(air["agl"]) * 0.3048 < knob("dh_set") * 100.0, "SPUU_OFF": spuu_out or not on("spuu_pwr"),
		"AP_RP": ap_rp, "AP_YAW": ap_yaw, "AP_YAW_OFF": held("ap_yaw_off"), "AP_ALT": air.get("hover", false), "AP_ALT_OFF": held("ap_alt_off"), "R863": on("cb_r863"),
		"F_ENG1": fires[0] or fire_test, "F_ENG2": fires[1] or fire_test, "F_KO50": fire_test, "F_XMSN": fire_test, "F_TEST": is_at("fire_pwr", "TEST"),
		"A_AUTO": apu_run and apu < APU_FULL, "A_OIL": apu > 60.0, "A_RPM": apu > APU_FULL, "A_OVER": false,
		"E_AUTO": auto, "E_STARTER": eng[0].starter or eng[1].starter, "H_MAIN": main_hyd, "H_STBY": stby_hyd,
		"V_1": at("fire_t1") == 1, "V_2": at("fire_t2") == 1, "V_R": at("ring_v") == 1, "V_B": is_at("bypass", "ON") and on("cb_byp"),
		"P_S": on("fp_s") and on("cb_fps"), "P_L": on("fp_l") and on("cb_fpl"), "P_R": on("fp_r") and on("cb_fpr"),
		"I_ICE": false, "I_ON": on("ice_w"), "I_E1": ice(0), "I_E2": ice(1), "I_P1L": ice(0), "I_P2L": ice(0), "I_P1R": ice(1), "I_P2R": ice(1), "I_RIO": on("cb_rio") and on("ice_r"),
		"UD_1": is_at("ud_mode", "NARROW"), "UD_2": is_at("ud_mode", "WIDE"), "UD_3": is_at("ud_mode", "PULSE"), "GMK": on("gmk_pwr") and compass < 6.0,
		"K_IGN": heater > 0.0 and heater < 0.4, "K_FAN": heater >= 0.4, "K_ERR": false,
		"W_MASTER": armed, "W_UPK1": armed and gun > 0 and no_guns == "", "W_UPK2": armed and gun > 0 and no_guns == "", "W_RS": armed and rkt > 0 and no_rockets == "", "W_PUS": armed,
		"W_VZ": false, "W_ESBR": on("cb_esbr") and armed, "W_KMG": false, "W_FKP": on("gun_cam") and on("cb_cam"), "W_R1": rkt < 1, "W_R2": rkt < 1, "W_R5": rkt < 1, "W_R6": rkt < 1,
		"AM_0": gun < 60, "AM_1": true, "AM_2": gun < 60, "RI65": not on("ri65"), "PVD1": on("pvd1") and held("pvd_t1"), "PVD2": on("pvd2") and held("pvd_t2"),
		"RT1": held("t_rt1"), "RT2": held("t_rt2"), "SARPP": is_at("sarpp", "HAND") or nr > 0.3, "CVR": on("cvr_on"), "HORN": held("horn"), "HOOK": false, "DOORS": doors,
		"PZU1": on("pzu1") and eng[0].driving(), "PZU2": on("pzu2") and eng[1].driving(), "GPU_DC": false, "GPU_AC": false, "EQ_T": on("eq_test"),
		"G1_OFF": not gen[0], "G2_OFF": not gen[1], "INV": ac and not gen[0] and not gen[1], "R828": on("r828_pwr"), "IFF_B1": false, "IFF_B2": false, "IFF_SP": is_at("iff_main", "SPARE"),
	}
	for k in 4:
		c["B1_%d" % (k + 1)] = bottles > 1 and is_at("fire_pwr", "EXTINGUISH") and on("cb_fwarn")
		c["B2_%d" % (k + 1)] = bottles > 0 and is_at("fire_pwr", "EXTINGUISH") and on("cb_fwarn")
		c["W_B%d" % (k + 1)] = false
		c["I_S%d" % (k + 1)] = on("ice_w") and on("cb_icew") and floori(fmod(t, 8.0) / 2.0) == k
	for k in 3: c["R%d_OFF" % (k + 1)] = not rect[k]
	for e in 2:
		var n := str(e + 1)
		c["L_OVS" + n] = false
		c["L_OIL" + n] = eng[e].oil_psi < 25.0
		c["L_EMP" + n] = on("chr" + n) and eng[1 - e].ng < 60.0 and eng[e].driving()
		c["L_ERD" + n] = not on("erd" + n)
		c["L_FLT" + n] = false
		c["L_CHIP" + n] = hurt[e]
		c["L_VIB" + n] = hurt[e] or held("t_iv")
		c["L_STOP" + n] = fires[e]
		wrong = wrong or hurt[e]
	var flash := on("flasher") and on("cb_sig")
	var test := is_at("lamp_test", "LAMPS")
	var guns := held("arm_test")
	var bright := 0.45 if is_at("lamp_dim", "NIGHT") else 1.0
	for id: String in lit:
		var yes: bool = c.get(id, false) or test or (guns and (id.begins_with("W_") or id.begins_with("AM_")))
		if yes and not test and flash and id in ["L_FIRE", "L_FUEL", "L_STOP1", "L_STOP2"] and fmod(t, 0.6) > 0.35: yes = false
		lit[id] = bright if yes and dc else 0.0
	if ac and on("ri65"):
		_hint("vfire", fires[0], "RI-65: FIRE IN THE LEFT ENGINE")
		_hint("vfire2", fires[1], "RI-65: FIRE IN THE RIGHT ENGINE")
		_hint("vfuel", low and running, "RI-65: FUEL LOW")


## The radar altimeter measures.
func radar() -> bool:
	return ac and dc and on("cb_rv") and on("rv_pwr") and on("ra_on")


func _readings(dt: float) -> void:
	var v := val
	var nr := float(air["rpm"]) * FULL_NR
	v["collective"] = float(air["collective"])
	v["nr"] = nr
	var pull := float(air["collective"])
	var many := maxf(share[0] + share[1], 1.0)
	for e in 2:
		var n := str(e + 1)
		var T := eng[e]
		v["n1_" + n] = T.ng
		var hot := T.tgt * 1.08 / 100.0
		if held("t_egt0") and not T.lit: hot = 9.0
		elif held("t_egt1") and T.lit: hot = 1.0
		follow("egt" + n, hot if dc else 0.0, dt, 0.4)
		follow("op" + n, T.oil_psi / 14.5 if dc else 0.0, dt, 0.5)
		follow("ot" + n, T.oil_c if dc else -50.0, dt, 0.6)
		follow("epr" + n, clampf(pull * 2.0 / many * share[e] * 1.5 - 0.9, -1.0, 1.0) if governor > 0.9 and share[e] > 0.0 else -1.0, dt, 0.4)
	var dry: bool = air["xmsn_dry"]
	follow("xm_p", (clampf(nr / 60.0, 0.0, 1.0) * (3.6 if not dry else 0.4)) if dc else 0.0, dt, 0.6)
	var warm := 82.0 if nr > 30.0 else float(air["oat"])
	follow("_box", 150.0 if dry and nr > 30.0 else warm, dt, 60.0)
	v["xm_t"] = float(v["_box"]) / 10.0 if dc else -5.0
	follow("mid_t", float(v["_box"]) * 0.85 if dc else -50.0, dt, 1.0)
	follow("tail_t", (150.0 if air["tail_leak"] else float(v["_box"]) * 0.8) if dc else -50.0, dt, 1.0)
	# flight instruments: air data needs no electricity
	v["ias"] = float(air["ias"]) * 1.852
	var alt := float(air["alt"]) * 0.3048
	v["alt"] = maxf(alt + (knob("p_baro_set") - 0.5) * 400.0, 0.0)
	v["alt_km"] = v["alt"]
	follow("vsi", clampf(float(air["fpm"]) * 0.00508, -30.0, 30.0), dt, 0.6)
	v["slip"] = clampf(float(air["slip"]), -1.0, 1.0)
	follow("turn", clampf(float(air["yaw_rate"]) / 3.0, -1.0, 1.0) if dc else 0.0, dt, 0.3)
	_horizon("p", "", gyro_l, _gyro_fed("agb_l"), dt)
	_horizon("c", "c_", gyro_r, _gyro_fed("agb_r"), dt)
	v["mag_hdg"] = float(air["hdg"])
	if compass > 0.0:
		var x: float = v.get("hsi_card", 0.0)
		v["hsi_card"] = fposmod(x + wrapf(float(air["hdg"]) - x, -180.0, 180.0) * (1.0 - exp(-dt / (0.08 if compass > 6.0 else 1.2))), 360.0)
	var card: float = v.get("hsi_card", 0.0)
	v["hdg_bug"] = fposmod(held_hdg - card, 360.0)
	var base := to_place(air["base"])
	var there := adf()
	_swing("adf", float(base[0]) - card if there else 90.0, dt)
	follow("ark9_sig", clampf(1.0 - float(base[1]) / 40000.0, 0.3, 0.95) if there else 0.0, dt, 0.4)
	v["ark9_b_khz"] = ark9_khz("b")
	v["ark9_d_khz"] = ark9_khz("d")
	follow("ralt", clampf(float(air["agl"]) * 0.3048, 0.0, 750.0) if radar() else 0.0, dt, 0.25)
	var g := over_ground()
	var see := doppler()
	follow("hov_fwd", clampf(g.x * 3.6 / 50.0, -1.0, 1.0) if see else 0.0, dt, 0.3)
	follow("hov_side", clampf(g.y * 3.6 / 25.0, -1.0, 1.0) if see else 0.0, dt, 0.3)
	follow("hov_vs", clampf(float(air["fpm"]) * 0.00508, -10.0, 10.0) if see else 0.0, dt, 0.3)
	var fast := see and g.length() > 8.0
	follow("drift", clampf(rad_to_deg(atan2(g.y, g.x)), -45.0, 45.0) if fast else 0.0, dt, 0.5)
	v["gs_kmh"] = roundf(g.length() * 3.6) if fast else 0.0
	v["dr_side"] = absf(side)
	v["dr_way"] = absf(way)
	v["dr_course"] = track
	# fuel, hydraulics, air
	var all := litres()
	var part: float = [0.0, 1.0, 0.41, 0.41, 0.18, 0.0][clampi(at("fuel_sel"), 0, 5)]
	follow("fuel_l", all * part if _fed("cb_fgauge") else 0.0, dt, 0.6)
	follow("hyd_m", 4.6 if main_hyd else 0.0, dt, 0.6)
	follow("hyd_s", 4.6 if stby_hyd else 0.0, dt, 0.6)
	follow("apu_egt", (7.8 if apu < 90.0 else 6.4) if apu_lit else float(air["oat"]) / 100.0, dt, 1.2)
	var drawn: bool = eng[0].starter or eng[1].starter
	follow("apu_air", (1.9 if drawn else 2.5) * apu / 100.0 if apu_lit else 0.0, dt, 0.5)
	v["air_p"] = 47.0
	v["brk_p"] = 31.0 if air["on_ground"] else 0.0
	follow("cab_t", lerpf(float(air["oat"]), 22.0 + knob("ko_temp") * 10.0, heater), dt, 6.0)
	follow("ice_a", (8.0 if on("ice_w") and at("ice_amp") > 0 else 0.0) if ac else 0.0, dt, 0.4)
	# electricity
	var volts := 0.0
	match at("dc_sel"):
		1: volts = 24.0 + batt if on("batt1") else 0.0
		2: volts = 24.0 + batt if on("batt2") else 0.0
		3: volts = 28.0 if gen_apu else 0.0
		4: volts = (28.0 if gen_apu or rect[0] or rect[1] or rect[2] else 24.0 + batt) if dc else 0.0
		5: volts = 28.0 if rect[0] or rect[1] or rect[2] else 0.0
	follow("dc_v", volts, dt, 0.3)
	volts = 0.0
	match at("ac_sel"):
		1: volts = 208.0 if gen[0] else 0.0
		2: volts = 208.0 if gen[1] else 0.0
		4: volts = 115.0 if ac else 0.0
	follow("ac_v", volts, dt, 0.3)
	var rects := int(rect[0]) + int(rect[1]) + int(rect[2])
	var fed := rects > 0 or gen_apu
	for k in 3: follow("rect_a%d" % (k + 1), 210.0 / rects if rect[k] else 0.0, dt, 0.4)
	for k in 2:
		follow("bat_a%d" % (k + 1), ((-20.0 * (1.0 - batt) if fed else 70.0 + (150.0 if apu_run and apu < 60.0 else 0.0)) if on("batt%d" % (k + 1)) and batt > 0.02 else 0.0), dt, 0.4)
		follow("gen_a%d" % (k + 1), 62.0 / (int(gen[0]) + int(gen[1])) if gen[k] else 0.0, dt, 0.4)
	follow("apu_amp", 2.1 if gen_apu else 0.0, dt, 0.4)
	# autopilot: how far its rams reach
	follow("tr_roll", clampf(-float(air["bank"]) / 40.0, -0.8, 0.8) if ap_rp else 0.0, dt, 0.3)
	follow("tr_pitch", clampf(float(air["pitch"]) / 25.0, -0.8, 0.8) if ap_rp else 0.0, dt, 0.3)
	follow("tr_yaw", clampf(float(air["yaw_rate"]) / 25.0, -0.8, 0.8) if ap_yaw else 0.0, dt, 0.3)
	follow("tr_coll", clampf(float(air["fpm"]) / -1500.0, -0.8, 0.8) if air.get("hover", false) else 0.0, dt, 0.3)
	follow("spuu", (knob("spuu_test") - 0.5) * 1.4 if ac and on("spuu_pwr") and on("cb_spuu") and not spuu_out else -0.8, dt, 0.4)
	v["pitch_c"] = 1.0 + 13.0 * pull
	# radios and stores
	v["r863_khz"] = r863_khz if _fed("cb_r863") else 0
	for k in 4: v["r863_w%d" % k] = at("r863_w%d" % k)
	v["r863_ch"] = at("r863_ch") + 1
	v["r828_ch"] = at("r828_ch") + 1
	v["yadro_khz"] = (at("ya_f1") * 1000 + at("ya_f2") * 100 + at("ya_f3") * 10 + at("ya_f4"))
	v["flares_left"] = air["flares"]
	var gun: int = air.get("gun", 0)
	v["ammo_l"] = ceili(gun * 0.5)
	v["ammo_r"] = floori(gun * 0.5)
	v["ammo_0"] = 0
	var sec := fposmod(Time.get_unix_time_from_system(), 60.0)
	v["clk_s"] = floorf(sec)
	v["clk_m"] = float(air["minute"]) + floorf(sec) / 60.0
	v["clk_h"] = fmod(float(air["hour"]) + float(air["minute"]) / 60.0, 12.0)


## An AGB-3K: its ball shows pitch only, the little aeroplane banks.
func _horizon(who: String, ball: String, gyro: float, fed: bool, dt: float) -> void:
	var v := val
	var up := fed and gyro > 3.0
	v[who + "_att_flag"] = 0.0 if up else 1.0
	var pitch: float = v.get("_%s_pitch" % who, 9.0)
	var bank: float = v.get("_%s_bank" % who, 14.0)
	if fed:
		var settle := clampf(gyro / 3.0, 0.0, 1.0)
		pitch = lerpf(pitch, float(air["pitch"]), settle)
		bank = lerpf(bank, float(air["bank"]), settle)
	else:
		pitch = move_toward(pitch, 9.0, dt * 2.0)
		bank = move_toward(bank, 14.0, dt * 2.0)
	v["_%s_pitch" % who] = pitch
	v["_%s_bank" % who] = bank
	v[ball + "pitch"] = pitch + (knob(who + "_adi_set") - 0.5) * 20.0
	v[ball + "roll"] = 0.0
	v[who + "_bird"] = bank


## A bearing needle turns the short way.
func _swing(id: String, to: float, dt: float) -> void:
	var x: float = val.get(id, 90.0)
	val[id] = fposmod(x + wrapf(to - x, -180.0, 180.0) * (1.0 - exp(-dt / 0.35)), 360.0)


func circuits() -> Array:
	var p := (1.0 if ac else 0.6) if dc else 0.0
	return [0.0, knob("lt_l1") * p, knob("lt_r1") * p, knob("lt_r2") * p, knob("lt_l2") * p, knob("lt_r2") * p, 0.0]


func flood() -> Vector3:
	var x := Vector3.ZERO
	if not dc: return x
	for id: String in ["dome_l", "dome_r"]:
		if is_at(id, "WHITE"): x += Vector3(0.22, 0.21, 0.19)
		elif is_at(id, "RED") and air["night"]: x += Vector3(0.10, 0.018, 0.012)
	return x


## What the ear hears: loop -> 0..1.
func hum() -> Dictionary:
	return {"apu": apu / 100.0}
