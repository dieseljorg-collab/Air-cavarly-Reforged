class_name F104Systems
extends PitSystems
## The F-104G's cockpit: one J79. It stands on ground power; the START switch lets air from a cart turn the engine and
## makes the sparks, and at 10 % rpm the pilot brings the throttle to IDLE. The generators come on by hand, with RESET.
## Order and numbers follow the flight manuals of the F-104G and CF-104 (starting engine, before taxiing, before
## take-off); long waits are shortened.

const QNH := 0.5                          # the altimeter knob's middle: 1013
const ALIGN := 20.0                       # seconds, for minutes in the real one
const GYRO := 5.0                         # until the gyros stand level
const WARM := 8.0                         # the radar
const CRANK := 24.0                       # % rpm the cart's air turns the engine to
const TURNS := 30.0                       # seconds the starter and its sparks last
const RANGES := [10, 20, 40, 80]          # nautical miles
const INSIDE := 5825.0                    # pounds of fuel in the fuselage, the rest hangs at the wing tips
const HOT_INLET := 121.0                  # C: slow down
const SHAKES := 11.5                      # degrees of angle of attack at which the stick shakes
const ARMS := {"gun": "GUN", "aim9": "MISSILE"}

var engine := PitTurbofan.new()
var batt := false                         # the battery holds what was once alive
var ext := false
var ac := false
var main_gen := [false, false]
var was_reset := [false, false]
var rat_on := false
var hyd := [false, false]                 # 1: flight controls; 2: those, and gear, brakes, speed brakes
var crank := 0.0                          # seconds the starter still turns
var align := 0.0
var aligned := false
var gyro := 0.0
var radar_t := 0.0
var damped := [false, false, false]       # pitch, roll, yaw
var trimmed := false
var shaking := false
var hills := 0.0                          # where the radar at TA wants the nose: -1 down .. 1 up
var inlet := 15.0
var warn := {}
var _cut := true
var _thr_was := -0.2
var _gear_seen := false
var _flaps_seen := 0
var _brake_seen := false
var _canopy_seen := false
var _canopy_was := 0
var _start_was := [1, 1]
var _pulls := {}
var _weapon_seen := ""
var _sel_was := 1
var _pylons_was := 0
var _jett_t := 0.0
var _horn_off := false
var _said := {}
var _chute_at := 0
var _chute_was := 0
var _chute_back := 0.0


func _init() -> void:
	share = [0.0]
	air.merge({"flap": 0.0, "flap_to": 0.0, "gear": 1.0, "gear_up": false, "g": 1.0, "air_brake": 0.0, "air_brake_to": 0.0, "canopy": 0.0, "canopy_to": false, "alpha": 0.0, "chute": 0,
		"weapon": "gun", "gun": 725, "bombs_left": 2, "aim9_left": 2, "locked": false, "target_spot": Vector2.INF, "cyclic": Vector2.ZERO})
	engine.light_at = 10.0; engine.idle = 67.0; engine.top = 100.0
	engine.hot_idle = 370.0; engine.hot_mil = 588.0
	engine.oil_idle = 20.0; engine.burn_idle = 1150.0; engine.burn_mil = 8400.0; engine.burn_ab = 1600.0      # its flow gauge ends at 12


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Right sub-panel. EXTERNAL POWER: ON, the cart on the ground gives current", "ext_pwr", 0, ""],
		["Left console, in front. FUEL SHUT-OFF, the red lever: ON", "fuel_so", 0, ""],
		["FUEL SEL. TIP: ON, the tanks at the wing tips feed first", "tip_sel", 0, ""],
		["BOOST: ON, the fuel pumps", "boost", 0, ""],
		["Right console, OXYGEN. SUPPLY: ON", "oxy_sup", 0, ""],
		["Under the main panel, white button: hold, every lamp must light", "lt_test", 1, "did"],
		["Right console. INERTIAL NAVIGATOR: ALIGN. It aligns while you go on", "ins", 2, ""],
		["COMPASS MODE: SLAVED", "cmp_m", 1, ""],
		["Left sub-panel. START 1: hold START. Wait for 10 % rpm", "start1", 0, "turns"],
		["THROTTLE: tap it over the stop to IDLE. Wait until it runs", "thr1", 0, "idle1"],
		["Right sub-panel. GEN 1: hold RESET, it springs back to ON", "gen1", 0, "gen1"],
		["GEN 2: hold RESET, it springs back to ON", "gen2", 0, "gen2"],
		["EXTERNAL POWER: OFF, the cart leaves", "ext_pwr", 1, ""],
		["Left console, its inner edge. Dampers. PITCH: ON", "damp_p", 0, ""],
		["ROLL: ON", "damp_r", 0, ""],
		["YAW: ON", "damp_y", 0, ""],
		["APC: ON, the automatic pitch control: it guards against pitching up", "apc", 0, ""],
		["Left console, UHF. Knob: BOTH", "uhf_mode", 2, ""],
		["Right console, TACAN: T/R", "tcn_m", 2, ""],
		["IFF MASTER: NORM", "iff_m", 3, ""],
		["Left console, RADAR CONTROL. MODE: AA. The radar warms up", "rad_mode", 2, ""],
		["Left sub-panel. ANTI-SKID: ON", "antiskid", 0, ""],
		["PITOT HEAT: ON", "pitot", 0, ""],
		["Box on the left sill. ANTI/COL LT: ON", "anti", 0, ""],
		["RADIO ALTIMETER, its little knob: turn up, the needle wakes", "ralt_set", 0.2, "ralt"],
		["Armament panel, right edge. OPTICAL SIGHT, lowest switch: ON", "sgt_pwr", 0, ""],
		["Above it. SIGHT MODE: NORM, the ring lights in the glass", "sgt_mode", 0, ""],
		["Left sub-panel. TAKE-OFF TRIM: hold, three lamps light", "to_trim", 1, "trim"],
		["LIGHTS: TAXI", "ldg_lts", 2, ""],
		["Lever beside the throttle. FLAPS: TAKE OFF", "flaps", 1, ""],
		["Wait until INERTIAL NAV OUT stops blinking on the warning panel", "ins", 2, "aligned"],
		["INERTIAL NAVIGATOR: NAV", "ins", 3, ""],
		["Yellow CANOPY lever on the right wall: pull it back", "canopy", 1, "shut"],
		["MASTER CAUTION, between the panels: press, it goes out", "mc", 1, "mc"],
		["Lever on the seat's right side: ARMED", "seat_arm", 1, ""],
		["Armament panel. BOMBS: NOSE & TAIL, their fuzes live", "bomb_arm", 0, ""],
		["Armament panel, under the red guard. ARMT & CAM: up", "arm", 0, ""],
		["Under the left sub-panel. PARKING BRAKE handle: push it in", "pbrake", 0, ""]]


