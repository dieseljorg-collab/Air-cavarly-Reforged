class_name Su24Systems
extends PitSystems
## The Su-24M's cockpit (1988, Soviet lettering, metric), the pilot's seat at the left. Each engine has a small starting
## turbine of its own (ТС-21): fuel cocks and pumps open, throttle to МГ, one button, and the automatics do the rest. The
## computer (БЦВС) then needs the platform (ИКВ) to get ready. The computer moves the wings by speed. Order and numbers
## follow descriptions of the real aircraft where there are any; long waits are shortened.

const WARM := 7.0                         # seconds until the radars can send
const GYRO := 24.0                        # until the platform is ready
const LEVEL := 5.0                        # until it stands level
const SPO_WARM := 3.0
const CRANK := 32.0                       # % rpm the starting turbine turns its engine to
const LETS_GO := 50.0                     # % rpm where it leaves the engine alone
const LOW := 1500.0                       # kg
const SYSTEMS := ["pw_ikv", "pw_bcvs", "pw_sau", "pw_rls", "pw_kaira", "pw_rv", "pw_nav", "pw_radio", "pw_iff", "pw_wpn"]
const SECTORS := [10, 30, 50, 90, 180]
const KINDS := {"15": "A", "16": "A", "29": "A", "23": "E"}      # what the receiver calls a radar -> its lamp, else a missile battery
## What hangs on the eight pylons, from the port wing to the starboard one.
const STATIONS := ["Missile_8", "Missile_6", "Bomb_4", "Bomb_2", "Bomb_1", "Bomb_3", "Missile_5", "Missile_7"]
const SALVO := [1, 2, 4, 6]
const RADAR_KM := [10.0, 25.0, 75.0, 150.0]

var ess := false                          # battery or generator: the panel lives
var ac := false                           # a generator is on line
var conv := false                         # alternating current for the gyros, from a generator or the converter
var engines := [PitTurbofan.new(), PitTurbofan.new()]
var hyd := [false, false]
var turbine := [0.0, 0.0]                 # the starting turbines' speed, 0..1
var starting := [false, false]
var gyro := 0.0                           # seconds the platform has had
var radar_t := 0.0
var spo_t := 0.0
var tv_t := 0.0
var damped := false
var ap := ""                              # the autopilot's lit key
var stpt := 0                             # 0 = the base
var course := 0.0
var warn := {}
var stop_t := 0.0                         # the clock's stop watch
var stop_on := false
var volts := 0.0
var _cut := [true, true]
var _thr_was := [-0.2, -0.2]
var _sweep_was := 1.0
var _gear_seen := false
var _flaps_seen := 0
var _brake_seen := false
var _canopy_seen := false
var _canopy_was := 0
var _kind_was := 2
var _ag_was := 1
var _weapon_seen := ""
var _said := {}


func _init() -> void:
	share = [0.0, 0.0]
	bomb_run = [2, 0.0]
	air.merge({"chute": 0, "flap": 0.0, "flap_to": 0.0, "gear": 1.0, "gear_up": false, "g": 1.0, "air_brake": 0.0, "air_brake_to": 0.0, "canopy": 0.0, "canopy_to": false, "sweep": 0.0,
		"alpha": 0.0, "weapon": "gun", "gun": 500, "bombs_left": 4, "kh29_left": 2, "r60_left": 2, "bomb_time": 0.0, "stations": {}, "locked": false, "target_spot": Vector2.INF, "cyclic": Vector2.ZERO})
	for e: PitTurbofan in engines:                # the AL-21F-3, a turbojet
		e.light_at = 18.0; e.idle = 68.0; e.top = 100.0
		e.hot_idle = 420.0; e.hot_mil = 780.0
		e.oil_idle = 38.0; e.burn_idle = 2400.0; e.burn_mil = 14500.0; e.burn_ab = 32000.0


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Right console, front row. АККУМ, the battery with the red tip: up", "bat", 0, ""],
		["ПТС, the converter: up. The gyros get their current", "pts", 0, ""],
		["ГЕН ЛЕВ, the left generator: up", "gen1", 0, ""],
		["ГЕН ПРАВ, the right generator: up", "gen2", 0, ""],
		["Below it, two rows of systems. ИКВ, the platform: up", "pw_ikv", 0, ""],
		["БЦВС, the bombing computer: up", "pw_bcvs", 0, ""],
		["САУ, the flight control: up", "pw_sau", 0, ""],
		["РЛС, both radars: up", "pw_rls", 0, ""],
		["КАЙРА, the television camera: up", "pw_kaira", 0, ""],
		["РВ, the radar altimeters: up", "pw_rv", 0, ""],
		["РСБН, the beacon receiver: up", "pw_nav", 0, ""],
		["РАДИО: up", "pw_radio", 0, ""],
		["СУВ, the weapons' release system: up", "pw_wpn", 0, ""],
		["Middle panel. КОНТР ЛАМП: hold, every lamp must light", "lamp_test", 1, "did"],
		["Red window at the top, beside the sight: press it, it goes out", "mc", 1, "did"],
		["Left console, behind. КИСЛОРОД, the oxygen valve: ОТКР", "o2_valve", 1, ""],
		["Left wall. Canopy lever: ЗАКР", "canopy", 2, "shut"],
		["Canopy lever: ГЕРМ, it locks and seals", "canopy", 3, ""],
		["Between the seats. ЧЕКИ КРЕСЕЛ: pull your red pin", "seat_arm", 1, ""],
		["And the navigator's", "seat_arm2", 1, ""],
		["Left console, front. Fuel cock ЛЕВ, red guard: ОТКР", "fsov1", 0, ""],
		["Fuel cock ПРАВ: ОТКР", "fsov2", 0, ""],
		["НАСОС ЛЕВ, left fuel pump: up", "pump1", 0, ""],
		["НАСОС ПРАВ: up", "pump2", 0, ""],
		["АГР ЗАПУСК, main switch for starting: up", "start_main", 0, ""],
		["LEFT THROTTLE: tap it from СТОП to МГ, idle", "thr1", 0, ""],
		["ЗАПУСК ЛЕВ: press. The left engine starts by itself", "start_1", 1, "idle1"],
		["RIGHT THROTTLE: tap it to МГ", "thr2", 0, ""],
		["ЗАПУСК ПРАВ: press. Wait until it runs", "start_2", 1, "idle2"],
		["САУ box behind the throttles. ДЕМПФ: press, the damper steadies the aircraft", "af_damp", 1, "damp"],
		["Box under the sight. ЯРК knob: up, the glass lights", "hud_brt", 0.8, "hud"],
		["Low flying panel under it. КОНТР: hold, both height needles go to 15 m", "ra_test", 1, "did"],
		["Right console. ПВД, pitot heat: up", "pitot", 0, ""],
		["Navigator's side. СПО, the threat warner: up", "spo_on", 0, ""],
		["Radar screen. НАКАЛ: it warms up", "rdr_pwr", 1, "warm"],
		["Radar: ИЗЛ, it sends", "rdr_pwr", 0, ""],
		["Under the big screen. КАЙРА: press, the camera's picture comes", "kaira_on", 1, ""],
		["Wait for ИКВ ГОТОВ on the navigator's lamps: the platform is ready", "ikv_sel", 0, "gyro"],
		["Right console. АНО, navigation lights: 100 %", "nav_l", 0, ""],
		["Left console. ЗАКРЫЛКИ: ВЗЛ, flaps for take-off", "flaps", 1, ""],
		["Left of the box between your knees. ФАРЫ: РУЛЕЖ, taxi light", "ldg_lts", 1, ""],
		["Between your knees. ГЛАВНЫЙ, MASTER ARM: up", "master_arm", 0, ""],
		["Beside the throttles. СТОЯН ТОРМОЗ: ОТКЛ, the wheels are free", "pbrake", 0, ""]]


