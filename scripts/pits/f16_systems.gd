class_name F16Systems
extends PitSystems
## The F-16C's cockpit. The battery wakes the flight control computers and lets the jet fuel starter, a small turbine
## with its own air bottles, turn the engine. At 20 % rpm the throttle comes over its stop to IDLE; the engine lights,
## throws the starter off at 55 % and drives a standby and a main generator and both hydraulic pumps. Then the inertial
## platform aligns while the radar, displays and weapons get their power. Order and numbers follow the flight manual
## (T.O. 1F-16CJ-1, before and after starting the engine); long waits are shortened.

const QNH := 0.5                          # the altimeter knob's middle: 29.92
const ALIGN := {"STOR HDG": 14.0, "NORM": 30.0}      # seconds, for minutes in the real one
const RADAR_WARM := 8.0
const RWR_WARM := 4.0
const LEVEL := 10.0                       # seconds until the platform stands level
const EPU_SECONDS := 600.0                # ten minutes of hydrazine
const LOWS := [100, 200, 300, 500, 1000]
const PAGES := ["FCR", "HSD", "SMS"]
const RANGES := [5, 10, 20, 40]           # nautical miles
const TEXT := {"cni": "", "com1": "COM 1", "com2": "COM 2", "iff": "IFF", "list": "LIST", "tcn": "TACAN", "alow": "ALOW", "stpt": "STPT", "time": "TIME", "mark": "MARK"}

var engine := PitTurbofan.new()
var batt := 1.0
var ac := false                           # a generator, or the emergency unit
var main_gen := false
var stby_gen := false
var epu := false
var epu_fuel := 100.0
var hyd := [false, false]                 # systems A and B have pressure
var flcs := false                         # the flight control computers have power
var flcs_ok := false                      # and have passed their test since
var bit_t := -1.0                         # seconds the test has run, -1 = it does not
var jfs := 0.0                            # the starter's own speed, 0..1
var jfs_bottles := 2
var align := 0.0
var aligned := false
var radar_t := 0.0
var rwr_t := 0.0
var mfd_t := 0.0
# the displays
var pages := ["FCR", "HSD"]               # left, right
var scale := [1, 1]                       # places in RANGES
var bright := [1.0, 1.0]
var ripple := 1                           # pairs of bombs for one press
var ded := "cni"
var stpt := 0
var low := 1
var bingo := 1500
var bug := 0.0
var course := 0.0
var fault := 0                            # which one the fault list shows
var warn := {}
var _cut := true
var _thr_was := -0.2
var _hat_was := 0
var _gear_seen := false
var _canopy_seen := false
var _flaps_due := false
var _jfs_was := 1
var _mark := Vector3.INF
var _jett_t := 0.0
var _said := {}
var _faults: Array[String] = []


func _init() -> void:
	share = [0.0]
	air["engine_ok"] = [true]
	air["engine_hurt"] = [false]
	air["fire"] = [false]
	air.merge({"flap": 0.0, "flap_to": 0.0, "gear": 1.0, "gear_up": false, "g": 1.0, "air_brake": 0.0, "air_brake_to": 0.0, "canopy": 0.0, "canopy_to": false,
		"alpha": 0.0, "weapon": "gun", "gun": 511, "bombs_left": 6, "aim9_left": 4, "locked": false})


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Left console, ELEC panel. MAIN PWR: BATT", "main_pwr", 1, ""],
		["TEST panel, FLCS PWR TEST: hold TEST, lamps A to D must light", "t_flcs", 0, "did"],
		["MAIN PWR: MAIN PWR", "main_pwr", 0, ""],
		["Left wall, CANOPY switch: CLOSE", "canopy", 2, "shut"],
		["CANOPY HANDLE: LOCK", "can_lock", 1, ""],
		["ENG & JET START panel. JFS: START 2. Wait for 20 % rpm", "jfs", 2, "rpm20"],
		["THROTTLE: tap it over the stop to IDLE. Wait for 70 % rpm", "thr", 0, "idle"],
		["TEST panel. FIRE & OHEAT DETECT: hold, two red lamps must light", "t_fire", 1, "did"],
		["MAL & IND LTS: hold, every lamp must light", "t_lts", 1, "did"],
		["PROBE HEAT: on", "probe", 0, ""],
		["Right console, AVIONICS POWER. FCC: on", "av_fcc", 0, ""],
		["SMS, the stores computer: on", "av_sms", 0, ""],
		["MFD, the two displays: on", "av_mfd", 0, ""],
		["UFC, the keypad and its display: on", "av_ufc", 0, ""],
		["MAP: on", "av_map", 0, ""],
		["INS knob: NORM. It aligns while you go on", "ins", 2, ""],
		["SNSR PWR panel. FCR, the radar: ON", "fcr", 0, ""],
		["RDR ALT, the radar altimeter: ON", "ralt", 0, ""],
		["Keypad, SYM wheel: up, the head-up display lights", "hud_sym", 0.8, "hud"],
		["Left console. FLCS BIT: BIT, a test of the flight controls", "flcs_bit", 0, "bit"],
		["UHF BACKUP radio: MAIN", "uhf_mode", 1, ""],
		["IFF MASTER: NORM", "iff_m", 3, ""],
		["ECM pod: OPR", "ecm", 0, ""],
		["EPU: NORM, it starts by itself in an emergency", "epu", 1, ""],
		["ANTI-COLLISION strobe: 1", "anti", 1, ""],
		["THREAT WARNING AUX panel. POWER: press", "ta_pwr", 1, ""],
		["CMDS panel. RWR: ON", "cm_rwr", 0, ""],
		["CH, chaff: ON", "cm_ch", 0, ""],
		["FL, flares: ON", "cm_fl", 0, ""],
		["CMDS MODE: MAN", "cm_mode", 2, ""],
		["Landing gear panel. STORES CONFIG: CAT III, you carry bombs", "cat", 1, ""],
		["OXYGEN SUPPLY: ON", "oxy_sup", 1, ""],
		["Wait for INS RDY on the AVIONICS POWER panel", "ins", 2, "aligned"],
		["INS knob: NAV", "ins", 3, ""],
		["EJECTION SEAT lever: ARMED", "seat_arm", 1, ""],
		["LIGHTS: TAXI", "ldg_lts", 2, ""],
		["PARKING BRAKE: ANTI-SKID", "pbrake", 1, ""],
		["MASTER ARM: ARM", "master_arm", 0, ""]]


