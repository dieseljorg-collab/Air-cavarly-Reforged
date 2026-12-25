class_name A10Systems
extends RefCounted
## What the A-10A's switches do: batteries and generators, the APU, two TF34 engines, fuel,
## hydraulics, flight controls, warning lights, weapons, navigation, radios, oxygen and lights.
## No drawing and no nodes in here, so it runs in tests on its own.
##
## In:  `sw`   control id -> setting (place in the control's list of names, or 0..1 for knobs)
## Out: `val`  instrument -> reading,  `lit` lamp -> 0..1,  `events` things that just happened
##
## Numbers are public-knowledge approximations of the aircraft, tuned to feel right.
## The long waits (gyros, inertial alignment) are shortened; see SETTLE.

const SETTLE := {"hars": 45.0, "ins_fast": 40.0, "ins_norm": 90.0, "eo": 30.0, "tacan": 4.0, "rwr": 5.0, "tisl": 20.0, "hud": 3.0, "aim9": 12.0}
const TANKS := {"main_l": 3300.0, "main_r": 3300.0, "wing_l": 2000.0, "wing_r": 2000.0}
const FIELD_ELEV := 164.0                 # feet: the desert air base
const QNH := 30.02
const TOWER_KHZ := 289400
const TACAN_CH := 25
const ILS_FREQ := 10930
## Places in the inertial computer: destination number -> bearing and nautical miles from the ramp.
const DEST := [[0, 0.0], [318, 41.6], [341, 63.0], [12, 88.4], [355, 104.7], [290, 77.2], [268, 52.1], [301, 120.5], [170, 34.9], [138, 21.3]]
const HERE := Vector2(28.94, 47.7917)      # the ramp: degrees north, degrees east
const STATION := {"brg": 318.0, "nm": 41.6}

## station -> [what hangs there, how many]
const LOAD := {1: ["ECM POD", 1], 2: [], 3: ["AGM-65 MAVERICK", 1], 4: ["MK 82", 3], 5: ["MK 82", 1], 6: [], 7: ["MK 82", 1], 8: ["MK 82", 3], 9: ["AGM-65 MAVERICK", 1], 10: [], 11: ["AIM-9 SIDEWINDER", 2]}

var sw := {}
var val := {}
var lit := {}
var events: Array[String] = []            # for sounds and messages; the reader empties it

var t := 0.0
# electrical
var charge := 1.0                         # battery, 0..1
var gen := [false, false]
var apu_gen := false
var ac := false
var dc := false                           # main DC: generators through the converters
var dc_ess := false                       # battery bus: also from the battery
var ac_ess := false                       # instruments: also from the inverter
var conv := [false, false]
# power plant
var apu_rpm := 0.0
var apu_egt := 15.0
var apu_lit := false
var core := [0.0, 0.0]
var fan := [0.0, 0.0]
var itt := [15.0, 15.0]
var flow := [0.0, 0.0]
var oil := [0.0, 0.0]
var burning := [false, false]
var starting := [false, false]
var hot := [0.0, 0.0]                     # seconds over the temperature limit
var ruined := [false, false]
var fuel := {"main_l": 2950.0, "main_r": 2950.0, "wing_l": 1650.0, "wing_r": 1650.0}
var feed := [false, false]
# hydraulics and controls
var hyd := [0.0, 0.0]
var flaps := 0.0
var brakes_air := 0.0                     # speed brakes, 0..1
var trim := {"pitch": 0.35, "roll": -0.2, "yaw": 0.15}
var canopy := 1.0                         # 0 closed .. 1 open
var seat := 0.0
var nws := false
var fired_off := {}                       # stations emptied
var rounds := 1174.0
var firing := false
var ejected := false
# avionics
var hars := 0.0                           # seconds of gyro run-up
var ins := 0.0
var ins_need := 0.0
var ins_entry := ""
var eo := 0.0
var rwr := 0.0
var rwr_on := false
var rwr_set := {"search": true}           # which display choices are in
var tisl := 0.0
var aim9 := 0.0
var hud_t := 0.0
var tacan := 0.0
var sai := Vector2(38, 24)                # standby attitude: leans over when the gyro stops
var tumble := Vector2(-14, 31)            # main attitude with the gyros off
var nav := "tcn"
var selected := {}
var oxygen := 4.6
var o2_psi := 0.0
var cabin_c := 41.0
var shield_c := 38.0
var breath := 0.0
var g_max := 1.0
var gyro_drift := 0.0                     # degrees the free gyro has wandered (HARS in DG)
var pitot_c := 38.0
var aar_door := 0.0                       # refuelling door, 0 shut .. 1 open
var gear_brake := 1.0                     # stored pressure for the emergency brake
var horn := false
var ladder := false
var canopy_lost := false
var gear_forced := false                  # handle raised past the downlock: the ground pins hold the wheels
var horn_off := false
var discharged := [false, false]
var chaff := 60
var flare := 30
var ripple: Array = []                    # [seconds to go, station] still to be released
var chaff_count := 60                     # what the counters on the panel say
var flare_count := 30
var salvo: Array = []                     # [seconds to go, "chaff" or "flare"] still to be thrown out
var keys_loaded := true                   # secure voice
var presets := {"uhf": {}, "vhf": {}, "fm": {}}      # channel -> kHz kept with the LOAD button
var ecm_on := {}                          # jamming programs chosen
var tape := 0.0                           # seconds on the video recorder's cassette
var film := 0.0                           # seconds of gun camera film used
# inertial computer: places 0-9 and the mark points A-F
var places: Array = []                    # [bearing from the ramp, nautical miles, name]
var ins_dest := 0                         # place shown on the DEST page
var ins_str := 1                          # place steered to
var ins_letters := false                  # LTR: the keys give letters
var ins_fault := ""
var ins_km := false
var _marks := 0
var _last_key := ""
var _springs := {}
var iff_code_loaded := true
var _cautions := {}
var _master := false
var _blink := 0.0
var _said := {}

# the aircraft's movement: a parked aeroplane, until it can fly
var ground := true
var ias := 0.0
var alt_ft := FIELD_ELEV
var pitch := 1.5
var roll := 0.0
var heading := 318.0
var vsi := 0.0
var g_load := 1.0
var aoa := 0.0
var slip := 0.0
var path := Vector2.INF                   # where it is going, degrees right and up of the nose; INF: parked
var gear_pos := 1.0                       # 1 down and locked .. 0 up
var agl := 0.0
# the aiming marks of the head-up display, degrees right and up of the nose; INF = nothing to show
var gun_line := -0.6
var gun_spot := Vector2.INF
var bomb_spot := Vector2.INF
var bomb_time := 0.0                      # seconds the next bomb would fall
var heard: Array = []                     # radars on the warning scope: [place on it, letter, RadarDefence.Level]
# where it is
var field_elev := FIELD_ELEV
var qnh := QNH
var here := HERE
var station := STATION.duplicate()
var tower_words := "altimeter three-zero-zero-two, runway three-two"
var clock_s := 7.0 * 3600.0 + 24.0 * 60.0


func setup(items: Array) -> void:
	places.clear()
	for k in 16:
		places.append([DEST[k][0], DEST[k][1], ["BASE", "TACAN"][k] if k < 2 else "POINT %d" % k] if k < 10 else [0.0, 0.0, "EMPTY"])
	for it: Dictionary in items:
		if it.has("start") and it["kind"] in ["toggle", "rotary", "knob", "knob_pull", "lever", "breaker", "pull", "throttle", "wheel", "spot", "hat", "pedal"]:
			sw[it["id"]] = it["start"]
		elif it["kind"] in ["button", "canopy"]:
			sw[it["id"]] = 0
	sw["hsi_crs_set"] = 318.0 / 360.0
	sw["hsi_hdg_set"] = 138.0 / 360.0
	sw["canopy_shell"] = 1.0
	sw["uhf_f0"] = 0; sw["uhf_f1"] = 8; sw["uhf_f2"] = 9; sw["uhf_f3"] = 4
	sw["vhf_f0"] = 9; sw["vhf_f1"] = 4; sw["fm_f0"] = 0; sw["fm_f1"] = 6
	sw["ils_mhz"] = 1; sw["ils_khz"] = 2
	sw["alt_baro"] = 0.42
	sw["speedbrake"] = 1


