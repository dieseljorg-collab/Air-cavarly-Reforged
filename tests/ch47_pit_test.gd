extends SceneTree
## The Chinook's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/ch47_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: Ch47Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		var rpm: float = s.air["rpm"]          # a rotor that follows the engine, like the flight model's
		if s.running and rpm <= s.governor + 0.01: rpm = minf(s.governor, rpm + 1.0 / 300.0)
		else: rpm = maxf(0.0, rpm - 1.0 / 480.0)
		s.air["rpm"] = rpm


func fresh() -> Ch47Systems:
	var s := Ch47Systems.new()
	s.setup(PitModel.table("ch47"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: Ch47Systems, until := 99) -> int:
	var c := PitChecklist.new(s)
	var waited := 0.0
	while not c.over() and c.at < until and waited < 90.0:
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
	return c.at


## All set for the first starter.
func set_up() -> Ch47Systems:
	var s := fresh()
	var upto := 0
	for st: Array in s.steps():
		if st[1] == "st1": break
		upto += 1
	by_list(s, upto)
	return s


func said(s: Ch47Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


## START held for a second, the way a thumb would.
func light(s: Ch47Systems, n: String) -> void:
	s.put("st" + n, 2); run(s, 1.0); s.put("st" + n, 1)


func _go() -> void:
	print("cold and dark")
	var s := fresh()
	run(s, 1.0)
	ok(not s.dc and not s.displays() and not s.running, "nothing has power")
	ok(s.lit.values().all(func(x: float) -> bool: return x == 0.0), "every lamp is dark")
	var bad := []
	for st: Array in s.steps():
		if not s.items.has(st[1]): bad.append(st[1])
	for k: String in Ch47Systems.FLYING:
		if not s.items.has(k): bad.append(k)
		elif Ch47Systems.FLYING[k] is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == Ch47Systems.FLYING[k]): bad.append(k)
	ok(bad.is_empty(), "%d steps, unknown controls or settings: %s" % [s.steps().size(), bad])
	var src := FileAccess.get_file_as_string("res://scripts/pits/ch47_systems.gd") + FileAccess.get_file_as_string("res://scripts/pits/ch47_screens.gd")
	for m in RegEx.create_from_string("(?<![a-z_])(?:at|on|held|knob|_lamp|put)\\(\"([a-zA-Z0-9_]+)\"[,)]").search_all(src):
		var k := m.get_string(1)
		if not s.items.has(k) and not s.lit.has(k): bad.append(k)
	for m in RegEx.create_from_string("is_at\\(\"([a-zA-Z0-9_]+)\", \"([^\"]+)\"\\)").search_all(src):
		var it: Dictionary = s.items.get(m.get_string(1), {})
		if not it.get("pos", []).any(func(p: String) -> bool: return p.strip_edges() == m.get_string(2)): bad.append(m.get_string(0))
	for m in RegEx.create_from_string("c\\[\"([A-Z0-9_]+)\"\\]").search_all(src):
		if not s.items.has("C_" + m.get_string(1)): bad.append(m.get_string(1))
	ok(bad.is_empty(), "the systems only name controls and settings the cockpit has: %s" % [bad])
	var drives := []
	run(s, 0.2)
	for id: String in s.items:
		var d: String = s.items[id].get("drive", "") if s.items[id].get("drive") else ""
		if s.items[id]["kind"] in ["needle", "drum", "flag", "digit"] and not s.val.has(d): drives.append(id)
	ok(drives.is_empty(), "every needle has a reading: %s" % [drives])

	print("cold start by the checklist")
	s = fresh()
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s)" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0]])
	run(s, 20.0)
	ok(s.running and s.share[0] == 1.0 and s.share[1] == 1.0 and float(s.air["rpm"]) > 0.98, "both engines pull, rotors %d %%" % roundi(s.air["rpm"] * 100.0))
	ok(s.gen[0] and s.gen[1] and s.apu == 0.0 and s.displays() and s.flt[0] and s.flt[1], "generators and hydraulics carry on without the APU")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	ok(on.is_empty() and s.lit["MC"] == 0.0, "no cautions: %s" % [on])
	ok(s.stab_ok and s.boost == 1.0 and s._tacan() and s.nav_up(), "steadied, TACAN and navigation computer work")
	print("shutting it down")
	s.quick_stop(); run(s, 3.0)
	ok(not s.eng[0].lit and not s.eng[1].lit and not s.running, "both condition levers at STOP")
	run(s, 60.0)
	ok(s.dc and not s.ac, "slow rotors: the battery is alone")

	print("what goes wrong when a step is missed")
	s = fresh(); s.put("st1", 1); run(s, 0.3)
	ok(not s.eng[0].starter and said(s, "no electrical power"), "no battery, no starter")
	s = fresh(); s.put("batt", "ON"); s.put("st1", 1); run(s, 0.3)
	ok(not s.eng[0].starter and said(s, "hydraulic"), "no APU, no pressure")
	s = fresh(); s.put("batt", "ON"); s.put("apu", 2); run(s, 1.0)
	ok(s.apu == 0.0 and said(s, "left tank"), "no pump, no APU")
	s = set_up()
	ok(s.apu > 99.0 and s.ac and s.flt[0] and s.flt[1] and s.lit["C_APU_ON"] == 1.0, "APU on, its generator and pressure too")
	s.put("ign_key", "OFF"); s.put("st1", 1); run(s, 6.0); s.put("ecl1", 1); light(s, "1"); run(s, 5.0)
	ok(not s.eng[0].lit and said(s, "IGNITION key"), "no key, no spark")
	s.put("ign_key", "ON"); s.put("ecl1", 0); light(s, "1"); run(s, 3.0)
	ok(not s.eng[0].lit and said(s, "STOP"), "lever at STOP, no fuel")
	s.put("ecl1", 1); light(s, "1"); run(s, 2.0)
	ok(s.eng[0].lit, "with both it lights")
	s.put("st1", 0); run(s, 15.0)
	ok(not s.eng[0].lit and said(s, "too soon"), "START switch off too early: it dies")
	s = set_up(); s.put("ecl1", 1); s.put("st1", 2); run(s, 1.4); s.put("st1", 1); run(s, 3.0)
	ok(said(s, "HOT START"), "lit without air: hot start")
	s = set_up(); s.put("batt", "OFF"); run(s, 1.0)
	ok(s.dc and s.displays(), "the APU's generator carries on without the battery")

	print("navigation, radios and displays")
	s = fresh(); s.air["on_ground"] = false; s.air["at_base"] = false; s.air["rpm"] = 1.0; s.air["pos"] = Vector3(3000, 100, 0)
	s.quick_start(1.0); run(s, 2.0)
	ok(s.running and s.displays(), "quick start: all there at once")
	s.press("p_m_sys"); ok(s.mfd["p"] == "sys", "a page key")
	s.press("c_m_out"); ok(s.km["c"] == 10.0, "the map shows more")
	for k: String in "123456": s.press("cdu_" + k)
	s.press("cdu_ent"); ok(s.dest is Vector3 and Uh60Systems.to_grid(s.dest) == "123456", "steers to the grid")
	s.press("cdu_lst"); s.press("cdu_l2"); ok(s.lz == 1 and s.page == "NAV", "and to a landing zone: %s" % s.dest_name)
	s.press("cdu_ent"); ok(s.dest == null, "home again")
	run(s, 2.0); ok(absf(wrapf(float(s.val["brg1"]) - 270.0, -180, 180)) < 2.0, "needle 1 points to the base")
	s.put("tcn_1", 5); run(s, 0.2); ok(not s._tacan() and s.lit["TCN_T"] == 1.0, "another channel: nothing there")
	s.press("crs_vor"); ok(s.course()[0], "the VOR stands on the base's frequency")
	s.put("vor_dec", 0); ok(not s.course()[0], "and loses it when it is turned away")
	for k: String in "45500": s.press("fm_" + k)
	s.press("fm_ent"); ok(s.fm_khz == 45500, "FM tuned")
	s.press("adf_u0"); ok(s.adf_khz == 702 and not s._adf(), "ADF off the beacon"); s.press("adf_d0"); ok(s._adf(), "and back")
	print("in flight")
	s.quick_start(1.0); s.air["ias"] = 120.0; run(s, 12.0)
	ok(float(s.lct[0]) == 120.0, "the cyclic trim follows the speed")
	s.put("afcs", 0); run(s, 0.1); ok(not s.stab_ok and s.lit["C_NO1_AFCS_OFF"] == 1.0 and s.lit["MC"] == 1.0, "AFCS off: bare stick, the panel says so")
	s.put("afcs", 1); run(s, 0.1); ok(s.stab_ok, "one system is enough")
	s.put("beep1", 0); s.put("beep2", 0); run(s, 1.5); s.put("beep1", 1); s.put("beep2", 1); ok(s.governor > 1.015, "beep trim: rotors at %.1f %%" % (s.governor * 100.0))
	s.put("slt_fil", "ON"); run(s, 0.2); ok(not s.landing_light and said(s, "PLT SLT CONT"), "the searchlight needs its overhead switch")
	s.put("slt_p", "ON"); run(s, 0.2); ok(s.landing_light, "and then it shines")
	s.air["fire"] = [true, false]; run(s, 0.1); ok(s.lit["T1"] == 1.0 and s.lit["T2"] == 0.0, "handle 1 lights")
	s.put("fire_ext", 0); run(s, 0.1); s.put("fire_ext", 1); run(s, 0.1); ok(not s.asks.has("bottle") and said(s, "handle first"), "the bottle waits for the handle")
	s.put("fire_t1", 1); run(s, 0.2); s.put("fire_ext", 0); run(s, 0.1); ok(s.asks.has("bottle") and not s.eng[0].lit, "fuel cut, bottle fired")
	run(s, 2.0); ok(s.running and s.share[0] == 0.0 and s.share[1] == 1.0, "engine 2 flies on")
	s.air["hyd"] = [false, true, true]; run(s, 0.2); ok(s.boost < 1.0 and s.lit["C_NO1_HYD_FLT_CONTR"] == 1.0, "one flight control system lost: heavier")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("ch47", load(PitModel.model_path("ch47")), load("res://models/pits/ch47.png"))
	pit.pose_controls({}, 0.0)
	pit.pose_readings({"collective": 0.0})
	var lever := pit.item("collective")
	var box := pit.item("slt_fil")
	var a := pit.grab_point(box)
	pit.pose_readings({"collective": 1.0})
	var b := pit.grab_point(box)
	var pivot: Vector3 = lever["p"]
	ok(b.y - a.y > 0.10 and absf(a.distance_to(pivot) - b.distance_to(pivot)) < 0.001, "the switches ride up with the thrust lever by %.0f mm" % ((b.y - a.y) * 1000.0))
	print("%d failed" % fails)
	quit(1 if fails else 0)
