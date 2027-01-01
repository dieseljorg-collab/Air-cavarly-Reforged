extends SceneTree
## The Tornado's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/tornado_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: TornadoSystems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		_aircraft(s)


## What FullPit makes of the levers' wishes.
func _aircraft(s: TornadoSystems) -> void:
	for a: String in s.asks.duplicate():
		if a.begins_with("flaps_"): s.air["flap_to"] = int(a.right(1)) * 0.5
		elif a == "air_brake": s.air["air_brake_to"] = 0.0 if s.air["air_brake_to"] > 0.5 else 1.0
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


func fresh() -> TornadoSystems:
	var s := TornadoSystems.new()
	s.setup(PitModel.table("tornado"))
	s.air["fuel_kg"] = 4600.0
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: TornadoSystems, until := 99) -> int:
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


func said(s: TornadoSystems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func airborne() -> TornadoSystems:
	var s := fresh()
	s.air["on_ground"] = false; s.air["ias"] = 350.0; s.air["collective"] = 0.6; s.air["alt"] = 5000.0; s.air["agl"] = 4000.0
	s.air["vel"] = Vector3(0, 0, -180)
	s.quick_start(1.0); run(s, 6.0)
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
	for k: String in TornadoSystems.FLYING:
		var x: Variant = TornadoSystems.FLYING[k]
		if not s.items.has(k): bad.append(k)
		elif x is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == x): bad.append(k + "=" + x)
	var src := FileAccess.get_file_as_string("res://scripts/pits/tornado_systems.gd")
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
	ok(s.running and s.share == [1.0, 1.0] and s.engines.all(func(e: PitTurbofan) -> bool: return absf(e.rpm - 66.0) < 1.0), "both engines idle at %d %%" % roundi(s.engines[0].rpm))
	ok(not s.apu_on and s.main_gen == [true, true] and s.hyd == [true, true] and not s.eps, "the APU shut down, generators and pumps work")
	ok(s.engines.all(func(e: PitTurbofan) -> bool: return e.ftit < 680.0), "no engine got too hot")
	ok(s.aligned and s.rwr_on and s.hud_light() > 0.5 and s.tf_t > 0.0, "platform, warner, head-up display and terrain radar work")
	ok(s.stab_ok and s.radar_jam == "auto" and s.canopy_locked() and not s.brakes_set(), "CSAS steadies it, jammer ready, canopy locked, brake off")
	ok(s.no_guns == "GEAR IS DOWN", "the weapons wait for the gear to come up")
	ok(s.air["flap_to"] == 0.5, "flaps at MID for take-off")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	ok(on.is_empty(), "no captions on the warning panel: %s" % [on])
	for k: String in s.lit:
		if (k.begins_with("C_") or k.begins_with("CS_") or k.begins_with("GENF") or k.begins_with("FIRE_") or k.begins_with("GR_")) and s.lit[k] > 0.0: on.append(k)
	ok(on.is_empty(), "nor any lamp that says something is wrong: %s" % [on])
	ok(s.says.is_empty(), "nothing went wrong on the way: %s" % [s.says])
	print("shutting it down")
	s.quick_stop(); run(s, 12.0)
	ok(not s.running and s.sw["thr1"] < 0.0 and s.sw["thr2"] < 0.0 and not s.ac and s.ess and s.lit["C_GEN"] > 0.0, "throttles HP SHUT: generators gone, the battery holds the warning panel")

	print("what goes wrong when a step is missed")
	s = fresh(); s.put("apu", "START"); run(s, 1.0); ok(not s.apu_on and said(s, "battery"), "no battery: the APU does nothing")
	s = fresh(); s.put("gang", "DOWN"); run(s, 0.5); ok(TornadoSystems.RAPID.all(func(k: String) -> bool: return s.at(k) == 0) and s.at("gang") == 1, "the bar puts nine switches on and springs back")
	s.put("ign_c", "NORM"); s.put("gen2", "ON"); s.put("gen1", "ON"); s.put("hydsw1", "AUTO"); s.put("hydsw2", "AUTO"); s.put("apu", "START"); run(s, 8.0)
	ok(s.apu_ready() and s.lit["APU_RUN"] > 0.0 and s.main_gen == [false, true] and s.hyd == [false, true], "the APU turns the right gearbox: one generator, one pump")
	s.put("eng_start", "L"); run(s, 0.3); ok(s.crank == -1 and said(s, "X DRIVE"), "left engine: the clutch is open"); s.put("eng_start", "OFF"); run(s, 0.1)
	s.put("xdrive", "AUTO"); run(s, 0.2); ok(s.main_gen == [true, true] and s.lit["XD_SHUT"] > 0.0, "clutch AUTO: both gearboxes turn")
	s.put("eng_start", "R"); run(s, 0.2); s.put("eng_start", "OFF"); run(s, 1.0); s.sw["thr2"] = 0.0; run(s, 5.0); ok(s.engines[1].hot and said(s, "HOT START") and s.engines[1].ftit > 680.0, "fuel too early: hot start, %d C" % roundi(s.engines[1].ftit))
	s.sw["thr2"] = -0.2; run(s, 10.0); s.sw["thr2"] = 0.0; run(s, 25.0); ok(s.engines[1].driving() and s.share == [0.0, 1.0] and s.crank == -1, "HP SHUT, let it turn, IDLE again: the right engine runs, the drive let go")
	s.put("apu", "OFF"); run(s, 8.0); s.put("eng_start", "L"); run(s, 0.2); s.put("eng_start", "OFF"); run(s, 10.0); s.sw["thr1"] = 0.0; run(s, 14.0); ok(s.share == [1.0, 1.0], "the right engine turns the left one without the APU")
	ok(s.lit["CS_ROLL"] > 0.0 and not s.stab_ok, "CSAS not engaged: its lamps burn"); s.press("cs_roll"); run(s, 0.1); ok(s.stab_ok and s.lit["CS_ROLL"] == 0.0 and s.lit["CS_YAW"] > 0.0, "ROLL MD pressed: that channel works")
	s = fresh(); s.air["canopy_to"] = true; s.air["canopy"] = 1.0; s.cold(); run(s, 0.2); ok(s.at("canopy") == 2, "canopy open: its handle stands at RAISE")
	s.put("canopy", "LOCKED"); run(s, 0.2); ok(s.at("canopy") == 1 and said(s, "close first"), "LOCKED too early: it closes first"); run(s, 4.0); s.put("canopy", "LOCKED"); run(s, 0.2); ok(s.canopy_locked(), "then it locks")
	s.put("canopy", "RAISE"); run(s, 4.0); ok(s.air["canopy"] == 1.0 and s.at("canopy") == 2, "RAISE opens it again")

	print("in flight")
	s = airborne()
	ok(s.running and s.ac and s.tf_on() and s.aligned and s.at("seat_arm") == 1, "quick start: all there at once")
	s.sw["thr1"] = 1.0; run(s, 5.0); ok(s.air["collective"] == 1.0 and s.sw["thr2"] == 1.0 and s.engines[1].nozzle > 70.0 and s.lit["RHT_1"] > 0.0, "one throttle takes the other along: reheat, nozzles %d %%" % s.engines[0].nozzle)
	s.put("gear", "UP"); run(s, 1.0); ok(s.lit["GR_NOSE"] > 0.0, "wheels on their way: red"); run(s, 3.0); ok(s.air["gear_up"] and s.at("gear") == 0 and s.lit["G_NOSE"] == 0.0 and s.lit["GR_NOSE"] == 0.0 and s.no_guns == "" and s.no_bombs == "", "gear up: the weapons are free")
	s.put("flaps", "DWN"); run(s, 0.3); ok(s.air["flap_to"] == 1.0, "flaps down"); s.put("flaps", "UP"); run(s, 0.3); ok(s.air["flap_to"] == 0.0, "and up"); s.put("air_brake", "OUT"); run(s, 0.3); ok(s.air["air_brake_to"] == 1.0, "air brakes out")
	s.air["air_brake_to"] = 0.0; run(s, 0.1); ok(s.at("air_brake") == 0, "taken in by the MENU: the switch follows")
	s.air["sweep"] = 1.0; run(s, 0.1); ok(s.sw["sweep"] == 0.0 and s.val["wing_i"] == 67.0, "wings swept back: lever and gauge follow"); s.sw["sweep"] = 0.6; run(s, 0.1); ok(s.sw["sweep"] == 0.0 and said(s, "computer"), "the lever cannot be pushed by hand")
	s.air["hyd"] = [false, false, true]; run(s, 0.3); s.put("gear", "DN"); run(s, 1.5); ok(s.air["gear_up"] and said(s, "no hydraulic pressure") and s.lit["C_L_UTIL"] > 0.0 and s.lit["C_PFCS"] > 0.0, "pressure lost: the gear stays")
	s.put("emer_gear", 1); s.put("gear", "DN"); run(s, 4.0); ok(not s.air["gear_up"] and s.lit["G_LEFT"] > 0.0, "the striped handle lets it fall"); s.air["hyd"] = [true, true, true]
	s = airborne(); s.air["gear_up"] = true; s.air["gear"] = 0.0; s.cold(); s.quick_start(1.0); run(s, 1.0)
	s.press("w_too"); run(s, 0.1); ok(s.air["weapon"] == "bomb" and s.lit["W_TOO"] > 0.0 and s.lit["BOMB_RDY"] > 0.0, "TOO picks the bombs, BOMBS READY"); s.press("w_gun"); run(s, 0.1); ok(s.air["weapon"] == "gun" and s.lit["GUN_L"] > 0.0, "A/G GUN the cannons"); s.air["aim9_left"] = 2; s.press("msl_l"); run(s, 0.1); ok(s.air["weapon"] == "aim9" and s.lit["W_MSL"] > 0.0 and s.lit["MSL_R"] > 0.0, "MISSILE ARM the Sidewinders"); s.press("w_gun"); run(s, 0.1)
	s.put("brsl_l", "LOCK"); s.put("brsl_r", "LOCK"); run(s, 0.1); ok(s.no_bombs != "" and s.no_guns == "", "both bomb locks shut: no bombs"); s.put("mass", "SAFE"); run(s, 0.1); ok(s.no_guns != "" and not s.hud_modes()["free"], "MASS at SAFE: nothing fires")
	s.air["fire"] = [true, false]; run(s, 0.1); ok(s.lit["FIRE_1"] > 0.0 and s.lit["FIRE_2"] == 0.0 and s.lit["C_L_FIRE"] > 0.0 and s._master, "left engine burns: its light, the caption, ALARM")
	s.put("fire_e1", 1); s.press("fire_e1"); run(s, 0.1); ok(s.asks.has("bottle") and not s.engines[0].lit and s.share[1] == 1.0, "pressed: that engine off, the bottle goes"); s.asks.clear(); s.air["fire"] = [false, false]
	run(s, 12.0); ok(s.main_gen == [true, true] and s.running, "on one engine the cross drive keeps both generators going"); s.press("xd_open"); run(s, 0.2); ok(s.at("xdrive") == 1, "PUSH OPEN lets it go")
	s.press("mc"); run(s, 0.1); ok(not s._master and s.lit["ALARM"] == 0.0, "ALARM pressed: out")
	s = airborne(); s.air["pos"] = Vector3(3704, 100, 0); s.put("hsi_mode", "TAC"); run(s, 2.0); ok(absf(wrapf(float(s.val["hsi_brg"]) + float(s.val["hsi_card"]) - 270.0, -180, 180)) < 2.0 and s.val["dme"] == 2.0, "HSI: the base, 2 miles west")
	s.press("w_otf"); ok(s.stpt == 1 and s.goal() != s.air["base"], "OTF goes on to the next steerpoint")
	s.sw["a_tf"] = 1.0; run(s, 0.1); ok(s.hud_modes()["tf"] and s.lit["A_TF"] > 0.0 and s.clearance() == 400.0, "TF: the glass leads over the hills at 400 ft")
	s.air["agl"] = 200.0; run(s, 0.1); ok(s.lit["LHW"] > 0.0, "lower than the marker: LOW")
	s.csas.clear(); run(s, 0.1); ok(not s.stab_ok and s.lit["C_CSAS"] > 0.0, "CSAS off: you fly on the bare stick"); s.press("cs_eng"); run(s, 0.1); ok(s.stab_ok, "ENGAGE brings it back")
	s.air["radars"] = [{"level": RadarDefence.Level.SEARCH, "tag": "23", "pos": Vector3.ZERO}]; run(s, 0.05); ok(s.lit["TH_5"] > 0.0 and s.lit["TH_7"] == 0.0, "a Shilka looks at us: threat lamp 5"); s.set_radar_jam("off"); run(s, 0.1); ok(s.radar_jam == "off", "jammer off by the MENU")
	s.air["engine_ok"] = [false, false]; s.air["ias"] = 200.0; run(s, 8.0); ok(not s.running and not s.ac and s.ess and s.eps and s.hyd[1], "both engines out: battery and emergency pump hold on")
	s.air["engine_ok"] = [true, true]; s.quick_start(0.3); run(s, 5.0); ok(s.running, "and back from the MENU")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("tornado", load(PitModel.model_path("tornado")), load("res://models/pits/tornado.png"))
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