## Ready to taxi: both engines, everything aligned. (The AUTO button of the start checklist, tests
## and pictures use it; a pilot does this by hand.)
func warm_start() -> void:
	for id: String in ["battery", "inverter", "boost_main_l", "boost_main_r", "boost_wing_l", "boost_wing_r", "apu", "anti_skid", "oxy_sup", "seat_arm", "lt_anti", "master_ext"]:
		sw[id] = 0
	apu_rpm = 100.0; apu_lit = true; apu_egt = 420.0
	for e in 2:
		core[e] = 57.5; fan[e] = 24.0; itt[e] = 505.0; hyd[e] = 3000.0; oil[e] = 59.0
		burning[e] = true
		sw["thr_" + "lr"[e]] = 0.0
	step(0.02)
	for id: String in ["sas_yaw_l", "sas_yaw_r", "sas_pit_l", "sas_pit_r", "sai_cage"]:
		sw[id] = 0
	sw["apu"] = 1
	sw["canopy"] = 2; canopy = 0.0
	sw["flap_lever"] = 1; flaps = 7.0
	sw["hud_mode"] = 2; sw["tcn_mode"] = 2; sw["uhf_mode"] = 1; sw["iff_master"] = 3
	sw["ins_mode"] = 3; ins_need = SETTLE["ins_fast"]; ins = ins_need
	hars = SETTLE["hars"]; hud_t = SETTLE["hud"]; tacan = SETTLE["tacan"]
	if not rwr_on: press("rwr_power")
	rwr = SETTLE["rwr"]
	_cautions = {}
	step(0.02)
	_master = false


# --- reading switches ----------------------------------------------------------------------------------
func at(id: String) -> int:
	return int(round(sw.get(id, 0)))


## Hot air from an engine or the APU is on hand.
func _bleeding() -> bool:
	return on("bleed") and (apu_rpm > 88.0 or core[0] > 50.0 or core[1] > 50.0)


## A two-place switch in its upper (ON) place.
func on(id: String) -> bool:
	return at(id) == 0


func held(id: String) -> bool:
	return at(id) == 1


## A circuit breaker pushed in.
func cb(id: String) -> bool:
	return at("cb_" + id) == 1


func pulled(id: String) -> bool:
	return sw.get(id, 0.0) > 0.5


func knob(id: String) -> float:
	return sw.get(id, 0.0)


func say(s: String) -> void:
	events.append("say:" + s)


func sound(s: String) -> void:
	events.append(s)


func has_store(n: int) -> bool:
	return not LOAD[n].is_empty() and not fired_off.has(n)


# --- buttons: things that happen once, when pressed --------------------------------------------------
func press(id: String) -> void:
	if id.begins_with("sta_"):
		var n := int(id.substr(4))
		if dc_ess:
			if selected.has(n): selected.erase(n)
			else: selected[n] = true
		return
	if id.begins_with("nav_") and id != "nav_ptr":
		if ac_ess:
			nav = id.substr(4)
		return
	if id.begins_with("ins_k"):
		_ins_key(id.substr(5))
		return
	if id.begins_with("ins_l"):
		_ins_line(id.substr(5))
		return
	if id.ends_with("_load"):
		var radio := id.get_slice("_", 0)
		if radio_on(radio):
			presets[radio][at(radio + "_preset")] = int(val.get(radio + "_khz", 0))
			sound("tone"); say("%s channel %d is now %.3f" % [{"uhf": "UHF", "vhf": "VHF/AM", "fm": "VHF/FM"}[radio], at(radio + "_preset") + 1, val.get(radio + "_khz", 0) / 1000.0])
		return
	if id.begins_with("ecm_") and id.length() == 5:
		var k := int(id.substr(4))
		if ecm_ready():
			if ecm_on.has(k): ecm_on.erase(k)
			else: ecm_on[k] = true
		return
	match id:
		"master_caution":
			_master = false
		"rwr_power":
			rwr_on = not rwr_on
		"rwr_mode", "rwr_search", "rwr_handoff", "rwr_alt", "rwr_sep", "rwr_unknown":
			var k := id.substr(4)
			if rwr_on: rwr_set[k] = not rwr_set.get(k, false)
		"ladder":
			if dc_ess and not ladder:
				ladder = true
				sound("clunk"); say("The boarding ladder is down. The crew chief has to stow it")
		"canopy_jett":
			if not canopy_lost:
				canopy_lost = true
				sound("eject"); say("The canopy is blown off. RESET puts it back")
		"ecm_reset":
			ecm_on.clear()
		"ky_zero":
			if dc and keys_loaded:
				keys_loaded = false; say("The secure voice keys are wiped. The crew chief can load new ones")
		"dispense":
			_dispense()
		"ale_stop":
			if not salvo.is_empty(): say("Program stopped")
			salvo.clear()
		"chaff_reset":
			if dc: chaff_count = 60
		"flare_reset":
			if dc: flare_count = 30
		"g_suit":
			if _bleeding(): sound("hiss"); say("The G suit squeezes your legs")
			else: say("No air for the G suit: start an engine or the APU")
		"rds_reset":
			rounds = 1174.0
		"g_reset":
			g_max = g_load
		"jett_ext":
			_jettison([2, 3, 4, 5, 6, 7, 8, 9, 10])
		"jett_sel":
			if at("release") in [0, 1, 7]:           # RACK, MSL, STORE
				_jettison(selected.keys())
			elif dc_ess:
				say("Turn the RELEASE MODE knob to RACK, MSL or STORE to jettison")
		"hars_erect":
			if ac_ess: hars = maxf(hars, SETTLE["hars"] - 8.0)
		"downlock":
			pass
		"tems":
			if dc: say("TEMS: engine data recorded")
		"line_check":
			if not on("rcvr_door"):
				say("Open the air refuelling door first")
			elif dc:
				var shut: Array[String] = []
				for f: Array in [["fill_wing_l", "left wing"], ["fill_wing_r", "right wing"], ["fill_main_l", "left main"], ["fill_main_r", "right main"]]:
					if on(f[0]): shut.append(f[1])
				say("Refuelling line check good: all tanks fill" if shut.is_empty() else "Line check: " + ", ".join(shut) + " will not fill")
		"uhf_tone":
			if dc_ess and at("uhf_mode") > 0: sound("tone")
		"mic":
			_transmit()
		"pickle":
			_release()
		"lg_silence":
			horn_off = true
		"tisl_enter":
			if tisl >= SETTLE["tisl"]:
				say("TISL: laser code %d%d%d%d, target %d,000 ft below, range %s" % [at("tisl_code_0"), at("tisl_code_1"), at("tisl_code_2"), at("tisl_code_3"), at("tisl_alt_0") * 10 + at("tisl_alt_1"), ["over 10 miles", "5 to 10 miles", "under 5 miles"][at("tisl_rng")]])
		"nws":
			nws = not nws if hyd[0] > 900 and dc_ess else false
			say("Nosewheel steering " + ("ON" if nws else "OFF: needs left hydraulic pressure"))
		"eject_l", "eject_r":
			if at("seat_arm") == 0: ejected = true; sound("eject")
			else: say("The seat is SAFE: move the seat lever to ARMED first")
		"trim_hat":
			pass


func _jettison(which: Array) -> void:
	if not dc_ess or not (cb("stores_jett_1") or cb("stores_jett_2")):
		return
	if ground and at("gnd_safety") == 1:
		say("Jettison is blocked by the weight on the wheels")
		return
	var n := 0
	for s: int in which:
		if has_store(s):
			fired_off[s] = true; n += 1
	if n:
		sound("clunk"); say("%d stations jettisoned" % n)


