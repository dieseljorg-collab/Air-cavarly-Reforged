class_name Uh1ySystems
extends PitSystems
## The UH-1Y's cockpit: the battery starts the APU, which gives start air and electricity; two T700
## engines with a throttle each on the collective; two mission computers that feed four displays; the
## countermeasures, the stability system and the keyboards. What was published about the aircraft is
## followed (tools/pits/uh1y_layout.py says what is known); limits are those of its engines, rounded.

const PAGES := ["flt", "sys", "map", "ew", "wpn", "com"]
const RADIOS := [["COM 1", "UHF", "251.400"], ["COM 2", "VHF", "127.850"], ["COM 3", "FM", "36.050"]]

var batt := 1.0
var ext := false
var apu := 0.0                            # per cent
var apu_lit := false
var gen_apu := false
var gen := [false, false]
var power := false                        # more than the battery: the displays can run
var eng: Array[PitTurbine] = [PitTurbine.new(), PitTurbine.new()]
var mc := [0.0, 0.0]                      # seconds each mission computer has run
var gyro := 0.0
var braked := true                        # the rotor brake holds the rotor
var hyd := [false, false]
var page := {"m1": "sys", "m2": "map", "m3": "map", "m4": "flt"}
var km := {"m1": 5.0, "m2": 10.0, "m3": 5.0, "m4": 5.0}
var dim := {"m1": 1.0, "m2": 1.0, "m3": 1.0, "m4": 1.0, "d1": 1.0, "d2": 1.0}
var green := {"m1": false, "m2": false, "m3": false, "m4": false}      # night colours
var standby := {"d1": false, "d2": true}  # small displays: standby flight readings, or the engines
var typed := ""
var bad_entry := 0.0
var dest: Variant = null                  # a point to steer to; null = the base
var dest_name := "BASE"
var warn := {}                            # what stands on the SYS page
var hold_ft := 0.0
var hold_hdg := 0.0
var _said := {}
var _thr_was := [0, 0]
var _idle_ok := -9.0
var _used := {}                           # fire bottles already fired
var _lz := -1


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["ROTOR BRAKE, overhead: ON", "rbrake", 1, ""],
		["BATT: ON", "batt", 0, ""],
		["Hold FIRE TEST: all three FIRE lights come on", "fire_test", 1, "did"],
		["APU: START. Wait for 100 %", "apu", 2, "apu"],
		["APU GEN: ON", "gen_apu", 0, ""],
		["MC 1: ON", "mc1", 0, ""],
		["MC 2: ON. The displays wake up", "mc2", 0, "mc"],
		["SCAS PITCH: press", "scas_p", 1, ""],
		["SCAS ROLL: press", "scas_r", 1, ""],
		["SCAS YAW: press", "scas_y", 1, ""],
		["FORCE TRIM: press", "trim", 1, ""],
		["ANTI COLL light: press", "lt_anti", 1, ""],
		["FUEL 1: ON", "fuel1", 1, ""],
		["FUEL 2: ON", "fuel2", 1, ""],
		["ENG START: 1", "eng_start", 0, "spin1"],
		["THROTTLE 1: IDLE at 12 % Ng. Wait until the starter lets go", "thr1", 1, "eng1"],
		["ENG START: 2", "eng_start", 2, "spin2"],
		["THROTTLE 2: IDLE at 12 % Ng. Wait until the starter lets go", "thr2", 1, "eng2"],
		["ROTOR BRAKE: OFF, the rotor starts to turn", "rbrake", 0, ""],
		["THROTTLE 1: FULL", "thr1", 2, ""],
		["THROTTLE 2: FULL. Wait for 100 % rotor", "thr2", 2, "rotor"],
		["GEN 1: ON", "gen1", 0, ""],
		["GEN 2: ON", "gen2", 0, ""],
		["APU: OFF", "apu", 0, ""],
		["APU GEN: OFF", "gen_apu", 1, ""],
		["PITOT heat: ON", "pitot", 0, ""],
		["RWR: press", "rwr", 1, ""],
		["MWS: press", "mws", 1, ""],
		["ALE-47 countermeasures: AUTO", "cm", 0, ""],
		["Press MASTER CAUTION to answer it", "p_mc", 1, "caution"],
		["MASTER ARM: ARM, when you are going to need it", "arm", 0, ""],
	]


