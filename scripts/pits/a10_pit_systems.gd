class_name A10PitSystems
extends PitSystems
## The A-10A's own systems (A10InFlight) between the switches and the aeroplane that flies. It tells them each
## step how the aircraft moves, and carries out what they ask for. Both work on the same `sw`, `val` and `lit`.

const QNH := 29.92                        # the game's height is measured in the standard air
const FLAPS := [0.0, 7.0, 20.0]
const BOMB_PYLONS := [4, 5, 7, 8]
## The cold start of A10Checklist, without the steps for a parked show aircraft, and the weapons after it.
const LEFT_OUT := ["mic", "alt_baro", "seat_arm"]
const ARMING := [
	["Altimeter: turn the knob until it reads 29.92", "alt_baro", 0.55, "baro"],
	["EJECTION SEAT lever: ARMED", "seat_arm", 0, ""],
	["Armament panel. MASTER ARM: ARM", "master_arm", 0, ""],
	["GUN RATE: HI, 65 shells a second", "gun_rate", 0, ""],
	["Station button 4: press", "sta_4", 1, "sta_4"],
	["Station button 5: press", "sta_5", 1, "sta_5"],
	["Station button 7: press", "sta_7", 1, "sta_7"],
	["Station button 8: press", "sta_8", 1, "sta_8"],
	["RELEASE MODE: RIP PRS, bombs go in pairs", "release", 5, ""],
	["MECH FUZING: N/T, or they do not explode", "fuzing", 3, ""],
	["HUD mode: CCIP, it shows where they strike", "hud_mode", 3, ""],
]

var jet := A10InFlight.new()
var _cut := [true, true]                  # the throttle is behind the stop, at OFF
var _thr_was := [-0.2, -0.2]
var _flap_seen := 0
var _gear_seen := false
var _canopy_seen := true
var _brake_seen := false
var _disch_was := 1
var _tracked := false


func _init() -> void:
	air.merge({"flap": 0.0, "flap_to": 0.0, "gear": 1.0, "gear_up": false, "g": 1.0, "air_brake": 0.0, "air_brake_to": 0.0,
		"canopy": 0.0, "canopy_to": false, "cyclic": Vector2.ZERO, "firing": false, "stations": {}, "path": Vector2.INF, "alpha": 0.0,
		"gun_spot": Vector2.INF, "bomb_spot": Vector2.INF, "bomb_time": 0.0, "gun": 1174, "weapon": "gun", "weapon_text": "GUN 1174",
		"locked": false, "target_spot": Vector2.INF, "missile_nodes": [true, true], "aim9_left": 2})


func setup(table: Array) -> void:
	for it: Dictionary in table: items[it["id"]] = it
	_fresh()


func _fresh() -> void:
	jet = A10InFlight.new()
	jet.setup(items.values())
	sw = jet.sw
	val = jet.val
	lit = jet.lit
	sw["stick"] = 0.0
	for id: String in ["pedal_l", "pedal_r", "eject_l", "eject_r"]: sw[id] = 0.0


func fire_handle(e: int) -> String:
	return ["fire_l", "fire_r"][e]


func brakes_set() -> bool:
	return at("emer_brake") == 1


func note(id: String) -> String:
	return "" if id == "stick" else A10Effects.note(jet, id)


# --- starting ------------------------------------------------------------------------------------------
func steps() -> Array:
	var out := A10Checklist.STEPS.filter(func(st: Array) -> bool: return not st[1] in LEFT_OUT)
	return out + ARMING


func step_done(key: String) -> bool:
	if key.begins_with("sta_"): return jet.selected.has(int(key.substr(4)))
	return A10Checklist.reached(jet, key)


func step_note(key: String) -> String:
	return A10Checklist.note(jet, key)


func ready_words() -> String:
	return "READY. POWER forward to roll, lift the nose at the speed shown."


func cold() -> void:
	_fresh()
	jet.canopy = air["canopy"]
	jet.trim = {"pitch": 0.2, "roll": -0.1, "yaw": 0.08}
	_cut = [true, true]
	_thr_was = [-0.2, -0.2]
	_disch_was = 1
	_asked.clear()
	_flap_seen = _notch()
	_gear_seen = air["gear_up"]
	_canopy_seen = air["canopy_to"]
	_brake_seen = air["air_brake_to"] > 0.5
	put("flap_lever", _flap_seen)
	put("gear", 0 if _gear_seen else 1)
	put("canopy", 0 if _canopy_seen else 2)
	put("speedbrake", 2 if _brake_seen else 0)
	jet.qnh = QNH
	jet.field_elev = float(air["alt"]) - float(air["agl"])
	var way := roundi(float(air["hdg"]) / 10.0)
	const SAID := ["zero", "one", "two", "three", "four", "five", "six", "seven", "eight", "niner"]
	@warning_ignore("integer_division")
	jet.tower_words = "altimeter two-niner-niner-two, runway %s-%s" % [SAID[way / 10], SAID[way % 10]]
	jet.pos = air["pos"]
	var to := [[air["base"], "BASE"]]
	for lz: Dictionary in MapLayout.LANDING_ZONES:
		to.append([Vector3(lz["center"].x, 0.0, lz["center"].y), String(lz["name"])])
	jet.know(to)
	jet.find_way()
	changed.append("all")


