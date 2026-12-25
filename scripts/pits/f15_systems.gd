class_name F15Systems
extends PitSystems
## The F-15C's cockpit. It has no battery to start from: a handle lets oil pressure out of an accumulator into the jet
## fuel starter, a small turbine under the floor, and that turns the engines one after the other, right one first. A
## fingerlift on each throttle makes it take hold of that engine. From 18 % rpm the throttle comes over its stop to
## IDLE; at about 50 % the starter lets go, and after the second engine it shuts down. Until the first main generator is
## on line only the emergency generator, on the utility hydraulics, feeds the few gauges you need. Order and numbers
## follow the flight manual (T.O. 1F-15A-1, starting engines and before taxiing); long waits are shortened.

const QNH := 0.5                          # the altimeter knob's middle: 29.92
const ALIGN := {"STOR": 14.0, "GC": 30.0}            # seconds, for minutes in the real one
const LEVEL := 8.0                        # seconds until the platform stands level
const RADAR_WARM := 8.0
const RWR_WARM := 4.0
const RANGES := [10, 20, 40, 80, 160]     # nautical miles
const PAGES := ["ARMT", "ENG", "BIT"]
const WPN := ["aim7", "aim9", "gun"]      # the WEAPON switch's places
const CRANK := 28.0                       # % rpm the starter turns an engine to
const LETS_GO := 50.0                     # % rpm where it leaves the engine alone
const BINGO_FULL := 14.0                  # x1000 lb at the marker's far end
const LOW := 1500.0                       # lb

var engines := [PitTurbofan.new(), PitTurbofan.new()]
var ess := false                          # the emergency bus: a generator of any kind feeds it
var ac := false                           # a main generator is on line
var main_gen := [false, false]
var emer := false
var hyd := [false, false, false]          # PC 1, PC 2, utility
var jfs := 0.0                            # the starter's own speed, 0..1
var jfs_on := false
var jfs_oil := 2                          # accumulators full
var crank := -1                           # the engine the starter turns, -1 = none
var align := 0.0
var aligned := false
var radar_t := 0.0
var rwr_t := 0.0
var cas := [false, false, false]          # yaw, roll, pitch
var trimmed := false
var trim_t := 0.0
var sai := 0.0                            # the standby gyro's speed
var page := "ARMT"
var mode := ""                            # master mode: "", "ag", "adi", "vi"
var bit_of := -1                          # which system the built-in test runs on
var bit_t := 0.0
var stpt := 0
var bug := 0.0
var course := 0.0
var warn := {}
var film_used := 0.0
var tape_used := 0.0
var _cut := [true, true]
var _thr_was := [-0.2, -0.2]
var _gear_seen := false
var _flaps_seen := false
var _brake_seen := false
var _canopy_seen := false
var _canopy_was := 0
var _wpn_was := 2
var _weapon_seen := ""
var _jfs_was := 0
var _fire_was := false
var _chaff_was := -1
var _flares_was := -1
var _chaff_t := 0.0
var _flare_t := 0.0
var _said := {}


func _init() -> void:
	share = [0.0, 0.0]
	air.merge({"flap": 0.0, "flap_to": 0.0, "gear": 1.0, "gear_up": false, "g": 1.0, "air_brake": 0.0, "air_brake_to": 0.0, "canopy": 0.0, "canopy_to": false,
		"alpha": 0.0, "weapon": "gun", "gun": 940, "aim7_left": 4, "aim9_left": 4, "locked": false, "target_spot": Vector2.INF, "cyclic": Vector2.ZERO})
	for e: PitTurbofan in engines:                # the F100
		e.light_at = 18.0; e.idle = 67.0; e.top = 93.0
		e.hot_idle = 430.0; e.hot_mil = 930.0
		e.oil_idle = 40.0; e.burn_idle = 1000.0; e.burn_mil = 9000.0; e.burn_ab = 42000.0


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Right console, ENG CONTROL panel. L GEN: ON", "gen1", 0, ""],
		["R GEN: ON", "gen2", 0, ""],
		["EMER GEN: AUTO", "emer_gen", 0, ""],
		["L ENG CONTR: ON", "eec1", 0, ""],
		["R ENG CONTR: ON", "eec2", 0, ""],
		["L ENG MASTER: ON", "mst1", 0, ""],
		["R ENG MASTER: ON", "mst2", 0, ""],
		["STARTER JFS: ON", "jfs_sw", 0, ""],
		["Above it, JFS handle: pull. Wait for the green READY light", "jfs", 1, "ready"],
		["Left console, RIGHT FINGERLIFT: press, the starter turns the right engine. Wait for 18 % rpm", "lift2", 1, "rpm2"],
		["RIGHT THROTTLE: tap it over the stop to IDLE. Wait until it runs", "thr2", 0, "idle2"],
		["LEFT FINGERLIFT: press. Wait for 18 % rpm", "lift1", 1, "rpm1"],
		["LEFT THROTTLE: tap it to IDLE. The starter then stops by itself", "thr1", 0, "idle1"],
		["Beside the radar display, FIRE switch: hold TEST, three red lamps must light", "fire_sw", 2, "did"],
		["Right console, INTERIOR LIGHTS. LT TEST: hold, every lamp must light", "lt_test", 0, "did"],
		["NAV CONTROL. CC, the central computer: AUTO", "cc", 0, ""],
		["INERTIAL knob: GC. It aligns while you go on", "ins", 2, ""],
		["PITOT HEAT: ON", "pitot", 0, ""],
		["OXYGEN SUPPLY: ON", "oxy_sup", 0, ""],
		["TEWS PWR panel. ICS: ON", "ics_p", 0, ""],
		["RWR: ON", "rwr_p", 0, ""],
		["EWWS: ON", "ewws_p", 0, ""],
		["CMD panel. MODE: MAN", "cm_mode", 2, ""],
		["Main panel, under the MULTIPURPOSE DISPLAY. OFF NIGHT DAY knob: DAY", "mpcd_pwr", 2, ""],
		["HUD SET. SYMBOL knob: up, the head-up display lights", "hud_sym", 0.8, "hud"],
		["UHF radio: MAN", "uhf_mode", 1, ""],
		["Pedestal. STANDBY HORIZON: RUN", "sai_cage", 0, ""],
		["Left console, RADAR. POWER: OPR", "rdr_pwr", 2, ""],
		["ILS / TACAN panel: T/R", "tcn_m", 2, ""],
		["IFF MASTER: NORM", "iff_m", 3, ""],
		["TEWS panel. ICS: AUTO", "ics_op", 1, ""],
		["ANTI COL lights: ON", "anti", 0, ""],
		["CAS YAW: RESET", "cas_yaw", 0, "cas0"],
		["CAS ROLL: RESET", "cas_roll", 0, "cas1"],
		["CAS PITCH: RESET", "cas_pitch", 0, "cas2"],
		["T/O TRIM: hold until its light comes on", "to_trim", 1, "trim"],
		["FLAP: DN", "flaps", 1, ""],
		["Wait for ALN on the NAV CONTROL panel", "ins", 2, "aligned"],
		["INERTIAL knob: INS", "ins", 3, ""],
		["CANOPY handle: DN", "canopy", 2, "shut"],
		["CANOPY handle: LOCKED", "canopy", 3, ""],
		["EJECTION SEAT lever, left of the seat: ARMED", "seat_arm", 1, ""],
		["LIGHTS, on the MISC panel: TAXI", "ldg_lts", 2, ""],
		["HOLD BRAKE: OFF", "pbrake", 1, ""],
		["Main panel. MASTER ARM: ARM", "master_arm", 0, ""]]