func ready_words() -> String:
	return "READY. POWER forward to roll, lift the nose at the speed shown."


func step_done(key: String) -> bool:
	match key:
		"shut": return float(air["canopy"]) < 0.02 and not air["canopy_to"]
		"rpm20": return engine.rpm >= engine.light_at
		"idle": return engine.lit and engine.rpm > engine.idle - 3.0
		"hud": return knob("hud_sym") > 0.3
		"bit": return flcs_ok
		"aligned": return aligned
	return false


func step_note(key: String) -> String:
	match key:
		"rpm20", "idle": return "   %d %%" % roundi(engine.rpm) if engine.rpm > 1.0 else ""
		"bit": return "   %d s" % ceili(BIT_SECONDS - bit_t) if bit_t >= 0.0 else ""
		"aligned": return "   %d s" % ceili(_align_time() - align) if align > 0.0 and not aligned else ""
	return ""


const BIT_SECONDS := 8.0


func cold() -> void:
	super()
	dc = false; ac = false; main_gen = false; stby_gen = false; epu = false; epu_fuel = 100.0
	batt = 1.0; hyd = [false, false]; flcs = false; flcs_ok = false; bit_t = -1.0
	jfs = 0.0; jfs_bottles = 2; align = 0.0; aligned = false; radar_t = 0.0; rwr_t = 0.0; mfd_t = 0.0
	pages = ["FCR", "HSD"]; scale = [1, 1]; bright = [1.0, 1.0]; ripple = 1; ded = "cni"; stpt = 0; low = 1
	fault = 0; _cut = true; _thr_was = -0.2; _hat_was = 0; _jfs_was = 1; _jett_t = 0.0; _flaps_due = true
	_mark = Vector3.INF
	engine.cold(float(air["oat"]))
	sw["thr"] = -0.2
	changed.append("thr")
	_gear_seen = air["gear_up"]
	_canopy_seen = air["canopy_to"]
	put("gear", "UP" if _gear_seen else "DN")
	bug = float(air["hdg"])
	course = bug
	_said.clear(); _asked.clear(); warn.clear(); _faults.clear()


const FLYING := {"main_pwr": "MAIN PWR", "can_lock": "LOCK", "canopy": "OFF", "jfs": "OFF", "probe": "PROBE HT", "av_fcc": 0, "av_sms": 0, "av_mfd": 0, "av_ufc": 0, "av_map": 0,
	"ins": "NAV", "fcr": "ON", "ralt": "ON", "uhf_mode": "MAIN", "iff_m": "NORM", "ecm": "OPR", "epu": "NORM", "anti": "1", "ta_pwr": 1, "cm_rwr": "ON", "cm_ch": "ON", "cm_fl": "ON",
	"cm_mode": "MAN", "cat": "CAT III", "oxy_sup": "ON", "seat_arm": "ARMED", "master_arm": "ARM", "fuel_mst": "MASTER", "pbrake": "ANTI-SKID", "eng_feed": "NORM", "air_src": "NORM",
	"rf": "NORM", "lef": "AUTO", "dbu": "OFF", "flcs_bit": "OFF", "eng_cont": "PRI"}


func quick_start(speed: float) -> void:
	for id: String in FLYING: put(id, FLYING[id])
	if knob("hud_sym") < 0.3: put("hud_sym", 0.8)
	_cut = false
	batt = maxf(batt, 0.8)
	if (air["engine_ok"] as Array)[0]: engine.set_running(maxf(speed, 0.9))      # it pulls at once
	flcs_ok = true
	bit_t = -1.0
	align = 60.0
	aligned = true
	radar_t = RADAR_WARM; rwr_t = RWR_WARM; mfd_t = 5.0
	_flaps_due = false
	if air["on_ground"] and air["canopy_to"]: asks.append("canopy_shut")
	if air["night"]:
		for id: String in ["lt_inst", "lt_cons"]:
			if knob(id) < 0.1: put(id, 0.5)


func quick_stop() -> void:
	_cut = true


func set_lights(yes: bool, dark: bool) -> void:
	put("ext_mst", "NORM" if yes else "OFF")
	put("anti", 1 if yes else 0)
	put("pos_wt", "BRT" if yes and dark else "OFF")
	put("pos_fu", "BRT" if yes and dark else "OFF")


func set_landing(yes: bool) -> void:
	put("ldg_lts", "LANDING" if yes else "OFF")


func set_radar_jam(mode: String) -> void:
	put("ecm", "OFF" if mode == "off" else "OPR")
	if mode != "off": put("ecm_x", "3" if mode == "manual" else "1")


func jammer() -> bool:
	return true


func unsteady() -> String:
	return "The flight control computers have no power"


## The engine's fire has no handle here: the fuel master shuts it off.
func fire_handle(_e: int) -> String:
	return "fuel_mst"


