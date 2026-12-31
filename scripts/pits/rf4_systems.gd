class_name Rf4Systems
extends PitSystems
## The RF-4C's front cockpit. The Phantom has no starter of its own but a powder cartridge for each engine: the first
## ENGINE MASTER joins the battery, the START switch fires the cartridge, and at 10 % rpm the pilot presses the ignition
## button on the throttle and brings it to IDLE; at 65 % the engine runs by itself. The right engine goes first, so that
## the utility hydraulics can be checked pump by pump. Order and numbers follow the flight manual (T.O. 1F-4C-1, starting
## engines, before taxiing, before take-off); long waits are shortened. It carries cameras instead of weapons.

const QNH := 0.5                          # the altimeter knob's middle: 29.92
const ALIGN := 24.0                       # seconds, for minutes in the real one
const GYRO := 5.0                         # until the standby gyro stands level
const WARM := 10.0                        # the terrain radar
const RWR_WARM := 4.0
const CRANK := 26.0                       # % rpm a cartridge turns an engine to
const BURNS := 22.0                       # seconds it lasts
const SPARKS := 14.0                      # seconds the plugs spark after the button
const CLEAR := [200, 300, 500, 750, 1000, 1500, 2000]
const RANGES := [3, 5, 10, 25]            # nautical miles
const FULL := 100000.0                    # nothing

var engines := [PitTurbofan.new(), PitTurbofan.new()]
var batt := false
var ac := false                           # a generator is on line
var main_gen := [false, false]
var rat_on := false
var hyd := [false, false, false]          # PC-1, PC-2, utility
var cart := [0.0, 0.0]                    # what is left of the cartridge that burns
var spark := [0.0, 0.0]
var align := 0.0
var aligned := false
var gyro := 0.0
var sai := 0.0
var tfr_t := 0.0
var rwr_t := 0.0
var aug := [false, false, false]          # pitch, roll, yaw
var spc := false                          # the altimeter's correction is set
var synced := false
var sync_t := 0.0
var hills := 0.0                          # where terrain following wants the nose: -1 down .. 1 up
var hill_near := false                    # one stands higher than we are
var warn := {}
var bug := 0.0
var course := 0.0
var taken := 0                            # pictures since the start
var _film := -1
var _cut := [true, true]
var _thr_was := [-0.2, -0.2]
var _gear_seen := false
var _flaps_seen := 0
var _brake_seen := false
var _canopy_seen := false
var _canopy_was := 0
var _start_was := 1
var _all_was := false
var _chute_was := 0
var _said := {}


func _init() -> void:
	share = [0.0, 0.0]
	air.merge({"flap": 0.0, "flap_to": 0.0, "gear": 1.0, "gear_up": false, "g": 1.0, "air_brake": 0.0, "air_brake_to": 0.0, "canopy": 0.0, "canopy_to": false,
		"alpha": 0.0, "weapon": "camera", "camera_left": 60, "locked": false, "target_spot": Vector2.INF, "cyclic": Vector2.ZERO})
	for e: PitTurbofan in engines:                # the J79
		e.light_at = 10.0; e.idle = 65.0; e.top = 100.0
		e.hot_idle = 380.0; e.hot_mil = 625.0
		e.oil_idle = 20.0; e.burn_idle = 1200.0; e.burn_mil = 9500.0; e.burn_ab = 2300.0      # its flow gauge ends at 12


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Left console, ENGINE panel. L MASTER: ON", "mst1", 0, ""],
		["R MASTER: ON", "mst2", 0, ""],
		["ENGINE START: hold R, a cartridge turns the right engine. Wait for 10 % rpm", "start", 2, "rpm2"],
		["Behind the throttles, right IGNITION button: press", "ign2", 1, "spark2"],
		["RIGHT THROTTLE: tap it over the stop to IDLE. Wait until it runs", "thr2", 0, "idle2"],
		["Right console, R GEN: ON", "gen2", 0, ""],
		["ENGINE START: hold L. Wait for 10 % rpm", "start", 0, "rpm1"],
		["Left IGNITION button: press", "ign1", 1, "spark1"],
		["LEFT THROTTLE: tap it to IDLE", "thr1", 0, "idle1"],
		["L GEN: ON", "gen1", 0, ""],
		["Main panel, right under the hood. FIRE TEST: hold, four red lamps must light", "fire_t", 1, "did"],
		["Right console, COCKPIT LIGHTS. TEST: hold, every lamp must light", "lt_test", 0, "did"],
		["NAV COMPUTER. INS: ALIGN. It aligns while you go on", "ins", 2, ""],
		["COMPASS. REF SYS: PRIM", "ref", 0, ""],
		["COMPASS knob: SYNC. Wait for the green lamp", "cmp_m", 2, "sync"],
		["COMPASS knob: SLAVED", "cmp_m", 1, ""],
		["COMM: T/R+G", "uhf_mode", 2, ""],
		["TACAN: T/R", "tcn_m", 2, ""],
		["IFF MASTER: NORM", "iff_m", 3, ""],
		["AN/ALR-46. POWER: ON", "rwr_p", 0, ""],
		["PITOT HEAT: ON", "pitot", 0, ""],
		["EXTERIOR LIGHTS. ANTI COL: FLASH", "anti", 0, ""],
		["Left console, OXYGEN SUPPLY: ON", "oxy_sup", 0, ""],
		["CADC / SPC: hold RESET, the altimeter is exact then", "spc", 0, "spc"],
		["STAB AUG PITCH: ENGAGE", "aug_pitch", 0, ""],
		["STAB AUG ROLL: ENGAGE", "aug_roll", 0, ""],
		["STAB AUG YAW: ENGAGE", "aug_yaw", 0, ""],
		["RADAR SET. MODE: TF. The terrain radar warms up", "tfr_mode", 5, ""],
		["CAMERA CONTROL. DOORS: OPEN", "cam_door", 0, ""],
		["CAMERA HEAT: ON", "cam_heat", 0, ""],
		["AN/ALE-40. MODE: MAN", "cm_mode", 2, ""],
		["ECM POD: AUTO", "ecm", 2, ""],
		["Main panel. RADAR ALTIMETER knob, its lower right corner: turn up", "ralt_set", 0.2, "ralt"],
		["STANDBY HORIZON: RUN", "sai_cage", 1, ""],
		["Under the round VIEWFINDER, its switch: ON", "vf_pwr", 0, ""],
		["Camera buttons: press ALL", "cam_9", 1, "cams"],
		["RECON SELECTOR: OPR", "cam_op", 0, ""],
		["Left sub-panel. ANTI-SKID: ON", "antiskid", 0, ""],
		["LIGHTS: TAXI", "ldg_lts", 2, ""],
		["WING FLAPS: 1/2", "flaps", 1, ""],
		["Wait until the ALIGN lamp on the NAV COMPUTER goes out", "ins", 2, "aligned"],
		["INS: NAV", "ins", 3, ""],
		["CANOPY lever on the left wall: CLOSE", "canopy", 1, "shut"],
		["MASTER CAUTION, right under the hood: press, it goes out", "mc", 1, "mc"],
		["EJECTION SEAT lever, left of the seat: ARMED", "seat_arm", 1, ""],
		["EMER BRAKE, the striped handle: push it IN", "pbrake", 0, ""]]