func ready_words() -> String:
	return "READY. POWER forward to roll, lift the nose at the speed shown."


func step_done(key: String) -> bool:
	match key:
		"ready": return jfs_ready()
		"rpm1", "rpm2": return _eng(key).rpm >= _eng(key).light_at
		"idle1", "idle2": return _eng(key).lit and _eng(key).rpm > _eng(key).idle - 3.0
		"hud": return knob("hud_sym") > 0.3
		"cas0", "cas1", "cas2": return cas[int(key.right(1))]
		"trim": return trimmed
		"aligned": return aligned
		"shut": return float(air["canopy"]) < 0.02 and not air["canopy_to"]
	return false


func step_note(key: String) -> String:
	match key:
		"rpm1", "rpm2", "idle1", "idle2": return "   %d %%" % roundi(_eng(key).rpm) if _eng(key).rpm > 1.0 else ""
		"aligned": return "   %d s" % ceili(_align_time() - align) if align > 0.0 and not aligned else ""
	return ""


## The engine a step's or a control's name ends with.
func _eng(id: String) -> PitTurbofan:
	return engines[int(id.right(1)) - 1]


func cold() -> void:
	super()
	dc = false; ess = false; ac = false; main_gen = [false, false]; emer = false; hyd = [false, false, false]
	jfs = 0.0; jfs_on = false; jfs_oil = 2; crank = -1
	align = 0.0; aligned = false; radar_t = 0.0; rwr_t = 0.0; sai = 0.0
	cas = [false, false, false]; trimmed = false; trim_t = 0.0
	page = "ARMT"; mode = ""; bit_of = -1; stpt = 0; film_used = 0.0; tape_used = 0.0
	_cut = [true, true]; _thr_was = [-0.2, -0.2]; _jfs_was = 0; _fire_was = false
	_chaff_was = -1; _flares_was = -1; _chaff_t = 0.0; _flare_t = 0.0
	for k in 2:
		(engines[k] as PitTurbofan).cold(float(air["oat"]))
		sw["thr%d" % (k + 1)] = -0.2
		changed.append("thr%d" % (k + 1))
	_gear_seen = air["gear_up"]
	put("gear", "UP" if _gear_seen else "DN")
	_flaps_seen = float(air["flap_to"]) > 0.25
	put("flaps", "DN" if _flaps_seen else "UP")
	_brake_seen = float(air["air_brake_to"]) > 0.5
	put("spd_brk", "OUT" if _brake_seen else "IN")
	_canopy_seen = air["canopy_to"]
	put("canopy", "UP" if _canopy_seen else "LOCKED")
	_canopy_was = at("canopy")
	_weapon_seen = ""
	bug = float(air["hdg"])
	course = bug
	_said.clear(); _asked.clear(); warn.clear()


const FLYING := {"gen1": "ON", "gen2": "ON", "emer_gen": "AUTO", "eec1": "ON", "eec2": "ON", "mst1": "ON", "mst2": "ON", "jfs_sw": "ON", "jfs": "IN", "cc": "AUTO", "ins": "INS", "pitot": "ON",
	"oxy_sup": "ON", "ics_p": "ON", "rwr_p": "ON", "ewws_p": "ON", "cm_mode": "MAN", "mpcd_pwr": "DAY", "uhf_mode": "MAN", "sai_cage": "RUN", "rdr_pwr": "OPR", "tcn_m": "T/R", "iff_m": "NORM",
	"ics_op": "AUTO", "anti": "ANTI COL", "cas_yaw": "ON", "cas_roll": "ON", "cas_pitch": "ON", "canopy": "LOCKED", "seat_arm": "ARMED", "pbrake": "OFF", "master_arm": "ARM", "antiskid": "NORM",
	"air_src": "BOTH", "pitch_sw": "AUTO", "roll_sw": "AUTO", "ramp1": "AUTO", "ramp2": "AUTO", "fire_e1": 0, "fire_e2": 0}


