class_name Su17Systems
extends MiG29Systems
## The Su-17M4R's cockpit: one AL-21F-3, metric, Soviet lettering. What it shares with the MiG-29 (threat warner,
## canopy lever, throttle, platform, course dial, the little pointers) comes from there. Its own: three wire frames of
## switches, a turbine starter for one engine, the ASP-17 sight, the camera pod and its television picture, and wings
## that sweep by themselves. Order after the flight manual and DCS's way of naming; long waits are shortened.

const ELEC := ["pw_start", "pw_pump", "pw_eng", "pw_inv", "pw_gear", "pw_flap", "pw_brk", "pw_trim"]
const SYS2 := ["pw_warn", "pw_fire", "pw_aoa", "pw_pit", "pw_rol", "pw_aso", "pw_rec", "pw_lt"]
const WALL := ["pw_seat1", "pw_seat2", "pw_kpp", "pw_pnp", "pw_svs", "pw_rsdn", "pw_rsbn", "pw_ark", "pw_ikv", "pw_cvm", "pw_rs", "pw_kkr", "pw_uuap", "pw_pom",
	"pw_asp", "pw_sau", "pw_so", "pw_sro", "pw_rv", "pw_rad"]
const ARMS := ["r60", "gun", "camera"]    # УР, ВПУ, АФА
const POD_WARM := 5.0
const TV_WARM := 2.0
const FUEL_LOW := 800.0                   # kg
const SETTINGS := {"bat": "ON", "gen_dc": "ON", "gen_ac": "ON", "o2_valve": "ОТКР", "canopy": "ГЕРМ", "seat_arm": "OUT", "ins_op": "РАБОТА", "pitot": "ON", "spo_on": "СПО",
	"tacho": "ВКЛ", "diss": "ИЗЛ", "master_arm": "ГЛАВ", "pbrake": "ОТКЛ", "fsov1": "ОТКР", "kk_pwr": "ВКЛ", "kk_plan": "ВКЛ", "tv_pwr": "ВКЛ"}

var pod_t := 0.0                          # the camera pod warms up
var tv_t := 0.0
var film_was := -1
var picture := 0.0                        # seconds the film lamp still blinks


