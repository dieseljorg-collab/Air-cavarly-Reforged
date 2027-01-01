class_name TornadoSystems
extends PitSystems
## The Tornado GR.1's front cockpit. A small turbine beside the right engine, the APU, turns the right gearbox: with it
## come one generator and one hydraulic system before any engine runs. The clutch of the cross drive couples the left
## gearbox to it. Then the APU, or the engine that already runs, turns an engine through its gearbox; at 21 % NH its
## throttle comes from HP SHUT to IDLE, at 60 % the drive lets go. The inertial platform is the navigator's business in
## the back seat, who starts it as soon as there is current. Order and numbers follow the crew manual; long waits are
## shortened.

const QNH := 0.5                          # the altimeter knob's middle: 1013 mb
const ALIGN := 22.0                       # seconds, for minutes in the real one
const LEVEL := 6.0                        # seconds until the gyros stand level
const WARM := 8.0                         # the terrain radar
const RWR_WARM := 4.0
const CRANK := 28.0                       # % NH the gearbox turns an engine to
const LETS_GO := 60.0
const GEARED := 30.0                      # % NH from which an engine drives its gearbox
const CSAS := ["air", "roll", "pitch", "yaw", "eng", "spoil", "link", "rud"]
const RAPID := ["bat", "pump_f", "pump_r", "pitot", "ws_heat", "apu_bleed", "ign", "t1", "flt_inst"]
const HOLDS := ["aprch", "track", "hdg", "mach", "alt", "rh"]
const TH := {"6": 1, "8": 2, "9": 3, "13": 4, "23": 5, "57": 6}   # the threat lamps, by the marks on the warner's scope; the rest are fighters
const SCALES := [5.0, 12.0, 30.0]         # km from the middle of the map to its rim
const LOW := 1300.0                       # kg

var engines := [PitTurbofan.new(), PitTurbofan.new()]
var ess := false                          # battery current at least
var ac := false                           # a generator is on line
var main_gen := [false, false]
var hyd := [false, false]
var geared := [false, false]              # the accessory gearboxes turn
var eps := false                          # the emergency pump runs
var apu := 0.0                            # its speed, 0..1
var apu_on := false
var crank := -1                           # the engine being turned, -1 = none
var align := 0.0
var aligned := false
var tf_t := 0.0
var rwr_t := 0.0
var csas := {}                            # which channels are engaged
var stpt := 0
var bug := 0.0
var course := 0.0
var warn := {}
var _cut := [true, true]
var _thr_was := [-0.2, -0.2]
var _sweep_was := 1.0
var _gang_was := 1
var _gear_seen := false
var _flaps_seen := 0
var _brake_seen := false
var _canopy_seen := false
var _canopy_was := 0
var _said := {}


func _init() -> void:
	share = [0.0, 0.0]
	bomb_run = [2, 0.0]
	air.merge({"flap": 0.0, "flap_to": 0.0, "gear": 1.0, "gear_up": false, "g": 1.0, "air_brake": 0.0, "air_brake_to": 0.0, "canopy": 0.0, "canopy_to": false, "sweep": 0.0,
		"alpha": 0.0, "weapon": "gun", "gun": 360, "bombs_left": 4, "bomb_time": 0.0, "locked": false, "target_spot": Vector2.INF, "cyclic": Vector2.ZERO})
	for e: PitTurbofan in engines:                # the RB199
		e.light_at = 21.0; e.idle = 66.0; e.top = 96.0
		e.hot_idle = 480.0; e.hot_mil = 860.0
		e.oil_idle = 40.0; e.burn_idle = 1100.0; e.burn_mil = 7200.0; e.burn_ab = 29000.0


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Pedestal, RAPID TAKE-OFF panel. The bar under it: press DOWN, it puts all nine switches on", "gang", 0, "rapid"],
		["Right wall panel. LEFT HYDRAULICS: AUTO", "hydsw1", 1, ""],
		["RIGHT HYDRAULICS: AUTO", "hydsw2", 1, ""],
		["EPS, the emergency pump in the striped frame: AUTO", "eps", 1, ""],
		["Right console, ENG CONTROL. IGNITION: NORM", "ign_c", 1, ""],
		["Left GENERATOR: ON", "gen1", 0, ""],
		["Right GENERATOR: ON", "gen2", 0, ""],
		["Left console, front panel. X DRIVE CLUTCH: AUTO", "xdrive", 0, ""],
		["APU: START. Wait until RUN stays lit", "apu", 0, "apu"],
		["ENGINE START: R, the APU turns the right engine. Wait for 21 % NH", "eng_start", 2, "rpm2"],
		["RIGHT THROTTLE: tap it from HP SHUT to IDLE. Wait until it runs", "thr2", 0, "idle2"],
		["ENGINE START: L. Wait for 21 % NH", "eng_start", 0, "rpm1"],
		["LEFT THROTTLE: tap it to IDLE", "thr1", 0, "idle1"],
		["APU: OFF, its work is done", "apu", 1, ""],
		["Warning panel, right. TEST: hold 1, every caption must light", "cwp_test", 0, "did"],
		["CSAS panel, left console. ENGAGE: press, the eight amber lights go out", "cs_eng", 1, "csas"],
		["SPILS: ON", "spils", 0, ""],
		["OXYGEN SUPPLY: ON", "oxy", 0, ""],
		["Right console. AIR SYSTEM MASTER: ON", "airsys", 0, ""],
		["Cabin temperature knob: AUTO", "temp", 2, ""],
		["TACAN: T/R", "tcn_m", 2, ""],
		["IFF: NORM", "iff_m", 3, ""],
		["TF RADAR: STBY, it warms up", "tfr", 1, ""],
		["V/UHF radio, left console: T/R", "uhf_mode", 1, ""],
		["Main panel. RADAR ALTIMETER: ON", "ra_pwr", 1, ""],
		["HEAD-UP DISPLAY. MODE: AUTO", "hud_mode", 2, "hud"],
		["Round MAP display. Knob: PP, present position", "map_mode", 3, ""],
		["E-SCOPE, left of the head-up display: ES", "es_mode", 3, ""],
		["Right wall. ANTI COLLISION lights: ON", "acoll", 0, ""],
		["Throttle box. FLAPS: MID for take-off", "flaps", 1, ""],
		["Wait until the navigator has aligned the platform", "hud_mode", 2, "aligned"],
		["CANOPY handle on the right sill: LOWER", "canopy", 1, "shut"],
		["CANOPY handle: LOCKED", "canopy", 0, ""],
		["EJECTION SEAT lever, left of the seat: ARMED", "seat_arm", 1, ""],
		["LIGHTS, over the gear lever: TAXI", "ldg_lts", 2, ""],
		["Left console. BOMB SAFETY LOCK, left cover: UNLOCK", "brsl_l", 0, ""],
		["Right cover: UNLOCK", "brsl_r", 0, ""],
		["Left shield. Master armament switch, MASS: LIVE", "mass", 2, ""],
		["LATE ARM, red guard: LIVE", "late_arm", 0, ""],
		["BRAKE handle, right: NORMAL", "pbrake", 0, ""]]