func quick_start(speed: float) -> void:
	for id: String in FLYING: put(id, FLYING[id])
	if knob("hud_sym") < 0.3: put("hud_sym", 0.8)
	for k in 2:
		_cut[k] = false
		if (air["engine_ok"] as Array)[k]: (engines[k] as PitTurbofan).set_running(maxf(speed, 0.9))
	_jfs_was = 0
	jfs_on = false; crank = -1; jfs_oil = 2
	align = 60.0
	aligned = true
	radar_t = RADAR_WARM; rwr_t = RWR_WARM; sai = 1.0
	cas = [true, true, true]
	trimmed = true
	_canopy_was = at("canopy")
	if air["on_ground"] and air["canopy_to"]: asks.append("canopy_shut")
	if air["on_ground"] and float(air["flap_to"]) < 0.1 and not air["gear_up"]: asks.append("flaps_2")
	if air["night"]:
		for id: String in ["lt_flt", "lt_eng", "lt_lcon", "lt_rcon"]:
			if knob(id) < 0.1: put(id, 0.5)


func quick_stop() -> void:
	_cut = [true, true]


func set_lights(yes: bool, dark: bool) -> void:
	put("anti", "ANTI COL" if yes else "OFF")
	put("pos_l", "BRT" if yes and dark else "OFF")
	put("form_l", "3" if yes and dark else "OFF")


func set_landing(yes: bool) -> void:
	put("ldg_lts", "LDG LT" if yes else "OFF")


func set_radar_jam(to: String) -> void:
	put("ics_op", "STBY" if to == "off" else ("MAN" if to == "manual" else "AUTO"))


func jammer() -> bool:
	return true


func arm_flares(yes: bool) -> void:
	if yes: put("cm_mode", "AUTO")
	elif is_at("cm_mode", "AUTO"): put("cm_mode", "MAN")


func unsteady() -> String:
	return "CAS is off: you fly on the bare stick"


func fire_handle(e: int) -> String:
	return "fire_e%d" % (e + 1)


func brakes_set() -> bool:
	return is_at("pbrake", "ON")


func note(id: String) -> String:
	match id:
		"ap_att", "ap_alt": return "The flight controls hold height and bank by themselves while you hold the phone level"
		"can_jett": return "CANOPY JETTISON is blocked in this aircraft"
		"emer_jett", "sel_jett": return "Nothing hangs there that could be thrown away"
		"dump": return "FUEL DUMP is blocked in this aircraft"
		"vmax": return "Vmax is wired shut in peacetime"
		"xf_ctr", "xf_conf", "ext_xfr", "conf_em": return "No outside tank is carried"
		"pod", "pod_x": return "No pod is carried"
		"rdr_spl": return "SNIFF listens only; FLOOD is for a Sparrow at close range"
	return ""


# --- fingers ----------------------------------------------------------------------------------------------
func press(id: String) -> void:
	if id.begins_with("mpcd_") and id.substr(5).is_valid_int(): return _key(int(id.substr(5)))
	if id.begins_with("nk_"): return _nav_key(id.substr(3))
	match id:
		"mc": reset_master()
		"lift1", "lift2": _lift(int(id.right(1)) - 1)
		"mm_ag": _master_mode("ag")
		"mm_adi": _master_mode("adi")
		"mm_vi": _master_mode("vi")
		"disp_fl", "disp_ch":
			if not ess or at("cm_mode") < 2: say("CMD panel, right console: MODE to MAN first")
			else: asks.append("flare" if id == "disp_fl" else "chaff")
		"bit_go":
			if ac and bit_of < 0:
				bit_of = at("bit_sel")
				bit_t = 4.0


## The keys round the multipurpose display that have a word beside them.
func _key(k: int) -> void:
	if not mpcd_on(): return
	match k:
		5: page = PAGES[(PAGES.find(page) + 1) % PAGES.size()]
		6 when page == "ARMT": asks.append("pick_aim7")
		7 when page == "ARMT": asks.append("pick_aim9")
		8 when page == "ARMT": asks.append("pick_gun")
		13: page = "BIT"
		14: page = "ENG"
		15: page = "ARMT"


func _nav_key(k: String) -> void:
	if not ac: return
	match k:
		"clr": stpt = 0
		"ent": stpt = (stpt + 1) % (MapLayout.LANDING_ZONES.size() + 1)
		_: if int(k) <= MapLayout.LANDING_ZONES.size(): stpt = int(k)


## The starter takes hold of one engine at a time, and only while that one stands or turns slowly.
func _lift(k: int) -> void:
	var side: String = ["LEFT", "RIGHT"][k]
	if not jfs_ready(): say("FINGERLIFT: the starter is not running. Pull the JFS handle and wait for READY")
	elif not is_at("mst%d" % (k + 1), "ON"): say("%s ENGINE MASTER is off" % side)
	elif crank >= 0 and crank != k: say("The starter still turns the other engine")
	elif (engines[k] as PitTurbofan).rpm < LETS_GO:
		crank = k
		sounds.append("relay")


func _master_mode(m: String) -> void:
	if not ac: return
	mode = "" if mode == m else m
	if mode == "ag": asks.append("pick_gun")


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_levers_follow()
	_starter(dt)
	_turbines(dt)
	_power()
	_avionics(dt)
	_controls(dt)
	_weapons_(dt)
	_lamps()
	_readings(dt)


## The throttles: a finger moves the POWER lever with either of them, and both follow that.
func _levers_follow() -> void:
	for k in 2:
		var x: float = sw["thr%d" % (k + 1)]
		if not is_equal_approx(x, _thr_was[k]):
			_cut[k] = x < -0.001
			if not _cut[k] and _thr_was[k] >= -0.001: power_lever = x
	for k in 2:
		var id := "thr%d" % (k + 1)
		var x: float = -0.2 if _cut[k] else (power_lever if power_lever >= 0.0 else float(air["collective"]))
		if not is_equal_approx(sw[id], x): changed.append(id)
		sw[id] = x
		_thr_was[k] = x