func ready_words() -> String:
	return "READY. Rotor at 100 %, both generators on, weapons armed."


func step_done(key: String) -> bool:
	match key:
		"caution": return dc and not _master
		"apu": return apu > 99.0
		"mc": return displays()
		"spin1": return eng[0].starter and eng[0].ng > 12.0 or eng[0].driving()
		"spin2": return eng[1].starter and eng[1].ng > 12.0 or eng[1].driving()
		"eng1": return eng[0].driving() and not eng[0].starter
		"eng2": return eng[1].driving() and not eng[1].starter
		"rotor": return float(air["rpm"]) > 0.97 and at("thr2") == 2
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
	dc = false; ext = false; power = false; gen = [false, false]; gen_apu = false; hyd = [false, false]
	batt = 1.0; apu = 0.0; apu_lit = false; gyro = 0.0; mc = [0.0, 0.0]
	for e in eng:
		e.cold(float(air["oat"]))
	typed = ""
	_steer(null, "BASE")
	_thr_was = [0, 0]
	_used.clear()
	_said.clear()
	warn.clear()


const FLYING := {"rbrake": "OFF", "batt": "ON", "gen1": "ON", "gen2": "ON", "gen_apu": "OFF", "ext_pwr": "OFF", "mc1": "ON", "mc2": "ON", "apu": "OFF", "fuel1": "ON", "fuel2": "ON",
	"thr1": "FULL", "thr2": "FULL", "scas_p": 1, "scas_r": 1, "scas_y": 1, "trim": 1, "lt_anti": 1, "rwr": 1, "mws": 1, "pitot": "ON", "cm": "AUTO", "arm": "ARM",
	"fire_t1": 0, "fire_t2": 0, "fire_apu": 0, "zero": "OFF", "card": "IN"}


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
	mc = [30.0, 30.0]
	batt = maxf(batt, 0.8)
	if air["night"]:
		for id: String in ["lt_panel", "lt_cons"]:
			if knob(id) < 0.1:
				put(id, 0.55)


func quick_stop() -> void:
	put("thr1", "OFF")
	put("thr2", "OFF")
	_thr_was = [0, 0]


# --- what the MENU's own buttons do to the switches -------------------------------------------------------
func set_lights(yes: bool, dark: bool) -> void:
	put("lt_anti", 1 if yes else 0)
	put("lt_pos", 1 if yes and dark else 0)


func set_landing(yes: bool) -> void:
	put("lt_ldg", "ON" if yes else "OFF")
	if not yes: put("srch_sw", "OFF")


func arm_flares(yes: bool) -> void:
	put("cm", "AUTO" if yes else "MAN")
	if yes: put("mws", 1)


func unsteady() -> String:
	return "SCAS PITCH and ROLL are off: nothing steadies the aircraft"


# --- buttons ---------------------------------------------------------------------------------------------
func press(id: String) -> void:
	if id.begins_with("j_") or id.begins_with("k_"):
		_key(id.substr(2))
		return
	var k := id.left(2)
	if page.has(k) and id.length() > 3:
		_bezel(k, id.substr(3))
		return
	match id:
		"d1_page", "d2_page": standby[k] = not standby[k]
		"d1_dim", "d2_dim": dim[k] = 0.35 if float(dim[k]) > 0.9 else float(dim[k]) + 0.33
		"p_mc", "c_mc": reset_master()
		"idle_rel": _idle_ok = t
		"bot_main": _bottle("main")
		"bot_res": _bottle("res")
		"flare":
			if not dc or not cb("cb_ale47"): say("FLARES: no power")
			elif is_at("cm", "OFF"): say("FLARES: the ALE-47 switch stands at OFF")
			else:
				asks.append("flare")
				if not (air["radars"] as Array).is_empty(): asks.append("chaff")
		"alt_hold": hold_ft = roundf(float(air["alt"]) / 10.0) * 10.0
		"hdg_hold": hold_hdg = float(air["hdg"])
		"jett_test": say("JETTISON circuit good" if dc else "JETTISON: no power")


