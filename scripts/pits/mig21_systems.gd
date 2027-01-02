class_name MiG21Systems
extends MiG29Systems
## The MiG-21SM's cockpit: one R-13-300, metric, Soviet lettering. What it shares with the later MiG (platform, course
## dial, throttle, little pointers) comes from there. Its own: no wire frames, every switch is thrown by hand; two levers
## for the canopy (shut, then sealed); an electric starter; the sight's own little switches choose the weapon, and there
## is no master arm; a round radar tube; four lamps that say where a radar looks from; a fuel gauge in litres and a cone
## in the intake. Order after the flight manual and DCS's way of naming; long waits are shortened.

const AWAKE := 12.0                       # seconds until the gyros stand
const LITRE := 0.78                       # kg
const AWAY := 38.0                        # % rpm where the starter lets go
const GENERATES := 35.0
const MACHINE := ["inv1", "inv2", "bat", "gen_dc", "gen_ac", "pump1", "pump3", "pumpr", "gyro1", "gyro2", "pw_fire", "pw_radio", "pw_rec", "pw_ark", "pw_rv", "pw_rsbn", "pw_kpp", "pw_ksi",
	"pw_sau", "pw_saut", "pw_trim", "pw_nas", "pw_cone", "pw_sod", "pvd_main", "pvd_side", "bat_heat"]
const ARMS := ["pw_ss", "pw_12", "pw_34", "pw_launch", "pw_gun", "pw_asp", "pw_fkp", "pw_srzo"]
const BREAKERS := ["az_brk", "az_gear", "az_sig", "az_cone", "az_jett", "az_heat", "az_lamp", "az_sus", "az_spo", "az_eng", "az_cab", "az_chute"]
const SETTINGS := {"apu_pw": "OFF", "start_sel": "ЗАПУСК", "o2_valve": "ОТКР", "canopy": "ЗАКР", "seal": "ГЕРМ", "seat_arm": "OUT", "pbrake": "ВЫКЛ", "spo_on": "СПО", "rdr_pwr": "ИЗЛУЧ",
	"cabin_air": "ОТКР", "relight": "ОТКЛ"}
const MODES := ["pm_cont", "pm_imp", "pm_pas", "pm_met", "pm_iff", "pm_low"]
const BUGS := [0.0, 50.0, 100.0, 150.0, 200.0, 250.0, 300.0, 400.0]

var _cover_was := false
var cone_from := 1.5                      # Mach where the intake's cone begins to move out
var low_l := 450.0                        # litres: the lamp "so much is left", and the last tank's
var last_l := 300.0
var modes := {}                           # the radar's keys that are lit
var fields := 1                           # the radio compass's channel
var _arm_was := ""
var _course_was := 0.0
var _out_said := false