func jfs_ready() -> bool:
	return jfs_on and jfs > 0.95


func _starter(dt: float) -> void:
	var out := at("jfs")
	if out == 1 and _jfs_was == 0 and not jfs_on:
		if not is_at("jfs_sw", "ON"): say("JFS: its switch on the ENG CONTROL panel is off")
		elif jfs_oil <= 0: say("JFS: both accumulators are empty, they fill again while an engine runs")
		else:
			jfs_oil -= 1
			jfs_on = true
			sounds.append("relay")
	elif out == 1 and _jfs_was == 1 and (jfs_ready() or not jfs_on): put("jfs", "IN")      # a spring takes the handle back
	_jfs_was = at("jfs")
	if not is_at("jfs_sw", "ON"): jfs_on = false
	jfs = move_toward(jfs, 1.0 if jfs_on else 0.0, dt / (5.0 if jfs_on else 6.0))
	if not jfs_on: crank = -1
	elif crank >= 0 and (engines[crank] as PitTurbofan).rpm > LETS_GO:
		crank = -1
		if engines.all(func(e: PitTurbofan) -> bool: return e.rpm > LETS_GO): jfs_on = false       # its work is done
	if hyd[2] and engines.any(func(e: PitTurbofan) -> bool: return e.driving()): jfs_oil = 2


func _turbines(dt: float) -> void:
	running = false
	for k in 2:
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		var ok: bool = (air["engine_ok"] as Array)[k]
		var fuel: bool = not _cut[k] and is_at("mst" + n, "ON") and at("fire_e" + n) == 0 and ok and float(air["fuel_kg"]) > 0.0
		match e.step(dt, CRANK * jfs if crank == k else 0.0, fuel, maxf(sw["thr" + n], 0.0), is_at("eec" + n, "ON"), 0.0 if air["on_ground"] else float(air["ias"]), float(air["oat"])):
			"light": sounds.append("light")
			"hot": say("HOT START: the fuel came before 18 % rpm. THROTTLE to OFF, let it turn, then IDLE again")
		share[k] = (1.0 if is_at("eec" + n, "ON") else 0.85) if e.driving() else 0.0
		running = running or e.driving()


func _power() -> void:
	var was := ac
	var turns := func(k: int, rpm: float) -> bool: return (engines[k] as PitTurbofan).rpm > rpm
	hyd = [turns.call(0, 20.0) and air["hyd"][0], turns.call(1, 20.0) and air["hyd"][1], (turns.call(0, 16.0) or turns.call(1, 16.0)) and air["hyd"][2]]
	for k in 2: main_gen[k] = is_at("gen%d" % (k + 1), "ON") and (engines[k] as PitTurbofan).lit and turns.call(k, 44.0)
	ac = main_gen[0] or main_gen[1]
	emer = hyd[2] and (is_at("emer_gen", "MAN") or is_at("emer_gen", "AUTO") and not (main_gen[0] and main_gen[1]) or is_at("emer_gen", "ISOL") and not ac)
	ess = ac or emer
	dc = ess or jfs > 0.5                                    # the starter's own little generator lights a few lamps
	if ac and not was: sounds.append("relay")


func _align_time() -> float:
	return ALIGN["STOR"] if is_at("ins", "STOR") else ALIGN["GC"]


func _avionics(dt: float) -> void:
	var still: bool = air["on_ground"] and (air["vel"] as Vector3).length() < 1.0
	if at("ins") == 0 or not ess:
		align = 0.0
		aligned = false
	elif not aligned and ac:
		if at("ins") == 3 and align < ALIGN["STOR"]:
			if not _said.has("ins"): say("INS: it has not aligned. Back to GC, and stand still")
			_said["ins"] = true
		elif still:
			_said.erase("ins")
			align += dt
			if align >= _align_time(): aligned = true
		elif align > LEVEL: align = LEVEL                    # rolling spoils it: from there again
	radar_t = minf(radar_t + dt, RADAR_WARM) if ac and at("rdr_pwr") > 0 else 0.0
	rwr_t = minf(rwr_t + dt, RWR_WARM) if ac and is_at("rwr_p", "ON") else 0.0
	sai = clampf(sai + (dt / 4.0 if ess and is_at("sai_cage", "RUN") else -dt / 200.0), 0.0, 1.0)
	if bit_of >= 0:
		bit_t -= dt
		if bit_t <= 0.0 or not ac: bit_of = -1
	if held("hsi_hdg"): bug = 360.0 * knob("hsi_hdg")
	if held("hsi_crsk"): course = 360.0 * knob("hsi_crsk")
	rwr_on = rwr_t >= RWR_WARM
	radar_jam = "off"
	if ac and is_at("ics_p", "ON") and not is_at("ics_op", "STBY"): radar_jam = "manual" if is_at("ics_op", "MAN") else "auto"
	flares_auto = is_at("cm_mode", "AUTO")


