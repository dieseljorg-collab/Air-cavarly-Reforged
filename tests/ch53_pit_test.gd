extends SceneTree
## The CH-53G's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/ch53_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: Ch53Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		var rpm: float = s.air["rpm"]          # a rotor that follows the engine, like the flight model's
		if s.running and rpm <= s.governor + 0.01: rpm = minf(s.governor, rpm + 1.0 / 300.0)
		else: rpm = maxf(0.0, rpm - 1.0 / 480.0)
		s.air["rpm"] = rpm


func fresh() -> Ch53Systems:
	var s := Ch53Systems.new()
	s.setup(PitModel.table("ch53"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: Ch53Systems, until := 99) -> int:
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
func set_up() -> Ch53Systems:
	var s := fresh()
	var upto := 0
	for st: Array in s.steps():
		if st[1] == "st1": break
		upto += 1
	by_list(s, upto)
	return s


func said(s: Ch53Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func _go() -> void:
	print("cold and dark")
	var s := fresh()
	run(s, 1.0)
	ok(not s.dc and not s.running and s.braked, "nothing has power, the brake holds the rotor")
	ok(s.lit.values().all(func(x: float) -> bool: return x == 0.0), "every lamp is dark")
	var bad := []
	for st: Array in s.steps():
		if not s.items.has(st[1]): bad.append(st[1])
	for k: String in Ch53Systems.FLYING:
		if not s.items.has(k): bad.append(k)
		elif Ch53Systems.FLYING[k] is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == Ch53Systems.FLYING[k]): bad.append(k)
	ok(bad.is_empty(), "%d steps, unknown controls or settings: %s" % [s.steps().size(), bad])
	var src := FileAccess.get_file_as_string("res://scripts/pits/ch53_systems.gd")
	for m in RegEx.create_from_string("(?<![a-z_])(?:at|on|held|knob|_lamp|put)\\(\"([a-zA-Z0-9_]+)\"[,)]").search_all(src):
		var k := m.get_string(1)
		if not s.items.has(k) and not s.lit.has(k): bad.append(k)
	for m in RegEx.create_from_string("is_at\\(\"([a-zA-Z0-9_]+)\", \"([^\"]+)\"\\)").search_all(src):
		var it: Dictionary = s.items.get(m.get_string(1), {})
		if not it.get("pos", []).any(func(p: String) -> bool: return p.strip_edges() == m.get_string(2)): bad.append(m.get_string(0))
	run(s, 0.2)
	for id: String in s.items:
		var cap := id.substr(2)
		if id.begins_with("C_") and not src.contains('c["%s' % cap) and not src.contains('c["' + cap.replace("_1", "_%s").replace("_2", "_%s")): bad.append(id)
	ok(bad.is_empty(), "the systems and the cockpit name the same controls and capsules: %s" % [bad])
	var drives := []
	for id: String in s.items:
		var d: String = s.items[id].get("drive", "") if s.items[id].get("drive") else ""
		if s.items[id]["kind"] in ["needle", "drum", "flag", "digit"] and not s.val.has(d): drives.append(id)
	ok(drives.is_empty(), "every needle has a reading: %s" % [drives])

	print("cold start by the checklist")
	s = fresh()
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s)" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0]])
	run(s, 20.0)
	ok(s.running and s.share[0] == 1.0 and s.share[1] == 1.0 and float(s.air["rpm"]) > 0.98, "both engines pull, rotor %d %%" % roundi(s.air["rpm"] * 100.0))
	ok(s.gen[0] and s.gen[1] and s.app == 0.0 and s.servo[0] and s.servo[1], "generators and pressure carry on without the APP")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	ok(on.is_empty() and s.lit["MC"] == 0.0, "no cautions: %s" % [on])
	ok(s.stab_ok and s.boost == 1.0 and s._tacan() and s.nav_up(), "steadied, TACAN and Doppler work")
	ok(not s.says.any(func(w: String) -> bool: return w.contains("HOT")), "nothing went wrong on the way: %s" % [s.says])
	print("shutting it down")
	s.quick_stop(); run(s, 3.0)
	ok(not s.eng[0].lit and not s.eng[1].lit and not s.running, "both levers at SHUT OFF")

	print("what goes wrong when a step is missed")
	s = fresh(); s.press("st1"); run(s, 0.3)
	ok(not s.eng[0].starter and said(s, "no electrical power"), "no battery, no starter")
	s = fresh(); s.put("batt", "ON"); run(s, 0.1); s.press("st1"); run(s, 0.3)
	ok(not s.eng[0].starter and said(s, "hydraulic"), "no APP, no pressure")
	s = fresh(); s.put("batt", "ON"); s.put("app", 2); run(s, 2.0); s.put("app", 0); run(s, 1.0); s.put("app", 2); run(s, 1.0)
	ok(s.app < 5.0 and said(s, "used up"), "the start pressure is good for one try")
	run(s, 20.0); ok(s.app_lit, "and comes back")
	s = set_up()
	ok(s.app > 99.0 and s.ac and s.servo[0] and s.servo[1] and s.lit["C_APP_ON"] == 1.0, "APP on: current and pressure with a still rotor")
	s.put("ign", "OFF"); s.press("st1"); run(s, 1.0)
	ok(not s.eng[0].starter and said(s, "IGNITION"), "no ignition, no start")
	s.put("ign", "NORM"); s.put("pump1", "OFF"); s.press("st1"); run(s, 7.0); s.put("scl1", 1); run(s, 3.0)
	ok(not s.eng[0].lit and said(s, "BOOST PUMP"), "no pump, no fuel")
	s.put("pump1", "ON"); run(s, 25.0)
	ok(s.eng[0].driving() and not s.eng[0].starter and not s.eng[0].cooked, "with it the engine lights, and the starter lets go")
	s.put("fsel1", 0); run(s, 1.0); ok(not s.eng[0].lit, "selector OFF: out")
	s = set_up(); s.put("pump1", "OFF"); s.put("fsel1", 2); s.press("st1"); run(s, 7.0); s.put("scl1", 1); run(s, 3.0)
	ok(s.eng[0].lit, "crossfeed: tank 2 feeds engine 1")
	s = set_up(); s.press("st1"); run(s, 1.2); s.put("scl1", 1); run(s, 3.0)
	ok(said(s, "HOT START"), "lit without air: hot start")
	s = set_up(); s.put("rbrake", "ON"); s.press("st1"); run(s, 7.0); s.put("scl1", 1); run(s, 25.0)
	ok(s.eng[0].driving() and not s.running, "the brake holds the rotor against an engine at idle")
	s.put("rbrake", "OFF"); run(s, 40.0); s.put("rbrake", "ON"); run(s, 0.2)
	ok(s.running and not s.braked and said(s, "turns too fast"), "it cannot catch a turning rotor")
	s = fresh(); s.put("ext", "ON"); run(s, 0.5); ok(s.ac and s.dc, "a ground cart at the base gives current")

	print("navigation and radios")
	s = fresh(); s.air["on_ground"] = false; s.air["at_base"] = false; s.air["rpm"] = 1.0; s.air["pos"] = Vector3(3000, 100, 0); s.air["vel"] = Vector3(0, 0, -50)
	s.quick_start(1.0); run(s, 4.0)
	ok(s.running and s.ac, "quick start: all there at once")
	ok(absf(wrapf(float(s.val["p_brg1"]) - 270.0, -180, 180)) < 2.0 and s.val["tcn_km"] == 30.0, "needle 1 and TACAN: the base is 3.0 km west")
	ok(s.val["dop_brg"] == 270.0 and s.val["dop_km"] == 30.0 and s.val["dop_kt"] == 97.0 and s.val["dop_trk"] == 0.0, "the Doppler agrees, 97 knots north")
	s.put("dop_dest", 2); ok(s.goal() == Vector3(MapLayout.LANDING_ZONES[1]["center"].x, 0, MapLayout.LANDING_ZONES[1]["center"].y), "its knob picks a landing zone")
	s.put("dop_mode", 0); run(s, 0.2); ok(s.val["dop_km"] == -1.0, "off: dark")
	s.put("tcn_1", 5); run(s, 0.2); ok(not s._tacan() and s.val["tcn_km"] == -1.0, "another channel: nothing there")
	s.put("p_n1sel", 1); run(s, 0.2); ok(s._adf(), "the radio beacon at 602 kHz takes over"); s.put("adf_10", 5); ok(not s._adf(), "and goes when tuned away")
	s.put("vhf_mhz", 4); s.put("vhf_dec", 3); run(s, 0.1); ok(s.val["vhf_khz"] == 120075, "VHF 120.075")

	print("in flight")
	s = fresh(); s.air["on_ground"] = false; s.air["at_base"] = false; s.air["rpm"] = 1.0; s.quick_start(1.0); s.air["ias"] = 120.0; run(s, 6.0)
	s.put("afcs1", 0); run(s, 0.1); ok(s.stab_ok and s.lit["C_AFCS_1"] == 1.0, "one AFCS is enough")
	s.put("afcs2", 0); run(s, 0.1); ok(not s.stab_ok, "none: bare stick"); s.put("afcs1", 1); s.put("afcs2", 1)
	s.put("scl1", 2); s.put("scl2", 2); run(s, 0.2); ok(absf(s.governor - 0.95) < 0.001, "MIN GOV: 95 %"); s.put("scl1", 3); s.put("scl2", 3)
	s.put("beep1", 0); run(s, 1.5); s.put("beep1", 1); run(s, 0.1); ok(s.governor > 1.015, "speed trim: rotor at %.1f %%" % (s.governor * 100.0))
	s.put("ldg_sw", "ON"); run(s, 0.2); ok(s.landing_light, "landing light from the collective")
	s.press("af_hov"); ok(s.asks.has("hover"), "HOVER asks for AUTO HOVER"); s.asks.clear()
	s.press("hook_rel"); ok(s.asks.is_empty() and said(s, "MASTER"), "the hook's release is safe"); s.put("hook_m", "ARM"); s.press("hook_rel")
	ok(s.asks.is_empty() and said(s, "nothing hangs"), "and says when nothing hangs")
	s.air["hook_kg"] = 7000.0; run(s, 3.0); s.press("hook_rel"); ok(s.asks == ["release"] and s.lit["HOOK_LOAD"] == 1.0 and absf(float(s.val["hook"]) - 15.4) < 0.2, "7 tonnes: the gauge shows %.1f, released" % s.val["hook"]); s.asks.clear()
	s.put("hook_emer", 1); run(s, 0.1); ok(s.asks == ["release", "release"], "the emergency lever does not wait for a second press"); s.asks.clear()
	s.put("ramp", 0); run(s, 1.0); ok(s.asks == ["door_rear"], "RAMP asks once"); s.air["ramp"] = true; run(s, 0.2); ok(s.lit["C_RAMP_OPEN"] == 1.0 and s.asks.size() == 1, "and it opens")
	s.air["ramp"] = false; run(s, 0.2); ok(s.is_at("ramp", "CLOSED") and s.asks.size() == 1, "the switch follows when someone else shuts it"); s.asks.clear()
	s.air["fire"] = [true, false]; run(s, 0.1); ok(s.lit["T1"] == 1.0 and s.lit["T2"] == 0.0 and s.lit["p_FIRE"] == 1.0, "handle 1 lights")
	s.put("fire_ext", 0); run(s, 0.1); s.put("fire_ext", 1); run(s, 0.1); ok(not s.asks.has("bottle") and said(s, "handle first"), "the bottle waits for the handle")
	s.put("fire_t1", 1); run(s, 0.2); s.put("fire_ext", 2); run(s, 0.1); ok(s.asks.has("bottle") and not s.eng[0].lit, "fuel cut, bottle fired")
	run(s, 2.0); ok(s.running and s.share[0] == 0.0 and s.share[1] == 1.0, "engine 2 flies on")
	s.air["hyd"] = [false, true, true]; run(s, 0.2); ok(s.boost < 1.0 and s.lit["C_1ST_STG_SERVO"] == 1.0, "one servo stage lost: heavier")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("ch53", load(PitModel.model_path("ch53")), load("res://models/pits/ch53.png"))
	pit.pose_controls({}, 0.0)
	pit.pose_readings({"collective": 0.0})
	var lever := pit.item("collective")
	var box := pit.item("ldg_sw")
	var a := pit.grab_point(box)
	pit.pose_readings({"collective": 1.0})
	var b := pit.grab_point(box)
	var pivot: Vector3 = lever["p"]
	ok(b.y - a.y > 0.10 and absf(a.distance_to(pivot) - b.distance_to(pivot)) < 0.001, "the switches ride up with the collective by %.0f mm" % ((b.y - a.y) * 1000.0))
	print("%d failed" % fails)
	quit(1 if fails else 0)
