class_name Bo105Systems
extends PitSystems
## The Bo 105 PAH-1's cockpit: two Allison 250 engines, each started off the battery by a machine that
## becomes its generator; two hydraulic systems, a stability system for the stiff rotor, the Doppler
## navigation set that steers to a grid, and the switch that lets the HOT missiles go. Limits are the
## engine's published ones, rounded; long waits are shortened.

const NAMES := ["1", "2"]

var batt := 1.0                           # charge, 0..1
var ext := false
var gen := [false, false]
var bus := false                          # the main bus is alive
var ac := false                           # an inverter gives alternating current
var eng: Array[PitTurbine] = [PitTurbine.new(), PitTurbine.new()]
var braked := true
var hyd := [false, false]
var gyro := 0.0                           # seconds the gyros have run
var sby := 0.0                            # and the standby horizon's own
var drift := 0.0                          # degrees the compass card has wandered off
var beep := 1.0                           # rotor speed the N2 trim asks for
var typing := false                       # the Doppler set waits for a grid
var typed := ""
var dest: Variant = null                  # a point to steer to; null = the base
var _dopp := 0.0                          # seconds the Doppler set has run
var _thr_was := [0, 0]
var _idle_ok := -9.0
var _said := {}
var _bank_was := 0.0
var _pitch_was := 0.0


func _init() -> void:
	for e in eng:
		e.idle = 62.0
		e.idle_np = 65.0
		e.light_at = 12.0
		e.cut_out = 999.0                 # the pilot lets go of the starter himself
		e.hot = 960.0


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["BATTERY: ON. The voltmeter shows about 24", "batt", 0, ""],
		["Hold TEST IND LIGHTS: every light comes on", "t_ind", 1, "did"],
		["Hold TEST FIRE WARN 1", "t_fire1", 1, "did"],
		["Hold TEST FIRE WARN 2", "t_fire2", 1, "did"],
		["Ceiling. ROTOR BRAKE: forward, OFF", "rbrake", 0, ""],
		["ANTI-COLL light: ON", "lt_anti", 0, ""],
		["Switch deck. XFER pumps: ON", "xfer", 0, ""],
		["FUEL PUMP 1: ON", "pump1", 0, ""],
		["FUEL PUMP 2: ON", "pump2", 0, ""],
		["Collective. STARTER: 1. Wait for 12 % on ENG 1", "starter", 0, "spin1"],
		["THROTTLE 1, the near twist grip: IDLE", "thr1", 1, "eng1"],
		["STARTER: let it go at 58 %", "starter", 1, ""],
		["GEN 1: ON", "gen1", 0, ""],
		["STARTER: 2. Wait for 12 % on ENG 2", "starter", 2, "spin2"],
		["THROTTLE 2, the far twist grip: IDLE", "thr2", 1, "eng2"],
		["STARTER: let it go at 58 %", "starter", 1, ""],
		["GEN 2: ON", "gen2", 0, ""],
		["INV 1: ON, the gyros wake up", "inv1", 0, ""],
		["INV 2: ON", "inv2", 0, ""],
		["SAS PITCH: ON", "sas_p", 0, ""],
		["SAS ROLL: ON", "sas_r", 0, ""],
		["SAS YAW: ON", "sas_y", 0, ""],
		["TRIM: ON", "ftrim", 0, ""],
		["Doppler set. MODE: UTM", "dop_mode", 3, ""],
		["THROTTLE 1: FLY", "thr1", 2, ""],
		["THROTTLE 2: FLY. Wait for 100 % rotor", "thr2", 2, "rotor"],
		["PITOT heat: ON", "pitot", 0, ""],
		["VHF-FM 1 radio: T/R", "fm1_mode", 1, ""],
		["WEAPON: ON, when you are going to need the HOT", "arm", 0, ""],
	]


func ready_words() -> String:
	return "READY. Rotor at 100 %, both generators on, six HOT armed."