## A bottle goes to the engine whose FIRE button is in.
func _bottle(which: String) -> void:
	if not dc:
		say("FIRE BOTTLE: no power")
	elif _used.has(which):
		say("%s BOTTLE: it is empty" % which.to_upper())
	elif at("fire_t1") + at("fire_t2") + at("fire_apu") == 0:
		say("FIRE BOTTLE: press the burning engine's FIRE button first")
	elif not (air["fire"] as Array).has(true):
		say("FIRE BOTTLE: nothing is burning, it stays full")
	else:
		_used[which] = true
		asks.append("bottle")


## The keys round a display.
func _bezel(k: String, key: String) -> void:
	if not displays():
		return
	if key in PAGES:
		page[k] = key
		return
	match key:
		"b0": green[k] = not green[k]
		"b1": page[k] = "flt"
		"b2":
			var other: String = {"m1": "m2", "m2": "m1", "m3": "m4", "m4": "m3"}[k]
			var p: String = page[k]
			page[k] = page[other]
			page[other] = p
		"b3": page[k] = PAGES[(PAGES.find(page[k]) + 1) % PAGES.size()]
		"b4": dim[k] = maxf(0.25, float(dim[k]) - 0.25)
		"b5": dim[k] = minf(1.0, float(dim[k]) + 0.25)
		"r0": km[k] = minf(float(km[k]) * 2.0, 40.0)
		"r1": km[k] = maxf(float(km[k]) * 0.5, 1.25)
		"r2": _next_lz(1)
		"r3": _steer(null, "BASE")


## The keyboards type a six figure grid or a name into the line at the foot of the MAP page.
func _key(k: String) -> void:
	if not displays():
		say("KEYBOARD: the mission computers are off")
		return
	match k:
		"clr": typed = ""
		"del": typed = typed.left(-1)
		"base":
			typed = ""
			_steer(null, "BASE")
		"next": _next_lz(1)
		"prev": _next_lz(-1)
		"ent": _enter()
		_:
			if typed.length() < 12:
				typed += {"sp": " ", "minus": "-", "slash": "/"}.get(k, k.to_upper())


func _enter() -> void:
	var s := typed.strip_edges()
	if s == "":
		return
	if s.length() == 6 and s.is_valid_int():
		_steer(Uh60Systems.from_grid(s), "GRID " + s)
	else:
		var hit := {}
		for z: Dictionary in MapLayout.LANDING_ZONES + MapLayout.VILLAGES:
			var n := String(z.get("name", "")).to_upper()
			if hit.is_empty() and (n.begins_with(s) or n.trim_prefix("LZ ").begins_with(s)): hit = z
		if s in ["FOB", "BASE", "HOME"]:
			_steer(null, "BASE")
		elif hit.is_empty() or not is_at("card", "IN"):
			bad_entry = 2.5
			say("NOT FOUND: type a 6 figure grid, or the first letters of a landing zone or village" if is_at("card", "IN") else "DATA CARTRIDGE is out: the computers know no names, only grids")
			return
		else:
			_steer(Vector3(hit["center"].x, 0.0, hit["center"].y), String(hit["name"]).to_upper(), MapLayout.LANDING_ZONES.find(hit))
	typed = ""


func _next_lz(way: int) -> void:
	var all: Array = MapLayout.LANDING_ZONES
	if not is_at("card", "IN"):
		say("DATA CARTRIDGE is out: the computers know no landing zones")
	elif not all.is_empty():
		_lz = posmod(_lz + way if _lz >= 0 else (0 if way > 0 else -1), all.size())
		_steer(Vector3(all[_lz]["center"].x, 0.0, all[_lz]["center"].y), String(all[_lz].get("name", "LZ %d" % (_lz + 1))).to_upper(), _lz)


func _steer(to: Variant, words: String, lz := -1) -> void:
	if dc and words != dest_name: say("STEERING TO " + words)
	dest = to
	dest_name = words
	_lz = lz


func goal() -> Vector3:
	return dest if dest is Vector3 else air["base"]


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	bad_entry = maxf(0.0, bad_entry - dt)
	_power(dt)
	_apu(dt)
	_throttles()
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


## A mission computer is up and has power.
func displays() -> bool:
	return power and (float(mc[0]) > 3.0 or float(mc[1]) > 3.0)


