class_name MiG23Systems
extends MiG21Systems
## The MiG-23M's cockpit: one R-29-300, the lever that goes with the wings (16, 45, 72 degrees), a turbine starter, two
## long levers for the canopy on the right sill, a cock that shuts the fuel off, airfields and turning points on the
## beacon set, and no radar scope: the radar's picture stands in the glass of the sight (MiG23Hud). The switch on the
## pedestal picks gun, R-23 or R-60; there is no master arm. What it shares with the MiG-21 comes from there. Order after
## the flight manual's way of naming; long waits are shortened.

const KM := 60.0                          # how far the radar's picture reaches
const LOOK := 30.0                        # degrees to each side
const SETTINGS_23 := {"apu_pw": "OFF", "start_sel": "ЗАПУСК", "o2_valve": "ОТКР", "canopy": "ЗАКР", "seal": "ГЕРМ", "seat_arm": "OUT", "pbrake": "ВЫКЛ", "spo_on": "СПО", "rdr_pwr": "ИЗЛУЧ",
	"cabin_air": "ОТКР", "relight": "ОТКЛ", "fuel_cock": "ОТКР", "fire_ext": "ОТКЛ"}
const MORE := ["pw_wing", "pw_tp"]
const PICKS := ["gun", "r23", "r60"]       # what the pedestal's switch stands for; its last two places carry nothing
const REACH := {"r23": [1.3, 25.0], "r60": [0.3, 8.0]}        # km: nearest and farthest shot, for the ring

var spot := 0                             # where the beacon set leads: 0 the base, else one of the landing places
var key := "AER_1"                        # the lit key
var _sweep_was := 1.0
var _wsel_was := -1


