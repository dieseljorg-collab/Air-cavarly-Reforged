class_name MiG29Systems
extends PitSystems
## The MiG-29's cockpit (9-12, Soviet lettering, metric). It starts itself: battery, the two wire frames that push whole
## blocks of switches on at once, the platform gets ready by itself, throttles to IDLE, and one button. A small turbine
## (ВСУ) in the gearbox between the engines turns the right engine, then the left one, and gives them their fuel at the
## right speed. On the ground the intake ramps shut once an engine passes 35 % rpm and it breathes through louvres on
## top. Order and numbers follow the DCS manual of the MiG-29A; long waits are shortened.

const WARM := 6.0                         # seconds until the radar can send
const GYRO := 25.0                        # until the platform is ready (30 to 40 in the real one)
const LEVEL := 5.0                        # until it stands level
const SPO_WARM := 3.0
const TEST := 4.0                         # AEKRAN tests itself
const CRANK := 30.0                       # % rpm the little turbine turns an engine to
const LETS_GO := 50.0                     # % rpm where it leaves the engine alone
const LOW := 550.0                        # kg
const WPN := ["r27", "r60", "gun"]        # the weapon switch's places
const FOR := {"r27": "РЛ", "r60": "ТП", "gun": "ОПТ"}      # what the big knob is turned to with each
const RANGES := [10, 50, 100, 50]         # km, for each place of the radar's knob
const ELECTRIC := ["gen_dc", "gen_ac", "pto", "eng_sys", "fuel_pump", "app"]
const SYSTEMS := ["pw_radio", "pw_sys", "pw_gyro", "pw_gyro2", "pw_nav", "pw_afcs", "pw_iff", "pw_rec", "pw_weap", "pw_suv"]
const SECTORS := [10, 30, 50, 90, 180]
const KINDS := {"15": "A", "16": "A", "29": "A", "23": "E"}      # what the receiver calls a radar -> its lamp, else a missile battery

var ess := false                          # battery or generator: the panel lives
var ac := false                           # the alternator is on line
var conv := false                         # alternating current for gyros and gauges, from it or the converter
var engines := [PitTurbofan.new(), PitTurbofan.new()]
var hyd := [false, false]                 # general and booster system
var apu := 0.0                            # the little turbine's own speed, 0..1
var apu_on := false
var crank := -1                           # the engine it turns
var queue: Array[int] = []                # engines still to be started
var cooling := false                      # it only turns the engine, without fuel
var gyro := 0.0                           # seconds the platform has had
var radar_t := 0.0
var spo_t := 0.0
var damped := false
var ap := ""                              # the autopilot's lit key
var stpt := 0                             # 0 = the base
var course := 0.0
var way := 0.0                            # km flown since ВК/ОБНУЛ
var ramps := [0.0, 0.0]                   # intake ramps, 100 = shut
var aek_t := 0.0                          # AEKRAN's own test
var aek_k := 0
var warn := {}
var stop_t := 0.0                         # the clock's stop watch
var stop_on := false
var volts := 0.0
var mark_mm := 1.1                        # millimetres for one step of a little pointer's scale
var _cut := [true, true]
var _thr_was := [-0.2, -0.2]
var _gear_seen := false
var _brake_seen := false
var _canopy_seen := false
var _canopy_was := 0
var _wpn_was := 2
var _weapon_seen := ""
var _fire_was := 1
var _said := {}
var _aek_seen := 0


func _init() -> void:
	share = [0.0, 0.0]
	air.merge({"chute": 0, "flap": 0.0, "flap_to": 0.0, "gear": 1.0, "gear_up": false, "g": 1.0, "air_brake": 0.0, "air_brake_to": 0.0, "canopy": 0.0, "canopy_to": false,
		"alpha": 0.0, "weapon": "gun", "gun": 150, "r27_left": 2, "r60_left": 4, "locked": false, "target_spot": Vector2.INF, "cyclic": Vector2.ZERO})
	for e: PitTurbofan in engines:                # the RD-33
		e.light_at = 16.0; e.idle = 68.0; e.top = 98.0
		e.hot_idle = 440.0; e.hot_mil = 770.0
		e.oil_idle = 40.0; e.burn_idle = 1100.0; e.burn_mil = 8500.0; e.burn_ab = 29000.0


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Right wall, behind. АККУМ, the battery: up", "bat", 0, ""],
		["The wire frame under it: pull it down, it pushes all six electrical switches ON", "el_frame", 1, "electric"],
		["The big wire frame beside it: pull it down, ten systems ON at once", "sys_frame", 1, "systems"],
		["Right wall. КОНТР ЛАМП: hold, every lamp must light", "lamp_test", 1, "did"],
		["ЭКРАН ВЫЗОВ, beside the engine gauges: press. The aircraft tests itself", "aek_call", 1, "did"],
		["Red lamp at the top left: press it, it goes out", "mc", 1, "did"],
		["Navigation panel, right. ВК/ОБНУЛ: press", "nav_zero", 1, "did"],
		["Under the course dial. СОГЛАС МКУРСА: press", "mag_sync", 1, "did"],
		["Left console. ВЕНТИЛЬ О2, the oxygen valve: ОТКР", "o2_valve", 1, ""],
		["Left sill, brown panel. Canopy lever: ЗАКР", "canopy", 2, "shut"],
		["Canopy lever: ГЕРМ, it locks and seals", "canopy", 3, ""],
		["Right console. ЧЕКА КРЕСЛА: pull the red pin out, the seat is armed", "seat_arm", 1, ""],
		["ЗАПУСК ДВИГ switch: ОБА, both engines", "start_sel", 1, ""],
		["RIGHT THROTTLE: tap it over the stop to МГ, idle", "thr2", 0, ""],
		["LEFT THROTTLE: the same", "thr1", 0, ""],
		["Right console. ЗАПУСК НА ЗЕМЛЕ: press. The right engine starts first", "gnd_start", 1, "idle2"],
		["The left engine follows by itself", "gnd_start", 0, "idle1"],
		["Right console, rear. Wait for НАВИГ ГОТОВ", "ins_op", 1, "gyro"],
		["Platform switch: РАБОТА", "ins_op", 0, ""],
		["Under the glass. ЯРК knob: up, the head-up display lights", "hud_brt", 0.8, "hud"],
		["Left panel. ДЕМП: press, the damper steadies the aircraft", "af_damp", 1, "damp"],
		["Height gauge for low flying. КОНТР: hold, the needle goes to 15 m", "ra_test", 1, "did"],
		["Right wall. ОБОГРЕВ ПВД, pitot heat: up", "pitot", 0, ""],
		["Right console, in front. СПО, the radar warner: up", "spo_on", 0, ""],
		["Threat panel. КОНТР: hold, its lamps run round", "spo_test", 0, "did"],
		["САРПП, the flight recorder: up", "tacho", 0, ""],
		["Left panel, radar. Switch to ЭКВ: it warms up", "rdr_pwr", 1, "warm"],
		["Radar: ИЗЛ, it sends", "rdr_pwr", 0, ""],
		["Left console, ЗАКРЫЛКИ. ВЫП, the yellow button: flaps for take-off", "fl_dn", 1, "flaps"],
		["Right wall. АНО, navigation lights: 100 %", "nav_l", 0, ""],
		["Left panel. ФАРЫ: РУЛЕЖ, taxi light", "ldg_lts", 2, ""],
		["Upper left. ГЛАВН, MASTER ARM: up", "master_arm", 0, ""],
		["Main panel, top. ТОРМОЗ ПЕРЕДН КОЛЕСА: ОТКЛ, the wheels are free", "pbrake", 1, ""]]


