extends SceneTree
## The Venom's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/uh1y_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: Uh1ySystems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		var rpm: float = s.air["rpm"]          # a rotor that follows the engine, like the flight model's
		if s.running and rpm <= s.governor + 0.01: rpm = minf(s.governor, rpm + 1.0 / 270.0)
		else: rpm = maxf(0.0, rpm - 1.0 / 480.0)
		s.air["rpm"] = rpm


func fresh() -> Uh1ySystems:
	var s := Uh1ySystems.new()
	s.setup(PitModel.table("uh1y"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: Uh1ySystems, until := 99) -> int:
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
func set_up() -> Uh1ySystems:
	var s := fresh()
	var upto := 0
	for st: Array in s.steps():
		if st[1] == "eng_start": break
		upto += 1
	by_list(s, upto)
	return s


func said(s: Uh1ySystems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func _go() -> void:
	print("cold and dark")
	var s := fresh()
	run(s, 1.0)
	ok(not s.dc and not s.displays() and not s.running, "nothing has power")
	ok(s.lit.values().all(func(x: float) -> bool: return x == 0.0), "every lamp is dark")
	var bad := []
	for st: Array in s.steps():
		if not s.items.has(st[1]): bad.append(st[1])
	for k: String in Uh1ySystems.FLYING:
		if not s.items.has(k): bad.append(k)
		elif Uh1ySystems.FLYING[k] is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == Uh1ySystems.FLYING[k]): bad.append(k)
	ok(bad.is_empty(), "%d steps, unknown controls or settings: %s" % [s.steps().size(), bad])
	var src := FileAccess.get_file_as_string("res://scripts/pits/uh1y_systems.gd")
	for m in RegEx.create_from_string("(?:at|on|held|knob|is_at|cb|_lamp)\\(\"([a-zA-Z0-9_]+)\"[,)]").search_all(src):
		var k := m.get_string(1)
		if not s.items.has(k) and not s.lit.has(k): bad.append(k)
	ok(bad.is_empty(), "the systems only name controls the cockpit has: %s" % [bad])

	print("cold start by the checklist")
	s = fresh()
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s)" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0]])
	run(s, 20.0)
	ok(s.running and s.share[0] == 1.0 and s.share[1] == 1.0 and float(s.air["rpm"]) > 0.98, "both engines pull, rotor %d %%" % roundi(s.air["rpm"] * 100.0))
	ok(s.gen[0] and s.gen[1] and s.apu == 0.0 and s.displays(), "both generators work, the APU is off, the displays stay on")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	ok(on.is_empty() and s.lit["MC"] == 0.0, "no cautions: %s" % [on])
	ok(s.no_guns == "" and s.no_rockets == "" and s.flares_auto and s.stab_ok, "weapons free, flares by themselves, steadied")
	print("shutting it down")
	s.put("thr1", "OFF"); run(s, 0.1)
	ok(s.at("thr1") == 1 and said(s, "IDLE STOP"), "the idle stop holds the throttle")
	s.press("idle_rel"); s.put("thr1", "OFF"); s.put("thr2", "OFF"); run(s, 3.0)
	ok(not s.eng[0].lit and not s.eng[1].lit, "with IDLE STOP pressed both roll off")
	s.put("rbrake", "ON"); run(s, 0.2)
	ok(s.at("rbrake") == 0 and said(s, "below 40"), "the brake refuses a fast rotor")

	print("what goes wrong when a step is missed")
	s = fresh(); s.put("eng_start", 0); run(s, 0.2); s.put("eng_start", 1)
	ok(not s.eng[0].starter and said(s, "no electrical power"), "no battery, no starter")
	s = fresh(); s.put("batt", "ON"); s.put("eng_start", 0); run(s, 0.2); s.put("eng_start", 1)
	ok(not s.eng[0].starter and said(s, "APU"), "no APU, no air")
	s = set_up(); s.put("fuel1", "OFF"); s.put("eng_start", 0); run(s, 0.2); s.put("eng_start", 1); run(s, 4.0); s.put("thr1", "IDLE"); run(s, 20.0)
	ok(not s.eng[0].lit and said(s, "FUEL 1"), "no fuel valve, no fire")
	s = set_up(); s.put("thr1", "IDLE"); s.put("eng_start", 0); run(s, 0.2); s.put("eng_start", 1); run(s, 6.0)
	ok(said(s, "HOT START"), "throttle opened too early: hot start")
	s = set_up(); s.put("batt", "OFF"); run(s, 1.0)
	ok(s.dc and s.displays(), "the APU's generator carries on without the battery")
	s = set_up(); s.put("eng_start", 0); run(s, 0.2); s.put("eng_start", 1); run(s, 3.0); s.put("thr1", "IDLE"); run(s, 30.0)
	ok(s.eng[0].driving() and not s.running, "engine 1 idles while the brake holds the rotor")

	print("displays and keyboards")
	s = fresh(); s.air["on_ground"] = false; s.air["at_base"] = false; s.air["rpm"] = 1.0
	s.quick_start(1.0); run(s, 2.0)
	ok(s.running and s.displays(), "quick start: all there at once")
	s.press("m1_ew"); ok(s.page["m1"] == "ew", "a page key")
	s.press("m1_b2"); ok(s.page["m1"] == "map" and s.page["m2"] == "ew", "swapped with its neighbour")
	s.press("m3_r0"); ok(s.km["m3"] == 10.0, "the map shows more")
	for k: String in "123456": s.press("k_" + k)
	ok(s.typed == "123456", "typed %s" % s.typed)
	s.press("k_ent"); ok(s.dest is Vector3 and Uh60Systems.to_grid(s.dest) == "123456", "steers to the grid")
	for k: String in "falc": s.press("j_" + k)
	s.press("j_ent"); ok(s.dest_name == "LZ FALCON", "and to a name: %s" % s.dest_name)
	s.press("k_next"); ok(s.dest_name != "LZ FALCON" and s.dest is Vector3, "the next one: %s" % s.dest_name)
	for k: String in "qqq": s.press("k_" + k)
	s.press("k_ent"); ok(s.bad_entry > 0.0 and said(s, "NOT FOUND"), "nonsense is refused")
	s.press("k_base"); ok(s.dest == null, "home again")
	print("in flight")
	s.put("arm", "SAFE"); run(s, 0.1); ok(s.no_guns != "" and s.lit["ARMED"] == 0.0, s.no_guns)
	s.put("salvo", 2); run(s, 0.1); ok(s.salvo == 4, "four pairs for a press")
	s.put("scas_p", 0); s.put("scas_r", 0); run(s, 0.1); ok(not s.stab_ok and s.lit["SCAS"] == 1.0 and s.lit["MC"] == 1.0, "SCAS off: bare stick, the lights say so")
	s.put("gen1", "OFF"); s.put("gen2", "OFF"); run(s, 0.2); ok(s.dc and not s.displays(), "without generators only the small displays live")
	s.quick_start(1.0); run(s, 1.0)
	s.air["fire"] = [true, false]; run(s, 0.1); ok(s.lit["T1"] == 1.0 and s.lit["T2"] == 0.0, "ENG 1 FIRE lights")
	s.press("bot_main"); ok(not s.asks.has("bottle"), "the bottle waits for the FIRE button")
	s.put("fire_t1", 1); run(s, 0.2); s.press("bot_main"); ok(s.asks.has("bottle") and not s.eng[0].lit, "fuel cut, bottle fired")
	run(s, 2.0); ok(s.running and s.share[0] == 0.0 and s.share[1] == 1.0, "engine 2 flies on")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("uh1y", load(PitModel.model_path("uh1y")), load("res://models/pits/uh1y.png"))
	pit.pose_controls({}, 0.0)
	pit.pose_readings({"collective": 0.0})
	var lever := pit.item("collective")
	var box := pit.item("srch_sw")
	var a := pit.grab_point(box)
	pit.pose_readings({"collective": 1.0})
	var b := pit.grab_point(box)
	var pivot: Vector3 = lever["p"]
	ok(b.y - a.y > 0.12 and absf(a.distance_to(pivot) - b.distance_to(pivot)) < 0.001, "the switches ride up with the collective by %.0f mm" % ((b.y - a.y) * 1000.0))
	pit.pose_controls({"srch_sw": 0.0}, 0.0)
	ok(pit.grab_point(box).distance_to(b) < 0.02, "and stay on it when they are used")
	print("%d failed" % fails)
	quit(1 if fails else 0)