func _init() -> void:
	super()
	share = [0.0]
	engines.resize(1)
	air.merge({"gun": 200, "r60_left": 2, "bombs_left": 2, "stations": {}, "target_km": 0.0}, true)
	var e: PitTurbofan = engines[0]           # the R-13-300
	e.light_at = 14.0; e.idle = 50.0; e.top = 100.0
	e.hot_idle = 420.0; e.hot_mil = 700.0
	e.oil_idle = 30.0; e.burn_idle = 1300.0; e.burn_mil = 8600.0; e.burn_ab = 21000.0


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Right wall, behind. ПО-750 № 1, the first converter: up", "inv1", 0, ""],
		["ПО-750 № 2, the second converter: up", "inv2", 0, ""],
		["ОБОГРЕВ АККУМ, battery heat: up", "bat_heat", 0, ""],
		["Right console. АККУМ, the battery: up. The cockpit wakes up", "bat", 0, ""],
		["ГЕНЕР =, the direct current generator: up", "gen_dc", 0, ""],
		["Right wall. КОНТРОЛЬ, above: hold, every lamp must light", "lamp_test", 1, "did"],
		["Left wall. ПОЖАР, the fire warning: up", "pw_fire", 0, ""],
		["Right wall. РАДИО: up", "pw_radio", 0, ""],
		["САМОПИСЕЦ, the flight recorder: up", "pw_rec", 0, ""],
		["Right console. НАСОС 3 ГР, fuel pump: up", "pump3", 0, ""],
		["НАСОС 1 ГР, fuel pump: up", "pump1", 0, ""],
		["НАСОС РАСХОД, the pump that feeds the engine: up", "pumpr", 0, ""],
		["Left wall. ТОРМОЗ П.К. holds the nose wheel. АГРЕГАТ ЗАПУСКА, power for the starter: up", "apu_pw", 0, ""],
		["Left wall, behind. ЗАПУСК ДВИГ: ЗАПУСК, a real start", "start_sel", 0, ""],
		["THROTTLE: tap it over the stop to МГ, idle", "thr1", 0, ""],
		["Left wall, behind. ЗАПУСК НА ЗЕМЛЕ: press. The starter turns the engine", "gnd_start", 1, "idle1"],
		["АГРЕГАТ ЗАПУСКА: down again", "apu_pw", 1, ""],
		["Right console. ГЕНЕР ~, the alternating current generator: up", "gen_ac", 0, ""],
		["ГИРОДАТЧИК ОСН, the main gyro: up", "gyro1", 0, ""],
		["ГИРОДАТЧИК ЗАПАСН, the second gyro: up", "gyro2", 0, ""],
		["Right wall. КПП, the horizon: up", "pw_kpp", 0, ""],
		["КСИ, the compass: up", "pw_ksi", 0, ""],
		["АРК, the radio compass: up", "pw_ark", 0, ""],
		["РВ, the radar altimeter: up", "pw_rv", 0, ""],
		["РСБН, the beacon set: up", "pw_rsbn", 0, ""],
		["САУ, the dampers and the autopilot: up", "pw_sau", 0, ""],
		["САУ ТАНГАЖ, their pitch channel: up", "pw_saut", 0, "damp"],
		["ТРИММ ЭФФЕКТ, the trim: up", "pw_trim", 0, ""],
		["НАСОСН СТАНЦ, the spare hydraulic pump: up", "pw_nas", 0, ""],
		["КОНУС, the cone in the intake: up", "pw_cone", 0, ""],
		["СОД, the transponder: up", "pw_sod", 0, ""],
		["СПО-10, the radar warner: up", "spo_on", 0, ""],
		["Wait until АРРЕТИР goes out, then hold СОГЛАС КСИ: the compass agrees", "ksi_sync", 1, "sync"],
		["Left wall, in front. The red canopy lever: ЗАКР, it shuts and locks", "canopy", 1, "shut"],
		["The dark lever behind it: ГЕРМ, the cockpit holds its pressure", "seal", 1, ""],
		["Left console. ВЕНТИЛЬ О2, the oxygen valve: ОТКР", "o2_valve", 1, ""],
		["Right console. ЧЕКА КРЕСЛА: pull the red pin out, the seat is armed", "seat_arm", 1, ""],
		["Pedestal. ОБОГРЕВ ПВД, pitot heat: up", "pvd_main", 0, ""],
		["Right wall, weapons. ОБОГРЕВ СС, the missiles' seekers: up", "pw_ss", 0, ""],
		["ПИТАНИЕ 1-2, power for the bombs: up", "pw_12", 0, ""],
		["ПИТАНИЕ 3-4, power for the R-60s: up", "pw_34", 0, ""],
		["ПУСК РС, the missiles may leave: up", "pw_launch", 0, ""],
		["ПУШКА, the gun: up", "pw_gun", 0, ""],
		["ПРИЦЕЛ, the sight: up", "pw_asp", 0, ""],
		["СРЗО, tells friends who you are: up", "pw_srzo", 0, ""],
		["Sight. ЯРК knob: up, the rings light in the glass", "hud_brt", 0.8, "hud"],
		["Right wall, radar. ПОДГОТ: it warms up", "rdr_pwr", 1, "warm"],
		["Radar: ИЗЛУЧ, it sends", "rdr_pwr", 0, ""],
		["Left console. ЗАКРЫЛКИ, ВЗЛЕТ: flaps for take-off", "fl_to", 1, "flaps"],
		["Right wall. АНО, navigation lights: ПОЛН", "nav_l", 3, ""],
		["Left wall. ФАРЫ: РУЛЕН, taxi light", "ldg_lts", 1, ""],
		["Main panel, top left. ТОРМОЗ П.К.: ВЫКЛ, the wheels are free", "pbrake", 1, ""]]


func step_done(key: String) -> bool:
	match key:
		"sync": return ready() and held("ksi_sync")
	return super(key)


func step_note(key: String) -> String:
	if key == "sync": return "   %d s" % ceili(AWAKE - gyro) if gyro > 0.0 and not ready() else ""
	return super(key)


func cold() -> void:
	super()
	_canopy_seen = air["canopy_to"]
	put("canopy", "ОТКР" if _canopy_seen else "ЗАКР")
	_canopy_was = at("canopy")
	modes.clear(); fields = 1; _arm_was = chosen(); _course_was = knob("hsi_crsk"); _out_said = false


func quick_start(speed: float) -> void:
	for id: String in MACHINE + ARMS + BREAKERS: put(id, "ON")
	for id: String in SETTINGS: put(id, SETTINGS[id])
	if knob("hud_brt") < 0.3: put("hud_brt", 0.8)
	_cut[0] = false
	if (air["engine_ok"] as Array)[0]: (engines[0] as PitTurbofan).set_running(maxf(speed, 0.9))
	apu_on = false; crank = -1; queue.clear()
	gyro = GYRO; spo_t = SPO_WARM; radar_t = WARM; damped = true; _out_said = false
	_canopy_was = at("canopy")
	if air["on_ground"] and air["canopy_to"]: asks.append("canopy_shut")
	if air["on_ground"] and float(air["flap_to"]) < 0.1 and not air["gear_up"]: asks.append("flaps_1")
	if air["night"]:
		for id: String in ["lt_inst", "lt_panel", "lt_con"]:
			if knob(id) < 0.1: put(id, 0.5)
		put("lt_day", "НОЧЬ")


