class_name A10Effects
extends RefCounted
## What the A-10's systems do outside the instruments: the exterior lights, the sounds in the
## headset, and one line of plain words for each control that says what it is doing right now.
## Reads A10Systems; changes nothing.


## Exterior lights: name -> 0..1. The master switch on the right throttle can put them all out.
static func lights(s: A10Systems) -> Dictionary:
	var p := 1.0 if s.ac and s.on("master_ext") else 0.0
	var steady: bool = s.at("lt_pos") == 2
	var flash: bool = s.at("lt_pos") == 0 and fposmod(s.t, 1.5) < 0.75
	return {
		"position": p if steady or flash else 0.0,
		"formation": p * s.knob("lt_form"),
		"anti": p if s.on("lt_anti") and fposmod(s.t, 1.1) < 0.09 else 0.0,
		"nose": p if s.on("lt_nose") else 0.0,
		"landing": 1.0 if s.ac and s.at("ldg_lights") == 0 and s.cb("land_gear") else 0.0,
		"taxi": 1.0 if s.ac and s.at("ldg_lights") == 2 and s.cb("land_gear") else 0.0,
		"receiver": p * s.knob("rcvr_lt") * s.aar_door,
	}


## Sounds that go on for a while: name -> 0..1 loudness.
static func hum(s: A10Systems) -> Dictionary:
	var head: float = 0.0
	if s.dc_ess and s.cb("inter_comm"):
		head = 1.0 if s.at("ic_call") == 0 else s.knob("ic_vol")
	var noise := 0.0
	if s.radio_on("uhf") and s.at("uhf_sq") == 0: noise += s.knob("uhf_vol") * s.knob("ic_uhf")
	if s.radio_on("vhf"): noise += [0.7, 0.25, 0.1][s.at("vhf_sq")] * s.knob("vhf_vol") * s.knob("ic_vhf")
	if s.radio_on("fm"): noise += [0.7, 0.25, 0.1][s.at("fm_sq")] * s.knob("fm_vol") * s.knob("ic_fm")
	var ils: bool = s.at("ils_pwr") == 1 and s.ac and int(s.val.get("ils_f", 0)) == A10Systems.ILS_FREQ
	var air: float = 0.0
	if s.on("main_air") and s.on("bleed") and s.at("ac_mode") > 0 and s.at("temp_press") == 0 and (s.apu_rpm > 88.0 or s.core[0] > 50.0 or s.core[1] > 50.0):
		air = 0.25 + 0.25 * s.knob("air_flow") + 0.5 * s.knob("flow_lvl")
	return {
		"static": noise * head,
		"growl": s.knob("ic_aim") * head if s.at("aim9_mode") == 2 and s.aim9 >= A10Systems.SETTLE["aim9"] else 0.0,
		"morse_tcn": s.knob("tcn_vol") * s.knob("ic_tcn") * head if s.tacan >= A10Systems.SETTLE["tacan"] else 0.0,
		"morse_ils": s.knob("ils_vol") * s.knob("ic_ils") * head if ils else 0.0,
		"rwr": s.knob("rwr_audio") * head if s.rwr_on and s.rwr >= A10Systems.SETTLE["rwr"] and (s.held("rwr_test") or s.held("rwr_launch")) else 0.0,
		"iff": s.knob("ic_iff") * head if s.at("iff_audio") == 0 and s.lit.get("IFF_REPLY", 0.0) > 0.0 else 0.0,
		"breath": (0.8 if s.at("ic_hm") == 0 and s.at("oxy_sup") == 0 else 0.0) * s.knob("ic_int") * head,
		"horn": (head * 0.5 + 0.5) if s.horn else 0.0,
		"stall": s.knob("stall_vol" if s.at("sas_test") == 0 else "peak_vol") * head if s.at("sas_test") != 1 and s.ac and s.cb("sps_and_rudder_auth_limit") else 0.0,
		"air": air,
		"rain": 1.0 if s.at("rain") == 0 and s.on("bleed") and (s.apu_rpm > 88.0 or s.core[0] > 50.0) else 0.0,
		"apu": s.apu_rpm / 100.0,
		"eng_l": s.core[0] / 100.0,
		"eng_r": s.core[1] / 100.0,
		"inverter": 1.0 if s.ac_ess and not s.ac else 0.0,
	}