func step_done(key: String) -> bool:
	match key:
		"spin1": return eng[0].starter and eng[0].ng > 12.0 or eng[0].driving()
		"spin2": return eng[1].starter and eng[1].ng > 12.0 or eng[1].driving()
		"eng1": return eng[0].ng > 58.0
		"eng2": return eng[1].ng > 58.0
		"rotor": return float(air["rpm"]) > 0.97 and at("thr2") == 2
	return false


func step_note(key: String) -> String:
	match key:
		"spin1", "eng1": return "   N1 %d %%" % roundi(eng[0].ng) if eng[0].ng > 1.0 else ""
		"spin2", "eng2": return "   N1 %d %%" % roundi(eng[1].ng) if eng[1].ng > 1.0 else ""
		"rotor": return "   %d %%" % roundi(float(air["rpm"]) * 100.0)
	return ""


func cold() -> void:
	super()
	dc = false; ext = false; bus = false; ac = false; gen = [false, false]; hyd = [false, false]
	batt = 1.0; gyro = 0.0; sby = 0.0; drift = 0.0; beep = 1.0; _dopp = 0.0
	for e in eng:
		e.cold(float(air["oat"]))
	typing = false
	typed = ""
	dest = null
	_thr_was = [0, 0]
	_said.clear()


const FLYING := {"rbrake": "OFF", "batt": "ON", "ext_pwr": "OFF", "gen1": "ON", "gen2": "ON", "bus": "NORM", "xfer": "ON", "pump1": "ON", "pump2": "ON", "inv1": "ON", "inv2": "ON", "starter": 1,
	"thr1": "FLY", "thr2": "FLY", "hyd1": "ON", "sas_p": "ON", "sas_r": "ON", "sas_y": "ON", "ftrim": "ON", "horn": "ON", "dop_mode": "UTM", "pitot": "ON", "lt_anti": "ON",
	"fm1_mode": "T/R", "uhf_mode": "T/R", "arm": "ON", "elt": "ARM", "fire_t1": "OPEN", "fire_t2": "OPEN"}


func quick_start(rotor: float) -> void:
	for id: String in FLYING:
		put(id, FLYING[id])
	for id: String in items:                      # no breaker stays out
		if items[id]["kind"] == "breaker": put(id, 1.0)
	_thr_was = [2, 2]
	for e in 2:
		if (air["engine_ok"] as Array)[e]:
			eng[e].set_running(rotor)
	gyro = 30.0
	sby = 30.0
	drift = 0.0
	beep = 1.0
	_dopp = 30.0
	batt = maxf(batt, 0.8)
	if air["night"]:
		for id: String in ["lt_inst", "lt_cons"]:
			if knob(id) < 0.1:
				put(id, 0.55)


func quick_stop() -> void:
	put("thr1", "OFF")
	put("thr2", "OFF")
	_thr_was = [0, 0]


# --- what the MENU's own buttons do to the switches -------------------------------------------------------
func set_lights(yes: bool, dark: bool) -> void:
	put("lt_anti", "ON" if yes else "OFF")
	put("lt_nav", "BRT" if yes and dark else "OFF")


func set_landing(yes: bool) -> void:
	put("ldg_sw", "ON" if yes else "OFF")


func unsteady() -> String:
	return "SAS PITCH and ROLL are off: nothing steadies the stiff rotor"


# --- buttons ---------------------------------------------------------------------------------------------
func press(id: String) -> void:
	if id == "idle_rel":
		_idle_ok = t
	elif id.begins_with("k_"):
		_key(id.substr(2))


## The Doppler set's keys: KYBD, six figures of a grid, ENT. BASE steers home again.
func _key(k: String) -> void:
	if not doppler():
		say("DOPPLER is off: turn MODE to UTM")
		return
	match k:
		"kybd":
			typing = true
			typed = ""
			put("dop_disp", "DEST")
		"clr": typed = ""
		"base":
			typing = false
			dest = null
			say("DOPPLER: steering to the BASE")
		"ent":
			if typing and typed.length() == 6:
				dest = Uh60Systems.from_grid(typed)
				typing = false
				say("DOPPLER: steering to GRID " + typed)
			else:
				say("DOPPLER: press KYBD, then six figures, then ENT")
		_:
			if not typing: say("DOPPLER: press KYBD first")
			elif typed.length() < 6: typed += k