func _init() -> void:
	super()
	air.merge({"bombs_left": 0, "r23_left": 2, "r60_left": 2, "sweep": 0.0, "bank": 0.0, "pitch": 0.0}, true)
	low_l = 600.0; last_l = 400.0; cone_from = 1.2
	var e: PitTurbofan = engines[0]           # the R-29-300
	e.light_at = 12.0; e.idle = 42.0; e.top = 101.0
	e.hot_idle = 420.0; e.hot_mil = 790.0
	e.oil_idle = 28.0; e.burn_idle = 2400.0; e.burn_mil = 17400.0; e.burn_ab = 52000.0


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	return [
		["Right console. АККУМ БОРТ, the battery: up. The cockpit wakes up", "bat", 0, ""],
		["ГЕНЕР =, the direct current generator: up", "gen_dc", 0, ""],
		["Right wall, behind. ПТО № 1, the first converter: up", "inv1", 0, ""],
		["ПТО № 2, the second converter: up", "inv2", 0, ""],
		["ОБОГР АККУМ, battery heat: up", "bat_heat", 0, ""],
		["Main panel, right. КОНТР ЛАМП: hold, every lamp must light", "lamp_test", 1, "did"],
		["Right wall. РАЦИЯ, the radio: up", "pw_radio", 0, ""],
		["САРПП, the flight recorder: up", "pw_rec", 0, ""],
		["Left wall, above the throttle. ПОЖАР ОБОРУД, the fire warning: up", "pw_fire", 0, ""],
		["НАСОС 3 БАК, fuel pump: up", "pump3", 0, ""],
		["НАСОС 1 БАК, fuel pump: up", "pump1", 0, ""],
		["НАСОС РАСХ, the pump that feeds the engine: up", "pumpr", 0, ""],
		["КЛИН, the ramps in the intakes: up", "pw_cone", 0, ""],
		["ТУРБОСТАРТЕР, power for the starter: up", "apu_pw", 0, ""],
		["ЗАПУСК / ПРОКР: ЗАПУСК, a real start", "start_sel", 0, ""],
		["THROTTLE: tap it over the stop to МАЛ Г, idle", "thr1", 0, ""],
		["ЗАПУСК НА ЗЕМЛЕ: press. The starter turns the engine", "gnd_start", 1, "idle1"],
		["ТУРБОСТАРТЕР: down again", "apu_pw", 1, ""],
		["Right console. ГЕНЕР ~, the alternating current generator: up", "gen_ac", 0, ""],
		["Right wall. ГИРО ОСН, the main gyro: up", "gyro1", 0, ""],
		["ГИРО ЗАПАС, the second gyro: up", "gyro2", 0, ""],
		["КПП, the horizon: up", "pw_kpp", 0, ""],
		["СКВ, the course system: up", "pw_ksi", 0, ""],
		["АРК, the radio compass: up", "pw_ark", 0, ""],
		["РВ, the radar altimeter: up", "pw_rv", 0, ""],
		["РСБН, the beacon set: up", "pw_rsbn", 0, ""],
		["САУ, the dampers and the autopilot: up", "pw_sau", 0, ""],
		["САУ ТАНГ, their pitch channel: up", "pw_saut", 0, "damp"],
		["ТРИММ ЭФФ, the trim: up", "pw_trim", 0, ""],
		["УПР КРЫЛОМ, the lever that sweeps the wings: up", "pw_wing", 0, ""],
		["СОД, the transponder: up", "pw_sod", 0, ""],
		["СРЗО, tells friends who you are: up", "pw_srzo", 0, ""],
		["Left wall. АВАР ГИДРОПРИВОД, the spare hydraulic pump: up", "pw_nas", 0, ""],
		["Right wall, in front. СПО, the radar warner: up", "spo_on", 0, ""],
		["Wait until the red АРРЕТИР lamp goes out, then hold СОГЛАСОВ М КУРСА: the compass agrees", "ksi_sync", 1, "sync"],
		["Right sill. The long red lever: down to the sill, the canopy shuts and locks", "canopy", 1, "shut"],
		["The brown lever under it: along the sill, the cockpit holds its pressure", "seal", 1, ""],
		["Right sill, in front. ВЕНТИЛЬ О2, the oxygen valve: ОТКР", "o2_valve", 1, ""],
		["Right console. ЧЕКА КРЕСЛА: pull the red pin out, the seat is armed", "seat_arm", 1, ""],
		["Pedestal. ПВД ОСН, pitot heat: up", "pvd_main", 0, ""],
		["Right wall. ОБОГР СС, the missiles' seekers: up", "pw_ss", 0, ""],
		["Right wall, weapons. ПУШКА, the gun: up", "pw_gun", 0, ""],
		["К-23, power for the big missiles: up", "pw_12", 0, ""],
		["К-60, power for the small ones: up", "pw_34", 0, ""],
		["ПУСК РС, the missiles may leave: up", "pw_launch", 0, ""],
		["ПРИЦЕЛ, the sight: up", "pw_asp", 0, ""],
		["ТП-23, the heat seeker under the nose: up", "pw_tp", 0, ""],
		["Sight, the round knob at its upper right: ВКЛЮЧ, the glass lights", "hud_brt", 0.8, "hud"],
		["Weapons panel, upper right. Radar to ЭКВ: it warms up", "rdr_pwr", 1, "warm"],
		["Radar: ИЗЛ, it sends. Its picture stands in the glass", "rdr_pwr", 0, ""],
		["Left console. ЗАКРЫЛКИ, ВЗЛЕТ: flaps for take-off", "fl_to", 1, "flaps"],
		["Right wall. АНО, navigation lights: ПОЛН", "nav_l", 3, ""],
		["Left panel. ФАРЫ: taxi light", "ldg_lts", 1, ""],
		["Main panel, the white lever. ТОРМОЗ ПЕРЕДНЕГО КОЛЕСА: ВЫКЛ, the wheels are free", "pbrake", 1, ""]]


func cold() -> void:
	super()
	spot = 0; key = "AER_1"; _wsel_was = at("wsel")
	_wings()


func quick_start(speed: float) -> void:
	for id: String in MORE: put(id, "ON")
	super(speed)
	for id: String in SETTINGS_23: put(id, SETTINGS_23[id])
	_canopy_was = at("canopy")


