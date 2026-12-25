extends SceneTree
## The C-130H's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/c130_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: C130Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		var rpm: float = s.air["rpm"]          # like the flight model's propellers
		s.air["rpm"] = minf(s.governor, rpm + 1.0 / 420.0) if s.running else maxf(0.0, rpm - 1.0 / 780.0)
		_aircraft(s)


## What FullPit makes of the levers' wishes.
func _aircraft(s: C130Systems) -> void:
	if not follows: return
	for a: String in s.asks.duplicate():
		if a.begins_with("flaps_"): s.air["flap_to"] = int(a.right(1)) * 0.5; s.asks.erase(a)
		elif a == "gear": s.air["gear_up"] = not s.air["gear_up"]; s.asks.erase(a)
		elif a == "door_rear": s.air["ramp"] = not s.air["ramp"]; s.asks.erase(a)

var follows := true


func fresh() -> C130Systems:
	var s := C130Systems.new()
	s.setup(PitModel.table("c130"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: C130Systems, until := 99) -> int:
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
	return c.at


## All set for the first starter.
func set_up() -> C130Systems:
	var s := fresh()
	var upto := 0
	for st: Array in s.steps():
		if String(st[1]).begins_with("cond"): break
		upto += 1
	by_list(s, upto)
	return s


## Press START n and let go.
func start(s: C130Systems, n: int, wait: float) -> void:
	s.put("cond%d" % n, "RUN"); s.put("st%d" % n, "START"); run(s, 0.4); s.put("st%d" % n, "RUN"); run(s, wait)


func said(s: C130Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func airborne() -> C130Systems:
	var s := fresh()
	s.air["on_ground"] = false; s.air["at_base"] = false; s.air["rpm"] = 1.0; s.air["ias"] = 200.0; s.air["collective"] = 0.5
	s.quick_start(1.0); run(s, 4.0)
	return s


func _go() -> void:
	print("cold and dark")
	var s := fresh()
	run(s, 1.0)
	ok(not s.dc and not s.running and s.share.size() == 4, "nothing has power")
	ok(s.lit.values().all(func(x: float) -> bool: return x == 0.0), "every lamp is dark")
	var bad := []
	for st: Array in s.steps():
		if not s.items.has(st[1]): bad.append(st[1])
	var fly := C130Systems.FLYING.duplicate()
	for k: String in C130Systems.EACH:
		for n in 4: fly[k + str(n + 1)] = C130Systems.EACH[k]
	for k: String in fly:
		if not s.items.has(k): bad.append(k)
		elif fly[k] is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == fly[k]): bad.append(k)
	ok(bad.is_empty(), "%d steps, unknown controls or settings: %s" % [s.steps().size(), bad])
	var src := FileAccess.get_file_as_string("res://scripts/pits/c130_systems.gd")
	for m in RegEx.create_from_string("(?<![a-z_])(?:at|on|held|knob|_lamp|put)\\(\"([a-zA-Z0-9_]+)\"[,)]").search_all(src):
		var k := m.get_string(1)
		if not s.items.has(k) and not s.lit.has(k): bad.append(k)
	for m in RegEx.create_from_string("is_at\\(\"([a-zA-Z0-9_]+)\", \"([^\"]+)\"\\)").search_all(src):
		var it: Dictionary = s.items.get(m.get_string(1), {})
		if not it.get("pos", []).any(func(p: String) -> bool: return p.strip_edges() == m.get_string(2)): bad.append(m.get_string(0))
	for id: String in s.items:
		var cap := id.substr(2)
		if id.begins_with("C_") and not src.contains('c["%s"]' % cap) and not src.contains('c["' + RegEx.create_from_string("_[1-4]").sub(cap, "_%s")): bad.append(id)
	ok(bad.is_empty(), "the systems and the cockpit name the same controls and capsules: %s" % [bad])
	var drives := []
	for id: String in s.items:
		var d: String = s.items[id].get("drive", "") if s.items[id].get("drive") else ""
		if s.items[id]["kind"] in ["needle", "drum", "flag", "digit"] and not s.val.has(d): drives.append(id)
	ok(drives.is_empty(), "every needle has a reading: %s" % [drives])

	print("cold start by the checklist")
	s = fresh()
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s), %d s" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0], roundi(s.t)])
	run(s, 12.0)
	ok(s.running and s.share == ([1.0, 1.0, 1.0, 1.0] as Array[float]) and float(s.air["rpm"]) > 0.98, "four engines pull, propellers %d %%" % roundi(s.air["rpm"] * 100.0))
	ok(s.gen == [false, true, true, true, true] and s.apu == 0.0 and s.util and s.booster and s.aux, "generators and pressure carry on without the APU")
	ok(s.air["flap_to"] == 0.5 and is_equal_approx(s.boost, 1.0) and s.stab_ok, "flaps at 50, full boost, autopilot steadies it")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	ok(on.is_empty(), "no cautions: %s" % [on])
	ok(s._tacan() and s.nav_up() and s.radar_on() == false, "TACAN and navigation computer work")
	ok(s.says.is_empty(), "nothing went wrong on the way: %s" % [s.says])
	print("shutting it down")
	s.quick_stop(); run(s, 3.0)
	ok(not s.running and s.at("cond1") == 1, "all condition levers at GROUND STOP")

	print("what goes wrong when a step is missed")
	s = fresh(); start(s, 3, 0.3)
	ok(not s.eng[2].starter and said(s, "no electrical power"), "no battery, no starter")
	s = fresh(); s.put("batt", "ON"); run(s, 0.1); start(s, 3, 0.3)
	ok(not s.eng[2].starter and said(s, "no air"), "no APU, no air")
	s = set_up()
	ok(s.ac and s.air_ok and s.lit["AIR"] == 1.0 and s.lit["C_APU_GEN"] == 1.0, "APU on: current and air")
	s.put("st3", "START"); run(s, 0.3); ok(not s.eng[2].starter and said(s, "CONDITION LEVER 3"), "condition lever first"); s.put("st3", "RUN"); run(s, 0.1)
	s.put("pump3", "OFF"); start(s, 3, 8.0); ok(not s.eng[2].lit and said(s, "BOOST PUMP 3"), "no pump, no fuel")
	s.put("xf3", "OPEN"); s.put("xf2", "OPEN"); run(s, 1.0); ok(s.eng[2].lit and s.lit["C_XFEED_OPEN"] == 1.0, "crossfeed: tank 2 feeds engine 3"); run(s, 16.0)
	ok(s.eng[2].rpm > 99.0 and not s.eng[2].starter, "and it runs up, the starter let go")
	s.put("bleed0", "CLOSE"); start(s, 4, 18.0); ok(s.eng[3].rpm > 99.0, "a running engine's air starts the next one")
	s = set_up(); start(s, 3, 4.6); ok(s.eng[2].lit, "it lights"); s.put("bleed0", "CLOSE"); run(s, 1.0); ok(not s.eng[2].lit and said(s, "carry itself"), "air gone too early: it dies")
	s = set_up(); s.put("low3", 1); start(s, 3, 20.0); ok(absf(s.eng[2].rpm - 72.0) < 0.1 and absf(s.governor - 0.72) < 0.001 and s.running, "low speed ground idle: 72 %")
	s.air["collective"] = 0.6; run(s, 0.2); ok(said(s, "LOW SPEED"), "warns when power comes up"); s.put("low3", 0); run(s, 5.0); ok(s.governor == 1.0 and s.eng[2].rpm > 99.0, "off: 100 %")
	s = set_up(); start(s, 3, 18.0); s.put("flaps", 1); run(s, 1.0)
	ok(s.air["flap_to"] == 0.0 and s.at("flaps") == 0 and said(s, "UTILITY"), "engine 3 alone gives no UTILITY pressure: the flap lever goes back")
	start(s, 2, 18.0); s.put("flaps", 2); run(s, 1.0); ok(s.air["flap_to"] == 1.0 and s.at("flaps") == 2, "with engine 2 the flaps go out")
	s.air["flap_to"] = 0.5; run(s, 0.1); ok(s.at("flaps") == 1, "the lever follows the MENU's button")
	s = fresh(); s.put("ext", "ON"); run(s, 0.5); ok(s.ac and s.dc, "a ground cart at the base gives current")

	print("navigation and radios")
	s = airborne(); s.air["pos"] = Vector3(3000, 100, 0); s.air["vel"] = Vector3(0, 0, -100); run(s, 4.0)
	ok(s.running and s.ac and s.radar_on(), "quick start: all there at once")
	ok(absf(wrapf(float(s.val["p_brg1"]) - 270.0, -180, 180)) < 2.0 and s.val["tcn_km"] == 30.0, "needle 1 and TACAN: the base is 3.0 km west")
	ok(s.val["dop_brg"] == 270.0 and s.val["dop_km"] == 30.0 and s.val["dop_kt"] == 194.0 and s.val["dop_trk"] == 0.0, "the navigation computer agrees, 194 knots north")
	s.put("dop_dest", 2); ok(s.goal() == Vector3(MapLayout.LANDING_ZONES[1]["center"].x, 0, MapLayout.LANDING_ZONES[1]["center"].y), "its knob picks a landing zone")
	s.put("dop_dest", "DZ"); ok(s.goal() == s.air["base"], "DZ without a drop zone: the base"); s.air["dz"] = Vector3(3000, 0, -2000); run(s, 0.2); ok(s.val["dop_brg"] == 0.0 and s.val["dop_km"] == 21.0 or s.val["dop_km"] == 20.0, "DZ: the drop zone, 2 km north")
	s.put("dop_mode", 0); run(s, 0.2); ok(s.val["dop_km"] == -1.0, "off: dark")
	s.put("tcn_1", 5); run(s, 0.2); ok(not s._tacan() and s.val["tcn_km"] == -1.0, "another channel: nothing there")
	s.put("vhf_mhz", 4); s.put("vhf_dec", 3); run(s, 0.1); ok(s.val["vhf_khz"] == 120075, "VHF 120.075")

	print("in flight")
	s = airborne()
	s.put("ap", "OFF"); run(s, 0.1); ok(not s.stab_ok and s.lit["C_AUTOPILOT"] == 1.0, "autopilot off: bare yoke"); s.put("ap", "ON")
	s.put("cond1", "FEATHER"); run(s, 6.0); ok(s.share[0] == 0.0 and s.eng[0].feathered and s.eng[0].rpm < 5.0 and s.running, "engine 1 feathered: it stands still, three fly on")
	s.put("cond1", "AIR START"); run(s, 12.0); s.put("cond1", "RUN"); run(s, 1.0); ok(s.share[0] == 1.0 and not s.eng[0].starter, "the airstream starts it again")
	s.put("cond2", "GRD STOP"); run(s, 2.0); ok(s.eng[1].lit, "GROUND STOP does nothing in the air"); s.put("cond2", "RUN")
	s.put("gear", "UP"); run(s, 0.4); ok(s.air["gear_up"] and s.at("gear") == 0, "gear up"); s.air["gear"] = 0.5; run(s, 0.1); ok(s.lit["GEAR_HANDLE"] == 1.0 and s.lit["G_NOSE"] == 0.0, "its handle is lit while it moves")
	s.put("ramp", 0); run(s, 0.4); ok(s.air["ramp"] and s.lit["C_RAMP_OPEN"] == 1.0, "RAMP opens it"); s.put("sb_aux", "OFF"); run(s, 0.1); s.put("ramp", 1); run(s, 1.0); ok(s.air["ramp"] and s.at("ramp") == 0 and said(s, "AUXILIARY"), "not without its pump")
	s.put("jump", 0); run(s, 0.1); ok(s.asks == ["drop"] and s.lit["JGREEN"] == 1.0, "green light: drop"); s.asks.clear(); s.put("jump", 1); run(s, 0.1); ok(s.asks == ["drop_stop"], "off green: stop"); s.asks.clear()
	s.air["cargo_kg"] = 9000.0; run(s, 3.0); ok(absf(float(s.val["cargo"]) - 19.8) < 0.3 and s.lit["JLOAD"] == 1.0, "9 tonnes in the hold: %.1f" % s.val["cargo"])
	s.put("ldg", "ON"); run(s, 0.1); ok(s.landing_light, "landing lights")
	s.air["fire"] = [false, false, true, false]; run(s, 0.1); ok(s.lit["T3"] == 1.0 and s.lit["T1"] == 0.0 and s.lit["p_FIRE"] == 1.0, "handle 3 lights")
	s.put("fire_ext", 0); run(s, 0.1); s.put("fire_ext", 1); run(s, 0.1); ok(not s.asks.has("bottle") and said(s, "handle first"), "the bottle waits for the handle")
	s.put("fire_t3", 1); run(s, 0.2); s.put("fire_ext", 2); run(s, 0.1); ok(s.asks.has("bottle") and not s.eng[2].lit and s.eng[2].feathered, "fuel cut, feathered, bottle fired")
	s.air["hyd"] = [false, true, true]; run(s, 0.2); ok(is_equal_approx(s.boost, 0.8) and s.lit["C_UTILITY_HYD"] == 1.0, "UTILITY lost: heavier")
	s.quick_stop(); run(s, 6.0); ok(not s.running and s.eng[0].feathered, "all stopped in the air: feathered")
	s.quick_start(0.3); run(s, 3.0); ok(s.running, "and back from the MENU")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("c130", load(PitModel.model_path("c130")), load("res://models/pits/c130.png"))
	pit.pose_controls({"cond1": 0.0, "flaps": 0.0}, 0.0)
	pit.pose_controls({"cond1": 3.0, "flaps": 2.0}, 9.0)
	ok(pit.screens != null, "the radar has its glass")
	print("%d failed" % fails)
	quit(1 if fails else 0)