func ready_words() -> String:
	return "READY. POWER forward to roll, lift the nose at the speed shown."


func step_done(key: String) -> bool:
	match key:
		"electric": return ELECTRIC.all(func(k: String) -> bool: return is_at(k, "ON"))
		"systems": return SYSTEMS.all(func(k: String) -> bool: return is_at(k, "ON"))
		"idle1", "idle2": return _eng(key).lit and _eng(key).rpm > _eng(key).idle - 3.0
		"gyro": return ready()
		"hud": return knob("hud_brt") > 0.3
		"damp": return damped
		"warm": return radar_t >= WARM
		"flaps": return float(air["flap_to"]) > 0.25
		"shut": return float(air["canopy"]) < 0.02 and not air["canopy_to"]
	return false


func step_note(key: String) -> String:
	match key:
		"idle1", "idle2": return "   %d %%" % roundi(_eng(key).rpm) if _eng(key).rpm > 1.0 else ""
		"gyro": return "   %d s" % ceili(GYRO - gyro) if gyro > 0.0 and not ready() else ""
	return ""


func _eng(id: String) -> PitTurbofan:
	return engines[int(id.right(1)) - 1]


func cold() -> void:
	super()
	dc = false; ess = false; ac = false; conv = false; hyd = [false, false]; volts = 0.0
	apu = 0.0; apu_on = false; crank = -1; queue.clear(); cooling = false
	gyro = 0.0; radar_t = 0.0; spo_t = 0.0; damped = false; ap = ""
	stpt = 0; way = 0.0; ramps = [0.0, 0.0]; aek_t = 0.0; aek_k = 0; stop_t = 0.0; stop_on = false
	_cut = [true, true]; _thr_was = [-0.2, -0.2]; _fire_was = 1; _aek_seen = 0
	for k in engines.size():
		(engines[k] as PitTurbofan).cold(float(air["oat"]))
		sw["thr%d" % (k + 1)] = -0.2
		changed.append("thr%d" % (k + 1))
	_gear_seen = air["gear_up"]
	put("gear", "UP" if _gear_seen else "DN")
	_brake_seen = float(air["air_brake_to"]) > 0.5
	put("spd_brk", "ВЫП" if _brake_seen else "УБР")
	_canopy_seen = air["canopy_to"]
	put("canopy", "ОТКР" if _canopy_seen else "ГЕРМ")
	_canopy_was = at("canopy")
	_weapon_seen = ""
	course = float(air["hdg"])
	_said.clear(); _asked.clear(); warn.clear()


const FLYING := {"bat": "ON", "gen_dc": "ON", "gen_ac": "ON", "pto": "ON", "eng_sys": "ON", "fuel_pump": "ON", "app": "ON", "pw_radio": "ON", "pw_sys": "ON", "pw_gyro": "ON", "pw_gyro2": "ON",
	"pw_nav": "ON", "pw_afcs": "ON", "pw_iff": "ON", "pw_rec": "ON", "pw_weap": "ON", "pw_suv": "ON", "o2_valve": "ОТКР", "canopy": "ГЕРМ", "seat_arm": "OUT", "ins_op": "РАБОТА", "pitot": "ON",
	"spo_on": "СПО", "tacho": "САРПП", "rdr_pwr": "ИЗЛ", "master_arm": "ГЛАВН", "pbrake": "ОТКЛ", "fsov1": "ОТКР", "fsov2": "ОТКР", "start_sel": "ОБА"}


