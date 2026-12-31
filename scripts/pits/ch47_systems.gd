class_name Ch47Systems
extends PitSystems
## The CH-47D's cockpit: the battery and stored pressure start the APU, the APU's hydraulic pressure
## turns the starters and moves the flight controls until the rotors do; two T55 engines with a
## condition lever and a start switch each, two generators, the AFCS that steadies the aircraft, the
## caution panel, a navigation computer and two displays. The order of things follows the operator's
## manual (TM 55-1520-240-10); numbers are rounded, long waits shortened.

const VOR_10KHZ := 11230                  # the base's aids: 112.30 MHz,
const NDB_KHZ := 602                      # 602 kHz
const TACAN := 26                         # and channel 26X
const APU_FULL := 95.0

var batt := 1.0
var ac := false                           # a generator, or the ground cart
var gen := [false, false]
var gen_apu := false
var ext := false
var apu := 0.0                            # per cent
var apu_lit := false
var util := false                         # the utility hydraulic system has pressure
var flt := [false, false]                 # the two flight control systems
var eng: Array[PitTurbine] = [PitTurbine.new(), PitTurbine.new()]
var gyro := 0.0
var ins := 0.0                            # seconds the inertial navigation has aligned
var beep := [100.0, 100.0]                # per cent rotor speed each engine is trimmed for
var hand := [1.0, 1.0]                    # emergency trim, by hand
var lct := [0.0, 0.0]                     # longitudinal cyclic trim, in knots
var heat := 0.0                           # the cabin heater runs
var dest: Variant = null
var dest_name := "BASE"
var lz := -1
var page := "NAV"                         # of the navigation computer
var typed := ""
var bad_entry := 0.0
var list_at := 0
var mfd := {"c": "map", "p": "hsi"}
var km := {"c": 5.0, "p": 5.0}
var dim := {"c": 1.0, "p": 1.0}
var crs := "INS"
var brg := "TCN"
var adf_khz := NDB_KHZ
var fm_typed := ""
var fm_khz := 36050
var vhf_typed := ""
var vhf_khz := 127850
var hold_ft := 0.0
var hold_hdg := 0.0
var warn := {}
var _ign := [0.0, 0.0]                    # seconds the igniters go on after START was let go
var _said := {}
var _fire_was := 1
var _jump_was := 1


func _init() -> void:
	for e in eng:
		e.idle = 62.0
		e.light_at = 10.0
		e.cut_out = 999.0                 # the crew puts the switch off, nothing does it for them
		e.idle_np = 52.0
		e.hot = 1050.0


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["PARKING BRAKE: pull it out", "pbrake", 1, ""],
		["Overhead. ANTI-COLL light TOP: ON", "anti_top", 1, ""],
		["X FEED: OPEN, either tank feeds both engines", "xfeed", 1, ""],
		["BATT: ON", "batt", 1, ""],
		["FUEL PUMP left AFT: ON", "fp_l_aft", 1, ""],
		["FUEL PUMP left FWD: ON", "fp_l_fwd", 1, ""],
		["FUEL PUMP right AFT: ON", "fp_r_aft", 1, ""],
		["FUEL PUMP right FWD: ON", "fp_r_fwd", 1, ""],
		["Hold CAUTION LIGHTS TEST: every capsule lights", "ca_test", 0, "did"],
		["Press MASTER CAUTION to answer it", "p_mc", 1, "caution"],
		["APU: hold START, then let it fall back to RUN. Wait for APU ON", "apu", 2, "apu"],
		["APU generator, GEN APU: ON", "gen_apu", 2, ""],
		["PWR XFR 1: ON, pressure for the flight controls", "pxfr1", 1, ""],
		["PWR XFR 2: ON", "pxfr2", 1, ""],
		["Hold FIRE DETECTOR TEST: both handles light", "fire_test", 0, "did"],
		["INS POWER No. 1: ON, it aligns while you start", "ins1", 0, ""],
		["AFCS SYSTEM SEL: BOTH", "afcs", 2, ""],
		["ENGINE IGNITION key, on the console's right side: ON", "ign_key", 1, ""],
		["ENGINE 1 START switch: MOTOR. Wait for 12 % N1", "st1", 1, "spin1"],
		["ENG COND lever 1: GROUND", "ecl1", 1, ""],
		["ENGINE 1: hold START until the fire is lit, let go, wait for 50 % N1", "st1", 2, "lit1"],
		["ENGINE 1 START switch: OFF, it runs by itself", "st1", 0, "off1"],
		["ENGINE 2 START switch: MOTOR. Wait for 12 % N1", "st2", 1, "spin2"],
		["ENG COND lever 2: GROUND", "ecl2", 1, ""],
		["ENGINE 2: hold START until the fire is lit, let go, wait for 50 % N1", "st2", 2, "lit2"],
		["ENGINE 2 START switch: OFF, it runs by itself", "st2", 0, "off2"],
		["ENG COND lever 1: FLIGHT", "ecl1", 2, ""],
		["ENG COND lever 2: FLIGHT. Wait for 100 % rotor", "ecl2", 2, "rotor"],
		["GEN 1: ON", "gen1", 2, ""],
		["GEN 2: ON", "gen2", 2, ""],
		["GEN APU: OFF", "gen_apu", 1, ""],
		["PWR XFR 1: OFF", "pxfr1", 0, ""],
		["PWR XFR 2: OFF", "pxfr2", 0, ""],
		["APU: OFF", "apu", 0, ""],
		["PITOT heat: ON", "pitot", 1, ""],
		["Radar altimeter: LO SET to 50", "p_ra_lo", 1, ""],
		["TACAN: T/R, needle 1 points to the base", "tcn_mode", 2, ""],
		["VHF radio: T/R", "vhf_mode", 1, ""],
		["PARKING BRAKE: push it in", "pbrake", 0, ""],
		["Press MASTER CAUTION once more", "p_mc", 1, "caution"],
	]