func _init() -> void:
	super()
	share = [0.0]
	engines.resize(1)
	mark_mm = 1.0
	air.merge({"weapon": "camera", "camera_left": 60, "gun": 160, "r60_left": 2, "sweep": 0.0}, true)
	var e: PitTurbofan = engines[0]           # the AL-21F-3
	e.light_at = 14.0; e.idle = 70.0; e.top = 100.0
	e.hot_idle = 400.0; e.hot_mil = 775.0
	e.oil_idle = 38.0; e.burn_idle = 2400.0; e.burn_mil = 14500.0; e.burn_ab = 31000.0


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Right console, behind. АККУМ, the battery: up", "bat", 0, ""],
		["Wire frame over the electrical switches: pull it down, it pushes all eight ON", "el_frame", 1, "electric"],
		["The wire frame beside it: pull it down, warning lamps and trims ON", "sys_frame", 1, "systems"],
		["The big wire frame on the right wall: pull it down, twenty systems ON at once", "wall_frame", 1, "wall"],
		["Lamp panel, right. КОНТР ЛАМП: hold, every lamp must light", "lamp_test", 1, "did"],
		["Right console. СБРОС: press, the computer wakes up", "nav_zero", 1, "did"],
		["Left console. ВЕНТИЛЬ О2, the oxygen valve: ОТКР", "o2_valve", 1, ""],
		["Left sill. Canopy lever: ЗАКР", "canopy", 2, "shut"],
		["Canopy lever: ГЕРМ, it locks and seals", "canopy", 3, ""],
		["Red lamp in the middle of the panel: press it, it goes out", "mc", 1, "did"],
		["Right console. ЧЕКА КРЕСЛА: pull the red pin out, the seat is armed", "seat_arm", 1, ""],
		["THROTTLE: tap it over the stop to МГ, idle", "thr1", 0, ""],
		["Left wall. ЗАПУСК НА ЗЕМЛЕ: press. The starter turns the engine", "gnd_start", 1, "idle1"],
		["Right console. ГЕНЕР =, the direct current generator: up", "gen_dc", 0, ""],
		["ГЕНЕР ~, the alternating current generator: up", "gen_ac", 0, ""],
		["Right console. Wait for НАВИГ ГОТОВ", "ins_op", 1, "gyro"],
		["Platform switch: РАБОТА", "ins_op", 0, ""],
		["Under the course dial. СОГЛАС: press, the compass agrees with the platform", "mag_sync", 1, "did"],
		["Beside the sight. ЯРК knob: up, the cross lights in the glass", "hud_brt", 0.8, "hud"],
		["Sight. КОНТРОЛЬ: hold, ГОДЕН lights", "asp_test", 1, "did"],
		["Left panel. ДЕМПФ: press, the damper steadies the aircraft", "af_damp", 1, "damp"],
		["Radar altimeter. КОНТР: hold, the needle goes to 15 m", "ra_test", 1, "did"],
		["Right wall. ДИСС, the Doppler radar: ИЗЛ", "diss", 0, ""],
		["ОБОГРЕВ ПВД, pitot heat: up", "pitot", 0, ""],
		["САРПП, the flight recorder: up", "tacho", 0, ""],
		["СПО, the radar warner: up", "spo_on", 0, ""],
		["Threat panel. КОНТР: hold, its lamps run round", "spo_test", 0, "did"],
		["Left wall, in front. ККР, the camera pod: ВКЛ", "kk_pwr", 0, "pod"],
		["ПЛАН, the camera that looks straight down: up", "kk_plan", 0, ""],
		["Television screen: its switch up, the pod's picture comes", "tv_pwr", 0, "tv"],
		["Left console, ЗАКРЫЛКИ. ВЗЛЕТ: flaps for take-off", "fl_to", 1, "flaps"],
		["Right wall. АНО, navigation lights: 100 %", "nav_l", 0, ""],
		["Left panel. ФАРЫ: РУЛЕЖ, taxi light", "ldg_lts", 1, ""],
		["Left console. ГЛАВ, MASTER ARM: up", "master_arm", 0, ""],
		["Left panel. СТОЯН ТОРМОЗ: ОТКЛ, the wheels are free", "pbrake", 1, ""]]


func step_done(key: String) -> bool:
	match key:
		"electric": return ELEC.all(on)
		"systems": return SYS2.all(on)
		"wall": return WALL.all(on)
		"pod": return pod_t > POD_WARM * 0.5
		"tv": return tv_t >= TV_WARM
	return super(key)


func cold() -> void:
	super()
	pod_t = 0.0; tv_t = 0.0; film_was = -1; picture = 0.0


func quick_start(speed: float) -> void:
	for id: String in SETTINGS: put(id, SETTINGS[id])
	for id: String in ELEC + SYS2 + WALL: put(id, "ON")
	if knob("hud_brt") < 0.3: put("hud_brt", 0.8)
	_cut[0] = false
	if (air["engine_ok"] as Array)[0]: (engines[0] as PitTurbofan).set_running(maxf(speed, 0.9))
	apu_on = false; crank = -1; queue.clear()
	gyro = GYRO; spo_t = SPO_WARM; damped = true; pod_t = POD_WARM; tv_t = TV_WARM
	_canopy_was = at("canopy")
	if air["on_ground"] and air["canopy_to"]: asks.append("canopy_shut")
	if air["on_ground"] and float(air["flap_to"]) < 0.1 and not air["gear_up"]: asks.append("flaps_1")
	if air["night"]:
		for id: String in ["lt_inst", "lt_panel", "lt_con", "lt_wall"]:
			if knob(id) < 0.1: put(id, 0.5)
		put("kk_night", "ВКЛ")


func set_landing(yes: bool) -> void:
	put("ldg_lts", "ПОСАД" if yes else "УБРАНЫ")


func arm_flares(yes: bool) -> void:
	put("cm_prog", "АВТ" if yes else "РУЧН")


func unsteady() -> String:
	return "ДЕМПФ, the damper, is off: you fly on the bare stick"