func quick_start(speed: float) -> void:
	for id: String in FLYING: put(id, FLYING[id])
	if knob("hud_brt") < 0.3: put("hud_brt", 0.8)
	for k in 2:
		_cut[k] = false
		if (air["engine_ok"] as Array)[k]: (engines[k] as PitTurbofan).set_running(maxf(speed, 0.9))
	apu_on = false; crank = -1; queue.clear()
	gyro = GYRO; radar_t = WARM; spo_t = SPO_WARM; damped = true; aek_t = TEST
	_canopy_was = at("canopy")
	if air["on_ground"] and air["canopy_to"]: asks.append("canopy_shut")
	if air["on_ground"] and float(air["flap_to"]) < 0.1 and not air["gear_up"]: asks.append("flaps_2")
	if air["night"]:
		for id: String in ["lt_inst", "lt_panel", "lt_con"]:
			if knob(id) < 0.1: put(id, 0.5)


func quick_stop() -> void:
	_cut = [true, true]


func set_lights(yes: bool, _dark: bool) -> void:
	put("nav_l", "100%" if yes else "ОТКЛ")


func set_landing(yes: bool) -> void:
	put("ldg_lts", "ПОСАД" if yes else "ОТКЛ")


func arm_flares(yes: bool) -> void:
	if yes: put("cm_prog", "ЗРК")
	elif is_at("cm_prog", "ЗРК"): put("cm_prog", "ЗПС")


func unsteady() -> String:
	return "ДЕМП, the damper, is off: you fly on the bare stick"


func fire_handle(e: int) -> String:
	return "fsov%d" % (e + 1)


func brakes_set() -> bool:
	return is_at("pbrake", "ВКЛ")


func note(id: String) -> String:
	match id:
		"can_jett": return "CANOPY JETTISON is blocked in this aircraft"
		"em_rel", "em_launch": return "Nothing hangs there that could be thrown away"
		"af_ap", "af_traj", "af_again": return "The flight controls hold height and bank by themselves while you hold the phone level"
		"decomp", "air_lev": return "The cockpit's air follows this lever"
		"rud_trim": return "The trims stand in the middle by themselves"
		"wcs": return "It also turns with the weapon you pick"
	return ""


func _chute_no() -> String:
	return "" if ess else "ПАРАШЮТ: no power. АККУМ first"


func chute_tip() -> String:
	return "СБРОС ПАРАШ, on the left console, lets it go"


# --- fingers ----------------------------------------------------------------------------------------------
func press(id: String) -> void:
	match id:
		"mc": reset_master()
		"chute": _chute_out(_chute_no())
		"chute_off": _chute_off(_chute_no())
		"gnd_start": _start_button()
		"flare":
			if not ess: say("Flares: no power. АККУМ first")
			else: asks.append("chaff" if is_at("cm_prog", "ППС") else "flare")
		"aek_call":
			if ess: aek_k += 1
			if ess and aek_t >= TEST and not running: aek_t = 0.0
		"fl_dn": _flaps(true, false)
		"fl_em": _flaps(true, true)
		"fl_up": _flaps(false, false)
		"af_damp":
			if damped: damped = false
			elif steadied(): damped = true
			else: say("ДЕМП: it needs САУ on, current and hydraulic pressure")
		"af_uvod", "af_stab_h", "af_ap", "af_traj", "af_again":
			if damped: ap = "" if ap == id else id
		"wp_1", "wp_2", "wp_3": stpt = 0 if is_at("wp_af", "АЭР") else mini(int(id.right(1)), MapLayout.LANDING_ZONES.size())
		"bc_1", "bc_2", "bc_3": put("brg_src", "РСБН")
		"nav_ret", "nav_rst": stpt = 0
		"nav_zero": way = 0.0
		"clk_l": stop_t = 0.0
		"clk_r": stop_on = not stop_on
		"g_reset": val["g_most"] = float(air["g"])


## Flaps work on the general hydraulic system; АВАР ВЫП blows them out with compressed air.
func _flaps(out: bool, spare: bool) -> void:
	if not spare and not hyd[0]: say("ЗАКРЫЛКИ: no pressure in the general hydraulic system")
	elif not ess and not spare: say("ЗАКРЫЛКИ: no power")
	else: asks.append("flaps_2" if out else "flaps_0")


## ЗАПУСК НА ЗЕМЛЕ: the little turbine starts and takes the chosen engines, the right one first.
func _start_button() -> void:
	if not ess: say("ЗАПУСК: no power. АККУМ first")
	elif not is_at("eng_sys", "ON") or not is_at("fuel_pump", "ON"): say("ЗАПУСК: engine system and fuel pump are off, pull the small wire frame down")
	elif not queue.is_empty() or crank >= 0: pass
	else:
		cooling = is_at("apu_mode", "ПРОКР")
		for k: int in [1, 0]:
			var chosen := is_at("start_sel", "ОБА") or is_at("start_sel", ["ЛЕВ", "ПРАВ"][k])
			if chosen and (engines[k] as PitTurbofan).rpm < LETS_GO: queue.append(k)
		if not cooling and queue.any(func(k: int) -> bool: return _cut[k]):
			queue.clear()
			say("ЗАПУСК: first the throttles over the stop to МГ, idle")
		elif not queue.is_empty():
			apu_on = true
			sounds.append("relay")


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_frames()
	_levers_follow()
	_starter(dt)
	_turbines(dt)
	_power(dt)
	_avionics(dt)
	_controls()
	_weapons_()
	_lamps()
	_readings(dt)


## A wire frame that was pulled down has pushed its switches on; springs take it back up.
func _frames() -> void:
	for f: Array in [["el_frame", ELECTRIC], ["sys_frame", SYSTEMS]]:
		if at(f[0]) == 1:
			for k: String in f[1]: put(k, "ON")
			put(f[0], 0)
			sounds.append("relay")