func ready_words() -> String:
	return "READY. The rotors are at 100 % and both generators are on."


func step_done(key: String) -> bool:
	var e := 1 if key.ends_with("2") else 0
	match key:
		"caution": return dc and not _master
		"apu": return apu > 99.0
		"spin1", "spin2": return eng[e].driving() or eng[e].starter and eng[e].ng > 12.0
		"lit1", "lit2": return eng[e].lit and eng[e].ng > 50.0
		"off1", "off2": return eng[e].ng > 50.0 and at("st%d" % (e + 1)) == 0
		"rotor": return float(air["rpm"]) > 0.97 and at("ecl2") == 2
	return false


func step_note(key: String) -> String:
	match key:
		"apu": return "   %d %%" % roundi(apu) if apu > 1.0 else ""
		"spin1", "lit1", "off1": return "   N1 %d %%" % roundi(eng[0].ng) if eng[0].ng > 1.0 else ""
		"spin2", "lit2", "off2": return "   N1 %d %%" % roundi(eng[1].ng) if eng[1].ng > 1.0 else ""
		"rotor": return "   %d %%" % roundi(float(air["rpm"]) * 100.0)
	return ""


func cold() -> void:
	super()
	dc = false; ac = false; ext = false; gen = [false, false]; gen_apu = false; util = false; flt = [false, false]
	batt = 1.0; apu = 0.0; apu_lit = false; gyro = 0.0; ins = 0.0; heat = 0.0
	beep = [100.0, 100.0]; hand = [1.0, 1.0]; lct = [0.0, 0.0]; _ign = [0.0, 0.0]
	for e in eng:
		e.cold(float(air["oat"]))
	dest = null; dest_name = "BASE"; lz = -1
	page = "NAV"; typed = ""; fm_typed = ""; vhf_typed = ""
	adf_khz = NDB_KHZ
	_said.clear()
	warn.clear()


const FLYING := {"pbrake": "OFF", "anti_top": "ON", "anti_bot": "ON", "xfeed": "OPEN", "batt": "ON", "fp_l_aft": "ON", "fp_l_fwd": "ON", "fp_r_aft": "ON", "fp_r_fwd": "ON",
	"apu": "OFF", "gen_apu": 1, "gen1": "ON", "gen2": "ON", "pxfr1": "OFF", "pxfr2": "OFF", "fltc": "BOTH", "ins1": "ON", "ins2": "ON", "afcs": "BOTH", "ign_key": "ON", "st1": "OFF", "st2": "OFF",
	"ecl1": "FLIGHT", "ecl2": "FLIGHT", "pitot": "ON", "tcn_mode": "T/R", "vor_pwr": "ON", "adf_mode": "ADF", "vhf_mode": "T/R", "fm_mode": "T/R", "uhf_mode": "MAIN", "lct_auto": "AUTO",
	"fire_t1": "IN", "fire_t2": "IN", "etrim_m1": "AUTO", "etrim_m2": "AUTO", "epwr1": "OFF", "epwr2": "OFF", "brk_steer": "ON", "jett_l": "NORM", "jett_r": "NORM"}