func goal() -> Vector3:
	return dest if dest is Vector3 else air["base"]


## The Doppler set is up.
func doppler() -> bool:
	return _dopp > 2.0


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
	_throttles()
	_starter()
	_engines(dt)
	_controls()
	_avionics(dt)
	_lamps()
	_readings(dt)


func _power(dt: float) -> void:
	ext = on("ext_pwr") and air["on_ground"] and air["at_base"] and cb("cb_oextpwr")
	_hint("noext", on("ext_pwr") and not ext, "EXT PWR: there is no ground power here")
	for e in 2:                                   # a machine that still cranks makes no current
		gen[e] = on("gen" + NAMES[e]) and eng[e].driving() and not eng[e].starter and cb("cb_ogen" + NAMES[e])
	var made: bool = ext or gen[0] or gen[1]
	var battery := on("batt") and batt > 0.02 and cb("cb_obat")
	var cranking := eng[0].starter or eng[1].starter
	if made and on("batt"):
		batt = minf(1.0, batt + dt / 300.0)
	elif battery and not made:
		batt = maxf(0.0, batt - dt / (80.0 if cranking else 600.0))
	dc = battery or made
	# with one generator the tie carries the inverters and the Doppler set
	bus = dc and (ext or (gen[0] and gen[1]) or not made or is_at("bus", "NORM") and cb("cb_obustie"))
	ac = dc and (on("inv1") and cb("cb_oinv1") or on("inv2") and cb("cb_oinv2") and bus)


## The idle stops keep a grip from being rolled off by accident.
func _throttles() -> void:
	for e in 2:
		var id := "thr" + String(NAMES[e])
		var now := at(id)
		if now == _thr_was[e]:
			continue
		if _thr_was[e] >= 1 and now == 0 and eng[e].driving() and t - _idle_ok > 8.0 and not held("idle_rel"):
			put(id, 1)
			now = 1
			say("Press IDLE STOP on the collective first, then roll the throttle off")
		_thr_was[e] = now


func _starter() -> void:
	for e in 2:
		var n: String = NAMES[e]
		var pull := at("starter") == e * 2
		var able := dc and batt > 0.12 and cb("cb_start" + n) and not on("gen" + n) and not on("rbrake")
		_hint("nopower" + n, pull and not dc, "STARTER: no power. BATTERY to ON")
		_hint("weak" + n, pull and dc and batt <= 0.12, "STARTER: the battery is too weak. Start from the MENU")
		_hint("relay" + n, pull and dc and not cb("cb_start" + n), "STARTER %s: its circuit breaker is out" % n)
		_hint("isgen" + n, pull and dc and on("gen" + n) and not eng[e].driving(), "GEN %s is ON: a generator does not crank. Set it to OFF first" % n)
		_hint("brk" + n, pull and dc and on("rbrake"), "ROTOR BRAKE is ON: let it go before you start")
		var turning := pull and able
		if turning != eng[e].starter:
			sounds.append("relay")
			if not turning and eng[e].lit and eng[e].ng < 38.0:
				say("STARTER let go too early: engine %s dies. Throttle OFF and start again" % n)
		eng[e].starter = turning
		_hint("long" + n, turning and eng[e].ng > 60.0, "Engine %s runs by itself: let the STARTER go" % n)