func _release() -> void:
	if at("master_arm") != 0 or not dc_ess or at("release") in [0, 1, 4, 7]:
		return
	if ground and at("gnd_safety") == 1:
		say("Weapon release is blocked by the weight on the wheels")
		return
	var from: Array = []
	for n: int in selected.keys():
		if has_store(n) and n not in [1, 11]:
			from.append(n)
	from.sort()
	var many := 1
	match at("release"):
		3: many = 2
		5: many = 2 * maxi(1, at("rip_qty_0") * 10 + at("rip_qty_1"))
		6: many = maxi(1, at("rip_qty_0") * 10 + at("rip_qty_1"))
	var gap := maxf(0.05, (at("rip_int_0") * 10 + at("rip_int_1")) * 0.01)
	var pair := at("release") in [3, 5]
	for k in mini(many, from.size()):
		@warning_ignore("integer_division")
		ripple.append([gap * (k / 2 if pair else k), from[k]])


func _let_go(n: int) -> void:
	fired_off[n] = true
	sound("clunk")
	var fuze := ""
	if LOAD[n][0].begins_with("MK"):
		fuze = ", %s fuze armed" % ["nose", "", "tail", "nose and tail"][at("fuzing")] if at("fuzing") != 1 else ", SAFE: it will not explode"
	say("Station %d released: %s%s" % [n, LOAD[n][0], fuze])


## The frequency a radio really uses: the dials, the preset channel or the guard channel.
func freq(radio: String) -> int:
	if at(radio + "_sel") == (1 if radio == "uhf" else 2) and presets[radio].has(at(radio + "_preset")):
		return presets[radio][at(radio + "_preset")]
	if radio == "uhf":
		if at("uhf_sel") == 2: return 243000
		if at("uhf_sel") == 1: return 289400 if at("uhf_preset") == 0 else 225000 + at("uhf_preset") * 7350
		return int(val.get("uhf_khz", 0))
	var am := radio == "vhf"
	match at(radio + "_sel"):
		0: return 121500 if am else 40500
		2: return (124000 if am else 36000) + at(radio + "_preset") * (825 if am else 1250)
	return int(val.get(radio + "_khz", 0))


func radio_on(radio: String) -> bool:
	if radio == "uhf": return dc_ess and at("uhf_mode") > 0 and cb("uhf_comm")
	return dc and at(radio + "_mode") > 0


func _transmit() -> void:
	var sel := at("ic_sel")
	if not dc_ess or not cb("inter_comm"):
		return
	if sel == 1:
		if not keys_loaded and dc:
			keys_loaded = true
			say("CREW CHIEF: \"New voice keys are in, sir.\"")
			return
		say("CREW CHIEF: \"" + _chief() + "\"")
		return
	if sel == 4:
		say("No HF radio is fitted to this aircraft")
		return
	var radio: String = ["uhf", "", "vhf", "fm", ""][sel]
	if not radio_on(radio):
		say("The %s radio has no power" % radio.to_upper())
		return
	var f := freq(radio)
	var who: String = {TOWER_KHZ: "TOWER", 243000: "GUARD", 124000: "AWACS", 121500: "GUARD", 36000: "BULLDOG 6"}.get(f, "")
	if cipher() == radio and at(radio + "_sel") != (2 if radio == "uhf" else 0):
		say("Sent in cipher on %.3f: nobody here has your key" % (f / 1000.0) if keys_loaded else "Secure voice has no key loaded")
	elif who == "TOWER":
		var id := ""
		if at("iff_ident") != 1 and iff_works(): id = "Ident observed, squawk %d%d%d%d. " % [at("iff_3_0"), at("iff_3_1"), at("iff_3_2"), at("iff_3_3")]
		say("TOWER: \"Hog one-one, " + id + tower_words + ", " + ("taxi when ready.\"" if burning[0] and burning[1] else "start approved.\""))
	elif who == "GUARD":
		say("GUARD: \"Station calling on guard, get off this frequency unless it is an emergency.\"")
	elif who == "AWACS":
		say("AWACS: \"Hog one-one, picture clear.\"")
	elif who != "":
		say("BULLDOG 6: \"Hog one-one, good to hear you. Armour to our north, call when airborne.\"")
	else:
		say("No answer on %.3f %s" % [f / 1000.0, radio.to_upper()])


## The radio that talks in cipher: "uhf", "fm" or none.
func cipher() -> String:
	return ["uhf", "", "fm"][at("ky_mode")] if on("ky_pwr") and dc else ""


func iff_works() -> bool:
	return at("iff_master") >= 2 and ac and cb("iff")


func _chief() -> String:
	if burning[0] and burning[1]:
		return "Two good engines, sir. Pins are out, she's all yours."
	if apu_lit:
		return "APU's running clean. Fire guard posted, clear to start engines."
	return "Chocks in, ground's clear. Start the APU when you're ready."


## The keyboard of the inertial computer fills the bottom line of its display.
func _ins_key(k: String) -> void:
	if at("ins_mode") == 0 or not ac_ess:
		return
	var again := k == _last_key
	_last_key = k
	match k:
		"clr":                                # once: the last character. Twice: the whole line
			ins_entry = "" if again else ins_entry.left(-1)
		"use":
			ins_letters = not ins_letters
		"fack":
			ins_fault = ""
		"mrk":
			if at("ins_mode") == 4: ins = ins_need; say("INS position updated over this point")
			else:
				var n := 10 + _marks % 6
				_marks += 1
				places[n] = [0.0, 0.0, "MARK " + "ABCDEF"[n - 10]]
				say("This place is kept as mark point " + "ABCDEF"[n - 10])
		"dot":
			if ins_entry.length() < 14: ins_entry += "."
		_:
			var letters: String = ["", "", "ABC", "DEF", "GHJ", "KLM", "NPQ", "RST", "UVW", "XYZ"][int(k)]
			if ins_letters and letters != "":
				var was := letters.find(ins_entry.right(1)) if ins_entry != "" and again else -1
				if was >= 0: ins_entry = ins_entry.left(-1) + letters[(was + 1) % 3]      # the same key again: its next letter
				elif ins_entry.length() < 14: ins_entry += letters[0]
			elif ins_entry == "" and at("ins_disp") in [0, 2] and k in ["2", "4", "6", "8"]:
				ins_entry = {"2": "N", "4": "W", "6": "E", "8": "S"}[k]
			elif ins_entry.length() < 14:
				ins_entry += k


## A key beside the display puts the bottom line into the line it points at.
func _ins_line(k: String) -> void:
	if at("ins_mode") == 0 or not ac_ess:
		return
	var page := at("ins_disp")
	if page == 4 and k == "l1":
		ins_km = not ins_km
		return
	if ins_entry == "":
		return
	var good := false
	match [page, k]:
		[3, "l1"]:
			var n := "0123456789ABCDEF".find(ins_entry)
			good = n >= 0 and ins_entry.length() == 1
			if good: ins_str = n
		[2, "l1"]:
			var n := "0123456789ABCDEF".find(ins_entry)
			good = n >= 0 and ins_entry.length() == 1
			if good: ins_dest = n
		[2, "r1"]:
			good = true
			places[ins_dest][2] = ins_entry.left(8)
		[2, "l2"], [2, "l3"]:
			var x := _angle(ins_entry, "NS" if k == "l2" else "EW")
			good = not is_nan(x)
			if good:
				var c := place_at(ins_dest)
				if k == "l2": c.x = x
				else: c.y = x
				_put_place(ins_dest, c)
		[0, "l2"], [0, "l3"]:                 # the present position: the computer checks it against its own
			var x := _angle(ins_entry, "NS" if k == "l2" else "EW")
			good = not is_nan(x)
			if good and absf(x - (here.x if k == "l2" else here.y)) > 0.05: ins_fault = "CHECK POSITION"
	if good: ins_entry = ""
	else: ins_fault = "FORMAT ERROR"


## "N2912.5" -> 29.208 degrees. Not a number when it makes no sense.
static func _angle(t: String, sides: String) -> float:
	if t.length() < 4 or not t[0] in sides: return NAN
	var n := t.substr(1)
	if not n.is_valid_float(): return NAN
	var x := n.to_float()
	var d := floorf(x / 100.0)
	var m := x - d * 100.0
	if m >= 60.0 or d > (90.0 if sides == "NS" else 180.0): return NAN
	return (d + m / 60.0) * (1.0 if t[0] == sides[0] else -1.0)


