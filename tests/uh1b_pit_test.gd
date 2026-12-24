extends SceneTree
## The Huey's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/uh1b_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: Uh1bSystems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		var rpm: float = s.air["rpm"]          # a rotor that follows the engine, like the flight model's
		if s.running and rpm <= s.governor + 0.01: rpm = minf(s.governor, rpm + 1.0 / 270.0)
		else: rpm = maxf(0.0, rpm - 1.0 / 480.0)
		s.air["rpm"] = rpm


func fresh() -> Uh1bSystems:
	var s := Uh1bSystems.new()
	s.setup(PitModel.table("uh1b"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: Uh1bSystems, until := 99) -> int:
	var c := PitChecklist.new(s)
	var waited := 0.0
	while not c.over() and c.at < until and waited < 90.0:
		var st: Array = c.list[c.at]
		var it: Dictionary = s.items[st[1]]
		if waited == 0.0:
			s.sw[st[1]] = float(st[2])
			c.used(st[1])
		run(s, 0.2)
		waited += 0.2
		if waited > 0.7 and PitTouch._springy(it, int(st[2])): s.sw[st[1]] = 1.0
		if c.update():
			waited = 0.0
			if PitTouch._springy(it, int(st[2])): s.sw[st[1]] = 1.0
	return c.at


## All set for the starter, trigger not pulled yet.
func set_up() -> Uh1bSystems:
	var s := fresh()
	var trigger := 0
	for st: Array in s.steps():
		if st[1] == "starter": break
		trigger += 1
	by_list(s, trigger)
	return s


func said(s: Uh1bSystems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func _go() -> void:
	print("cold and dark")
	var s := fresh()
	run(s, 1.0)
	ok(not s.dc and not s.ac and not s.running, "nothing has power")
	ok(s.lit["C_DC_GENERATOR"] == 0.0 and s.lit["RPM"] == 0.0 and s.val["volt_dc"] < 0.1, "lamps are dark, the voltmeter shows 0")
	var bad := []
	for st: Array in s.steps():
		if not s.items.has(st[1]): bad.append(st[1])
	ok(bad.is_empty(), "%d steps, unknown: %s" % [s.steps().size(), bad])
	bad.clear()
	for k: String in Uh1bSystems.FLYING:
		if not s.items.has(k): bad.append(k)
		elif Uh1bSystems.FLYING[k] is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == Uh1bSystems.FLYING[k]): bad.append(k)
	ok(bad.is_empty(), "quick start settings all exist: %s" % [bad])
	bad.clear()
	for it: Dictionary in s.items.values():
		if it["kind"] in PitModel.READINGS and it["kind"] not in ["adi_ball", "hsi_card", "compass"] and not s.val.has(it.get("drive", it["id"])): bad.append(it.get("drive", it["id"]))
		if it["kind"] == "lamp" and not s.lit.has(it["id"]): bad.append(it["id"])
	for k: String in ["pitch", "roll", "c_pitch", "c_roll", "obs", "mag_hdg", "collective"]:
		if not s.val.has(k): bad.append(k)
	ok(bad.is_empty(), "every instrument and lamp is driven: %s" % [bad])

	print("cold start by the checklist")
	s = fresh()
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s)" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0]])
	run(s, 20.0)
	ok(absf(float(s.val["n2"]) - 66.0) < 0.7 and absf(float(s.val["nr"]) - 324.0) < 3.0, "engine %.1f, rotor %d: the needles lie together" % [s.val["n2"], s.val["nr"]])
	ok(s.main_gen and s.stby_gen and s.ac and not s.eng.starter, "both generators and the inverter work, the starter is let go")
	var on := []
	for k: String in s.lit:
		if k.begins_with("C_") and s.lit[k] > 0.0: on.append(k)
	ok(on.is_empty(), "caution panel dark: %s" % [on])
	ok(s.lit["MC"] == 0.0 and s.lit["RPM"] == 0.0 and s.lit["ARMED"] == 1.0, "no warnings, weapons armed")
	ok(s.no_guns == "" and s.no_rockets == "", "guns and rockets are free")
	ok(s.val["egt"] > 3.0 and s.val["egt"] < 6.1 and s.val["eng_psi"] > 60.0, "EGT %.1f, oil %d psi" % [s.val["egt"], s.val["eng_psi"]])
	print("shutting it down")
	s.put("throttle", "START"); run(s, 0.1)
	ok(s.at("throttle") == 2 and said(s, "IDLE REL"), "the idle stop holds the throttle")
	s.press("idle_rel"); s.put("throttle", "OFF"); run(s, 3.0)
	ok(not s.eng.lit, "with IDLE REL pressed it rolls off")

	print("what goes wrong when a step is missed")
	s = set_up(); s.put("start_fuel", "OFF"); s.put("starter", "START"); run(s, 12.0)
	ok(not s.eng.lit and said(s, "START FUEL"), "no start fuel, no fire")
	s = set_up(); s.put("ign_key", "OFF"); s.put("starter", "START"); run(s, 12.0)
	ok(not s.eng.lit and said(s, "KEY") or said(s, "key"), "no key, no spark")
	s = set_up(); s.put("st_gen", "STBY GEN"); s.put("starter", "START"); run(s, 3.0)
	ok(s.eng.ng < 1.0 and said(s, "STBY GEN"), "a generator does not crank")
	s = set_up(); s.put("throttle", "FULL"); s.put("starter", "START"); run(s, 14.0)
	ok(s.val["egt"] > 7.0 and said(s, "HOT START"), "throttle wide open: hot start, EGT %.1f" % s.val["egt"])
	s = set_up(); s.put("starter", "START"); run(s, 5.0); s.put("starter", "OFF"); run(s, 30.0)
	ok(not s.eng.lit and not s.running, "trigger let go early: it dies")
	s = set_up(); s.put("starter", "START"); run(s, 9.0)
	ok(s.val["volt_dc"] < 20.0, "the starter drags the battery down to %.0f volts" % s.val["volt_dc"])

	print("in flight")
	s = fresh(); s.air["on_ground"] = false; s.air["at_base"] = false; s.air["rpm"] = 1.0
	s.quick_start(1.0); run(s, 5.0)
	ok(s.running and s.share[0] == 1.0 and s.ac, "quick start runs at once")
	s.put("gov_rpm", "DECR"); run(s, 3.0); s.put("gov_rpm", 1); run(s, 8.0)
	ok(absf(float(s.val["n2"]) - 62.4) < 0.6, "GOV RPM beeps it down to %.1f" % s.val["n2"])
	s.put("gov_rpm", "INCR"); run(s, 4.0); s.put("gov_rpm", 1)
	s.put("gov", "EMER"); s.air["collective"] = 0.9; run(s, 8.0)
	ok(s.governor < 0.96 and s.lit["C_GOV_EMER"] > 0.0, "GOV EMER: pitch drags the rotor to %d %%" % roundi(s.governor * 100.0))
	s.put("gov", "AUTO"); s.air["collective"] = 0.4
	s.put("hyd", "OFF"); run(s, 0.1)
	ok(s.boost < 0.7 and s.lit["C_HYD_PRESSURE"] > 0.0 and s.lit["MC"] == 1.0, "HYD CONT off: heavy controls, the lights say so")
	s.put("hyd", "ON"); s.put("main_gen", "OFF"); run(s, 1.0)
	ok(s.dc and s.ac and not s.ness and s.lit["C_DC_GENERATOR"] > 0.0, "standby generator carries on, the non-essential bus drops")
	s.put("ness", "MANUAL"); run(s, 0.1); ok(s.ness, "MANUAL brings it back")
	s.put("arm", "SAFE"); run(s, 0.1); ok(s.no_guns != "" and s.lit["SAFE"] == 1.0, "SAFE: " + s.no_guns)
	s.put("arm", "ARMED"); s.put("rkt_pair", 3); run(s, 0.1); ok(s.salvo == 3 and s.no_rockets == "", "three pairs for a press")
	s.air["base"] = Vector3(0, 0, -5000); s.air["hdg"] = 90.0; run(s, 3.0)
	ok(absf(wrapf(s.val["brg1"] - 270.0, -180, 180)) < 2.0 and absf(wrapf(s.val["brg2"] - 270.0, -180, 180)) < 2.0, "both needles point to the base")
	s.put("obs_set", 355.0 / 360.0); run(s, 3.0)
	ok(s.val["cdi_to"] == 1.0 and absf(s.val["cdi"] - 0.5) < 0.05, "course 355: the line is to the right")
	s.put("nav_mhz", 0); run(s, 1.0); ok(s.val["cdi_off"] == 1.0, "a wrong frequency: flag")
	s.air["fire"] = [true, false]; run(s, 0.1); ok(s.lit["FIRE"] == 1.0, "FIRE light")
	s.air["engine_ok"] = [false, true]; run(s, 6.0)
	ok(not s.running and s.lit["RPM"] == 1.0 and said(s, "ENGINE OUT"), "engine out: RPM light")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("uh1b", load(PitModel.model_path("uh1b")), load("res://models/pits/uh1b.png"))
	pit.pose_controls({}, 0.0)
	pit.pose_readings({"collective": 0.0})
	var lever := pit.item("collective")
	var box := pit.item("ldg_sw")
	var a := pit.grab_point(box)
	pit.pose_readings({"collective": 1.0})
	var b := pit.grab_point(box)
	var pivot: Vector3 = lever["p"]
	ok(b.y - a.y > 0.12 and absf(a.distance_to(pivot) - b.distance_to(pivot)) < 0.001, "the switches ride up with the collective by %.0f mm" % ((b.y - a.y) * 1000.0))
	pit.pose_controls({"ldg_sw": 0.0}, 0.0)
	ok(pit.grab_point(box).distance_to(b) < 0.02, "and stay on it when they are used")
	print("%d failed" % fails)
	quit(1 if fails else 0)