func ready_words() -> String:
	return "READY. POWER forward to roll, lift the nose at the speed shown."


func step_done(key: String) -> bool:
	match key:
		"idle1", "idle2": return _eng(key).lit and _eng(key).rpm > _eng(key).idle - 3.0
		"gyro": return ready()
		"hud": return knob("hud_brt") > 0.3
		"damp": return damped
		"warm": return radar_t >= WARM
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
	turbine = [0.0, 0.0]; starting = [false, false]
	gyro = 0.0; radar_t = 0.0; spo_t = 0.0; tv_t = 0.0; damped = false; ap = ""
	stpt = 0; stop_t = 0.0; stop_on = false
	_cut = [true, true]; _thr_was = [-0.2, -0.2]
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
	put("spd_brk", "ВЫП" if _brake_seen else "УБР")
	_canopy_seen = air["canopy_to"]
	put("canopy", "ОТКР" if _canopy_seen else "ГЕРМ")
	_canopy_was = at("canopy")
	_weapon_seen = ""
	course = float(air["hdg"])
	_said.clear(); _asked.clear(); warn.clear()


const FLYING := {"bat": "ON", "pts": "ON", "gen1": "ON", "gen2": "ON", "pw_ikv": "ON", "pw_bcvs": "ON", "pw_sau": "ON", "pw_rls": "ON", "pw_kaira": "ON", "pw_rv": "ON", "pw_nav": "ON", "pw_radio": "ON",
	"pw_iff": "ON", "pw_wpn": "ON", "o2_valve": "ОТКР", "canopy": "ГЕРМ", "seat_arm": "OUT", "seat_arm2": "OUT", "fsov1": "ОТКР", "fsov2": "ОТКР", "pump1": "ON", "pump2": "ON", "start_main": "ON",
	"pitot": "ON", "spo_on": "ON", "rdr_pwr": "ИЗЛ", "kaira_on": 1.0, "rec": "ON", "master_arm": "ГЛАВН", "pbrake": "ОТКЛ"}


func quick_start(speed: float) -> void:
	for id: String in FLYING: put(id, FLYING[id])
	if knob("hud_brt") < 0.3: put("hud_brt", 0.8)
	for k in 2:
		_cut[k] = false
		if (air["engine_ok"] as Array)[k]: (engines[k] as PitTurbofan).set_running(maxf(speed, 0.9))
	starting = [false, false]
	gyro = GYRO; radar_t = WARM; spo_t = SPO_WARM; tv_t = SPO_WARM; damped = true
	_canopy_was = at("canopy")
	if air["on_ground"] and air["canopy_to"]: asks.append("canopy_shut")
	if air["on_ground"] and float(air["flap_to"]) < 0.1 and not air["gear_up"]: asks.append("flaps_1")
	if air["night"]:
		for id: String in ["lt_inst", "lt_panel", "lt_con"]:
			if knob(id) < 0.1: put(id, 0.6)
		if knob("lt_warn") > 0.7: put("lt_warn", 0.4)
		if knob("tv_brt") > 0.6: put("tv_brt", 0.35)
		if knob("rdr_brt") > 0.6: put("rdr_brt", 0.4)


func quick_stop() -> void:
	_cut = [true, true]


func set_lights(yes: bool, _dark: bool) -> void:
	put("nav_l", "100%" if yes else "ОТКЛ")


func set_landing(yes: bool) -> void:
	put("ldg_lts", "ПОСАДКА" if yes else "УБРАНЫ")


func set_radar_jam(mode: String) -> void:
	put("rdrcm", {"auto": "АВТ", "manual": "РУЧН"}.get(mode, "ОТКЛ"))


func arm_flares(yes: bool) -> void:
	if yes: put("cm_prog", "АВТ")
	elif is_at("cm_prog", "АВТ"): put("cm_prog", "ПО 1")