func ready_words() -> String:
	return "READY. POWER forward to roll, lift the nose at the speed shown."


func step_done(key: String) -> bool:
	match key:
		"rpm1", "rpm2": return _eng(key).rpm >= _eng(key).light_at
		"spark1", "spark2": return spark[int(key.right(1)) - 1] > 0.0 or _eng(key).lit
		"idle1", "idle2": return _eng(key).lit and _eng(key).rpm > _eng(key).idle - 3.0
		"spc": return spc
		"mc": return not _master
		"sync": return synced
		"ralt": return knob("ralt_set") > 0.03
		"cams": return cameras_on() > 0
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
	dc = false; batt = false; ac = false; main_gen = [false, false]; rat_on = false; hyd = [false, false, false]
	cart = [0.0, 0.0]; spark = [0.0, 0.0]
	align = 0.0; aligned = false; gyro = 0.0; sai = 0.0; tfr_t = 0.0; rwr_t = 0.0
	aug = [false, false, false]; spc = false; synced = false; sync_t = 0.0; hills = 0.0; hill_near = false
	taken = 0; _film = -1
	_cut = [true, true]; _thr_was = [-0.2, -0.2]; _start_was = 1; _all_was = false; _chute_was = 0
	for k in 2:
		(engines[k] as PitTurbofan).cold(float(air["oat"]))
		sw["thr%d" % (k + 1)] = -0.2
		changed.append("thr%d" % (k + 1))
	_gear_seen = air["gear_up"]
	put("gear", "UP" if _gear_seen else "DN")
	_flaps_seen = _flaps_now()
	put("flaps", _flaps_seen)
	_brake_seen = float(air["air_brake_to"]) > 0.5
	put("spd_brk", "OUT" if _brake_seen else "IN")
	_canopy_seen = air["canopy_to"]
	put("canopy", "OPEN" if _canopy_seen else "CLOSED")
	_canopy_was = at("canopy")
	bug = float(air["hdg"])
	course = bug
	_said.clear(); _asked.clear(); warn.clear()


const FLYING := {"mst1": "ON", "mst2": "ON", "gen1": "ON", "gen2": "ON", "ins": "NAV", "ref": "PRIM", "cmp_m": "SLAVED", "uhf_mode": "T/R+G", "tcn_m": "T/R", "iff_m": "NORM", "rwr_p": "ON", "pitot": "ON", "anti": "FLASH",
	"oxy_sup": "ON", "spc": "NORM", "aug_pitch": "ENGAGE", "aug_roll": "ENGAGE", "aug_yaw": "ENGAGE", "tfr_mode": "TF", "cam_door": "OPEN", "cam_heat": "ON", "cm_mode": "MAN", "ecm": "AUTO", "sai_cage": "RUN", "vf_pwr": "ON",
	"cam_op": "OPR", "antiskid": "ON", "canopy": "CLOSED", "seat_arm": "ARMED", "pbrake": "IN", "rat": "IN"}


