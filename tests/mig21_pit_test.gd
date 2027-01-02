extends SceneTree
## The MiG-21SM's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/mig21_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: MiG21Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		_aircraft(s)


## What FullPit makes of the levers' wishes.
func _aircraft(s: MiG21Systems) -> void:
	for a: String in s.asks.duplicate():
		if a.begins_with("flaps_"): s.air["flap_to"] = int(a.right(1)) * 0.5
		elif a == "air_brake": s.air["air_brake_to"] = 0.0 if s.air["air_brake_to"] > 0.5 else 1.0
		elif a == "gear": s.air["gear_up"] = not s.air["gear_up"]
		elif a == "chute_pull": s.air["chute"] = 1
		elif a == "chute_drop": s.air["chute"] = 2
		elif a.begins_with("canopy_"): s.air["canopy_to"] = a == "canopy_open"
		elif a.begins_with("pick_"): s.air["weapon"] = a.trim_prefix("pick_")
		else: continue
		s.asks.erase(a)
	s.air["canopy"] = move_toward(s.air["canopy"], 1.0 if s.air["canopy_to"] else 0.0, 1.0 / 90.0)
	s.air["gear"] = move_toward(s.air["gear"], 0.0 if s.air["gear_up"] else 1.0, 1.0 / 90.0)
	if s.power_lever >= 0.0:
		s.air["collective"] = s.power_lever
		s.power_lever = -1.0