func unsteady() -> String:
	return "ДЕМПФ, the damper, is off: you fly on the bare stick"


func fire_handle(e: int) -> String:
	return "fsov%d" % (e + 1)


func brakes_set() -> bool:
	return is_at("pbrake", "ВКЛ")


func note(id: String) -> String:
	match id:
		"can_jett", "can_em", "can_jett2": return "CANOPY JETTISON is blocked in this aircraft"
		"probe", "probe_em", "fu_prep": return "No tanker is about"
		"af_hor", "af_stab_h", "af_stab", "again", "round2": return "The flight controls hold height and bank by themselves while you hold the phone level"
		"sweep", "wing_em", "em_wing": return "The computer sweeps the wings: 16 degrees when slow, 69 when fast"
		"rud_trim": return "The trims stand in the middle by themselves"
		"tv_slew", "tv_track": return "The computer keeps the camera on the place where the bombs fall"
		"apa": return "No power truck stands here: use the battery"
		"x_valve": return "Both engines drink from all tanks anyway"
	return ""


func chute_tip() -> String:
	return "СБРОС, beside its cover, lets it go"


# --- fingers ----------------------------------------------------------------------------------------------
func press(id: String) -> void:
	match id:
		"mc": reset_master()
		"chute_off": _chute_off("" if ess else "СБРОС ПАРАШЮТА: no power. АККУМ first")
		"start_1", "start_2": _start_button(int(id.right(1)) - 1)
		"flare":
			if not ess: say("АСО: no power. АККУМ first")
			else:
				asks.append("flare")
				if is_at("cm_prog", "ПО 2"): asks.append("chaff")
		"fire_1", "fire_2":
			var n := id.right(1)
			put("fsov" + n, "ПЕРЕКР")
			_cut[int(n) - 1] = true
			if ess: asks.append("bottle")
		"af_damp":
			if damped: damped = false
			elif steadied(): damped = true
			else: say("ДЕМПФ: it needs САУ on, current and hydraulic pressure")
		"af_hor", "af_stab_h", "af_stab":
			if damped: ap = "" if ap == id else id
		"af_off":
			ap = ""
			put("mv_on", 0.0)
		"af_mv": put("mv_on", 0.0 if held("mv_on") else 1.0)
		"again", "round2":
			if damped: ap = "" if ap == "again" else "again"
		"wp_1", "wp_2", "wp_3", "wp_4", "wp_5": _go_to(int(id.right(1)))
		"ppm_1", "ppm_2", "ppm_3": _go_to(int(id.right(1)))
		"ppm_ro", "nav_opc": _go_to(99)
		"wp_6", "nav_ret", "aer_1", "aer_2", "aer_3", "aer_4", "rs_rst": stpt = 0
		"clk_l": stop_t = 0.0
		"clk_r": stop_on = not stop_on
		"em_stop": pass


func _go_to(n: int) -> void:
	if not ess: return
	stpt = mini(n, MapLayout.LANDING_ZONES.size())


## ЗАПУСК: the engine's own little turbine runs up and turns it.
func _start_button(k: int) -> void:
	var e: PitTurbofan = engines[k]
	var side: String = ["ЛЕВ", "ПРАВ"][k]
	if not ess: say("ЗАПУСК: no power. АККУМ first")
	elif not is_at("start_main", "ON"): say("ЗАПУСК: АГР ЗАПУСК, the main switch beside it, is off")
	elif e.rpm > LETS_GO or starting[k]: pass
	elif is_at("start_mode", "ЗАПУСК") and is_at("fsov%d" % (k + 1), "ПЕРЕКР"): say("ЗАПУСК %s: its fuel cock is shut. Red guard, front of the left console" % side)
	elif is_at("start_mode", "ЗАПУСК") and not is_at("pump%d" % (k + 1), "ON"): say("ЗАПУСК %s: its fuel pump is off" % side)
	elif is_at("start_mode", "ЗАПУСК") and _cut[k]: say("ЗАПУСК %s: first its throttle from СТОП to МГ" % side)
	else:
		starting[k] = true
		sounds.append("relay")


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_levers_follow()
	_starter(dt)
	_turbines(dt)
	_power(dt)
	_avionics(dt)
	_controls()
	_weapons_()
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
	if absf(float(sw.get("sweep", 1.0)) - _sweep_was) > 0.02 and not _said.has("sweep"):
		_said["sweep"] = true
		say(note("sweep"))
	_wings()


## The lever for the wings goes with them: full forward 16 degrees, right back 69.
func _wings() -> void:
	var x := 1.0 - clampf(float(air["sweep"]), 0.0, 1.0)
	if not is_equal_approx(float(sw.get("sweep", -1.0)), x): changed.append("sweep")
	sw["sweep"] = x
	_sweep_was = x


func _starter(dt: float) -> void:
	for k in 2:
		var e: PitTurbofan = engines[k]
		if starting[k] and (not ess or is_at("em_stop", "СТОП") or not is_at("start_main", "ON") or e.rpm > LETS_GO or not (air["engine_ok"] as Array)[k]
				or is_at("start_mode", "ПРОКР") and e.rpm > CRANK * 0.6): starting[k] = false
		turbine[k] = move_toward(turbine[k], 1.0 if starting[k] else 0.0, dt / (3.0 if starting[k] else 5.0))