func ready_words() -> String:
	return "READY. POWER forward to roll, lift the nose at the speed shown."


func step_done(key: String) -> bool:
	match key:
		"rapid": return RAPID.all(func(k: String) -> bool: return at(k) == 0)
		"apu": return apu_ready()
		"rpm1", "rpm2": return _eng(key).rpm >= _eng(key).light_at
		"idle1", "idle2": return _eng(key).lit and _eng(key).rpm > _eng(key).idle - 3.0
		"csas": return csas.size() == CSAS.size()
		"hud": return hud_light() > 0.3
		"aligned": return aligned
		"shut": return float(air["canopy"]) < 0.02 and not air["canopy_to"]
	return false


func step_note(key: String) -> String:
	match key:
		"rpm1", "rpm2", "idle1", "idle2": return "   %d %%" % roundi(_eng(key).rpm) if _eng(key).rpm > 1.0 else ""
		"aligned": return "   %d s" % ceili(ALIGN - align) if align > 0.0 and not aligned else ""
	return ""


## The engine a step's or a control's name ends with.
func _eng(id: String) -> PitTurbofan:
	return engines[int(id.right(1)) - 1]


func cold() -> void:
	super()
	dc = false; ess = false; ac = false; main_gen = [false, false]; hyd = [false, false]; geared = [false, false]; eps = false
	apu = 0.0; apu_on = false; crank = -1
	align = 0.0; aligned = false; tf_t = 0.0; rwr_t = 0.0
	csas = {}; stpt = 0
	_cut = [true, true]; _thr_was = [-0.2, -0.2]; _gang_was = at("gang")
	for k in 2:
		(engines[k] as PitTurbofan).cold(float(air["oat"]))
		sw["thr%d" % (k + 1)] = -0.2
		changed.append("thr%d" % (k + 1))
	_wings()
	_gear_seen = air["gear_up"]
	put("gear", "UP" if _gear_seen else "DN")
	_flaps_seen = roundi(float(air["flap_to"]) * 2.0)
	put("flaps", _flaps_seen)
	_brake_seen = float(air["air_brake_to"]) > 0.5
	put("air_brake", "OUT" if _brake_seen else "IN")
	_canopy_seen = air["canopy_to"]
	put("canopy", "RAISE" if _canopy_seen else "LOCKED")
	_canopy_was = at("canopy")
	bug = float(air["hdg"])
	course = bug
	_said.clear(); _asked.clear(); warn.clear()


const FLYING := {"bat": "ON", "pump_f": "ON", "pump_r": "ON", "pitot": "ON", "ws_heat": "ON", "apu_bleed": "CLOSED", "ign": "ON", "t1": "ON", "flt_inst": "ON", "hydsw1": "AUTO", "hydsw2": "AUTO",
	"eps": "AUTO", "ign_c": "NORM", "gen1": "ON", "gen2": "ON", "xdrive": "AUTO", "apu": "OFF", "spils": "ON", "oxy": "ON", "airsys": "ON", "temp": "AUTO", "tcn_m": "T/R", "iff_m": "NORM", "tfr": "ON",
	"uhf_mode": "T/R", "ra_pwr": "ON", "hud_mode": "AUTO", "map_mode": "PP", "es_mode": "ES", "acoll": "ON", "canopy": "LOCKED", "seat_arm": "ARMED", "brsl_l": "UNLOCK", "brsl_r": "UNLOCK",
	"mass": "LIVE", "late_arm": "LIVE", "pbrake": "NORMAL", "cr_bat": "NORM", "cr_g1": "NORM", "cr_g2": "NORM", "lp1": "OPEN", "lp2": "OPEN", "rev_or": "NORM", "xfeed": "AUTO", "ramp1": "NORM", "ramp2": "NORM",
	"fire_e1": 0, "fire_e2": 0}


func quick_start(speed: float) -> void:
	for id: String in FLYING: put(id, FLYING[id])
	if knob("hud_brt") < 0.3: put("hud_brt", 0.8)
	for k in 2:
		_cut[k] = false
		if (air["engine_ok"] as Array)[k]: (engines[k] as PitTurbofan).set_running(maxf(speed, 0.9))
	apu_on = false; crank = -1
	align = ALIGN; aligned = true
	tf_t = WARM; rwr_t = RWR_WARM
	for k: String in CSAS: csas[k] = true
	_gang_was = at("gang")
	_canopy_was = at("canopy")
	if air["on_ground"] and air["canopy_to"]: asks.append("canopy_shut")
	if air["on_ground"] and float(air["flap_to"]) < 0.1 and not air["gear_up"]: asks.append("flaps_1")
	if air["night"]:
		for id: String in ["lt_panel", "lt_cons", "lt_hud"]:
			if knob(id) < 0.1: put(id, 0.8)
		if knob("lt_fpan") < 0.1: put("lt_fpan", 0.35)
		if knob("map_brt") > 0.3: put("map_brt", 0.15)