func note(id: String) -> String:
	match id:
		"can_jett": return "CANOPY JETTISON is blocked in this aircraft"
		"em_rel", "em_fire": return "Nothing hangs there that could be thrown away"
		"wings": return "The wings sweep by themselves: 30° when slow, 63° when fast"
		"af_kv", "af_route", "af_rv", "af_man", "af_land", "af_level": return "The flight controls hold height and bank by themselves while you hold the phone level"
		"decomp", "air_lev": return "The cockpit's air follows this lever"
		"rud_trim": return "The trims stand in the middle by themselves"
		"pm_tx", "pm_prog": return "No jammer is carried: the camera pod hangs in its place"
		"st_pwr", "st_auto", "st_obz": return "No missiles against radars are carried"
		"vpu_re", "unguid", "ppu_brk", "wprog": return "The two guns fire together, and nothing else is hung on"
	return ""


func chute_tip() -> String:
	return "press the button again to let it go"


# --- fingers ----------------------------------------------------------------------------------------------
func press(id: String) -> void:
	match id:
		"gnd_start": _start_button()
		"chute":                                 # one button for both
			if int(air["chute"]) == 1: _chute_off(_chute_no())
			else: _chute_out(_chute_no())
		"flare":
			if not ess or not on("pw_aso"): say("Flares: no power. АККУМ and АСО first")
			else: asks.append("flare")
		"fl_dn": _flap(2)
		"fl_to": _flap(1)
		"fl_up": _flap(0)
		"af_damp":
			if damped: damped = false
			elif steadied(): damped = true
			else: say("ДЕМПФ: it needs САУ on, current and hydraulic pressure")
		"af_off":
			ap = ""
			damped = false
		"af_level", "af_kv", "af_route", "af_rv", "af_man", "af_land":
			if damped: ap = "" if ap == id else id
		"wp_1", "wp_2", "wp_3", "wp_4", "wp_5", "wp_6":
			if int(id.right(1)) > MapLayout.LANDING_ZONES.size(): say("ППМ %s: no point is stored there" % id.right(1))
			else: stpt = int(id.right(1))
		"ar_1", "nav_ret": stpt = 0
		"ar_2", "ar_3", "ar_4": say("АЭР %s: no airfield is stored there. АЭР 1 is the base" % id.right(1))
		"nav_zero": way = 0.0
		"nv_nav", "nv_at", "nv_l", "nv_c", "nv_r": put("nav_mode", 0 if id == "nv_nav" else 1)
		_: super(id)


## Flaps work on the first hydraulic system; under the red cover they come down with compressed air.
func _flap(to: int) -> void:
	var spare := at("alt_flap") == 1 and to > 0
	if not spare and (not ess or not on("pw_flap")): say("ЗАКРЫЛКИ: no power")
	elif not spare and not hyd[0]: say("ЗАКРЫЛКИ: no pressure in hydraulic system 1. Open the red cover, then press again")
	else: asks.append("flaps_%d" % to)


func _start_button() -> void:
	if not ess: say("ЗАПУСК: no power. АККУМ first")
	elif not on("pw_start") or not on("pw_pump") or not on("pw_eng"): say("ЗАПУСК: starter, fuel pumps or engine are off, pull the wire frame down")
	elif crank >= 0 or not queue.is_empty() or (engines[0] as PitTurbofan).rpm >= LETS_GO: pass
	elif _cut[0]: say("ЗАПУСК: first the throttle over the stop to МГ, idle")
	else:
		queue.append(0)
		apu_on = true
		sounds.append("relay")


# --- every moment ------------------------------------------------------------------------------------------
func _frames() -> void:
	for f: Array in [["el_frame", ELEC], ["sys_frame", SYS2], ["wall_frame", WALL]]:
		if at(f[0]) == 1:
			for k: String in f[1]: put(k, "ON")
			put(f[0], 0)
			sounds.append("relay")


func _turbines(dt: float) -> void:
	var e: PitTurbofan = engines[0]
	var ok: bool = (air["engine_ok"] as Array)[0]
	var fuel: bool = not _cut[0] and is_at("fsov1", "ОТКР") and ok and float(air["fuel_kg"]) > 0.0
	if not e.lit and e.rpm < e.light_at: fuel = false                     # the starting automatics wait for the right speed
	if not e.lit and not e.hot and crank != 0 and air["on_ground"]: fuel = false       # only the starter's igniter lights it down here
	if e.step(dt, CRANK * apu if crank == 0 else 0.0, fuel, maxf(sw["thr1"], 0.0), is_at("ab_off", "ВКЛ"), 0.0 if air["on_ground"] else float(air["ias"]), float(air["oat"])) == "light": sounds.append("light")
	running = e.driving()
	share[0] = 1.0 if running else 0.0