func _turbines(dt: float) -> void:
	running = false
	for k in 2:
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		var ok: bool = (air["engine_ok"] as Array)[k]
		var fuel: bool = not _cut[k] and is_at("fsov" + n, "ОТКР") and ok and float(air["fuel_kg"]) > 0.0 and is_at("start_mode", "ЗАПУСК")
		if e.lit and not _cut[k] and is_at("fsov" + n, "ОТКР") and ok and float(air["fuel_kg"]) > 0.0: fuel = true
		if not e.lit and e.rpm < e.light_at: fuel = false                 # the starting automatics wait for the right speed
		if not e.lit and not e.hot and not starting[k] and air["on_ground"]: fuel = false       # only the starter's igniter lights it down here
		if e.step(dt, CRANK * float(turbine[k]) if starting[k] else 0.0, fuel, maxf(sw["thr" + n], 0.0), is_at("ab_off", "ВКЛ"), 0.0 if air["on_ground"] else float(air["ias"]), float(air["oat"])) == "light": sounds.append("light")
		share[k] = 1.0 if e.driving() else 0.0
		running = running or e.driving()


func _power(dt: float) -> void:
	var was := ac
	var turns := func(k: int, rpm: float) -> bool: return (engines[k] as PitTurbofan).rpm > rpm
	hyd = [turns.call(0, 20.0) and air["hyd"][0], turns.call(1, 20.0) and air["hyd"][1]]
	var gen := [is_at("gen1", "ON") and turns.call(0, 50.0), is_at("gen2", "ON") and turns.call(1, 50.0)]
	ac = gen[0] or gen[1]
	ess = is_at("bat", "ON") or ac
	dc = ess
	conv = ac or ess and is_at("pts", "ON")
	volts = lerpf(volts, (28.5 if ac else (22.5 if starting[0] or starting[1] else 25.0)) if ess else 0.0, 1.0 - exp(-dt * 6.0))
	if ac and not was: sounds.append("relay")


func steadied() -> bool:
	return conv and is_at("pw_sau", "ON") and (hyd[0] or hyd[1] or is_at("em_pump", "ON"))


func ready() -> bool:
	return gyro >= GYRO


func level() -> bool:
	return conv and gyro >= LEVEL


func _avionics(dt: float) -> void:
	var still: bool = air["on_ground"] and (air["vel"] as Vector3).length() < 1.0
	if not conv or not is_at("pw_ikv", "ON"): gyro = 0.0
	elif held("adi_cage"): gyro = maxf(gyro, LEVEL)
	elif not ready() and (still or gyro < LEVEL): gyro += dt
	radar_t = minf(radar_t + dt, WARM) if ac and is_at("pw_rls", "ON") and not is_at("rdr_pwr", "ОТКЛ") else 0.0
	spo_t = minf(spo_t + dt, SPO_WARM) if ess and is_at("spo_on", "ON") else 0.0
	tv_t = minf(tv_t + dt, SPO_WARM) if ac and is_at("pw_kaira", "ON") and held("kaira_on") else 0.0
	rwr_on = spo_t >= SPO_WARM
	flares_auto = is_at("cm_prog", "АВТ")
	radar_jam = "off" if not ac or is_at("rdrcm", "ОТКЛ") else ("manual" if is_at("rdrcm", "РУЧН") else "auto")
	if stop_on: stop_t += dt
	if held("hsi_crsk") or is_at("crs_auto", "РУЧН"): course = 360.0 * knob("hsi_crsk")
	elif level(): course = float(to_place(goal())[0])
	if stpt > 0 and ac and not air["on_ground"] and float(to_place(goal())[1]) < 700.0: stpt = (stpt + 1) % (MapLayout.LANDING_ZONES.size() + 1)


func _controls() -> void:
	if not steadied(): damped = false
	if not damped: ap = ""
	stab_ok = damped
	boost = 1.0 if hyd[0] and hyd[1] else (0.85 if hyd[0] or hyd[1] else (0.6 if is_at("em_pump", "ON") else 0.4))
	if brakes_set() and running and maxf(sw["thr1"], sw["thr2"]) > 0.25: put("pbrake", "ОТКЛ")
	var oil: bool = hyd[0] or hyd[1]
	var up: bool = air["gear_up"]
	var spare := at("alt_gear") == 1 and up                  # compressed air, down only
	_lever("gear", 0 if up else 1, 0 if _gear_seen else 1, "gear", "" if oil or spare or at("gear") == 0 and air["on_ground"] else "ШАССИ: no hydraulic pressure. Pull АВАР ШАССИ, then put the lever down")
	_gear_seen = up
	var flap := roundi(float(air["flap_to"]) * 2.0)
	_lever("flaps", flap, _flaps_seen, "flaps_%d" % at("flaps"), "" if oil or at("em_flap") == 1 else "ЗАКРЫЛКИ: no hydraulic pressure. ЗАКРЫЛ АВАР, under its red cover, moves them")
	_flaps_seen = flap
	var braking := float(air["air_brake_to"]) > 0.5
	_lever("spd_brk", int(braking), int(_brake_seen), "air_brake", "" if oil else "ВОЗД ТОРМОЗ: no hydraulic pressure")
	_brake_seen = braking
	_chute_handle("chute")
	_canopy()
	for id: String in ["can_jett", "can_jett2"]:
		if at(id) == 1: put(id, "IN")
	nav_lights = ess and not is_at("nav_l", "ОТКЛ")
	landing_light = ess and not is_at("ldg_lts", "УБРАНЫ")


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
	# the weapon knob and the game's own button go together
	var w := String(air["weapon"])
	if w != _weapon_seen:
		if w == "gun": put("w_kind", "ПУШКА")
		elif w == "bomb": put("w_kind", "АВБ")
		elif w in ["kh29", "r60"]:
			put("w_kind", "УР")
			put("w_ag", "ЗЕМЛЯ" if w == "kh29" else "ВОЗДУХ")
		_weapon_seen = w
	elif at("w_kind") != _kind_was or is_at("w_kind", "УР") and at("w_ag") != _ag_was:
		if is_at("w_kind", "АВБ"): asks.append("pick_bomb")
		elif is_at("w_kind", "ПУШКА"): asks.append("pick_gun")
		elif is_at("w_kind", "УР"): asks.append("pick_kh29" if is_at("w_ag", "ЗЕМЛЯ") else "pick_r60")
		elif not is_at("w_kind", "ОТКЛ"): say("НРС, rockets: none are hung on this aircraft")
	_kind_was = at("w_kind")
	_ag_was = at("w_ag")
	# how many bombs, and how far apart on the ground
	var tas := maxf((air["vel"] as Vector3).length(), 80.0)
	var n: int = SALVO[at("w_salvo")]
	bomb_run = [n, float(String(items["w_step"]["pos"][at("w_step")])) / tas if n > 1 else 0.0]
	bombs_dud = is_at("w_fuse", "НЕ ВЗР")
	var why := ""
	if not ac or not is_at("pw_wpn", "ON"): why = "WEAPONS: NO POWER"
	elif not is_at("master_arm", "ГЛАВН"): why = "MASTER ARM"
	elif float(air["gear"]) > 0.98: why = "GEAR IS DOWN"
	elif is_at("w_kind", "ОТКЛ") or is_at("w_kind", "НРС"): why = "WEAPON KNOB: АВБ, ПУШКА OR УР"
	no_guns = why
	no_missiles = why
	no_bombs = why
	if is_at("w_jett", "СБРОС"):
		if not _said.has("jett"):
			_said["jett"] = true
			if not ess: say("АВАР СБРОС: no power")
			elif air["on_ground"]: say("АВАР СБРОС: locked on the ground")
			else: asks.append("jettison")
	else: _said.erase("jett")