func set_lights(yes: bool, _dark: bool) -> void:
	put("nav_l", "ПОЛН" if yes else "ВЫКЛ")


func set_landing(yes: bool) -> void:
	put("ldg_lts", "ПОСАД" if yes else "УБРАНЫ")


func arm_flares(_yes: bool) -> void:
	pass


func unsteady() -> String:
	return "САУ, the dampers, are off: you fly on the bare stick"


func fire_handle(_e: int) -> String:
	return "pw_fire_handle"                   # it has none: the throttle shuts the fuel


func fire_first() -> String:
	return "" if _cut[0] else "thr1"


func note(id: String) -> String:
	match id:
		"can_jett": return "CANOPY JETTISON is blocked in this aircraft"
		"em_fire": return "The emergency launch is blocked in this aircraft"
		"em_tank": return "No tanks are carried under the wings"
		"destruct": return "This switch is blocked in this aircraft"
		"reload_1", "reload_2", "reload_3": return "The gun has not jammed"
		"air_gnd", "ss_rns": return "It turns along with the weapon you pick at the sight"
		"rud_trim": return "The trims stand in the middle by themselves"
		"suit_v", "cab_heat": return "The cockpit's air follows it"
	return ""


func _chute_no() -> String:
	return "" if ess and on("az_chute") else "ТОРМ ПАРАШЮТ: no power. АККУМ and its breaker first"


func chute_tip() -> String:
	return "СБРОС ПАРАШ, under the cover on the left, lets it go"


# --- fingers ----------------------------------------------------------------------------------------------
func press(id: String) -> void:
	match id:
		"gnd_start": _start_button()
		"fl_dn": _flap(2)
		"fl_to": _flap(1)
		"fl_up": _flap(0)
		"af_stab", "af_dir", "af_land":
			if damped: ap = "" if ap == id else id
			else: say("САУ: its two switches on the right wall and hydraulic pressure first")
		"af_off": ap = ""
		"jett_in": _throw_off()
		"jett_out":
			if int(air["r60_left"]) > 0: say("АВАР СБРОС: the R-60s' rails stay on the aircraft")
			else: say("АВАР СБРОС: nothing hangs on the outer pylons")
		"pm_rst": modes.clear()
		"ark_1", "ark_2", "ark_3", "ark_4", "ark_5", "ark_6", "ark_7", "ark_8", "ark_9":
			var k := int(id.right(1))
			if k - 1 > MapLayout.LANDING_ZONES.size(): say("АРК %d: no beacon is stored there. 1 is the base" % k)
			else:
				fields = k
				stpt = k - 1
				put("brg_src", "АРК")
		_:
			if MODES.has(id):
				if radar_t > 0.0: modes[id] = not modes.get(id, false)
			else: super(id)


func _flap(to: int) -> void:
	if not ess or not on("az_gear"): say("ЗАКРЫЛКИ: no power")
	elif not hyd[0]: say("ЗАКРЫЛКИ: no pressure in the main hydraulic system")
	else: asks.append("flaps_%d" % to)


func _throw_off() -> void:
	if not ess or not on("az_jett"): say("АВАР СБРОС: no power")
	elif int(air["bombs_left"]) <= 0: say("АВАР СБРОС: nothing hangs on the inner pylons")
	elif air["on_ground"]: say("АВАР СБРОС: not on the ground")
	else: asks.append("jettison")


func _start_button() -> void:
	if not ess: say("ЗАПУСК: no power. АККУМ first")
	elif not on("apu_pw") or not on("az_eng"): say("ЗАПУСК: the starter has no power. АГРЕГАТ ЗАПУСКА up")
	elif not on("pumpr"): say("ЗАПУСК: no fuel pressure. НАСОС РАСХОДНОГО БАКА up")
	elif crank >= 0 or not queue.is_empty() or (engines[0] as PitTurbofan).rpm >= AWAY: pass
	elif is_at("start_sel", "ЗАПУСК") and _cut[0]: say("ЗАПУСК: first the throttle over the stop to МГ, idle")
	else:
		cooling = is_at("start_sel", "ПРОКР")
		queue.append(0)
		apu_on = true
		sounds.append("relay")


# --- every moment ------------------------------------------------------------------------------------------
func _frames() -> void:
	pass


## The electric starter: the button sets it going, it lets go by itself.
func _starter(dt: float) -> void:
	if not ess or not on("apu_pw"): apu_on = false
	apu = move_toward(apu, 1.0 if apu_on else 0.0, dt / (1.5 if apu_on else 3.0))
	if not apu_on:
		crank = -1
		queue.clear()
		return
	var e: PitTurbofan = engines[0]
	if crank == 0 and (e.rpm > AWAY or cooling and e.rpm > CRANK * 0.6 or not (air["engine_ok"] as Array)[0]):
		crank = -1
		apu_on = false
	elif crank < 0 and apu > 0.95: crank = queue.pop_front() if not queue.is_empty() else -1