func quick_start(speed: float) -> void:
	for id: String in FLYING: put(id, FLYING[id])
	if knob("ralt_set") < 0.03: put("ralt_set", 0.2)
	if knob("vf_dim") < 0.05: put("vf_dim", 0.8)
	if cameras_on() == 0: _all_cameras(true)
	for k in 2:
		_cut[k] = false
		cart[k] = 0.0
		if (air["engine_ok"] as Array)[k]: (engines[k] as PitTurbofan).set_running(maxf(speed, 0.9))
	align = ALIGN; aligned = true; gyro = GYRO; sai = 1.0
	tfr_t = WARM; rwr_t = RWR_WARM
	spc = true; synced = true
	aug = [true, true, true]
	_canopy_was = at("canopy")
	if air["on_ground"] and air["canopy_to"]: asks.append("canopy_shut")
	if air["on_ground"] and float(air["flap_to"]) < 0.1 and not air["gear_up"]: asks.append("flaps_1")
	if air["night"]:
		for id: String in ["lt_flt", "lt_eng", "lt_con"]:
			if knob(id) < 0.1: put(id, 0.8)


func quick_stop() -> void:
	_cut = [true, true]


func set_lights(yes: bool, dark: bool) -> void:
	put("anti", "FLASH" if yes else "OFF")
	for id: String in ["pos_f", "pos_l", "pos_t"]: put(id, "BRT" if yes and dark else "OFF")
	put("form_l", "3" if yes and dark else "OFF")


func set_landing(yes: bool) -> void:
	put("ldg_lts", "LDG" if yes else "OFF")


func set_radar_jam(to: String) -> void:
	put("ecm", "STBY" if to == "off" else ("XMIT" if to == "manual" else "AUTO"))


func jammer() -> bool:
	return true


func arm_flares(yes: bool) -> void:
	if yes: put("cm_mode", "AUTO")
	elif is_at("cm_mode", "AUTO"): put("cm_mode", "MAN")


func unsteady() -> String:
	return "STAB AUG is off: you fly on the bare stick"


func brakes_set() -> bool:
	return is_at("pbrake", "OUT")


func note(id: String) -> String:
	match id:
		"ap_att", "ap_alt": return "The flight controls hold height and bank by themselves while you hold the phone level"
		"can_jett": return "CANOPY JETTISON is blocked in this aircraft"
		"tanks_rel", "xf_ext": return "The tanks under the wings are empty and stay on"
		"dump": return "FUEL DUMP is blocked in this aircraft"
		"bomb_m", "consent", "cdrill": return "No weapon is carried: this Phantom takes pictures"
		"cam_ej": return "CASSETTE EJECT is blocked: the film goes home with you"
		"chute": return "DRAG CHUTE: this aircraft's pack is empty, brake with the wheels"
	return ""


# --- fingers ----------------------------------------------------------------------------------------------
func press(id: String) -> void:
	match id:
		"mc", "mc_rst": reset_master()
		"ign1", "ign2": _ignite(int(id.right(1)) - 1)
		"cam_9": _all_cameras(cameras_on() < 9)
		"disp_fl", "disp_ch":
			if not ac or at("cm_mode") < 2: say("AN/ALE-40, left console: MODE to MAN first")
			else: asks.append("flare" if id == "disp_fl" else "chaff")


func _all_cameras(yes: bool) -> void:
	for k in 9: put("cam_%d" % k, 1.0 if yes else 0.0)


func cameras_on() -> int:
	var n := 0
	for k in 9: n += at("cam_%d" % k)
	return n


func _ignite(k: int) -> void:
	if not is_at("mst%d" % (k + 1), "ON"): say("%s ENGINE MASTER is off" % ["LEFT", "RIGHT"][k])
	elif (engines[k] as PitTurbofan).rpm < 6.0: say("IGNITION: the engine does not turn yet. Hold ENGINE START to %s first" % "LR"[k])
	else:
		spark[k] = SPARKS
		sounds.append("click")


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_levers_follow()
	_starting(dt)
	_turbines(dt)
	_power()
	_avionics(dt)
	_controls()
	_cameras_()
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


## The START switch fires a cartridge: it cannot be stopped, and burns out by itself. Mechanics put in a new one.
func _starting(dt: float) -> void:
	var now := at("start")
	if now != _start_was and now != 1:
		var k := 0 if now == 0 else 1
		if not batt: say("ENGINE START: no current. ENGINE MASTER to ON first")
		elif not is_at("mst%d" % (k + 1), "ON"): say("%s ENGINE MASTER is off" % ["LEFT", "RIGHT"][k])
		elif not air["on_ground"]: say("ENGINE START: the cartridges are for the ground. In the air the wind turns the engine")
		elif cart[k] <= 0.0 and (engines[k] as PitTurbofan).rpm < 40.0:
			cart[k] = BURNS
			sounds.append("relay")
	_start_was = now
	for k in 2:
		cart[k] = maxf(cart[k] - dt, 0.0)
		spark[k] = maxf(spark[k] - dt, 0.0)
		if (engines[k] as PitTurbofan).rpm > 45.0: cart[k] = 0.0