func _power(dt: float) -> void:
	var was := ac
	var rpm: float = (engines[0] as PitTurbofan).rpm
	hyd = [rpm > 20.0 and air["hyd"][0], rpm > 20.0 and air["hyd"][1]]
	var direct: bool = on("gen_dc") and rpm > 50.0
	ac = on("gen_ac") and rpm > 50.0
	ess = on("bat") or direct
	dc = ess
	conv = ac or ess and (on("pw_inv") or is_at("em_gen", "ВКЛ"))
	volts = lerpf(volts, (28.5 if direct else (22.5 if crank >= 0 or apu_on else 25.0)) if ess else 0.0, 1.0 - exp(-dt * 6.0))
	if ac and not was: sounds.append("relay")


func steadied() -> bool:
	return conv and on("pw_sau") and on("pw_pit") and on("pw_rol") and (hyd[0] or hyd[1] or on("em_pump"))


func to_land() -> bool:
	return is_at("landing", "ПОСАД")


func beacon_on() -> bool:
	return conv and on("pw_rsbn")


func _avionics(dt: float) -> void:
	var still: bool = air["on_ground"] and (air["vel"] as Vector3).length() < 1.0
	if not conv or not on("pw_ikv"): gyro = 0.0
	elif held("adi_cage"): gyro = maxf(gyro, LEVEL)
	elif not ready() and (still or gyro < LEVEL): gyro += dt
	if is_at("ins_op", "РАБОТА") and conv and not ready() and still:
		if not _said.has("ins"): say("Platform: not ready yet. Back to ПОДГОТ and wait for НАВИГ ГОТОВ")
		_said["ins"] = true
	else: _said.erase("ins")
	spo_t = minf(spo_t + dt, SPO_WARM) if ess and is_at("spo_on", "СПО") else 0.0
	rwr_on = spo_t >= SPO_WARM
	flares_auto = ess and on("pw_aso") and is_at("cm_prog", "АВТ")
	pod_t = minf(pod_t + dt, POD_WARM) if conv and on("pw_kkr") and is_at("kk_pwr", "ВКЛ") else 0.0
	tv_t = minf(tv_t + dt, TV_WARM) if conv and is_at("tv_pwr", "ВКЛ") else 0.0
	if stop_on: stop_t += dt
	if held("hsi_crsk") or is_at("pnp_auto", "РУЧ"): course = 360.0 * knob("hsi_crsk")
	elif level(): course = float(to_place(goal())[0])
	way = fmod(way + (air["vel"] as Vector3).length() * dt / 1000.0, 1000.0)
	var left := int(air.get("camera_left", 0))
	if film_was > left: picture = 0.6
	film_was = left
	picture = maxf(picture - dt, 0.0)


func _controls() -> void:
	super()
	landing_light = ess and not is_at("ldg_lts", "УБРАНЫ")
	# the wing lever only says what the automatics do anyway
	if not is_at("wings", "ОТКЛ"):
		say(note("wings"))
		put("wings", "ОТКЛ")


func pod_ready() -> bool:
	return pod_t >= POD_WARM


func cameras_on() -> int:
	return ["kk_plan", "kk_persp", "kk_night"].filter(func(k: String) -> bool: return is_at(k, "ВКЛ")).size()