func ready_words() -> String:
	return "READY. POWER forward to roll, lift the nose at the speed shown."


func step_done(key: String) -> bool:
	match key:
		"turns": return engine.rpm >= engine.light_at
		"idle1": return engine.lit and engine.rpm > engine.idle - 3.0
		"gen1": return main_gen[0]
		"gen2": return main_gen[1]
		"ralt": return knob("ralt_set") > 0.03
		"trim": return trimmed
		"mc": return not _master
		"aligned": return aligned
		"shut": return float(air["canopy"]) < 0.02 and not air["canopy_to"]
	return false


func step_note(key: String) -> String:
	match key:
		"turns", "idle1": return "   %d %%" % roundi(engine.rpm) if engine.rpm > 1.0 else ""
		"aligned": return "   %d s" % ceili(ALIGN - align) if align > 0.0 and not aligned else ""
	return ""


func cold() -> void:
	super()
	dc = false; batt = false; ext = false; ac = false; main_gen = [false, false]; was_reset = [false, false]; rat_on = false; hyd = [false, false]
	crank = 0.0; align = 0.0; aligned = false; gyro = 0.0; radar_t = 0.0; damped = [false, false, false]; trimmed = false; shaking = false; hills = 0.0
	_cut = true; _thr_was = -0.2; _start_was = [1, 1]; _pulls.clear(); _jett_t = 0.0; _horn_off = false
	engine.cold(float(air["oat"]))
	inlet = float(air["oat"])
	sw["thr1"] = -0.2
	changed.append("thr1")
	_gear_seen = air["gear_up"]
	put("gear", "UP" if _gear_seen else "DN")
	_flaps_seen = _flaps_now()
	put("flaps", _flaps_seen)
	_brake_seen = float(air["air_brake_to"]) > 0.5
	put("spd_brk", "OUT" if _brake_seen else "IN")
	_canopy_seen = air["canopy_to"]
	put("canopy", "OPEN" if _canopy_seen else "CLOSED")
	_canopy_was = at("canopy")
	_weapon_seen = ""
	_sel_was = at("wpn_sel")
	_pylons_was = _pylons()
	_said.clear(); _asked.clear(); warn.clear()


const FLYING := {"ext_pwr": "OFF", "fuel_so": "ON", "tip_sel": "TIP", "boost": "ON", "oxy_sup": "ON", "ins": "NAV", "cmp_m": "SLAVED", "gen1": "ON", "gen2": "ON", "damp_p": "ON", "damp_r": "ON", "damp_y": "ON", "apc": "ON",
	"uhf_mode": "BOTH", "tcn_m": "T/R", "iff_m": "NORM", "rad_mode": "AA", "antiskid": "ON", "pitot": "ON", "anti": "ON", "sgt_pwr": "ON", "sgt_mode": "NORM", "canopy": "CLOSED", "seat_arm": "ARMED", "arm": "ARMT&CAM", "bomb_arm": "NOSE&TAIL", "seq_sel": "PAIR", "bomb_rel": "AUTO",
	"pbrake": "IN", "rat": "IN", "noz_em": "IN"}