func quick_stop() -> void:
	_cut = [true, true]


func set_lights(yes: bool, dark: bool) -> void:
	put("acoll", "ON" if yes else "OFF")
	put("nav", "ON" if yes and dark else "OFF")
	put("form", "ON" if yes and dark else "OFF")


func set_landing(yes: bool) -> void:
	put("ldg_lts", "LAND" if yes else "OFF")


func set_radar_jam(to: String) -> void:
	_jam = to


## The Sky Shadow pod is set from the back seat: the MENU's button speaks to the navigator.
var _jam := "auto"


func jammer() -> bool:
	return true


func unsteady() -> String:
	return "CSAS is off: you fly on the bare stick"


func fire_handle(e: int) -> String:
	return "fire_e%d" % (e + 1)


func brakes_set() -> bool:
	return is_at("pbrake", "PARK")


func note(id: String) -> String:
	if id.begins_with("a_") and id.trim_prefix("a_") in HOLDS: return "The flight controls hold height and bank by themselves while you hold the phone level"
	match id:
		"can_jett", "jack": return "CANOPY JETTISON is blocked in this aircraft"
		"sweep": return "The computer sweeps the wings: forward when slow, right back when fast"
		"mvr": return "Slats and flaps follow the angle of attack in a hard turn by themselves"
		"rev_arm", "rev_or": return "After touchdown with POWER right down the engines blow forward by themselves"
		"hook": return "There is no cable on these runways"
		"dump_f", "dump_r", "dump_m": return "FUEL DUMP is blocked in this aircraft"
		"probe": return "No tanker is about"
		"phc_sel": return "The navigator keeps the map on the aircraft"
	return ""


# --- fingers ----------------------------------------------------------------------------------------------
func press(id: String) -> void:
	if id.begins_with("cs_") and id.trim_prefix("cs_") in CSAS: return _engage(id.trim_prefix("cs_"))
	match id:
		"mc", "mc2": reset_master()
		"st_cancel": crank = -1
		"xd_open": put("xdrive", "OPEN")
		"cs_test": _engage("eng")
		"w_too", "w_ag": if ess: asks.append("pick_bomb")
		"w_gun": if ess: asks.append("pick_gun")
		"msl_l", "msl_r": if ess: asks.append("pick_aim9")
		"w_otf": if ac: stpt = (stpt + 1) % (MapLayout.LANDING_ZONES.size() + 1)
		"fire_e1", "fire_e2":
			if at(id) == 1 and ess: asks.append("bottle")                 # pressing the light closes the engine off and empties a bottle into it
		"emer_jett":
			if not ess: return
			if air["on_ground"]: say("EMERGENCY JETTISON: locked on the ground")
			else: asks.append("jettison")
		"sel_jett": say("SELECTIVE JETTISON needs the navigator. EMERGENCY throws all off")
		"relit1", "relit2":
			var k := int(id.right(1)) - 1
			if ess and not (engines[k] as PitTurbofan).lit and not air["on_ground"]: crank = k


func _engage(what: String) -> void:
	if not ac or not (hyd[0] or hyd[1]):
		say("CSAS: it needs a generator and hydraulic pressure")
	elif what == "eng":
		for k: String in CSAS: csas[k] = true
	else: csas[what] = true


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_gang()
	_levers_follow()
	_starter(dt)
	_turbines(dt)
	_power()
	_avionics(dt)
	_controls()
	_weapons_()
	_lamps()
	_readings(dt)


## The bar sweeps the rapid take-off panel's switches on, and springs up again.
func _gang() -> void:
	var now := at("gang")
	if now == 0 and _gang_was == 1:
		for k: String in RAPID: put(k, 0)
		sounds.append("relay")
	elif now == 0: put("gang", "UP")
	_gang_was = now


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
	if absf(float(sw.get("sweep", 1.0)) - _sweep_was) > 0.02 and not _said.has("sweep"):
		_said["sweep"] = true
		say(note("sweep"))
	_wings()


## The lever for the wings goes with them: full forward 25 degrees, right back 67.
func _wings() -> void:
	var x := 1.0 - clampf(float(air["sweep"]), 0.0, 1.0)
	if not is_equal_approx(float(sw.get("sweep", -1.0)), x): changed.append("sweep")
	sw["sweep"] = x
	_sweep_was = x


func apu_ready() -> bool:
	return apu_on and apu > 0.95


func _starter(dt: float) -> void:
	if is_at("apu", "START"):
		if not apu_on:
			if not ess: _once("apu", "APU: no battery current. The RAPID TAKE-OFF panel comes first")
			elif not air["on_ground"]: _once("apu", "APU: only on the ground")
			else:
				apu_on = true
				sounds.append("relay")
	else:
		apu_on = false
		_said.erase("apu")
	if not ess: apu_on = false
	apu = move_toward(apu, 1.0 if apu_on else 0.0, dt / (6.0 if apu_on else 7.0))
	if at("eng_start") != 1 and crank < 0:
		var k := 0 if at("eng_start") == 0 else 1
		var side: String = ["LEFT", "RIGHT"][k]
		if not geared[k]: _once("crank", "ENGINE START %s: nothing turns that gearbox. APU first%s" % [side, ", and X DRIVE to AUTO" if k == 0 else ""])
		elif not is_at("ign_c", "NORM"): _once("crank", "ENGINE START: IGNITION on the ENG CONTROL panel is off")
		elif (engines[k] as PitTurbofan).rpm < LETS_GO:
			crank = k
			sounds.append("relay")
	elif at("eng_start") == 1: _said.erase("crank")
	if crank >= 0 and ((engines[crank] as PitTurbofan).rpm > LETS_GO or not geared[crank] and air["on_ground"]): crank = -1