func _weapons_() -> void:
	# the weapon switch and the game's own button go together
	var w := String(air["weapon"])
	if w != _weapon_seen:
		if ARMS.has(w): put("wpn", ARMS.find(w))
		_weapon_seen = w
	elif at("wpn") != _wpn_was: asks.append("pick_" + ARMS[at("wpn")])
	_wpn_was = at("wpn")
	var why := ""
	if not ac or not on("pw_rs"): why = "WEAPONS: NO POWER"
	elif not is_at("master_arm", "ГЛАВ"): why = "MASTER ARM"
	elif float(air["gear"]) > 0.98: why = "GEAR IS DOWN"
	no_guns = why
	no_bombs = why
	no_missiles = "" if why == "GEAR IS DOWN" else why          # the missiles wait for the wheels to leave the ground anyway
	if w == "camera":
		no_missiles = ""
		if not conv or not on("pw_kkr"): no_missiles = "CAMERAS: NO CURRENT"
		elif is_at("kk_pwr", "ОТКЛ"): no_missiles = "CAMERAS: ККР on the left wall to ВКЛ"
		elif not pod_ready(): no_missiles = "CAMERAS: the pod warms up"
		elif cameras_on() == 0: no_missiles = "CAMERAS: switch ПЛАН, ПЕРСП or НОЧЬ on, left wall"
	# the fire bottle; the fuel has to be shut off first
	var now := at("fire_ext")
	if now == 0 and _fire_was == 1:
		if is_at("fsov1", "ОТКР"): say("ПОЖАР: first shut the fuel, ПЕРЕКР КРАН, beside it")
		elif ess: asks.append("bottle")
	_fire_was = now


# --- what the glasses ask ------------------------------------------------------------------------------------
func hud_light() -> float:
	if not ac or not on("pw_asp") or knob("hud_brt") < 0.03: return 0.0
	return 0.45 + 0.55 * knob("hud_brt")


## What the sight shows (Su17Hud paints it).
func hud_modes() -> Dictionary:
	return {"fitter": true, "cross": is_at("hud_lamp", "ЛАМПА") or is_at("hud_lamp", "РЕЗЕРВ"), "aims": not is_at("hud_mode", "НЕПОДВ"), "test": held("asp_test"),
		"drop": 1.0 - knob("asp_vert"), "side": knob("asp_hor"), "base": at("hud_base")}


## The television screen's brightness, 0 = dark.
func tv_light() -> float:
	return (0.25 + 0.75 * knob("tv_brt")) * (0.7 + 0.5 * knob("tv_con")) if tv_t >= TV_WARM else 0.0