func quick_start(speed: float) -> void:
	for id: String in FLYING: put(id, FLYING[id])
	if knob("ralt_set") < 0.03: put("ralt_set", 0.2)
	if knob("ret_lt") < 0.3: put("ret_lt", 0.8)
	_cut = false
	crank = 0.0
	if (air["engine_ok"] as Array)[0]: engine.set_running(maxf(speed, 0.9))
	was_reset = [true, true]
	align = ALIGN; aligned = true; gyro = GYRO; radar_t = WARM; trimmed = true; damped = [true, true, true]
	_canopy_was = at("canopy")
	if air["on_ground"] and air["canopy_to"]: asks.append("canopy_shut")
	if air["on_ground"] and float(air["flap_to"]) < 0.1 and not air["gear_up"]: asks.append("flaps_1")
	if air["night"]:
		for id: String in ["lt_inst", "lt_eng", "lt_con"]:
			if knob(id) < 0.1: put(id, 0.7)


func quick_stop() -> void:
	_cut = true


func set_lights(yes: bool, dark: bool) -> void:
	put("anti", "ON" if yes else "OFF")
	put("pos_l", "BRT" if yes and dark else "OFF")
	put("form_l", "ON" if yes and dark else "OFF")


func set_landing(yes: bool) -> void:
	put("ldg_lts", "LDG LT" if yes else "OFF")


func unsteady() -> String:
	return "The pitch and roll DAMPERS are off: you fly on the bare stick"


## The drag chute's handle: out to the first stop opens it; turned a quarter and pulled on it lets go and springs back.
func _chute(dt: float) -> void:
	var is_out: int = air["chute"]              # 0 packed, 1 behind us, 2 gone
	if is_out != _chute_was:                    # also from the MENU, or a new one is packed
		if is_out == 0: put("chute", 0.0)
		elif at("chute") == 0: put("chute", 1.0)
		_chute_was = is_out
	elif at("chute") != _chute_at:
		if at("chute") == 2: _chute_back = 0.45
		match [at("chute"), is_out]:
			[1, 0]: asks.append("chute_pull")
			[2, 1]: asks.append("chute_drop")
			[2, 2]: say(note("chute"))
	if at("chute") == 2:
		_chute_back -= dt
		if _chute_back <= 0.0: put("chute", 1.0)
	_chute_at = at("chute")


func brakes_set() -> bool:
	return is_at("pbrake", "OUT")


func note(id: String) -> String:
	match id:
		"ap_on", "ap_pit", "ap_lat": return "The flight controls hold height and bank by themselves while you hold the phone level"
		"can_jett": return "CANOPY JETTISON is blocked in this aircraft"
		"chute": return "DRAG CHUTE: used up, a new one is packed at the base"
		"dcu", "spw_rdy", "spw_lock", "labs", "dcu_t": return "No special weapon is carried"
		"el70_s", "el70_x", "el73_s", "el73_x": return "No jamming pod is carried: only TEST lights the lamps beside the glass"
		"refuel": return "No tanker flies here"
		"scoop": return "The air scoop cools the cockpit"
		"pyl_sel": return "Bombs hang on the pylons, not tanks"
	return ""


# --- fingers ----------------------------------------------------------------------------------------------
func press(id: String) -> void:
	match id:
		"mc": reset_master()
		"gear_horn": _horn_off = true
		"dcu_t", "el70_s", "el70_x", "el73_s", "el73_x":
			if note(id) != "": say(note(id))


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_throttle()
	_starting(dt)
	_turbine(dt)
	_power()
	_avionics(dt)
	_controls()
	_chute(dt)
	_weapons_(dt)
	_lamps()
	_readings(dt)


## A finger on the throttle moves the POWER lever, and the throttle follows that.
func _throttle() -> void:
	var x: float = sw["thr1"]
	if not is_equal_approx(x, _thr_was):
		_cut = x < -0.001
		if not _cut and _thr_was >= -0.001: power_lever = x
	x = -0.2 if _cut else (power_lever if power_lever >= 0.0 else float(air["collective"]))
	if not is_equal_approx(sw["thr1"], x): changed.append("thr1")
	sw["thr1"] = x
	_thr_was = x


## Two START switches: two sets of igniters, either will do. STOP shuts the cart's air off.
func _starting(dt: float) -> void:
	for k in 2:
		var now := at("start%d" % (k + 1))
		if now != _start_was[k]:
			if now == 2: crank = 0.0
			elif now == 0:
				if not ac and not dc: say("START: no current. EXTERNAL POWER on the right sub-panel first")
				elif is_at("fuel_so", "OFF"): say("START: the FUEL SHUT-OFF lever on the left console is OFF")
				elif engine.rpm < 45.0:
					crank = TURNS
					sounds.append("relay")
		_start_was[k] = now
	crank = maxf(crank - dt, 0.0)
	if engine.rpm > 45.0: crank = 0.0