## The throttles: a finger moves the POWER lever with either of them, and both follow that.
func _levers_follow() -> void:
	for k in engines.size():
		var x: float = sw["thr%d" % (k + 1)]
		if not is_equal_approx(x, _thr_was[k]):
			_cut[k] = x < -0.001
			if not _cut[k] and _thr_was[k] >= -0.001: power_lever = x
	for k in engines.size():
		var id := "thr%d" % (k + 1)
		var x: float = -0.2 if _cut[k] else (power_lever if power_lever >= 0.0 else float(air["collective"]))
		if not is_equal_approx(sw[id], x): changed.append(id)
		sw[id] = x
		_thr_was[k] = x


func _starter(dt: float) -> void:
	if not ess: apu_on = false
	apu = move_toward(apu, 1.0 if apu_on else 0.0, dt / (4.0 if apu_on else 6.0))
	if not apu_on:
		crank = -1
		queue.clear()
		return
	if crank >= 0:
		var e: PitTurbofan = engines[crank]
		if e.rpm > LETS_GO or cooling and e.rpm > CRANK * 0.6 or not (air["engine_ok"] as Array)[crank]: crank = -1
	if crank < 0 and apu > 0.95:
		if queue.is_empty(): apu_on = false          # its work is done
		else: crank = queue.pop_front()


func _turbines(dt: float) -> void:
	running = false
	for k in 2:
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		var ok: bool = (air["engine_ok"] as Array)[k]
		var fuel: bool = not _cut[k] and is_at("fsov" + n, "ОТКР") and ok and float(air["fuel_kg"]) > 0.0 and not (cooling and crank == k)
		if not e.lit and e.rpm < e.light_at: fuel = false                 # the starting automatics wait for the right speed
		if not e.lit and not e.hot and crank != k and air["on_ground"]: fuel = false       # only the starter's igniter lights it down here
		var burner: bool = is_at("ab_off", "ВКЛ")
		if e.step(dt, CRANK * apu if crank == k else 0.0, fuel, maxf(sw["thr" + n], 0.0), burner, 0.0 if air["on_ground"] else float(air["ias"]), float(air["oat"])) == "light": sounds.append("light")
		share[k] = 1.0 if e.driving() else 0.0
		running = running or e.driving()
		# intake ramps: shut on the ground, open in flight, coming down again as it gets faster than sound
		var mach := (air["vel"] as Vector3).length() / 338.0
		var to := (100.0 if e.rpm > 35.0 and is_at("ramp_e" + n, "АВТ") else 0.0) if air["on_ground"] else clampf((mach - 1.15) * 90.0, 0.0, 90.0)
		ramps[k] = move_toward(ramps[k], to, dt * 45.0)


func _power(dt: float) -> void:
	var was := ac
	var turns := func(rpm: float) -> bool: return (engines[0] as PitTurbofan).rpm > rpm or (engines[1] as PitTurbofan).rpm > rpm
	var drive := is_at("drive_off", "РАБ")
	hyd = [turns.call(20.0) and air["hyd"][0], turns.call(20.0) and air["hyd"][1]]
	var direct: bool = is_at("gen_dc", "ON") and turns.call(50.0) and drive
	ac = is_at("gen_ac", "ON") and turns.call(50.0) and drive
	ess = is_at("bat", "ON") or direct
	dc = ess
	conv = ac or ess and is_at("pto", "ON")
	volts = lerpf(volts, (28.5 if direct else (23.0 if crank >= 0 or apu_on else 25.0)) if ess else 0.0, 1.0 - exp(-dt * 6.0))
	if ac and not was: sounds.append("relay")


func steadied() -> bool:
	return conv and is_at("pw_afcs", "ON") and (hyd[0] or hyd[1] or is_at("em_pump", "ON"))


func ready() -> bool:
	return gyro >= GYRO


func level() -> bool:
	return conv and gyro >= LEVEL


func _avionics(dt: float) -> void:
	var still: bool = air["on_ground"] and (air["vel"] as Vector3).length() < 1.0
	if not conv or not is_at("pw_gyro", "ON"): gyro = 0.0
	elif held("adi_cage"): gyro = maxf(gyro, LEVEL)
	elif not ready() and (still or gyro < LEVEL): gyro += dt
	if is_at("ins_op", "РАБОТА") and conv and not ready() and still:
		if not _said.has("ins"): say("Platform: not ready yet. Back to ПОДГОТ and wait for НАВИГ ГОТОВ")
		_said["ins"] = true
	else: _said.erase("ins")
	radar_t = minf(radar_t + dt, WARM) if ac and is_at("pw_suv", "ON") and not is_at("rdr_pwr", "ОТКЛ") else 0.0
	spo_t = minf(spo_t + dt, SPO_WARM) if ess and is_at("spo_on", "СПО") else 0.0
	rwr_on = spo_t >= SPO_WARM
	flares_auto = is_at("cm_prog", "ЗРК")
	if ess: aek_t = minf(aek_t + dt, TEST) if aek_t > 0.0 or aek_k > 0 else 0.0
	else: aek_t = 0.0; aek_k = 0
	if stop_on: stop_t += dt
	if held("hsi_crsk") or is_at("crs_auto", "РУЧН"): course = 360.0 * knob("hsi_crsk")
	elif level(): course = float(to_place(goal())[0])
	way = fmod(way + (air["vel"] as Vector3).length() * dt / 1000.0, 1000.0)