## A place of the inertial computer in degrees north and east.
func place_at(n: int) -> Vector2:
	var b := deg_to_rad(places[n][0])
	return here + Vector2(cos(b) * places[n][1] / 60.0, sin(b) * places[n][1] / (60.0 * cos(deg_to_rad(here.x))))


func _put_place(n: int, c: Vector2) -> void:
	var d := Vector2((c.x - here.x) * 60.0, (c.y - here.y) * 60.0 * cos(deg_to_rad(here.x)))
	places[n] = [fposmod(rad_to_deg(atan2(d.y, d.x)), 360.0), d.length(), places[n][2]]


## A spring-loaded switch was just moved off its middle: -1, 1, or 0 when it was not.
func _nudge(id: String) -> int:
	var now := at(id) - 1
	var was: int = _springs.get(id, 0)
	_springs[id] = now
	return now if now != was else 0


## The chaff and flare button: what comes out follows the two knobs of the ALE-40.
func _dispense() -> void:
	if not ale_ready():
		say("The dispensers are blocked by the weight on the wheels" if dc and (at("ale_chaff") > 0 or at("ale_flare") > 0) else "The chaff and flare dispenser is off")
		return
	for k: int in [0, 1, 4, 8][at("ale_chaff")]: salvo.append([k * (0.25 if at("ale_chaff") == 2 else 0.6), "chaff"])
	for k: int in [0, 1, 4][at("ale_flare")]: salvo.append([k * 1.2, "flare"])
	salvo.sort_custom(func(a: Array, b: Array) -> bool: return a[0] < b[0])


# --- the clock ticks -------------------------------------------------------------------------------------
func step(dt: float) -> void:
	t += dt
	clock_s += dt
	_blink = fposmod(_blink + dt * 3.0, 2.0)
	_electrical(dt)
	_fuel(dt)
	_apu(dt)
	for e in 2:
		_engine(e, dt)
	_hydraulics(dt)
	_controls(dt)
	_avionics(dt)
	_weapons(dt)
	_cabin(dt)
	_lamps()
	_readings()


static func near(x: float, goal: float, rate: float) -> float:
	return move_toward(x, goal, rate)


static func lag(x: float, goal: float, dt: float, secs: float) -> float:
	return goal + (x - goal) * exp(-dt / secs)


func _electrical(dt: float) -> void:
	var batt := on("battery") and charge > 0.02
	for e in 2:
		gen[e] = core[e] > 50.0 and on("gen_" + "lr"[e]) and cb("gen_cont_" + "lr"[e])
	apu_gen = apu_rpm > 95.0 and on("apu_gen")
	ac = gen[0] or gen[1] or apu_gen
	conv[0] = ac and cb("converter_l")
	conv[1] = ac and cb("converter_r")
	var was := dc_ess
	dc = conv[0] or conv[1]
	dc_ess = dc or batt and cb("batt_bus_trans")
	ac_ess = ac or (dc_ess and at("inverter") != 1 and cb("inverter_pwr") and cb("inverter_cont"))
	if dc and on("battery"):
		charge = minf(1.0, charge + dt / 600.0)
	elif batt:
		charge -= dt / (900.0 if ac_ess else 1500.0)
	if dc_ess and not was:
		sound("relay")


func _apu(dt: float) -> void:
	var run := on("apu") and dc_ess and cb("apu_cont") and not pulled("fire_apu")
	var gas: bool = run and (fuel["main_l"] > 5.0) and cb("dc_fuel_pump")
	if run and (apu_rpm < 60.0 and dc_ess) or apu_lit and gas:
		if apu_rpm > 10.0 and gas and not apu_lit:
			apu_lit = true
			sound("apu_light")
		var push := 3.2 if not apu_lit else (4.6 if apu_rpm < 60.0 else 6.5)
		apu_rpm = near(apu_rpm, 100.0 if apu_lit else 18.0, push * dt)
	else:
		apu_rpm = near(apu_rpm, 0.0, (3.0 + apu_rpm * 0.05) * dt)
	if apu_lit and not gas:
		apu_lit = false
	var bleeding := 0.0
	for e in 2:
		if starting[e]: bleeding += 90.0
	var goal := 15.0
	if apu_lit:
		goal = 760.0 - maxf(0.0, apu_rpm - 55.0) * 7.6 + bleeding
	apu_egt = lag(apu_egt, goal, dt, 4.0 if goal > apu_egt else 9.0)


func air_for_start(e: int) -> bool:
	if not on("bleed") and apu_rpm < 90.0:
		return false
	return apu_rpm > 88.0 or core[1 - e] > 78.0 and on("bleed") and cb("bleed_air_" + "lr"[1 - e])


func _fuel(dt: float) -> void:
	var fire := ["fire_l", "fire_r"]
	for e in 2:
		var s: String = "lr"[e]
		var wing: bool = fuel["wing_" + s] > 1.0 and on("boost_wing_" + s) and ac
		var main: bool = fuel["main_" + s] > 1.0
		var other: bool = on("crossfeed") and fuel["main_" + "rl"[e]] > 1.0
		feed[e] = (wing or main or other) and not (pulled(fire[e]) and cb("fuel_shutoff_" + s))
		var use: float = flow[e] / 3600.0 * dt
		if wing: fuel["wing_" + s] = maxf(0.0, fuel["wing_" + s] - use)
		elif main: fuel["main_" + s] = maxf(0.0, fuel["main_" + s] - use)
		elif other: fuel["main_" + "rl"[e]] = maxf(0.0, fuel["main_" + "rl"[e]] - use)
	if at("fire_disch") != 1 and dc_ess:
		var b := 0 if at("fire_disch") == 0 else 1
		if not (pulled("fire_l") or pulled("fire_r") or pulled("fire_apu")):
			_hint("bottle", "Pull a FIRE handle first: it aims the bottle")
		elif not discharged[b]:
			discharged[b] = true
			sound("hiss")
			say("%s fire bottle discharged" % ["Left", "Right"][b])
	if apu_lit:
		fuel["main_l"] = maxf(0.0, fuel["main_l"] - 130.0 / 3600.0 * dt)
	if on("tk_gate"):
		var d: float = clampf((fuel["main_l"] - fuel["main_r"]) * 0.05, -20.0, 20.0) * dt
		fuel["main_l"] -= d; fuel["main_r"] += d


func pump_on(which: String, e: int) -> bool:
	return ac and on("boost_%s_%s" % [which, "lr"[e]]) and fuel["%s_%s" % [which, "lr"[e]]] > 1.0