func _engines(dt: float) -> void:
	var nr: float = air["rpm"]
	if on("rbrake") and nr > 0.4:
		put("rbrake", "OFF")
		say("ROTOR BRAKE: only below 40 % rotor speed")
	braked = on("rbrake")
	if dc:
		if is_at("n2_trim", "+"): beep = minf(1.03, beep + 0.015 * dt)
		elif is_at("n2_trim", "-"): beep = maxf(0.95, beep - 0.015 * dt)
	var pulling := 0
	governor = 0.0
	for e in 2:
		if eng[e].driving():
			governor = maxf(governor, beep if at("thr" + NAMES[e]) == 2 else eng[e].idle_np * 0.01)
			pulling += 1
	running = pulling > 0 and not braked
	for e in 2:
		var n: String = NAMES[e]
		var ok: bool = (air["engine_ok"] as Array)[e] and not air["crashed"]
		# the pump in the supply tank lifts the fuel for the start; a running engine draws its own
		var wet := on("pump" + n) and dc and cb("cb_opump" + n) or eng[e].lit
		var fuel := ok and float(air["fuel_kg"]) > 0.0 and at("fire_t" + n) == 0 and cb("cb_fuel" + n) and wet
		var lever := at("thr" + n)
		var load := float(air["collective"]) * (1.0 if pulling > 1 else 1.7)
		match eng[e].step(dt, true, eng[e].starter, fuel, lever, load if lever == 2 else 0.0, nr, air["oat"]):
			"light":
				sounds.append("light")
				if eng[e].cooked: say("HOT START, engine %s: fuel came before the air. Wait for 12 %% N1 next time" % n)
			"out":
				if not air["on_ground"] and lever > 0: say("ENGINE %s OUT" % n)
		_hint("nofuel" + n, eng[e].starter and lever > 0 and not eng[e].lit and eng[e].ng > 24.0 and not fuel, ("The red lever on the ceiling shuts the fuel off: push it forward" if at("fire_t" + n) == 1 else "No fuel: PUMP %s to ON" % n))
		share[e] = (0.95 if on("aice" + n) and cb("cb_oaice" + n) else 1.0) if running and eng[e].driving() and (lever == 2 or governor < 0.9) else 0.0


func _controls() -> void:
	var lines: Array = air["hyd"]
	for e in 2:
		hyd[e] = float(air["rpm"]) > 0.3 and lines[e] and at("hyd_test") != e * 2
	if is_at("hyd1", "OFF"): hyd[0] = false
	boost = 1.0 if hyd[0] or hyd[1] else 0.55
	var sas := ac and cb("cb_sas") and not is_at("sas_test", "TEST")
	stab_ok = sas and (on("sas_p") or on("sas_r"))


func _avionics(dt: float) -> void:
	gyro = minf(gyro + dt, 60.0) if ac else maxf(gyro - dt * 0.3, 0.0)
	sby = minf(sby + dt, 60.0) if dc and cb("cb_horizon") else maxf(sby - dt * 0.15, 0.0)
	if is_at("slave", "SL"): drift = move_toward(drift, 0.0, dt * 2.0)
	elif ac: drift += dt * 0.03
	_dopp = _dopp + dt if bus and not is_at("dop_mode", "OFF") and cb("cb_dopp") else 0.0
	nav_lights = dc and (on("lt_anti") and cb("cb_oacoll") or not is_at("lt_nav", "OFF") and cb("cb_onavlt"))
	landing_light = dc and on("ldg_sw") and cb("cb_ldg")
	horn_off = not on("horn") or not dc or not cb("cb_rpm")
	if not dc: no_missiles = "WEAPON: no electrical power"
	elif not on("arm"): no_missiles = "WEAPON switch stands at OFF"
	elif not cb("cb_hot"): no_missiles = "HOT: its circuit breaker is out"
	elif not ac: no_missiles = "HOT: the sight has no current. INV 1 or 2 to ON"
	else: no_missiles = ""
	_hint("jett", at("jett_l") == 0 or at("jett_r") == 0, "JETTISON: the ground pins are in, the tubes stay on")
	_hint("elt", on("elt") and dc, "ELT: calling on the guard frequency")


func _lamp(id: String, yes: bool, bright := 1.0) -> void:
	lit[id] = bright if yes else 0.0