func _turbines(dt: float) -> void:
	running = false
	for k in 2:
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		var ok: bool = (air["engine_ok"] as Array)[k]
		var fuel: bool = not _cut[k] and is_at("mst" + n, "ON") and ok and float(air["fuel_kg"]) > 0.0
		if fuel and not e.lit and spark[k] <= 0.0 and air["on_ground"]:
			fuel = false                                 # it only gets wet
			if e.rpm > 5.0 and not _said.has("wet" + n):
				say("No spark: THROTTLE to OFF, press IGNITION, then IDLE again")
				_said["wet" + n] = true
		elif e.lit: _said.erase("wet" + n)
		match e.step(dt, CRANK if cart[k] > 0.0 else 0.0, fuel, maxf(sw["thr" + n], 0.0), true, 0.0 if air["on_ground"] else float(air["ias"]), float(air["oat"])):
			"light": sounds.append("light")
			"hot": say("HOT START: the fuel came before 10 % rpm. THROTTLE to OFF, let it turn, then IDLE again")
		share[k] = 1.0 if e.driving() else 0.0
		running = running or e.driving()


func _power() -> void:
	var was := ac
	var turns := func(k: int, rpm: float) -> bool: return (engines[k] as PitTurbofan).rpm > rpm
	hyd = [turns.call(0, 25.0) and air["hyd"][0], turns.call(1, 25.0) and air["hyd"][1], (turns.call(0, 25.0) or turns.call(1, 25.0)) and air["hyd"][2]]
	batt = is_at("mst1", "ON") or is_at("mst2", "ON")
	for k in 2: main_gen[k] = is_at("gen%d" % (k + 1), "ON") and (engines[k] as PitTurbofan).lit and turns.call(k, 50.0)
	rat_on = is_at("rat", "OUT") and not air["on_ground"] and float(air["ias"]) > 90.0
	ac = main_gen[0] or main_gen[1] or rat_on
	dc = batt or ac
	if ac and not was: sounds.append("relay")


func _avionics(dt: float) -> void:
	var still: bool = air["on_ground"] and (air["vel"] as Vector3).length() < 1.0
	if at("ins") == 0 or not ac:
		align = 0.0
		aligned = false
	elif not aligned:
		if at("ins") == 3 and align < ALIGN:
			if not _said.has("ins"): say("INS: it has not aligned. Back to ALIGN, and stand still")
			_said["ins"] = true
		elif at("ins") == 2 and still:
			_said.erase("ins")
			align += dt
			if align >= ALIGN: aligned = true
	gyro = minf(gyro + dt, GYRO) if ac else maxf(gyro - dt * 0.1, 0.0)
	sai = clampf(sai + (dt / 4.0 if dc and is_at("sai_cage", "RUN") else -dt / 200.0), 0.0, 1.0)
	tfr_t = minf(tfr_t + dt, WARM) if ac and at("tfr_mode") > 0 else 0.0
	rwr_t = minf(rwr_t + dt, RWR_WARM) if ac and is_at("rwr_p", "ON") else 0.0
	sync_t = sync_t + dt if is_at("cmp_m", "SYNC") and level() else 0.0
	if sync_t > 2.5: synced = true
	if not ac: synced = false
	if held("hsi_hdg"): bug = 360.0 * knob("hsi_hdg")
	if held("hsi_crsk"): course = 360.0 * knob("hsi_crsk")
	rwr_on = rwr_t >= RWR_WARM
	radar_jam = "off"
	if ac and at("ecm") >= 2: radar_jam = "manual" if is_at("ecm", "XMIT") else "auto"
	flares_auto = is_at("cm_mode", "AUTO")
	if is_at("cm_jett", "JETT") and ac and int(air["flares"]) > 0 and fmod(t, 0.4) < dt: asks.append("flare")


func _flaps_now() -> int:
	return 0 if float(air["flap_to"]) < 0.25 else (1 if float(air["flap_to"]) < 0.75 else 2)