# --- lamps ------------------------------------------------------------------------------------------------
func _lamps() -> void:
	var g: bool = air["on_ground"]
	var kg := float(air["fuel_kg"])
	var down := float(air["gear"]) > 0.98
	var all := ess and held("lamp_test")
	var blink := fmod(t, 0.5) < 0.25
	var ias := float(air["ias"]) * 1.852
	var e: PitTurbofan = engines[0]
	var low_slow: bool = not g and ias < 420.0 and float(air["agl"]) < 1600.0 and float(air["fpm"]) < -250.0 and not down
	var low: bool = not g and radio_height() < bug() and on("pw_rv")
	var home := to_place(air["base"])
	var to := to_place(goal())
	# the red lamps call the master warning
	var c := {"T_FIRE_1": bool((air["fire"] as Array)[0]) and on("pw_fire"), "T_T4": e.ftit > 800.0, "T_OIL_1": e.oil < 8.0, "T_FUEL_LOW": kg < FUEL_LOW, "T_PUMP": not on("pw_pump"),
		"T_HYD1": not hyd[0], "T_HYD2": not hyd[1], "T_GEN_DC": not on("gen_dc") or not running, "T_GEN_AC": not ac, "T_CAN": not canopy_locked(),
		"T_AOA": not g and aoa() > 24.0 and on("pw_aoa"), "T_SPEED": not g and ias < 300.0 and not down, "T_HIGH_Q": ias > 1350.0, "T_GEARW": low_slow, "T_ALT_LOW": low,
		"T_SAU": not conv or not on("pw_sau"), "T_DAMP": not damped, "T_OXY": is_at("o2_valve", "ЗАКР"), "T_CABIN": not g and float(air["alt"]) > 13000.0 and not sealed(),
		"T_ICE": not g and float(air["alt"]) > 9000.0 and not on("pitot")}
	warn = c
	var for_master := {}
	for k: String in c:
		_lamp(k, ess and c[k] or all)
		for_master[k] = 1.0 if c[k] else 0.0
	var was := _master
	var mc := master_caution(for_master, ess)
	if mc and not was: sounds.append("caution")
	_lamp("MASTER_CAUTION", mc and blink or all)
	var w := String(air["weapon"])
	_lamp("T_ARMED", ess and is_at("master_arm", "ГЛАВ") or all)
	_lamp("T_R60", ac and w == "r60" and bool(air["locked"]) or all)
	_lamp("T_GUN", ac and w == "gun" and no_guns == "" and int(air["gun"]) > 0 or all)
	var sweep := clampf(float(air["sweep"]), 0.0, 1.0)
	_lamp("T_WING30", ess and sweep < 0.03 or all)
	_lamp("T_WING63", ess and sweep > 0.97 or all)
	_lamp("T_PVD", ess and on("pitot") or all)
	_lamp("T_RSBN", beacon_on() and float(home[1]) < 250000.0 or all)
	_lamp("T_DISS", ac and is_at("diss", "ИЗЛ") and not g or all)
	# gear, flaps, brakes
	for k: String in ["NOSE", "LEFT", "RIGHT"]: _lamp("G_" + k, ess and down or all)
	_lamp("GEAR_RED", ess and (float(air["gear"]) > 0.02 and not down or low_slow and blink) or all)
	var flap := float(air["flap"])
	for k: String in ["FLAP_TO", "FLAP_TO2"]: _lamp(k, ess and flap > 0.4 or all)
	for k: String in ["FLAP_LD", "FLAP_LD2"]: _lamp(k, ess and flap > 0.9 or all)
	for k: String in ["SLAT_L", "SLAT_R"]: _lamp(k, ess and flap > 0.1 or all)
	for k: String in ["BRK_UP", "BRK_DN"]: _lamp(k, ess and float(air["air_brake"]) > 0.05 or all)
	# the block of green ones
	_lamp("L_MAX", ess and float(air["g"]) > 6.5 or all)
	_lamp("L_FORS", ess and e.lit and is_at("ab_off", "ВКЛ") and sw["thr1"] > PitTurbofan.MIL and e.rpm > e.top - 5.0 or all)
	_lamp("L_ST", ess and crank == 0 or all)
	_lamp("L_ZAP", ess and (crank == 0 or apu_on) or all)
	_lamp("L_NAV", conv and ready() or all)
	_lamp("L_RV", conv and on("pw_rv") or all)
	_lamp("L_KUN", ess and not g and ias < 550.0 or all)
	_lamp("L_FLT", ess and at("rud_trim") == 1 or all)
	_lamp("L_KKR", pod_ready() or all)
	_lamp("L_FIL", pod_ready() and int(air["camera_left"]) > 0 or all)
	# autopilot, platform, navigation
	_lamp("AF_DAMP", damped or all)
	for k: String in ["kv", "route", "rv", "man", "land"]: _lamp("AF_" + k.to_upper(), ap == "af_" + k or all)
	_lamp("SAU_ON", damped and is_at("sau_mode", "САУ") or all)
	_lamp("ADI_CAGE", conv and not level() or all)
	var nav := at("nav_mode") == 0
	_lamp("NV_NAV", conv and on("pw_cvm") and nav or all)
	_lamp("NV_AT", conv and on("pw_cvm") and not nav or all)
	var off := steer(float(to[0]))
	for k: Array in [["L", off < -0.15], ["C", absf(off) <= 0.15], ["R", off > 0.15]]: _lamp("NV_" + String(k[0]), conv and on("pw_cvm") and level() and k[1] or all)
	for k in range(1, 7): _lamp("WP_%d" % k, conv and on("pw_cvm") and stpt == k or all)
	for k in range(1, 5): _lamp("AR_%d" % k, conv and on("pw_cvm") and stpt == 0 and k == 1 or all)
	_lamp("NAV_RET", conv and on("pw_cvm") and stpt == 0 or all)
	_lamp("NAV_ZERO", conv and held("nav_zero") or all)
	_lamp("NAV_VIZ", conv and held("viz") or all)
	var fix := is_at("rad_corr", "ВКЛ") and ready()
	_lamp("K_RSBN", beacon_on() and fix and float(home[1]) < 100000.0 or all)
	_lamp("K_RSDN", conv and on("pw_rsdn") and fix and float(home[1]) >= 100000.0 or all)
	var over: bool = conv and not g and float(to[1]) < 900.0
	_lamp("BC_NOTE", over or all)
	_lamp("MARKER", ess and not g and down and float(home[1]) < 1500.0 and fmod(t, 0.3) < 0.15 or all)
	_lamp("RA_LOW", low and ess or all)
	_lamp("ASP_OK", hud_light() > 0.0 and held("asp_test") or all)
	# beside the sight
	var ready_w: bool = {"gun": no_guns == "" and int(air["gun"]) > 0, "r60": no_missiles == "" and int(air["r60_left"]) > 0, "camera": no_missiles == "" and int(air["camera_left"]) > 0}.get(w, false)
	var fpm := float(air["fpm"])
	_lamp("CUE_G", ac and ready_w or all)
	_lamp("CUE_R", ess and not g and not down and fpm < -1500.0 and float(air["agl"]) / (-fpm / 60.0) < 5.0 and blink or all)
	_lamp("CUE_Y", ac and w == "r60" and bool(air["locked"]) or all)
	_lamp("CUE_B", over or all)
	# what hangs where
	var ws: bool = ac and on("pw_rs")
	var r60 := int(air["r60_left"])
	for k in range(1, 9):
		var there: bool = {3: r60 >= 1, 6: r60 >= 2, 4: true, 5: true}.get(k, false)
		_lamp("ST_%d" % k, ws and there or all)
		_lamp("SU_%d" % k, all)
	_lamp("ST_OUT", ws and is_at("in_out", "ВНЕШН") or all)
	_lamp("ST_IN", ws and is_at("in_out", "ВНУТР") or all)
	_lamp("ST_PPU", all)
	_lamp("ST_LEFT", ws and r60 > 0 or all)
	_lamp("ST_WORK", ws or all)
	_lamp("ST_RES", ess and not ws and on("pw_rs") or all)
	_lamp("ST_VPU", ws and int(air["gun"]) > 0 or all)
	# camera pod, jammer panel, missile station, radio
	_lamp("KK_FLOW", pod_ready() and picture > 0.0 or all)
	_lamp("KK_ARP", pod_ready() or all)
	_lamp("KK_RDY", pod_ready() and cameras_on() > 0 or all)
	var heard: bool = rwr_on and not (air["radars"] as Array).is_empty()
	_lamp("PM_HEARD", heard and on("pw_pom") or all)
	for k: String in ["PM_HI", "PM_1", "PM_2"]: _lamp(k, ess and on("pw_pom") and held("pm_test") or all)
	_lamp("ST_FAIL", ess and is_at("st_pwr", "ВКЛ") or all)
	_lamp("R862", ess and on("pw_rad") or all)
	_threats(all)
	var dim := lerpf(0.35, 1.0, knob("lt_warn"))
	for k: String in lit:
		if lit[k] > 0.0: lit[k] = dim * lit[k]