func fire_first() -> String:
	return "" if _cut[0] or is_at("fuel_cock", "ЗАКР") else "fuel_cock"


func note(id: String) -> String:
	match id:
		"sweep": return "The wings swing by themselves: 16 degrees when slow, 72 when fast. The lever goes along"
		"jett", "jett_out", "jett_in": return "АВАР СБРОС is blocked in this aircraft: the missiles and the tank stay on"
		"reload": return "The gun has not jammed"
		"rdr_drop": return "The radar lets a target go by itself when you turn away from it"
		"go_round": return "Push the throttle forward and climb away yourself"
		"damp_b": return "The dampers work whenever САУ has power and hydraulic pressure"
		"tact", "spec_ab": return "No bombs are carried"
		"yaw_trim": return "The trims stand in the middle by themselves"
		"noz_em": return "The nozzle follows the throttle by itself"
	return super(id)


func chute_tip() -> String:
	return "СБРОС ПАРАШЮТА, the brown button on the left, lets it go"


# --- fingers ----------------------------------------------------------------------------------------------
func press(id: String) -> void:
	if id.begins_with("aer_") or id.begins_with("ppm_"):
		var to := int(id.right(1)) - (1 if id.begins_with("aer_") else -3)           # airfields first, then the turning points
		if to > MapLayout.LANDING_ZONES.size(): say("РСБН: nothing is stored on this key")
		else:
			spot = to
			key = id.to_upper()
			put("brg_src", "РСБН")
	else: super(id)


## The red handle opens the brake parachute, a button of its own lets it go.
func _chute_cover() -> void:
	_chute_handle("chute")


func _start_button() -> void:
	if ess and not on("apu_pw"): say("ЗАПУСК: the starter has no power. ТУРБОСТАРТЕР up")
	elif ess and is_at("fuel_cock", "ЗАКР"): say("ЗАПУСК: ПЕРЕКР КРАН is shut, no fuel reaches the engine")
	else: super()


# --- every moment ------------------------------------------------------------------------------------------
func _levers_follow() -> void:
	super()
	if absf(float(sw.get("sweep", 1.0)) - _sweep_was) > 0.02 and not _said.has("sweep"):
		_said["sweep"] = true
		say(note("sweep"))
	_wings()


## The lever goes with the wings: full forward 16 degrees, right back 72.
func _wings() -> void:
	var x := 1.0 - clampf(float(air["sweep"]), 0.0, 1.0)
	if not is_equal_approx(float(sw.get("sweep", -1.0)), x): changed.append("sweep")
	sw["sweep"] = x
	_sweep_was = x


func chi() -> float:
	return lerpf(16.0, 72.0, clampf(float(air["sweep"]), 0.0, 1.0))


## The cock before the engine shuts the fuel off as the throttle's stop does.
func _turbines(dt: float) -> void:
	var was: bool = _cut[0]
	if is_at("fuel_cock", "ЗАКР"): _cut[0] = true
	super(dt)
	_cut[0] = was


func _avionics(dt: float) -> void:
	super(dt)
	if is_at("crs_auto", "РУЧН"): course = 360.0 * knob("hsi_crsk")
	elif level(): course = float(to_place(goal())[0])


## РСБН leads to the lit key's place, the radio compass to the one of its own.
func goal() -> Vector3:
	if not by_beacon() or to_land() or spot <= 0 or spot > MapLayout.LANDING_ZONES.size(): return super()
	var p: Vector2 = MapLayout.LANDING_ZONES[spot - 1]["center"]
	return Vector3(p.x, 0.0, p.y)


## What the pedestal's switch stands on, "" = nothing hangs there.
func chosen() -> String:
	var k := at("wsel")
	return PICKS[k] if k < PICKS.size() else ""