const FLYING := {"boost_main_l": 0, "boost_main_r": 0, "boost_wing_l": 0, "boost_wing_r": 0, "fire_l": 0, "fire_r": 0, "eng_l": 1, "eng_r": 1, "alt_baro": 0.55,
	"emer_brake": 0, "seat_arm": 0, "pitot": 0, "master_arm": 0, "gun_rate": 0, "release": 5, "rip_qty_0": 0, "rip_qty_1": 1, "fuzing": 3, "hud_mode": 3, "eo_pwr": 1, "aim9_mode": 2}


## Both engines, everything aligned, the weapons armed.
func quick_start(speed: float) -> void:
	for id: String in FLYING: put(id, FLYING[id])
	for e in 2:
		_cut[e] = false
		jet.ruined[e] = not (air["engine_ok"] as Array)[e]
	put("battery", 0)
	put("inverter", 0)
	if speed < 0.9:
		jet.spool = true
		jet.spin = speed
	else:
		_warm()


func _warm() -> void:
	jet.spool = false
	var flap := at("flap_lever")
	var folded := sw["stick"] as float
	jet.canopy = air["canopy"]
	jet.warm_start()
	jet.apu_rpm = 0.0; jet.apu_lit = false; jet.apu_egt = 60.0
	for e in 2:
		if jet.ruined[e]:
			jet.burning[e] = false
			jet.core[e] = 0.0
	for id: String in FLYING: put(id, FLYING[id])
	put("flap_lever", flap)
	put("stick", folded)
	put("canopy", 0 if air["canopy_to"] else 2)
	if air["on_ground"] and air["canopy_to"]: asks.append("canopy_shut")
	jet.nws = true
	jet.trim = {"pitch": 0.0, "roll": 0.0, "yaw": 0.0}
	jet.eo = A10Systems.SETTLE["eo"]
	jet.aim9 = A10Systems.SETTLE["aim9"]
	for n: int in BOMB_PYLONS: jet.selected[n] = true
	if air["night"]:
		for id: String in ["lt_eng", "lt_flt", "lt_aux", "lt_con", "arm_lts"]:
			if knob(id) < 0.1: put(id, 0.5)
	jet._cautions = {}
	jet.events.clear()
	changed.append("all")


func quick_stop() -> void:
	_cut = [true, true]
	jet.spool = false


func set_lights(yes: bool, dark: bool) -> void:
	put("master_ext", 0 if yes else 1)
	put("lt_anti", 0 if yes else 1)
	put("lt_pos", 2 if yes and dark else 1)


func set_landing(yes: bool) -> void:
	put("ldg_lights", 0 if yes else 1)


func arm_flares(yes: bool) -> void:
	flares_auto = yes


func unsteady() -> String:
	return "SAS is off: you fly on the bare stick"


func press(id: String) -> void:
	if id != "stick": jet.press(id)


# --- every moment ------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	super(dt)
	_tell(dt)
	_levers()
	jet.step(dt)
	_ask()
	jet.asks.clear()