## Say it once, until the switch has been back.
func _once(key: String, words: String) -> void:
	if not _said.has(key): say(words)
	_said[key] = true


func _turbines(dt: float) -> void:
	running = false
	var pumps: bool = ess and (is_at("pump_f", "ON") or is_at("pump_r", "ON"))
	for k in 2:
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		var ok: bool = (air["engine_ok"] as Array)[k]
		var fuel: bool = not _cut[k] and is_at("lp" + n, "OPEN") and at("fire_e" + n) == 0 and ok and float(air["fuel_kg"]) > 0.0 and (e.lit or pumps and is_at("ign", "ON"))
		match e.step(dt, CRANK if crank == k else 0.0, fuel, maxf(sw["thr" + n], 0.0), is_at("tbt", "HIGH") or is_at("t1", "ON"), 0.0 if air["on_ground"] else float(air["ias"]), float(air["oat"])):
			"light": sounds.append("light")
			"hot": say("HOT START: the fuel came before 21 % NH. THROTTLE to HP SHUT, let it turn, then IDLE again")
		share[k] = 1.0 if e.driving() else 0.0
		running = running or e.driving()


func _power() -> void:
	var was := ac
	var turns := func(k: int) -> bool: return (engines[k] as PitTurbofan).lit and (engines[k] as PitTurbofan).rpm > GEARED or not air["on_ground"] and float(air["ias"]) > 250.0
	var clutch := is_at("xdrive", "AUTO")
	geared = [turns.call(0), turns.call(1) or apu_ready()]
	if clutch and (geared[0] or geared[1]): geared = [true, true]
	for k in 2: main_gen[k] = is_at("gen%d" % (k + 1), "ON") and is_at("cr_g%d" % (k + 1), "NORM") and geared[k]
	ac = main_gen[0] or main_gen[1]
	ess = ac or is_at("bat", "ON") and is_at("cr_bat", "NORM")
	dc = ess
	eps = ess and (is_at("eps", "ON") or is_at("eps", "AUTO") and not air["on_ground"] and not ac)
	hyd = [geared[0] and not is_at("hydsw1", "OFF") and air["hyd"][0], (geared[1] and not is_at("hydsw2", "OFF") or eps) and air["hyd"][1]]
	if ac and not was: sounds.append("relay")


func _avionics(dt: float) -> void:
	var still: bool = air["on_ground"] and (air["vel"] as Vector3).length() < 1.0
	if not ess:
		align = 0.0
		aligned = false
	elif not aligned and ac:
		if still:
			align += dt
			if align >= ALIGN: aligned = true
		elif align > LEVEL: align = LEVEL                    # rolling spoils it: from there again
	tf_t = minf(tf_t + dt, WARM) if ac and not is_at("tfr", "OFF") else 0.0
	rwr_t = minf(rwr_t + dt, RWR_WARM) if ac else 0.0
	if held("hsi_hdg"): bug = 360.0 * knob("hsi_hdg")
	if held("hsi_crsk"): course = 360.0 * knob("hsi_crsk")
	if stpt > 0 and ac and not air["on_ground"] and float(to_place(goal())[1]) < 700.0: stpt = (stpt + 1) % (MapLayout.LANDING_ZONES.size() + 1)
	rwr_on = rwr_t >= RWR_WARM
	radar_jam = _jam if ac else "off"


func _controls() -> void:
	if not ac or not (hyd[0] or hyd[1]): csas.clear()
	stab_ok = csas.has("roll") or csas.has("pitch")
	boost = 1.0 if hyd[0] and hyd[1] else (0.85 if hyd[0] or hyd[1] else 0.5)
	toe_brakes = is_at("pbrake", "EMERG") and air["on_ground"]
	if brakes_set() and running and maxf(sw["thr1"], sw["thr2"]) > 0.25: put("pbrake", "NORMAL")
	var oil: bool = hyd[0] or hyd[1]
	var up: bool = air["gear_up"]
	var spare := at("emer_gear") == 1 and up                 # nitrogen, down only
	_lever("gear", 0 if up else 1, 0 if _gear_seen else 1, "gear", "" if oil or spare or at("gear") == 0 and air["on_ground"] else "UNDERCARRIAGE: no hydraulic pressure. Pull the striped EMERGENCY handle, then put the lever DOWN")
	_gear_seen = up
	var flap := roundi(float(air["flap_to"]) * 2.0)
	_lever("flaps", flap, _flaps_seen, "flaps_%d" % at("flaps"), "" if oil or is_at("eflap", "EMERG") else "FLAPS: no hydraulic pressure. EMERGENCY FLAP on the left wall moves them")
	_flaps_seen = flap
	var braking := float(air["air_brake_to"]) > 0.5
	_lever("air_brake", int(braking), int(_brake_seen), "air_brake", "" if oil or is_at("ebrk", "EMERG") else "AIR BRAKES: no hydraulic pressure")
	_brake_seen = braking
	_canopy()
	for id: String in ["can_jett", "jack"]:
		if at(id) == 1: put(id, "IN")
	for id: String in ["dump_f", "dump_r", "dump_m"]:
		if at(id) == 0: put(id, "CLOSE")
	nav_lights = ess and (is_at("nav", "ON") or is_at("acoll", "ON"))
	landing_light = ess and not is_at("ldg_lts", "OFF")