func brakes_set() -> bool:
	return is_at("pbrake", "PARKING BRAKE")


func note(id: String) -> String:
	match id:
		"ap_roll", "ap_pitch": return "The flight controls hold height and bank by themselves while you hold the phone level"
		"can_jett": return "CANOPY JETTISON is blocked in this aircraft"
		"laser", "adv", "flir_gain", "hdptl", "hdptr", "hud_brt", "hud_con": return "No pod is fitted"
		"cm_mws", "cm_o1": return "Not fitted"
		"wx": return "The radar has no weather mode"
	return ""


# --- fingers ----------------------------------------------------------------------------------------------
func press(id: String) -> void:
	if id.begins_with("mfd"): return _osb(0 if id.begins_with("mfdl") else 1, int(id.get_slice("_", 1)))
	if id.begins_with("key_") or id.begins_with("icp_"): return _key(id.substr(4))
	match id:
		"mc": reset_master()
		"f_ack": fault = fault + 1 if fault + 1 < maxi(_faults.size(), 1) else 0
		"alt_rel": asks.append("bomb")
		"caut_rst": reset_master()


## The twenty keys round a display.
func _osb(d: int, k: int) -> void:
	if not mfd_on(): return
	match k:
		12: pages[d] = "SMS"
		13: pages[d] = "HSD"
		14: pages[d] = "FCR"
		15: pages.reverse(); scale.reverse()
		19: scale[d] = maxi(scale[d] - 1, 0)
		20 when pages[d] != "SMS": scale[d] = mini(scale[d] + 1, RANGES.size() - 1)
		6 when pages[d] == "SMS": asks.append("pick_gun")
		7 when pages[d] == "SMS": asks.append("pick_bomb")
		8 when pages[d] == "SMS": asks.append("pick_aim9")
		10 when pages[d] == "SMS": ripple = ripple % 3 + 1


func _key(k: String) -> void:
	if not ufc_on(): return
	match k:
		"com1", "com2", "iff", "list": ded = k
		"1": ded = "tcn"
		"2":
			if ded == "alow": low = (low + 1) % LOWS.size()
			ded = "alow"
		"4":
			if ded == "stpt": _next(1)
			ded = "stpt"
		"6": ded = "time"
		"7":
			_mark = air["pos"]
			ded = "mark"
		"rcl", "ent": ded = "cni"
		"aa": asks.append("pick_gun" if String(air["weapon"]) == "aim9" else "pick_aim9")
		"ag": asks.append("pick_gun" if String(air["weapon"]) == "bomb" else "pick_bomb")


func _next(by: int) -> void:
	stpt = posmod(stpt + by, MapLayout.LANDING_ZONES.size() + 1 + (1 if _mark != Vector3.INF else 0))


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_lever_follows()
	_power(dt)
	_engine(dt)
	_avionics(dt)
	_controls(dt)
	_weapons_()
	_lamps()
	_readings(dt)


## The throttle: a finger moves the POWER lever with it, and it follows that.
func _lever_follows() -> void:
	var x: float = sw["thr"]
	if not is_equal_approx(x, _thr_was):
		_cut = x < -0.001
		if not _cut and _thr_was >= -0.001: power_lever = x
	x = -0.2 if _cut else (power_lever if power_lever >= 0.0 else float(air["collective"]))
	if not is_equal_approx(sw["thr"], x): changed.append("thr")
	sw["thr"] = x
	_thr_was = x


func _power(dt: float) -> void:
	var on_batt := at("main_pwr") <= 1
	main_gen = is_at("main_pwr", "MAIN PWR") and engine.rpm > 63.0 and engine.lit
	stby_gen = is_at("main_pwr", "MAIN PWR") and engine.rpm > 58.0 and engine.lit
	# the emergency unit: by itself in the air, or when told to
	var need: bool = not air["on_ground"] and (not main_gen and not stby_gen or not hyd_pump(0) and not hyd_pump(1))
	var test := is_at("t_epu", "EPU/GEN") and engine.rpm > 74.0
	epu = on_batt and epu_fuel > 0.0 and (is_at("epu", "ON") or is_at("epu", "NORM") and need) or test
	if epu and not (engine.lit and engine.rpm > 80.0) and not test: epu_fuel = maxf(0.0, epu_fuel - dt * 100.0 / EPU_SECONDS)
	ac = main_gen or stby_gen or epu
	dc = on_batt and (batt > 0.0 or ac)
	if ac: batt = minf(1.0, batt + dt / 200.0)
	elif on_batt: batt = maxf(0.0, batt - dt / 900.0)
	hyd = [hyd_pump(0) or epu, hyd_pump(1)]
	flcs = dc or engine.rpm > 40.0


func hyd_pump(k: int) -> bool:
	return engine.rpm > 45.0 and bool((air["hyd"] as Array)[k])