## How the aircraft moves and what is left in it.
func _tell(_dt: float) -> void:
	var g: bool = air["on_ground"]
	jet.ground = g
	jet.ias = air["ias"]; jet.alt_ft = air["alt"]; jet.agl = air["agl"]
	jet.pitch = air["pitch"]; jet.roll = air["bank"]; jet.heading = air["hdg"]
	jet.vsi = lerpf(jet.vsi, air["fpm"], 0.15)
	jet.g_load = air["g"]
	jet.slip = air["slip"]
	jet.aoa = clampf(10.0 + 1.2 * float(air["alpha"]), 0.0, 30.0) if float(air["ias"]) > 50.0 else 0.0
	jet.path = air["path"]
	jet.gun_line = 0.0 if not g else -0.6
	jet.gun_spot = air["gun_spot"] if at("master_arm") == 0 and at("gun_rate") != 1 else Vector2.INF
	jet.pos = air["pos"]
	jet.find_way()
	jet.gear_pos = air["gear"]
	var f: float = air["flap"]
	jet.real = {"flaps": f * 14.0 if f < 0.5 else 7.0 + (f - 0.5) * 26.0, "brakes": air["air_brake"], "canopy": air["canopy"]}
	jet.bombs_on = air["stations"]
	jet.weapon_text = air["weapon_text"]
	jet.target_spot = air["target_spot"]
	jet.target_locked = air["locked"]
	var gone := {}
	if int(air["aim9_left"]) == 0: gone[11] = true
	for k in 2:
		if not (air["missile_nodes"] as Array)[k]: gone[[3, 9][k]] = true
	jet.fired_off = gone
	no_missiles = _missile_why(String(air["weapon"]))
	jet.bomb_spot = air["bomb_spot"] if at("release") in [2, 3, 5, 6] and not jet.from_stations().is_empty() else Vector2.INF
	jet.bomb_time = air["bomb_time"]
	jet.rounds = float(air["gun"])
	jet.gun_firing = air["firing"]
	jet.chaff = air["chaff"]
	jet.flare = air["flares"]
	jet.chaff_count = mini(jet.chaff_count, jet.chaff)
	jet.flare_count = mini(jet.flare_count, jet.flare)
	# the wings are emptied first
	var lbs := float(air["fuel_kg"]) * LB
	var wing := clampf(lbs - 6600.0, 0.0, 4000.0) * 0.5
	var main := (lbs - wing * 2.0) * 0.5
	jet.fuel = {"main_l": main, "main_r": main, "wing_l": wing, "wing_r": wing}
	jet.lines = [air["hyd"][0], air["hyd"][1]]
	jet.fires = air["fire"]
	for e in 2:
		if not (air["engine_ok"] as Array)[e]: jet.ruined[e] = true
	var used := 2 - int(air["bottles"])
	jet.discharged = [used >= 1, used >= 2]
	jet.clock_s = float(air["hour"]) * 3600.0 + float(air["minute"]) * 60.0 + fmod(t, 60.0)
	jet.heard.clear()
	var look := Basis(Vector3.UP, -deg_to_rad(float(air["hdg"])))
	_tracked = false
	for r: Dictionary in air["radars"]:
		jet.heard.append([RadarDefence.on_scope(air["pos"], look, r["pos"]), String(r["tag"]), int(r["level"])])
		if int(r["level"]) != RadarDefence.Level.SEARCH: _tracked = true
	jet.spin = clampf(float(air["rpm"]), 0.0, 1.0)
	if jet.spool and jet.spin > 0.97: _warm()


## The throttles: a finger moves the POWER lever with them, and they follow it.
func _levers() -> void:
	for e in 2:
		var id: String = ["thr_l", "thr_r"][e]
		var x: float = sw[id]
		if not is_equal_approx(x, _thr_was[e]):
			_cut[e] = x < -0.001
			if not _cut[e] and _thr_was[e] >= -0.001: power_lever = x
		sw[id] = -0.2 if _cut[e] else (power_lever if power_lever >= 0.0 else float(air["collective"]))
	for id: String in ["eject_l", "eject_r", "canopy_jett"]:
		if at(id) == 1:
			put(id, 0)
			if id.begins_with("eject"): pull_seat(at("seat_arm") == 0)
			else: jet.press(id)


func _notch() -> int:
	return roundi(float(air["flap_to"]) * 2.0)