## This display shows something.
func alive(k: String) -> bool:
	return displays() and cb("cb_mfd" + k.right(1)) if k[0] == "m" else dc


func _power(dt: float) -> void:
	var nr: float = air["rpm"]
	ext = on("ext_pwr") and air["on_ground"] and air["at_base"]
	_hint("noext", on("ext_pwr") and not ext, "EXT: there is no ground power here")
	gen_apu = on("gen_apu") and apu > 95.0
	for e in 2:
		gen[e] = on("gen%d" % (e + 1)) and nr > 0.88 and float(air["xmsn"]) > 0.0
	power = ext or gen_apu or gen[0] or gen[1]
	var battery := on("batt") and batt > 0.02
	if power and on("batt"):
		batt = minf(1.0, batt + dt / 300.0)
	elif battery and not power:
		batt = maxf(0.0, batt - dt / (90.0 if apu > 0.0 and not apu_lit else 600.0))
	dc = battery or power
	for e in 2:
		mc[e] = float(mc[e]) + dt if power and on("mc%d" % (e + 1)) and cb("cb_mc%d" % (e + 1)) else 0.0


func _apu(dt: float) -> void:
	if is_at("apu", "START"):
		if not dc: _hint("apudc", true, "APU: no power. BATT to ON")
		elif at("fire_apu") == 1: _hint("apufire", true, "APU: its FIRE button is in")
		elif not cb("cb_apucont"): _hint("apucb", true, "APU: its circuit breaker is out")
		elif apu < 1.0: sounds.append("relay")
	else:
		for k: String in ["apudc", "apufire", "apucb"]: _said.erase(k)
	var want := not is_at("apu", "OFF") and dc and at("fire_apu") == 0 and cb("cb_apucont") and float(air["fuel_kg"]) > 0.0
	var crank := want and is_at("apu", "START")
	if crank and not apu_lit:
		apu = minf(100.0, apu + dt * 11.0)
		if apu > 15.0:
			apu_lit = true
			sounds.append("light")
	elif want and apu_lit:
		apu = minf(100.0, apu + dt * 14.0)
		if apu > 60.0 and is_at("apu", "START"): put("apu", "RUN")      # the knob falls back by itself
	else:
		apu_lit = false
		apu = maxf(0.0, apu - dt * 14.0)


## The idle stops keep a grip from being rolled off by accident.
func _throttles() -> void:
	for e in 2:
		var id := "thr%d" % (e + 1)
		var now := at(id)
		if now == _thr_was[e]:
			continue
		if _thr_was[e] >= 1 and now == 0 and eng[e].driving() and t - _idle_ok > 8.0 and not held("idle_rel"):
			put(id, 1)
			now = 1
			say("Press IDLE STOP on the collective first, then roll the throttle off")
		_thr_was[e] = now


## Air to turn a starter: from the APU, or from the other engine.
func air_for(e: int) -> bool:
	return apu > 90.0 or (eng[1 - e].driving() and at("thr%d" % (2 - e)) == 2)