func _controls() -> void:
	if not steadied(): damped = false
	if not damped: ap = ""
	stab_ok = damped
	boost = 1.0 if hyd[0] and hyd[1] else (0.85 if hyd[0] or hyd[1] else (0.6 if is_at("em_pump", "ON") else 0.4))
	if brakes_set() and running and maxf(sw["thr1"], sw.get("thr2", 0.0)) > 0.25: put("pbrake", "ОТКЛ")
	var up: bool = air["gear_up"]
	var spare := at("alt_gear") == 1 and up                  # compressed air, down only
	_lever("gear", 0 if up else 1, 0 if _gear_seen else 1, "gear", "" if hyd[0] or spare or at("gear") == 0 and air["on_ground"] else "ШАССИ: no pressure in the general system. Pull АВАР ШАССИ, then put the lever down")
	_gear_seen = up
	var braking := float(air["air_brake_to"]) > 0.5
	_lever("spd_brk", int(braking), int(_brake_seen), "air_brake", "" if hyd[0] else "ТОРМОЗ ЩИТКИ: no pressure in the general system")
	_brake_seen = braking
	_canopy()
	if at("can_jett") == 1: put("can_jett", "IN")
	nav_lights = ess and not is_at("nav_l", "ОТКЛ")
	landing_light = ess and not is_at("ldg_lts", "ОТКЛ")


## The canopy's lever works on compressed air and needs no power.
func _canopy() -> void:
	var open: bool = air["canopy_to"]
	var now := at("canopy")
	if open != _canopy_seen: put("canopy", "ОТКР" if open else "ГЕРМ")       # from the MENU
	elif now != _canopy_was:
		if now < 2 and not air["on_ground"]:
			say("ФОНАРЬ: not in flight")
			put("canopy", "ГЕРМ")
		elif now == 0: asks.append("canopy_open")
		elif now == 2 and open: asks.append("canopy_shut")
		elif now == 3 and (open or float(air["canopy"]) > 0.02):
			say("ФОНАРЬ: let it close first, then ГЕРМ")
			put("canopy", "ЗАКР")
			if open: asks.append("canopy_shut")
	_canopy_was = at("canopy")
	_canopy_seen = true if asks.has("canopy_open") else (false if asks.has("canopy_shut") else open)


func canopy_locked() -> bool:
	return is_at("canopy", "ГЕРМ") and float(air["canopy"]) < 0.02


func _weapons_() -> void:
	# the weapon switch and the game's own button go together, and the big knob turns along
	var w := String(air["weapon"])
	if w != _weapon_seen:
		if WPN.has(w): put("wpn", WPN.find(w))
		if _weapon_seen != "" and FOR.has(w) and not is_at("wcs", "КБР"): put("wcs", FOR[w])
		_weapon_seen = w
	elif at("wpn") != _wpn_was: asks.append("pick_" + WPN[at("wpn")])
	_wpn_was = at("wpn")
	var why := ""
	if not ac or not is_at("pw_weap", "ON"): why = "WEAPONS: NO POWER"
	elif not is_at("master_arm", "ГЛАВН"): why = "MASTER ARM"
	elif float(air["gear"]) > 0.98: why = "GEAR IS DOWN"
	no_guns = why
	no_missiles = why
	no_bombs = why
	# fire bottle: left engine, gearbox, right engine; the fuel has to be shut off first
	var now := at("fire_ext")
	if now != 1 and now != _fire_was:
		if is_at("fsov%d" % (1 if now == 0 else 2), "ОТКР"): say("ПОЖАР: first shut that engine's fuel, ПЕРЕКР ТОПЛ, red guard beside it")
		elif ess: asks.append("bottle")
	_fire_was = now


func radar_on() -> bool:
	return radar_t >= WARM and is_at("rdr_pwr", "ИЗЛ")


func radar_km() -> int:
	return RANGES[at("rdr_mode")]


## The head-up display's brightness, 0 = dark.
func hud_light() -> float:
	if not ac or not is_at("pw_suv", "ON") or knob("hud_brt") < 0.03: return 0.0
	return (0.45 + 0.55 * knob("hud_brt")) * (0.55 if is_at("hud_mode", "НОЧЬ") else 1.0)


## What it shows (MiG29Hud paints it).
func hud_modes() -> Dictionary:
	var to := to_place(goal())
	return {"fulcrum": true, "level": level(), "test": held("hud_test"), "grid": is_at("hud_mode", "СЕТКА"), "mode": hud_word(), "km": float(to[1]) / 1000.0,
		"steer": steer(float(to[0])), "gs": float(val.get("gs", 0.0)), "landing": is_at("landing", "ПОСАДКА"), "armed": no_guns == ""}


## The word at the lower left of the glass.
func hud_word() -> String:
	if is_at("landing", "ПОСАДКА"): return "ПОС"
	if is_at("wcs", "НВГ") or is_at("wcs", "КБР"): return "НАВ"
	return String(items["wcs"]["pos"][at("wcs")])


func to_land() -> bool:
	return is_at("landing", "ПОСАДКА")


## The set that hears the base's beacon works.
func beacon_on() -> bool:
	return conv and is_at("pw_nav", "ON")


## Where the way leads: the base, or one of three points.
func goal() -> Vector3:
	if stpt <= 0 or stpt > MapLayout.LANDING_ZONES.size() or to_land(): return air["base"]
	var p: Vector2 = MapLayout.LANDING_ZONES[stpt - 1]["center"]
	return Vector3(p.x, 0.0, p.y)


# --- lamps ------------------------------------------------------------------------------------------------
func _lamp(id: String, yes: bool) -> void:
	lit[id] = 1.0 if yes else 0.0