func _ask() -> void:
	# the levers of the systems creep when their friction is loose: the real ones here do not
	for e in 2:
		sw[["thr_l", "thr_r"][e]] = -0.2 if _cut[e] else (power_lever if power_lever >= 0.0 else float(air["collective"]))
		_thr_was[e] = sw[["thr_l", "thr_r"][e]]
		share[e] = 1.0 if jet.burning[e] and (jet.core[e] > 50.0 or jet.spool) else 0.0
	running = share[0] + share[1] > 0.0
	dc = jet.dc_ess
	for a in jet.asks:
		match a:
			"bomb": asks.append("bomb")
			"jettison": pass
	# chaff and flares left the dispensers
	if jet.chaff < int(air["chaff"]): asks.append("chaff")
	if jet.flare < int(air["flares"]): asks.append("flare")
	# weapons
	no_guns = _gun_why()
	no_bombs = jet.bombs_why()
	var plan := jet.bomb_plan()
	bomb_run = plan
	bombs_dud = at("fuzing") == 1
	bombs_from = jet.from_stations() if not jet.asks.has("jettison") else jet.jett
	if jet.asks.has("jettison"): asks.append("jettison")
	trigger = held("trigger")
	# controls
	stab_ok = (jet.on("sas_pit_l") or jet.on("sas_pit_r")) and (jet.on("sas_yaw_l") or jet.on("sas_yaw_r")) or jet.spool
	var press_ok := [jet.hyd[0] > 900.0, jet.hyd[1] > 900.0]
	boost = 1.0 if press_ok[0] and press_ok[1] else (0.85 if press_ok[0] or press_ok[1] else 0.5)
	toe_brakes = air["on_ground"] and (held("pedal_l") or held("pedal_r"))
	rwr_on = jet.rwr >= A10Systems.SETTLE["rwr"]
	var ext := A10Effects.lights(jet)
	nav_lights = jet.ac and jet.on("master_ext") and (jet.on("lt_anti") or at("lt_pos") != 1)
	landing_light = ext["landing"] > 0.0 or ext["taxi"] > 0.0
	var left: bool = press_ok[0] or jet.spool
	# levers that move something of the aircraft
	var notch := _notch()
	_lever("flap_lever", notch, _flap_seen, "flaps_%d" % at("flap_lever"), "" if left else "FLAPS: no pressure in the left hydraulic system")
	_flap_seen = notch
	var up: bool = air["gear_up"]
	_lever("gear", 0 if up else 1, 0 if _gear_seen else 1, "gear", "" if left or at("gear") == 1 else "LANDING GEAR: no pressure in the left hydraulic system")
	_gear_seen = up
	var open: bool = air["canopy_to"]
	if open != _canopy_seen: put("canopy", 0 if open else 2)
	elif at("canopy") == 0 and not open and dc:
		if air["on_ground"]: asks.append("canopy_open")
		else: put("canopy", 2)
	elif at("canopy") == 2 and open and dc: asks.append("canopy_shut")
	_canopy_seen = open
	var out: bool = air["air_brake_to"] > 0.5
	if out != _brake_seen: put("speedbrake", 2 if out else 0)
	elif at("speedbrake") == (0 if out else 2):
		if left: asks.append("air_brake")
		else:
			put("speedbrake", 2 if out else 0)
			say("SPEED BRAKES: no pressure in the left hydraulic system")
	_brake_seen = out
	# fire bottles
	var fx := at("fire_disch")
	if fx != 1 and _disch_was == 1:
		if not dc: say("FIRE BOTTLES: no power")
		elif at("fire_l") + at("fire_r") + at("fire_apu") == 0: say("Pull a FIRE handle first: it aims the bottle")
		elif jet.discharged[0] and jet.discharged[1]: say("Both fire bottles are empty")
		else: asks.append("bottle")
	_disch_was = fx
	for w in jet.events:
		if w.begins_with("say:"): say(w.substr(4))
		else: sounds.append(w)
	jet.events.clear()
	if jet._master and not _master: sounds.append("caution")
	_master = jet._master


func _gun_why() -> String:
	if not jet.dc: return "GUN: no electrical power"
	if at("master_arm") != 0: return "GUN: MASTER ARM is not at ARM"
	if at("gun_rate") == 1: return "GUN: GUN RATE is at SAFE"
	if jet.hyd[0] < 1500.0: return "GUN: no pressure in the left hydraulic system"
	if air["on_ground"] and not on("gnd_safety"): return "GUN: WEIGHT ON WHEELS"
	return ""


func _missile_why(id: String) -> String:
	if id not in ["agm65", "aim9"]: return ""
	var what: String = JetWeapons.NAMES[id]
	if not jet.dc: return "%s: no electrical power" % what
	if at("master_arm") != 0: return "%s: MASTER ARM is not at ARM" % what
	if id == "agm65":
		if at("eo_pwr") == 2: return "MAVERICK: EO PWR is OFF"
		return "" if jet.eo >= A10Systems.SETTLE["eo"] else "MAVERICK: warming up, %d s" % ceili(A10Systems.SETTLE["eo"] - jet.eo)
	if at("aim9_mode") == 0: return "AIM-9: AIM-9 MODE is OFF"
	return "" if jet.aim9 >= A10Systems.SETTLE["aim9"] else "AIM-9: cooling, %d s" % ceili(A10Systems.SETTLE["aim9"] - jet.aim9)


# --- light and sound ---------------------------------------------------------------------------------------
func circuits() -> Array:
	return Array(jet.circuits())


func flood() -> Vector3:
	return Vector3(1.0, 0.86, 0.62) * jet.flood() * 0.4


## The loops of the headset; engines, gun and wind come from the aircraft's own sound.
func hum() -> Dictionary:
	var h := A10Effects.hum(jet)
	h.erase("eng_l")
	h.erase("eng_r")
	h.erase("growl")
	h["apu"] = jet.apu_rpm / 100.0
	if not air["on_ground"] and jet.aoa > 21.5 and jet.ac: h["stall"] = clampf((jet.aoa - 21.0) * 0.25, 0.3, 1.0)
	return h