## The canopy's crank on the right sill. It has its own accumulator and needs no current.
func _canopy() -> void:
	var open: bool = air["canopy_to"]
	var now := at("canopy")
	if open != _canopy_seen: put("canopy", "RAISE" if open else "LOCKED")       # from the MENU
	elif now != _canopy_was:
		if now == 2 and not air["on_ground"]:
			say("CANOPY: not in flight")
			put("canopy", "LOCKED")
		elif now == 2: asks.append("canopy_open")
		elif now == 1 and open: asks.append("canopy_shut")
		elif now == 0 and (open or float(air["canopy"]) > 0.02):
			say("CANOPY: let it close first, then LOCKED")
			put("canopy", "LOWER")
			if open: asks.append("canopy_shut")
	_canopy_was = at("canopy")
	# what this step asked for is no surprise in the next one
	_canopy_seen = true if asks.has("canopy_open") else (false if asks.has("canopy_shut") else open)


func canopy_locked() -> bool:
	return is_at("canopy", "LOCKED") and float(air["canopy"]) < 0.02


func _weapons_() -> void:
	var why := "" if ac and is_at("mass", "LIVE") else "MASS: LIVE frees the weapons"
	if why == "" and not is_at("late_arm", "LIVE"): why = "LATE ARM"
	if why == "" and float(air["gear"]) > 0.98: why = "GEAR IS DOWN"
	no_guns = why
	no_missiles = why
	no_bombs = why if why != "" else ("BOMB SAFETY LOCK" if at("brsl_l") + at("brsl_r") == 2 else "")


# --- what the displays and the glass ask --------------------------------------------------------------------
func level() -> bool:
	return ess and align >= LEVEL


func tf_on() -> bool:
	return tf_t >= WARM and is_at("tfr", "ON")


## The height the terrain radar keeps, feet.
func clearance() -> float:
	return float(String(items["a_clr"]["pos"][at("a_clr")]))


## The head-up display's brightness, 0 = dark.
func hud_light() -> float:
	if not ac or at("hud_mode") == 0 or knob("hud_brt") < 0.03: return 0.0
	return 0.35 + 0.65 * knob("hud_brt")


func hud_modes() -> Dictionary:
	var to := to_place(goal())
	return {"tornado": true, "test": at("hud_mode") >= 4, "level": level(), "locked": is_at("hud_vv", "LOCKED"), "datum": knob("hud_datum"), "mach": is_at("hud_mach", "MACH"),
		"radio": is_at("hud_radio", "RADIO"), "mag": is_at("hud_true", "MAG"), "sight": is_at("hud_sbs", "ON"), "drop": knob("hud_dep"), "attack": not is_at("hud_mode", "NAV"),
		"fd": held("a_fd") or held("a_tf"), "tf": held("a_tf") and tf_on(), "clear": clearance(), "steer": float(to[0]), "far": float(to[1]), "free": no_bombs == "" and no_guns == "", "span": 20.0 * (at("hud_span") + 1)}


## Where the way leads.
func goal() -> Vector3:
	if stpt <= 0 or stpt > MapLayout.LANDING_ZONES.size(): return air["base"]
	var at_: Vector2 = MapLayout.LANDING_ZONES[stpt - 1]["center"]
	return Vector3(at_.x, 0.0, at_.y)


func map_km() -> float:
	return SCALES[at("map_scale")]


func uhf_khz() -> float:
	if is_at("ccs_grd", "GUARD") or is_at("uhf_chan", "G"): return 243000.0
	if at("uhf_chan") < 17: return 251000.0 + 3725.0 * at("uhf_chan")
	return (220.0 + 10.0 * at("uhf_100") + at("uhf_1")) * 1000.0 + 25.0 * at("uhf_dec")