func _engine(e: int, dt: float) -> void:
	var s: String = "lr"[e]
	var lever: float = sw.get("thr_" + s, -0.2)
	var idle := lever >= -0.001
	var mode := at("eng_" + s)                         # IGN, NORM, MOTOR
	var air := air_for_start(e)
	var valve: bool = air and dc_ess and cb("eng_start_" + s) and (mode == 2 or mode == 1 and idle and core[e] < 56.0 and not (burning[e] and core[e] > 56.0))
	starting[e] = valve and core[e] < 56.0
	var spark: bool = (starting[e] and mode != 2 or mode == 0) and dc_ess and (cb("ignitor_l_r_1") or cb("ignitor_l_r_2"))
	var gas: bool = idle and feed[e] and not (mode == 2) and not ruined[e]
	if burning[e] and not gas:
		burning[e] = false
		sound("engine_down")
	elif not burning[e] and gas and spark and core[e] > 11.0:
		burning[e] = true
		sound("engine_light")
	var x := maxf(0.0, lever)
	# core speed
	if burning[e]:
		var goal := 57.5 + 40.5 * pow(x, 0.82)
		if core[e] < 55.0:
			var help := 1.0 if starting[e] else 0.18
			core[e] += (0.9 + core[e] * 0.045) * help * dt
			if not starting[e] and core[e] < 30.0:      # not enough air: hung start
				core[e] = near(core[e], 18.0, 0.5 * dt)
		else:
			core[e] = lag(core[e], goal, dt, 1.4 if goal > core[e] else 1.9)
	elif starting[e] or valve:
		core[e] = lag(core[e], 27.0, dt, 7.0)
	else:
		core[e] = maxf(ias * 0.03, core[e] - (0.6 + core[e] * 0.07) * dt)
	fan[e] = lag(fan[e], core[e] * 0.42 if core[e] < 58.0 else 25.0 + (core[e] - 58.0) * 1.9, dt, 1.2) if core[e] > 0.1 else maxf(0.0, fan[e] - dt * 2.0)
	# temperature: a peak while starting, higher when there is little air
	var heat := 15.0
	if burning[e]:
		if core[e] < 55.0:
			heat = 560.0 + 230.0 * sin(clampf((core[e] - 11.0) / 44.0, 0.0, 1.0) * PI)
			if not starting[e]: heat = 1080.0
		else:
			heat = 505.0 + 325.0 * pow(clampf((core[e] - 57.0) / 41.0, 0.0, 1.0), 1.3)
			if at("eff_" + s) == 1: heat += 45.0 * x
	itt[e] = lag(itt[e], heat, dt, 2.6 if heat > itt[e] else (2.2 if burning[e] else 16.0))
	hot[e] = hot[e] + dt if itt[e] > 920.0 else 0.0
	if hot[e] > 9.0 and not ruined[e]:
		ruined[e] = true
		burning[e] = false
		say("%s engine burnt out: not enough air to start it" % ["Left", "Right"][e])
	var want := 0.0
	if burning[e]:
		want = 380.0 if core[e] < 55.0 else 520.0 + 2700.0 * pow(clampf((core[e] - 57.5) / 40.5, 0.0, 1.0), 1.9)
	flow[e] = lag(flow[e], want, dt, 0.7)
	oil[e] = lag(oil[e], 0.0 if core[e] < 4.0 else 18.0 + core[e] * 0.72, dt, 1.5)


func _hydraulics(dt: float) -> void:
	for e in 2:
		var p := 3000.0 * clampf((core[e] - 8.0) / 14.0, 0.0, 1.0)
		if e == 0 and firing: p -= 250.0
		hyd[e] = lag(hyd[e], p, dt, 0.8 if p > hyd[e] else 6.0)
	# flaps: UP, MANEUVER 7, DOWN 20; the lever talks to the left system
	var goal: float = [0.0, 7.0, 20.0][clampi(at("flap_lever"), 0, 2)]
	if on("flap_emer") and cb("emer_flap"): goal = 0.0
	if hyd[0] > 1200.0 and dc_ess: flaps = near(flaps, goal, 3.4 * dt)
	elif on("flap_emer"): flaps = near(flaps, 0.0, 1.5 * dt)
	var sb := at("speedbrake")
	if on("sb_emer"): brakes_air = near(brakes_air, 0.0, 0.4 * dt)
	elif hyd[0] > 1200.0 and dc_ess and sb != 1:
		brakes_air = near(brakes_air, 0.0 if sb == 0 else 1.0, 0.45 * dt)
	if hyd[0] < 900.0: nws = false
	aar_door = near(aar_door, 1.0 if on("rcvr_door") else 0.0, 0.5 * dt) if hyd[1] > 1200.0 else aar_door
	if pulled("emer_brake"): gear_brake = maxf(0.0, gear_brake - dt * 0.05)
	elif hyd[0] > 2000.0: gear_brake = minf(1.0, gear_brake + dt * 0.1)


func _controls(dt: float) -> void:
	# switches held by a magnet fall back to OFF when what holds them goes away
	var sas_ok: bool = ac and dc and hyd[0] > 900.0 and hyd[1] > 900.0 and (hars >= SETTLE["hars"] or at("hars_ovrd") == 0)
	for id: String in ["sas_yaw_l", "sas_yaw_r", "sas_pit_l", "sas_pit_r"]:
		if on(id) and not sas_ok:
			sw[id] = 1
			sound("click")
			_hint("sas", "The SAS switches need AC power, both hydraulic systems and a ready HARS gyro")
	if on("anti_skid") and not (dc_ess and hyd[0] > 900.0):
		sw["anti_skid"] = 1
		sound("click")
		_hint("skid", "ANTI-SKID needs left hydraulic pressure")
	if at("gear") == 1: gear_forced = false
	elif held("downlock"): gear_forced = true
	horn = at("gear") == 0 and gear_forced and ground and dc_ess and cb("land_gear") and not horn_off
	if at("gear") == 1: horn_off = false
	if at("gear") == 0 and ground and not gear_forced:
		sw["gear"] = 1
		sound("click")
		_hint("gear", "The gear handle is locked down while the wheels carry the aircraft")
	if held("to_trim") and ac:
		for k: String in trim: trim[k] = near(trim[k], 0.0, 0.25 * dt)
		sw["yaw_trim"] = near(sw["yaw_trim"], 0.5, 0.25 * dt)
	trim["yaw"] = (sw.get("yaw_trim", 0.5) - 0.5) * 2.0 if absf(sw.get("yaw_trim", 0.5) - 0.5) > 0.005 else near(trim["yaw"], 0.0, 0.5 * dt)
	if at("sas_test") != 1 and dc:            # the monitor drops the channels of the side it tests
		var side := "l" if at("sas_test") == 0 else "r"
		for ch: String in ["sas_yaw_", "sas_pit_"]:
			if on(ch + side):
				sw[ch + side] = 1
				sound("click")
	var slack := knob("friction")
	if slack < 0.15:                          # nothing holds the levers: they creep back
		for id: String in ["thr_l", "thr_r"]:
			if sw[id] > 0.0: sw[id] = maxf(0.0, sw[id] - (0.15 - slack) * 0.3 * dt)
	var hat := at("trim_emer") if at("trim_ovrd") == 1 and cb("emer_trim") else (at("trim_hat") if at("trim_ovrd") == 0 and ac else 0)
	if hat > 0 and dc_ess:
		var d := 0.22 * dt
		match hat:
			1: trim["pitch"] = maxf(-1.0, trim["pitch"] - d)
			2: trim["roll"] = minf(1.0, trim["roll"] + d)
			3: trim["pitch"] = minf(1.0, trim["pitch"] + d)
			4: trim["roll"] = maxf(-1.0, trim["roll"] - d)


func _hint(key: String, s: String) -> void:
	if t - _said.get(key, -99.0) > 6.0:
		say(s)
	_said[key] = t