func radio_height() -> float:
	return super() if conv and on("pw_rv") else 0.0


func bug() -> float:
	return knob("ra_set") * 1500.0


func sealed() -> bool:
	return canopy_locked() and running and at("air_lev") == 0 and at("decomp") == 0


# --- readings ---------------------------------------------------------------------------------------------
func _readings(dt: float) -> void:
	super(dt)
	var v := val
	v["wing_i"] = lerpf(30.0, 63.0, clampf(float(air["sweep"]), 0.0, 1.0)) if ess else 30.0
	if not on("pw_uuap") or held("uuap"): follow("aoa", 20.0 if held("uuap") and ess else 0.0, dt, 0.1)
	follow("_brk", (12.0 if brakes_set() else 0.0) if air["on_ground"] else 0.0, dt, 0.2)
	_mark("brk_l", v["_brk"])
	_mark("brk_r", v["_brk"])
	v["brk_a"] = 60.0 if at("alt_gear") == 1 else 145.0
	follow("cab_t", {0: 32.0, 1: lerpf(10.0, 30.0, knob("cab_temp")), 2: 6.0}[at("cab_heat")] if sealed() else float(air["oat"]), dt, 8.0)
	if held("fu_test") and ess: follow("fuel", 7.0, dt, 0.3)
	elif at("fu_sel") > 0 and ess: follow("fuel", float(air["fuel_kg"]) / 1000.0 * [1.0, 0.5, 0.3, 0.2][at("fu_sel")], dt, 0.3)
	_mark("asp_b", [0.2, 0.5, 0.8][at("hud_base")] if ac else 0.0)
	_mark("asp_d", {"r60": 0.9, "gun": 0.45}.get(String(air["weapon"]), 0.1) if ac else 0.0)
	v["film"] = float(air.get("camera_left", 0))