func _engine(dt: float) -> void:
	var sel := at("jfs")
	if sel != 1 and _jfs_was == 1:
		if not dc:
			say("JFS: no electrical power, MAIN PWR first")
			put("jfs", "OFF")
		elif jfs_bottles <= 0:
			say("JFS: its air bottles are empty, they fill again while the engine runs")
			put("jfs", "OFF")
		else:
			jfs_bottles -= 2 if sel == 2 else 1
			sounds.append("relay")
	_jfs_was = at("jfs")
	var turning := at("jfs") != 1 and dc
	jfs = move_toward(jfs, 1.0 if turning else 0.0, dt / (3.0 if turning else 5.0))
	if at("jfs") != 1 and engine.rpm > 55.0:
		put("jfs", "OFF")                      # it lets go by itself
		_jfs_was = 1
	if engine.rpm > engine.idle - 5.0: jfs_bottles = 2
	var ok: bool = (air["engine_ok"] as Array)[0]
	var fuel: bool = not _cut and is_at("fuel_mst", "MASTER") and ok and float(air["fuel_kg"]) > 0.0
	match engine.step(dt, 27.0 * jfs if jfs > 0.6 else 0.0, fuel, maxf(sw["thr"], 0.0), is_at("eng_cont", "PRI"), 0.0 if air["on_ground"] else float(air["ias"]), float(air["oat"])):
		"light": sounds.append("light")
		"hot": say("HOT START: the fuel came before 20 % rpm. THROTTLE to OFF, let it turn, then IDLE again")
	share[0] = (1.0 if is_at("eng_cont", "PRI") else 0.8) if engine.driving() else 0.0
	running = engine.driving()


func _align_time() -> float:
	return ALIGN["STOR HDG"] if is_at("ins", "STOR HDG") else ALIGN["NORM"]


func _avionics(dt: float) -> void:
	var still: bool = air["on_ground"] and (air["vel"] as Vector3).length() < 1.0
	if at("ins") == 0 or not ac:
		if not ac and at("ins") != 0 and aligned and dc: pass            # its own battery carries it over a gap
		else:
			align = 0.0
			aligned = false
	elif not aligned:
		if at("ins") == 3 and align < ALIGN["STOR HDG"]:
			if not _said.has("ins"): say("INS: it has not aligned. Back to NORM, and stand still")
			_said["ins"] = true
		elif still:
			_said.erase("ins")
			align += dt
			if align >= _align_time(): aligned = true
		elif align > LEVEL: align = LEVEL                              # rolling spoils it: from there again
	radar_t = minf(radar_t + dt, RADAR_WARM) if ac and is_at("fcr", "ON") else 0.0
	rwr_t = minf(rwr_t + dt, RWR_WARM) if ac and held("ta_pwr") else 0.0
	mfd_t = minf(mfd_t + dt, 5.0) if ac and at("av_mfd") == 0 else 0.0
	var h := at("dcs") if held("dcs") else 0
	if h != _hat_was and h > 0 and ufc_on():
		if h <= 2: _next(1 if h == 1 else -1)
		elif h == 3: ded = "cni"
		else:
			var all: Array = TEXT.keys()
			ded = all[(all.find(ded) + 1) % all.size()]
	_hat_was = h
	for d in 2:
		var knob_at := at(["mfdl_brt", "mfdr_brt"][d])
		if knob_at != 1: bright[d] = clampf(bright[d] + (0.8 if knob_at == 0 else -0.8) * dt, 0.15, 1.0)
	if held("hsi_hdg"): bug = 360.0 * knob("hsi_hdg")
	if held("hsi_crsk"): course = 360.0 * knob("hsi_crsk")
	rwr_on = rwr_t >= RWR_WARM
	radar_jam = "off"
	if ac and is_at("ecm", "OPR") and not is_at("rf", "SILENT"): radar_jam = "manual" if is_at("ecm_x", "3") else "auto"


func _controls(dt: float) -> void:
	if is_at("flcs_bit", "BIT") and bit_t < 0.0:
		if not air["on_ground"]:
			say("FLCS BIT: only on the ground")
			put("flcs_bit", "OFF")
		elif not hyd[0] or not hyd[1]:
			say("FLCS BIT: it needs the engine's hydraulic pressure")
			put("flcs_bit", "OFF")
		else: bit_t = 0.0
	if bit_t >= 0.0:
		bit_t += dt
		if bit_t >= BIT_SECONDS:
			bit_t = -1.0
			flcs_ok = true
			put("flcs_bit", "OFF")
	if is_at("flcs_rst", "RESET") and flcs and hyd[0]: flcs_ok = true
	stab_ok = flcs
	boost = 1.0 if hyd[0] and hyd[1] else (0.85 if hyd[0] or hyd[1] else 0.5)
	toe_brakes = false
	if is_at("pbrake", "PARKING BRAKE") and engine.driving() and maxf(sw["thr"], 0.0) > 0.25: put("pbrake", "ANTI-SKID")
	# gear and flaps: the flaps follow the gear handle, there is no lever for them
	var up: bool = air["gear_up"]
	var spare := at("alt_gear") == 1 and up                 # its own air bottle, down only
	_lever("gear", 0 if up else 1, 0 if _gear_seen else 1, "gear", "" if hyd[1] or spare or at("gear") == 0 and air["on_ground"] else "LANDING GEAR: no pressure in hydraulic system B. Pull ALT GEAR, then put the handle DN")
	if up != _gear_seen and flcs and not air["on_ground"]: asks.append("flaps_0" if up else "flaps_2")
	_gear_seen = up
	if _flaps_due and engine.driving() and hyd[1]:
		_flaps_due = false
		if float(air["flap_to"]) < 0.1 and not up: asks.append("flaps_1")
	if is_at("altf", "EXTEND") and float(air["flap_to"]) < 0.9 and not _asked.has("altf"):
		_asked["altf"] = t
		asks.append("flaps_2")
	elif is_at("altf", "NORM"): _asked.erase("altf")
	# canopy
	var open: bool = air["canopy_to"]
	if at("canopy") == 0:
		if open: put("canopy", "OFF")
		elif not air["on_ground"] or at("can_lock") == 1:
			say("CANOPY: unlock its handle first" if air["on_ground"] else "CANOPY: not in flight")
			put("canopy", "OFF")
		elif not dc:
			say("CANOPY: no electrical power")
			put("canopy", "OFF")
		else:
			asks.append("canopy_open")
			put("canopy", "OFF")
	elif at("canopy") == 2 and open and dc: asks.append("canopy_shut")
	elif at("canopy") == 2 and float(air["canopy"]) < 0.02 and not open and _canopy_seen: put("canopy", "OFF")
	if at("can_lock") == 1 and (open or float(air["canopy"]) > 0.05):
		if open and not _canopy_seen: put("can_lock", "UNLOCK")            # opened from the MENU
		elif not _said.has("lock"):
			say("CANOPY HANDLE: close the canopy first")
			_said["lock"] = true
			put("can_lock", "UNLOCK")
	elif not open: _said.erase("lock")
	_canopy_seen = open or float(air["canopy"]) > 0.02
	if at("can_jett") == 1: put("can_jett", "IN")
	# lights
	nav_lights = dc and is_at("ext_mst", "NORM") and (at("anti") > 0 or at("pos_wt") != 1 or at("pos_fu") != 1)
	landing_light = ac and at("ldg_lts") != 1
	# every flare at once
	if is_at("cm_jett", "JETT") and dc and int(air["flares"]) > 0 and fmod(t, 0.4) < dt: asks.append("flare")