func _engines(dt: float) -> void:
	var nr: float = air["rpm"]
	for e in 2:
		if at("eng_start") != e * 2:
			_said.erase("st%d" % e)
			continue
		var n := str(e + 1)
		if eng[e].driving(): _hint("st%d" % e, true, "ENGINE %s is already running" % n)
		elif not dc: _hint("st%d" % e, true, "STARTER: no electrical power")
		elif not cb("cb_start" + n): _hint("st%d" % e, true, "STARTER: its circuit breaker is out")
		elif not air_for(e): _hint("st%d" % e, true, "STARTER: no air. The APU has to run first")
		elif not eng[e].starter:
			eng[e].starter = true
			sounds.append("relay")
	var pulling := 0
	governor = 0.0
	for e in 2:
		if eng[e].driving():
			governor = maxf(governor, 1.0 if at("thr%d" % (e + 1)) == 2 else 0.62)
			pulling += 1
	# a braked rotor stands still with the engines at idle; the brake cannot catch a turning one
	if on("rbrake") and nr > 0.4:
		put("rbrake", "OFF")
		say("ROTOR BRAKE: only below 40 % rotor speed")
	braked = on("rbrake")
	_hint("brk", braked and governor > 0.9, "ROTOR BRAKE is ON: throttles back to IDLE, then let it go")
	running = pulling > 0 and not braked
	if braked: governor = minf(governor, 0.62)
	for e in 2:
		var n := str(e + 1)
		var ok: bool = (air["engine_ok"] as Array)[e] and not air["crashed"]
		var fuel := ok and float(air["fuel_kg"]) > 0.0 and on("fuel" + n) and cb("cb_fuel" + n) and at("fire_t" + n) == 0
		var lever := at("thr" + n)
		var spark := dc and (eng[e].starter or eng[e].ng > 40.0)
		var load := float(air["collective"]) * (1.0 if pulling > 1 else 1.7)
		match eng[e].step(dt, air_for(e) and dc, spark, fuel, lever, load if lever == 2 else 0.0, nr, air["oat"]):
			"light":
				sounds.append("light")
				if eng[e].cooked: say("HOT START No. %s: fuel came before the air. Wait for 12 %% Ng next time" % n)
			"cut": sounds.append("relay")
			"out":
				if not air["on_ground"] and lever > 0: say("ENGINE %s OUT" % n)
		_hint("nofuel" + n, eng[e].starter and lever > 0 and not eng[e].lit and eng[e].ng > 24.0 and not on("fuel" + n), "No fuel: FUEL %s to ON" % n)
		share[e] = (0.95 if held("aice" + n) and power else 1.0) if running and eng[e].driving() and (lever == 2 or governor < 1.0) else 0.0


func _controls() -> void:
	var lines: Array = air["hyd"]
	for e in 2:
		hyd[e] = float(air["rpm"]) > 0.3 and lines[e] and cb("cb_hyd%d" % (e + 1))
	stab_ok = dc and cb("cb_scas") and (held("scas_p") or held("scas_r"))
	boost = 1.0 if held("trim") and dc else 0.85


func _avionics(dt: float) -> void:
	gyro = minf(gyro + dt, 60.0) if power else maxf(gyro - dt * 0.3, 0.0)
	nav_lights = dc and cb("cb_lts") and (held("lt_anti") or held("lt_pos"))
	landing_light = dc and cb("cb_lts") and (on("lt_ldg") or on("srch_sw"))
	rwr_on = dc and held("rwr") and cb("cb_apr39")
	flares_auto = dc and is_at("cm", "AUTO") and held("mws") and cb("cb_ale47") and cb("cb_aar47")
	horn_off = held("horn") or not dc
	salvo = [1, 2, 4][clampi(at("salvo"), 0, 2)]
	if not dc: no_guns = "MASTER ARM: no electrical power"
	elif not is_at("arm", "ARM"): no_guns = "MASTER ARM stands at SAFE"
	else: no_guns = "" if cb("cb_gun") else "GUNS: their circuit breaker is out"
	no_rockets = no_guns
	if dc and is_at("arm", "ARM"): no_rockets = "" if cb("cb_rocket") else "ROCKETS: their circuit breaker is out"
	_hint("jett", at("jett") == 1, "JETTISON: the ground pins are in, the pods stay on")
	_hint("elt", at("elt") == 1 and dc, "ELT: calling on 406 MHz")
	if at("zero") == 1 and not _said.has("zero"):
		typed = ""
		_steer(null, "BASE")
	_hint("zero", at("zero") == 1 and dc, "ZEROIZE: steering points and codes wiped")