func _lamps() -> void:
	var g: bool = air["on_ground"]
	var kg := float(air["fuel_kg"])
	var down := float(air["gear"]) > 0.98
	var all := ess and held("lamp_test")
	var blink := fmod(t, 0.5) < 0.25
	var ias := float(air["ias"]) * 1.852
	# the column of lamps: red ones call the master warning
	var c := {"T_GBX_FIRE": false, "T_FUEL_550": kg < LOW, "T_HYD": not hyd[0] or not hyd[1], "T_SOS": not is_at("pw_afcs", "ON") or not conv,
		"T_OIL_G": not (engines[0].driving() or engines[1].driving())}
	for k in 2:
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		c["T_FIRE_" + n] = bool((air["fire"] as Array)[k])
		c["T_LOW_" + n] = e.lit and bool((air["engine_hurt"] as Array)[k])
		c["T_OIL_" + n] = e.oil < 8.0
		_lamp("T_ST_" + n, ess and crank == k or all)
		_lamp("T_AB_" + n, ess and e.lit and is_at("ab_off", "ВКЛ") and sw["thr" + n] > PitTurbofan.MIL and e.rpm > e.top - 5.0 or all)
		_lamp("S_RAMP" + n, ess and is_at("ramp_m" + n, "РУЧ") or all)
	warn = c
	var for_master := {}
	for k: String in c:
		_lamp(k, ess and c[k] or all)
		for_master[k] = 1.0 if c[k] else 0.0
	var was := _master
	var mc := master_caution(for_master, ess)
	if mc and not was: sounds.append("caution")
	_lamp("MASTER_CAUTION", mc and blink or all)
	_lamp("T_ARMED", ess and is_at("master_arm", "ГЛАВН") or all)
	_lamp("T_DAMP_OFF", ess and not damped or all)
	for k: String in ["R", "S", "A"]: _lamp("T_TR_" + k, ess and g and at("rud_trim") == 1 or all)
	_lamp("T_ARU", ess and is_at("aru_m", "АРУ АВТ") and ias < 450.0 or all)
	_lamp("T_HYD_EM", ess and is_at("em_pump", "ON") or all)
	_lamp("T_MODE1", all)
	_lamp("T_RDR_RDY", radar_t >= WARM or all)
	var home := to_place(air["base"])
	var beacon: bool = ess and not g and down and float(home[1]) < 1500.0 and float(air["agl"]) < 1500.0 and fmod(t, 0.3) < 0.15
	_lamp("T_MRK", beacon or all)
	_lamp("MARKER", beacon or all)
	# gear, flaps, brakes
	for k: String in ["NOSE", "LEFT", "RIGHT"]: _lamp("G_" + k, ess and down or all)
	var low_slow: bool = not g and ias < 380.0 and float(air["agl"]) < 1600.0 and float(air["fpm"]) < -250.0 and not down
	_lamp("GEAR_RED", ess and (float(air["gear"]) > 0.02 and not down or low_slow and blink) or all)
	var flap := float(air["flap"])
	for k: String in ["FLAP_TO", "FLAP_TO2"]: _lamp(k, ess and flap > 0.4 or all)
	for k: String in ["FLAP_LD", "FLAP_LD2"]: _lamp(k, ess and flap > 0.9 and not g or all)
	var slats: bool = flap > 0.1 or not g and float(air["alpha"]) > 8.7
	for k: String in ["SLAT_L", "SLAT_R"]: _lamp(k, ess and slats or all)
	for k: String in ["BRK_UP", "BRK_DN"]: _lamp(k, ess and float(air["air_brake"]) > 0.05 or all)
	# autopilot, platform, navigation
	_lamp("AF_DAMP", damped or all)
	for k: String in ["uvod", "stab_h", "ap", "traj", "again"]: _lamp("AF_" + k.to_upper(), ap == "af_" + k or all)
	_lamp("ADI_CAGE", conv and not level() or all)
	_lamp("S_NAV", conv and ready() or all)
	_lamp("S_FAST", conv and gyro > GYRO * 0.5 and not ready() or all)
	_lamp("S_PTO", ess and not is_at("pto", "ON") or all)
	_lamp("S_ARU", ess and held("t_aru") or all)
	_lamp("S_SOS", ess and held("t_sos") or all)
	_lamp("N_NEAR", conv and is_at("pw_nav", "ON") and float(home[1]) < 21000.0 or all)
	_lamp("N_CORR", conv and is_at("pw_nav", "ON") and ready() and float(home[1]) < 100000.0 or all)
	for k in range(1, 4):
		_lamp("WP_%d" % k, conv and stpt == k or all)
		_lamp("BC_%d" % k, conv and k == 1 and is_at("brg_src", "РСБН") or all)
	_lamp("NAV_RET", conv and stpt == 0 or all)
	_lamp("NAV_RST", all)
	_lamp("NAV_ZERO", conv and held("nav_zero") or all)
	# the rest
	_lamp("RA_LOW", radio_height() < bug() and not g and ess or all)
	_lamp("TK_P", all)
	_lamp("TK_KR", ess and kg > 2700.0 or all)
	_lamp("TK_3", ess and kg > 2100.0 or all)
	_lamp("TK_1", ess and kg > 1500.0 or all)
	_lamp("SUVP", ac and is_at("pw_suv", "ON") and held("t_suvp") or all)
	_lamp("VSK_OK", ac and is_at("pw_suv", "ON") and is_at("vsk", "ВСК") or all)
	_lamp("GD_KP", ac and radar_on() and is_at("gd_kd", "КП") or all)
	_lamp("GD_KD", ac and radar_on() and is_at("gd_kd", "КД") or all)
	_lamp("R862", ess and is_at("pw_radio", "ON") or all)
	_lamp("CLOSE_CAN", ess and not canopy_locked() or all)
	_threats(all)
	var dim := lerpf(0.35, 1.0, knob("lt_warn"))
	for k: String in lit:
		if lit[k] > 0.0: lit[k] = dim * lit[k]