func _weapons_() -> void:
	var armed := dc and at("av_sms") == 0 and is_at("master_arm", "ARM")
	var why := "" if armed else "MASTER ARM"
	no_guns = why
	no_bombs = why
	no_missiles = why
	bomb_run = [2 * ripple, 0.12 if ripple > 1 else 0.0]
	_jett_t = _jett_t + 1.0 / 30.0 if held("emer_jett") and dc else 0.0
	if _jett_t > 0.6 and (not air["on_ground"] or is_at("gnd_jett", "ENABLE")):
		_jett_t = -99.0
		asks.append("jettison")


## What the pilot has switched on: asked by the displays and by the glass (GlassHud).
func mfd_on() -> bool:
	return ac and mfd_t >= 3.0


func ufc_on() -> bool:
	return ac and at("av_ufc") == 0


func radar_on() -> bool:
	return radar_t >= RADAR_WARM and not is_at("rf", "SILENT")


func ralt_on() -> bool:
	return ac and is_at("ralt", "ON") and not is_at("rf", "SILENT")


func level() -> bool:
	return ac and align >= LEVEL


## The head-up display's brightness, 0 = dark.
func hud_light() -> float:
	if not ac or at("av_fcc") != 0 or knob("hud_sym") < 0.03: return 0.0
	return (0.45 + 0.55 * knob("hud_sym")) * [1.0, 1.0, 0.6][at("h_brt")]


## Which marks it shows.
func hud_modes() -> Dictionary:
	return {"scales": at("h_vv") != 2, "vv": at("h_vv") == 0, "ladder": at("h_fpm") == 0 and level(), "fpm": at("h_fpm") < 2 and level(), "speed": at("h_spd"),
		"radar_alt": ralt_on() and (at("h_alt") == 0 or at("h_alt") == 2 and float(air["agl"]) < 1500.0), "ralt": ralt_on(), "reticle": at("h_ret") < 2, "drop": knob("hud_dep"),
		"heading": level(), "arm": String(["ARM", "", "SIM"][at("master_arm")]) if at("av_sms") == 0 else "",
		"scales_move": true, "caged": at("drift") == 0, "mode": master_mode(), "fuel": "FUEL" if float(air["fuel_kg"]) * LB < bingo else "", "bearing": to_place(goal())[0],
		"time": _arrive(to_place(goal())[1]) if String(air["weapon"]) != "bomb" else "%02d" % roundi(float(air.get("bomb_time", 0.0))),
		"stpt": "%03d>%02d" % [roundi(float(val.get("_nm10", 0.0)) / 10.0), stpt], "warn": _warned() and at("drift") != 2, "test": at("h_test") < 2, "alow": LOWS[low]}


## The word for it on the glass: landing, or what FIRE sends off.
func master_mode() -> String:
	if not air["gear_up"] and not air["on_ground"]: return "NAV"
	return {"aim9": "SRM", "bomb": "CCIP"}.get(String(air["weapon"]), "EEGS")


func _warned() -> bool:
	return lit.get("W_ENG_FIRE", 0.0) + lit.get("W_ENGINE", 0.0) + lit.get("W_HYD_OIL_PRESS", 0.0) > 0.0 and not air["on_ground"]


## Where the steerpoint is.
func goal() -> Vector3:
	var all: Array = MapLayout.LANDING_ZONES
	if stpt <= 0: return air["base"]
	if stpt > all.size(): return _mark if _mark != Vector3.INF else air["base"]
	return Vector3(all[stpt - 1]["center"].x, 0.0, all[stpt - 1]["center"].y)


func goal_name() -> String:
	var all: Array = MapLayout.LANDING_ZONES
	return "BASE" if stpt <= 0 else ("MARK" if stpt > all.size() else String(all[stpt - 1]["name"]).to_upper())