func _controls(dt: float) -> void:
	# the augmentation: reset once, it stays until its switch or the power goes
	for k in 3:
		var id: String = ["cas_yaw", "cas_roll", "cas_pitch"][k]
		if is_at(id, "OFF") or not ac or not (hyd[0] or hyd[1]) or not cb("cb_afcs"): cas[k] = false
		elif is_at(id, "RESET"): cas[k] = true
	stab_ok = cas[1] or cas[2]
	boost = 1.0 if hyd[0] and hyd[1] else (0.85 if hyd[0] or hyd[1] else 0.5)
	trim_t = trim_t + dt if held("to_trim") and ac else 0.0
	if trim_t > 0.8: trimmed = true
	if not air["on_ground"]: trimmed = false
	toe_brakes = at("emer_brake") == 1 and air["on_ground"]
	if brakes_set() and running and maxf(sw["thr1"], sw["thr2"]) > 0.25: put("pbrake", "OFF")
	# gear, flaps and speed brake work on the utility system
	var up: bool = air["gear_up"]
	var spare := at("alt_gear") == 1 and up                  # its own accumulator, down only
	_lever("gear", 0 if up else 1, 0 if _gear_seen else 1, "gear", "" if (hyd[2] and cb("cb_ldg_gear")) or spare or at("gear") == 0 and air["on_ground"] else "LANDING GEAR: no utility pressure. Pull EMERG LG, then put the handle DN")
	_gear_seen = up
	var down := float(air["flap_to"]) > 0.25
	_lever("flaps", int(down), int(_flaps_seen), "flaps_0" if at("flaps") == 0 else "flaps_2", "" if hyd[2] and cb("cb_flap") else "FLAPS: no utility pressure")
	_flaps_seen = down
	var braking := float(air["air_brake_to"]) > 0.5
	_lever("spd_brk", int(braking), int(_brake_seen), "air_brake", "" if hyd[2] and cb("cb_spd_bk") else "SPEED BRAKE: no utility pressure")
	_brake_seen = braking
	_canopy()
	if at("can_jett") == 1: put("can_jett", "IN")
	if at("dump") == 0: put("dump", "NORM")
	if at("vmax") == 0: put("vmax", "OFF")
	# lights
	nav_lights = ac and (at("pos_l") > 0 or is_at("anti", "ANTI COL"))
	landing_light = ac and not is_at("ldg_lts", "OFF")


## The canopy's handle. It has its own accumulator and needs no power.
func _canopy() -> void:
	var open: bool = air["canopy_to"]
	var now := at("canopy")
	if open != _canopy_seen: put("canopy", "UP" if open else "LOCKED")       # from the MENU
	elif now != _canopy_was:
		if now == 0 and not air["on_ground"]:
			say("CANOPY: not in flight")
			put("canopy", "LOCKED")
		elif now == 0: asks.append("canopy_open")
		elif now == 2 and open: asks.append("canopy_shut")
		elif now == 3 and (open or float(air["canopy"]) > 0.02):
			say("CANOPY: let it close first, then LOCKED")
			put("canopy", "DN")
			if open: asks.append("canopy_shut")
	_canopy_was = at("canopy")
	# what this step asked for is no surprise in the next one
	_canopy_seen = true if asks.has("canopy_open") else (false if asks.has("canopy_shut") else open)


func canopy_locked() -> bool:
	return is_at("canopy", "LOCKED") and float(air["canopy"]) < 0.02


func _weapons_(dt: float) -> void:
	# the WEAPON switch on the throttle and the game's own button go together
	var w := String(air["weapon"])
	var here := WPN.find(w)
	if w != _weapon_seen:
		if here >= 0: put("wpn", here)
		_weapon_seen = w
	elif at("wpn") != _wpn_was: asks.append("pick_" + WPN[at("wpn")])
	_wpn_was = at("wpn")
	var why := "" if ac and is_at("master_arm", "ARM") else "MASTER ARM"
	if why == "" and float(air["gear"]) > 0.98 and not is_at("arm_safe", "ORIDE"): why = "GEAR IS DOWN"
	no_guns = why
	no_missiles = why
	no_bombs = why
	# fire bottle: one for both engines and the gearboxes, it goes where the pressed light says
	var go := is_at("fire_sw", "DISCH")
	if go and not _fire_was:
		if at("fire_e1") + at("fire_e2") + at("fire_amad") == 0: say("Press the red FIRE light of the burning engine first")
		else: asks.append("bottle")
	_fire_was = go
	if is_at("cm_jett", "JETT") and ess and int(air["flares"]) > 0 and fmod(t, 0.4) < dt: asks.append("flare")
	for one: Array in [["chaff", _chaff_was], ["flares", _flares_was]]:
		if int(one[1]) > int(air[one[0]]):
			if one[0] == "chaff": _chaff_t = 1.0
			else: _flare_t = 1.0
	_chaff_was = int(air["chaff"]); _flares_was = int(air["flares"])
	_chaff_t -= dt; _flare_t -= dt
	var runs: bool = is_at("hud_cam", "RUN") or is_at("hud_cam", "TRIG") and bool(air.get("firing", false))
	if ac and runs: film_used = minf(film_used + dt * 0.5, 99.0)
	if ac and is_at("vtr_rec", "ON"): tape_used = minf(tape_used + dt / 60.0, 30.0)


## What the pilot has switched on: asked by the displays and by the glass (GlassHud).
func mpcd_on() -> bool:
	return ac and at("mpcd_pwr") > 0


func radar_on() -> bool:
	return radar_t >= RADAR_WARM and at("rdr_pwr") >= 2 and not is_at("rdr_spl", "SNIFF")


func level() -> bool:
	return ess and align >= LEVEL


## The head-up display's brightness, 0 = dark.
func hud_light() -> float:
	if not ac or knob("hud_sym") < 0.03: return 0.0
	return (0.45 + 0.55 * knob("hud_sym")) * (1.0 if is_at("hud_day", "DAY") else 0.55)


## Which marks it shows.
func hud_modes() -> Dictionary:
	var all := is_at("hud_rej", "NORM")
	var low: bool = is_at("steer_mode", "ILS/T") or is_at("steer_mode", "ILS/N")
	var to := to_place(goal())
	var v := (air["vel"] as Vector3).length()
	return {"eagle": true, "scales": is_at("cc", "AUTO"), "vv": all and low, "ladder": level(), "fpm": level() and is_at("cc", "AUTO"), "speed": 0, "radar_alt": false, "ralt": false,
		"reticle": knob("hud_stby") > 0.05, "drop": knob("hud_dep"), "heading": level(), "arm": "ARM" if is_at("master_arm", "ARM") else "SAFE",
		"stpt": "%s %.1f" % ["B" if stpt == 0 else "N%d" % stpt, minf(float(to[1]) / 1852.0, 999.0)],
		"time": "" if v < 30.0 else "%02d:%02d" % [mini(int(to[1] / v / 60.0), 99), int(to[1] / v) % 60], "warn": false, "mode": master_mode()}