# --- what the displays and the glass ask --------------------------------------------------------------------
func radar_on() -> bool:
	return radar_t >= WARM and is_at("rdr_pwr", "ИЗЛ")


func radar_km() -> float:
	return RADAR_KM[at("rdr_km")]


## The terrain radar РПО looks at the ground ahead: МВ leads over the hills.
func low_on() -> bool:
	return radar_on() and level() and is_at("pw_bcvs", "ON") and held("mv_on") and not air["on_ground"]


## The height over the ground that МВ keeps, metres.
func clearance() -> float:
	return [100.0, 200.0, 300.0, 400.0, 600.0][at("echelon")]


## The head-up display's brightness, 0 = dark.
func hud_light() -> float:
	if not ac or knob("hud_brt") < 0.03: return 0.0
	return 0.45 + 0.55 * knob("hud_brt")


## What it shows (Su24Hud paints it).
func hud_modes() -> Dictionary:
	var to := to_place(goal())
	return {"fencer": true, "level": level() and is_at("pw_bcvs", "ON"), "test": is_at("hud_mode", "ПТПС"), "grid": is_at("hud_grid", "СЕТКА"), "km": float(to[1]) / 1000.0, "steer": steer(float(to[0])),
		"gs": float(val.get("gs", 0.0)), "landing": is_at("landing", "ПОСАДКА"), "low": low_on(), "hills": is_at("hud_mode", "РПО") and radar_on(), "hills_brt": knob("hud_tf"), "clear": clearance(),
		"armed": no_bombs == "", "time": float(air.get("bomb_time", 0.0))}