func _turbines(dt: float) -> void:
	var e: PitTurbofan = engines[0]
	var ground: bool = air["on_ground"]
	var fuel: bool = not _cut[0] and (air["engine_ok"] as Array)[0] and float(air["fuel_kg"]) > 0.0 and not (cooling and crank == 0)
	var was := e.lit
	if not e.lit and e.rpm < e.light_at: fuel = false                     # the starting automatics wait for the right speed
	if not e.lit and not e.hot and crank != 0 and ground: fuel = false            # only the starter's igniter lights it down here,
	if not e.lit and not ground and crank != 0 and not (is_at("relight", "ЗАП") and ess): fuel = false        # and up there its own switch
	if e.step(dt, CRANK * apu if crank == 0 else 0.0, fuel, maxf(sw["thr1"], 0.0), is_at("ab_off", "ВКЛ"), 0.0 if ground else float(air["ias"]), float(air["oat"])) == "light": sounds.append("light")
	if was and not e.lit and not ground and (air["engine_ok"] as Array)[0] and float(air["fuel_kg"]) > 0.0 and not _out_said:
		_out_said = true
		say("The engine went out. Throttle to МГ, then ЗАПУСК В ВОЗДУХЕ, left wall")
	elif e.lit: _out_said = false
	running = e.driving()
	share[0] = 1.0 if running else 0.0


func _power(dt: float) -> void:
	var was := ac
	var rpm: float = (engines[0] as PitTurbofan).rpm
	hyd = [rpm > 20.0 and air["hyd"][0], rpm > 20.0 and air["hyd"][1]]
	var direct: bool = on("gen_dc") and rpm > GENERATES
	ac = on("gen_ac") and rpm > GENERATES
	ess = on("bat") or direct
	dc = ess
	conv = ac or ess and (on("inv1") or on("inv2") or on("em_gen"))
	volts = lerpf(volts, (28.5 if direct else (21.5 if crank >= 0 else 24.5)) if ess else 0.0, 1.0 - exp(-dt * 6.0))
	if ac and not was: sounds.append("relay")


func spare_pump() -> bool:
	return ess and on("pw_nas")


func steadied() -> bool:
	return conv and on("pw_sau") and on("pw_saut") and (hyd[0] or hyd[1] or spare_pump())


func ready() -> bool:
	return gyro >= AWAKE


func level() -> bool:
	return super() and on("pw_kpp")


func to_land() -> bool:
	return is_at("rs_mode", "ПОСАД")


func by_beacon() -> bool:
	return is_at("brg_src", "РСБН")


func beacon_on() -> bool:
	return conv and on("pw_rsbn" if by_beacon() else "pw_ark")


## РСБН leads to the base's beacon, the radio compass to the one whose button is lit.
func goal() -> Vector3:
	return air["base"] if by_beacon() else super()


func mach() -> float:
	return (air["vel"] as Vector3).length() / 338.0


func _avionics(dt: float) -> void:
	if not conv or not on("gyro1") and not on("gyro2"): gyro = 0.0
	else: gyro = minf(gyro + dt * (3.0 if held("adi_cage") else 1.0), GYRO)
	radar_t = minf(radar_t + dt, WARM) if ac and not is_at("rdr_pwr", "ВЫКЛ") else 0.0
	if radar_t <= 0.0: modes.clear()
	spo_t = minf(spo_t + dt, SPO_WARM) if ess and on("az_spo") and is_at("spo_on", "СПО") else 0.0
	rwr_on = spo_t >= SPO_WARM
	if stop_on: stop_t += dt
	if not is_equal_approx(knob("hsi_crsk"), _course_was):
		_course_was = knob("hsi_crsk")
		course = 360.0 * _course_was
	elif level() and _course_was <= 0.01: course = float(to_place(goal())[0])


func _controls() -> void:
	damped = steadied()
	if not damped: ap = ""
	stab_ok = damped
	boost = 1.0 if hyd[0] and hyd[1] else (0.85 if hyd[0] or hyd[1] else (0.6 if spare_pump() else 0.4))
	if brakes_set() and running and sw["thr1"] > 0.25: put("pbrake", "ВЫКЛ")
	toe_brakes = at("em_brk") == 1 and air["on_ground"]
	var up: bool = air["gear_up"]
	var spare := at("alt_gear") == 1 and up                  # compressed air, down only
	var no := ""
	if at("gear") == (1 if up else 0):                                # a finger has moved it
		if is_at("gear_lock", "ЗАКР"): no = "ШАССИ: the lever is locked. ЗАЩЕЛКА up first"
		elif not spare and (not ess or not on("az_gear")): no = "ШАССИ: no power"
		elif not spare and not hyd[0]: no = "ШАССИ: no pressure in the main system. Pull АВАР ШАССИ, then put the lever down"
	_lever("gear", 0 if up else 1, 0 if _gear_seen else 1, "gear", no)
	_gear_seen = up
	var braking := float(air["air_brake_to"]) > 0.5
	_lever("spd_brk", int(braking), int(_brake_seen), "air_brake", "ТОРМОЗ ЩИТКИ: no power" if not ess or not on("az_brk") else ("" if hyd[0] else "ТОРМОЗ ЩИТКИ: no pressure in the main system"))
	_brake_seen = braking
	_chute_cover()
	_canopy()
	if at("can_jett") == 1:
		put("can_jett", "IN")
		say(note("can_jett"))
	nav_lights = ess and on("az_sig") and not is_at("nav_l", "ВЫКЛ")
	landing_light = ess and not is_at("ldg_lts", "УБРАНЫ")