## The word for it on the glass: a master mode somebody pressed, or what FIRE sends off.
func master_mode() -> String:
	if mode != "": return mode.to_upper()
	return {"aim7": "MRM", "aim9": "SRM"}.get(String(air["weapon"]), "GUN")


## Where the steerpoint is.
func goal() -> Vector3:
	if stpt <= 0 or stpt > MapLayout.LANDING_ZONES.size(): return air["base"]
	var at_: Vector2 = MapLayout.LANDING_ZONES[stpt - 1]["center"]
	return Vector3(at_.x, 0.0, at_.y)


func goal_name() -> String:
	return "BASE" if stpt <= 0 else String(MapLayout.LANDING_ZONES[stpt - 1]["name"]).to_upper()


## The navigation panel's window.
func nav_lines() -> Array[String]:
	if not ac or at("ins") == 0: return []
	if not aligned: return ["ALIGN  %s" % ("STOR HDG" if is_at("ins", "STOR") else "GYRO COMPASS"), "%d %%" % mini(roundi(align / _align_time() * 100.0), 99)]
	var to := to_place(goal())
	match at("nav_sel"):
		1: return ["PP  X %.1f KM" % (float(air["pos"].x) / 1000.0), "    Y %.1f KM" % (-float(air["pos"].z) / 1000.0)]
		2: return ["WIND", "HDG %03d  %d KT" % [roundi(float(air["hdg"])) % 360, roundi((air["vel"] as Vector3).length() * 1.944)]]
		3:
			var home := to_place(air["base"])
			return ["TCN %d%d%d X  BASE" % [at("tcn_0"), at("tcn_1"), at("tcn_2")], "%03d  %.1f NM" % [roundi(home[0]) % 360, home[1] / 1852.0]]
		4:
			var v := (air["vel"] as Vector3).length()
			return ["%02d:%02d:%02d" % [int(air["hour"]), int(air["minute"]), int(t) % 60], "TO GO  %s" % ("--:--" if v < 30.0 else "%02d:%02d" % [int(to[1] / v / 60.0), int(to[1] / v) % 60])]
	return ["DEST %d %s" % [stpt, goal_name()], "%03d  %.1f NM" % [roundi(to[0]) % 360, to[1] / 1852.0]]


func uhf_khz() -> float:
	if is_at("uhf_mode", "GUARD"): return 243000.0
	if is_at("uhf_mode", "CHAN"): return 251000.0 + 3725.0 * at("uhf_chan")
	return (220.0 + 10.0 * at("uhf_100") + at("uhf_1")) * 1000.0 + 25.0 * at("uhf_dec")