## Where the way leads: the base, or one of the points.
func goal() -> Vector3:
	if stpt <= 0 or stpt > MapLayout.LANDING_ZONES.size() or is_at("landing", "ПОСАДКА"): return air["base"]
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
	var kmh := float(air["ias"]) * 1.852
	var w := String(air["weapon"])
	var bomb := w == "bomb"
	var left := int(air["bombs_left"])
	var home := to_place(air["base"])
	var flap := float(air["flap"])
	var sweep := float(air["sweep"])
	var agl := radio_height()
	var alpha := aoa()
	# the red windows call the master warning
	var c := {"C_FUEL": kg < LOW, "C_SERV": kg < 700.0, "C_PTS": not is_at("pts", "ON"), "C_BAT": not is_at("bat", "ON"), "C_CANOPY": not canopy_locked(), "C_O2": not is_at("o2_valve", "ОТКР"),
		"C_DAMP": not damped, "C_WING": sweep > 0.3 and kmh < 420.0 and not g, "C_CHECK": not g and kmh < 420.0 and float(air["agl"]) < 1600.0 and float(air["fpm"]) < -250.0 and not down,
		"C_HYD_1": not hyd[0], "C_HYD_2": not hyd[1]}
	for k in 2:
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		var burns := bool((air["fire"] as Array)[k])
		c["C_FIRE_" + n] = burns
		c["C_OIL_" + n] = e.oil < 8.0
		c["C_HOT_" + n] = e.lit and bool((air["engine_hurt"] as Array)[k])
		c["C_GEN_" + n] = not is_at("gen" + n, "ON") or e.rpm < 50.0
		_lamp("FB_" + n, ess and burns and blink or all)
		_lamp("SS_" + n, ess and starting[k] or all)
		_lamp("ST_" + n, ess and starting[k] or all)
		_lamp("AB_" + n, ess and e.lit and is_at("ab_off", "ВКЛ") and sw["thr" + n] > PitTurbofan.MIL and e.rpm > e.top - 5.0 or all)
		_lamp("IN_" + n, ess and (is_at("intake_" + ["l", "r"][k], "РУЧН") or g) or all)
		_lamp("ICE_" + n, all)
		_lamp("C_PUMP_" + n, ess and not is_at("pump" + n, "ON") or all)
	warn = c
	var for_master := {}
	for k: String in c:
		_lamp(k, ess and c[k] or all)
		for_master[k] = 1.0 if c[k] else 0.0
	var was := _master
	var mc := master_caution(for_master, ess)
	if mc and not was: sounds.append("caution")
	_lamp("MASTER", mc and blink or all)
	# the rest of the block: limits, systems, green ones
	var air_ok := not g and ess
	for one: Array in [["C_BRAKE", brakes_set()], ["C_ALPHA", air_ok and alpha > 21.0 and blink], ["C_LOAD", air_ok and float(air["g"]) > 6.0], ["C_ROLL", air_ok and absf(float(air["bank"])) > 75.0],
			["C_DIVE", air_ok and _sinks()], ["C_LOW", air_ok and agl < bug()], ["C_FAST", air_ok and (down or flap > 0.1) and kmh > 550.0], ["C_PLAT", not ready()], ["C_BCVS", not is_at("pw_bcvs", "ON")],
			["C_RADAR", radar_t < WARM], ["C_RPO", not radar_on()], ["C_WARNER", not rwr_on], ["C_PITOT", not is_at("pitot", "ON")], ["C_TV", tv_t < SPO_WARM], ["C_RADIO", not is_at("pw_radio", "ON")],
			["C_G_READY", ready() and damped and running and canopy_locked()], ["C_G_CHAN", flares_auto], ["C_G_ARM", is_at("master_arm", "ГЛАВН")], ["C_G_BOMB", no_bombs == "" and bomb and left > 0], ["C_G_JAM", radar_jam != "off"],
			["C_G_STAB", ap != ""], ["C_G_BEAC", _tuned() and float(home[1]) < 150000.0], ["C_G_MARK", air_ok and down and float(home[1]) < 1500.0 and agl < 450.0 and fmod(t, 0.3) < 0.15], ["C_G_TAKE", g and flap > 0.4 and flap < 0.9 and sweep < 0.05], ["C_G_SWEEP", hyd[0] or hyd[1]],
			["N_PLAT_OK", ready()], ["N_BCVS_OK", conv and is_at("pw_bcvs", "ON")], ["N_RDR_OK", radar_t >= WARM], ["N_TV_OK", tv_t >= SPO_WARM], ["N_NAV_B", _tuned() and float(home[1]) < 150000.0], ["N_NAV_N", stpt > 0],
			["N_WPN_B", bomb], ["N_WPN_G", w == "gun"], ["N_SER", at("w_salvo") > 1], ["N_DUD", bombs_dud],
			["M_FIRE", c["C_FIRE_1"] or c["C_FIRE_2"]], ["M_MISS", air["missile"] and rwr_on and blink], ["M_LOCK", rwr_on and _locked_on()], ["M_LOWF", kg < LOW], ["M_JAM", radar_jam != "off"], ["M_FLARE", flares_auto], ["M_ALT", air_ok and agl < bug()], ["M_TIME", _falls_soon()],
			["Z_LZ_ON", tv_t >= SPO_WARM and is_at("lz_pwr", "ON")], ["Z_LZ_KM", tv_t >= SPO_WARM and is_at("lz_pwr", "ON") and bomb], ["Z_LZ_RDY", tv_t >= SPO_WARM], ["Z_LZ_TGT", tv_t >= SPO_WARM and bomb and left > 0], ["Z_LZ_L", int(air["flares"]) > 0], ["Z_LZ_R", int(air["flares"]) > 1]]:
		_lamp(one[0], ess and bool(one[1]) or all)
	_lamp("AP_OFF", ess and not damped or all)
	# gear, flaps, slats, trims
	for k: String in ["G_NOSE", "G_LEFT", "G_RIGHT"]: _lamp(k, ess and down or all)
	_lamp("GEAR_RED", ess and (float(air["gear"]) > 0.02 and not down or c["C_CHECK"] and blink) or all)
	_lamp("FLAP_TO", ess and flap > 0.4 or all)
	_lamp("FLAP_LD", ess and flap > 0.9 or all)
	var slats: bool = flap > 0.1 or not g and float(air["alpha"]) > 9.0
	_lamp("SLAT_OUT", ess and slats or all)
	_lamp("SLATS_IN", ess and not slats or all)
	_lamp("BRK_OUT", ess and float(air["air_brake"]) > 0.05 or all)
	for k: String in ["TR_P", "TR_R", "TR_S"]: _lamp(k, ess and g or all)
	_lamp("TR_Y", ess and at("rud_trim") == 1 or all)
	_lamp("IN_A", ess and is_at("intake_l", "АВТ") and is_at("intake_r", "АВТ") or all)
	_lamp("ICE_H", ess and is_at("ice", "ON") or all)
	# low flying, landing, going round
	var landing := is_at("landing", "ПОСАДКА")
	_lamp("L_IKV", level() or all)
	_lamp("L_LEFT", ess and level() or all)
	_lamp("L_ILS", ess and landing and float(home[1]) < 40000.0 or all)
	_lamp("L_MV", low_on() or all)
	_lamp("AF_AGAIN", ap == "again" or all)
	_lamp("L_ROUND", ap == "again" or all)
	_lamp("AF_DAMP", damped or all)
	for k: String in ["hor", "stab_h", "stab"]: _lamp("AF_" + k.to_upper(), ap == "af_" + k or all)
	_lamp("AF_MV", low_on() or all)
	_lamp("AF_OFF", ess and ap == "" and not low_on() or all)
	_lamp("ADI_CAGE", conv and not level() or all)
	_lamp("RA_LOW", agl < bug() and not g and ess or all)
	# refuelling
	_lamp("L_FULL", ess and kg > float(air["fuel_full"]) * 0.98 or all)
	_lamp("PR_IN", ess or all)
	for k: String in ["PR_OUT", "FU_RUN"]: _lamp(k, all)
	# weapons
	_lamp("A_ZALV", ess and at("w_salvo") > 0 and bomb or all)
	_lamp("A_VC", ess and is_at("w_ag", "ВОЗДУХ") or all)
	_lamp("A_VO", ess and is_at("w_ag", "ЗЕМЛЯ") or all)
	_lamp("A_LOCK1", tv_t >= SPO_WARM and bomb or all)
	_lamp("A_LOCK2", tv_t >= SPO_WARM and bomb and is_at("lz_pwr", "ON") or all)
	_lamp("A_LOCK3", radar_on() and bomb or all)
	_lamp("A_LOCK4", ess and is_at("pw_bcvs", "ON") and bomb and float(air.get("bomb_time", 0.0)) > 0.0 or all)
	_lamp("A_TIME", ess and _falls_soon() or all)
	_lamp("A_RED", ess and air_ok and _sinks() and blink or all)
	_lamp("A_OP", hud_light() > 0.0 and level() or all)
	_lamp("W_AIR", ess and is_at("w_ag", "ВОЗДУХ") or all)
	_lamp("W_GND", ess and is_at("w_ag", "ЗЕМЛЯ") or all)
	_lamp("W_ARM", ess and is_at("master_arm", "ГЛАВН") or all)
	_lamp("W_RDY", ess and no_bombs == "" and (left if bomb else int(air["gun"] if w == "gun" else air.get(w + "_left", 0))) > 0 or all)
	var hung: Dictionary = air["stations"]
	for k in range(1, 9):
		var there: bool = bool(hung.get("Su24_" + STATIONS[k - 1], false)) if not hung.is_empty() else true
		_lamp("BM_%d" % k, ess and there or all)
	# navigation
	_lamp("N_WORK", conv and is_at("pw_bcvs", "ON") and ready() or all)
	_lamp("N_BARO", ess or all)
	_lamp("L_RKL", conv and ready() or all)
	_lamp("STR_BOX", ess and (starting[0] or starting[1]) or all)
	_lamp("X_OPEN", ess and is_at("x_valve", "ОТКР") or ess and is_at("x_test", "КОНТР") or all)
	_lamp("R_RDY", radar_t >= WARM or all)
	_lamp("R_TX", radar_on() or all)
	_lamp("R_KA", _tuned() and held("rs_test") or all)
	_lamp("R_KD", _tuned() and held("rs_test") or all)
	_lamp("R_CORR", _tuned() and ready() and float(home[1]) < 150000.0 or all)
	_lamp("R_NEAR", _tuned() and float(home[1]) < 40000.0 or all)
	for k in range(1, 5): _lamp("K_AER_%d" % k, _tuned() and k == 1 and stpt == 0 or all)
	for k in range(1, 4): _lamp("K_PPM_%d" % k, ess and stpt == k and stpt < MapLayout.LANDING_ZONES.size() or all)
	_lamp("K_PPM_RO", ess and stpt > 0 and stpt == MapLayout.LANDING_ZONES.size() or all)
	_lamp("K_NAV_RET", ess and stpt == 0 or all)
	_lamp("K_RS_RST", all)
	_threats(all)
	var dim := lerpf(0.35, 1.0, knob("lt_warn"))
	for k: String in lit:
		if lit[k] > 0.0: lit[k] = dim * lit[k]