func fresh() -> MiG21Systems:
	var s := MiG21Systems.new()
	s.setup(PitModel.table("mig21"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: MiG21Systems, until := 99) -> int:
	var c := PitChecklist.new(s)
	var waited := 0.0
	while not c.over() and c.at < until and waited < 60.0:
		var st: Array = c.list[c.at]
		var it: Dictionary = s.items[st[1]]
		if waited == 0.0:
			s.sw[st[1]] = float(st[2])
			c.used(st[1])
			if it["kind"] == "button": s.press(st[1])
		run(s, 0.2)
		waited += 0.2
		if waited > 0.7 and PitTouch._springy(it, int(st[2])): s.sw[st[1]] = 1.0
		if c.update():
			waited = 0.0
			if PitTouch._springy(it, int(st[2])): s.sw[st[1]] = 1.0
			elif it["kind"] == "button" and not it.get("latch", false): s.sw[st[1]] = 0.0
	return c.at


func said(s: MiG21Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func airborne() -> MiG21Systems:
	var s := fresh()
	s.air["on_ground"] = false; s.air["ias"] = 350.0; s.air["collective"] = 0.6; s.air["alt"] = 5000.0; s.air["agl"] = 4000.0
	s.air["vel"] = Vector3(0, 0, -180)
	s.quick_start(1.0); run(s, 6.0)
	s.air["chute"] = 0; s.put("az_chute", "OFF"); s.press("chute"); run(s, 0.1); ok(s.air["chute"] == 0, "brake parachute: nothing without its breaker"); s.put("az_chute", "ON"); s.press("chute"); run(s, 0.1); ok(s.air["chute"] == 1, "with it, it is out"); s.put("chute_off", 1); run(s, 0.1); ok(s.air["chute"] == 2, "under the cover: let go"); s.air["chute"] = 0; run(s, 0.1); ok(s.at("chute_off") == 0, "a new one: the cover is shut")
	return s


func _go() -> void:
	print("cold and dark")
	var s := fresh()
	run(s, 1.0)
	ok(not s.dc and not s.running and s.share.size() == 1, "nothing has power")
	ok(s.lit.values().all(func(x: float) -> bool: return x == 0.0), "every lamp is dark")
	var bad := []
	for st: Array in s.steps():
		if not s.items.has(st[1]): bad.append(st[1])
	for k: String in MiG21Systems.SETTINGS:
		var x: Variant = MiG21Systems.SETTINGS[k]
		if not s.items.has(k): bad.append(k)
		elif x is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == x): bad.append(k + "=" + x)
	var src := FileAccess.get_file_as_string("res://scripts/pits/mig21_systems.gd") + FileAccess.get_file_as_string("res://scripts/pits/mig21_screens.gd")
	for m in RegEx.create_from_string("(?<![a-z_])(?:at|on|held|knob|_lamp|put|_mark)\\(\"([a-zA-Z0-9_]+)\"[,)]").search_all(src):
		var k := m.get_string(1)
		if not s.items.has(k) and not s.lit.has(k): bad.append(k)
	for m in RegEx.create_from_string("(?:is_at|put)\\(\"([a-zA-Z0-9_]+)\", \"([^\"]+)\"[ )]").search_all(src):
		var it: Dictionary = s.items.get(m.get_string(1), {})
		if not it.get("pos", []).any(func(p: String) -> bool: return p.strip_edges() == m.get_string(2)): bad.append(m.get_string(0))
	ok(bad.is_empty(), "%d steps, unknown controls or settings: %s" % [s.steps().size(), bad])
	var lamps := {}
	for id: String in s.items:
		var it: Dictionary = s.items[id]
		if it["kind"] == "lamp" or it.has("lamp"): lamps[it.get("lamp", id)] = true
	var ghosts := s.lit.keys().filter(func(k: String) -> bool: return not lamps.has(k))
	ok(ghosts.is_empty(), "no lamp is lit that the cockpit has not: %s" % [ghosts])
	var drives := []
	for id: String in s.items:
		var it: Dictionary = s.items[id]
		if it["kind"] in ["needle", "drum", "flag", "digit", "vtape", "tape"] and not s.val.has(it.get("drive", id)): drives.append(id)
	ok(drives.is_empty(), "every needle has a reading: %s" % [drives])
	s.put("bat", "ON"); s.sw["lamp_test"] = 1.0; run(s, 0.1)
	var dark := s.lit.keys().filter(func(k: String) -> bool: return s.lit[k] == 0.0)
	ok(dark.is_empty(), "the lamp test lights every one: %s" % [dark])

	print("cold start by the checklist")
	s = fresh()
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s), %d s" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0], roundi(s.t)])
	run(s, 3.0)
	ok(s.running and s.share == [1.0] and absf(s.engines[0].rpm - 50.0) < 1.0, "the engine idles at %d %%" % roundi(s.engines[0].rpm))
	ok(not s.apu_on and s.crank == -1 and s.ac and s.hyd == [true, true] and s.volts > 27.0, "the starter let go, generators and pumps work")
	ok(s.engines[0].ftit < 620.0 and not s.engines[0].hot, "it did not get too hot")
	ok(s.ready() and s.rwr_on and s.hud_light() > 0.5 and s.radar_on(), "gyros, warner, sight and radar work")
	ok(s.stab_ok and s.canopy_locked() and s.sealed() and not s.brakes_set() and s.landing_light and s.nav_lights, "dampers on, canopy locked and sealed, brake off, lights")
	ok(s.no_guns == "GEAR IS DOWN" and s.air["flap_to"] == 0.5 and s.lit["G_NOSE"] > 0.0 and s.lit["GR_NOSE"] == 0.0, "the gun waits for the gear to come up, flaps for take-off")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	ok(on.is_empty() and s.lit["GEAR_RED"] == 0.0 and s.lit["MASTER_CAUTION"] > -1.0, "nothing warns: %s" % [on]); s.press("mc"); run(s, 0.1); ok(s.lit["MASTER_CAUTION"] == 0.0, "the master warning goes out")
	ok(s.says.is_empty(), "nothing went wrong on the way: %s" % [s.says])
	ok(absf(s.val["rpm_hp"] - 50.0) < 1.5 and absf(s.val["rpm_lp"] - 35.0) < 2.0 and s.val["oil_p"] > 2.5 and s.val["hyd_g"] > 200.0, "the engine gauges: %d and %d %%, oil %.1f" % [s.val["rpm_hp"], s.val["rpm_lp"], s.val["oil_p"]])
	print("shutting it down")
	s.quick_stop(); run(s, 16.0)
	ok(not s.running and s.sw["thr1"] < 0.0 and not s.ac and s.ess, "throttle at СТОП: only the battery is left")
	s.put("bat", "OFF"); run(s, 0.2); s.put("o2_valve", "ЗАКР"); run(s, 0.1); ok(s.lit.values().all(func(x: float) -> bool: return x == 0.0), "battery off: dark")

	print("what goes wrong when a step is missed")
	s = fresh(); s.press("gnd_start"); run(s, 0.5); ok(said(s, "АККУМ") and not s.apu_on, "no battery: no start")
	s.put("bat", "ON"); run(s, 0.1); s.press("gnd_start"); ok(said(s, "АГРЕГАТ"), "nor without the starter's power")
	s.put("apu_pw", "ON"); run(s, 0.1); s.press("gnd_start"); ok(said(s, "НАСОС"), "nor without the fuel pump"); s.put("pumpr", "ON")
	s.press("gnd_start"); run(s, 12.0); ok(s.crank == -1 and not s.engines[0].lit and s.engines[0].rpm > 2.0, "ПРОКР only turns the engine"); run(s, 30.0); s.put("start_sel", "ЗАПУСК")
	s.press("gnd_start"); ok(said(s, "throttle"), "ЗАПУСК wants the throttle out of СТОП")
	s.sw["thr1"] = 0.0; run(s, 5.0); ok(not s.engines[0].lit, "the throttle pushed forward alone starts nothing"); s.press("gnd_start"); run(s, 25.0); ok(s.running and not s.ac and s.lit["T_GENX"] > 0.0 and s.lit["T_GENP"] > 0.0, "the button does; without their switches the generators stay off line")
	s.press("af_stab"); ok(said(s, "САУ") and not s.stab_ok, "the autopilot needs its switches"); s.put("inv1", "ON"); s.put("pw_sau", "ON"); s.put("pw_saut", "ON"); run(s, 0.1); s.press("af_stab"); run(s, 0.1); ok(s.stab_ok and s.lit["AF_STAB"] > 0.0 and s.lit["SAU_ON"] > 0.0, "then it holds"); s.press("af_off"); run(s, 0.1); ok(s.lit["AF_STAB"] == 0.0, "and lets go")
	s = fresh(); s.air["canopy_to"] = true; s.air["canopy"] = 1.0; s.cold(); run(s, 0.2); ok(s.at("canopy") == 0, "canopy open: its lever stands at ОТКР")
	s.put("canopy", "ЗАКР"); run(s, 0.2); s.put("seal", "ГЕРМ"); run(s, 0.2); ok(s.at("seal") == 0 and said(s, "close first"), "ГЕРМ too early: it waits"); run(s, 4.0); s.put("seal", "ГЕРМ"); run(s, 0.2); ok(s.canopy_locked() and s.at("seal") == 1, "then it seals")
	s.put("canopy", "ОТКР"); run(s, 0.2); ok(s.air["canopy_to"] and s.at("seal") == 0, "opening lets the seal go"); run(s, 4.0); s.air["canopy_to"] = false; run(s, 0.1); ok(s.at("canopy") == 1, "shut by the MENU: the lever follows")

	print("in flight")
	s = airborne()
	ok(s.running and s.ac and s.ready() and s.radar_on() and s.at("seat_arm") == 1, "quick start: all there at once")
	ok(absf(s.val["ias_r"] - 648.2) < 0.5 and absf(s.val["alt_kmf"] - 1.524) < 0.01 and absf(s.val["alt_m"] - 524.0) < 1.0 and s.val["ralt"] == 600.0, "metric: %d km/h, %.2f km" % [s.val["ias_r"], s.val["alt_kmf"]])
	s.sw["thr1"] = 1.0; run(s, 5.0); ok(s.air["collective"] == 1.0 and s.lit["T_AB"] > 0.0 and s.lit["T_NOZ"] > 0.0 and s.val["rpm_lp"] > 98.0, "throttle all the way: ФОРСАЖ"); s.put("ab_off", "ОТКЛ"); run(s, 1.5); ok(s.lit["T_AB"] == 0.0 and s.lit["T_NOZ"] == 0.0, "its switch off: no afterburner")
	ok(s.val["cone_i"] < 1.0 and s.lit["T4_CONE"] == 0.0, "the cone is in"); s.air["vel"] = Vector3(0, 0, -600); run(s, 4.0); ok(s.val["cone_i"] > 50.0 and s.lit["T4_CONE"] > 0.0 and absf(s.val["mach"] - 1.775) < 0.01, "at Mach 1.8 it is out"); s.put("cone", "РУЧН"); run(s, 5.0); ok(s.val["cone_i"] < 1.0, "by hand it goes where the knob says"); s.put("cone", "АВТ"); s.air["vel"] = Vector3(0, 0, -180)
	s.put("gear_lock", "ЗАКР"); s.put("gear", "UP"); run(s, 1.0); ok(not s.air["gear_up"] and said(s, "ЗАЩЕЛКА") and s.at("gear") == 1, "the lever is locked: the gear stays"); s.put("gear_lock", "ОТКР")
	s.put("gear", "UP"); run(s, 4.0); ok(s.air["gear_up"] and s.lit["G_NOSE"] == 0.0 and s.lit["GR_NOSE"] > 0.0 and s.no_guns == "", "gear up: red lamps, the gun is free")
	s.press("fl_up"); run(s, 0.1); ok(s.air["flap_to"] == 0.0, "flaps up"); s.put("spd_brk", "ВЫП"); run(s, 1.0); s.air["air_brake"] = 1.0; run(s, 0.1)
	ok(s.air["air_brake_to"] == 1.0 and s.lit["BRK_UP"] > 0.0, "speed brakes out, their lamp"); s.air["air_brake_to"] = 0.0; run(s, 0.1); ok(s.at("spd_brk") == 0, "taken in by the MENU: the switch follows")
	s.air["hyd"] = [false, true, true]; run(s, 0.3); s.put("gear", "DN"); run(s, 1.5); ok(s.air["gear_up"] and said(s, "no pressure") and s.lit["T_HYO"] > 0.0 and s.lit["T_HYB"] == 0.0, "main pressure lost: the gear stays up")
	s.put("alt_gear", 1); s.put("gear", "DN"); run(s, 4.0); ok(not s.air["gear_up"] and s.lit["G_LEFT"] > 0.0 and s.val["air_e"] < 7.0, "АВАР ШАССИ blows it down")
	s.says.clear(); s.press("fl_dn"); ok(not s.asks.has("flaps_2") and said(s, "no pressure"), "no pressure: no flaps"); s.air["hyd"] = [true, true, true]; run(s, 0.1); s.put("gear", "UP"); run(s, 4.0)
	ok(s.air["weapon"] == "gun" and s.is_at("asp_gun", "ПУШ") and s.lit["L_RDY"] > 0.0 and s.lit["W_GUN"] > 0.0, "the gun is chosen and ready")
	s.put("asp_gun", "РС"); run(s, 0.2); ok(s.air["weapon"] == "r60" and s.no_missiles == "" and s.is_at("ss_rns", "СС") and s.is_at("wsel", "СС"), "РС picks the R-60s, the shelf's switches turn along")
	s.air["locked"] = true; s.air["target_km"] = 2.0; run(s, 0.1); ok(s.lit["CUE_L"] > 0.0 and s.lit["P_SS"] > 0.0 and s.lit["ASP_RDY"] > 0.0 and absf(s.val["asp_d"] + 0.5) < 0.01, "the seeker hears: ПУСК beside the glass, the distance on the sight"); s.put("pw_ss", "OFF"); run(s, 0.1); ok(s.no_missiles != "" and s.lit["CUE_L"] == 0.0, "a cold seeker: no launch"); s.put("pw_ss", "ON"); s.air["locked"] = false
	s.put("asp_bomb", "Б"); run(s, 0.2); ok(s.air["weapon"] == "bomb" and s.is_at("air_gnd", "ЗЕМЛЯ") and s.at("wsel") == 0 and s.no_bombs == "" and s.bomb_run[0] == 2, "Б picks the bombs, both at once"); s.put("wsel", "2"); run(s, 0.1); ok(s.bombs_from == [2] and s.bomb_run[0] == 1 and s.lit["P_2"] > 0.0 and s.lit["P_1"] == 0.0, "2: only the right one"); s.put("wsel", "С-24"); run(s, 0.1); ok(s.no_bombs.contains("ВАРИАНТ"), "С-24: no bomb leaves")
	s.press("jett_in"); s.step(0.01); ok(s.asks.has("jettison") and s.bombs_from.is_empty(), "АВАР СБРОС throws both off"); s.asks.clear()
	s.air["weapon"] = "gun"; run(s, 0.1); ok(s.is_at("asp_gun", "ПУШ") and s.is_at("asp_bomb", "С") and s.asks.is_empty(), "the WEAPON button moves them too"); s.put("pw_gun", "OFF"); run(s, 0.1); ok(s.no_guns != "" and s.lit["L_RDY"] == 0.0, "ПУШКА off: nothing fires")
	ok(s.hud_modes()["aims"], "the sight shows net and mark"); s.put("asp_gyro", "НЕПОДВ"); ok(not s.hud_modes()["aims"], "НЕПОДВ: the net alone"); s.put("pw_asp", "OFF"); ok(s.hud_light() == 0.0, "its switch off: a clear glass")
	s.press("mc"); s.air["fire"] = [true]; run(s, 0.1); ok(s.lit["T_FIRE"] > 0.0 and s._master, "engine burns: lamp and master warning")
	s.put("fire_ext", 0); run(s, 0.1); ok(not s.asks.has("bottle") and said(s, "ПОЖАР"), "the bottle needs the throttle at СТОП first"); s.put("fire_ext", 1); run(s, 0.1)
	s.quick_stop(); run(s, 0.1); s.put("fire_ext", 0); run(s, 0.1); ok(s.asks.has("bottle") and not s.engines[0].lit, "shut, then ТУШИТЬ: the bottle goes"); s.asks.clear(); s.air["fire"] = [false]
	run(s, 16.0); ok(not s.running and s.ess and not s.ac and is_equal_approx(s.boost, 0.6), "engine out: battery and the spare pump"); s.put("pw_nas", "OFF"); run(s, 0.1); ok(s.boost < 0.5, "without that, heavy controls")
	s.sw["thr1"] = 0.0; run(s, 3.0); ok(not s.engines[0].lit, "the throttle alone does not light it again"); s.put("relight", "ЗАП"); run(s, 12.0); ok(s.running, "ЗАПУСК В ВОЗДУХЕ does")
	s.quick_stop(); run(s, 16.0); s.quick_start(0.3); run(s, 5.0); ok(s.running and s.at("relight") == 1, "and back from the MENU")
	s = airborne(); s.air["pos"] = Vector3(12000, 100, 0); run(s, 2.0); ok(absf(wrapf(float(s.val["hsi_brg"]) + float(s.val["hsi_card"]) - 270.0, -180, 180)) < 2.0 and s.val["way_km"] == 12.0 and s.lit["K_AZ"] > 0.0, "course dial: the base's beacon, 12 km west")
	s.press("ark_2"); run(s, 1.0); ok(s.stpt == 1 and s.lit["ARK_2"] > 0.0 and s.lit["ARK_1"] == 0.0 and s.is_at("brg_src", "АРК") and s.val["way_km"] == 0.0, "the radio compass's buttons pick another one, without distance")
	s.air["radars"] = [{"level": RadarDefence.Level.LOCK, "tag": "23", "pos": s.air["pos"] + Vector3(2000, 0, -1200)}]; run(s, 0.5); ok(s.lit["SPO_FR"] > 0.0 and s.lit["SPO_FL"] == 0.0 and s.lit["SPO_RR"] == 0.0, "the warner: a gun follows us from the front right")
	s.put("spo_on", "ОТКЛ"); run(s, 0.1); ok(not s.rwr_on and s.lit["SPO_FR"] == 0.0, "switched off: silent")
	s.air["agl"] = 200.0; run(s, 0.1); ok(s.lit["RA_LOW"] > 0.0 and absf(s.val["ralt"] - 61.0) < 0.2 and s.val["ra_bug"] == 100.0, "lower than the bug: the lamp")
	s.air["fuel_kg"] = 300.0; run(s, 3.0); ok(s.lit["F_450"] > 0.0 and s.lit["F_TANK"] > 0.0 and s.lit["W_TANK"] > 0.0 and s.lit["T_RES"] == 0.0 and absf(s.val["fuel_l"] - 0.385) < 0.02, "385 litres left: ОСТАТОК")
	s.air["fpm"] = -4000.0; s.air["gear_up"] = true; s.air["gear"] = 0.0; s.t = 0.0; run(s, 0.1); ok(s.lit["CUE_L"] > 0.0 and s.lit["BREAK_L"] > 0.0, "diving at the ground: ВЫВОД blinks")
	s.put("gyro1", "OFF"); s.put("gyro2", "OFF"); run(s, 0.2); ok(s.val["att_flag"] == 1.0 and s.val["hsi_flag"] == 1.0, "gyros off: flags")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("mig21", load(PitModel.model_path("mig21")), load("res://models/pits/mig21.png"))
	pit.pose_controls({"thr1": -0.2, "gear": 0.0}, 0.0)
	var a := pit.grab_point(pit.item("thr1"))
	pit.moved("thr1")
	pit.pose_controls({"thr1": 1.0}, 9.0)
	var far := a.z - pit.grab_point(pit.item("thr1")).z
	ok(far > 0.1 and far < 0.2, "the throttle slides %.3f m forward" % far)
	pit.pose_readings(s.val)
	ok(pit.screens != null, "the radar has its glass")
	print("%d failed" % fails)
	quit(1 if fails else 0)