func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var nr: float = air["rpm"]
	var fires: Array = air["fire"]
	var hurt: Array = air["engine_hurt"]
	var test := held("fire_test") and dc
	var c := {}
	c["ENG1_OUT"] = eng[0].ng < 55.0
	c["ENG2_OUT"] = eng[1].ng < 55.0
	c["ROTOR"] = nr < 0.95
	c["XMSN"] = nr < 0.3 or air["xmsn_dry"] or float(air["xmsn"]) < 0.6
	c["HYD1"] = not hyd[0] or held("hyd_test")
	c["HYD2"] = not hyd[1] or held("hyd_test")
	c["GEN1"] = not gen[0]
	c["GEN2"] = not gen[1]
	c["FUELLOW"] = float(air["fuel_kg"]) < float(air["fuel_full"]) * 0.16
	c["SCAS"] = not (held("scas_p") and held("scas_r") and held("scas_y"))
	c["BRAKE"] = on("rbrake")
	c["MCFAIL"] = power and (float(mc[0]) <= 3.0 or float(mc[1]) <= 3.0)
	for k: String in c:
		_lamp(k, dc and c[k])
	warn = c.duplicate()
	warn["CHIP 1"] = hurt[0]
	warn["CHIP 2"] = hurt[1]
	warn["TAIL ROTOR"] = air["tail_leak"] or float(air["tail"]) < 0.35
	warn["PITOT HEAT"] = not on("pitot")
	warn["BATT LOW"] = batt < 0.4
	var mc_on := master_caution(warn, dc)
	_lamp("MC", mc_on)
	_lamp("MC2", mc_on)
	_lamp("APUON", dc and apu > 95.0)
	_lamp("DOORS", dc and air["doors"])
	_lamp("ARMED", dc and is_at("arm", "ARM"))
	_lamp("MISSILE", dc and held("mws") and cb("cb_aar47") and air["missile"] and fmod(t, 0.4) < 0.25)
	_lamp("T1", dc and (fires[0] and cb("cb_fire1") or test))
	_lamp("T2", dc and (fires[1] and cb("cb_fire2") or test))
	_lamp("TA", test)
	var armed := dc and at("fire_t1") + at("fire_t2") + at("fire_apu") > 0
	_lamp("BM", armed and not _used.has("main"))
	_lamp("BR", armed and not _used.has("res"))
	_lamp("JTEST", dc and held("jett_test"))
	_lamp("CARD", power and is_at("card", "IN"))
	_lamp("OV_BRAKE", dc and on("rbrake"))
	for id: String in ["scas_p", "scas_r", "scas_y", "trim", "alt_hold", "hdg_hold", "aice1", "aice2", "hyd_test", "lt_anti", "lt_pos", "lt_form", "rwr", "mws", "horn"]:
		_lamp("L_" + id, dc and held(id))


func _readings(dt: float) -> void:
	var v := val
	v["displays"] = 1.0 if displays() else 0.0
	v["collective"] = float(air["collective"])
	var nr := float(air["rpm"]) * 100.0
	var pulling := share[0] + share[1]
	for e in 2:
		var tq := (12.0 + 78.0 * float(air.get("pull", air["collective"]))) * minf(2.0 / maxf(pulling, 1.0), 1.7) * share[e] if governor > 0.9 else (9.0 if share[e] > 0.0 else 0.0)
		follow("tq%d" % (e + 1), tq * clampf(nr / 90.0, 0.0, 1.0), dt, 0.35)
	follow("xm_c", (78.0 if not air["xmsn_dry"] else 145.0) if nr > 30.0 else float(air["oat"]), dt, 60.0)
	follow("xm_psi", 0.0 if nr < 5.0 else (52.0 * clampf(nr / 60.0, 0.0, 1.0) if not air["xmsn_dry"] else 9.0), dt, 1.0)
	for e in 2:
		follow("hyd%d" % (e + 1), 3000.0 if hyd[e] else 0.0, dt, 0.8)
	var settle := clampf(gyro / 5.0, 0.0, 1.0) if power else 0.0
	v["pitch"] = lerpf(v.get("pitch", 0.0), float(air["pitch"]), settle)
	v["roll"] = lerpf(v.get("roll", 0.0), float(air["bank"]), settle)


func circuits() -> Array:
	var p := (1.0 if power else 0.6) if dc and cb("cb_lts") else 0.0
	return [0.0, knob("lt_panel") * p, knob("lt_cons") * p, knob("lt_cons") * p, knob("lt_cons") * p, knob("lt_cons") * p, 0.0]


func flood() -> Vector3:
	if not dc or not cb("cb_lts"):
		return Vector3.ZERO
	var x := Vector3(0.10, 0.22, 0.14) * knob("lt_flood")
	if is_at("dome", "GREEN"): x += Vector3(0.05, 0.20, 0.09)
	elif is_at("dome", "WHITE"): x += Vector3(0.30, 0.29, 0.26)
	return x


## What the ear hears: loop -> 0..1.
func hum() -> Dictionary:
	return {"apu": apu / 100.0}