## The setting as words: a switch's place, or a knob's percentage.
static func place(it: Dictionary, x: float) -> String:
	if it.has("pos") and it["kind"] != "wheel":
		var p: Array = it["pos"]
		return str(p[clampi(int(round(x)), 0, p.size() - 1)]).replace("\n", " ")
	match it["kind"]:
		"throttle":
			return "OFF" if x < -0.1 else ("IDLE" if x < 0.02 else "%d%%" % roundi(x * 100.0))
		"wheel":
			return str(int(round(x)))
		"knob":
			return "%d%%" % roundi(x * 100.0)
	return ""


static func _pct(x: float) -> String:
	return "%d%%" % roundi(x * 100.0)


static func _pw(s: A10Systems) -> String:
	return "" if s.ac else " (no AC power)"


## One line about what this control does at this moment. Empty when the panel already shows it.
static func note(s: A10Systems, id: String) -> String:
	if id.begins_with("cb_"):
		return _breaker(s, id.substr(3))
	if id.begins_with("sta_"):
		var n := int(id.substr(4))
		if A10Systems.LOAD[n].is_empty(): return "Nothing on this station"
		if s.fired_off.has(n): return "%s: gone" % A10Systems.LOAD[n][0]
		return "%d x %s%s" % [A10Systems.LOAD[n][1], A10Systems.LOAD[n][0], ", selected" if s.selected.has(n) else ""]
	if id.begins_with("boost_"):
		var e := 0 if id.ends_with("l") else 1
		var tank := "wing" if "wing" in id else "main"
		var lb: float = s.fuel["%s_%s" % [tank, "lr"[e]]]
		return "%d lb in the tank, pump %s" % [roundi(lb), "running" if s.pump_on(tank, e) else ("off" if s.ac else "has no AC power")]
	if id.begins_with("fill_"):
		return "This tank %s fill in the air" % ("will not" if s.on(id) else "will")
	if id.begins_with("ins_k"):
		return "Entry: " + (s.ins_entry if s.ins_entry != "" else "empty") if s.at("ins_mode") > 0 and s.ac_ess else "The INS is off"
	if id.begins_with("ins_l"):
		return ("Puts \"%s\" into this line" % s.ins_entry) if s.ins_entry != "" else "Type something first, then press the key beside its line"
	if id.begins_with("ecm_"):
		if not s.ecm_ready(): return "No power or no pod"
		return ("The pod jams with %d program%s, power setting %d" % [s.ecm_on.size(), "" if s.ecm_on.size() == 1 else "s", s.at("ecm_xmit") + 1]) if s.val.get("jam", 0.0) > 0.0 else ("The pod is warm and silent" if s.at("ecm_mode") == 1 else "Pick a program to start jamming")
	if id.begins_with("ic_") and id not in ["ic_sel", "ic_hm", "ic_call"]:
		return "Volume " + _pct(s.knob(id))
	if id.begins_with("tisl_code"):
		return "Laser code %d%d%d%d" % [s.at("tisl_code_0"), s.at("tisl_code_1"), s.at("tisl_code_2"), s.at("tisl_code_3")]
	if id.begins_with("tisl_alt"):
		return "%d,000 ft above the target" % (s.at("tisl_alt_0") * 10 + s.at("tisl_alt_1"))
	if id.begins_with("rip_qty"):
		return "Ripple of %d" % maxi(1, s.at("rip_qty_0") * 10 + s.at("rip_qty_1"))
	if id.begins_with("rip_int"):
		return "%d ms between bombs" % ((s.at("rip_int_0") * 10 + s.at("rip_int_1")) * 10)
	if id.begins_with("iff_1_"):
		return "Mode 1 code %d%d" % [s.at("iff_1_0"), s.at("iff_1_1")]
	if id.begins_with("iff_3_"):
		return "Squawk %d%d%d%d" % [s.at("iff_3_0"), s.at("iff_3_1"), s.at("iff_3_2"), s.at("iff_3_3")]
	if id.begins_with("iff_m") and id.length() == 6:
		var m: String = {"iff_m0": "1", "iff_m1": "2", "iff_m2": "3/A", "iff_m3": "C", "iff_m4": "4"}[id]
		return "Mode %s %s" % [m, "answers radars" if s.at(id) < 2 and s.at(id) == (0 if id == "iff_m4" else s.at(id)) and s.iff_works() else ("is off" if s.at(id) > 0 else "waits for the IFF MASTER")]
	for radio: String in ["uhf", "vhf", "fm"]:
		if id.begins_with(radio + "_"):
			if id.ends_with("load"): return "Channel %d: %.3f MHz" % [s.at(radio + "_preset") + 1, (s.presets[radio].get(s.at(radio + "_preset"), 0) if s.presets[radio].has(s.at(radio + "_preset")) else 0) / 1000.0] if s.presets[radio].has(s.at(radio + "_preset")) else "Dial a frequency, pick a channel, press LOAD"
			if id.ends_with("vol"): return "Volume " + _pct(s.knob(id))
			return ("%.3f MHz" % (s.freq(radio) / 1000.0)) + ("" if s.radio_on(radio) else ", radio off")
	for k: String in ["thr_", "eng_", "eff_"]:
		if id.begins_with(k):
			var e := 0 if id.ends_with("l") else 1
			return "Core %d%%, %d °C, %s" % [roundi(s.core[e]), roundi(s.itt[e]), "running" if s.burning[e] else ("turning with starter air" if s.starting[e] else ("burnt out" if s.ruined[e] else "stopped"))]
	match id:
		"battery": return "Battery %s charged" % _pct(s.charge)
		"apu": return "APU %d%%, %d °C" % [roundi(s.apu_rpm), roundi(s.apu_egt)]
		"apu_gen": return "Supplies AC power" if s.apu_gen else ("The APU is not up to speed yet" if s.on(id) else "")
		"gen_l", "gen_r":
			return "Supplies AC power" if s.gen[0 if id == "gen_l" else 1] else "The engine is not turning it" if s.on(id) else ""
		"inverter": return "Makes instrument AC from the battery" if s.ac_ess and not s.ac else ("Standing by" if s.at(id) != 1 else "")
		"crossfeed": return "Both engines share all tanks" if s.on(id) else "Each engine drinks from its own side"
		"tk_gate": return "Main tanks joined: %d / %d lb" % [roundi(s.fuel["main_l"]), roundi(s.fuel["main_r"])] if s.on(id) else ""
		"ext_wing", "ext_fus": return "Valve %s, but no external tank is hung" % ("open" if s.on(id) else "shut")
		"sig_ampl": return "Boom signal " + ("by hand" if s.held(id) else "automatic")
		"rcvr_door": return "Door %s%s" % ["open" if s.aar_door > 0.98 else ("closed" if s.aar_door < 0.02 else "moving"), "" if s.hyd[1] > 1200.0 else ", right hydraulics needed"]
		"line_check": return "Refuelling valves are checked with the door open"
		"rcvr_lt": return "Receiver light %s" % _pct(lights(s)["receiver"])
		"flap_lever": return "Flaps at %d°%s" % [roundi(s.flaps), "" if s.hyd[0] > 1200.0 else ", left hydraulics needed"]
		"flap_emer": return "Flaps at %d°" % roundi(s.flaps)
		"speedbrake", "sb_emer": return "Speed brakes %s%s" % [_pct(s.brakes_air), "" if s.hyd[0] > 1200.0 else ", left hydraulics needed"]
		"ail_jam", "elev_jam": return "Lets the free side fly if the other one jams"
		"mrfcs": return "Cables only, no hydraulics" if s.held(id) else "Hydraulic flight controls"
		"trim_emer", "trim_hat", "trim_ovrd": return "Pitch %+d, roll %+d" % [roundi(s.trim["pitch"] * 100), roundi(s.trim["roll"] * 100)]
		"to_trim": return "Pitch %+d, roll %+d, yaw %+d" % [roundi(s.trim["pitch"] * 100), roundi(s.trim["roll"] * 100), roundi(s.trim["yaw"] * 100)]
		"yaw_trim": return "Yaw %+d" % roundi(s.trim["yaw"] * 100)
		"sas_test": return "Drops the SAS switches on that side"
		"friction": return "Loose: the throttles creep back" if s.knob(id) < 0.15 else "Holds the throttles where you leave them"
		"emer_brake": return "%s, %s of the stored pressure left" % ["BRAKES ON" if s.pulled(id) else "Brakes free", _pct(s.gear_brake)]
		"aux_gear": return "Uplocks released; the wheels are already down" if s.pulled(id) else "Drops the wheels by their own weight"
		"gear": return "Ground pins hold the wheels down" if s.gear_forced else "Wheels up" if s.gear_pos < 0.02 else "Three green: down and locked" if s.lit.get("GEAR_N", 0.0) > 0.0 else ""
		"downlock": return "Hold it to lift the gear handle on the ground"
		"lg_silence": return "Horn silenced" if s.horn_off else "Stops the gear warning horn"
		"pedal_l", "pedal_r": return "Wheel brake %s" % ("ON" if s.held(id) else "off")
		"anti_skid": return "Protects the tyres when braking" if s.on(id) else ""
		"nws": return "Steering engaged" if s.nws else "Nosewheel runs free"
		"harness": return "Shoulders locked: you cannot lean forward (zoom)" if s.on(id) else "Free to lean forward (zoom)"
		"seat_arm": return "The seat will fire" if s.on(id) else "The seat cannot fire"
		"seat_adj": return "Seat height %+d mm%s" % [roundi(s.seat * 60.0), _pw(s)]
		"canopy", "canopy_shell": return "Canopy " + ("closed and locked" if s.canopy <= 0.0 else ("open" if s.canopy >= 1.0 else "moving"))
		"canopy_diseng": return "Motor disconnected: the canopy sinks by its own weight" if s.pulled(id) else ""
		"pitot": return "Probe at %d °C%s" % [roundi(s.pitot_c), _pw(s)]
		"defog": return "Windshield at %d °C%s" % [roundi(s.shield_c), _pw(s)]
		"rain": return ["Hot air blows along the windshield", "", "Washer fluid on the windshield"][s.at(id)]
		"bleed": return "Engine and APU air is let in" if s.on(id) else "Engine air is shut off"
		"main_air", "temp_press", "ac_mode", "cabin_temp", "air_flow", "flow_lvl": return "Cockpit at %d °C" % roundi(s.cabin_c)
		"oxy_sup", "oxy_emer", "oxy_dil": return "%.1f litres, mask pressure %.1f, %s" % [s.oxygen, s.o2_psi, "pure oxygen" if s.on("oxy_dil") else "mixed with cabin air"]
		"ant_uhf", "ant_iff": return "The lower antenna is masked on the ground" if s.at(id) == 2 else "Good reception"
		"beacon": return ["Answers a guiding radar with one pulse", "Radar beacon silent", "Answers a guiding radar with two pulses"][s.at(id)]
		"iff_master": return "Answers radars" if s.iff_works() else ("Warming" if s.at(id) == 1 else "Silent")
		"iff_code": return "Mode 4 keys " + ("loaded" if s.iff_code_loaded else "erased")
		"iff_audio": return ["A tone and the REPLY light when a radar asks", "Answers in silence", "Only the REPLY light when a radar asks"][s.at(id)]
		"iff_rad": return "The TEST light shows that it transmits" if s.iff_works() else "The IFF is off"
		"tv_brt", "tv_con", "tv_pwr", "tv_test": return "TV picture off" if not s.on("tv_pwr") else "Test bars" if s.on("tv_test") else "Brightness %s, contrast %s" % [_pct(s.knob("tv_brt")), _pct(s.knob("tv_con"))]
		"wpn_lt": return "Station lights at " + _pct(s.knob(id))
		"pedal_adj": return "Pedals close to you" if s.pulled(id) else "Pedals far away"
		"hars_hdg": return "Heading turned by %+d°" % roundi((s.knob(id) - 0.5) * 60.0) if s.at("hars_mode") == 1 else "Follows the compass: only turns in DG"
		"tcn_test": return "TACAN lamp and receiver checked" if s.ac else "No AC power"
		"iff_ident": return "Marks you on the tower's radar while held"
		"ky_mode", "ky_pwr", "ky_zero", "ky_delay": return ("Cipher on the %s radio, " % s.cipher().to_upper() if s.cipher() != "" else "Plain voice, ") + ("keys loaded" if s.keys_loaded else "keys wiped: call the crew chief (INT)") + (", sends half a second later" if id == "ky_delay" and s.on(id) else "")
		"avtr_pwr", "avtr_src": return ["Off", "Waiting for a weapon", "Recording the %s" % ["", "TV monitor", "head-up display"][s.at("avtr_src")]][0 if s.at("avtr_pwr") == 2 or s.at("avtr_src") == 0 or not s.dc else 2 if s.recording() else 1] + ", %.1f of 30 minutes used" % (s.tape / 60.0)
		"gun_cam": return "Films while the trigger is held, %d s of film used" % int(s.film) if s.on(id) else "Gun camera off"
		"hars_mode", "hars_hem", "hars_lat": return "Free gyro, %+.1f° of drift" % s.gyro_drift if s.at("hars_mode") == 1 else "Follows the magnetic compass"
		"hars_var": return "Heading shown %03d" % roundi(s.val.get("hsi_card", 0.0))
		"hars_erect": return "Gyro ready" if s.hars >= A10Systems.SETTLE["hars"] else "Gyro at %s" % _pct(s.hars / A10Systems.SETTLE["hars"])
		"tcn_mode", "tcn_xy", "tcn_tens", "tcn_ones": return "Locked on the base beacon" if s.tacan >= A10Systems.SETTLE["tacan"] else "No beacon (base is channel 25X)"
		"ils_pwr", "ils_mhz", "ils_khz": return "Localizer received" if hum(s)["morse_ils"] > 0.0 or s.val.get("ils_f", 0) == A10Systems.ILS_FREQ and s.at("ils_pwr") == 1 and s.ac else "No signal (runway 32 is 109.30)"
		"ins_mode": return "Aligned" if s.ins_ready() else ("Aligning, %s" % _pct(s.ins / s.ins_need) if s.ins_need > 0.0 and s.at(id) > 0 and s.ac_ess else "Off")
		"ins_dest", "ins_str": return "%s %s: %s, %03d° for %.1f nm" % ["Shows" if id == "ins_dest" else "Steers to", "0123456789ABCDEF"[s.ins_dest if id == "ins_dest" else s.ins_str], s.places[s.ins_dest if id == "ins_dest" else s.ins_str][2], roundi(s.places[s.ins_dest if id == "ins_dest" else s.ins_str][0]), s.places[s.ins_dest if id == "ins_dest" else s.ins_str][1]]
		"ins_disp": return ["Where you are", "Alignment and attitude", "The stored places", "The way to the steer point", "Units and mark points"][s.at(id)]
		"ins_brt": return "Brightness " + _pct(s.knob(id))
		"tisl_mode": return "Ready" if s.tisl >= A10Systems.SETTLE["tisl"] else ("Cooling down the seeker, %s" % _pct(s.tisl / A10Systems.SETTLE["tisl"]) if s.at(id) > 0 and s.ac else "Off")
		"tisl_rng", "tisl_src": return "Laser range %s" % ["over 10 miles", "5 to 10 miles", "under 5 miles"][s.at(id)] if id == "tisl_rng" else "Laser spot from the %s" % ["pod", "pod and the Maverick", "Maverick"][s.at(id)]
		"tisl_temp": return "Lamp: the seeker is too hot"
		"tisl_track": return "Lamp: the seeker holds a laser spot"
		"tisl_bite", "tisl_enter": return "" if s.at("tisl_mode") > 0 and s.ac else "The TISL is off"
		"rwr_act": return "Lamp: the receiver is ready"
		"g_reset": return "Highest G since the last press: %.1f" % s.g_max
		"rds_reset": return "%d rounds" % int(s.rounds)
		"rwr_mode": return "Shows " + ("the five nearest threats" if s.rwr_set.get("mode", false) else "all threats")
		"rwr_search": return "Search radars " + ("shown" if s.rwr_set.get("search", false) else "hidden")
		"ale_chaff", "ale_flare", "dispense", "ale_stop", "chaff_reset", "flare_reset", "flare_jett": return ("Ready: %d chaff, %d flares. The red button on the left throttle throws them out" % [s.chaff, s.flare]) if s.ale_ready() else ("Blocked on the ground" if (s.at("ale_chaff") > 0 or s.at("ale_flare") > 0) and s.dc else "Dispenser off")
		"master_arm": return "Weapons have power" if s.on(id) and s.dc else ("Gun camera only" if s.at(id) == 2 else "")
		"eo_pwr": return "Maverick ready" if s.eo >= A10Systems.SETTLE["eo"] else ("Gyros spinning up, %s" % _pct(s.eo / A10Systems.SETTLE["eo"]) if s.eo > 0.0 else "Maverick off")
		"aim9_mode": return "Seeker cold" if s.aim9 >= A10Systems.SETTLE["aim9"] else ("Seeker cooling, %s" % _pct(s.aim9 / A10Systems.SETTLE["aim9"]) if s.aim9 > 0.0 else "Sidewinder off")
		"gun_rate": return ["3,900 rounds a minute", "The gun cannot fire", "2,100 rounds a minute"][s.at(id)]
		"trigger": return "%d rounds%s" % [int(s.rounds), "" if s.gun_ready() else ", gun not ready"]
		"fuzing": return ["Nose fuze arms", "Bombs fall as duds", "Tail fuze arms", "Both fuzes arm"][s.at(id)]
		"release": return ["Drops the whole rack", "Drops the missile", "One bomb", "Two at once", "Nothing releases", "Pairs in a row", "Singles in a row", "Drops one store"][s.at(id)]
		"gnd_safety": return "WEAPONS LIVE ON THE GROUND" if s.on(id) else "Weapons blocked while on the wheels"
		"fire_disch": return "Bottles: left %s, right %s" % ["empty" if s.discharged[0] else "full", "empty" if s.discharged[1] else "full"]
		"fire_l", "fire_r", "fire_apu": return "Fuel cut, bottle aimed" if s.pulled(id) else "Fuel open"
		"lt_pos", "lt_form", "lt_anti", "lt_nose", "ldg_lights", "master_ext":
			var on_now: Array[String] = []
			var l := lights(s)
			for k: String in ["position", "formation", "nose", "landing", "taxi"]:
				if l[k] > 0.02: on_now.append(k)
			if s.on("lt_anti") and s.ac and s.on("master_ext"): on_now.append("anti-collision")
			return "Outside: " + (", ".join(on_now) if on_now.size() else "all dark" + _pw(s))
		"lt_eng", "lt_flt", "lt_aux", "lt_con", "lt_flood", "lt_accel": return "" if s.ac else "No AC power"
		"stall_vol", "peak_vol", "rwr_audio", "tcn_vol", "ils_vol": return "Volume " + _pct(s.knob(id))
		"ic_sel": return "The MIC switch talks on: " + ["UHF", "the crew chief's cable", "VHF", "FM", "HF (not fitted)"][s.at(id)]
		"ic_hm": return "You hear your own breathing" if s.at(id) == 0 else ""
		"ic_call": return "Full volume to the crew chief while held"
		"ladder": return "Ladder down" if s.ladder else "Ladder stowed"
		"canopy_jett": return "The canopy is gone" if s.canopy_lost else "Blows the canopy off"
		"hars_ovrd": return "SAS works without the HARS gyro" if s.at(id) == 0 else "SAS lets go if the HARS gyro fails"
		"g_suit": return "Suit pressure " + ("on" if s.held(id) and s._bleeding() else "off")
		"tems": return "Stores the engine readings"
		"nav_ptr": return "Steering bar shown on the attitude ball" if s.on(id) else "Steering bars stowed"
		"alt_mode": return "Corrected by the air data computer" if s.on(id) and s.ac else "Plain pressure reading"
		"alt_baro": return "%.2f (tower says 30.02)" % (s.val.get("baro", 2992.0) / 100.0)
	return ""