func _tuned() -> bool:
	return conv and is_at("pw_nav", "ON")


func _locked_on() -> bool:
	return (air["radars"] as Array).any(func(r: Dictionary) -> bool: return int(r["level"]) == RadarDefence.Level.LOCK)


func _falls_soon() -> bool:
	return String(air["weapon"]) == "bomb" and int(air["bombs_left"]) > 0 and float(air.get("bomb_time", 0.0)) > 0.0 and float(air.get("bomb_time", 0.0)) < 10.0


## The ground comes up within six seconds.
func _sinks() -> bool:
	return float(air["fpm"]) < -1500.0 and float(air["agl"]) < -float(air["fpm"]) / 10.0


## СПО-15 "Beryoza": lamps round a little aeroplane. Yellow for the radar that matters most, green for the others, its
## kind below, how loud it is in a row, and the red one in the middle when it follows us.
func _threats(all: bool) -> void:
	var on := {}
	var bright := lerpf(0.3, 1.0, knob("spo_brt"))
	if rwr_on:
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
			for k in range(1, clampi(roundi(10.0 * (1.0 - float(to_place(main["pos"])[1]) / RadarDefence.HEARD_AT)), 1, 10) + 1): on["SPP_%d" % k] = true
			on["SPO_LOCK"] = int(main["level"]) == RadarDefence.Level.LOCK and (not air["missile"] or fmod(t, 0.24) < 0.12)
	for k: String in lit:
		if not k.begins_with("SPO_") and not k.begins_with("SPG_") and not k.begins_with("SPP_") and not k.begins_with("SPT_"): continue
		var yes: bool = on.get(k, false) or all
		lit[k] = bright if yes else 0.0


## The radar altimeters, metres, and the height their mark warns at.
func radio_height() -> float:
	if not ess or not is_at("pw_rv", "ON"): return 0.0
	return 15.0 if held("ra_test") else minf(float(air["agl"]) / 3.28084, 1500.0)


func bug() -> float:
	return knob("ra_set") * 1000.0


func aoa() -> float:
	return clampf(1.2 * float(air["alpha"]) + 1.0, -5.0, 30.0) if float(air["ias"]) > 60.0 else 0.0


# --- readings ---------------------------------------------------------------------------------------------
## The little pointers beside their scales are drawn by place: half the scale's length up is 1, down is -1.
func _mark(id: String, x: float) -> void:
	var it: Dictionary = items[id]
	val[id] = clampf(-PitModel.on_scale(it["cal"], x) * 0.0011 / float(it["slide_mm"][1]), -1.0, 1.0)