func _weapons_() -> void:
	# the switch on the pedestal and the game's own button go together
	var w := String(air["weapon"])
	if w != _weapon_seen:
		if PICKS.has(w): put("wsel", PICKS.find(w))
		_weapon_seen = w
	elif at("wsel") != _wsel_was:
		if chosen() != "": asks.append("pick_" + chosen())
		else: say("ВАРИАНТ: neither rockets nor bombs hang on this aircraft")
	_wsel_was = at("wsel")
	var gear := "GEAR IS DOWN" if float(air["gear"]) > 0.98 else ""
	no_guns = "" if ac and on("pw_gun") and on("pw_asp") else "WEAPONS: NO POWER (ПУШКА, ПРИЦЕЛ)"
	if no_guns == "": no_guns = gear
	no_missiles = ""
	if not ac or not on("pw_launch"): no_missiles = "MISSILES: NO POWER (ПУСК РС)"
	elif w == "r23":
		if not on("pw_12"): no_missiles = "R-23: NO POWER (К-23)"
		elif not radar_on(): no_missiles = "R-23: THE RADAR MUST SEND (ИЗЛ, РЕЖИМ Р)"
	elif not on("pw_34") or not on("pw_ss"): no_missiles = "R-60: NO POWER (ОБОГР СС, К-60)"
	if chosen() == "":
		no_guns = "ВАРИАНТ: PICK ГШ-23, К-23 OR К-60"
		no_missiles = no_guns
	no_bombs = ""
	for id: String in ["jett", "jett_out", "jett_in"]:
		if is_at(id, "СБРОС"):
			if not _said.has(id): say(note(id))
			_said[id] = true
		else: _said.erase(id)
	# the fire bottle; the fuel has to be shut off first
	var now := at("fire_ext")
	if now == 0 and _fire_was == 1:
		if not _cut[0] and not is_at("fuel_cock", "ЗАКР"): say("ОГНЕТУШ: first ПЕРЕКР КРАН to ЗАКР, the red guard beside it")
		elif ess: asks.append("bottle")
	_fire_was = now


func radar_on() -> bool:
	return super() and not is_at("chan", "Т")


# --- what the glasses ask ------------------------------------------------------------------------------------
func hud_modes() -> Dictionary:
	var w := String(air["weapon"])
	var reach: Array = REACH.get(w, [0.0, 1.0])
	return {"flogger": true, "net": knob("net_brt"), "aims": is_at("asp_gyro", "ГИРО"), "drop": knob("asp_vert"), "base": at("hud_base"), "km": target_km() if w == "gun" else float(air["target_km"]),
		"gun": w == "gun" and chosen() == "gun", "locked": bool(air["locked"]) and no_missiles == "", "near": reach[0], "reach": reach[1],
		"level": level(), "pitch": float(air["pitch"]), "bank": float(air["bank"]), "radar": radar_on(), "beam": _beam(), "blips": blips()}


## Where the antenna looks, -1 left to 1 right.
func _beam() -> float:
	var x := fposmod(t / 1.8, 2.0)
	return x * 2.0 - 1.0 if x < 1.0 else 3.0 - x * 2.0


## The radar's echoes: [across -1..1, far 0..1, higher than us in metres, how fresh].
func blips() -> Array:
	var out: Array = []
	if not radar_on(): return out
	var wide := LOOK * (0.25 if is_at("close", "БСМВ") else 1.0)
	var mid := (at("rdr_zone") - 1) * 20.0
	for p: Vector3 in air.get("aloft", []):
		var to := to_place(p)
		var off := wrapf(float(to[0]) - float(air["hdg"]) - mid, -180.0, 180.0)
		var far := float(to[1]) / (KM * 1000.0)
		if absf(off) > wide or far > 1.0: continue
		var since := fposmod(t / 1.8 - (off / LOOK + 1.0) * 0.5, 1.0)
		out.append([off / LOOK, far, p.y - (air["pos"] as Vector3).y, 1.0 - since])
	return out


# --- lamps ------------------------------------------------------------------------------------------------
## What comes from the MiG-21 asks for a few lamps this cockpit has not.
func _lamp(id: String, yes: bool) -> void:
	if lit.has(id): super(id, yes)