func _turbine(dt: float) -> void:
	var fuel: bool = not _cut and is_at("fuel_so", "ON") and (air["engine_ok"] as Array)[0] and float(air["fuel_kg"]) > 0.0
	if fuel and not engine.lit and crank <= 0.0 and air["on_ground"]:
		fuel = false                                     # it only gets wet
		if engine.rpm > 5.0 and not _said.has("wet"):
			say("No spark: THROTTLE to OFF, hold START again, then IDLE")
			_said["wet"] = true
	elif engine.lit: _said.erase("wet")
	match engine.step(dt, CRANK if crank > 0.0 and air["on_ground"] else 0.0, fuel, maxf(sw["thr1"], 0.0), is_at("noz_em", "IN"), 0.0 if air["on_ground"] else float(air["ias"]), float(air["oat"])):
		"light": sounds.append("light")
		"hot": say("HOT START: the fuel came before 10 % rpm. THROTTLE to OFF, let it turn, then IDLE again")
	running = engine.driving()
	share[0] = 1.0 if running else 0.0


func _power() -> void:
	var was := ac
	var still: bool = air["on_ground"] and (air["vel"] as Vector3).length() < 2.0
	if is_at("ext_pwr", "ON") and not still: put("ext_pwr", "OFF")
	ext = is_at("ext_pwr", "ON") and still
	rat_on = is_at("rat", "OUT") and not air["on_ground"] and float(air["ias"]) > 90.0
	for k in 2:
		var now := at("gen%d" % (k + 1))
		var turns := engine.lit and engine.rpm > 58.0
		if now == 0 and turns: was_reset[k] = true
		elif now == 2 or engine.rpm < 50.0: was_reset[k] = false
		main_gen[k] = was_reset[k] and turns and now != 2
	hyd = [(engine.rpm > 20.0 or rat_on) and air["hyd"][0], engine.rpm > 20.0 and air["hyd"][1]]
	ac = ext or main_gen[0] or main_gen[1] or rat_on
	if ac: batt = true
	elif air["on_ground"] and engine.rpm < 10.0: batt = false
	dc = ac or batt
	if ac and not was: sounds.append("relay")


func _avionics(dt: float) -> void:
	var still: bool = air["on_ground"] and (air["vel"] as Vector3).length() < 1.0
	if at("ins") == 0 or not ac:
		align = 0.0
		aligned = false
	elif not aligned:
		if at("ins") == 3 and align < ALIGN:
			if not _said.has("ins"): say("INERTIAL NAVIGATOR: it has not aligned. Back to ALIGN, and stand still")
			_said["ins"] = true
		elif at("ins") == 2 and still:
			_said.erase("ins")
			align += dt
			if align >= ALIGN: aligned = true
	gyro = minf(gyro + dt, GYRO) if ac else maxf(gyro - dt * 0.1, 0.0)
	radar_t = minf(radar_t + dt, WARM) if ac and not rat_on and at("rad_mode") > 0 else 0.0
	# air that is stopped gets warm
	var mach := (air["vel"] as Vector3).length() / 338.0
	var k := float(air["oat"]) + 273.0 - 0.00198 * float(air["alt"])
	inlet = lerpf(inlet, k * (1.0 + 0.2 * mach * mach) - 273.0, 1.0 - exp(-dt / 2.0))
	if air["on_ground"] and held("to_trim") and ac: trimmed = true


func _flaps_now() -> int:
	return 0 if float(air["flap_to"]) < 0.25 else (1 if float(air["flap_to"]) < 0.75 else 2)


func _controls() -> void:
	for k in 3: damped[k] = is_at(["damp_p", "damp_r", "damp_y"][k], "ON") and ac and (hyd[0] or hyd[1])
	stab_ok = damped[0] or damped[1]
	boost = 1.0 if hyd[0] and hyd[1] else (0.85 if hyd[0] or hyd[1] else 0.5)
	toe_brakes = false
	if brakes_set() and running and sw["thr1"] > 0.25: put("pbrake", "IN")
	# wheels and speed brakes work on the second hydraulic system, the flaps have electric motors
	var up: bool = air["gear_up"]
	var spare := at("gear_em") == 1 and up                   # the wheels fall out by themselves
	_lever("gear", 0 if up else 1, 0 if _gear_seen else 1, "gear", "" if (hyd[1] and dc and cb("cb_gear")) or spare or at("gear") == 0 and air["on_ground"] else "LANDING GEAR: no pressure in hydraulic system 2. Pull MAN LDG GEAR, then put the lever DN")
	_gear_seen = up
	var flap := _flaps_now()
	_lever("flaps", flap, _flaps_seen, "flaps_%d" % at("flaps"), "" if ac and cb("cb_flap") else "FLAPS: no current for their motors")
	_flaps_seen = flap
	var braking := float(air["air_brake_to"]) > 0.5
	_lever("spd_brk", int(braking), int(_brake_seen), "air_brake", "" if hyd[1] and dc else "SPEED BRAKES: no pressure in hydraulic system 2")
	_brake_seen = braking
	_canopy()
	if at("can_jett") == 1:
		say(note("can_jett"))
		put("can_jett", 0.0)
	for id: String in ["dcu", "spw_rdy", "refuel", "ap_on"]:             # a word the first time
		if _pulls.has(id) and _pulls[id] != at(id) and not _said.has(id):
			say(note(id))
			_said[id] = true
		_pulls[id] = at(id)
	# the angle of attack at which a Starfighter's tail loses its air
	shaking = not air["on_ground"] and float(air["ias"]) > 60.0 and float(air["alpha"]) > SHAKES and dc and is_at("apc", "ON") and cb("cb_apc")
	nav_lights = ac and (is_at("anti", "ON") or not is_at("pos_l", "OFF"))
	landing_light = ac and not is_at("ldg_lts", "OFF")
	if float(air["gear"]) > 0.98 or float(air["ias"]) > 260.0: _horn_off = false