func quick_start(rotor: float) -> void:
	for id: String in FLYING:
		put(id, FLYING[id])
	for sd: String in ["p", "c"]:
		if at(sd + "_ra_lo") == 0: put(sd + "_ra_lo", 1)
	for e in 2:
		if (air["engine_ok"] as Array)[e]:
			eng[e].set_running(rotor)
	gyro = 30.0
	ins = 60.0
	beep = [100.0, 100.0]
	hand = [1.0, 1.0]
	batt = maxf(batt, 0.8)
	if air["night"]:
		for id: String in ["lt_pilot", "lt_cplt", "lt_centre", "lt_cons", "lt_over"]:
			if knob(id) < 0.1:
				put(id, 0.55)


func quick_stop() -> void:
	for id: String in ["ecl1", "ecl2"]: put(id, "STOP")
	for id: String in ["st1", "st2"]: put(id, "OFF")


# --- what the MENU's own buttons do to the switches -------------------------------------------------------
func set_lights(yes: bool, dark: bool) -> void:
	put("anti_top", "ON" if yes else "OFF")
	put("anti_bot", "ON" if yes else "OFF")
	put("lt_pos", "BRT" if yes and dark else "OFF")


func set_landing(yes: bool) -> void:
	put("slt_fil", "ON" if yes else "OFF")
	if yes: put("slt_p", "ON")


func unsteady() -> String:
	return "AFCS is off: nothing steadies the aircraft"


# --- buttons ---------------------------------------------------------------------------------------------
func press(id: String) -> void:
	var sd := id.left(1)
	if id.begins_with("cdu_"): _cdu(id.substr(4))
	elif id.begins_with("fm_"): _radio_key("fm", id.substr(3))
	elif id.begins_with("vhf_"): _radio_key("vhf", id.substr(4))
	elif id.begins_with("adf_u") or id.begins_with("adf_d"):
		var n := [100, 10, 1][int(id.right(1))] as int
		adf_khz = 190 + posmod(adf_khz - 190 + (n if id[4] == "u" else -n), 1560)
	elif id.substr(1, 3) == "_m_":
		if not displays(): return
		match id.substr(4):
			"in": km[sd] = maxf(1.25, float(km[sd]) * 0.5)
			"out": km[sd] = minf(40.0, float(km[sd]) * 2.0)
			"dim": dim[sd] = maxf(0.25, float(dim[sd]) - 0.25)
			"brt": dim[sd] = minf(1.0, float(dim[sd]) + 0.25)
			_: mfd[sd] = id.substr(4)
	elif id.begins_with("crs_") and id != "crs_sel": crs = id.substr(4).to_upper()
	elif id.begins_with("brg_"): brg = id.substr(4).to_upper()
	match id:
		"p_mc", "c_mc": reset_master()
		"af_hdg": hold_hdg = float(air["hdg"])
		"af_baro": hold_ft = roundf(float(air["alt"]) / 10.0) * 10.0
		"af_rad": hold_ft = roundf(float(air["agl"]) / 5.0) * 5.0


## The keys of a radio: figures, CLR, and ENT to tune.
func _radio_key(set_: String, k: String) -> void:
	if not (k.is_valid_int() or k in ["clr", "ent"]):
		return
	if not dc or is_at(set_ + "_mode", "OFF"):
		return
	var s := fm_typed if set_ == "fm" else vhf_typed
	match k:
		"clr": s = ""
		"ent":
			var khz := int(s.rpad(5 if set_ == "fm" else 6, "0")) if s != "" else 0
			if s != "" and set_ == "fm":
				if khz >= 30000 and khz <= 87975: fm_khz = khz
				else: say("FM radio: 30.000 to 87.975 MHz")
			elif s != "":
				if khz >= 116000 and khz <= 151975: vhf_khz = khz
				else: say("VHF radio: 116.000 to 151.975 MHz")
			s = ""
		_: s = (s + k).left(5 if set_ == "fm" else 6)
	if set_ == "fm": fm_typed = s
	else: vhf_typed = s


