extends SceneTree
## The F-16C's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/f16_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: F16Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		_aircraft(s)


## What FullPit makes of the levers' wishes.
func _aircraft(s: F16Systems) -> void:
	for a: String in s.asks.duplicate():
		if a.begins_with("flaps_"): s.air["flap_to"] = int(a.right(1)) * 0.5
		elif a == "gear": s.air["gear_up"] = not s.air["gear_up"]
		elif a.begins_with("canopy_"): s.air["canopy_to"] = a == "canopy_open"
		elif a.begins_with("pick_"): s.air["weapon"] = a.trim_prefix("pick_")
		else: continue
		s.asks.erase(a)
	s.air["canopy"] = move_toward(s.air["canopy"], 1.0 if s.air["canopy_to"] else 0.0, 1.0 / 90.0)
	s.air["gear"] = move_toward(s.air["gear"], 0.0 if s.air["gear_up"] else 1.0, 1.0 / 90.0)
	if s.power_lever >= 0.0:
		s.air["collective"] = s.power_lever
		s.power_lever = -1.0


func fresh() -> F16Systems:
	var s := F16Systems.new()
	s.setup(PitModel.table("f16"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: F16Systems, until := 99) -> int:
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


func said(s: F16Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func airborne() -> F16Systems:
	var s := fresh()
	s.air["on_ground"] = false; s.air["ias"] = 350.0; s.air["collective"] = 0.6; s.air["alt"] = 5000.0; s.air["agl"] = 4000.0
	s.air["vel"] = Vector3(0, 0, -180)
	s.quick_start(1.0); run(s, 6.0)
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
	for k: String in F16Systems.FLYING:
		var x: Variant = F16Systems.FLYING[k]
		if not s.items.has(k): bad.append(k)
		elif x is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == x): bad.append(k + "=" + x)
	var src := FileAccess.get_file_as_string("res://scripts/pits/f16_systems.gd")
	for m in RegEx.create_from_string("(?<![a-z_])(?:at|on|held|knob|_lamp|put)\\(\"([a-zA-Z0-9_]+)\"[,)]").search_all(src):
		var k := m.get_string(1)
		if not s.items.has(k) and not s.lit.has(k): bad.append(k)
	for m in RegEx.create_from_string("is_at\\(\"([a-zA-Z0-9_]+)\", \"([^\"]+)\"\\)").search_all(src):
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

	print("cold start by the checklist")
	s = fresh()
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s), %d s" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0], roundi(s.t)])
	run(s, 3.0)
	ok(s.running and s.share[0] == 1.0 and absf(s.engine.rpm - 70.0) < 1.0, "the engine idles at %d %%" % roundi(s.engine.rpm))
	ok(s.at("jfs") == 1 and s.jfs == 0.0 and s.main_gen and s.stby_gen and s.hyd == [true, true], "the starter let go, generators and pumps work")
	ok(s.aligned and s.radar_on() and s.rwr_on and s.hud_light() > 0.5 and s.mfd_on(), "platform, radar, warner, head-up display and displays work")
	ok(s.no_guns == "" and s.no_bombs == "" and s.no_missiles == "" and s.stab_ok and s.radar_jam == "auto", "armed, the flight computers steady it")
	ok(s.air["flap_to"] == 0.5, "flaps for take-off")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	ok(on.is_empty(), "no cautions: %s" % [on])
	for k: String in s.lit:
		if k.begins_with("W_") and s.lit[k] > 0.0: on.append(k)
	ok(on.is_empty(), "no warnings: %s" % [on])
	ok(s.says.is_empty(), "nothing went wrong on the way: %s" % [s.says])
	print("shutting it down")
	s.quick_stop(); run(s, 12.0)
	ok(not s.running and s.sw["thr"] < 0.0 and s.lit["C_ELEC_SYS"] > 0.0 and s.lit["W_ENGINE"] > 0.0, "throttle OFF: generators gone, ENGINE warning")

	print("what goes wrong when a step is missed")
	s = fresh(); s.put("jfs", "START 2"); run(s, 0.3); ok(s.at("jfs") == 1 and said(s, "no electrical power"), "no battery, no starter")
	s = fresh(); s.put("main_pwr", "BATT"); s.put("jfs", "START 2"); run(s, 5.0); s.sw["thr"] = 0.0; run(s, 5.0)
	ok(s.engine.hot and said(s, "HOT START") and s.engine.ftit > 900.0 and not s.running, "fuel too early: hot start, %d C" % roundi(s.engine.ftit))
	s.sw["thr"] = -0.2; run(s, 8.0); s.sw["thr"] = 0.0; run(s, 25.0); ok(s.running, "OFF, let it turn, IDLE again: it runs")
	ok(not s.ac and s.lit["E_MAIN_GEN"] == 1.0, "on BATT the generators stay off"); s.put("main_pwr", "MAIN PWR"); run(s, 0.2); ok(s.ac, "MAIN PWR brings them")
	s = fresh(); s.put("main_pwr", "MAIN PWR"); s.put("fuel_mst", "OFF"); s.put("jfs", "START 2"); run(s, 12.0); s.sw["thr"] = 0.0; run(s, 5.0); ok(not s.engine.lit, "fuel master off: no fire")
	s = fresh(); s.air["canopy_to"] = true; s.air["canopy"] = 1.0; s.put("main_pwr", "BATT"); run(s, 0.2); ok(s.lit["W_CANOPY"] == 1.0, "CANOPY warning")
	s.put("canopy", "CLOSE"); run(s, 4.0); ok(s.air["canopy"] == 0.0 and s.at("canopy") == 1, "its switch shuts it"); s.put("can_lock", "LOCK"); run(s, 0.1); ok(s.lit["W_CANOPY"] == 0.0, "locked")
	s.put("canopy", "OPEN"); run(s, 0.2); ok(not s.air["canopy_to"] and said(s, "unlock"), "it will not open locked")

	print("in flight")
	bad.clear()
	s = airborne()
	ok(s.running and s.ac and s.radar_on() and s.aligned and s.at("seat_arm") == 1, "quick start: all there at once")
	ok(absf(s.engine.rpm - 94.0) < 2.0, "lever at 60 %%: %d %%" % roundi(s.engine.rpm))
	s.sw["thr"] = 1.0; run(s, 5.0); ok(s.air["collective"] == 1.0 and s.engine.nozzle > 70.0 and s.engine.flow > 45000.0, "full lever: afterburner, nozzle %d %%, %d lb/h" % [s.engine.nozzle, s.engine.flow])
	s.put("eng_cont", "SEC"); run(s, 5.0); ok(s.engine.flow < 11000.0 and s.lit["C_SEC"] > 0.0, "SEC: no afterburner"); s.put("eng_cont", "PRI")
	s.put("gear", "UP"); run(s, 4.0); ok(s.air["gear_up"] and s.at("gear") == 0 and s.lit["G_NOSE"] == 0.0 and s.air["flap_to"] == 0.0, "gear up, the flaps go with it")
	s.air["hyd"] = [true, false, true]; run(s, 0.3); s.put("gear", "DN"); run(s, 1.5); ok(s.air["gear_up"] and said(s, "system B"), "system B lost: the gear stays")
	s.put("alt_gear", 1); s.put("gear", "DN"); run(s, 4.0); ok(not s.air["gear_up"] and s.lit["G_LEFT"] == 1.0, "ALT GEAR lets it fall"); s.air["hyd"] = [true, true, true]
	ok(s.lit["AOA_LO"] == 1.0, "angle of attack lamps"); s.air["alpha"] = 10.0; run(s, 0.2); ok(s.lit["AOA_OK"] == 1.0, "on speed")
	s.press("icp_aa"); run(s, 0.1); ok(s.air["weapon"] == "aim9" and s.lit["ICP_AA"] > 0.0, "A-A picks the Sidewinders")
	s.press("icp_ag"); run(s, 0.1); ok(s.air["weapon"] == "bomb", "A-G the bombs"); s.press("mfdr_14"); s.press("mfdl_12"); s.press("mfdl_20"); run(s, 0.1)
	ok(s.pages == ["SMS", "FCR"] and s.bomb_run[0] == 4, "the displays' keys change the pages and the ripple")
	s.press("alt_rel"); ok(s.asks.has("bomb"), "ALT REL drops"); s.asks.clear()
	s.put("master_arm", "OFF"); run(s, 0.1); ok(s.no_guns != "" and s.hud_modes()["arm"] == "SAFE", "MASTER ARM off: nothing fires, SAFE in the glass")
	s.sw["emer_jett"] = 1.0; run(s, 1.0); ok(s.asks.has("jettison"), "EMER STORES JETTISON"); s.asks.clear(); s.sw["emer_jett"] = 0.0
	s.air["pos"] = Vector3(3704, 100, 0); run(s, 2.0); ok(absf(wrapf(float(s.val["hsi_brg"]) + float(s.val["hsi_card"]) - 270.0, -180, 180)) < 2.0 and s.val["dme"] == 20.0, "HSI: the base, 2.0 miles west")
	s.press("key_4"); s.press("key_4"); ok(s.stpt == 1 and s.goal().x == MapLayout.LANDING_ZONES[0]["center"].x and s.ded_lines()[0].begins_with("STPT"), "the keypad picks a steerpoint")
	for k in ["com1", "com2", "iff", "list"]: s.press("icp_" + k); bad.append_array([] if s.ded_lines().size() == 3 else [k])
	ok(bad.is_empty(), "every page of the data entry display has its lines")
	s.air["fire"] = [true]; run(s, 0.1); ok(s.lit["W_ENG_FIRE"] == 1.0 and s.lit["MASTER_CAUTION"] == 1.0, "ENG FIRE, MASTER CAUTION"); s.press("mc"); run(s, 0.1); ok(s.lit["MASTER_CAUTION"] == 0.0, "pressed: out"); s.air["fire"] = [false]
	s.put("ins", "OFF"); run(s, 0.2); ok(s.val["att_flag"] == 1.0 and not s.hud_modes()["ladder"] and s.val["sai_flag"] == 0.0, "platform off: flag, no ladder, the standby horizon carries on")
	s.air["engine_ok"] = [false]; run(s, 12.0); ok(not s.running and s.epu and s.ac and s.hyd[0] and s.lit["EPU_RUN"] == 1.0 and s.epu_fuel < 100.0, "engine out: the emergency unit takes over, %d %% left" % s.epu_fuel)
	s.put("epu", "OFF"); run(s, 4.0); ok(not s.ac and s.dc, "without it only the battery")
	s = airborne(); s.air["radars"] = [{"level": RadarDefence.Level.LOCK, "tag": "8", "pos": Vector3.ZERO}]; run(s, 0.05); ok(s.lit["L_ta_act"] == 1.0, "a radar follows us: ACT/PWR lights")
	s.put("rf", "SILENT"); run(s, 0.1); ok(not s.radar_on() and s.radar_jam == "off", "RF SILENT: radar and jammer quiet")
	s.quick_stop(); run(s, 15.0); s.quick_start(0.3); run(s, 5.0); ok(s.running, "and back from the MENU")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("f16", load(PitModel.model_path("f16")), load("res://models/pits/f16.png"))
	pit.pose_controls({"thr": -0.2, "gear": 0.0}, 0.0)
	var a := pit.grab_point(pit.item("thr"))
	pit.moved("thr"); pit.moved("gear")
	pit.pose_controls({"thr": 1.0, "gear": 1.0}, 9.0)
	ok(absf(a.z - pit.grab_point(pit.item("thr")).z - 0.158) < 0.03, "the throttle slides %.3f m forward" % (a.z - pit.grab_point(pit.item("thr")).z))
	pit.pose_readings(s.val)
	ok(pit.screens != null, "the displays have their glass")
	print("%d failed" % fails)
	quit(1 if fails else 0)