# --- lamps ------------------------------------------------------------------------------------------------
func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var g: bool = air["on_ground"]
	var fly := not g
	var kg := float(air["fuel_kg"])
	var gear := float(air["gear"])
	var down := gear > 0.98
	var all := dc and (is_at("lt_test", "TEST") or at("cwp_test") != 1)
	var c := {}
	for k in 2:
		var e: PitTurbofan = engines[k]
		var s: String = "LR"[k]
		var hurt: bool = (air["engine_hurt"] as Array)[k]
		c[s + "_FIRE"] = bool((air["fire"] as Array)[k])
		c[s + "_CONTR"] = hurt
		c[s + "_OIL_P"] = e.oil < 8.0
		c[s + "_TBT"] = e.ftit > 930.0
		c[s + "_REV"] = false
		c[s + "_VIB"] = hurt and e.lit
		c[s + "_OIL_T"] = bool((air["fire"] as Array)[k])
		c[s + "_UTIL"] = not hyd[k]
		c[s + "_FUEL_T"] = false
		c[s + "_HYD_T"] = false
		c[s + "_THROT"] = not e.driving()
	c["AC"] = not ac
	c["DC"] = false
	c["GEN"] = not main_gen[0] or not main_gen[1]
	c["TRU"] = false
	c["APU"] = false
	c["OXY"] = is_at("oxy", "OFF") or held("oxy_t")
	c["CABIN"] = float(val.get("cabin", 0.0)) > 25.0
	c["CSAS"] = csas.size() < 5
	c["CSAS_"] = csas.size() < CSAS.size()
	c["PFCS"] = not hyd[0] and not hyd[1]
	c["AUTO_P"] = false; c["AP_MON"] = false; c["AP_TRIM"] = false; c["A_THROT"] = false
	c["TFR"] = false; c["TF_MON"] = false; c["R_ALT"] = false
	c["SPILS"] = not is_at("spils", "ON")
	c["UC"] = gear > 0.02 and not down or fly and not down and float(air["ias"]) < 190.0 and float(air["agl"]) < 800.0 and float(air["fpm"]) < -250.0
	c["FUEL"] = kg < LOW * 0.5
	c["FUEL_"] = kg < LOW
	c["F_PUMP"] = is_at("pump_f", "OFF")
	c["R_PUMP"] = is_at("pump_r", "OFF")
	c["X_FEED"] = is_at("xfeed", "OPEN")
	c["VENT"] = false; c["REHEAT"] = false; c["SLAT"] = false; c["ICE"] = false
	c["RAMP"] = at("ramp1") == 0 or at("ramp2") == 0
	c["A_SKID"] = is_at("pbrake", "EMERG")
	c["CONFIG"] = g and maxf(sw["thr1"], sw["thr2"]) > 0.5 and (float(air["flap_to"]) < 0.1 or not canopy_locked() or float(air["air_brake"]) > 0.05)
	c["ECS"] = not is_at("airsys", "ON") or is_at("temp", "OFF")
	c["PITOT"] = is_at("pitot", "OFF")
	warn = c
	var for_master := {}
	var night_dim := 0.4 if is_at("cwp_dn", "NIGHT") else 1.0
	for k: String in c:
		lit["C_" + k] = night_dim if ess and c[k] or all else 0.0
		for_master[k] = 1.0 if c[k] else 0.0
	var was := _master
	var mc := master_caution(for_master, ess)
	if mc and not was: sounds.append("caution")
	var blink := fmod(t, 0.5) < 0.3
	_lamp("ALARM", mc and blink or all)
	_lamp("ALARM2", mc and blink or all)
	for k in 2: _lamp("FIRE_%d" % (k + 1), dc and bool((air["fire"] as Array)[k]) or all)
	# starting
	_lamp("APU_RUN", apu_on and (apu_ready() or blink) or all)
	_lamp("START", crank >= 0 or all)
	_lamp("XD_SHUT", ess and is_at("xdrive", "AUTO") and geared[0] and geared[1] or all)
	for k in 2: _lamp("GENF_%d" % (k + 1), ess and not main_gen[k] or all)
	_lamp("EPS_ON", eps or all)
	# undercarriage: green down, red on the way
	for k: String in ["NOSE", "LEFT", "RIGHT"]:
		_lamp("G_" + k, ess and down or all)
		_lamp("GR_" + k, ess and gear > 0.02 and not down or all)
	_lamp("NWS", ess and g or all)
	var blowing: bool = g and running and float(air["collective"]) < 0.04 and (air["vel"] as Vector3).length() > 4.0 and _landed
	for k in 2: _lamp("REV_%d" % (k + 1), blowing or all)
	_lamp("LIFT_DUMP", blowing or all)
	for k in 2: _lamp("RHT_%d" % (k + 1), ess and (engines[k] as PitTurbofan).flow > 9000.0 or all)
	_lamp("HOOK", ess and held("hook") or all)
	# heights and ways
	var low: bool = ess and is_at("ra_pwr", "ON") and fly and float(air["agl"]) < knob("ra_set") * 1000.0
	_lamp("LHW", low or all)
	_lamp("LHW2", low and blink or all)
	_lamp("B_RISK", low and gear < 0.5 and float(air["fpm"]) < -1500.0 or all)
	_lamp("AP", all)
	var home := to_place(air["base"])
	var ils: bool = ac and at("hsi_mode") >= 3
	_lamp("AZ", ils and float(home[1]) < 25000.0 or all)
	for k in 3: _lamp("ADI_%d" % k, ils and fly and float(home[1]) < [7000.0, 1400.0, 500.0][k] and float(home[1]) > [6000.0, 900.0, 250.0][k] and blink or all)
	var tf := held("a_tf")
	_lamp("ADI_3", ac and tf and tf_on() or all)
	_lamp("MAN", tf_on() and tf and absf(float(air["bank"])) > 45.0 or all)
	_lamp("A_CPT", all); _lamp("A_ATT", ac and not level() or all)
	_lamp("A_APGO", ac and csas.size() == CSAS.size() or all)
	_lamp("A_FDGO", ac and level() or all)
	_lamp("A_READY", tf_on() or all)
	for k: String in HOLDS + ["fd", "throt", "tf"]: _lamp("A_" + k.to_upper(), ac and held("a_" + k) or all)
	_lamp("TF_HT", tf_t >= WARM and not aligned or all)
	_lamp("TF_TURN", all)
	_lamp("TF_TEST", ac and held("tf_test") or all)
	for k: String in CSAS: _lamp("CS_" + k.to_upper(), ess and not csas.has(k) or all)
	_lamp("CS_TEST", all)
	_lamp("SPILS_F", ess and held("spils_r") or all)
	# weapons
	var w := String(air["weapon"])
	var free := no_guns == ""
	_lamp("W_TOO", ess and w == "bomb" or all)
	_lamp("W_GUN", ess and w == "gun" or all)
	_lamp("W_OTF", ess and held("w_otf") or all)
	_lamp("BOMB_RDY", ess and w == "bomb" and no_bombs == "" and int(air["bombs_left"]) > 0 or all)
	for k: String in ["GUN_L", "GUN_R"]: _lamp(k, ess and free and w == "gun" and int(air["gun"]) > 0 or all)
	_lamp("GUN_SLOW", ess and held("gun_rate") or all)
	for k: String in ["W_RPR", "W_LOW", "W_HIGH"]: _lamp(k, all)
	var winders := int(air.get("aim9_left", 0))
	_lamp("W_MSL", ess and w == "aim9" and no_missiles == "" and winders > 0 or all)
	_lamp("MSL_R", ess and w == "aim9" and winders > 1 or all)          # the starboard one goes first
	_lamp("MSL_L", ess and w == "aim9" and winders > 0 or all)
	_lamp("BRSL_L", ess and at("brsl_l") == 0 or all or ess and is_at("brsl_t", "TEST"))
	_lamp("BRSL_R", ess and at("brsl_r") == 0 or all or ess and is_at("brsl_t", "TEST"))
	# the warner's eight threat lamps
	var heard := {8: RadarDefence.Level.LOCK} if air["missile"] else {}
	for r: Dictionary in air["radars"]:
		var lamp: int = TH.get(String(r.get("tag", "")), 7)
		heard[lamp] = maxi(int(heard.get(lamp, 0)), int(r["level"]))
	for k in range(1, 9):
		_lamp("TH_%d" % k, rwr_on and heard.has(k) and (heard[k] != RadarDefence.Level.LOCK or blink) or ac and held("rw_test") or all)
	# radios, map, fuel panel
	_lamp("TX", ess and at("uhf_mode") > 0 or all)
	_lamp("IFF4", all); _lamp("IFF_R", ess and at("iff_m") >= 2 and rwr_on and not (air["radars"] as Array).is_empty() and blink or all)
	_lamp("TCN_ST", ac and at("tcn_m") > 0 and held("tcn_t") or all)
	_lamp("REC", ess and is_at("vrec", "START") or all)
	_lamp("PHC", ac and held("phc_sel") or all)
	_lamp("HSI_TEST", ess and held("hsi_test") or all)
	_lamp("MAP_STB", ac and at("map_mode") > 0 and not aligned or all)
	_lamp("MAP_NTH", ac and is_at("map_mode", "SL") or all)
	_lamp("MAP_PL1", ac and is_at("map_pl", "PL TEST") or all); _lamp("MAP_PL2", ac and is_at("map_pl", "PL TEST") or all)
	_lamp("MAP_FAIL", all)
	_lamp("FR_RDY", ess and is_at("probe", "OUT") or all); _lamp("FR_FULL", all)
	for k in 2:
		var n := str(k + 1)
		_lamp("RAMP_" + n, ess and at("ramp" + n) == 0 or all); _lamp("RAMPF_" + n, all); _lamp("ROCK_" + n, ess and _cut[k] == false and float(sw["thr" + n]) < 0.02 and g and running or all)
	_lamp("RAMP_T", ac and held("ramp_t") or all)
	_lamp("F_INT", ess and is_at("inter", "OPEN") or all); _lamp("F_XF", ess and is_at("xfeed", "OPEN") or all); _lamp("F_PROBE", ess and is_at("probe", "OUT") or all)
	for k: String in ["F_DUMP_F", "F_DUMP_R", "F_DUMPM", "F_L_U", "F_L_C", "F_R_C", "F_R_U", "ICE_L", "ICE_R"]: _lamp(k, all)
	if is_at("lt_dim", "DIM"):
		for k: String in lit:
			if not k.begins_with("C_"): lit[k] *= 0.45