# --- lamps ------------------------------------------------------------------------------------------------
func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var g: bool = air["on_ground"]
	var lb := float(air["fuel_kg"]) * LB
	var down := float(air["gear"]) > 0.98
	var all := dc and (is_at("lt_test", "LT TEST") or is_at("warn_t", "TEST"))
	var c := {}
	for k in 2:
		var e: PitTurbofan = engines[k]
		var s: String = "LR"[k]
		c[s + "_GEN"] = not main_gen[k]
		c[s + "_BLEED_AIR"] = bool((air["fire"] as Array)[k])
		c[s + "_OIL_PRESS"] = e.oil < 8.0
		c[s + "_ENG_CONTR"] = is_at("eec%d" % (k + 1), "OFF") or not e.driving() or bool((air["engine_hurt"] as Array)[k])
		c[s + "_INLET"] = is_at("ramp%d" % (k + 1), "EMERG")
	c["EMER_BST_ON"] = emer
	c["BST_SYS_MAL"] = not cb("cb_bst_pump") or not cb("cb_emer_pump")
	c["FUEL_LOW"] = lb < LOW
	c["BINGO_FUEL"] = lb < knob("bingo_set") * BINGO_FULL * 1000.0
	c["ECS"] = is_at("air_src", "OFF")
	c["INLET_ICE"] = false
	c["WNDSHLD_HOT"] = is_at("ice_ws", "ON") and g
	c["OXY_LOW"] = is_at("oxy_sup", "OFF") or held("oxy_t")
	c["HYDRAULIC"] = not hyd[0] or not hyd[1] or not hyd[2]
	c["ANTI_SKID"] = is_at("antiskid", "OFF")
	c["HOOK"] = is_at("hook", "DN")
	c["ROLL_RATIO"] = is_at("roll_sw", "EMERG") or not hyd[2] or not cb("cb_roll_ratio")
	c["PITCH_RATIO"] = is_at("pitch_sw", "EMERG") or not hyd[2] or not cb("cb_pitch_ratio")
	c["RUDR_LMTR"] = false
	c["CAS_YAW"] = not cas[0]
	c["CAS_ROLL"] = not cas[1]
	c["CAS_PITCH"] = not cas[2]
	c["AUTO_PLT"] = false
	c["TOT_TEMP_HI"] = (air["vel"] as Vector3).length() > 680.0
	var bit := {"RDR": radar_t < RADAR_WARM, "INS": not aligned, "HUD": knob("hud_sym") < 0.03, "IFF": at("iff_m") == 0, "TEWS": not rwr_on, "CAS": cas.has(false), "ADC": is_at("cc", "OFF"), "AHRS": false}
	var calm := {"SPD_BK_OUT": float(air["air_brake"]) > 0.05, "JFS_LOW": jfs_oil < 2, "AV_BIT": bit.values().has(true), "DSPL_FLO_LO": ac and is_at("air_src", "OFF")}
	warn = c
	var for_master := {}
	for k: String in c:
		_lamp("C_" + k, ess and c[k] or all)
		for_master[k] = 1.0 if c[k] else 0.0
	for k: String in calm: _lamp("C_" + k, ess and calm[k] or all)
	for k: String in bit: _lamp("BIT_" + k, ac and bit[k] or all)
	if bit_of >= 0:                                          # the one under test blinks
		lit["BIT_" + ["RDR", "IFF", "INS", "CAS", "HUD", "TEWS"][bit_of]] = 1.0 if fmod(t, 0.5) < 0.25 else 0.0
	var was := _master
	var mc := master_caution(for_master, ess)
	if mc and not was: sounds.append("caution")
	_lamp("MASTER_CAUTION", mc or all)
	# fire: these work as soon as the starter turns
	var test := dc and is_at("fire_sw", "TEST")
	for k in 2: _lamp("FIRE_%d" % (k + 1), dc and bool((air["fire"] as Array)[k]) or test or all)
	_lamp("FIRE_AMAD", test or all)
	_lamp("JFS_READY", jfs_ready() or all)
	for k in 2: _lamp("LIFT%d" % (k + 1), crank == k)
	_lamp("CANOPY_UNLOCKED", dc and not canopy_locked() or all)
	# gear
	for k: String in ["NOSE", "LEFT", "RIGHT"]: _lamp("G_" + k, ess and down or all)
	var low_slow: bool = not g and float(air["ias"]) < 200.0 and float(air["agl"]) < 10000.0 and float(air["fpm"]) < -250.0 and not down
	_lamp("GEAR_HANDLE", ess and (float(air["gear"]) > 0.02 and not down or low_slow) or all)
	# master modes, trim, platform, tanker
	_lamp("MM_AG", ac and mode == "ag" or all)
	_lamp("MM_ADI", ac and mode == "adi" or all)
	_lamp("MM_VI", ac and mode == "vi" or all)
	_lamp("TO_TRIM", ac and held("to_trim") and trimmed or all)
	_lamp("ALN", ac and aligned and at("ins") in [1, 2] and fmod(t, 0.8) < 0.5 or all)
	var door: bool = hyd[2] and not is_at("slipway", "CLOSE")
	_lamp("AR_READY", door or all)
	_lamp("AR_RDY", door or all)
	var home := to_place(air["base"])
	_lamp("BEACON", ac and not g and down and float(home[1]) < 1500.0 and float(air["agl"]) < 1500.0 and fmod(t, 0.3) < 0.15 or all)
	_lamp("MPCD_BIT", all)
	# weapons: the light on the arch, a target held, or a missile that would reach it
	var seen: bool = air["target_spot"] is Vector2 and air["target_spot"] != Vector2.INF
	_lamp("LOCK_SHOOT", ac and String(air["weapon"]) != "gun" and (bool(air["locked"]) and fmod(t, 0.3) < 0.18 or seen and not air["locked"]) or all)
	# threats, jammer, dispenser
	var heard := false
	for r: Dictionary in air["radars"]:
		if int(r["level"]) != RadarDefence.Level.SEARCH: heard = true
	var jams := radar_jam != "off"
	for k in range(1, 5): _lamp("SET_%d" % k, jams and (not heard or fmod(t + 0.1 * k, 0.4) < 0.2) or all)
	_lamp("CM_ICS", jams and (heard and rwr_on or radar_jam == "manual") or all)
	_lamp("CM_PROG", ess and at("cm_mode") >= 2 or all)
	_lamp("CM_CHAFF", ess and _chaff_t > 0.0 or all)
	_lamp("CM_FLARE", ess and _flare_t > 0.0 or all)
	_lamp("CM_MIN_CHAFF", ess and at("cm_mode") > 0 and int(air["chaff"]) < 6 or all)
	_lamp("CM_MIN_FLARE", ess and at("cm_mode") > 0 and int(air["flares"]) < 6 or all)
	var dim := lerpf(0.35, 1.0, knob("lt_warn"))
	for k: String in lit:
		if lit[k] > 0.0: lit[k] = dim


## Angle of attack in the gauge's units: 20 to 22 for the approach.
func aoa() -> float:
	return clampf(10.0 + 1.05 * float(air["alpha"]), 0.0, 45.0) if float(air["ias"]) > 60.0 else 0.0