func _lamps() -> void:
	var nr: float = air["rpm"]
	var hurt: Array = air["engine_hurt"]
	var fires: Array = air["fire"]
	var test := held("t_ind") and dc
	var c := {}
	for e in 2:
		var n: String = NAMES[e]
		c["OIL_P_" + n] = eng[e].oil_psi < 30.0
		c["CHIP_" + n] = hurt[e]
		c["FUEL_P_" + n] = not (on("pump" + n) and cb("cb_opump" + n)) and not eng[e].lit or float(air["fuel_kg"]) <= 0.0
		c["FUEL_V_" + n] = at("fire_t" + n) == 1
		c["HYD_" + n] = not hyd[e]
		c["GEN_" + n] = not gen[e]
		c["INV_" + n] = not (on("inv" + n) and cb("cb_oinv" + n) and (n == "1" or bus))
		c["ENG_%s_OUT" % n] = eng[e].ng < 55.0
	c["XMSN_OIL_P"] = nr < 0.3 or air["xmsn_dry"]
	c["XMSN_OIL_T"] = air["xmsn_dry"] or float(air["xmsn"]) < 0.5
	c["BAT_DISCH"] = not (ext or gen[0] or gen[1])
	c["FUEL_LOW"] = float(air["fuel_kg"]) < float(air["fuel_full"]) * 0.15
	c["ROTOR_RPM"] = nr < 0.95 or nr > 1.045
	c["SAS"] = not (stab_ok and on("sas_p") and on("sas_r") and on("sas_y"))
	c["DOORS"] = air["doors"]
	c["DOPPLER"] = not doppler()
	c["VHF_FM_1"] = not is_at("fm1_mode", "OFF")          # the green ones only tell what is switched on
	c["VHF_FM_2"] = not is_at("fm2_mode", "OFF")
	c["PITOT_HTR"] = on("pitot") and cb("cb_opitot")
	c["HEAT_ON"] = on("heat") and cb("cb_oheater")
	c["LDG_LT"] = landing_light
	c["EXT_PWR"] = ext
	var dim := 0.4 if is_at("warn_dim", "DIM") else 1.0
	var powered := dc and cb("cb_warn")
	for k: String in c:
		_lamp("C_" + k, powered and (test or c[k]), dim)
	for e in 2:
		_lamp("FIRE" + NAMES[e], dc and cb("cb_fire" + NAMES[e]) and (fires[e] or held("t_fire" + NAMES[e]) or test))
	_lamp("MM_LIMIT", dc and (test or float(val.get("mm", 0.0)) > 80.0))
	_lamp("RPM_LO", powered and (test or nr < 0.95))
	_lamp("RPM_HI", powered and (test or nr > 1.045))
	_lamp("ARMED", dc and (on("arm") or test))
	_lamp("HOTRDY", no_missiles == "" or test)
	var bulbs := bus and is_at("dop_mode", "LAMP")
	_lamp("DOP_MEM", bulbs or doppler() and is_at("dop_mode", "BKUP"))
	_lamp("DOP_MAL", bulbs or dc and not is_at("dop_mode", "OFF") and not doppler())
	_lamp("DOP_KBD", bulbs or doppler() and typing)