## The canopy's lever: a hand shuts it, no current is needed.
func _canopy() -> void:
	var open: bool = air["canopy_to"]
	var now := at("canopy")
	if open != _canopy_seen: put("canopy", "OPEN" if open else "CLOSED")       # from the MENU
	elif now != _canopy_was:
		if now == 0 and not air["on_ground"]:
			say("CANOPY: not in flight")
			put("canopy", "CLOSED")
		elif now == 0 and not open: asks.append("canopy_open")
		elif now == 1 and open: asks.append("canopy_shut")
	_canopy_was = at("canopy")
	_canopy_seen = true if asks.has("canopy_open") else (false if asks.has("canopy_shut") else open)


func canopy_locked() -> bool:
	return is_at("canopy", "CLOSED") and float(air["canopy"]) < 0.02


# --- weapons -------------------------------------------------------------------------------------------------
func _pylons() -> int:
	return at("sta_2") + at("sta_5")


## The switches on the armament panel and the game's own WEAPON button go together, whoever moved first.
func _weapons_(dt: float) -> void:
	var w := String(air["weapon"])
	if w != _weapon_seen:
		match w:
			"gun": put("wpn_sel", "GUN")
			"aim9":
				put("wpn_sel", "MISSILE")
				for id: String in ["sta_3", "sta_4"]: put(id, 1.0)
			"bomb":
				if _pylons() == 0:
					for id: String in ["sta_2", "sta_5"]: put(id, 1.0)
		if w != "bomb":
			for id: String in ["sta_2", "sta_5"]: put(id, 0.0)
		_weapon_seen = w
	elif at("wpn_sel") != _sel_was:
		match at("wpn_sel"):
			0: asks.append("pick_aim9")
			1: asks.append("pick_gun")
			2:
				say("No rockets are carried")
				put("wpn_sel", _sel_was)
	elif _pylons() > 0 and _pylons_was == 0: asks.append("pick_bomb")
	elif _pylons() == 0 and _pylons_was > 0 and w == "bomb": asks.append("pick_gun")
	_sel_was = at("wpn_sel")
	_pylons_was = _pylons()
	var why := ""
	if not ac: why = "WEAPONS: NO CURRENT"
	elif not is_at("arm", "ARMT&CAM"): why = "ARMT & CAM switch"
	no_guns = why if why != "" or cb("cb_gun") else "GUN breaker is out"
	no_bombs = why if why != "" or cb("cb_bomb") else "BOMB REL breaker is out"
	no_missiles = why if why != "" or at("sta_3") + at("sta_4") > 0 else "Push STATION 3 or 4 on the armament panel"
	bomb_run = [1, 0.0] if is_at("seq_sel", "SGL") or is_at("bomb_rel", "MAN") else [2, 0.0]
	bombs_dud = is_at("bomb_arm", "SAFE")
	bombs_from = []
	if _pylons() == 1: bombs_from = [2 if at("sta_2") == 1 else 5]
	_jett_t = _jett_t + dt if held("jett") and dc else 0.0
	if _jett_t > 0.5 and _jett_t < 50.0:
		_jett_t = 99.0
		if air["on_ground"]: say("EXT STORES JETTISON: not on the ground")
		else:
			bombs_from = []
			asks.append("jettison")


## The optical sight's ring, 0 = dark.
func hud_light() -> float:
	if not ac or not is_at("sgt_pwr", "ON") or is_at("sgt_mode", "OFF") and not is_at("boresight", "TEST") or knob("ret_lt") < 0.03: return 0.0
	return 0.45 + 0.55 * knob("ret_lt")


## Sight depression, mils.
func depression() -> float:
	return at("depr_0") * 100.0 + at("depr_1") * 10.0 + at("depr_2")


## What the sight shows (F104Hud paints it).
func hud_modes() -> Dictionary:
	return {"starfighter": true, "ink": Vector3(1.0, 0.16, 0.24), "moves": is_at("sgt_mode", "NORM") and is_at("sgt_cage", "UNCAGE"), "test": is_at("boresight", "TEST"), "drop": depression() * 0.0573,
		"span": float(String(items["span"]["pos"][at("span")])) * 0.3048}