func _controls() -> void:
	for k in 3:
		aug[k] = is_at(["aug_pitch", "aug_roll", "aug_yaw"][k], "ENGAGE") and ac and (hyd[0] or hyd[1]) and cb("cb_stab")
	stab_ok = aug[0] or aug[1]
	boost = 1.0 if hyd[0] and hyd[1] else (0.85 if hyd[0] or hyd[1] else 0.5)
	if is_at("spc", "RESET") and ac: spc = true
	elif is_at("spc", "OFF") or not ac: spc = false
	toe_brakes = false
	if brakes_set() and running and maxf(sw["thr1"], sw["thr2"]) > 0.25: put("pbrake", "IN")
	# gear, flaps and speed brakes work on the utility system
	var up: bool = air["gear_up"]
	var spare := at("gear_em") == 1 and up                   # compressed air, down only
	_lever("gear", 0 if up else 1, 0 if _gear_seen else 1, "gear", "" if (hyd[2] and cb("cb_ldg_gear")) or spare or at("gear") == 0 and air["on_ground"] else "LANDING GEAR: no utility pressure. Pull EMER LDG GEAR, then put the handle DN")
	_gear_seen = up
	var flap := _flaps_now()
	_lever("flaps", flap, _flaps_seen, "flaps_%d" % at("flaps"), "" if hyd[2] and cb("cb_flap") else "FLAPS: no utility pressure")
	_flaps_seen = flap
	var braking := float(air["air_brake_to"]) > 0.5
	_lever("spd_brk", int(braking), int(_brake_seen), "air_brake", "" if hyd[2] and cb("cb_spd_bk") else "SPEED BRAKES: no utility pressure")
	if braking and is_at("spd_em", "RETR") and _brake_seen: asks.append("air_brake")
	_brake_seen = braking
	_canopy()
	if at("chute") == 1 and _chute_was == 0: say(note("chute"))
	_chute_was = at("chute")
	for id: String in ["can_jett", "chute"]:
		if at(id) == 1: put(id, 0.0)
	if at("dump") == 0: put("dump", "NORM")
	if at("cam_ej") == 1: put("cam_ej", "SAFE")
	nav_lights = ac and (is_at("anti", "FLASH") or not is_at("pos_l", "OFF"))
	landing_light = ac and not is_at("ldg_lts", "OFF")


## The canopies' lever: compressed air moves them, so it works without current. The navigator's follows.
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


## What keeps FIRE from taking pictures: JetWeapons asks for this as if they were missiles.
func _cameras_() -> void:
	var why := ""
	if not ac or not cb("cb_cam"): why = "CAMERAS: NO CURRENT"
	elif not is_at("cam_op", "OPR"): why = "CAMERAS: RECON SELECTOR on the main panel to OPR"
	elif cameras_on() == 0: why = "CAMERAS: press one of the camera buttons on the main panel"
	elif is_at("cam_door", "CLOSED"): why = "CAMERAS: their DOORS are closed, left console"
	no_missiles = why
	no_guns = why
	no_bombs = why
	var left := int(air.get("camera_left", 60))
	if _film > left: taken += _film - left
	_film = left


# --- what the displays ask -----------------------------------------------------------------------------------
func level() -> bool:
	return ac and (gyro >= GYRO if is_at("ref", "STBY") else gyro >= GYRO and at("ins") > 0)


func tfr_on() -> bool:
	return tfr_t >= WARM and at("tfr_mode") >= 3


func clearance() -> float:
	return float(CLEAR[at("tfr_clr")])


func range_nm() -> float:
	return float(RANGES[at("tfr_rng")])


func goal() -> Vector3:
	var k := at("stpt")
	if k <= 0 or k > MapLayout.LANDING_ZONES.size(): return air["base"]
	var c: Vector2 = MapLayout.LANDING_ZONES[k - 1]["center"]
	return Vector3(c.x, 0.0, c.y)


func uhf_khz() -> float:
	if is_at("uhf_pre", "PRESET"): return 251000.0 + 3725.0 * at("uhf_chan")
	return 10.0 * (10000.0 * at("uhf_m_0") + 1000.0 * at("uhf_m_1") + 100.0 * at("uhf_m_2") + 10.0 * at("uhf_m_3") + at("uhf_m_4"))