## The button that lets the brake parachute go sits under a cover: opened, it is pressed.
func _chute_cover() -> void:
	if at("chute_off") == 1 and not _cover_was: _chute_off(_chute_no())
	elif _cover_was and int(air["chute"]) == 0: put("chute_off", 0.0)
	_cover_was = at("chute_off") == 1


## Two levers: the red one moves and locks it, the dark one behind it blows the seal up. Both work on compressed air.
func _canopy() -> void:
	var open: bool = air["canopy_to"]
	var now := at("canopy")
	if open != _canopy_seen: put("canopy", "ОТКР" if open else "ЗАКР")       # from the MENU
	elif now != _canopy_was:
		if now == 0 and not air["on_ground"]:
			say("ФОНАРЬ: not in flight")
			put("canopy", "ЗАКР")
		elif now == 0: asks.append("canopy_open")
		elif open: asks.append("canopy_shut")
	if is_at("seal", "ГЕРМ") and not canopy_locked():
		if is_at("canopy", "ОТКР"): put("seal", "ОТКР")                      # the seal lets go before it opens
		elif float(air["canopy"]) > 0.3 and not asks.has("canopy_shut"):
			say("ГЕРМЕТИЗАЦИЯ: let the canopy close first")
			put("seal", "ОТКР")
	_canopy_was = at("canopy")
	_canopy_seen = true if asks.has("canopy_open") else (false if asks.has("canopy_shut") else open)


func canopy_locked() -> bool:
	return is_at("canopy", "ЗАКР") and float(air["canopy"]) < 0.02


func sealed() -> bool:
	return canopy_locked() and is_at("seal", "ГЕРМ") and is_at("cabin_air", "ОТКР") and on("az_cab") and running


## What the sight's switches stand on.
func chosen() -> String:
	if is_at("asp_bomb", "Б"): return "bomb"
	return "gun" if is_at("asp_gun", "ПУШ") else "r60"


func _weapons_() -> void:
	# the sight's switches and the game's own button go together, the ones on the shelf turn along
	var w := String(air["weapon"])
	if w != _weapon_seen:
		put("asp_bomb", "Б" if w == "bomb" else "С")
		if w != "bomb": put("asp_gun", "ПУШ" if w == "gun" else "РС")
		_turn_along(w)
		_weapon_seen = w
	elif chosen() != _arm_was:
		asks.append("pick_" + chosen())
		_turn_along(chosen())
	_arm_was = chosen()
	var gear := "GEAR IS DOWN" if float(air["gear"]) > 0.98 else ""
	no_guns = "" if ac and on("pw_gun") and on("pw_asp") else "WEAPONS: NO POWER (ПУШКА, ПРИЦЕЛ)"
	if no_guns == "": no_guns = gear
	no_missiles = "" if ac and on("pw_34") and on("pw_ss") and on("pw_launch") else "R-60: NO POWER (ОБОГРЕВ СС, ПИТАНИЕ 3-4, ПУСК РС)"
	no_bombs = "" if ess and on("pw_12") else "BOMBS: NO POWER (ПИТАНИЕ 1-2)"
	if no_bombs == "": no_bombs = gear
	if no_bombs == "" and at("wsel") > 2: no_bombs = "BOMBS: turn ВАРИАНТ to Б 1-2"
	bomb_run = [2 if at("wsel") == 0 else 1, 0.0]
	bombs_from = [at("wsel")] if at("wsel") in [1, 2] and not asks.has("jettison") else []
	bombs_dud = is_at("tact", "ВКЛ")
	# the fire bottle; the throttle has to shut the fuel off first
	var now := at("fire_ext")
	if now == 0 and _fire_was == 1:
		if not _cut[0]: say("ПОЖАР: first the throttle back over the stop, СТОП")
		elif ess: asks.append("bottle")
	_fire_was = now


func _turn_along(w: String) -> void:
	put("air_gnd", "ЗЕМЛЯ" if w == "bomb" else "ВОЗДУХ")
	put("ss_rns", {"r60": "СС", "gun": "РНС"}.get(w, "НЕЙТР"))
	if w == "r60": put("wsel", "СС")
	elif w == "bomb" and at("wsel") > 2: put("wsel", "Б 1-2")