## The data entry display's lines.
func ded_lines() -> Array[String]:
	if not ufc_on(): return []
	var clock := "%02d:%02d:%02d" % [int(air["hour"]), int(air["minute"]), int(t) % 60]
	var uhf := "%.2f" % (uhf_khz() / 1000.0)
	var to := to_place(goal())
	match ded:
		"com1": return ["      UHF  MAIN", "   %s" % (uhf if at("uhf_mode") > 0 else "RADIO OFF"), "PRE  1   GUARD 243.00"]
		"com2": return ["      VHF  ON", "   124.00", "PRE  4   AM"]
		"iff": return ["IFF  %s   %s" % ["ON" if at("iff_m") > 1 else "STBY", items["iff_m"]["pos"][at("iff_m")]], "M1  M3 %d%d%d%d  M4 %s" % [at("iff_c_0"), at("iff_c_1"), at("iff_c_2"), at("iff_c_3"), ["B", "A", "OUT"][at("iff_rep")]], "MC"]
		"list": return ["BINGO  %d LBS" % bingo, "FUEL   %d LBS" % (roundi(float(air["fuel_kg"]) * LB / 10.0) * 10), "RIPPLE %d BOMBS" % (ripple * 2)]
		"tcn": return ["TCN  T/R      ILS OFF", "CHAN  26 X", "BASE  %03d   %.1f NM" % [roundi(to_place(air["base"])[0]), to_place(air["base"])[1] / 1852.0]]
		"alow": return ["      ALOW", "CARA ALOW  %d FT" % LOWS[low], "PRESS 2 TO CHANGE"]
		"stpt": return ["STPT  %d   %s" % [stpt, goal_name()], "BRG %03d   %.1f NM" % [roundi(to[0]), to[1] / 1852.0], "TOS  %s" % _arrive(to[1])]
		"time": return ["      TIME", "SYSTEM   " + clock, "HACK     %02d:%02d" % [int(t / 60.0), int(t) % 60]]
		"mark": return ["MARK  %d" % (MapLayout.LANDING_ZONES.size() + 1), "THIS PLACE IS KEPT", "PICK IT WITH STPT"]
	return ["UHF  %s   STPT %2d" % [uhf if at("uhf_mode") > 0 else " OFF  ", stpt], "VHF  124.00   %s" % clock, "M 3 %s       T 26X" % ("C" if at("iff_m") > 1 else " ")]


func _arrive(m: float) -> String:
	var v := (air["vel"] as Vector3).length()
	return "--:--" if v < 30.0 else "%02d:%02d" % [int(m / v / 60.0), int(m / v) % 60]


func uhf_khz() -> float:
	return (225.0 + 5.0 * at("uhf_mhz")) * 1000.0 + 25.0 * at("uhf_dec")


## What the fault list shows.
func fault_lines() -> Array[String]:
	if not ac: return []
	if _faults.is_empty(): return ["NO FAULTS"]
	return ["PILOT FAULT  %d/%d" % [mini(fault, _faults.size() - 1) + 1, _faults.size()], _faults[mini(fault, _faults.size() - 1)]]