func _avionics(dt: float) -> void:
	hars = minf(hars + dt, SETTLE["hars"]) if ac_ess else maxf(0.0, hars - dt * 3.0)
	var ready := hars >= SETTLE["hars"]
	var lean := Vector2(-14, 31) if hars < SETTLE["hars"] * 0.35 else Vector2(pitch, roll)
	tumble = tumble.lerp(lean, 1.0 - exp(-dt * (0.5 if ac_ess else 0.05)))
	if ready: tumble = Vector2(pitch, roll)
	if at("sai_cage") == 1 or dc_ess and cb("stby_att_ind"):
		sai = sai.lerp(Vector2(pitch, roll) if at("sai_cage") == 0 else Vector2.ZERO, 1.0 - exp(-dt * (6.0 if at("sai_cage") == 1 else 0.12)))
	else:
		sai = sai.lerp(Vector2(38, 24), 1.0 - exp(-dt * 0.01))
	if at("hars_mode") == 1 and ac_ess:       # free gyro: drifts when set for the wrong latitude
		var set_lat := at("hars_lat") * 15.0 * (1.0 if at("hars_hem") == 0 else -1.0)
		gyro_drift += (sin(deg_to_rad(set_lat)) - sin(deg_to_rad(here.x))) * dt * 0.25
	else:
		gyro_drift = near(gyro_drift, 0.0, dt * 3.0)
	if at("iff_code") == 0 and iff_works(): iff_code_loaded = false
	pitot_c = lag(pitot_c, 92.0 if on("pitot") and ac and cb("pitot_heat_ac") else 38.0, dt, 12.0)
	var m := at("ins_mode")
	if m == 0 or not ac_ess:
		ins = maxf(0.0, ins - dt * 10.0) if m != 0 else 0.0
	else:
		if m in [1, 2]:
			ins_need = SETTLE["ins_fast"] if m == 1 else SETTLE["ins_norm"]
			ins = minf(ins + dt, ins_need)
	eo = minf(eo + dt, SETTLE["eo"]) if at("eo_pwr") != 2 and ac else 0.0
	rwr = minf(rwr + dt, SETTLE["rwr"]) if rwr_on and ac else 0.0
	if not ac: rwr_on = false
	tisl = minf(tisl + dt, SETTLE["tisl"]) if at("tisl_mode") > 0 and ac else 0.0
	hud_t = minf(hud_t + dt, SETTLE["hud"]) if at("hud_mode") > 0 and ac else 0.0
	if at("flare_jett") == 0 and not _said.has("jett"):
		_said["jett"] = t
		if dc and (not ground or on("gnd_safety")):
			salvo.clear()
			for k in flare: salvo.append([k * 0.08, "flare"])
		else: say("The flares stay in: weight on the wheels")
	elif at("flare_jett") == 1: _said.erase("jett")
	for q: Array in salvo: q[0] -= dt
	while not salvo.is_empty() and salvo[0][0] <= 0.0:
		if salvo.pop_front()[1] == "chaff":
			if chaff > 0: chaff -= 1; chaff_count = maxi(0, chaff_count - 1); sound("pop")
		elif flare > 0: flare -= 1; flare_count = maxi(0, flare_count - 1); sound("pop")
	var turn := _nudge("ins_dest")
	if turn != 0 and at("ins_mode") > 0 and ac_ess: ins_dest = posmod(ins_dest + turn, 16)
	turn = _nudge("ins_str")
	if turn != 0 and at("ins_mode") > 0 and ac_ess: ins_str = posmod(ins_str - turn, 16)
	if m in [3, 4] and not ins_ready() and ac_ess: ins_fault = "NOT ALIGNED"
	elif ins_fault == "NOT ALIGNED": ins_fault = ""
	if m == 0: ins_fault = ""; ins_entry = ""
	if recording(): tape = minf(tape + dt, 1800.0)
	elif at("avtr_pwr") == 2: tape = 0.0
	if on("gun_cam") and dc and held("trigger"): film = minf(film + dt, 95.0)
	aim9 = minf(aim9 + dt, SETTLE["aim9"]) if at("aim9_mode") > 0 and dc and has_store(11) else maxf(0.0, aim9 - dt)
	var ch: int = at("tcn_tens") * 10 + at("tcn_ones")
	tacan = minf(tacan + dt, SETTLE["tacan"]) if at("tcn_mode") in [1, 2] and ac and ch == TACAN_CH and on("tcn_xy") else 0.0


func ins_ready() -> bool:
	return ins_need > 0.0 and ins >= ins_need


## The flare and chaff dispenser is live: on, and the ground safety overridden.
func ale_ready() -> bool:
	return dc and (at("ale_chaff") > 0 or at("ale_flare") > 0) and (not ground or on("gnd_safety"))


## The video recorder runs: all the time in RECORD, only while a weapon is used in STBY.
func recording() -> bool:
	return ac and dc and at("avtr_src") > 0 and tape < 1800.0 and (at("avtr_pwr") == 0 or at("avtr_pwr") == 1 and (held("trigger") or held("pickle")))


func gun_ready() -> bool:
	return at("master_arm") == 0 and at("gun_rate") != 1 and dc and hyd[0] > 1500.0 and (not ground or on("gnd_safety"))


func _weapons(dt: float) -> void:
	var was := firing
	firing = held("trigger") and gun_ready() and rounds >= 1.0
	if firing:
		rounds = maxf(0.0, rounds - (65.0 if at("gun_rate") == 0 else 35.0) * dt)
	if firing != was:
		sound("gun_on" if firing else "gun_off")
	if held("trigger") and not firing and rounds >= 1.0 and at("master_arm") == 0 and ground and not on("gnd_safety"):
		_hint("gun", "The gun is blocked by the weight on the wheels")
	if not dc_ess:
		selected.clear()
	if not has_store(11): selected.erase(11)
	for r: Array in ripple:
		r[0] -= dt
	while not ripple.is_empty() and ripple[0][0] <= 0.0:
		var n: int = ripple.pop_front()[1]
		if has_store(n): _let_go(n)


func _cabin(dt: float) -> void:
	var c := at("canopy")
	if c != 1 and dc_ess and not pulled("canopy_diseng"):
		var goal := 1.0 if c == 0 else 0.0
		if canopy != goal:
			canopy = near(canopy, goal, dt / 6.5)
			if canopy == goal: sound("clunk")
	elif pulled("canopy_diseng"):
		canopy = near(canopy, 0.0, dt / 9.0)
	if canopy_lost: canopy = 1.0
	sw["canopy_shell"] = canopy
	if ac:
		seat = clampf(seat + (1.0 - at("seat_adj")) * dt * 0.25, -1.0, 1.0)
	var pack: bool = on("main_air") and on("bleed") and at("ac_mode") > 0 and (apu_rpm > 88.0 or core[0] > 50.0 or core[1] > 50.0)
	var wish: float = [lerpf(8.0, 40.0, knob("cabin_temp")), lerpf(16.0, 30.0, knob("cabin_temp")), 9.0, 45.0][at("ac_mode")]
	pack = pack and at("temp_press") == 0
	cabin_c = lag(cabin_c, wish if pack and canopy < 0.1 else 41.0, dt, 27.0 - 8.0 * knob("air_flow") - 8.0 * knob("flow_lvl"))
	shield_c = lag(shield_c, 125.0 if on("defog") and ac else 38.0, dt, 30.0)
	o2_psi = lag(o2_psi, (4.2 if at("oxy_emer") != 1 else 3.0) if on("oxy_sup") and oxygen > 0.1 else 0.0, dt, 0.8)
	if on("oxy_sup"):
		breath = fposmod(breath + dt / 4.2, 1.0)
		oxygen = maxf(0.0, oxygen - dt * (0.0009 if on("oxy_emer") else (0.00014 if on("oxy_dil") else 0.00006)))
	g_max = maxf(g_max, g_load)