func radar_on() -> bool:
	return radar_t >= WARM and is_at("rdr_pwr", "ИЗЛУЧ")


# --- what the glasses ask ------------------------------------------------------------------------------------
func hud_light() -> float:
	if not ac or not on("pw_asp") or knob("hud_brt") < 0.03: return 0.0
	return 0.45 + 0.55 * knob("hud_brt")


## What the sight shows (MiG21Hud paints it).
func hud_modes() -> Dictionary:
	return {"fishbed": true, "net": knob("net_brt"), "aims": is_at("asp_gyro", "ГИРО"), "drop": knob("asp_vert"), "base": at("hud_base"), "km": target_km()}


## The distance the radar measures, or the grip's fixed one.
func target_km() -> float:
	if is_at("asp_auto", "РУЧ") or not radar_on(): return 0.0
	return float(air["target_km"])


# --- lamps ------------------------------------------------------------------------------------------------
func _lamps() -> void:
	var g: bool = air["on_ground"]
	var litres := float(air["fuel_kg"]) / LITRE
	var full := maxf(float(air["fuel_full"]) / LITRE, 1.0)
	var gear := float(air["gear"])
	var down := gear > 0.98
	var up := gear < 0.02
	var all := ess and held("lamp_test")
	var tab := ess and on("az_lamp")                                       # the board of signal lamps
	var sus := ess and on("az_sus")
	var blink := fmod(t, 0.5) < 0.25
	var ias := float(air["ias"]) * 1.852
	var fpm := float(air["fpm"])
	var e: PitTurbofan = engines[0]
	var low_slow: bool = not g and ias < 420.0 and float(air["agl"]) < 1600.0 and fpm < -250.0 and not down
	var low: bool = not g and conv and on("pw_rv") and radio_height() < bug()
	var home := to_place(air["base"])
	# the red ones call the master warning
	var c := {"T_FIRE": bool((air["fire"] as Array)[0]) and on("pw_fire"), "T_GENP": not on("gen_dc") or e.rpm < GENERATES, "T_GENX": not ac, "T_HYB": not hyd[1], "T_HYO": not hyd[0],
		"T_RES": litres < last_l, "F_450": litres < low_l, "T_CAN": not canopy_locked(), "T_OIL": e.oil < 8.0}
	warn = c
	var for_master := {}
	for k: String in c:
		_lamp(k, tab and c[k] or all)
		for_master[k] = 1.0 if c[k] else 0.0
	var was := _master
	var mc := master_caution(for_master, tab)
	if mc and not was: sounds.append("caution")
	_lamp("MASTER_CAUTION", mc and blink or all)
	_lamp("T_IGN", tab and crank == 0 and not cooling or all)
	_lamp("T_AB", tab and e.lit and is_at("ab_off", "ВКЛ") and sw["thr1"] > PitTurbofan.MIL and e.rpm > e.top - 5.0 or all)
	_lamp("T_NOZ", tab and e.lit and (e.nozzle > 50.0 or is_at("noz_em", "ВКЛ")) or all)
	_lamp("F_TANK", tab and litres < full * 0.8 or all)                       # the one under the belly goes first
	_lamp("W_TANK", sus and litres < full * 0.8 or all)
	_lamp("F_3", tab and litres < full * 0.6 or all)
	_lamp("F_1", tab and litres < full * 0.35 or all)
	_lamp("T_G", ess and float(air["g"]) > 7.0 or all)
	_lamp("ARR", conv and on("pw_kpp") and not ready() or all)
	_lamp("T4_CONE", ess and float(val.get("cone_i", 0.0)) > 3.0 or all)
	_lamp("T4_ARU", ess and float(val.get("aru", 400.0)) < 460.0 or all)
	_lamp("T4_TRIM", ess and on("pw_trim") and at("rud_trim") == 1 or all)
	var beacon: bool = ess and not g and is_at("mpp", "БЛИЖН") and float(home[1]) < 1500.0 and float(air["agl"]) < 2000.0 and fmod(t, 0.3) < 0.15
	_lamp("T4_MRK", beacon or all)
	_lamp("MARKER", beacon or all)
	_lamp("RA_LOW", low or all)
	# gear, flaps, brakes
	var sig := ess and on("az_sig")
	for k: String in ["NOSE", "LEFT", "RIGHT"]:
		_lamp("G_" + k, sig and down or all)
		_lamp("GR_" + k, sig and up or all)
	_lamp("GEAR_RED", sig and (low_slow and blink or not down and not up) or all)
	_lamp("FLAP_LD", sig and float(air["flap"]) > 0.05 or all)
	_lamp("BRK_UP", sig and float(air["air_brake"]) > 0.05 or all)
	# autopilot and beacons
	_lamp("SAU_ON", damped or all)
	for k: String in ["dir", "land", "stab"]: _lamp("AF_" + k.to_upper(), ap == "af_" + k or all)
	var heard: bool = conv and on("pw_rsbn") and float(home[1]) < 250000.0
	_lamp("K_AZ", heard or all)
	_lamp("K_DME", heard or all)
	for k in range(1, 10): _lamp("ARK_%d" % k, ess and on("pw_ark") and fields == k or all)
	# radar
	_lamp("RD_RDY", radar_t >= WARM or all)
	_lamp("RD_LOW", radar_t > 0.0 and not is_at("rdr_low", "ВЫКЛ") or all)
	_lamp("RD_BEAM", radar_t > 0.0 and is_at("rdr_beam", "ЗАХВ") or all)
	for k: String in MODES: _lamp(k.to_upper(), modes.get(k, false) or all)
	_lamp("PM_TEST", radar_t > 0.0 and held("pm_test") or all)
	_lamp("PM_RST", radar_t > 0.0 and held("pm_rst") or all)
	var who := ess and on("pw_srzo")
	_lamp("SRZO_1", who or all)
	_lamp("SRZO_2", who and held("ident") or all)
	_lamp("SRZO_3", who and conv or all)
	# what hangs where, and may it leave
	var hangs: Dictionary = air["stations"]
	var b1: bool = hangs.get("MiG21_Bomb_1", int(air["bombs_left"]) > 0)
	var b2: bool = hangs.get("MiG21_Bomb_2", int(air["bombs_left"]) > 1)
	var m1: bool = hangs.get("MiG21_Missile_3", int(air["r60_left"]) > 1)
	var m2: bool = hangs.get("MiG21_Missile_4", int(air["r60_left"]) > 0)
	_lamp("W_B1", sus and on("pw_12") and b1 or all)
	_lamp("W_B2", sus and on("pw_12") and b2 or all)
	_lamp("W_M1", sus and on("pw_34") and m1 or all)
	_lamp("W_M2", sus and on("pw_34") and m2 or all)
	_lamp("W_GUN", sus and on("pw_gun") and int(air["gun"]) > 0 or all)
	var w := String(air["weapon"])
	_lamp("P_1", sus and (w == "bomb" and on("pw_12") and b1 and at("wsel") in [0, 1] or w == "r60" and on("pw_34") and m1) or all)
	_lamp("P_2", sus and (w == "bomb" and on("pw_12") and b2 and at("wsel") in [0, 2] or w == "r60" and on("pw_34") and m2) or all)
	var hears: bool = w == "r60" and no_missiles == "" and bool(air["locked"]) and int(air["r60_left"]) > 0
	_lamp("P_SS", hears or all)
	_lamp("ASP_RDY", ac and hears and on("pw_asp") or all)
	var fit: bool = {"gun": no_guns == "" and int(air["gun"]) > 0, "r60": no_missiles == "" and int(air["r60_left"]) > 0, "bomb": no_bombs == "" and int(air["bombs_left"]) > 0}.get(w, false)
	_lamp("L_RDY", fit or all)
	var dive: bool = ess and not g and not down and fpm < -1500.0 and float(air["agl"]) / (-fpm / 60.0) < 5.0
	var close: bool = dive or ess and w == "r60" and bool(air["locked"]) and float(air["target_km"]) > 0.0 and float(air["target_km"]) < 0.3
	for k: String in ["BREAK_L", "BREAK_R"]: _lamp(k, close and blink or all)
	for k: String in ["CUE_L", "CUE_R"]: _lamp(k, (close and blink or not close and hears) or all)
	_lamp("O2_BR", is_at("o2_valve", "ОТКР") and fmod(t, 4.0) < 1.7 or all)
	_threats(all)
	for k: String in lit:
		if lit[k] > 0.0: lit[k] = dim() * lit[k]