## The navigation computer: pages, a list of landing zones and a six figure grid.
func _cdu(k: String) -> void:
	if not nav_up():
		if ac and k in ["ipi", "nav", "lst", "gps", "ent"]: say("Navigation computer: INS POWER No. 1 or 2 has to be ON")
		return
	var all: Array = MapLayout.LANDING_ZONES
	match k:
		"ipi", "nav", "lst", "gps": page = k.to_upper()
		"12":
			var order := ["NAV", "LST", "IPI", "GPS"]
			page = order[(order.find(page) + 1) % order.size()]
		"up", "left": list_at = maxi(0, list_at - 4)
		"down", "right": list_at = list_at + 4 if list_at + 4 < all.size() else list_at
		"clr": typed = ""
		"del": typed = typed.left(-1)
		"ent":
			if typed == "":
				_steer(null, "BASE")
			elif typed.length() == 6:
				_steer(Uh60Systems.from_grid(typed), "GRID " + typed)
				typed = ""
			else:
				bad_entry = 2.5
		_:
			if k.is_valid_int() and typed.length() < 6:
				typed += k
			elif k.length() == 2 and k[0] in ["l", "r"] and k[1].is_valid_int() and page == "LST":
				var n := list_at + int(k[1]) - 1
				if n < all.size():
					_steer(Vector3(all[n]["center"].x, 0.0, all[n]["center"].y), String(all[n].get("name", "LZ %d" % (n + 1))).to_upper(), n)


func _steer(to: Variant, words: String, n := -1) -> void:
	say("STEERING TO " + words)
	dest = to
	dest_name = words
	lz = n
	page = "NAV"


func goal() -> Vector3:
	return dest if dest is Vector3 else air["base"]


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	bad_entry = maxf(0.0, bad_entry - dt)
	_power(dt)
	_apu(dt)
	_pressure()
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


func displays() -> bool:
	return ac


## The navigation computer has a position to work with.
func nav_up() -> bool:
	return ac and (on("ins1") or on("ins2"))


func _power(dt: float) -> void:
	var nr: float = air["rpm"]
	ext = false
	gen_apu = on("gen_apu") and apu > APU_FULL
	for e in 2:
		gen[e] = on("gen%d" % (e + 1)) and nr > 0.85 and float(air["xmsn"]) > 0.0
	ac = gen_apu or gen[0] or gen[1]
	var battery := on("batt") and batt > 0.02
	if ac and on("batt"):
		batt = minf(1.0, batt + dt / 300.0)
	elif battery and not ac:
		batt = maxf(0.0, batt - dt / 600.0)
	dc = battery or ac


func fuel_on(side: String) -> bool:
	return dc and float(air["fuel_kg"]) > 0.0 and (on("fp_%s_aft" % side) or on("fp_%s_fwd" % side))


## Pressure at an engine: its own tank's pumps, or the other's through the open crossfeed.
func fuel_at(e: int) -> bool:
	return fuel_on("lr"[e]) or (is_at("xfeed", "OPEN") and fuel_on("lr"[1 - e]))


func _apu(dt: float) -> void:
	var start := is_at("apu", "START")
	_hint("apudc", start and not dc, "APU: no power. BATT to ON")
	_hint("apufuel", start and dc and not fuel_on("l"), "APU: it drinks from the left tank. A left FUEL PUMP to ON")
	_hint("apuslow", is_at("apu", "RUN") and dc and apu < 5.0 and not apu_lit and t - float(_said.get("_run_t", t)) > 3.0, "APU at RUN: now hold START for a moment")
	if not is_at("apu", "RUN"): _said.erase("_run_t")
	elif not _said.has("_run_t"): _said["_run_t"] = t
	var want := not is_at("apu", "OFF") and dc and fuel_on("l")
	if start and want and not apu_lit:
		apu_lit = true
		sounds.append("relay")
	if want and apu_lit:
		var was := apu
		apu = minf(100.0, apu + dt * (8.0 if apu < 20.0 else 15.0))
		if was < 20.0 and apu >= 20.0: sounds.append("light")
	else:
		apu_lit = false
		apu = maxf(0.0, apu - dt * 14.0)


## The APU presses the utility system; the power transfer units pass that on to the flight controls,
## until the rotors turn the pumps of all three.
func _pressure() -> void:
	var lines: Array = air["hyd"]
	var turning: bool = float(air["rpm"]) > 0.3
	util = turning or apu > APU_FULL
	for e in 2:
		var alone := is_at("fltc", "2 ON" if e == 0 else "1 ON")          # the other one was picked
		flt[e] = lines[e] and not alone and (turning or (util and on("pxfr%d" % (e + 1))))