# --- lamps ------------------------------------------------------------------------------------------------
func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var g: bool = air["on_ground"]
	var lb := float(air["fuel_kg"]) * LB
	var down := float(air["gear"]) > 0.98
	var all := dc and is_at("lt_test", "TEST")
	var both: bool = engines.all(func(e: PitTurbofan) -> bool: return e.driving())
	var c := {
		"L_GEN_OUT": not main_gen[0], "R_GEN_OUT": not main_gen[1], "BUS_TIE_OPEN": false,
		"FUEL_LEVEL_LOW": lb < 1880.0, "FUEL_FILTERS": bool((air["engine_hurt"] as Array)[0]) or bool((air["engine_hurt"] as Array)[1]),
		"L_AUX_AIR_DOOR": bool((air["engine_hurt"] as Array)[0]), "R_AUX_AIR_DOOR": bool((air["engine_hurt"] as Array)[1]), "ALT_ENCODER_OUT": false,
		"CHECK_HYD_GAGES": not hyd[0] or not hyd[1] or not hyd[2], "BLC_MALFUNCTION": false, "CABIN_TURB_OVERSPEED": false, "WINDSHLD_TEMP_HI": is_at("rain", "ON"), "DUCT_TEMP_HI": false,
		"OXYGEN_LOW": is_at("oxy_sup", "OFF") or held("oxy_t"), "CANOPY_UNLOCKED": not canopy_locked(), "ANTI_SKID_INOP": is_at("antiskid", "OFF"), "WING_PIN_UNLOCKED": false,
		"PITCH_AUG_OFF": not aug[0], "AUTOPILOT_DISENGAGED": false, "AUTOPILOT_PITCH_TRIM": false, "STATIC_CORR_OFF": not spc, "INS_OUT": at("ins") > 0 and at("ins") != 3,
		"CNI_COOL_OFF": not both and not running, "FILM_LOW": int(air.get("camera_left", 60)) < 10}
	var calm := {"SPEED_BRAKE_OUT": float(air["air_brake"]) > 0.05, "HOOK_DOWN": is_at("hook", "DN"), "L_EXT_FUEL": false, "CTR_EXT_FUEL": false, "R_EXT_FUEL": false, "RADAR_ALT_OFF": knob("ralt_set") < 0.03,
		"CAMERA_DOOR": is_at("cam_door", "OPEN") and g, "ECM_POD": at("ecm") == 1, "IFF": at("iff_m") == 0, "TACAN_OFF": at("tcn_m") == 0}
	warn = c
	var for_master := {}
	for k: String in c:
		_lamp("T_" + k, dc and c[k] or all)
		for_master[k] = 1.0 if c[k] else 0.0
	for k: String in calm: _lamp("T_" + k, dc and calm[k] or all)
	var was := _master
	var mc := master_caution(for_master, dc)
	if mc and not was: sounds.append("caution")
	_lamp("MASTER_CAUTION", mc or all)
	for k in 2:
		var n := str(k + 1)
		_lamp("FIRE_" + n, dc and bool((air["fire"] as Array)[k]) or dc and held("fire_t") or all)
		_lamp("OVHT_" + n, dc and (bool((air["fire"] as Array)[k]) or (engines[k] as PitTurbofan).hot) or dc and held("fire_t") or all)
		_lamp("IGN" + n, spark[k] > 0.0)
	# wheels, tanker, flight instruments
	var low_slow: bool = not g and float(air["ias"]) < 230.0 and float(air["agl"]) < 5000.0 and not down
	_lamp("WHEELS", dc and low_slow and fmod(t, 0.6) < 0.35 or all)
	_lamp("GEAR_HANDLE", dc and (float(air["gear"]) > 0.02 and not down or low_slow) or all)
	_lamp("REFUEL", hyd[2] and is_at("slipway", "EXTEND") or all)
	_lamp("INST_PWR", dc and not ac or all)
	# angle of attack beside the hood: only with the wheels down
	var a := aoa()
	var shows: bool = ac and not g and down
	_lamp("AOA_HI", shows and a > 19.6 or all)
	_lamp("AOA_OK", shows and a > 18.0 and a < 20.2 or all)
	_lamp("AOA_LO", shows and a < 18.6 or all)
	for id: String in ["AOA_HI", "AOA_OK", "AOA_LO"]: lit[id] = float(lit[id]) * lerpf(0.3, 1.0, knob("lt_index"))
	# terrain radar, its warning, radar altimeter
	_lamp("TA", tfr_t >= WARM and is_at("tfr_mode", "TA") or all)
	_lamp("TF", tfr_t >= WARM and is_at("tfr_mode", "TF") or all)
	_lamp("E_G", ac and is_at("tfr_mode", "TEST") or all)
	_lamp("LOW_ALT", tfr_on() and hill_near and not g and fmod(t, 0.4) < 0.25 or all)
	_lamp("RALT_LOW", ac and knob("ralt_set") > 0.03 and float(air["agl"]) < ralt_mark() and not g or all)
	# cameras
	var film := int(air.get("camera_left", 60)) > 0
	var works := ac and cb("cb_cam") and at("cam_op") < 2
	for k in 9: _lamp("CAM_%d" % k, works and film and at("cam_%d" % k) == 1 and (is_at("cam_op", "OPR") or fmod(t, 1.0) < 0.5) or all)
	_lamp("CAM_9", works and cameras_on() == 9 or all)
	for k in 10: lit["CAM_%d" % k] = float(lit["CAM_%d" % k]) * lerpf(0.25, 1.0, knob("cam_dim"))
	# threats, jammer, dispenser, the rest
	var search := false
	var track := false
	for r: Dictionary in air["radars"]:
		if int(r["level"]) == RadarDefence.Level.SEARCH: search = true
		else: track = true
	var launch: bool = rwr_on and bool(air["missile"])
	_lamp("RW_SRCH", rwr_on and search or all)
	_lamp("RW_AI", rwr_on and track or all)
	_lamp("RW_ML", launch and fmod(t, 0.3) < 0.18 or all)
	for id: String in ["RK_SRCH", "RK_HAND", "RK_ALT"]: _lamp(id, rwr_on and held(id.to_lower()) or all)
	_lamp("RK_LAUNCH", launch and fmod(t, 0.3) < 0.18 or all)
	_lamp("RK_TEST", rwr_on and held("rk_test") or all)
	_lamp("RK_PWR", rwr_on or all)
	var jams := radar_jam != "off"
	_lamp("ECM_0", ac and at("ecm") >= 1 and not (jams and (track or radar_jam == "manual")) or all)
	for k in [1, 2]: _lamp("ECM_%d" % k, jams and (track and rwr_on or radar_jam == "manual") or all)
	_lamp("CM_READY", ac and at("cm_mode") >= 2 or all)
	_lamp("EJECT", dc and is_at("eject_l", "EJECT") or all)
	_lamp("SYNC", ac and synced or all)
	_lamp("ALN", ac and at("ins") in [1, 2] and not aligned or all)
	var dim := lerpf(0.35, 1.0, knob("lt_warn"))
	for k: String in lit:
		if lit[k] > 0.0: lit[k] = float(lit[k]) * dim