## Angle of attack in the gauge's units.
func aoa() -> float:
	return clampf(4.0 + float(air["alpha"]), 0.0, 30.0) if float(air["ias"]) > 60.0 else 0.0


# --- readings ---------------------------------------------------------------------------------------------
var _landed := false


func _readings(dt: float) -> void:
	var v := val
	var kg := float(air["fuel_kg"])
	_landed = float(air["ias"]) > 20.0 if air["on_ground"] else true
	v["displays"] = 1.0 if ess else 0.0
	v["stick"] = air["cyclic"]
	for k in 2:
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		v["rpm" + n] = e.rpm * (0.86 if is_at("nl_nh", "NL") else 1.0) if ess else 0.0
		follow("ftit" + n, e.ftit / 100.0 if ess else 0.0, dt, 0.3)
		v["ftitc" + n] = roundf(float(v["ftit" + n]) * 10.0) * 10.0
		follow("noz" + n, e.nozzle if ac else 0.0, dt, 0.4)
		follow("ff" + n, e.flow / LB / 60.0 if ac else 0.0, dt, 0.3)
		follow("hyd" + n, 28.0 if hyd[k] and ess else 0.0, dt, 0.6)
		follow("ft" + n, (float(air["oat"]) + (18.0 if e.lit else 0.0)) / 10.0, dt, 6.0)
	# fuel: front and rear tanks on the dial, everything in the window; the four buttons ask for one group
	var front := minf(kg * 0.5, 2500.0)
	var rear := minf(kg - front, 2500.0)
	var part := kg
	if held("fq_cf"): part = kg * 0.36
	elif held("fq_uf"): part = kg * 0.24
	elif held("fq_wg"): part = kg * 0.40
	elif held("fq_uw"): part = 0.0
	elif held("fq_test"): part = 8888.0
	follow("fuel_f", front / 100.0 if ess else 0.0, dt, 0.8)
	follow("fuel_r", rear / 100.0 if ess else 0.0, dt, 0.8)
	v["fuel_tot"] = roundf(part / 10.0) * 10.0 if ess else 0.0
	# air data
	var ft := float(air["alt"])
	v["ias"] = float(air["ias"])
	v["ias_mark"] = 80.0 + 770.0 * knob("ias_bug")
	v["mach100"] = roundf((air["vel"] as Vector3).length() / 3.38)
	v["alt"] = maxf(ft + (knob("baro_set") - QNH) * 1000.0, 0.0)
	v["alt_stby"] = 0.0 if ac else 1.0
	v["baro"] = roundf(1013.0 + (knob("baro_set") - QNH) * 34.0)
	follow("vsi", clampf(float(air["fpm"]) / 1000.0, -6.0, 6.0), dt, 0.4)
	follow("aoa", aoa() if ess else 0.0, dt, 0.25)
	v["gmeter"] = clampf(float(air["g"]), -4.0, 8.0)
	follow("radalt", (100.0 if held("ra_test") else minf(float(air["agl"]), 5000.0)) if ess and is_at("ra_pwr", "ON") else 0.0, dt, 0.2)
	v["ra_bug"] = knob("ra_set") * 1000.0
	# wings, brakes, trims
	v["flap_i"] = float(air["flap"]) if ess else 0.0
	v["slat_i"] = clampf(float(air["flap"]) * 2.5, 0.0, 1.0) if ess else 0.0
	v["krueger"] = 1.0 if ess and absf(float(air["flap"]) - float(air["flap_to"])) > 0.02 else 0.0
	v["brk_i"] = float(air["air_brake"]) if ess else 0.0
	v["wing_i"] = lerpf(25.0, 67.0, clampf(float(air["sweep"]), 0.0, 1.0))
	v["tr_yaw"] = (knob("yaw_trim") - 0.5) * 2.0 if ess else 0.0
	follow("tr_roll", (float(at("et_roll")) - 1.0) * -0.6 if ess else 0.0, dt, 1.0)
	follow("tr_pitch", (1.0 - float(at("et_pitch"))) * 0.6 if ess else 0.0, dt, 1.0)
	var foot: bool = air["on_ground"] and running and float(air["collective"]) < 0.04 and (air["vel"] as Vector3).length() > 0.5
	follow("brk_l", 12.0 if held("brk_test") and hyd[1] else (9.0 if brakes_set() or toe_brakes else (6.0 if foot else 0.0)), dt, 0.3)
	follow("brk_acc", 15.0 if hyd[1] else 11.0, dt, 2.0)
	# breathing
	var sealed: bool = float(air["canopy"]) < 0.02 and is_at("airsys", "ON") and running
	follow("cabin", (minf(ft, 8000.0) + maxf(ft - 23000.0, 0.0) * 0.4 if sealed else ft) / 1000.0, dt, 5.0)
	v["oxy_flow"] = 1.0 if ess and is_at("oxy", "ON") and fmod(t, 4.0) < 1.7 else 0.0
	follow("oxy_q", (0.0 if held("oxy_t") else 8.6) if ess else 0.0, dt, 0.8)
	# gyros
	var up := level()
	v["att_flag"] = 0.0 if up else 1.0
	v["hsi_flag"] = 0.0 if up else 1.0
	var settle := clampf(align / LEVEL, 0.0, 1.0) if ess else 0.0
	follow("pitch", lerpf(-14.0, float(air["pitch"]) + (knob("adi_set") - 0.5) * 10.0, settle), dt, 0.05 if up else 1.0)
	follow("roll", lerpf(22.0, float(air["bank"]), settle), dt, 0.05 if up else 1.0)
	follow("turn", clampf(float(air["yaw_rate"]) / 3.0, -1.0, 1.0) if ess else 0.0, dt, 0.3)
	v["slip"] = float(air["slip"])
	v["mag_hdg"] = float(air["hdg"])
	if up: v["hsi_card"] = float(air["hdg"])
	# steering
	var card: float = v.get("hsi_card", 0.0)
	var home := to_place(air["base"])
	var to := to_place(goal()) if is_at("hsi_mode", "NAV") else home
	var deaf := not is_at("hsi_mode", "NAV") and at("tcn_m") == 0
	v["dme"] = minf(roundf(float(to[1]) / 1852.0), 9999.0) if ac and not deaf else 0.0
	_swing("hsi_brg", float(to[0]) - card if ac and not deaf else 90.0, dt)
	_swing("hsi_bug", bug - card, dt)
	_swing("hsi_crs", course - card, dt)
	v["course"] = fposmod(roundf(course), 360.0)
	follow("steer", steer(float(to[0])) if up and not deaf else 0.0, dt, 0.3)
	var slope := rad_to_deg(atan2(float(air["agl"]) / KM_FT * 1000.0, maxf(float(home[1]), 1.0)))
	follow("gs", clampf(3.0 - slope, -1.0, 1.0) if ac and at("hsi_mode") >= 3 and float(home[1]) < 20000.0 else 0.0, dt, 0.3)
	# numbers in windows
	v["hud_mrad"] = roundf(260.0 * knob("hud_dep"))
	v["uhf_khz"] = uhf_khz() if ess and at("uhf_mode") > 0 else -1.0
	v["a_kcas"] = roundf(float(air["ias"])) if ac and held("a_throt") else -1.0
	var ttg := roundf(minf(float(air.get("bomb_time", 0.0)), 99.0)) if ess and String(air["weapon"]) == "bomb" and int(air["bombs_left"]) > 0 else -1.0
	v["ttg_l"] = ttg; v["ttg_r"] = ttg
	v["rds_l"] = ceilf(int(air["gun"]) * 0.5) if ess else -1.0
	v["rds_r"] = floorf(int(air["gun"]) * 0.5) if ess else -1.0
	v["tcn"] = at("tcn_0") * 100.0 + at("tcn_1") * 10.0 + at("tcn_2")
	v["clk_m"] = float(air["minute"])
	v["clk_h"] = fmod(float(air["hour"]), 12.0) + float(air["minute"]) / 60.0


## A needle that turns the short way round.
func _swing(id: String, to: float, dt: float) -> void:
	var x: float = val.get(id, 0.0)
	val[id] = fposmod(x + wrapf(to - x, -180.0, 180.0) * (1.0 - exp(-dt / 0.15)), 360.0)


# --- light and sound ---------------------------------------------------------------------------------------
func circuits() -> Array:
	if not ess: return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	return [0.0, maxf(knob("lt_panel"), knob("lt_inst")), knob("lt_panel"), knob("lt_cons"), 0.0, 0.0, 0.0]


func lamp_tint() -> Vector3:
	return Vector3(1.0, 0.92, 0.78)


func flood() -> Vector3:
	var a: float = 1.0 if is_at("antidaz", "BRT") else (0.4 if is_at("antidaz", "DIM") else 0.0)
	return Vector3(1.0, 0.95, 0.85) * maxf(maxf(knob("lt_fpan"), knob("lt_fcon")), maxf(a, knob("lt_wander") * 0.4)) * (0.35 if ess else 0.0)


func hum() -> Dictionary:
	return {"apu": apu}