# --- lamps and dials ---------------------------------------------------------------------------------------
func _lamps() -> void:
	lit.clear()
	var c := {}
	c["C_ENG_START_CYCLE"] = starting[0] or starting[1]
	for e in 2:
		var S: String = "LR"[e]
		var s: String = "lr"[e]
		c["C_%s_HYD_PRESS" % S] = hyd[e] < 900.0
		c["C_%s_ENG_HOT" % S] = itt[e] > 880.0
		c["C_%s_ENG_OIL_PRESS" % S] = oil[e] < 27.5
		c["C_%s_MAIN_PUMP" % S] = not pump_on("main", e)
		c["C_%s_WING_PUMP" % S] = not pump_on("wing", e)
		c["C_%s_MAIN_FUEL_LOW" % S] = fuel["main_" + s] < 500.0
		c["C_%s_FUEL_PRESS" % S] = not (pump_on("main", e) or pump_on("wing", e) or on("crossfeed") and pump_on("main", 1 - e))
		c["C_%s_CONV" % S] = not conv[e]
		c["C_%s_GEN" % S] = not gen[e]
		c["C_%s_AIL_TAB" % S] = at("mrfcs") == 1 and cb("aileron_tab_" + s)
	c["C_L_R_TKS_UNEQUAL"] = absf(fuel["main_l"] - fuel["main_r"]) > 750.0
	c["C_GUN_UNSAFE"] = false
	c["C_ANTI_SKID"] = not on("anti_skid")
	c["C_OXY_LOW"] = o2_psi < 0.55 or oxygen < 0.5
	c["C_ELEV_DISENG"] = jammed("elev")
	c["C_AIL_DISENG"] = jammed("ail")
	c["C_SEAT_NOT_ARMED"] = at("seat_arm") != 0
	c["C_BLEED_AIR_LEAK"] = held("fire_test")
	c["C_WINDSHIELD_HOT"] = shield_c > 110.0
	c["C_PITCH_SAS"] = not (on("sas_pit_l") and on("sas_pit_r"))
	c["C_YAW_SAS"] = not (on("sas_yaw_l") and on("sas_yaw_r"))
	c["C_INU_AIR_HOT"] = at("ins_mode") > 0 and ac_ess and cabin_c > 40.5 and not on("main_air")
	c["C_HARS"] = hars < SETTLE["hars"]
	c["C_IFF_MODE_4"] = at("iff_m4") == 0 and iff_works() and not iff_code_loaded
	c["C_INERTIAL_NAV"] = not ins_ready() or not at("ins_mode") in [3, 4]
	c["C_STALL_SYS"] = not ac or not cb("sps_and_rudder_auth_limit")
	c["C_CADC"] = not ac
	c["C_APU_GEN"] = apu_rpm > 90.0 and not on("apu_gen")
	c["C_INST_INV"] = not ac_ess
	c["C_SERVICE_AIR_HOT"] = false
	var bright := 1.0 if at("lt_sig") == 0 else 0.3
	var test := held("lamp_test") and dc_ess
	for k: String in c:
		if c[k] and not _cautions.get(k, false) and dc_ess:
			_master = true
		if dc_ess and (c[k] or test):
			lit[k] = bright
	if test:
		for k in [[2, 1], [5, 3], [6, 0], [7, 0], [9, 0]]:
			lit["C_SPARE_%d_%d" % k] = bright
	_cautions = c if dc_ess else {}
	if not dc_ess: _master = false
	if (_master or test) and cb("master_caut"):
		lit["MASTER_CAUTION"] = 1.0 if _blink < 1.2 or test else 0.0
	if not dc_ess:
		return
	# front panel
	if cb("land_gear"):
		for k: String in ["GEAR_N", "GEAR_L", "GEAR_R"]: lit[k] = bright if test or gear_pos > 0.98 else 0.0
	lit["GEAR_HANDLE"] = 1.0 if test or gear_forced or gear_pos > 0.02 and gear_pos < 0.98 else 0.0
	lit["CANOPY_UNLOCKED"] = bright if canopy > 0.0 or test else 0.0
	lit["GUN_READY"] = bright if gun_ready() or test else 0.0
	lit["STEERING_ENGAGED"] = bright if nws or test else 0.0
	lit["MARKER_BEACON"] = bright if test else 0.0
	for k: String in ["FIRE_L", "FIRE_APU", "FIRE_R"]:
		lit[k] = 1.0 if held("fire_test") or test else 0.0
	lit["TO_TRIM"] = bright if held("to_trim") and absf(trim["pitch"]) + absf(trim["roll"]) + absf(trim["yaw"]) < 0.02 or test else 0.0
	for p: Array in [["AIL_JAM_L", "ail_jam", 0], ["AIL_JAM_R", "ail_jam", 2], ["ELEV_JAM_L", "elev_jam", 0], ["ELEV_JAM_R", "elev_jam", 2]]:
		lit[p[0]] = bright if at(p[1]) == p[2] and jammed(p[1].get_slice("_", 0)) or test else 0.0
	# armament
	var pl := 0.25 + 0.75 * knob("arm_lts")
	var all := held("arm_test")
	for n in range(1, 12):
		var sel := selected.has(n)
		lit["STA_%d_SEL" % n] = pl * knob("wpn_lt") if sel or all else 0.0
		lit["STA_%d" % n] = pl * knob("wpn_lt") if all or sel and has_store(n) and at("master_arm") == 0 else (0.0)
	lit["AIM9_READY"] = pl if all or aim9 >= SETTLE["aim9"] else 0.0
	if ac_ess:
		lit["NAV_" + nav.to_upper()] = bright
		for k: String in ["HARS", "FM", "TISL", "CRS", "MAN", "ILS", "TCN"]:
			if test: lit["NAV_" + k] = bright
	lit["HOME_FM"] = bright if nav == "fm" and at("fm_mode") == 2 or test else 0.0
	lit["HOME_UHF"] = bright if nav == "fm" and at("uhf_mode") == 3 or test else 0.0
	if ac:
		var d := 0.2 + 0.8 * knob("rwr_dim")
		if rwr_on:
			lit["RWR_POWER"] = d
			lit["RWR_ACT"] = d if rwr >= SETTLE["rwr"] and not held("rwr_act") else 0.0
			lit["RWR_TEST"] = d if rwr < SETTLE["rwr"] or held("rwr_test") else 0.0
			for k: String in ["mode", "search", "handoff", "alt", "sep", "unknown"]:
				var K: String = {"unknown": "UNK"}.get(k, k.to_upper())
				lit["RWR_" + K] = d if rwr_set.get(k, false) or held("rwr_test") else 0.0
			lit["RWR_LAUNCH"] = d if held("rwr_test") else 0.0
		if at("tisl_mode") > 0:
			lit["TISL_BITE"] = bright if tisl < SETTLE["tisl"] or held("tisl_bite") else 0.0
			lit["TISL_ENTER"] = bright if held("tisl_enter") else 0.0
			lit["TISL_TEMP"] = bright if held("tisl_bite") or held("tisl_temp") else 0.0
			lit["TISL_TRACK"] = bright if held("tisl_bite") or held("tisl_track") else 0.0
		if iff_works():
			lit["IFF_REPLY"] = bright if at("iff_m4") == 0 and at("iff_audio") != 1 and iff_code_loaded and at("ant_iff") != 2 and fposmod(t, 5.0) < 0.25 else 0.0
			lit["IFF_TEST"] = bright if at("iff_m0") == 0 or at("iff_m1") == 0 or at("iff_m2") == 0 or at("iff_m3") == 0 or at("iff_rad") != 1 else 0.0
		if at("ins_mode") > 0: lit["INS_BIT"] = 0.8 if ins_fault != "" or test else 0.0
		lit["TCN_TEST"] = bright if held("tcn_test") or tacan > 0.0 and tacan < SETTLE["tacan"] else 0.0
		if ecm_ready():
			var e := bright * (0.2 + 0.8 * knob("ecm_dim"))
			var bit := held("ecm_bit")
			for k in range(1, 9):
				lit["ECM_%d" % k] = e * (1.0 if bit or at("ecm_mode") == 0 else 0.45) if bit or test or ecm_on.has(k) else 0.0
		if dc and on("ky_pwr"):
			for k in 3: lit[["KY_CR1", "KY_PLAIN", "KY_CR2"][k]] = bright if at("ky_mode") == k or test else 0.0
		if dc and at("avtr_pwr") < 2:
			lit["AVTR_REC"] = bright if recording() or test else 0.0
			lit["AVTR_STBY"] = bright if at("avtr_pwr") == 1 and not recording() or test else 0.0
			lit["AVTR_END"] = bright if tape >= 1800.0 or test else 0.0
		if ale_ready() or test:
			lit["ALE_CHAFF"] = bright if at("ale_chaff") > 0 and chaff > 0 or test else 0.0
			lit["ALE_FLARE"] = bright if at("ale_flare") > 0 and flare > 0 or test else 0.0
		lit["TV_BIT"] = 0.7 if on("tv_pwr") and on("tv_test") else 0.0
		var ix := knob("refuel_lt")
		if test:
			for k: String in ["AOA_HIGH", "AOA_OK", "AOA_LOW", "AAR_READY", "AAR_LATCHED", "AAR_DISC"]: lit[k] = ix
		elif aar_door > 0.98:
			lit["AAR_READY"] = ix
	lit["OXY_FLOW"] = 0.5 if on("oxy_sup") and breath < 0.45 else 0.0