func _engines(dt: float) -> void:
	var nr: float = air["rpm"]
	governor = 0.0
	var pulling := 0
	for e in 2:
		if eng[e].driving(): pulling += 1
	running = pulling > 0
	for e in 2:
		var n := str(e + 1)
		var sw_ := at("st" + n)
		var cranking := sw_ > 0
		_hint("sdc" + n, cranking and not dc, "START: no electrical power")
		_hint("shy" + n, cranking and dc and not util, "START: the starters are hydraulic. The APU has to run first")
		_hint("long" + n, sw_ > 0 and eng[e].driving(), "Engine %s runs by itself: START switch to OFF" % n)
		var turn := cranking and dc and util
		if turn and not eng[e].starter: sounds.append("relay")
		eng[e].starter = turn
		if sw_ == 2 and turn: _ign[e] = 3.0
		else: _ign[e] = maxf(0.0, float(_ign[e]) - dt) if turn else 0.0
		var ok: bool = (air["engine_ok"] as Array)[e] and not air["crashed"]
		var valve := ok and float(air["fuel_kg"]) > 0.0 and at("fire_t" + n) == 0
		# a running engine sucks its fuel up by itself; to light one takes the pumps
		var fuel := valve and (eng[e].lit or fuel_at(e))
		var lever := at("ecl" + n)
		var asked: bool = float(_ign[e]) > 0.0
		_hint("key" + n, asked and not on("ign_key"), "No spark: turn the ENGINE IGNITION key ON")
		_hint("ecl" + n, asked and lever == 0 and not eng[e].lit, "ENG COND lever %s stands at STOP: no fuel" % n)
		_hint("nofuel" + n, asked and lever > 0 and not eng[e].lit and not fuel, "No fuel pressure: FUEL PUMPS to ON")
		var spark := asked and on("ign_key")
		var load := float(air["collective"]) * (1.0 if pulling > 1 else 1.7)
		match eng[e].step(dt, util and dc, spark, fuel, lever, load if lever == 2 else 0.0, nr, air["oat"]):
			"light":
				sounds.append("light")
				if eng[e].cooked: say("HOT START No. %s: too little air. Wait for 12 %% N1 next time" % n)
			"out":
				if not air["on_ground"] and lever > 0: say("ENGINE %s OUT" % n)
		_hint("early" + n, eng[e].lit and not turn and eng[e].ng < 38.0 and not eng[e].quick, "START switch %s was put off too soon: the engine dies" % n)
		if dc and lever == 2:                     # beep trim on the thrust lever
			if at("beep" + n) == 0: beep[e] = minf(103.0, float(beep[e]) + dt * 1.5)
			elif at("beep" + n) == 2: beep[e] = maxf(95.0, float(beep[e]) - dt * 1.5)
		var by_hand := is_at("etrim_m" + n, "MANUAL")
		if by_hand and dc:
			if at("etrim" + n) == 0: hand[e] = minf(1.0, float(hand[e]) + dt * 0.12)
			elif at("etrim" + n) == 2: hand[e] = maxf(0.3, float(hand[e]) - dt * 0.12)
		elif not by_hand: hand[e] = 1.0
		var pull := 0.0
		if eng[e].driving():
			governor = maxf(governor, float(beep[e]) * 0.01 if lever == 2 else 0.52)
		if eng[e].driving(): pull = 1.0 if lever == 2 else 0.0
		share[e] = pull * float(hand[e]) * (0.95 if on("eng_ice") and dc else 1.0)
	if governor < 0.6 and running:                # both at ground idle turn the rotors slowly
		for e in 2: share[e] = 1.0 if eng[e].driving() else 0.0


func _controls(dt: float) -> void:
	var a := at("afcs")
	var one: bool = (a == 1 or a == 2) and flt[0]
	var two: bool = (a == 3 or a == 2) and flt[1]
	stab_ok = dc and (one or two)
	boost = 1.0 if flt[0] and flt[1] else (0.8 if flt[0] or flt[1] else 0.5)
	_hint("fltc", not air["on_ground"] and not flt[0] and not flt[1], "NO PRESSURE in the flight controls")
	for e in 2:
		if not ac: break
		if is_at("lct_auto", "AUTO"):
			lct[e] = move_toward(float(lct[e]), 0.0 if air["on_ground"] else clampf(float(air["ias"]), 0.0, 150.0), dt * 15.0)
		else:
			var k := at("lct_f" if e == 0 else "lct_a")
			lct[e] = clampf(float(lct[e]) + dt * (12.0 if k == 0 else -12.0 if k == 2 else 0.0), 0.0, 150.0)