# --- what the radar asks -----------------------------------------------------------------------------------
func level() -> bool:
	return ac and gyro >= GYRO


func radar_on() -> bool:
	return radar_t >= WARM and at("rad_mode") >= 2


func clearance() -> float:
	return float(String(items["rad_clr"]["pos"][at("rad_clr")]))


func range_nm() -> float:
	return float(RANGES[at("rad_rng")])


func goal() -> Vector3:
	var k := at("stpt")
	if k <= 0 or k > MapLayout.LANDING_ZONES.size(): return air["base"]
	var c: Vector2 = MapLayout.LANDING_ZONES[k - 1]["center"]
	return Vector3(c.x, 0.0, c.y)


## In tens of kilohertz: five places.
func uhf_10khz() -> float:
	if is_at("uhf_pre", "PRESET"): return 25100.0 + 372.5 * at("uhf_chan")
	return 10000.0 * at("uhf_m_0") + 1000.0 * at("uhf_m_1") + 100.0 * at("uhf_m_2") + 10.0 * at("uhf_m_3") + at("uhf_m_4")


# --- lamps ------------------------------------------------------------------------------------------------
func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var g: bool = air["on_ground"]
	var lb := float(air["fuel_kg"]) * LB
	var down := float(air["gear"]) > 0.98
	var all := dc and held("lt_test")
	var hurt: bool = (air["engine_hurt"] as Array)[0]
	var c := {"CANOPY_UNSAFE": not canopy_locked(), "ENGINE_OIL_LOW": hurt or engine.oil < 10.0, "AUTO_PITCH_CONTROL_OUT": not is_at("apc", "ON") or not cb("cb_apc"), "NO_1_GEN_OUT": not main_gen[0], "NO_2_GEN_OUT": not main_gen[1],
		"DC_MONITORED_BUS_OUT": not ac, "FIXED_FREQ_OUT": not main_gen[0] and not main_gen[1], "HYD_SYS_OUT": not hyd[0] or not hyd[1], "FUEL_BOOST_PUMP_FAIL": not is_at("boost", "ON"), "FUEL_LOW_LEVEL": lb < 1200.0 or is_at("fuel_t", "TEST"),
		"INST_ON_EMER_PWR": rat_on, "INERTIAL_NAV_OUT": not aligned or at("ins") != 3, "STAB_DAMPER_OUT": damped.has(false), "ANTI_SKID_OUT": is_at("antiskid", "OFF")}
	warn = c
	var for_master := {"fire": 1.0 if (air["fire"] as Array)[0] else 0.0}
	for k: String in c:
		_lamp("W_" + k, dc and c[k] or all)
		for_master[k] = 1.0 if c[k] else 0.0
	if aligned and at("ins") == 2 or align > 0.0 and not aligned: lit["W_INERTIAL_NAV_OUT"] = 1.0 if aligned or fmod(t, 1.0) < 0.5 or all else 0.0
	var was := _master
	var mc := master_caution(for_master, dc)
	if mc and not was: sounds.append("caution")
	_lamp("MASTER_CAUTION", mc or all)
	_lamp("FIRE", dc and (air["fire"] as Array)[0] or all)
	_lamp("CANOPY", dc and not canopy_locked() or all)
	_lamp("OIL_LEVEL", dc and (held("oil_t") or hurt) or all)
	_lamp("INLET_TEMP", dc and inlet > HOT_INLET - 15.0 or all)
	_lamp("SLOW", dc and inlet > HOT_INLET and fmod(t, 0.6) < 0.35 or all)
	_lamp("FLAP_ASYM", all)
	# wheels
	var low_slow: bool = not g and float(air["ias"]) < 220.0 and float(air["agl"]) < 5000.0 and not down and sw["thr1"] < 0.6
	for id: String in ["g_l", "g_n", "g_r"]: _lamp(id, dc and down or all)
	_lamp("GEAR_HANDLE", dc and (float(air["gear"]) > 0.02 and not down or low_slow and (_horn_off or fmod(t, 0.6) < 0.35)) or all)
	for id: String in ["TRIM_STA", "TRIM_AIL", "TRIM_RUD"]: _lamp(id, ac and g and trimmed and held("to_trim") or all)
	# armament: a lamp burns in the button of a station that is chosen and still has something
	var on: Dictionary = air.get("stations", {})
	for k in range(1, 7):
		var full: bool = k in [1, 6] or on.get({2: "F104_Bomb_2", 3: "F104_Missile_4", 4: "F104_Missile_3", 5: "F104_Bomb_1"}[k], true)
		_lamp("STA_%d" % k, ac and at("sta_%d" % k) == 1 and full or all)
	var seeks: bool = ac and String(air["weapon"]) == "aim9" and is_at("wpn_sel", "MISSILE")
	var sees: bool = seeks and air["target_spot"] != Vector2.INF
	_lamp("LOCK_L", seeks and bool(air["locked"]) or all)
	_lamp("LOCK_R", seeks and bool(air["locked"]) or all)
	_lamp("RANGE_L", sees or all)
	_lamp("RANGE_R", sees or all)
	_lamp("RALT_LOW", ac and knob("ralt_set") > 0.03 and float(air["agl"]) < ralt_mark() and not g or all)
	_lamp("HOOK", dc and at("hook") == 1 or all)
	_lamp("DCU_W", ac and held("dcu_t") or all)
	_lamp("EL70", ac and held("el70_t") or all)
	_lamp("EL73", ac and held("el73_t") or all)
	_lamp("ELFAIL", ac and held("el70_t") and held("el73_t") or all)
	if is_at("lt_warn", "DIM"):
		for k: String in lit: lit[k] = float(lit[k]) * 0.4