func _readings(dt: float) -> void:
	var v := val
	var nr := float(air["rpm"]) * 100.0
	v["displays"] = 1.0 if ac else 0.0
	v["collective"] = float(air["collective"])
	v["nr"] = nr
	var pulling := share[0] + share[1]
	for e in 2:
		var n: String = NAMES[e]
		v["np" + n] = eng[e].np * (beep if share[e] > 0.0 and at("thr" + n) == 2 else 1.0) if eng[e].np < nr else nr
		v["ng" + n] = eng[e].ng
		var tq := (9.0 + 68.0 * float(air.get("pull", air["collective"]))) * minf(2.0 / maxf(pulling, 1.0), 1.45) * share[e] if governor > 0.9 else (7.0 if share[e] > 0.0 else 0.0)
		follow("tq" + n, tq * clampf(nr / 90.0, 0.0, 1.0) if dc and cb("cb_otq") else 0.0, dt, 0.35)
		follow("tot" + n, eng[e].tgt / 100.0 if dc and cb("cb_otot") else 0.0, dt, 0.2)
		follow("oilp" + n, eng[e].oil_psi * 0.12 if dc and cb("cb_ooil") else 0.0, dt, 0.5)
		follow("oilt" + n, eng[e].oil_c * 0.92 if dc and cb("cb_ooil") else -50.0, dt, 0.5)
	follow("totd", clampf(eng[0].tgt - eng[1].tgt, -100.0, 100.0) if dc else 0.0, dt, 0.4)
	follow("xmp", (0.0 if nr < 5.0 else (2.6 * clampf(nr / 60.0, 0.0, 1.0) if not air["xmsn_dry"] else 0.3)) if dc and cb("cb_oxmsn") else 0.0, dt, 0.8)
	follow("_xm_heat", (78.0 if not air["xmsn_dry"] else 145.0) if nr > 30.0 else float(air["oat"]), dt, 60.0)
	follow("xmt", v["_xm_heat"] if dc and cb("cb_oxmsn") else -50.0, dt, 0.5)
	follow("fuel", float(air["fuel_kg"]) / 100.0 if dc and cb("cb_ofuelqty") else 0.0, dt, 0.6)
	var cranking := eng[0].starter or eng[1].starter
	follow("volt", 28.0 if ext or gen[0] or gen[1] else ((21.0 + 3.5 * batt - (6.0 if cranking else 0.0)) if dc else 0.0), dt, 0.15)
	# the hub is one stiff piece: every push of the stick bends the mast
	var bank: float = air["bank"]
	var pitch: float = air["pitch"]
	var jerk := (absf(wrapf(bank - _bank_was, -180.0, 180.0)) + 1.4 * absf(pitch - _pitch_was)) / maxf(dt, 0.001)
	_bank_was = bank
	_pitch_was = pitch
	var bend := 0.0 if nr < 20.0 else clampf(9.0 + float(air["ias"]) * 0.10 + jerk * 0.55, 0.0, 100.0)
	if at("mm_test") == 2: bend = 90.0
	elif at("mm_test") == 0: bend = 50.0
	follow("mm", bend if dc else 0.0, dt, 0.25)
	# flight instruments: air data needs no electricity
	v["ias"] = float(air["ias"])
	v["alt"] = float(air["alt"]) + (knob("p_baro_set") - 0.5) * 1000.0
	v["baro"] = roundf(2992.0 + (knob("p_baro_set") - 0.5) * 100.0)
	follow("vvi", clampf(float(air["fpm"]) / 1000.0, -3.0, 3.0), dt, 0.6)
	v["att_flag"] = 0.0 if ac and gyro > 6.0 else 1.0
	v["s_flag"] = 0.0 if sby > 4.0 else 1.0
	_horizon("", ac, gyro, dt)
	_horizon("s_", dc, sby, dt)
	v["pitch"] = float(v["pitch"]) + (knob("adi_pitch") - 0.5) * 20.0
	var compass := ac and gyro > 3.0
	v["hsi_flag"] = 0.0 if compass else 1.0
	if compass: v["hsi_card"] = fposmod(float(air["hdg"]) + drift, 360.0)
	elif not v.has("hsi_card"): v["hsi_card"] = 0.0
	v["mag_hdg"] = float(air["hdg"])
	_navigate(dt)
	for r: Array in [["fm1", 26.0], ["fm2", 26.0], ["uhf", 225.0]]:
		var id: String = r[0]
		v[id + "_khz"] = roundf((float(r[1]) + at(id + "_mhz")) * 100.0 + at(id + "_dec") * 5.0) if not is_at(id + "_mode", "GUARD") else (4050.0 if id != "uhf" else 24300.0)
	var sec := fposmod(Time.get_unix_time_from_system(), 60.0)
	v["clk_s"] = floorf(sec)
	v["clk_m"] = float(air["minute"])
	v["clk_h"] = fmod(float(air["hour"]) + float(air["minute"]) / 60.0, 12.0)