func _lamps() -> void:
	super()
	var all := ess and held("lamp_test")
	var tab := ess and on("az_lamp")
	var sus := ess and on("az_sus")
	var blink := fmod(t, 0.5) < 0.25
	var g: bool = air["on_ground"]
	var w := String(air["weapon"])
	var e: PitTurbofan = engines[0]
	var back := clampf(float(air["sweep"]), 0.0, 1.0)
	var hangs: Dictionary = air["stations"]
	var mine := {}
	mine["DAMP_L"] = damped
	mine["T_NOZ"] = tab and e.lit and e.nozzle > 50.0
	mine["T_WFWD"] = tab and back < 0.03
	mine["T_WAFT"] = tab and back > 0.97
	mine["T_WING"] = tab and not g and back > 0.1 and float(air["ias"]) * 1.852 < 420.0 and blink
	# beacons
	var heard: bool = conv and on("pw_rsbn")
	mine["NEAR_40"] = heard and float(to_place(goal())[1]) < 40000.0
	for k in range(1, 5): mine["AER_%d" % k] = heard and key == "AER_%d" % k
	for k in range(1, 4): mine["PPM_%d" % k] = heard and key == "PPM_%d" % k
	# what hangs where, and may it leave
	mine["W_R1"] = sus and on("pw_12") and bool(hangs.get("MiG23_Missile_2", int(air["r23_left"]) > 1))
	mine["W_R2"] = sus and on("pw_12") and bool(hangs.get("MiG23_Missile_1", int(air["r23_left"]) > 0))
	mine["W_M1"] = sus and on("pw_34") and bool(hangs.get("MiG23_Missile_4", int(air["r60_left"]) > 1))
	mine["W_M2"] = sus and on("pw_34") and bool(hangs.get("MiG23_Missile_3", int(air["r60_left"]) > 0))
	var loaded: bool = int(air.get(w + "_left", 0)) > 0
	var hears: bool = REACH.has(w) and no_missiles == "" and bool(air["locked"]) and loaded
	mine["P_SS"] = hears
	mine["L_RDY"] = sus and (no_guns == "" and int(air["gun"]) > 0 if w == "gun" else no_missiles == "" and loaded)
	var fpm := float(air["fpm"])
	var dive: bool = ess and not g and float(air["gear"]) < 0.98 and fpm < -1500.0 and float(air["agl"]) / (-fpm / 60.0) < 5.0
	var close: bool = dive or hears and float(air["target_km"]) > 0.0 and float(air["target_km"]) < float(REACH[w][0])
	for k: String in ["CUE_L", "CUE_R"]: mine[k] = close and blink or not close and hears
	for k: String in mine:
		_lamp(k, mine[k] or all)
		if lit.get(k, 0.0) > 0.0: lit[k] = dim()


# --- readings ---------------------------------------------------------------------------------------------
func _readings(dt: float) -> void:
	var was: float = val.get("aru", 400.0)
	super(dt)
	var v := val
	v["aru"] = was
	if ess: follow("aru", 400.0 if is_at("aru_m", "ЛЕГКО") else (1100.0 if is_at("aru_m", "ТЯЖЕЛО") else clampf(float(air["ias"]) * 1.852, 400.0, 1100.0)), dt, 1.2)
	var back := clampf(float(air["sweep"]), 0.0, 1.0)
	follow("wing_i", chi() if ess else 16.0, dt, 0.2)
	v["lim_m"] = lerpf(0.8, 2.35, back)
	v["lim_v"] = lerpf(900.0, 1400.0, back)
	v["asp_d"] = clampf((float(hud_km()) if ac and on("pw_asp") else 0.0) / 5.0 - 1.0, -1.0, 1.0)
	v["way_km"] = minf(roundf(float(to_place(goal())[1]) / 1000.0), 999.0) if beacon_on() and by_beacon() else 0.0


func hud_km() -> float:
	return target_km() if String(air["weapon"]) == "gun" else float(air["target_km"])