# --- readings ---------------------------------------------------------------------------------------------
func _readings(dt: float) -> void:
	var v := val
	var lb := float(air["fuel_kg"]) * LB
	v["displays"] = 1.0 if ess else 0.0
	v["stick"] = air["cyclic"]
	for k in 2:
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		v["rpm" + n] = e.rpm if ess else 0.0
		follow("ftit" + n, e.ftit / 100.0 if ess else 0.0, dt, 0.3)
		v["ftitc" + n] = roundf(float(v["ftit" + n]) * 10.0) * 10.0
		follow("ff" + n, e.flow / 1000.0 if ac else 0.0, dt, 0.3)
		follow("noz" + n, e.nozzle if ac else 0.0, dt, 0.4)
		follow("oil" + n, e.oil if ac else 0.0, dt, 0.4)
		follow("pc" + n, 3.0 if hyd[k] and ess else 0.0, dt, 0.6)
	follow("utl", 3.0 if hyd[2] and ess else 0.0, dt, 0.6)
	# fuel: the needle for everything inside, the two windows for what the knob asks
	follow("fuel", (6.0 if at("fuel_sel") == 0 else lb / 1000.0) if ac else 0.0, dt, 0.8)
	v["bingo"] = knob("bingo_set") * BINGO_FULL
	v["fuel_tot"] = (roundf(lb / 100.0) * 100.0 if at("fuel_sel") > 0 else 6000.0) if ac else 0.0
	var feed := minf(lb * 0.5, 1350.0)
	var wing := clampf((lb - 2.0 * feed) * 0.5 - 1650.0, 0.0, 2750.0)
	var part: float = [600.0, feed, wing, maxf(lb - 2.0 * (feed + wing), 0.0), 0.0, 0.0][at("fuel_sel")]
	v["fuel_l"] = roundf(part / 50.0) * 50.0 if ac else 0.0
	v["fuel_r"] = v["fuel_l"] if at("fuel_sel") != 3 else 0.0
	# air data
	var ft := float(air["alt"])
	v["ias"] = float(air["ias"])
	v["mach100"] = roundf((air["vel"] as Vector3).length() / 3.38)
	v["alt"] = maxf(ft + (knob("baro_set") - QNH) * 1000.0, 0.0)
	v["baro"] = roundf(2992.0 + (knob("baro_set") - QNH) * 100.0)
	follow("vvi", clampf(float(air["fpm"]) / 1000.0, -6.0, 6.0), dt, 0.4)
	follow("aoa", aoa() if ess else 0.0, dt, 0.25)
	v["gmeter"] = clampf(float(air["g"]), -4.0, 10.0)
	var quick := clampf(float(air["ias"]) / 600.0, 0.0, 1.0)
	follow("pitch_r", 0.4 if not hyd[2] or is_at("pitch_sw", "EMERG") else lerpf(1.0, 0.35, quick), dt, 0.8)
	v["flap_i"] = float(air["flap"]) if ess else 0.0
	var sealed: bool = float(air["canopy"]) < 0.02 and not is_at("air_src", "OFF") and running and at("vent") == 0
	follow("cabin", (minf(ft, 8000.0) + maxf(ft - 23000.0, 0.0) * 0.4 if sealed else ft) / 1000.0, dt, 5.0)
	v["oxy_p"] = 0.8 if is_at("oxy_sup", "ON") else 0.0
	v["oxy_flow"] = 1.0 if is_at("oxy_sup", "ON") and fmod(t, 4.0) < 1.7 else 0.0
	follow("oxy_q", (0.0 if held("oxy_t") else 8.6) if ess else 0.0, dt, 0.8)
	# gyros
	var up := level()
	v["att_flag"] = 0.0 if up else 1.0
	v["hsi_flag"] = 0.0 if up else 1.0
	var settle := clampf(align / LEVEL, 0.0, 1.0) if ess else 0.0
	follow("pitch", lerpf(-14.0, float(air["pitch"]) + (knob("adi_trim") - 0.5) * 10.0, settle), dt, 0.05 if up else 1.0)
	follow("roll", lerpf(22.0, float(air["bank"]), settle), dt, 0.05 if up else 1.0)
	follow("turn", clampf(float(air["yaw_rate"]) / 3.0, -1.0, 1.0) if ess else 0.0, dt, 0.3)
	var caged := is_at("sai_cage", "CAGE")
	v["sai_flag"] = 1.0 if caged or sai < 0.5 else 0.0
	v["sai_pitch"] = 0.0 if caged else float(air["pitch"]) * sai - 25.0 * (1.0 - sai)
	v["sai_roll"] = 0.0 if caged else float(air["bank"]) * sai + 30.0 * (1.0 - sai)
	v["mag_hdg"] = float(air["hdg"])
	if up: v["hsi_card"] = float(air["hdg"])
	# steering
	var card: float = v.get("hsi_card", 0.0)
	var home := to_place(air["base"])
	var to := to_place(goal())
	var led: Array = to if is_at("steer_mode", "NAV") else home
	var deaf := not is_at("steer_mode", "NAV") and at("tcn_m") == 0
	v["_nm10"] = roundf(float(to[1]) / 185.2)
	v["dme"] = minf(roundf(float(led[1]) / 185.2), 9999.0) if ac and not deaf else 0.0
	_swing("hsi_brg", float(led[0]) - card if ac and not deaf else 90.0, dt)
	_swing("hsi_bug", bug - card, dt)
	_swing("hsi_crs", course - card, dt)
	v["course"] = fposmod(roundf(course), 360.0)
	follow("steer", steer(float(led[0])) if up and not deaf else 0.0, dt, 0.3)
	var slope := rad_to_deg(atan2(float(air["agl"]) / KM_FT * 1000.0, maxf(float(home[1]), 1.0)))
	var ils: bool = at("steer_mode") >= 2 and ac and at("tcn_m") > 0
	follow("gs", clampf((1.5 + 3.0 * knob("adi_gs") + 0.1 - slope) / 1.0, -1.0, 1.0) if ils and float(home[1]) < 20000.0 else 0.0, dt, 0.3)
	v["ils_khz"] = 11030.0
	v["uhf_khz"] = uhf_khz()
	v["uhf_ch"] = at("uhf_chan") + 1.0
	v["film"] = roundf(99.0 - film_used)
	v["vtr_min"] = roundf(30.0 - tape_used)
	v["ch_n"] = float(air["chaff"]) if ess and at("cm_mode") > 0 else -1.0
	v["fl_n"] = float(air["flares"]) if ess and at("cm_mode") > 0 else -1.0
	v["clk_m"] = float(air["minute"])
	v["clk_h"] = fmod(float(air["hour"]), 12.0) + float(air["minute"]) / 60.0


## A needle that turns the short way round.
func _swing(id: String, to: float, dt: float) -> void:
	var x: float = val.get(id, 0.0)
	val[id] = fposmod(x + wrapf(to - x, -180.0, 180.0) * (1.0 - exp(-dt / 0.15)), 360.0)


# --- light and sound ---------------------------------------------------------------------------------------
func circuits() -> Array:
	if not ess: return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	return [0.0, knob("lt_flt"), knob("lt_eng"), maxf(knob("lt_lcon"), knob("lt_rcon")), 0.0, 0.0, 0.0]


func lamp_tint() -> Vector3:
	return Vector3(1.0, 0.92, 0.78)


func flood() -> Vector3:
	return Vector3(1.0, 0.95, 0.85) * maxf(knob("lt_flood"), knob("lt_chart") * 0.4) * (0.35 if ess else 0.0)


func hum() -> Dictionary:
	return {"apu": jfs}