## A horizon stands up as its gyro gains speed and leans over when it dies.
func _horizon(who: String, power: bool, ran: float, dt: float) -> void:
	var p := who + "pitch"
	var r := who + "roll"
	if ran > 1.0 and (power or ran > 4.0):
		var settle := clampf(ran / 6.0, 0.0, 1.0)
		val[p] = lerpf(val.get("_" + p, 10.0), float(air["pitch"]), settle)
		val[r] = lerpf(val.get("_" + r, 22.0), float(air["bank"]), settle)
	else:
		val[p] = move_toward(val.get("_" + p, 10.0), 10.0, dt * 3.0)
		val[r] = move_toward(val.get("_" + r, 22.0), 22.0, dt * 3.0)
	val["_" + p] = val[p]
	val["_" + r] = val[r]


## The Doppler set measures its own way over the ground, so it knows where it is without any station.
func _navigate(dt: float) -> void:
	var v := val
	var up := doppler()
	var to := to_place(goal())
	var course: float = to[0]
	var hdg: float = air["hdg"]
	var vel: Vector3 = air["vel"]
	var speed := Vector2(vel.x, vel.z).length()
	var track := fposmod(rad_to_deg(atan2(vel.x, -vel.z)), 360.0) if speed > 1.0 else hdg
	if up:
		var x: float = v.get("brg1", 90.0)
		v["brg1"] = fposmod(x + wrapf(course - hdg - x, -180.0, 180.0) * (1.0 - exp(-dt / 0.35)), 360.0)
	elif not v.has("brg1"): v["brg1"] = 90.0
	var h := 0.0
	var side := 0.0
	if up and is_at("dop_ind", "HOV"):                    # drift, full scale at 5 m/s
		var a := deg_to_rad(hdg)
		side = clampf((vel.x * cos(a) + vel.z * sin(a)) / 5.0, -1.0, 1.0)
		h = clampf((vel.x * sin(a) - vel.z * cos(a)) / 5.0, -1.0, 1.0)
	elif up:
		side = clampf(wrapf(course - (track if speed > 8.0 else hdg), -180.0, 180.0) / 30.0, -1.0, 1.0)
	follow("dop_v", side, dt, 0.3)
	follow("dop_h", h, dt, 0.3)
	v["dop_flag"] = 0.0 if up else 1.0
	var l := -1.0
	var r := -1.0
	if bus and is_at("dop_mode", "LAMP"):
		l = 88888.0
		r = 8888.0
	elif up and is_at("dop_mode", "TEST"):
		l = 0.0
		r = 60.0 if _dopp > 6.0 else 0.0
	elif up:
		match at("dop_disp"):
			0: l = 0.0; r = 0.0                            # wind: km/h, from
			1: l = roundf(absf(sin(deg_to_rad(wrapf(course - track, -180.0, 180.0))) * float(to[1]))); r = roundf(absf(wrapf(course - track, -180.0, 180.0)))
			2: l = roundf(speed * 3.6); r = roundf(track)
			3:
				var g := Uh60Systems.to_grid(air["pos"])
				l = float(g.left(3)); r = float(g.right(3))
			4: l = minf(roundf(float(to[1]) / 10.0) * 10.0, 99999.0); r = roundf(course)
			5:
				var g := typed if typing else Uh60Systems.to_grid(goal())
				l = float(g.left(3)) if g != "" else -1.0
				r = float(g.substr(3)) if g.length() > 3 else -1.0
	v["dop_l"] = l
	v["dop_r"] = r


func circuits() -> Array:
	var p := 1.0 if bus else (0.6 if dc else 0.0)
	return [0.0, knob("lt_inst") * p, knob("lt_cons") * p, knob("lt_cons") * p, knob("lt_cons") * p, 0.0, 0.0]


func flood() -> Vector3:
	if not dc:
		return Vector3.ZERO
	var x := Vector3(0.08, 0.22, 0.12) * knob("lt_flood")
	if is_at("dome", "GREEN"): x += Vector3(0.05, 0.20, 0.09)
	elif is_at("dome", "WHITE"): x += Vector3(0.30, 0.29, 0.26)
	return x
