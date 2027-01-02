extends SceneTree
## The Su-24M's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/su24_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: Su24Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		_aircraft(s)


## What FullPit makes of the levers' wishes.
func _aircraft(s: Su24Systems) -> void:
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


func fresh() -> Su24Systems:
	var s := Su24Systems.new()
	s.setup(PitModel.table("su24"))
	s.air["fuel_kg"] = 7000.0
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: Su24Systems, until := 99) -> int:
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


func said(s: Su24Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func airborne() -> Su24Systems:
	var s := fresh()
	s.air["on_ground"] = false; s.air["ias"] = 350.0; s.air["collective"] = 0.6; s.air["alt"] = 5000.0; s.air["agl"] = 4000.0
	s.air["vel"] = Vector3(0, 0, -180)
	s.quick_start(1.0); run(s, 6.0)
	s.air["chute"] = 0; run(s, 0.1); s.put("chute", 1); run(s, 0.1); ok(s.air["chute"] == 1, "under the yellow cover: both brake parachutes are out"); s.press("chute_off"); run(s, 0.1); ok(s.air["chute"] == 2, "СБРОС lets them go"); s.air["chute"] = 0; run(s, 0.1); ok(s.at("chute") == 0, "new ones: the cover is shut")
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
	for k: String in Su24Systems.FLYING:
		var x: Variant = Su24Systems.FLYING[k]
		if not s.items.has(k): bad.append(k)
		elif x is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == x): bad.append(k + "=" + x)
	var src := FileAccess.get_file_as_string("res://scripts/pits/su24_systems.gd")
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
	ok(s.running and s.share == [1.0, 1.0] and s.engines.all(func(e: PitTurbofan) -> bool: return absf(e.rpm - 68.0) < 1.5), "both engines idle at %d %%" % roundi(s.engines[0].rpm))
	ok(s.starting == [false, false] and s.turbine == [0.0, 0.0] and s.ac and s.hyd == [true, true], "the starting turbines shut down, generators and pumps work")
	ok(s.engines.all(func(e: PitTurbofan) -> bool: return e.ftit < 680.0), "no engine got too hot")
	ok(s.ready() and s.rwr_on and s.hud_light() > 0.5 and s.radar_on() and s.tv_t > 0.0, "platform, warner, head-up display, radar and camera work")
	ok(s.stab_ok and s.canopy_locked() and not s.brakes_set(), "the damper steadies it, canopy locked, brake off")
	ok(s.no_guns == "GEAR IS DOWN", "the weapons wait for the gear to come up")
	ok(s.air["flap_to"] == 0.5, "flaps at ВЗЛ for take-off")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	ok(on.is_empty(), "no red windows: %s" % [on])
	for k: String in s.lit:
		if k.begins_with("C_") and not k.begins_with("C_G_") and s.lit[k] > 0.0: on.append(k)
	ok(on.is_empty(), "nor any lamp that says something is wrong: %s" % [on])
	ok(s.says.is_empty(), "nothing went wrong on the way: %s" % [s.says])
	print("shutting it down")
	s.quick_stop(); run(s, 14.0)
	ok(not s.running and s.sw["thr1"] < 0.0 and s.sw["thr2"] < 0.0 and not s.ac and s.ess and s.lit["C_GEN_1"] > 0.0, "throttles СТОП: generators gone, the battery holds the lamps")

	print("what goes wrong when a step is missed")
	s = fresh(); s.press("start_1"); run(s, 0.2); ok(s.starting == [false, false] and said(s, "no power"), "no battery: ЗАПУСК does nothing")
	s.put("bat", "ON"); run(s, 0.1); s.press("start_1"); run(s, 0.1); ok(said(s, "АГР ЗАПУСК"), "the main switch for starting is asked for"); s.put("start_main", "ON"); s.press("start_1"); ok(said(s, "fuel cock"), "then the fuel cock")
	s.put("fsov1", "ОТКР"); s.press("start_1"); ok(said(s, "fuel pump"), "the pump"); s.put("pump1", "ON"); s.press("start_1"); ok(said(s, "СТОП to МГ") and not s.starting[0], "and the throttle")
	s.sw["thr1"] = 0.0; run(s, 0.1); s.press("start_1"); run(s, 2.0); ok(s.starting[0] and s.lit["SS_1"] > 0.0 and not s.engines[0].lit, "all there: its little turbine turns it"); run(s, 22.0); ok(s.share == [1.0, 0.0] and not s.starting[0], "the left engine runs, the starter let go")
	ok(s.engines[1].rpm < 1.0, "the right one did not move"); s.put("start_mode", "ПРОКР"); s.press("start_2"); run(s, 12.0); ok(not s.engines[1].lit and not s.starting[1], "ПРОКР only turns it, without fire")
	ok(not s.stab_ok and s.lit["AP_OFF"] > 0.0, "damper off: its lamp burns"); s.press("af_damp"); run(s, 0.1); ok(not s.stab_ok and said(s, "САУ"), "ДЕМПФ needs САУ"); s.put("pw_sau", "ON"); s.put("gen1", "ON"); run(s, 0.1); s.press("af_damp"); run(s, 0.1); ok(s.stab_ok and s.lit["AF_DAMP"] > 0.0, "with it the damper works")
	s = fresh(); s.air["canopy_to"] = true; s.air["canopy"] = 1.0; s.cold(); run(s, 0.2); ok(s.is_at("canopy", "ОТКР"), "canopy open: its lever stands at ОТКР")
	s.put("canopy", "ГЕРМ"); run(s, 0.2); ok(said(s, "close first") and not s.canopy_locked(), "ГЕРМ too early: it closes first"); run(s, 4.0); s.put("canopy", "ГЕРМ"); run(s, 0.2); ok(s.canopy_locked(), "then it locks")
	s.put("canopy", "ОТКР"); run(s, 4.0); ok(s.air["canopy"] == 1.0 and s.is_at("canopy", "ОТКР"), "ОТКР opens it again")

	print("in flight")
	s = airborne()
	ok(s.running and s.ac and s.radar_on() and s.ready() and s.is_at("seat_arm", "OUT"), "quick start: all there at once")
	s.sw["thr1"] = 1.0; run(s, 5.0); ok(s.air["collective"] == 1.0 and s.sw["thr2"] == 1.0 and s.lit["AB_1"] > 0.0, "one throttle takes the other along: afterburner lamps")
	s.put("gear", "UP"); run(s, 1.0); ok(s.lit["GEAR_RED"] > 0.0, "wheels on their way: red"); run(s, 3.0); ok(s.air["gear_up"] and s.at("gear") == 0 and s.lit["G_NOSE"] == 0.0 and s.lit["GEAR_RED"] == 0.0 and s.no_guns == "" and s.no_bombs == "", "gear up: the weapons are free")
	s.put("flaps", "ПОС"); run(s, 0.3); ok(s.air["flap_to"] == 1.0, "flaps down"); s.put("flaps", "УБР"); run(s, 0.3); ok(s.air["flap_to"] == 0.0, "and up"); s.put("spd_brk", "ВЫП"); run(s, 0.3); ok(s.air["air_brake_to"] == 1.0, "air brakes out")
	s.air["air_brake_to"] = 0.0; run(s, 0.1); ok(s.at("spd_brk") == 0, "taken in by the MENU: the switch follows")
	s.air["sweep"] = 1.0; run(s, 0.1); ok(s.sw["sweep"] == 0.0 and s.val["sweep_i"] == 69.0, "wings swept back: lever and gauge follow"); s.sw["sweep"] = 0.6; run(s, 0.1); ok(s.sw["sweep"] == 0.0 and said(s, "computer"), "the lever cannot be pushed by hand")
	s.air["hyd"] = [false, false, true]; run(s, 0.3); s.put("gear", "DN"); run(s, 1.5); ok(s.air["gear_up"] and said(s, "no hydraulic pressure") and s.lit["C_HYD_1"] > 0.0 and s.lit["C_HYD_2"] > 0.0, "pressure lost: the gear stays")
	s.put("alt_gear", 1); s.put("gear", "DN"); run(s, 4.0); ok(not s.air["gear_up"] and s.lit["G_LEFT"] > 0.0, "compressed air pushes it out"); s.air["hyd"] = [true, true, true]
	s = airborne(); s.air["gear_up"] = true; s.air["gear"] = 0.0; s.cold(); s.quick_start(1.0); run(s, 1.0)
	s.put("w_kind", "АВБ"); run(s, 0.1); ok(s.air["weapon"] == "bomb" and s.lit["W_RDY"] > 0.0 and s.lit["BM_1"] > 0.0 and s.lit["BM_8"] > 0.0, "АВБ picks the bombs, a lamp for each of the eight pylons"); s.put("w_kind", "УР"); run(s, 0.1); ok(s.air["weapon"] == "kh29" and s.no_missiles == "" and s.lit["W_RDY"] > 0.0, "УР with ЗЕМЛЯ: the Kh-29T"); s.put("w_ag", "ВОЗДУХ"); run(s, 0.1); ok(s.air["weapon"] == "r60", "УР with ВОЗДУХ: the R-60"); s.air["weapon"] = "kh29"; run(s, 0.1); ok(s.is_at("w_ag", "ЗЕМЛЯ"), "the game's button turns that switch too"); s.air["weapon"] = "gun"; run(s, 0.1); ok(s.is_at("w_kind", "ПУШКА"), "picked with the game's button: the knob follows")
	s.put("w_salvo", "СЕРИЯ"); s.put("w_step", "100"); run(s, 0.1); ok(s.bomb_run[0] == 4 and absf(s.bomb_run[1] - 0.556) < 0.01, "СЕРИЯ, 100 m: four bombs, %.2f s apart" % s.bomb_run[1]); s.put("w_fuse", "НЕ ВЗР"); run(s, 0.1); ok(s.bombs_dud, "НЕ ВЗР: they do not go off")
	s.put("w_jett", "СБРОС"); run(s, 0.1); ok(s.asks.has("jettison"), "АВАР СБРОС drops them all"); s.asks.clear(); s.put("w_jett", "ОТКЛ"); s.put("master_arm", "ОТКЛ"); run(s, 0.1); ok(s.no_guns != "" and s.no_bombs != "" and not s.hud_modes()["armed"], "ГЛАВНЫЙ off: nothing fires")
	s.air["fire"] = [true, false]; run(s, 0.1); ok(s.warn["C_FIRE_1"] and s.lit["C_FIRE_2"] == 0.0 and s._master, "left engine burns: its window and the red master")
	s.press("fire_1"); run(s, 0.2); ok(s.asks.has("bottle") and s.is_at("fsov1", "ПЕРЕКР") and not s.engines[0].lit and s.share[1] == 1.0, "pressed: that engine off, the bottle goes"); s.asks.clear(); s.air["fire"] = [false, false]
	run(s, 12.0); ok(s.ac and s.running and s.warn["C_GEN_1"], "the other generator carries on alone"); s.press("mc"); run(s, 0.1); ok(not s._master and s.lit["MASTER"] == 0.0, "red master pressed: out")
	s = airborne(); s.air["pos"] = Vector3(3000, 100, 0); run(s, 2.0); ok(absf(wrapf(float(s.val["hsi_brg"]) + float(s.val["hsi_card"]) - 270.0, -180, 180)) < 2.0 and s.val["way_km"] == 3.0, "the base, 3 km west, %s" % [s.val["way_km"]])
	s.press("wp_2"); run(s, 0.1); ok(s.stpt == 2 and s.goal() != s.air["base"] and s.lit["K_PPM_2"] > 0.0, "point 2 on the computer"); s.press("nav_ret"); run(s, 0.1); ok(s.stpt == 0, "ВОЗВР leads home")
	s.air["agl"] = 600.0; s.press("af_mv"); s.put("echelon", 1); run(s, 0.1); ok(s.hud_modes()["low"] and s.lit["AF_MV"] > 0.0 and s.clearance() == 200.0, "МВ: the glass leads over the hills at 200 m")
	s.press("af_off"); run(s, 0.1); ok(not s.hud_modes()["low"], "and out"); s.air["agl"] = 50.0; run(s, 0.1); ok(s.lit["RA_LOW"] > 0.0, "lower than the mark: the lamp")
	s.press("af_damp"); run(s, 0.1); ok(not s.stab_ok and s.lit["C_DAMP"] > 0.0, "damper off: you fly on the bare stick")
	s.air["radars"] = [{"level": RadarDefence.Level.SEARCH, "tag": "23", "pos": Vector3(3000, 0, -3000)}]; run(s, 0.05); var spo := s.lit.keys().filter(func(k: String) -> bool: return k.begins_with("SP") and s.lit[k] > 0.0)
	ok(spo.has("SPT_F") and spo.has("SPP_4") and not spo.has("SPP_5"), "a radar looks at us: %s" % [spo]); s.set_radar_jam("off"); run(s, 0.1); ok(s.radar_jam == "off", "jammer off by the MENU"); s.arm_flares(true); run(s, 0.1); ok(s.flares_auto, "АВТ: flares by themselves")
	s.air["engine_ok"] = [false, false]; s.air["ias"] = 200.0; run(s, 14.0); ok(not s.running and not s.ac and s.ess and s.conv and s.level(), "both engines out: battery and converter hold the gyros")
	s.air["engine_ok"] = [true, true]; s.quick_start(0.3); run(s, 5.0); ok(s.running, "and back from the MENU")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("su24", load(PitModel.model_path("su24")), load("res://models/pits/su24.png"))
	pit.pose_controls({"thr1": -0.2, "thr2": -0.2, "gear": 0.0}, 0.0)
	for id: String in ["thr1", "thr2"]:
		var a := pit.grab_point(pit.item(id))
		pit.moved(id)
		pit.pose_controls({id: 1.0}, 9.0)
		var far := a.z - pit.grab_point(pit.item(id)).z
		ok(far > 0.12 and far < 0.17, "%s slides %.3f m forward" % [id, far])
	pit.pose_readings(s.val)
	ok(pit.screens != null, "the displays have their glass")
	print("%d failed" % fails)
	quit(1 if fails else 0)