## The aileron or elevator disconnect has been fired (each side has its own circuit breaker).
func ecm_ready() -> bool:
	return ac and has_store(1)


func jammed(which: String) -> bool:
	var side := at(which + "_jam")
	return side != 1 and dc_ess and cb({"ail": "aileron", "elev": "elevator"}[which] + "_disc_" + ("l" if side == 0 else "r"))


func _readings() -> void:
	for e in 2:
		var S: String = "LR"[e]
		var p := 1.0 if ac_ess else 0.0
		val["itt_" + S] = itt[e] / 100.0 * p
		val["core_" + S] = core[e]
		val["fan_" + S] = fan[e]
		val["oil_" + S] = oil[e] * p
		val["ff_" + S] = flow[e] / 100.0 * p
		val["hyd_" + S] = hyd[e] / 1000.0 if ac_ess else 0.0
	val["apu_rpm"] = apu_rpm if dc_ess else 0.0
	val["apu_egt"] = apu_egt / 100.0 if dc_ess else 0.0
	var fl := 0.0
	var fr := 0.0
	match at("fuel_sel"):
		0: fl = fuel["main_l"] + fuel["wing_l"]; fr = fuel["main_r"] + fuel["wing_r"]
		1: fl = fuel["main_l"]; fr = fuel["main_r"]
		2: fl = fuel["wing_l"]; fr = fuel["wing_r"]
	var total: float = fuel["main_l"] + fuel["main_r"] + fuel["wing_l"] + fuel["wing_r"]
	if held("fuel_test"): fl = 3000.0; fr = 3000.0; total = 6000.0
	if ac_ess:
		val["fuel_l"] = lerpf(val.get("fuel_l", 0.0), fl / 1000.0, 0.15); val["fuel_r"] = lerpf(val.get("fuel_r", 0.0), fr / 1000.0, 0.15)
		val["fuel_total"] = floorf(total / 10.0) * 10.0
	val["flaps"] = flaps if dc_ess else 0.0
	val["asi"] = ias
	var baro := lerpf(28.6, 31.0, knob("alt_baro"))
	var shown := alt_ft + (baro - qnh) * 1000.0 + (0.0 if at("alt_mode") == 0 and ac else 25.0)
	val["alt"] = shown; val["alt_hundreds"] = maxf(0.0, shown / 100.0)
	val["baro"] = roundf(baro * 100.0)
	val["vvi"] = vsi / 1000.0
	val["aoa"] = aoa if ac else 0.0
	val["gmeter"] = g_load; val["g_max"] = g_max
	val["clock_h"] = fposmod(clock_s / 3600.0, 12.0); val["clock_m"] = fposmod(clock_s / 60.0, 60.0)
	val["pitch"] = tumble.x + (knob("adi_trim") - 0.5) * 20.0; val["roll"] = tumble.y
	val["sai_pitch"] = sai.x; val["sai_roll"] = sai.y
	val["slip"] = slip
	val["adi_off"] = 0.0 if hars >= SETTLE["hars"] else 1.0
	var good := hars >= SETTLE["hars"]
	var hand := (knob("hars_hdg") - 0.5) * 60.0 if at("hars_mode") == 1 else 0.0     # turned in by the pilot
	val["hars_syn"] = clampf(gyro_drift + hand, -15.0, 15.0) if good else -15.0
	var hdg := fposmod(heading + gyro_drift + hand + (1 - at("hars_var")) * 15.0, 360.0) if good else fposmod(heading - 75.0 + hars * 1.2, 360.0)
	val["ball_hdg"] = hdg; val["hsi_card"] = hdg; val["mag_hdg"] = heading
	val["hsi_off"] = 0.0 if ac_ess else 1.0
	var course := fposmod(knob("hsi_crs_set") * 360.0, 360.0)
	var bug := fposmod(knob("hsi_hdg_set") * 360.0, 360.0)
	val["course"] = roundf(course)
	val["hsi_course"] = fposmod(course - hdg, 360.0); val["hsi_bug"] = fposmod(bug - hdg, 360.0)
	var fix := tacan >= SETTLE["tacan"]
	var to := hdg + 90.0                       # no signal: the pointer rests to one side
	var miles := 0.0
	match nav:
		"tcn", "ils", "hars":
			if fix:
				to = station["brg"]
				miles = station["nm"] if at("tcn_mode") == 2 else 0.0
		"crs":
			if ins_ready() and at("ins_mode") in [3, 4]:
				to = places[ins_str][0]
				miles = places[ins_str][1]
		"man":
			to = bug
		"fm":
			if at("fm_mode") == 2 and dc and freq("fm") == 36000: to = 12.0
			elif at("uhf_mode") == 3 and radio_on("uhf") and freq("uhf") == TOWER_KHZ: to = 236.0
		"tisl":
			if tisl >= SETTLE["tisl"]: to = heading
	val["hsi_brg"] = fposmod(to - hdg, 360.0)
	val["dme"] = miles * 10.0
	var ils := at("ils_pwr") == 1 and ac and int(val.get("ils_f", 0)) == ILS_FREQ
	val["adi_crs_off"] = 1.0 if nav == "ils" and not ils else 0.0
	var bars := on("nav_ptr") and ac_ess
	val["adi_gs"] = 0.35 if bars and nav == "ils" and ils else 1.0
	val["adi_loc"] = clampf(sin(deg_to_rad((course if nav == "ils" else to) - hdg)) * 2.0, -0.8, 0.8) if bars and (nav != "ils" or ils) else -1.0
	# radio numbers are drums: they show with the power off too
	val["uhf_khz"] = (2 + at("uhf_f0")) * 100000 + at("uhf_f1") * 10000 + at("uhf_f2") * 1000 + at("uhf_f3") * 100 + at("uhf_f4") * 25
	val["uhf_chan"] = at("uhf_preset") + 1
	for r: String in ["vhf", "fm"]:
		val[r + "_khz"] = (3 + at(r + "_f0")) * 10000 + at(r + "_f1") * 1000 + at(r + "_f2") * 100 + at(r + "_f3") * 25
		val[r + "_chan"] = at(r + "_preset") + 1
	val["ils_f"] = (108 + at("ils_mhz")) * 100 + [10, 15, 30, 35, 50, 55, 70, 75, 90, 95][at("ils_khz")]
	val["tcn_ch"] = at("tcn_tens") * 10 + at("tcn_ones")
	val["rounds"] = ceilf(rounds)
	val["tcn_band"] = at("tcn_xy")
	val["chaff"] = chaff_count if dc else 0
	val["flare"] = flare_count if dc else 0
	val["avtr_min"] = tape / 6.0
	val["jam"] = [1.0, 0.7, 0.4][at("ecm_xmit")] if ecm_ready() and at("ecm_mode") == 0 and not ecm_on.is_empty() else 0.0
	val["tv_bright"] = (0.3 + knob("tv_brt")) if on("tv_pwr") else 0.0
	val["tv_contrast"] = 0.4 + 1.2 * knob("tv_con"); val["tv_bars"] = float(on("tv_test"))
	val["cabin_alt"] = field_elev / 1000.0
	val["oxy_qty"] = (0.0 if held("oxy_test") else oxygen) if ac_ess else 0.0
	val["oxy_psi"] = o2_psi


## How bright each lighting circuit is (order of LIGHTS in tools/a10/layout.py).
func circuits() -> PackedFloat32Array:
	var p := 1.0 if ac else 0.0
	return PackedFloat32Array([0.0, knob("lt_eng") * p, knob("lt_flt") * p, knob("lt_aux") * p, knob("lt_con") * p, knob("arm_lts") * knob("lt_aux") * p, (0.8 if on("lt_accel") else 0.0) * p])


func flood() -> float:
	return maxf(knob("lt_flood") if ac else 0.0, 0.55 if on("emer_flood") and aux_ess() else 0.0)


## The auxiliary essential bus has two feeds and a tie; it carries the emergency light.
func aux_ess() -> bool:
	return dc_ess and cb("aux_ess_bus_tie") and (cb("aux_ess_bus_0a") or cb("aux_ess_bus_0b"))