# --- lamps ------------------------------------------------------------------------------------------------
func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var g: bool = air["on_ground"]
	var lb := float(air["fuel_kg"]) * LB
	var fire: bool = (air["fire"] as Array)[0]
	var hurt: bool = (air["engine_hurt"] as Array)[0]
	var down := float(air["gear"]) > 0.98
	var dim := (0.45 if is_at("mal_ind", "DIM") else 1.0) * (1.0 if dc else 0.0)
	var c := {}
	c["FLCS_FAULT"] = flcs and not flcs_ok
	c["ENGINE_FAULT"] = hurt
	c["AVIONICS_FAULT"] = ac and not g and (at("av_fcc") + at("av_sms") + at("av_mfd") + at("av_ufc") > 0 or not aligned)
	c["SEAT_NOT_ARMED"] = at("seat_arm") == 0
	c["ELEC_SYS"] = not main_gen or not stby_gen
	c["SEC"] = engine.rpm < 20.0 or is_at("eng_cont", "SEC")
	c["EQUIP_HOT"] = ac and not is_at("air_src", "NORM")
	c["NWS_FAIL"] = g and engine.driving() and not hyd[1]
	c["PROBE_HEAT"] = is_at("probe", "TEST") and fmod(t, 0.25) < 0.125
	c["FUEL_OIL_HOT"] = false
	c["RADAR_ALT"] = false
	c["ANTI_SKID"] = is_at("pbrake", "OFF")
	c["CADC"] = false
	c["INLET_ICING"] = false
	c["IFF"] = false
	c["HOOK"] = is_at("hook", "DN")
	c["STORES_CONFIG"] = ac and int(air["bombs_left"]) > 0 and is_at("cat", "CAT I")
	c["OVERHEAT"] = fire or held("t_fire")
	c["NUCLEAR"] = false
	c["OXY_LOW"] = is_at("oxy_sup", "OFF")
	c["LE_FLAPS"] = is_at("lef", "LOCK")
	c["EEC"] = false
	c["CABIN_PRESS"] = float(val.get("cabin", 0.0)) > 27.0
	c["FWD_FUEL_LOW"] = lb < 900.0
	c["AFT_FUEL_LOW"] = lb < 650.0
	c["BUC"] = false
	warn = c
	var all := held("t_lts") and dc
	var for_master := {}
	for k: String in c:
		lit["C_" + k] = dim if c[k] or all else 0.0
		for_master[k] = 1.0 if c[k] else 0.0
	for k: String in ["SPARE", "SPARE_2", "SPARE_3", "SPARE_4", "SPARE_5", "SPARE_6"]: lit["C_" + k] = dim if all else 0.0
	_faults.clear()
	for k: String in c:
		if c[k] and k not in ["SEAT_NOT_ARMED", "HOOK", "ANTI_SKID", "SEC"]: _faults.append(k.replace("_", " "))
	var was := _master
	var mc := master_caution(for_master, dc)
	if mc and not was: sounds.append("caution")
	# warnings, red, on the coaming
	_lamp("W_ENG_FIRE", dc and (fire or held("t_fire") or all))
	_lamp("W_ENGINE", dc and (engine.rpm < 58.0 or engine.ftit > 1000.0 or all))
	_lamp("W_HYD_OIL_PRESS", dc and (engine.oil < 10.0 or not hyd[0] or not hyd[1] or all))
	_lamp("W_FLCS", dc and (not flcs or not hyd[0] and not hyd[1] and not g or all))
	_lamp("W_DBU_ON", dc and (is_at("dbu", "BACKUP") or all))
	var low_slow: bool = not g and float(air["ias"]) < 190.0 and float(air["agl"]) < 10000.0 and float(air["fpm"]) < -250.0 and not down
	_lamp("W_TO_LDG_CONFIG", dc and (low_slow or all))
	_lamp("W_CANOPY", dc and (at("can_lock") == 0 or float(air["canopy"]) > 0.02 or all))
	_lamp("W_OXY_LOW", dc and (is_at("oxy_sup", "OFF") or all))
	_lamp("MASTER_CAUTION", dc and (mc or all))
	_lamp("TF_FAIL", all)
	# electrics
	var e := {"FLCS_PMG": engine.rpm < 40.0, "MAIN_GEN": not main_gen, "STBY_GEN": not stby_gen, "EPU_GEN": is_at("epu", "ON") and not epu, "EPU_PMG": is_at("epu", "ON") and not epu,
		"TO_FLCS": not ac and at("jfs") != 1, "FLCS_RLY": not ac and at("jfs") == 1, "FAIL": batt <= 0.0}
	for k: String in e: _lamp("E_" + k, dc and (e[k] or all))
	_lamp("JFS_RUN", dc and (jfs > 0.6 or all))
	_lamp("EPU_RUN", dc and (epu or all))
	_lamp("EPU_AIR", dc and (epu and engine.rpm > 74.0 or all))
	_lamp("EPU_HYD", dc and (epu and engine.rpm <= 74.0 or all))
	_lamp("F_RUN", dc and (bit_t >= 0.0 or all))
	_lamp("F_FAIL", all)
	for k: String in "ABCD": _lamp("FP_" + k, dc and (is_at("t_flcs", "TEST") or all))
	# gear and nose wheel
	for k: String in ["NOSE", "LEFT", "RIGHT"]: _lamp("G_" + k, dc and (down or all))
	_lamp("GEAR_HANDLE", dc and (float(air["gear"]) > 0.02 and not down or low_slow or all))
	_lamp("NWS", dc and (g and hyd[1] and engine.driving() and not brakes_set() or all))
	_lamp("RDY", dc and (is_at("ar_door", "OPEN") or all))
	_lamp("DISC", all)
	# angle of attack
	var a := aoa()
	var fly := dc and not g
	_lamp("AOA_HI", fly and a > 13.9 or all)
	_lamp("AOA_OK", fly and a > 11.0 and a <= 13.9 or all)
	_lamp("AOA_LO", fly and a <= 11.0 or all)
	# keys that glow
	_lamp("ICP_AA", ufc_on() and String(air["weapon"]) == "aim9" or all)
	_lamp("ICP_AG", ufc_on() and String(air["weapon"]) == "bomb" or all)
	_lamp("L_ADV", all)
	_lamp("L_ID", dc and held("iff_id") or all)
	_lamp("L_FACK", dc and _faults.size() > 0 and ac or all)
	_lamp("IFF_REPLY", ac and at("iff_m") >= 2 and fmod(t, 5.0) < 0.3 or all)
	_lamp("INS_RDY", ac and aligned and at("ins") in [1, 2] and fmod(t, 0.8) < 0.5 or all)
	# threat warning
	var up := rwr_on
	var warned := up and knob("ta_dim") > 0.02
	var bang := false
	var heard := false
	for r: Dictionary in air["radars"]:
		if int(r["level"]) == RadarDefence.Level.LOCK: bang = true
		if int(r["level"]) != RadarDefence.Level.SEARCH: heard = true
	var probe := up and held("tw_test")
	_lamp("LAUNCH", warned and (bang and fmod(t, 0.4) < 0.25 or probe) or all)
	for k: String in ["tw_hand", "tw_mode", "tw_sep", "tw_ship", "ta_search", "ta_alt"]: _lamp("L_" + k, warned and (held(k) or probe) or all)
	_lamp("L_tw_test", probe or all)
	_lamp("L_ta_act", warned and (heard or probe) or all)
	_lamp("L_ta_pwr", ac and held("ta_pwr") or all)
	# chaff, flares, jammer
	var cm := dc and at("cm_mode") > 0
	var some: bool = is_at("cm_ch", "ON") and int(air["chaff"]) > 0 or is_at("cm_fl", "ON") and int(air["flares"]) > 0
	_lamp("CM_GO", cm and some or all)
	_lamp("CM_NO_GO", cm and not some or all)
	_lamp("CM_DISPENSE_RDY", cm and is_at("cm_mode", "SEMI") and heard and up or all)
	_lamp("ECM_ON", ac and radar_jam != "off" and heard and up or all)
	for k in range(1, 5): _lamp("L_ecm_%d" % k, ac and at("ecm") < 2 and (held("ecm_%d" % k) or radar_jam != "off") or all)
	for k: String in lit:
		if lit[k] > 0.0: lit[k] = dim if dc else 0.0


func aoa() -> float:
	return clampf(1.5 + 1.1 * float(air["alpha"]), -10.0, 39.0) if float(air["ias"]) > 60.0 else 0.0