## How bright the signal lamps are.
func dim() -> float:
	return lerpf(0.35, 1.0, knob("lt_warn")) * (0.5 if is_at("lt_day", "НОЧЬ") else 1.0)


## СПО-10: four lamps, one for each quarter. They blink while a radar only searches, and stay lit once it follows us.
func _threats(all: bool) -> void:
	var to := {}
	var test: bool = spo_t > 0.0 and is_at("spo_test", "КОНТР")
	if rwr_on and not test:
		for r: Dictionary in air["radars"]:
			var off := wrapf(float(to_place(r["pos"])[0]) - float(air["hdg"]), -180.0, 180.0)
			var k := ("F" if absf(off) < 90.0 else "R") + ("L" if off < 0.0 else "R")
			var lock := int(r["level"]) == RadarDefence.Level.LOCK
			to[k] = to.get(k, false) or (lock and (not air["missile"] or fmod(t, 0.24) < 0.12)) or not lock and fmod(t, 1.0) < 0.3
	var turn := int(t * 4.0) % 4
	for k in 4:
		var n: String = ["FL", "FR", "RR", "RL"][k]
		_lamp("SPO_" + n, (turn == k if test else bool(to.get(n, false))) or all)


## The low range altimeter goes to 600 m.
func radio_height() -> float:
	return minf(float(air["agl"]) / 3.28084, 600.0) if conv and on("pw_rv") else 0.0