## СПО-15 "Beryoza": lamps round a little aeroplane. Yellow for the radar that matters most, green for the others, its
## kind below, how loud it is in a ring, and the red one in the middle when it follows us.
func _threats(all: bool) -> void:
	var on := {}
	var bright := lerpf(0.3, 1.0, knob("spo_brt"))
	var test: bool = spo_t > 0.0 and is_at("spo_test", "КОНТР")
	if rwr_on and not test:
		var main := {}
		var score := -1.0
		for r: Dictionary in air["radars"]:
			var s := int(r["level"]) * 1.0e6 - float(to_place(r["pos"])[1])
			if main.is_empty() or s > score:
				main = r
				score = s
		for r: Dictionary in air["radars"]:
			var off := wrapf(float(to_place(r["pos"])[0]) - float(air["hdg"]), -180.0, 180.0)
			var near := 10
			for k: int in SECTORS:
				if absf(absf(off) - k) < absf(absf(off) - near): near = k
			on[("SPO_" if is_same(r, main) else "SPG_") + ("L" if off < 0.0 else "R") + str(near)] = true
		if not main.is_empty():
			on["SPT_" + ("F" if int(main["level"]) == RadarDefence.Level.SEARCH else KINDS.get(String(main["tag"]).to_upper(), "C"))] = true
			for k in range(1, clampi(roundi(15.0 * (1.0 - float(to_place(main["pos"])[1]) / RadarDefence.HEARD_AT)), 1, 15) + 1): on["SPP_%d" % k] = true
			on["SPO_LOCK"] = int(main["level"]) == RadarDefence.Level.LOCK and (not air["missile"] or fmod(t, 0.24) < 0.12)
			var higher := (main["pos"] as Vector3).y - (air["pos"] as Vector3).y
			on["SPO_UP"] = higher > -300.0
			on["SPO_DN"] = higher < 300.0
	var turn := int(t * 8.0)
	for k: String in lit:
		if not k.begins_with("SPO_") and not k.begins_with("SPG_") and not k.begins_with("SPP_") and not k.begins_with("SPT_"): continue
		var yes: bool = on.get(k, false) or all
		if test: yes = (turn + hash(k)) % 3 != 0
		lit[k] = bright if yes else 0.0
	_lamp("SPO_ON", rwr_on or all)
	_lamp("SPO_MUTE", spo_t > 0.0 and held("spo_mute") or all)


## AEKRAN: one message at a time. Its button goes on to the next.
func aekran() -> Array[String]:
	if not ess or aek_k == 0 and not running: return []
	if aek_t < TEST and not running: return ["САМО-", "КОНТРОЛЬ"]
	var all: Array = []
	var fire: Array = air["fire"]
	if fire[0]: all.append(["ПОЖАР", "ЛЕВ ДВ"])
	if fire[1]: all.append(["ПОЖАР", "ПРАВ ДВ"])
	if running:
		for k in 2:
			if not (engines[k] as PitTurbofan).driving(): all.append(["ОТКАЗ", ["ЛЕВ ДВ", "ПРАВ ДВ"][k]])
		if not hyd[0]: all.append(["ОБЩАЯ", "ГИДРО"])
		if not hyd[1]: all.append(["БУСТЕР", "ГИДРО"])
		if not ac: all.append(["ГЕНЕР", "ПЕРЕМ ТОКА"])
		if not damped: all.append(["ВКЛЮЧИ", "ДЕМПФЕР"])
		if not canopy_locked(): all.append(["ЗАКРОЙ", "ФОНАРЬ"])
	if float(air["fuel_kg"]) < LOW: all.append(["ЗАПАС ТОПЛ", "ПРОВЕРЬ"])
	if not air["on_ground"] and radio_height() < bug(): all.append(["ВЫСОТА", "ОПАСНАЯ"])
	if all.size() > _aek_seen: aek_k = maxi(aek_k, 1)
	_aek_seen = all.size()
	if all.is_empty() and running: return []
	if all.is_empty(): return ["ЭКРАН", "ГОТОВ"]
	var one: Array = all[(aek_k - 1) % all.size() if aek_k > 0 else 0]
	return [one[0], one[1]]


## The low range altimeter, metres, and the height its bug warns at.
func radio_height() -> float:
	if not ess: return 0.0
	return 15.0 if held("ra_test") else minf(float(air["agl"]) / 3.28084, 1000.0)


func bug() -> float:
	return knob("ra_set") * 1000.0


func aoa() -> float:
	return clampf(1.4 * float(air["alpha"]) + 2.0, -5.0, 30.0) if float(air["ias"]) > 60.0 else 0.0


# --- readings ---------------------------------------------------------------------------------------------
## The little pointers beside their scales are drawn by place: half the scale's length up is 1, down is -1.
func _mark(id: String, x: float) -> void:
	var it: Dictionary = items.get(id, {})
	if not it.has("slide_mm"): val[id] = x                       # a dial, or not in this cockpit
	else: val[id] = clampf(-PitModel.on_scale(it["cal"], x) * mark_mm * 0.001 / float(it["slide_mm"][1]), -1.0, 1.0)