# --- readings ---------------------------------------------------------------------------------------------
func _readings(dt: float) -> void:
	var v := val
	var lb := float(air["fuel_kg"]) * LB
	v["displays"] = 1.0 if dc else 0.0
	v["rpm"] = engine.rpm if dc or engine.rpm > 20.0 else 0.0
	follow("ftit", engine.ftit / 100.0 if dc else 0.0, dt, 0.3)
	follow("oil", engine.oil if ac else 0.0, dt, 0.4)
	follow("noz", engine.nozzle if ac else 0.0, dt, 0.4)
	v["fuel_flow"] = roundf(engine.flow / 100.0) * 100.0 if ac else 0.0
	follow("hyd_a", 3.05 if hyd[0] and ac else 0.0, dt, 0.7)
	follow("hyd_b", 3.05 if hyd[1] and ac else 0.0, dt, 0.7)
	v["epu_f"] = epu_fuel
	var sel := at("fuel_sel")
	var al: float = [2.0, lb * 0.45 / 1000.0, minf(lb / 2.0, 480.0) / 1000.0, minf(maxf(lb - 5400.0, 0.0) / 2.0, 550.0) / 1000.0, 0.0, 0.0][sel]
	follow("fuel_al", al if ac else 0.0, dt, 0.8)
	follow("fuel_fr", (al * 0.55 / 0.45 if sel == 1 else al) if ac else 0.0, dt, 0.8)
	v["fuel_tot"] = (6000.0 if sel == 0 else roundf(lb / 100.0) * 100.0) if ac else v.get("fuel_tot", 0.0)
	var ft := float(air["alt"])
	var sealed: bool = float(air["canopy"]) < 0.02 and is_at("air_src", "NORM") and engine.driving()
	follow("cabin", (minf(ft, 8000.0) + maxf(ft - 23000.0, 0.0) * 0.4 if sealed else ft) / 1000.0, dt, 5.0)
	v["oxy_p"] = 0.8 if not is_at("oxy_sup", "OFF") else 0.0
	v["oxy_flow"] = 1.0 if not is_at("oxy_sup", "OFF") and fmod(t, 4.0) < 1.7 else 0.0
	# air data and gyros
	v["ias"] = float(air["ias"])
	v["mach100"] = roundf((air["vel"] as Vector3).length() / 3.38)
	v["alt"] = maxf(ft + (knob("baro_set") - QNH) * 1000.0, 0.0)
	v["baro"] = roundf(2992.0 + (knob("baro_set") - QNH) * 100.0)
	follow("aoa_tape", clampf((aoa() + 10.0) / 5.0, 0.0, 9.99) if ac else 0.0, dt, 0.25)
	follow("vvi_tape", clampf(float(air["fpm"]) / 1000.0 + 5.0, 0.0, 9.99) if ac else 5.0, dt, 0.4)
	var up := level()
	v["att_flag"] = 0.0 if up else 1.0
	v["hsi_flag"] = 0.0 if up else 1.0
	var settle := clampf(align / LEVEL, 0.0, 1.0) if ac else 0.0
	follow("pitch", lerpf(-14.0, float(air["pitch"]), settle), dt, 0.05 if up else 1.0)
	follow("roll", lerpf(22.0, float(air["bank"]), settle), dt, 0.05 if up else 1.0)
	if dc or not v.has("sai_pitch"): _sai = minf(_sai + dt / 4.0, 1.0)
	else: _sai = maxf(_sai - dt / 200.0, 0.0)
	v["sai_flag"] = 0.0 if dc else 1.0
	v["sai_pitch"] = float(air["pitch"]) * _sai - 25.0 * (1.0 - _sai)
	v["sai_roll"] = float(air["bank"]) * _sai + 30.0 * (1.0 - _sai)
	v["mag_hdg"] = float(air["hdg"])
	if up: v["hsi_card"] = float(air["hdg"])
	var card: float = v.get("hsi_card", 0.0)
	var home := to_place(air["base"])
	var to := to_place(goal())
	var tcn := is_at("inst_mode", "TCN")
	var led: Array = home if tcn else to
	v["_nm10"] = roundf(float(to[1]) / 185.2)
	v["dme"] = minf(roundf(float(led[1]) / 185.2), 999.0) if ac else 0.0
	_swing("hsi_brg", float(led[0]) - card if ac else 90.0, dt)
	_swing("hsi_bug", bug - card, dt)
	_swing("hsi_crs", course - card, dt)
	v["course"] = fposmod(roundf(course), 360.0)
	follow("steer", steer(float(to[0])) if up else 0.0, dt, 0.3)
	v["uhf_khz"] = uhf_khz()
	v["ch_n"] = float(air["chaff"]) if dc and at("cm_mode") > 0 else -1.0
	v["fl_n"] = float(air["flares"]) if dc and at("cm_mode") > 0 else -1.0
	v["clk_m"] = float(air["minute"])
	v["clk_h"] = fmod(float(air["hour"]), 12.0) + float(air["minute"]) / 60.0

var _sai := 0.0


## A needle that turns the short way round.
func _swing(id: String, to: float, dt: float) -> void:
	var x: float = val.get(id, 0.0)
	val[id] = fposmod(x + wrapf(to - x, -180.0, 180.0) * (1.0 - exp(-dt / 0.15)), 360.0)


# --- light and sound ---------------------------------------------------------------------------------------
func circuits() -> Array:
	if not dc: return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	return [0.0, knob("lt_inst"), knob("lt_cons"), 0.0, 0.0, 0.0, 0.0]


func flood() -> Vector3:
	return Vector3(1.0, 0.95, 0.85) * maxf(knob("fl_inst"), knob("fl_cons")) * (0.35 if dc else 0.0)


func hum() -> Dictionary:
	return {"apu": jfs}