func bug() -> float:
	return BUGS[at("ra_set")]


func aoa() -> float:
	return clampf(1.4 * float(air["alpha"]) + 2.0, -10.0, 35.0) if float(air["ias"]) > 60.0 else 0.0


# --- readings ---------------------------------------------------------------------------------------------
func _readings(dt: float) -> void:
	var bearing: float = val.get("hsi_brg", 90.0)
	var card: float = val.get("hsi_card", 0.0)
	super(dt)
	var v := val
	var e: PitTurbofan = engines[0]
	var g: bool = air["on_ground"]
	var gauges: bool = ess and on("az_eng")
	# engine and fuel
	follow("rpm_hp", e.rpm if gauges else 0.0, dt, 0.2)
	follow("rpm_lp", (e.rpm * 1.3 - 30.0 if e.rpm > 50.0 else e.rpm * 0.7) if gauges else 0.0, dt, 0.2)
	follow("egt", maxf(e.ftit, 300.0) if gauges else 300.0, dt, 0.3)
	follow("oil_p", e.oil * 0.1 if gauges else 0.0, dt, 0.3)
	follow("fuel_l", float(air["fuel_kg"]) / LITRE / 1000.0 if ess else 0.0, dt, 0.5)
	follow("amp", 4.4 if on("gen_dc") and running else 3.9, dt, 4.0)
	# pressures
	var spare := spare_pump()
	v["hyd_g"] = follow("_hyd_g21", 210.0 if hyd[0] else 0.0, dt, 0.7)
	v["hyd_b"] = follow("_hyd_b21", 210.0 if hyd[1] else (180.0 if spare else 0.0), dt, 0.7)
	follow("air_p", 12.5, dt, 1.0)
	v["air_e"] = follow("_air_e21", 5.0 if at("alt_gear") == 1 or at("em_brk") == 1 else 12.0, dt, 1.0)
	follow("brk_p", (9.0 if brakes_set() or toe_brakes else 0.0) if g else 0.0, dt, 0.2)
	var o2 := is_at("o2_valve", "ОТКР")
	v["o2_q"] = follow("_o2_q21", 130.0 if o2 else 0.0, dt, 0.8)
	follow("o2_cab", 9.0 if o2 else 0.0, dt, 0.8)
	follow("o2_eng", 30.0, dt, 0.8)
	var km := float(air["alt"]) / KM_FT
	follow("_hold", minf(km, 2.0) + maxf(km - 2.0, 0.0) * 0.42 if sealed() else km, dt, 3.0)
	v["cab_h"] = maxf(v["_hold"], 0.0)
	v["cab_p"] = clampf((km - float(v["_hold"])) * 0.05, 0.0, 0.4)
	# the intake's cone, and the long and short arm of the tailplane's drive
	var out := 0.0
	if conv and on("pw_cone") and on("az_cone"): out = clampf((mach() - cone_from) * 200.0, 0.0, 100.0) if is_at("cone", "АВТ") else 100.0 * knob("cone_k")
	follow("cone_i", out, dt, 0.8)
	if ess and is_at("aru_m", "АВТ"): follow("aru", clampf(float(air["ias"]) * 1.852, 400.0, 1100.0), dt, 1.2)
	elif ess: v["aru"] = clampf(float(v.get("aru", 400.0)) + (1 - at("aru_h")) * dt * -120.0, 400.0, 1100.0)
	elif not v.has("aru"): v["aru"] = 400.0
	# air data
	var m := float(air["alt"]) / 3.28084
	var shown_m := maxf(m + (knob("baro_set") - 0.5) * 300.0, 0.0)
	v["ias_r"] = float(v["ias_km"])
	v["ias_k"] = floorf(float(v["ias_km"]) / 1000.0)
	v["alt_kmf"] = shown_m / 1000.0
	v["tas_k"] = (air["vel"] as Vector3).length() * 0.0036
	v["mach"] = mach()
	v["asp_d"] = clampf((target_km() if ac and on("pw_asp") else 0.0) / 4.0 - 1.0, -1.0, 1.0)
	v["iff_c"] = at("iff_code") + 1.0
	v["ldg_ch"] = at("ldg_chk") + 1.0
	v["nav_ch"] = at("nav_chk") + 1.0
	# the compass is a set of its own, and its needle hears either beacon
	var turns := conv and on("pw_ksi") and gyro >= LEVEL
	v["hsi_flag"] = 0.0 if turns else 1.0
	v["hsi_card"] = float(air["hdg"]) if turns else card
	v["hsi_brg"] = bearing
	_swing("hsi_brg", float(to_place(goal())[0]) - float(v["hsi_card"]) if beacon_on() else 90.0, dt)
	if not by_beacon(): v["way_km"] = 0.0                                   # the radio compass knows no distance
	v["can_open"] = 0.0 if canopy_locked() else 1.0


func flood() -> Vector3:
	return Vector3(1.0, 0.95, 0.88) * knob("lt_flood") * (0.35 if ess else 0.0)