func _avionics(dt: float) -> void:
	gyro = minf(gyro + dt, 60.0) if ac else maxf(gyro - dt * 0.3, 0.0)
	ins = minf(ins + dt, 60.0) if nav_up() else 0.0
	heat = move_toward(heat, 1.0 if ac and is_at("vent", "HEATER") and (heat > 0.01 or held("heat_start")) else 0.0, dt * 0.4)
	_hint("heat", held("heat_start") and not (ac and is_at("vent", "HEATER")), "HEATER: the VENT switch has to stand at HEATER")
	# fire bottles: the switch fires one into the engine whose handle is out
	var fx := at("fire_ext")
	if fx != 1 and _fire_was == 1:
		if not dc: say("FIRE BOTTLE: no power")
		elif at("fire_t1") + at("fire_t2") == 0: say("FIRE BOTTLE: pull the burning engine's FIRE handle first")
		else: asks.append("bottle")
	_fire_was = fx
	nav_lights = dc and (on("anti_top") or on("anti_bot") or not is_at("lt_pos", "OFF"))
	landing_light = dc and on("slt_fil") and on("slt_p")
	_hint("slt", dc and on("slt_fil") and not on("slt_p"), "SEARCHLIGHT: overhead, PLT SLT CONT has to stand at ON")
	_hint("jett", at("jett_l") + at("jett_r") > 0, "FUEL JETTISON: the pipes are capped, the fuel stays in")
	_hint("cut", at("cable_cut") == 1, "CABLE CUTTER: no rescue hoist is fitted")
	_hint("hook", at("hook_emer") == 1, "CARGO HOOKS: nothing hangs on them")
	_hint("alarm", on("alarm") and dc, "TROOP ALARM rings in the cabin")
	var j := at("jump")
	if j != _jump_was and dc and j != 1: say("CABIN: the %s light is on" % ("GREEN" if j == 0 else "RED"))
	_jump_was = j