## Angle of attack in the gauge's units: 19 for the approach.
func aoa() -> float:
	return clampf(6.5 + 1.15 * float(air["alpha"]), 0.0, 30.0) if float(air["ias"]) > 60.0 else 0.0


## Feet at which the radar altimeter's LOW lamp lights.
func ralt_mark() -> float:
	return knob("ralt_set") * 1000.0


# --- readings ---------------------------------------------------------------------------------------------
func _readings(dt: float) -> void:
	var v := val
	var lb := float(air["fuel_kg"]) * LB
	v["displays"] = 1.0 if ac else 0.0
	v["stick"] = air["cyclic"]
	for k in 2:
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		v["rpm" + n] = e.rpm                                 # these two make their own current
		follow("egt" + n, e.ftit / 100.0, dt, 0.3)
		follow("ff" + n, e.flow / 1000.0 if ac else 0.0, dt, 0.3)
		follow("noz" + n, e.nozzle if ac else 0.0, dt, 0.4)
		follow("oil" + n, e.oil / 10.0 if ac else 0.0, dt, 0.4)
		follow("pc" + n, 3.0 if hyd[k] and ac else 0.0, dt, 0.6)
		follow("boost" + n, (30.0 if is_at("mst" + n, "ON") else 0.0) if ac else 0.0, dt, 0.5)
	follow("utl", (2.8 if not hyd[0] else 3.0) if hyd[2] and ac else 0.0, dt, 0.6)      # the right pump gives a little less
	follow("pneu", 3.0 if running or at("gear_em") == 0 else 1.4, dt, 1.5)
	var tank := minf(lb, 1500.0) if is_at("feed_chk", "CHECK") else lb
	follow("fuel", tank / 1000.0 if ac else 0.0, dt, 0.8)
	v["fuel_lb"] = roundf(tank / 10.0) * 10.0 if ac else 0.0
	# air data
	var ft := float(air["alt"])
	v["ias"] = float(air["ias"])
	v["mach100"] = roundf((air["vel"] as Vector3).length() / 3.38)
	v["tas"] = roundf((air["vel"] as Vector3).length() * 1.944) if ac else 0.0
	v["alt"] = maxf(ft + (knob("baro_set") - QNH) * 1000.0 + (0.0 if spc else 60.0 + float(air["ias"]) * 0.4), 0.0)
	v["baro"] = roundf(2992.0 + (knob("baro_set") - QNH) * 100.0)
	follow("vvi", clampf(float(air["fpm"]) / 1000.0, -6.0, 6.0), dt, 0.4)
	follow("aoa", aoa() if ac else 0.0, dt, 0.25)
	v["gmeter"] = clampf(float(air["g"]), -4.0, 10.0)
	var sees: bool = ac and knob("ralt_set") > 0.03 and float(air["agl"]) < 5000.0
	follow("radalt", float(air["agl"]) if sees else (5000.0 if ac and knob("ralt_set") > 0.03 else 0.0), dt, 0.2)
	v["ralt_bug"] = ralt_mark()
	v["ralt_flag"] = 0.0 if sees else 1.0
	var moving := float(air["gear"]) > 0.02 and float(air["gear"]) < 0.98
	for id: String in ["g_l", "g_n", "g_r"]: v[id] = (1.0 if moving or not dc else (2.0 if float(air["gear"]) > 0.5 else 0.0))
	v["flap_i"] = (0.0 if float(air["flap"]) < 0.1 else (1.0 if float(air["flap"]) < 0.8 else 2.0)) if dc else 0.0
	var sealed: bool = float(air["canopy"]) < 0.02 and not is_at("temp_m", "OFF") and running and at("vent") == 0
	follow("cabin", (minf(ft, 8000.0) + maxf(ft - 23000.0, 0.0) * 0.4 if sealed else ft) / 1000.0, dt, 5.0)
	v["oxy_p"] = 0.8 if is_at("oxy_sup", "ON") else 0.0
	v["oxy_flow"] = 1.0 if is_at("oxy_sup", "ON") and fmod(t, 4.0) < 1.7 else 0.0
	follow("lox", (0.0 if held("oxy_t") else 8.4) if ac else 0.0, dt, 0.8)
	# gyros
	var up := level()
	v["att_flag"] = 0.0 if up else 1.0
	v["hsi_flag"] = 0.0 if up else 1.0
	var settle := clampf(gyro / GYRO, 0.0, 1.0) if ac else 0.0
	follow("pitch", lerpf(-14.0, float(air["pitch"]) + (knob("adi_trim") - 0.5) * 10.0, settle), dt, 0.05 if up else 1.0)
	follow("roll", lerpf(22.0, float(air["bank"]), settle), dt, 0.05 if up else 1.0)
	follow("turn", clampf(float(air["yaw_rate"]) / 3.0, -1.0, 1.0) if ac else 0.0, dt, 0.3)
	var caged := is_at("sai_cage", "CAGE")
	v["sai_flag"] = 1.0 if caged or sai < 0.5 else 0.0
	v["sai_pitch"] = 0.0 if caged else float(air["pitch"]) * sai - 25.0 * (1.0 - sai)
	v["sai_roll"] = 0.0 if caged else float(air["bank"]) * sai + 30.0 * (1.0 - sai)
	v["mag_hdg"] = float(air["hdg"])
	if up: _swing("hsi_card", float(air["hdg"]) + (0.0 if synced else 25.0), dt)
	# where the needles lead
	var card: float = v.get("hsi_card", 0.0)
	var home := to_place(air["base"])
	var to := to_place(goal())
	var led: Array = to if is_at("nav_fn", "NAV") else home
	var deaf: bool = is_at("nav_fn", "TAC") and at("tcn_m") == 0 or is_at("nav_fn", "NAV") and not aligned or is_at("nav_fn", "ADF") and at("uhf_mode") != 3
	v["dme"] = minf(roundf(float(led[1]) / 185.2), 9999.0) if ac and not deaf else 0.0
	v["tgt_nm10"] = minf(roundf(float(to[1]) / 185.2), 9999.0) if ac and aligned else 0.0
	v["tgt_brg"] = fposmod(roundf(float(to[0])), 360.0) if ac and aligned else 0.0
	_swing("hsi_brg", float(led[0]) - card if ac and not deaf else 90.0, dt)
	_swing("hsi_bug", bug - card, dt)
	_swing("hsi_crs", course - card, dt)
	v["course"] = fposmod(roundf(course), 360.0)
	var lead := 0.0
	if up and is_at("nav_md", "HDG"): lead = steer(bug)
	elif up and is_at("nav_md", "NAV") and not deaf: lead = steer(float(led[0]))
	follow("steer", lead, dt, 0.3)
	follow("gs", hills if tfr_on() and is_at("tfr_mode", "TF") and up else 0.0, dt, 0.3)
	# radio, viewfinder, cameras, stores
	v["uhf_khz"] = uhf_khz() if ac and at("uhf_mode") > 0 else -1.0
	v["uhf_ch"] = at("uhf_chan") + 1.0
	var sharp := viewfinder() > 0.0
	v["vf_h"] = minf(roundf(float(air["agl"]) / 10.0) * 10.0, 9999.0) if sharp else 0.0
	v["vf_v"] = roundf(Vector2(air["vel"].x, air["vel"].z).length() * 1.944) if sharp and is_at("vf_auto", "AUTO") else 0.0
	v["film"] = float(air.get("camera_left", 60))
	v["exp"] = float(taken)
	v["ch_n"] = float(air["chaff"]) if ac and at("cm_mode") > 0 else -1.0
	v["fl_n"] = float(air["flares"]) if ac and at("cm_mode") > 0 else -1.0
	v["clk_m"] = float(air["minute"])
	v["clk_h"] = fmod(float(air["hour"]), 12.0) + float(air["minute"]) / 60.0


