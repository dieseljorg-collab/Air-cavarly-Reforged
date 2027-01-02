extends SceneTree
## The MiG-29's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/mig29_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: MiG29Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		_aircraft(s)


## What FullPit makes of the levers' wishes.
func _aircraft(s: MiG29Systems) -> void:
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


func fresh() -> MiG29Systems:
	var s := MiG29Systems.new()
	s.setup(PitModel.table("mig29"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: MiG29Systems, until := 99) -> int:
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


func said(s: MiG29Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func airborne() -> MiG29Systems:
	var s := fresh()
	s.air["on_ground"] = false; s.air["ias"] = 350.0; s.air["collective"] = 0.6; s.air["alt"] = 5000.0; s.air["agl"] = 4000.0
	s.air["vel"] = Vector3(0, 0, -180)
	s.quick_start(1.0); run(s, 6.0)
	s.air["chute"] = 0; s.press("chute"); run(s, 0.1); ok(s.air["chute"] == 1, "ВЫПУСК ПАРАШЮТА: the brake parachute is out"); s.press("chute_off"); run(s, 0.1); ok(s.air["chute"] == 2, "СБРОС ПАРАШ lets it go"); s.press("chute"); run(s, 0.1); ok(s.air["chute"] == 2 and s.note("chute") == "", "there is only one"); s.air["chute"] = 0
	return s


func _go() -> void:
	print("cold and dark")
	var s := fresh()
	run(s, 1.0)
	ok(not s.dc and not s.running and s.share.size() == 2, "nothing has power")
	ok(s.lit.values().all(func(x: float) -> bool: return x == 0.0), "every lamp is dark")
	var bad := []
	for st: Array in s.steps():
		if not s.items.has(st[1]): bad.append(st[1])
	for k: String in MiG29Systems.FLYING:
		var x: Variant = MiG29Systems.FLYING[k]
		if not s.items.has(k): bad.append(k)
		elif x is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == x): bad.append(k + "=" + x)
	var src := FileAccess.get_file_as_string("res://scripts/pits/mig29_systems.gd") + FileAccess.get_file_as_string("res://scripts/pits/mig29_screens.gd")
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
	ok(s.running and s.share == [1.0, 1.0] and s.engines.all(func(e: PitTurbofan) -> bool: return absf(e.rpm - 68.0) < 1.0), "both engines idle at %d %%" % roundi(s.engines[0].rpm))
	ok(not s.apu_on and s.crank == -1 and s.ac and s.hyd == [true, true] and s.volts > 27.0, "the starter shut down, generators and pumps work")
	ok(s.engines.all(func(e: PitTurbofan) -> bool: return e.ftit < 680.0 and not e.hot), "no engine got too hot")
	ok(s.ready() and s.radar_on() and s.rwr_on and s.hud_light() > 0.5, "platform, radar, warner and head-up display work")
	ok(s.stab_ok and s.canopy_locked() and not s.brakes_set(), "the damper steadies it, canopy locked, brake off")
	ok(s.ramps == [100.0, 100.0], "the intake ramps are shut on the ground")
	ok(s.no_guns == "GEAR IS DOWN" and s.air["flap_to"] == 1.0, "the weapons wait for the gear to come up, flaps for take-off")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	for k: String in s.lit:
		if k in ["T_DAMP_OFF", "S_PTO", "CLOSE_CAN", "GEAR_RED", "ADI_CAGE", "SPO_LOCK"] and s.lit[k] > 0.0: on.append(k)
	ok(on.is_empty() and s.aekran().is_empty(), "nothing warns: %s %s" % [on, s.aekran()])
	ok(s.says.is_empty(), "nothing went wrong on the way: %s" % [s.says])
	print("shutting it down")
	s.quick_stop(); run(s, 14.0)
	ok(not s.running and s.sw["thr1"] < 0.0 and s.sw["thr2"] < 0.0 and not s.ac and s.ess, "throttles at СТОП: only the battery is left")
	s.put("bat", "OFF"); run(s, 0.2); ok(s.lit.values().all(func(x: float) -> bool: return x == 0.0), "battery off: dark")

	print("what goes wrong when a step is missed")
	s = fresh(); s.press("gnd_start"); run(s, 0.5); ok(said(s, "АККУМ") and not s.apu_on, "no battery: no start")
	s.put("bat", "ON"); run(s, 0.1); s.press("gnd_start"); ok(said(s, "fuel pump"), "nor without the electrical switches"); s.put("el_frame", 1); run(s, 0.1); ok(s.is_at("gen_ac", "ON") and s.at("el_frame") == 0, "the frame pushes them on and springs back")
	s.press("gnd_start"); ok(said(s, "throttles"), "nor with the throttles at СТОП")
	s.sw["thr2"] = 0.0; s.put("start_sel", "ПРАВ"); run(s, 0.1); s.press("gnd_start"); run(s, 28.0); ok(s.share == [0.0, 1.0] and s.lit["T_OIL_1"] > 0.0 and s.lit["T_OIL_2"] == 0.0 and not s.apu_on, "ПРАВ starts the right one alone")
	s.put("start_sel", "ОБА"); s.sw["thr1"] = 0.0; run(s, 5.0); ok(not s.engines[0].lit, "a throttle pushed forward alone starts nothing"); s.press("gnd_start"); run(s, 25.0); ok(s.share == [1.0, 1.0], "and the left one follows")
	ok(not s.stab_ok and s.lit["T_DAMP_OFF"] > 0.0 and s.aekran() == ["ВКЛЮЧИ", "ДЕМПФЕР"], "AEKRAN asks for the damper"); s.press("af_damp"); ok(said(s, "САУ"), "which needs its switch"); s.put("sys_frame", 1); run(s, 0.1); s.press("af_damp"); run(s, 0.1); ok(s.stab_ok and s.lit["AF_DAMP"] > 0.0, "then it holds")
	s = fresh(); s.put("bat", "ON"); s.put("el_frame", 1); s.put("apu_mode", "ПРОКР"); s.sw["thr1"] = 0.0; s.sw["thr2"] = 0.0; run(s, 0.1); s.press("gnd_start"); run(s, 16.0); ok(not s.running and s.engines[0].rpm > 5.0, "ПРОКР only turns the engines")
	s = fresh(); s.air["canopy_to"] = true; s.air["canopy"] = 1.0; s.cold(); run(s, 0.2); ok(s.at("canopy") == 0, "canopy open: its lever stands at ОТКР")
	s.put("canopy", "ГЕРМ"); run(s, 0.2); ok(s.at("canopy") == 2 and said(s, "close first"), "ГЕРМ too early: it closes first"); run(s, 4.0); s.put("canopy", "ГЕРМ"); run(s, 0.2); ok(s.canopy_locked(), "then it locks")
	s.put("canopy", "ОТКР"); run(s, 4.0); ok(s.air["canopy"] == 1.0 and s.at("canopy") == 0, "ОТКР opens it again")

	print("in flight")
	s = airborne()
	ok(s.running and s.ac and s.radar_on() and s.ready() and s.at("seat_arm") == 1, "quick start: all there at once")
	ok(absf(s.val["ias_km"] - 648.2) < 0.5 and s.val["alt_km"] == 1.0 and absf(s.val["alt_m"] - 524.0) < 1.0, "metric: %d km/h, %d m" % [s.val["ias_km"], s.val["alt_km"] * 1000 + s.val["alt_m"]])
	s.sw["thr1"] = 1.0; run(s, 5.0); ok(s.air["collective"] == 1.0 and s.sw["thr2"] == 1.0 and s.lit["T_AB_1"] > 0.0 and s.lit["T_AB_2"] > 0.0, "one throttle takes the other along: afterburner lamps")
	s.put("gear", "UP"); run(s, 4.0); ok(s.air["gear_up"] and s.at("gear") == 0 and s.lit["G_NOSE"] == 0.0 and s.no_guns == "" and s.no_missiles == "", "gear up: the weapons are free")
	s.press("fl_up"); run(s, 0.1); ok(s.air["flap_to"] == 0.0, "flaps up"); s.put("spd_brk", "ВЫП"); run(s, 1.0); s.air["air_brake"] = 1.0; run(s, 0.1)
	ok(s.air["air_brake_to"] == 1.0 and s.at("spd_brk") == 1 and s.lit["BRK_UP"] > 0.0, "speed brakes out, their lamps")
	s.air["air_brake_to"] = 0.0; run(s, 0.1); ok(s.at("spd_brk") == 0, "taken in by the MENU: the switch follows")
	s.air["hyd"] = [false, true, true]; run(s, 0.3); s.put("gear", "DN"); run(s, 1.5); ok(s.air["gear_up"] and said(s, "no pressure") and s.lit["T_HYD"] > 0.0 and s.aekran() == ["ОБЩАЯ", "ГИДРО"], "general pressure lost: the gear stays, AEKRAN says so")
	s.put("alt_gear", 1); s.put("gear", "DN"); run(s, 4.0); ok(not s.air["gear_up"] and s.lit["G_LEFT"] > 0.0 and s.val["air_e"] < 0.0, "АВАР ШАССИ blows it down")
	s.press("fl_dn"); ok(not s.asks.has("flaps_2"), "no pressure: no flaps"); s.press("fl_em"); ok(s.asks.has("flaps_2"), "but АВАР ВЫП works"); s.air["hyd"] = [true, true, true]; run(s, 0.1)
	s.put("wpn", "Р-60"); run(s, 0.2); ok(s.air["weapon"] == "r60" and s.is_at("wcs", "ТП") and s.hud_word() == "ТП", "the stick's switch picks the R-60s and the big knob goes to ТП")
	s.air["weapon"] = "gun"; run(s, 0.1); ok(s.at("wpn") == 2 and s.asks.is_empty() and s.is_at("wcs", "ОПТ"), "the WEAPON button moves both too")
	s.put("master_arm", "ОТКЛ"); run(s, 0.1); ok(s.no_guns != "" and not s.hud_modes()["armed"], "ГЛАВН off: nothing fires")
	s.press("mc"); s.air["fire"] = [true, false]; run(s, 0.1); s.lit.erase("x"); ok(s.lit["T_FIRE_1"] > 0.0 and s.lit["T_FIRE_2"] == 0.0 and s._master and s.aekran() == ["ПОЖАР", "ЛЕВ ДВ"], "left engine burns: lamp, master warning, AEKRAN")
	s.put("fire_ext", 0); run(s, 0.1); ok(not s.asks.has("bottle") and said(s, "ПЕРЕКР ТОПЛ"), "the bottle needs the fuel shut first"); s.put("fire_ext", 1); run(s, 0.1)
	s.put("fsov1", "ЗАКР"); run(s, 0.1); s.put("fire_ext", 0); run(s, 0.1); ok(s.asks.has("bottle") and not s.engines[0].lit and s.share[1] == 1.0, "shut, then ЛЕВ: that engine off, the bottle goes"); s.asks.clear(); s.air["fire"] = [false, false]; s.put("fire_ext", 1)
	run(s, 12.0); ok(s.ac and s.running, "one engine carries the generators"); s.press("mc"); run(s, 0.3); ok(s.lit["MASTER_CAUTION"] == 0.0, "the red lamp pressed: out")
	s = airborne(); s.air["pos"] = Vector3(12000, 100, 0); run(s, 2.0); ok(absf(wrapf(float(s.val["hsi_brg"]) + float(s.val["hsi_card"]) - 270.0, -180, 180)) < 2.0 and s.val["way_km"] == 12.0 and s.lit["N_NEAR"] > 0.0, "course dial: the base, 12 km west")
	s.press("wp_2"); run(s, 0.1); ok(s.stpt == 2 and s.lit["WP_2"] > 0.0, "the orange keys pick a point"); s.press("nav_ret"); ok(s.stpt == 0, "ВОЗВРАТ leads home")
	s.press("af_damp"); run(s, 0.1); ok(not s.stab_ok and s.lit["T_DAMP_OFF"] > 0.0, "ДЕМП off: you fly on the bare stick"); s.press("af_damp"); run(s, 0.1); ok(s.stab_ok, "and on again")
	s.air["radars"] = [{"level": RadarDefence.Level.LOCK, "tag": "23", "pos": s.air["pos"] + Vector3(2000, 0, -1200)}, {"level": RadarDefence.Level.SEARCH, "tag": "15", "pos": s.air["pos"] + Vector3(-100, 0, 3000)}]; run(s, 0.05)
	ok(s.lit["SPO_LOCK"] > 0.0 and s.lit["SPO_R50"] > 0.0 and s.lit["SPG_L180"] > 0.0 and s.lit["SPT_E"] > 0.0 and s.lit["SPP_8"] > 0.0 and s.lit["SPP_12"] == 0.0, "the warner: a gun follows us from the right, a fighter searches behind")
	s.put("spo_on", "ОТКЛ"); run(s, 0.1); ok(not s.rwr_on and s.lit["SPO_LOCK"] == 0.0, "switched off: silent")
	s.press("flare"); ok(s.asks.has("flare"), "a flare"); s.asks.clear(); s.put("cm_prog", "ППС"); s.press("flare"); ok(s.asks.has("chaff"), "or chaff"); s.asks.clear()
	s.air["agl"] = 100.0; run(s, 0.1); ok(s.lit["RA_LOW"] > 0.0 and s.aekran() == ["ВЫСОТА", "ОПАСНАЯ"] and absf(s.val["ralt"] - 30.5) < 0.2, "lower than the bug: lamp and ВЫСОТА ОПАСНАЯ")
	s.put("pw_gyro", "OFF"); run(s, 0.2); ok(s.val["att_flag"] == 1.0 and not s.hud_modes()["level"], "platform off: flags, no horizon in the glass")
	s.air["engine_ok"] = [false, false]; run(s, 20.0); ok(not s.running and s.ess and not s.ac and s.boost < 0.5, "both engines out: battery only, heavy controls"); s.put("em_pump", "ON"); run(s, 0.1); ok(s.boost > 0.5 and s.lit["T_HYD_EM"] > 0.0, "the emergency pump helps")
	s.air["engine_ok"] = [true, true]; s.quick_start(0.3); run(s, 5.0); ok(s.running, "and back from the MENU")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("mig29", load(PitModel.model_path("mig29")), load("res://models/pits/mig29.png"))
	pit.pose_controls({"thr1": -0.2, "thr2": -0.2, "gear": 0.0}, 0.0)
	for id: String in ["thr1", "thr2"]:
		var a := pit.grab_point(pit.item(id))
		pit.moved(id)
		pit.pose_controls({id: 1.0}, 9.0)
		var far := a.z - pit.grab_point(pit.item(id)).z
		ok(far > 0.12 and far < 0.2, "%s slides %.3f m forward" % [id, far])
	pit.pose_readings(s.val)
	ok(pit.screens != null, "the displays have their glass")
	print("%d failed" % fails)
	quit(1 if fails else 0)