func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var nr: float = air["rpm"]
	var hurt: Array = air["engine_hurt"]
	var low := float(air["fuel_kg"]) < float(air["fuel_full"]) * 0.2
	var a := at("afcs")
	var c := {}
	for e in 2:
		var n := str(e + 1)
		c["NO%s_ENG_CHIP_DET" % n] = hurt[e]
		c["NO%s_ENG_OIL_LOW" % n] = false
		c["LR"[e] + "_FUEL_LOW"] = low
		c["LR"[e] + "_FUEL_PRESS"] = not fuel_at(e)
		c["NO%s_ENG_N1_CONT" % n] = is_at("etrim_m" + n, "MANUAL")
		c["NO%s_ENG_XMSN_HOT" % n] = false
		c["NO%s_RECT_OFF" % n] = not ac
		c["NO%s_GEN_OFF" % n] = not gen[e]
		c["NO%s_HYD_FLT_CONTR" % n] = not flt[e]
		c["NO%s_AFCS_OFF" % n] = not (dc and flt[e] and (a == 2 or a == e * 2 + 1))
	c["XMSN_CHIP_DET"] = float(air["xmsn"]) < 0.6
	c["XMSN_OIL_HOT"] = air["xmsn_dry"]
	c["XMSN_OIL_PRESS"] = nr < 0.3 or air["xmsn_dry"]
	c["XMSN_AUX_OIL_PRESS"] = nr < 0.25 or air["xmsn_dry"]
	c["BATT_SYS_MAL"] = batt < 0.3
	c["HEATER_HOT"] = false
	c["PWR_STEER"] = on("ins1") and is_at("swivel", "STEER") and not util
	c["UTIL_HYD_SYS"] = not util
	c["DUAL_HOOK_FAULT"] = false
	warn = c.duplicate()
	# these only tell, they do not call the master caution
	c["PARK_BRAKE_ON"] = at("pbrake") == 1
	c["APU_ON"] = apu > APU_FULL
	c["EXT_PWR"] = false
	var test := is_at("ca_test", "TEST") and dc
	var bright := 1.0 if is_at("ca_dim", "BRIGHT") else 0.4
	for id: String in items:
		if id.begins_with("C_"):
			lit[id] = bright if dc and (test or c.get(id.substr(2), false)) else 0.0
	_lamp("MC", master_caution(warn, dc) or test)
	var fires: Array = air["fire"]
	var ft := is_at("fire_test", "TEST")
	_lamp("T1", dc and (fires[0] or ft))
	_lamp("T2", dc and (fires[1] or ft))
	_lamp("ST1", eng[0].starter)
	_lamp("ST2", eng[1].starter)
	for n: String in ["1", "2"]: _lamp("EPWR" + n, dc and on("epwr" + n) and eng[int(n) - 1].driving())
	var emp: bool = lit["EPWR1"] + lit["EPWR2"] > 0.0
	_lamp("EMP_P", emp)
	_lamp("EMP_C", emp)
	_lamp("IFF", test)
	_lamp("HYD_L1", dc and flt[0])
	_lamp("HYD_L2", dc and flt[1])
	_lamp("JUMP_G", dc and is_at("jump", "GREEN"))
	_lamp("JUMP_R", dc and is_at("jump", "RED"))
	_lamp("PWRST", dc and util and is_at("brk_steer", "ON") and is_at("swivel", "STEER"))
	for s: String in ["L", "R"]:
		_lamp("JETT_" + s, dc and at("jett_" + s.to_lower()) == 1)
	for s: String in ["HOOK_F", "HOOK_A"]: _lamp(s, false)
	var glow := lerpf(0.35, 1.0, knob("disp_dim"))
	for s: String in ["VOR", "INS", "TCN", "CMD"]: lit["CRS_" + s] = glow if ac and crs == s else 0.0
	lit["CRS_SEL"] = glow if nav_up() else 0.0
	for s: String in ["VOR", "ADF", "TCN"]: lit["BRG_" + s] = glow if ac and brg == s else 0.0
	for s: String in ["HDG", "BARO", "RAD"]: lit["AF_" + s] = glow if ac and held("af_" + s.to_lower()) else 0.0
	_lamp("TCN_T", ac and at("tcn_mode") > 0 and not _tacan())
	var near: float = to_place(air["base"])[1]
	_lamp("MB_O", false)
	_lamp("MB_M", false)
	_lamp("MB_I", ac and on("vor_pwr") and near < (300.0 if is_at("mb_sens", "HI") else 150.0) and fmod(t, 0.3) < 0.18)
	var alt: float = air["agl"]
	for sd: String in ["p", "c"]:
		var lo: int = [0, 50, 100, 200][clampi(at(sd + "_ra_lo"), 0, 3)]
		var hi: int = [500, 1000, 1500][clampi(at(sd + "_ra_hi"), 0, 2)]
		var g := lerpf(0.3, 1.0, knob("ra_dim_" + sd))
		lit[sd + "_LO"] = g if ac and lo > 0 and alt < lo else 0.0
		lit[sd + "_HI"] = g if ac and lo > 0 and alt > hi and alt < 1500.0 else 0.0


# --- radio aids ------------------------------------------------------------------------------------------
func vor_10khz() -> int:
	return (108 + at("vor_mhz")) * 100 + at("vor_dec") * 10


func _vor() -> bool:
	return ac and on("vor_pwr") and vor_10khz() == VOR_10KHZ


func tacan_channel() -> int:
	return at("tcn_10") * 10 + at("tcn_1")


func _tacan() -> bool:
	return ac and at("tcn_mode") in [1, 2] and tacan_channel() == TACAN


func _adf() -> bool:
	return dc and is_at("adf_mode", "ADF") and absi(adf_khz - NDB_KHZ) <= 2


## Where the HSI's course arrow points: [true if there is one, bearing, metres].
func course() -> Array:
	match crs:
		"VOR": return [_vor()] + to_place(air["base"])
		"TCN": return [_tacan()] + to_place(air["base"])
		"CMD": return [ac, hold_hdg if held("af_hdg") else float(air["hdg"]), -1.0]
	return [nav_up() and ins > 6.0] + to_place(goal())


## And its bearing needle.
func bearing() -> Array:
	var there := _tacan() if brg == "TCN" else _vor() if brg == "VOR" else _adf()
	return [there] + to_place(air["base"])