func _readings(dt: float) -> void:
	var v := val
	var kg := float(air["fuel_kg"])
	v["displays"] = 1.0 if ess else 0.0
	v["stick"] = air["cyclic"]
	v["can_open"] = 0.0 if canopy_locked() else 1.0
	v["volt"] = volts
	for k in engines.size():
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		v["rpm" + n] = e.rpm if conv else 0.0
		follow("egt" + n, maxf(e.ftit, 200.0) if conv else 200.0, dt, 0.3)
		_mark("ramp" + n, ramps[k] if ess else 0.0)
	follow("fuel", kg / 1000.0 if ess else 0.0, dt, 0.5)
	var burn := 0.0
	for e: PitTurbofan in engines: burn += e.flow / LB / 3600.0
	var kmh := (air["vel"] as Vector3).length() * 3.6
	follow("range_km", clampf(maxf(kg - LOW, 0.0) / maxf(burn, 0.4) / 3600.0 * maxf(kmh, 750.0 if is_at("fu_opt", "ОПТ") else 0.0), 0.0, 9990.0) if ac and running else 0.0, dt, 2.0)
	# pressures. Compressed air for brakes, canopy and emergencies stays in its bottles.
	for one: Array in [["hyd_g", 210.0 if hyd[0] else 0.0], ["hyd_b", 210.0 if hyd[1] or is_at("em_pump", "ON") and ess else 0.0], ["air_m", 150.0], ["air_e", 60.0 if at("alt_gear") == 1 else 150.0]]:
		follow("_" + String(one[0]), one[1], dt, 0.7)
		_mark(one[0], v["_" + String(one[0])])
	var sealed: bool = canopy_locked() and running and at("air_lev") == 0 and at("decomp") == 0
	var km := float(air["alt"]) / KM_FT
	follow("_cab", minf(km, 2.0) + maxf(km - 2.0, 0.0) * 0.42 if sealed else km, dt, 3.0)
	_mark("cab_h", v["_cab"])
	_mark("cab_p", clampf((km - float(v["_cab"])) * 0.05, 0.0, 0.4))
	var o2 := is_at("o2_valve", "ОТКР")
	_mark("o2_q", 88.0 if o2 else 0.0)
	_mark("o2_flow", 0.9 if o2 and fmod(t, 4.0) < 1.7 else 0.1)
	var braking := (8.0 if brakes_set() else 0.0) if air["on_ground"] else 0.0
	follow("brk_l", braking, dt, 0.2)
	v["brk_r"] = v["brk_l"]
	# air data
	var m := float(air["alt"]) / 3.28084
	var tas := (air["vel"] as Vector3).length()
	v["ias_km"] = float(air["ias"]) * 1.852
	var shown_m := maxf(m + (knob("baro_set") - 0.5) * 300.0, 0.0)
	v["alt_m"] = fmod(shown_m, 1000.0)
	v["alt_km"] = floorf(shown_m / 1000.0)
	v["baro"] = roundf(760.0 + (knob("baro_set") - 0.5) * 27.0)
	v["tas"] = tas * 0.036
	v["mach10"] = tas / 33.8
	follow("vsi", clampf(float(air["fpm"]) * 0.00508, -200.0, 200.0), dt, 0.3)
	follow("aoa", aoa() if ess else -5.0, dt, 0.25)
	v["gmeter"] = clampf(float(air["g"]), -1.0, 9.0)
	v["ralt"] = radio_height()
	v["ra_bug"] = bug()
	# gyros
	var up := level()
	v["att_flag"] = 0.0 if up else 1.0
	v["hsi_flag"] = 0.0 if up else 1.0
	var settle := clampf(gyro / LEVEL, 0.0, 1.0) if conv else 0.0
	follow("c_pitch", lerpf(-18.0, float(air["pitch"]) + (knob("adi_trim") - 0.5) * 10.0, settle), dt, 0.05 if up else 1.0)
	v["c_roll"] = 0.0                                        # the band shows pitch alone, the little aeroplane banks
	follow("bank", lerpf(24.0, float(air["bank"]), settle), dt, 0.05 if up else 1.0)
	follow("turn", clampf(float(air["yaw_rate"]) / 3.0, -1.0, 1.0) if conv else 0.0, dt, 0.3)
	v["slip"] = float(air["slip"])
	v["mag_hdg"] = float(air["hdg"])
	if up: v["hsi_card"] = float(air["hdg"])
	# steering
	var card: float = v.get("hsi_card", 0.0)
	var home := to_place(air["base"])
	var to := to_place(goal())
	var tuned := beacon_on()
	_swing("hsi_brg", float(to[0] if is_at("brg_src", "РСБН") else home[0]) - card if tuned else 90.0, dt)
	_swing("hsi_crs", course - card, dt)
	v["course"] = fposmod(roundf(course), 360.0)
	v["way_km"] = minf(roundf(float(to[1]) / 1000.0), 999.0) if tuned else 0.0
	follow("steer", steer(float(to[0])) if up and tuned else 0.0, dt, 0.3)
	var slope := rad_to_deg(atan2(float(air["agl"]) / 3.28084, maxf(float(home[1]), 1.0)))
	follow("gs", clampf(2.7 - slope, -1.0, 1.0) if tuned and to_land() and float(home[1]) < 20000.0 else 0.0, dt, 0.3)
	v["nav_ch"] = 1000.0 + 37.0 * (at("nav_chk") + 1)
	v["ldg_ch"] = at("ldg_chk") + 1.0
	v["r_ch"] = float(at("r_ch"))
	v["fl_left"] = float(air["flares"]) if ess else 0.0
	v["clk_m"] = float(air["minute"])
	v["clk_h"] = fmod(float(air["hour"]), 12.0) + float(air["minute"]) / 60.0
	v["clk_s"] = fmod(stop_t if stop_on or stop_t > 0.0 else t, 60.0)


## A needle that turns the short way round.
func _swing(id: String, to: float, dt: float) -> void:
	var x: float = val.get(id, 0.0)
	val[id] = fposmod(x + wrapf(to - x, -180.0, 180.0) * (1.0 - exp(-dt / 0.15)), 360.0)


# --- light and sound ---------------------------------------------------------------------------------------
func circuits() -> Array:
	if not ess: return [0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0]
	return [0.0, knob("lt_inst"), knob("lt_panel"), knob("lt_con"), 0.0, 0.0, 0.0]


## Soviet cockpits of that time are lit red.
func lamp_tint() -> Vector3:
	return Vector3(1.0, 0.36, 0.24)


func flood() -> Vector3:
	return Vector3(1.0, 0.92, 0.82) * maxf(knob("lt_flood"), knob("lt_map") * 0.4) * (0.35 if ess else 0.0)


func hum() -> Dictionary:
	return {"apu": apu}