## Feet at which the radio altimeter's LOW lamp lights.
func ralt_mark() -> float:
	return knob("ralt_set") * 1000.0


# --- readings ---------------------------------------------------------------------------------------------
func _readings(dt: float) -> void:
	var v := val
	var lb := float(air["fuel_kg"]) * LB
	v["displays"] = 1.0 if ac else 0.0
	v["stick"] = (air["cyclic"] as Vector2) + (Vector2(0.0, 0.10 * signf(sin(t * 75.0))) if shaking else Vector2.ZERO)
	v["rpm1"] = engine.rpm                               # these two make their own current
	follow("egt1", engine.ftit / 100.0, dt, 0.3)
	follow("oil1", engine.oil if dc else 0.0, dt, 0.4)
	follow("ff1", engine.flow / 1000.0 if ac else 0.0, dt, 0.3)
	follow("noz1", (1.0 if is_at("noz_em", "OUT") and cb("cb_nozz") else engine.nozzle / 10.0) * (0.8 if engine.lit else 1.0) if ac else 0.0, dt, 0.4)
	follow("inlet", clampf(inlet, -50.0, 150.0) if ac else -50.0, dt, 0.6)
	for k in 2: follow("hyd%d" % (k + 1), 3.0 if hyd[k] and ac else 0.0, dt, 0.6)
	var test := is_at("fuel_t", "TEST")
	follow("fuel", minf(lb, INSIDE) / 1000.0 if ac and not test else 0.0, dt, 0.8)
	follow("fuel_x", maxf(lb - INSIDE, 0.0) / 200.0 if ac and is_at("ext_q", "TIP") and not test else 0.0, dt, 0.8)
	# air data
	var ft := float(air["alt"])
	var ias := float(air["ias"])
	v["ias"] = ias
	v["ias_bug"] = 80.0 + 400.0 * knob("ias_set")
	v["mach100"] = roundf((air["vel"] as Vector3).length() / 3.38)
	var own := is_at("alt_rst", "STBY") or not ac
	v["mb"] = roundf(1013.0 + (knob("baro_set") - QNH) * 100.0)
	v["alt"] = maxf(ft + (float(v["mb"]) - 1013.0) * 27.0 + (40.0 + ias * 0.3 if own else 0.0), 0.0)
	v["alt_flag"] = 1.0 if own else 0.0
	follow("vvi", clampf(float(air["fpm"]) / 1000.0, -6.0, 6.0), dt, 0.4)
	follow("aoa", clampf(float(air["alpha"]) / SHAKES * 3.6, 0.0, 5.0) if ac and ias > 60.0 else 0.0, dt, 0.25)
	v["gmeter"] = clampf(float(air["g"]), -4.0, 10.0)
	follow("trim_i", 0.0 if trimmed or not air["on_ground"] else -0.6, dt, 0.5)
	var wakes: bool = ac and knob("ralt_set") > 0.03
	var near: bool = wakes and float(air["agl"]) < 5000.0
	follow("radalt", float(air["agl"]) if near else (5000.0 if wakes else 0.0), dt, 0.2)
	v["ralt_flag"] = 0.0 if near else 1.0
	# flap drums: U, T, L or stripes while they move
	var moving := absf(float(air["flap"]) - float(air["flap_to"])) > 0.02
	for id: String in ["flap_le", "flap_te"]: v[id] = 3.0 if moving or not dc else float(_flaps_now())
	v["rounds"] = float(air["gun"])
	var sealed: bool = float(air["canopy"]) < 0.02 and is_at("press", "NORM") and is_at("scoop", "IN") and running
	follow("cabin", (minf(ft, 5000.0) + maxf(ft - 18000.0, 0.0) * 0.45 if sealed else ft) / 1000.0, dt, 5.0)
	v["oxy_p"] = 0.8 if is_at("oxy_sup", "ON") else 0.0
	v["oxy_flow"] = 1.0 if is_at("oxy_sup", "ON") and (fmod(t, 4.0) < 1.7 or not is_at("oxy_emer", "NORM")) else 0.0
	follow("lox", 4.4 if ac else 0.0, dt, 0.8)
	# gyros
	var up := level()
	v["att_flag"] = 0.0 if up else 1.0
	var settle := clampf(gyro / GYRO, 0.0, 1.0) if ac else 0.0
	follow("pitch", lerpf(-12.0, float(air["pitch"]) + (knob("adi_trim") - 0.5) * 10.0, settle), dt, 0.05 if up else 1.0)
	follow("roll", lerpf(-24.0, float(air["bank"]), settle), dt, 0.05 if up else 1.0)
	var turns := clampf(float(air["yaw_rate"]) / 1.5, -1.0, 1.0) if dc else 0.0
	follow("turn", turns, dt, 0.3)
	follow("turn2", turns, dt, 0.3)
	follow("slip", float(air["slip"]), dt, 0.3)
	v["mag_hdg"] = float(air["hdg"])
	# the homing indicator: card, the way to the chosen place or to the base's beacon, the track over the ground
	var vel: Vector3 = air["vel"]
	if up: _swing("hsi_card", float(air["hdg"]) + (0.0 if is_at("cmp_m", "SLAVED") else 25.0) + (knob("phi_griv") - 0.5) * 20.0, dt)
	var card: float = v.get("hsi_card", 0.0)
	var beacon := is_at("phi_sel", "TAC")
	var to := to_place(goal())
	var led := to_place(air["base"]) if beacon else to
	var deaf: bool = not ac or (at("tcn_m") == 0 if beacon else not aligned)
	v["phi_flag"] = 1.0 if deaf else 0.0
	_swing("phi_brg", (float(led[0]) if not is_at("phi_hold", "HOLD") or beacon else float(air["hdg"])) - card + (knob("phi_brk") - 0.5) * 20.0 if not deaf else 90.0, dt)
	_swing("phi_trk", (rad_to_deg(atan2(vel.x, -vel.z)) if Vector2(vel.x, vel.z).length() > 15.0 else float(air["hdg"])) - card if up else 0.0, dt)
	v["phi_dist"] = clampf(roundf(float(led[1]) / 1852.0 + (knob("phi_dst") - 0.5) * 20.0), 0.0, 999.0) if not deaf else 0.0
	v["tgt_nm10"] = minf(roundf(float(to[1]) / 185.2), 9999.0) if ac and aligned else 0.0
	v["tgt_brg"] = fposmod(roundf(float(to[0])), 360.0) if ac and aligned else 0.0
	follow("steer", steer(float(led[0])) if up and not deaf else 0.0, dt, 0.3)
	# the glide bar: three degrees down to the base, or over the hills with the radar at TA
	var glide := 0.0
	if radar_on() and is_at("rad_mode", "TA") and not air["on_ground"]: glide = hills
	elif beacon and not deaf and float(led[1]) < 20000.0 and not air["on_ground"]: glide = clampf((3.0 - rad_to_deg(atan2(float(air["agl"]) * 0.3048, maxf(float(led[1]), 50.0)))) / 2.0, -1.0, 1.0)
	follow("gs", glide, dt, 0.3)
	v["ils_flag"] = 1.0 if deaf or not up else 0.0
	follow("gs_i", Vector2(vel.x, vel.z).length() * 1.944 / 100.0 if ac and aligned else 0.0, dt, 0.5)
	# radar, radio, clock
	v["clr"] = clearance()
	follow("tilt_i", (knob("rad_tilt") - 0.5) * 20.0 if radar_t > 0.0 else 0.0, dt, 0.3)
	v["uhf_khz"] = (-2.0 if held("freq_t") else uhf_10khz()) if ac and at("uhf_mode") > 0 else -1.0
	v["clk_m"] = float(air["minute"])
	v["clk_h"] = fmod(float(air["hour"]), 12.0) + float(air["minute"]) / 60.0


## A needle that turns the short way round.
func _swing(id: String, to: float, dt: float) -> void:
	var x: float = val.get(id, 0.0)
	val[id] = fposmod(x + wrapf(to - x, -180.0, 180.0) * (1.0 - exp(-dt / 0.15)), 360.0)


# --- light and sound ---------------------------------------------------------------------------------------
func circuits() -> Array:
	if not ac: return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	return [0.0, knob("lt_inst"), knob("lt_eng"), knob("lt_con"), 0.0, 0.0, 0.0]


## Starfighters had red light in their cockpits.
func lamp_tint() -> Vector3:
	return Vector3(1.0, 0.30, 0.16)


func flood() -> Vector3:
	return (Vector3(1.0, 0.16, 0.08) * knob("lt_flood") * 0.5 + (Vector3(1.0, 0.97, 0.9) * 0.6 if is_at("storm", "ON") else Vector3.ZERO)) * (1.0 if ac else (0.4 if dc else 0.0))


func hum() -> Dictionary:
	return {"apu": 0.5 if ext or crank > 0.0 else 0.0}