func _readings(dt: float) -> void:
	var v := val
	var kg := float(air["fuel_kg"])
	v["displays"] = 1.0 if ess else 0.0
	v["stick"] = air["cyclic"]
	v["can_open"] = 0.0 if canopy_locked() else 1.0
	v["volt"] = volts
	for k in 2:
		var e: PitTurbofan = engines[k]
		var n := str(k + 1)
		v["rpm" + n] = e.rpm if ess else 0.0
		follow("egt" + n, maxf(e.ftit, 100.0) if ess else 100.0, dt, 0.3)
		follow("_hyd" + n, 210.0 if hyd[k] or k == 1 and ess and is_at("em_pump", "ON") else 0.0, dt, 0.7)
		_mark("hyd_" + n, v["_hyd" + n])
	follow("fuel", kg / 1000.0 if ess else 0.0, dt, 0.5)
	follow("serv", minf(kg / 1000.0, 2.6) if ess else 0.0, dt, 0.5)
	var o2 := is_at("o2_valve", "ОТКР")
	_mark("o2_q", 88.0 if o2 else 0.0)
	_mark("o2_flow", 0.9 if o2 and fmod(t, 4.0) < 1.7 else 0.1)
	var sealed: bool = canopy_locked() and running and is_at("cab_air", "ВКЛ") and at("decomp") == 0
	var km := float(air["alt"]) / KM_FT
	follow("cab_p", minf(km, 2.0) + maxf(km - 2.0, 0.0) * 0.42 if sealed else km, dt, 3.0)
	v["air_i"] = 90.0 if at("alt_gear") == 1 else 150.0
	follow("brk_l", (95.0 if brakes_set() else 0.0) if air["on_ground"] else 0.0, dt, 0.2)
	v["brk_r"] = v["brk_l"]
	# air data
	var m := float(air["alt"]) / 3.28084
	var tas := (air["vel"] as Vector3).length()
	v["ias_km"] = float(air["ias"]) * 1.852
	var shown_m := maxf(m + (knob("baro_set") - 0.5) * 300.0, 0.0)
	v["alt_m"] = fmod(shown_m, 1000.0)
	v["alt_km"] = floorf(shown_m / 1000.0)
	v["baro"] = roundf(760.0 + (knob("baro_set") - 0.5) * 27.0)
	v["mach"] = maxf(tas / 338.0, 0.5)
	follow("vsi", clampf(float(air["fpm"]) * 0.00508, -200.0, 200.0), dt, 0.3)
	follow("aoa", aoa() if ess else -5.0, dt, 0.25)
	v["gmeter"] = clampf(float(air["g"]), -2.0, 8.0)
	v["ralt"] = radio_height()
	v["ra_bug"] = bug()
	v["sweep_i"] = lerpf(16.0, 69.0, clampf(float(air["sweep"]), 0.0, 1.0))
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
	_mark("slip_v", float(air["slip"]))
	v["mag_hdg"] = float(air["hdg"])
	if up: v["hsi_card"] = float(air["hdg"])
	# steering
	var card: float = v.get("hsi_card", 0.0)
	var home := to_place(air["base"])
	var to := to_place(goal())
	var tuned := _tuned()
	_swing("hsi_brg", float(to[0] if is_at("brg_src", "РСБН") else home[0]) - card if tuned else 90.0, dt)
	_swing("hsi_crs", course - card, dt)
	v["way_km"] = minf(roundf(float(to[1]) / 1000.0), 999.0) if tuned else 0.0
	follow("steer", steer(float(to[0])) if up and tuned else 0.0, dt, 0.3)
	var agl := float(air["agl"]) / 3.28084
	var gs := 0.0
	if low_on(): gs = clampf((clearance() - agl) * 0.004 - float(air["fpm"]) * 0.0002, -1.0, 1.0)
	elif tuned and is_at("landing", "ПОСАДКА") and float(home[1]) < 20000.0: gs = clampf(2.7 - rad_to_deg(atan2(agl, maxf(float(home[1]), 1.0))), -1.0, 1.0)
	follow("gs", gs, dt, 0.3)
	# the computer's red numbers
	var live: bool = conv and is_at("pw_bcvs", "ON")
	var a := -1.0
	var b := -1.0
	if live:
		match at("pns_show"):
			0:
				a = roundf(minf(float(to[1]) / 1000.0, 9999.0))
				b = fposmod(roundf(float(to[0])), 360.0)
			1:
				var gone := Vector2((air["vel"] as Vector3).x, (air["vel"] as Vector3).z).length()
				a = roundf(gone * 3.6)
				var left := minf(float(to[1]) / maxf(gone, 40.0), 5999.0)
				b = floorf(left / 60.0) * 100.0 + floorf(fmod(left, 60.0))
			2:
				a = roundf(absf((air["pos"] as Vector3).z) / 10.0)
				b = roundf(minf(absf((air["pos"] as Vector3).x) / 10.0, 9999.0))
	if held("lamp_test") and ess:
		a = 88888.0
		b = 8888.0
	v["nav_a"] = a
	v["nav_b"] = b
	v["nav_ch"] = 11200.0 + 160.0 * at("nav_chk")
	v["ldg_ch"] = 10810.0 + 20.0 * at("ldg_chk")
	v["r_ch"] = float(at("r_ch"))
	v["r2"] = 100.0 * at("r2_ch") + 10.0 * at("r2_ch2") + at("r2_ch3")
	# stores
	var bomb := String(air["weapon"]) == "bomb"
	v["st_type"] = float(at("w_kind"))
	v["st_left"] = float(air["bombs_left"]) if bomb else float(air.get(String(air["weapon"]) + "_left", 0))
	v["st_res"] = float(SALVO[at("w_salvo")])
	v["gun_left"] = float(air["gun"]) if ess else 0.0
	v["bombs_left"] = float(air["bombs_left"]) if ess else 0.0
	v["cm_left"] = float(air["flares"]) if ess else 0.0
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
	return Vector3(1.0, 0.45, 0.32) * maxf(knob("lt_flood"), knob("lt_map") * 0.4) * (0.35 if ess else 0.0)


func hum() -> Dictionary:
	return {"apu": maxf(turbine[0], turbine[1])}