static func _breaker(s: A10Systems, id: String) -> String:
	var side := "left" if id.ends_with("_l") else "right"
	var what: String = {"batt_bus_trans": "the battery bus", "inter_comm": "the intercom", "uhf_comm": "the UHF radio", "iff": "the IFF",
		"master_caut": "the master caution light", "stby_att_ind": "the standby horizon", "pitot_heat_ac": "the pitot heater",
		"apu_cont": "the APU", "dc_fuel_pump": "the APU's fuel pump", "land_gear": "gear lights, horn and landing lights",
		"emer_flap": "emergency flap retract", "emer_trim": "emergency trim", "sps_and_rudder_auth_limit": "the stall warning",
		"inverter_pwr": "the inverter", "inverter_cont": "the inverter's control", "ignitor_l_r_1": "igniter set 1", "ignitor_l_r_2": "igniter set 2",
		"stores_jett_1": "jettison circuit 1", "stores_jett_2": "jettison circuit 2",
		"aux_ess_bus_0a": "emergency bus feed A", "aux_ess_bus_0b": "emergency bus feed B", "aux_ess_bus_tie": "the emergency bus tie"}.get(id, "")
	if what == "":
		what = "the %s %s" % [side, {"aileron_disc": "aileron disconnect", "elevator_disc": "elevator disconnect", "aileron_tab": "aileron tab light",
			"eng_start": "engine's starter valve", "fuel_shutoff": "fire handle's fuel valve", "bleed_air": "engine's bleed valve",
			"gen_cont": "generator", "converter": "DC converter"}.get(id.left(-2), id)]
	return ("Feeds " if s.cb(id) else "CUT OFF: ") + what