## The viewfinder's brightness, 0 = dark.
func viewfinder() -> float:
	return 0.35 + 0.65 * knob("vf_dim") if ac and is_at("vf_pwr", "ON") else 0.0


## A needle that turns the short way round.
func _swing(id: String, to: float, dt: float) -> void:
	var x: float = val.get(id, 0.0)
	val[id] = fposmod(x + wrapf(to - x, -180.0, 180.0) * (1.0 - exp(-dt / 0.15)), 360.0)


# --- light and sound ---------------------------------------------------------------------------------------
func circuits() -> Array:
	if not ac: return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	return [0.0, knob("lt_flt"), knob("lt_eng"), knob("lt_con"), 0.0, 0.0, 0.0]


## Phantoms of its day still had red panel lighting; the later ones white. This is the white one.
func lamp_tint() -> Vector3:
	return Vector3(1.0, 0.90, 0.74)


func flood() -> Vector3:
	var red: Vector3 = Vector3(1.0, 0.18, 0.10) * [0.45, 0.0, 0.18][at("lt_flood")]
	return ((Vector3(1.0, 0.97, 0.9) * 0.5 if is_at("lt_white", "WHITE") else Vector3.ZERO) + red + Vector3(1.0, 0.9, 0.7) * knob("lt_utl") * 0.12) * (1.0 if ac else (0.4 if dc else 0.0))


func hum() -> Dictionary:
	return {"apu": 0.55 if cart[0] > 0.0 or cart[1] > 0.0 else 0.0}