func _readings(dt: float) -> void:
	var nr := float(air["rpm"]) * 100.0
	var v := val
	v["displays"] = 1.0 if ac else 0.0
	v["collective"] = float(air["collective"])
	v["nr"] = nr
	var pulling := share[0] + share[1]
	for e in 2:
		var n := str(e + 1)
		var T := eng[e]
		v["n1_" + n] = T.ng
		follow("ptit" + n, T.tgt * (1.02 if on("epwr" + n) else 0.98) / 100.0 if dc else 0.0, dt, 0.4)
		follow("ot" + n, T.oil_c if dc else -70.0, dt, 0.5)
		follow("op" + n, T.oil_psi * 1.1 if ac else 0.0, dt, 0.5)
		var tq := (12.0 + 76.0 * float(air.get("pull", air["collective"]))) * minf(2.0 / maxf(pulling, 1.0), 1.7) * share[e] if governor > 0.9 else (6.0 if T.driving() else 0.0)
		follow("tq" + n, tq * clampf(nr / 90.0, 0.0, 1.0) if ac else 0.0, dt, 0.35)
	var dry: bool = air["xmsn_dry"]
	var which := at("xsel_press")
	var psi: float = (0.0 if nr < 5.0 else (clampf(nr / 60.0, 0.0, 1.0) * [40.0, 46.0, 52.0, 49.0, 55.0, 58.0, 57.0][clampi(which, 0, 6)] if not dry else 6.0))
	follow("xm_psi", (0.0 if which == 0 else psi) if ac else 0.0, dt, 0.6)
	follow("_xm_heat", (82.0 if not dry else 150.0) if nr > 30.0 else float(air["oat"]), dt, 60.0)
	which = at("xsel_temp")
	follow("xm_c", (-70.0 if which == 0 else float(v["_xm_heat"]) + [0.0, 6.0, 0.0, 3.0, 6.0, 1.0, 2.0][clampi(which, 0, 6)]) if ac else -70.0, dt, 0.6)
	var burn := 0.0
	for e in 2:
		if eng[e].lit: burn += lerpf(5.0, 21.0, clampf((eng[e].ng - 50.0) / 50.0, 0.0, 1.0))
	follow("fflow", burn if ac else 0.0, dt, 0.6)
	var lb := float(air["fuel_kg"]) * LB
	follow("fuel_lb", (lb / 1000.0 * (1.0 if at("fuel_sel") == 1 else 0.5)) if ac else 0.0, dt, 0.6)
	v["fuel_tot"] = roundf(lb / 10.0) * 10.0
	for e in 2: v["lct_" + ("fwd" if e == 0 else "aft")] = lct[e]
	var work := clampf(float(air["ias"]) / 165.0, 0.0, 1.2) * 70.0 + absf(float(air["bank"])) * 0.8 + maxf(0.0, float(air["collective"]) - 0.6) * 60.0
	follow("cruise", (75.0 if at("cgi_test") != 1 else (work if nr > 50.0 and not air["on_ground"] else 0.0)) if ac else 0.0, dt, 0.5)
	follow("fstva", (7.0 if on_air() else 0.0) if dc else 0.0, dt, 0.3)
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
	_swing("brg1", float(to_place(air["base"])[0]) - card if _tacan() else 90.0, dt)
	_swing("brg2", float(to_place(goal())[0]) - card if nav_up() and ins > 6.0 else 270.0, dt)
	# the steering bar: a held heading first, else the course picked beside the caution panel
	var bar := 1.0
	var co := course()
	if ac and up:
		if held("af_hdg"): bar = steer(hold_hdg) * 0.72
		elif co[0] and crs != "CMD" and not air["on_ground"]: bar = steer(co[1]) * 0.72
	follow("cmd_roll", bar, dt, 0.3)
	for sd: String in ["p", "c"]:
		var ra: bool = ac and at(sd + "_ra_lo") > 0 and float(air["agl"]) < 1500.0
		follow("ralt" if sd == "p" else "c_ralt", clampf(float(air["agl"]), 0.0, 1500.0) if ra else 0.0, dt, 0.25)
	var sec := fposmod(Time.get_unix_time_from_system(), 60.0)
	v["clk_m"] = float(air["minute"]) + floorf(sec) / 60.0
	v["clk_h"] = fmod(float(air["hour"]) + float(air["minute"]) / 60.0, 12.0)


## Some radio is on.
func on_air() -> bool:
	return at("vhf_mode") > 0 or at("fm_mode") > 0 or at("uhf_mode") > 0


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
	var x := Vector3.ZERO
	if is_at("dome", "WHITE"): x += Vector3(0.30, 0.29, 0.26) * knob("lt_dome")
	elif is_at("dome", "RED") and air["night"]: x += Vector3(0.10, 0.02, 0.015) * knob("lt_dome")
	var n := at("fl_cons") + at("fl_inst") + at("fl_over")
	x += Vector3(0.05, 0.09, 0.08) * n * knob("lt_flood")
	return x


## What the ear hears: loop -> 0..1.
func hum() -> Dictionary:
	return {"apu": apu / 100.0}
