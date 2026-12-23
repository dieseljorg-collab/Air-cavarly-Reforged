extends SceneTree
## The A-10's systems without a cockpit: a cold start by the book, what goes wrong when it isn't,
## and a sweep that proves every control changes something.
## godot --headless --path . --script res://tests/a10_test.gd

const DT := 1.0 / 30.0
var items: Array
var fails := 0


func _initialize() -> void:
	items = JSON.parse_string(FileAccess.get_file_as_string(A10Cockpit.DATA))["items"]
	_cold_start()
	_mistakes()
	_weapons()
	_boxes()
	_sweep()
	print("A-10: %s" % ("ALL OK" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)


func _check(what: String, ok: bool) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok: fails += 1


func _new() -> A10Systems:
	var s := A10Systems.new()
	s.setup(items)
	_run(s, 0.5)
	return s


func _run(s: A10Systems, secs: float) -> void:
	for k in int(secs / DT):
		s.step(DT)


func _until(s: A10Systems, ok: Callable, most: float) -> float:
	var t := 0.0
	while t < most and not ok.call():
		s.step(DT)
		t += DT
	return t


## Battery to two running engines, in the order of the start checklist.
func _start(s: A10Systems) -> void:
	for id: String in ["battery", "inverter"]: s.sw[id] = 0
	for id: String in ["boost_main_l", "boost_main_r", "boost_wing_l", "boost_wing_r"]: s.sw[id] = 0
	s.sw["apu"] = 0
	_until(s, func() -> bool: return s.apu_rpm > 99.0, 60)
	s.sw["apu_gen"] = 0
	_run(s, 5)
	for e: String in ["thr_l", "thr_r"]:
		s.sw[e] = 0.0
		_until(s, func() -> bool: return s.core[0 if e == "thr_l" else 1] > 56.0, 90)
	s.sw["apu_gen"] = 1; s.sw["apu"] = 1
	_run(s, 15)


func _cold_start() -> void:
	print("Cold start")
	var s := _new()
	_check("dark and dead at first", not s.dc_ess and s.lit.is_empty() and s.val["itt_L"] == 0.0)
	s.sw["battery"] = 0
	_run(s, 1)
	_check("the battery lights the caution panel (%d lamps)" % s.lit.size(), s.lit.get("C_L_GEN", 0.0) > 0.0 and s._master)
	_check("but not the instruments", not s.ac_ess)
	s.sw["inverter"] = 0
	_run(s, 1)
	_check("the inverter feeds the instruments", s.ac_ess and s.val["fuel_total"] > 9000.0)
	s.press("master_caution"); _run(s, 0.2)
	_check("master caution goes out when pressed", s.lit.get("MASTER_CAUTION", 0.0) == 0.0)
	s.sw["apu"] = 0
	var t := _until(s, func() -> bool: return s.apu_rpm > 99.0, 90)
	_check("the APU runs up in %.0f s" % t, t > 10.0 and t < 45.0)
	s.sw["apu_gen"] = 0; _run(s, 0.5)
	_check("its generator gives AC and DC", s.ac and s.dc and s.lit.get("C_L_CONV", 0.0) == 0.0)
	for id: String in ["boost_main_l", "boost_main_r", "boost_wing_l", "boost_wing_r"]: s.sw[id] = 0
	_run(s, 0.5)
	_check("boost pumps put their cautions out", s.lit.get("C_L_FUEL_PRESS", 0.0) == 0.0)
	s.sw["thr_l"] = 0.0
	var peak := 0.0
	t = 0.0
	while t < 90.0 and s.core[0] < 56.0:
		s.step(DT); t += DT
		peak = maxf(peak, s.itt[0])
	_check("left engine to idle in %.0f s, peak %.0f C" % [t, peak], t > 15.0 and t < 60.0 and peak > 600.0 and peak < 900.0)
	_run(s, 10)
	_check("left hydraulics %.0f psi, oil %.0f" % [s.hyd[0], s.oil[0]], s.hyd[0] > 2800.0 and s.oil[0] > 30.0)
	s.sw["thr_r"] = 0.0
	_until(s, func() -> bool: return s.core[1] > 56.0, 90)
	_run(s, 10)
	_check("both generators carry the load", s.gen[0] and s.gen[1])
	s.sw["apu_gen"] = 1; s.sw["apu"] = 1; _run(s, 30)
	_check("still alive with the APU off", s.ac and s.apu_rpm < 40.0 and s.burning[0] and s.burning[1])
	for id: String in ["sas_yaw_l", "sas_yaw_r", "sas_pit_l", "sas_pit_r", "anti_skid", "oxy_sup"]: s.sw[id] = 0
	s.sw["canopy"] = 2; s.sw["seat_arm"] = 0; s.sw["ins_mode"] = 1; s.sw["flap_lever"] = 1
	_run(s, 45)
	s.sw["ins_mode"] = 3; _run(s, 1)
	var left: Array[String] = []
	for k: String in s.lit:
		if k.begins_with("C_") and s.lit[k] > 0.0: left.append(k)
	_check("caution panel dark, left: %s" % [left], left.is_empty())
	_check("SAS holds, canopy shut, flaps %.0f" % s.flaps, s.on("sas_yaw_l") and s.canopy == 0.0 and absf(s.flaps - 7.0) < 0.1)
	s.sw["thr_l"] = 1.0; _run(s, 12)
	_check("full throttle: core %.0f fan %.0f ITT %.0f flow %.0f" % [s.core[0], s.fan[0], s.itt[0], s.flow[0]], s.core[0] > 96.0 and s.fan[0] > 85.0 and s.itt[0] > 780.0 and s.itt[0] < 880.0)
	s.sw["thr_l"] = -0.2; _run(s, 60)
	_check("throttle OFF stops it", not s.burning[0] and s.core[0] < 5.0 and s.lit.get("C_L_GEN", 0.0) > 0.0)
	_check("one engine keeps the lights on", s.ac and s.dc)
	_check("SAS drops out with the left hydraulics", not s.on("sas_yaw_l"))


func _mistakes() -> void:
	print("Mistakes")
	var s := _new()
	s.sw["battery"] = 0; s.sw["thr_l"] = 0.0
	_run(s, 20)
	_check("no air, no start", not s.burning[0] and s.core[0] < 5.0)
	s.sw["eng_l"] = 0; _run(s, 5); s.sw["eng_l"] = 1
	_check("ignition alone does not start it", not s.burning[0])
	s = _new()
	_start(s)
	s.sw["fire_l"] = 1.0; _run(s, 5)
	_check("the fire handle starves the left engine", not s.burning[0] and s.burning[1])
	s.sw["fire_disch"] = 0; _run(s, 0.2)
	_check("and the bottle goes", s.discharged[0] and not s.discharged[1])
	s.sw["gen_r"] = 1; _run(s, 1)
	_check("no generators: back to battery and inverter", not s.ac and s.dc_ess and s.ac_ess)
	s.sw["gear"] = 0; _run(s, 0.2)
	_check("the gear handle will not come up on the ground", s.at("gear") == 1)


func _weapons() -> void:
	print("Weapons")
	var s := _new()
	_start(s)
	s.sw["master_arm"] = 0; s.sw["gun_rate"] = 0; s.sw["trigger"] = 1; _run(s, 1)
	_check("the gun is blocked on the ground", s.rounds == 1174.0)
	s.sw["gnd_safety"] = 0; _run(s, 2); s.sw["trigger"] = 0; _run(s, 0.2)
	_check("ground safety overridden: %d rounds left" % int(s.rounds), s.rounds < 1060.0 and s.rounds > 1020.0)
	s.press("sta_4"); s.press("sta_5"); s.press("sta_7"); s.press("sta_8")
	s.sw["release"] = 6; s.sw["rip_qty_0"] = 0; s.sw["rip_qty_1"] = 3; s.sw["rip_int_0"] = 2; s.sw["rip_int_1"] = 0
	s.press("pickle"); _run(s, 0.1)
	_check("ripple: one bomb rack away at once", s.fired_off.size() == 1)
	_run(s, 1)
	_check("three after the interval", s.fired_off.size() == 3)
	s.press("jett_ext"); _run(s, 0.1)
	_check("jettison clears every pylon but the outer ones", s.fired_off.size() == 6 and s.has_store(1) and s.has_store(11))


## The navigation computer, radios, jammer, dispensers and recorder.
func _boxes() -> void:
	print("Computer, radios, dispensers")
	var s := _new()
	_start(s)
	s.sw["ins_mode"] = 1; _run(s, 40); s.sw["ins_mode"] = 3
	s.sw["ins_disp"] = 2
	for n in 3:
		s.sw["ins_dest"] = 2; _run(s, 0.1); s.sw["ins_dest"] = 1; _run(s, 0.1)
	_check("DEST toggle steps to place 3", s.ins_dest == 3)
	for k: String in ["2", "2", "9", "3", "0", "dot", "0"]: s.press("ins_k" + k)
	_check("the first key gives the letter: %s" % s.ins_entry, s.ins_entry == "N2930.0")
	s.press("ins_ll2")
	for k: String in ["6", "4", "7", "4", "5"]: s.press("ins_k" + k)
	s.press("ins_ll3")
	var c := s.place_at(3)
	_check("place 3 is now N%.3f E%.3f" % [c.x, c.y], c.distance_to(Vector2(29.5, 47.75)) < 0.002)
	s.sw["ins_disp"] = 3; s.press("ins_k3"); s.press("ins_ll1")
	_check("steering to place 3, %.1f nm" % s.places[3][1], s.ins_str == 3 and absf(s.places[3][1] - 33.7) < 0.3)
	s.press("ins_k9"); s.press("ins_k9"); s.press("ins_ll1")
	_check("nonsense is refused", s.ins_fault == "FORMAT ERROR" and s.ins_str == 3)
	s.press("ins_kfack"); s.press("ins_kclr"); s.press("ins_kclr")
	_check("FACK and CLR clean up", s.ins_fault == "" and s.ins_entry == "")
	s.press("ins_kmrk")
	_check("MRK keeps this place as A", s.places[10][2] == "MARK A")
	s.sw["uhf_mode"] = 1; s.sw["uhf_sel"] = 0; _run(s, 2)
	var f: int = s.val["uhf_khz"]
	s.sw["uhf_preset"] = 4; s.press("uhf_load"); s.sw["uhf_sel"] = 1; _run(s, 0.2)
	_check("UHF channel 5 keeps %.3f" % (f / 1000.0), s.freq("uhf") == f)
	s.sw["ky_pwr"] = 0; s.sw["ky_mode"] = 0
	_check("KY-58 on C/RAD 1 ciphers the UHF", s.cipher() == "uhf")
	s.press("ky_zero"); _check("ZERO wipes the keys", not s.keys_loaded)
	s.sw["ic_sel"] = 1; s.press("mic"); _check("the crew chief loads new ones", s.keys_loaded)
	s.sw["ale_chaff"] = 3; s.sw["ale_flare"] = 1; s.press("dispense"); _run(s, 1)
	_check("the dispensers are safe on the ground", s.chaff == 60 and s.flare == 30)
	s.sw["gnd_safety"] = 0; s.press("dispense"); _run(s, 1.5)
	var part := s.chaff
	s.press("ale_stop"); _run(s, 5)
	_check("chaff program stopped at %d, one flare out" % part, s.chaff == part and part == 57 and s.flare == 29)
	s.press("chaff_reset"); _check("RESET is only the counter", s.chaff_count == 60 and s.chaff == 57)
	s.sw["flare_jett"] = 0; _run(s, 4)
	_check("FLARE JETT empties the flares", s.flare == 0)
	s.sw["ecm_mode"] = 0; _run(s, 200); s.press("ecm_2"); _run(s, 0.1)
	_check("jammer program 2 on air", s.val["jam"] > 0.0 and s.lit.get("ECM_2", 0.0) > 0.0)
	s.sw["ecm_mode"] = 1; _run(s, 0.1); _check("STBY silences it", s.val["jam"] == 0.0)
	s.sw["avtr_src"] = 2; s.sw["avtr_pwr"] = 1; _run(s, 5)
	_check("recorder waits for a weapon", s.tape == 0.0 and s.lit.get("AVTR_STBY", 0.0) > 0.0)
	s.sw["avtr_pwr"] = 0; _run(s, 5); _check("and records", s.tape > 4.0 and s.lit.get("AVTR_REC", 0.0) > 0.0)


## Everything the outside can see or hear of the systems, as text.
func _look(s: A10Systems, id: String) -> Array:
	var v := {}
	for k: String in s.val: v[k] = snappedf(s.val[k], 0.01)
	var l := {}
	for k: String in s.lit:
		if k != "MASTER_CAUTION": l[k] = snappedf(s.lit[k], 0.01)
	var h := A10Effects.hum(s)
	for k: String in h: h[k] = snappedf(h[k], 0.01)
	var x := A10Effects.lights(s)
	x.erase("anti"); x["anti"] = s.on("lt_anti") and s.on("master_ext") and s.ac
	x["position"] = str(s.at("lt_pos")) if s.ac and s.on("master_ext") else ""
	return [v, l, h, x, s.circuits(), s.flood(), s.seat, s.canopy, s.selected.duplicate(), s.fired_off.duplicate(), s.ejected, s._master, [s.ins_dest, s.ins_str, s.ins_entry, s.places, s.presets, s.ins_fault, s.ins_km, s.ins_letters], s.events.duplicate(), A10Effects.note(s, id)]


## Two identical aircraft, one control changed in one of them: whatever then differs is its effect.
func _sweep() -> void:
	print("Every control")
	var screens := ["hud_mode", "hud_test", "hud_inten", "hud_disp", "hud_depr", "rwr_int", "ins_disp"]   # read by the screens
	var only_words: Array[String] = []
	var dead: Array[String] = []
	var n := 0
	var cold := _new()
	cold.sw["battery"] = 0; cold.sw["inverter"] = 0
	_run(cold, 2)
	var warm := _new()
	_start(warm)
	for kv: Array in [["gnd_safety", 0], ["master_arm", 0], ["rcvr_door", 0], ["ins_mode", 1], ["aim9_mode", 2], ["uhf_mode", 1], ["vhf_mode", 1], ["fm_mode", 1], ["tcn_mode", 2], ["iff_master", 3], ["oxy_sup", 0], ["ils_pwr", 1], ["tisl_mode", 1], ["ale_chaff", 1], ["ale_flare", 1], ["ecm_mode", 0], ["thr_l", 0.6], ["thr_r", 0.6], ["lt_aux", 0.5], ["ic_sel", 0], ["iff_m4", 0], ["master_ext", 0]]:
		warm.sw[kv[0]] = kv[1]
	warm.press("rwr_power"); warm.press("sta_4"); warm.sw["release"] = 2
	_run(warm, 45)
	# controls that only matter in a certain situation: put the aircraft in it first
	var when := {
		"downlock": {"gear": 1}, "lg_silence": {"downlock": 1, "gear": 0}, "rds_reset": {"gun_rate": 0, "trigger": 1}, "nav_tcn": {"_press": "nav_crs"},
		"sb_emer": {"speedbrake": 2}, "trim_ovrd": {"trim_emer": 1}, "trim_emer": {"trim_ovrd": 1}, "flap_emer": {"flap_lever": 2},
		"iff_ident": {"mic": 0}, "ky_mode": {"ky_pwr": 0}, "ky_pwr": {"ky_mode": 0}, "ins_kuse": {"ins_disp": 2}, "ins_kfack": {"ins_mode": 3, "_press": ["ins_k9", "ins_ll2"]}, "ins_ll1": {"_press": "ins_k3"}, "ins_ll2": {"_press": "ins_k3"}, "ins_ll3": {"_press": "ins_k3"}, "ins_ll4": {"_press": "ins_k3"}, "ins_lr1": {"_press": "ins_k3"}, "ins_lr2": {"_press": "ins_k3"}, "ins_lr3": {"_press": "ins_k3"}, "ins_lr4": {"_press": "ins_k3"}, "ins_kclr": {"_press": "ins_k4"}, "ale_stop": {"ale_chaff": 3, "_press": "dispense"}, "chaff_reset": {"_press": "dispense"}, "flare_reset": {"_press": "dispense"}, "ecm_reset": {"_press": "ecm_1"}, "ecm_xmit": {"_press": "ecm_1"}, "avtr_src": {"avtr_pwr": 0}, "avtr_pwr": {"avtr_src": 2}, "tv_test": {"tv_pwr": 0},
		"hars_hem": {"hars_mode": 1}, "hars_lat": {"hars_mode": 1}, "hars_hdg": {"hars_mode": 1}, "ecm_dim": {"_press": "ecm_1"}, "wpn_lt": {"arm_test": 1}, "cabin_temp": {"canopy": 2}, "trigger": {"gun_rate": 0}, "tisl_temp": {}, "tisl_track": {},
		"cb_aileron_disc_l": {"ail_jam": 0}, "cb_aileron_disc_r": {"ail_jam": 2}, "cb_elevator_disc_l": {"elev_jam": 0}, "cb_elevator_disc_r": {"elev_jam": 2},
		"cb_aileron_tab_l": {"mrfcs": 1}, "cb_aileron_tab_r": {"mrfcs": 1}, "cb_emer_trim": {"trim_ovrd": 1, "trim_emer": 1}, "uhf_vol": {"uhf_sq": 0}, "ic_uhf": {"uhf_sq": 0},
		"uhf_mode": {"uhf_sq": 0}, "cb_uhf_comm": {"uhf_sq": 0}, "ic_int": {"ic_hm": 0}, "stall_vol": {"sas_test": 0}, "peak_vol": {"sas_test": 2}, "hars_ovrd": {}, "rwr_audio": {"rwr_test": 1},
		"cb_apu_cont": {"apu": 0}, "cb_dc_fuel_pump": {"apu": 0}, "fire_apu": {"apu": 0}, "crossfeed": {"boost_main_l": 1, "boost_wing_l": 1}, "apu_gen": {"apu": 0},
		"cb_aux_ess_bus_tie": {"emer_flood": 0}, "cb_aux_ess_bus_0a": {"emer_flood": 0, "cb_aux_ess_bus_0b": 0}, "cb_aux_ess_bus_0b": {"emer_flood": 0, "cb_aux_ess_bus_0a": 0},
		"cb_fuel_shutoff_l": {"fire_l": 1}, "cb_fuel_shutoff_r": {"fire_r": 1}, "cb_eng_start_l": {"thr_l": -0.2, "eng_l": 2}, "cb_eng_start_r": {"thr_r": -0.2, "eng_r": 2},
	}
	# three that work together with another control
	var one := _twin(warm)
	one.sw["downlock"] = 1; one.step(DT); one.sw["gear"] = 0; _run(one, 0.2); one.sw["downlock"] = 0; _run(one, 0.2)
	_check("DOWNLOCK lets the gear handle up, and the horn sounds", one.at("gear") == 0 and one.horn)
	one.press("lg_silence"); _run(one, 0.2)
	_check("L/G WARNING SILENCE stops it", not one.horn)
	one.events.clear(); one.sw["iff_ident"] = 0; one.press("mic")
	_check("IDENT is seen by the tower", one.events.any(func(e: String) -> bool: return "Ident observed" in e))
	one.g_max = 3.2; one.press("g_reset")
	_check("PUSH TO SET resets the G needle", one.g_max == 1.0)
	var shown_above := ["downlock", "iff_ident", "g_reset"]
	for it: Dictionary in items:
		if not it["kind"] in ["toggle", "rotary", "knob", "knob_pull", "lever", "breaker", "pull", "throttle", "wheel", "spot", "hat", "pedal", "button"]:
			continue
		n += 1
		var id: String = it["id"]
		var seen := id in screens or id in shown_above
		var words := false
		var ready := warm
		if when.has(id):
			ready = _twin(warm)
			var w: Dictionary = when[id]
			for k: String in w:
				if k == "_press":
					for one_id: String in (w[k] if w[k] is Array else [w[k]]): ready.press(one_id)
				else: ready.sw[k] = w[k]
			_run(ready, 3 if not id in ["cb_apu_cont", "cb_dc_fuel_pump", "fire_apu", "apu_gen", "cabin_temp", "cb_eng_start_l", "cb_eng_start_r"] else 25)
			ready.events.clear()
		for base: A10Systems in [ready, cold]:
			for goal: float in _goals(it, base):
				if seen: break
				var a := _twin(base)
				var b := _twin(base)
				b.sw[id] = goal
				if it["kind"] == "button" or it["kind"] == "spot" and goal == 1.0 or id.begins_with("eject"): b.press(id)
				if id == "canopy_jett": b.press(id)
				for secs: float in [0.1, 1.5]:
					_run(a, secs); _run(b, secs)
					var p := _look(a, id)
					var q := _look(b, id)
					for k in p.size():
						if str(p[k]) != str(q[k]):
							if k == p.size() - 1: words = true
							else: seen = true
		if not seen:
			if words: only_words.append(id)
			else: dead.append(id)
	_check("%d controls, %d change an instrument, lamp, light, sound or message" % [n, n - only_words.size() - dead.size()], true)
	print("        seen only in the line under the name (%d): %s" % [only_words.size(), ", ".join(only_words)])
	_check("the parts fit in the table the shader reads", items.size() < A10Cockpit.COLS)
	_check("none is dead: %s" % ", ".join(dead), dead.is_empty())


func _goals(it: Dictionary, s: A10Systems) -> Array:
	var now: float = s.sw.get(it["id"], 0.0)
	match it["kind"]:
		"knob", "throttle": return [0.0, 1.0]
		"wheel": return [fposmod(now + 1.0, 10.0)]
		"button", "spot", "pull", "pedal": return [1.0 - now] if it["id"] != "speedbrake" else [2.0]
	var out := []
	for k in it.get("pos", [0, 1]).size():
		if k != int(round(now)): out.append(float(k))
	return out


func _twin(s: A10Systems) -> A10Systems:
	var c := A10Systems.new()
	for p in s.get_property_list():
		if p["usage"] & PROPERTY_USAGE_SCRIPT_VARIABLE:
			var v: Variant = s.get(p["name"])
			c.set(p["name"], v.duplicate(true) if v is Dictionary or v is Array else v)
	c.events.clear()
	return c
