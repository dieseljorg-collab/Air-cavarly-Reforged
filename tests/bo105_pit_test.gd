extends SceneTree
## The Bo 105's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/bo105_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: Bo105Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		var rpm: float = s.air["rpm"]          # a rotor that follows the engines, like the flight model's
		if s.running and rpm <= s.governor + 0.01: rpm = minf(s.governor, rpm + 1.0 / 210.0)
		else: rpm = maxf(0.0, rpm - 1.0 / 480.0)
		s.air["rpm"] = rpm


func fresh() -> Bo105Systems:
	var s := Bo105Systems.new()
	s.setup(PitModel.table("bo105"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: Bo105Systems, until := 99) -> int:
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
		if waited > 0.7 and it["kind"] == "button": s.sw[st[1]] = 0.0
		if c.update():
			waited = 0.0
			if it["kind"] == "button": s.sw[st[1]] = 0.0
	return c.at


## All set for the starter.
func set_up() -> Bo105Systems:
	var s := fresh()
	var n := 0
	for st: Array in s.steps():
		if st[1] == "starter": break
		n += 1
	by_list(s, n)
	return s


func said(s: Bo105Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func _go() -> void:
	print("cold and dark")
	var s := fresh()
	run(s, 1.0)
	ok(not s.dc and not s.ac and not s.running, "nothing has power")
	ok(s.lit["C_GEN_1"] == 0.0 and s.lit["RPM_LO"] == 0.0 and s.val["volt"] < 0.1, "lamps are dark, the voltmeter shows 0")
	var bad := []
	for st: Array in s.steps():
		if not s.items.has(st[1]): bad.append(st[1])
	ok(bad.is_empty(), "%d steps, unknown: %s" % [s.steps().size(), bad])
	bad.clear()
	for k: String in Bo105Systems.FLYING:
		var to: Variant = Bo105Systems.FLYING[k]
		if not s.items.has(k): bad.append(k)
		elif to is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == to): bad.append(k)
	ok(bad.is_empty(), "quick start settings all exist: %s" % [bad])
	bad.clear()
	for it: Dictionary in s.items.values():
		if it["kind"] in PitModel.READINGS and it["kind"] not in ["adi_ball", "hsi_card", "compass"] and not s.val.has(it.get("drive", it["id"])): bad.append(it.get("drive", it["id"]))
		if it["kind"] == "lamp" and not s.lit.has(it["id"]): bad.append(it["id"])
	for k: String in ["pitch", "roll", "s_pitch", "s_roll", "mag_hdg", "collective", "hsi_card"]:
		if not s.val.has(k): bad.append(k)
	s.put("batt", "ON"); s.put("t_ind", 1.0); run(s, 0.1)
	for it: Dictionary in s.items.values():
		if it["kind"] == "lamp" and not String(it["id"]).begins_with("DOP_") and s.lit[it["id"]] <= 0.0: bad.append("dark: " + it["id"])
	ok(bad.is_empty(), "every instrument and lamp is driven, TEST lights them all: %s" % [bad])
	var src: String = FileAccess.get_file_as_string("res://scripts/pits/bo105_systems.gd")
	for m in RegEx.create_from_string("cb\\(\"(cb_[a-z0-9_]+)\"\\)").search_all(src):
		if not s.items.has(m.get_string(1)): bad.append(m.get_string(1))
	ok(bad.is_empty(), "every breaker the systems ask for is there: %s" % [bad])

	print("cold start by the checklist")
	s = fresh()
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s)" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0]])
	run(s, 20.0)
	ok(absf(float(s.val["nr"]) - 100.0) < 1.0 and absf(float(s.val["np1"]) - 100.0) < 1.5 and absf(float(s.val["np2"]) - 100.0) < 1.5, "rotor %.0f, turbines %.0f and %.0f %%" % [s.val["nr"], s.val["np1"], s.val["np2"]])
	ok(s.gen[0] and s.gen[1] and s.ac and s.hyd[0] and s.hyd[1] and s.stab_ok, "both generators, inverters, hydraulics and SAS work")
	var on := []
	for k: String in s.lit:
		if k.begins_with("C_") and s.lit[k] > 0.0 and k not in ["C_VHF_FM_1", "C_PITOT_HTR"]: on.append(k)
	ok(on.is_empty(), "caution panel dark: %s" % [on])
	ok(s.lit["RPM_LO"] == 0.0 and s.lit["ARMED"] == 1.0 and s.no_missiles == "", "no warnings, HOT armed")
	ok(s.val["tot1"] > 4.0 and s.val["tot1"] < 7.4 and s.val["oilp1"] > 6.0 and s.val["oilp1"] < 9.0, "TOT %.1f, oil %.1f bar" % [s.val["tot1"], s.val["oilp1"]])
	ok(absf(float(s.val["volt"]) - 28.0) < 0.5 and s.share[0] == 1.0 and s.share[1] == 1.0, "28 volts, both engines pull")
	print("shutting it down")
	s.put("thr1", "OFF"); run(s, 0.1)
	ok(s.at("thr1") == 1 and said(s, "IDLE STOP"), "the idle stop holds the throttle")
	s.press("idle_rel"); s.put("thr1", "OFF"); s.put("thr2", "OFF"); run(s, 3.0)
	ok(not s.eng[0].lit and not s.eng[1].lit and not s.running, "with IDLE STOP pressed both roll off")
	s.put("rbrake", "ON"); run(s, 0.1)
	ok(s.at("rbrake") == 0 and said(s, "ROTOR BRAKE"), "no brake on a fast rotor")

	print("what goes wrong when a step is missed")
	s = set_up(); s.put("thr1", "IDLE"); s.put("starter", 0); run(s, 14.0)
	ok(said(s, "HOT START") and s.val["tot1"] > 8.2, "throttle open too early: hot start, TOT %.1f" % s.val["tot1"])
	s = set_up(); s.put("pump1", "OFF"); s.put("starter", 0); run(s, 5.0); s.put("thr1", "IDLE"); run(s, 12.0)
	ok(not s.eng[0].lit and said(s, "PUMP 1"), "no pump, no fire")
	s = set_up(); s.put("gen1", "ON"); s.put("starter", 0); run(s, 3.0)
	ok(s.eng[0].ng < 1.0 and said(s, "does not crank"), "a generator does not crank")
	s = set_up(); s.put("rbrake", "ON"); s.put("starter", 0); run(s, 3.0)
	ok(s.eng[0].ng < 1.0 and said(s, "ROTOR BRAKE"), "no start against the rotor brake")
	s = set_up(); s.put("starter", 0); run(s, 5.0); s.put("thr1", "IDLE"); run(s, 3.0); s.put("starter", 1); run(s, 30.0)
	ok(not s.eng[0].lit and not s.running and said(s, "too early"), "starter let go early: it dies")
	s = set_up(); s.put("starter", 0); run(s, 4.0)
	ok(s.val["volt"] < 20.0, "the starter drags the battery down to %.0f volts" % s.val["volt"])

	print("in flight")
	s = fresh(); s.air["on_ground"] = false; s.air["at_base"] = false; s.air["rpm"] = 1.0; s.air["collective"] = 0.5
	s.quick_start(1.0); run(s, 5.0)
	ok(s.running and s.share[0] == 1.0 and s.share[1] == 1.0 and s.ac, "quick start runs at once")
	var both: float = s.val["tq1"]
	s.air["engine_ok"] = [false, true]; run(s, 6.0)
	ok(s.running and s.share[0] == 0.0 and s.share[1] == 1.0 and s.val["tq2"] > both + 8.0 and said(s, "ENGINE 1 OUT") and s.lit["C_ENG_1_OUT"] > 0.0, "one engine out: the other pulls %.0f instead of %.0f %%" % [s.val["tq2"], both])
	ok(s.dc and s.ac and s.lit["C_GEN_1"] > 0.0, "one generator carries on")
	s.put("bus", "OFF"); run(s, 3.0); ok(not s.bus and not s.doppler() and s.lit["C_DOPPLER"] > 0.0, "BUS TIE off: the Doppler set drops")
	s.put("bus", "NORM"); run(s, 4.0); ok(s.doppler(), "and comes back")
	s.air["engine_ok"] = [true, true]; s.quick_start(1.0); run(s, 3.0)
	s.put("fire_t2", "SHUT"); run(s, 3.0); ok(not s.eng[1].lit and s.lit["C_FUEL_V_2"] > 0.0, "the red lever stops engine 2")
	s.put("fire_t2", "OPEN"); s.quick_start(1.0); run(s, 3.0)
	s.put("n2_trim", "-"); run(s, 3.0); s.put("n2_trim", 1); run(s, 12.0)
	ok(absf(float(s.val["nr"]) - 95.5) < 1.0, "N2 TRIM beeps it down to %.1f" % s.val["nr"])
	s.put("n2_trim", "+"); run(s, 4.0); s.put("n2_trim", 1)
	s.put("hyd1", "OFF"); run(s, 0.1); ok(s.boost == 1.0 and s.lit["C_HYD_1"] > 0.0, "one hydraulic system is enough")
	s.air["hyd"] = [true, false, true]; run(s, 0.1); ok(s.boost < 0.7, "with both gone the stick is heavy")
	s.air["hyd"] = [true, true, true]; s.put("hyd1", "ON")
	s.put("sas_p", "OFF"); s.put("sas_r", "OFF"); run(s, 0.1); ok(not s.stab_ok and s.lit["C_SAS"] > 0.0, "SAS off: nothing steadies it")
	s.put("sas_p", "ON"); s.put("sas_r", "ON")
	s.put("arm", "OFF"); run(s, 0.1); ok(s.no_missiles.contains("WEAPON"), s.no_missiles)
	s.put("arm", "ON"); s.put("cb_hot", 0.0); run(s, 0.1); ok(s.no_missiles.contains("breaker"), s.no_missiles)
	s.put("cb_hot", 1.0)
	s.air["fire"] = [false, true]; run(s, 0.1); ok(s.lit["FIRE2"] == 1.0 and s.lit["FIRE1"] == 0.0, "FIRE 2 light")
	s.air["fire"] = [false, false]
	var calm: float = s.val["mm"]
	s.air["bank"] = 0.0; run(s, 0.5)
	for k in 30:
		s.air["bank"] = k * 4.5; s.step(1.0 / 30.0)
	ok(calm < 40.0 and s.val["mm"] > 65.0 and s.lit["MM_LIMIT"] == 0.0 or s.lit["MM_LIMIT"] == 1.0, "a hard roll bends the mast: %.0f to %.0f %%" % [calm, s.val["mm"]])
	s.air["bank"] = 0.0

	print("the Doppler set")
	s.air["pos"] = Vector3(0, 0, 5000); s.air["base"] = Vector3.ZERO; s.air["hdg"] = 90.0; s.air["vel"] = Vector3(20, 0, 0); run(s, 3.0)
	ok(absf(wrapf(s.val["brg1"] - 270.0, -180, 180)) < 2.0 and s.val["dop_l"] == 5000.0 and s.val["dop_r"] == 0.0, "base: %d m, course %d" % [s.val["dop_l"], s.val["dop_r"]])
	ok(s.val["dop_v"] < -0.9, "steer left")
	for k in ["kybd", "5", "5", "0", "4", "5", "0"]: s.press("k_" + k)
	run(s, 0.1); ok(s.val["dop_l"] == 550.0 and s.val["dop_r"] == 450.0 and s.lit["DOP_KBD"] == 1.0, "typed grid 550 450")
	s.press("k_ent"); s.put("dop_disp", "DIST"); run(s, 3.0)
	ok(absf(float(s.val["dop_l"]) - 5050.0) < 20.0 and absf(float(s.val["dop_r"]) - 90.0) < 2.0 and absf(float(s.val["dop_v"])) < 0.1, "the grid lies %d m away on course %d" % [s.val["dop_l"], s.val["dop_r"]])
	s.put("dop_disp", "GS"); s.put("dop_ind", "HOV"); run(s, 2.0)
	ok(s.val["dop_l"] == 72.0 and s.val["dop_r"] == 90.0 and s.val["dop_h"] > 0.9 and absf(float(s.val["dop_v"])) < 0.1, "72 km/h forward")
	s.press("k_base"); ok(s.goal() == Vector3.ZERO, "BASE steers home")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("bo105", load(PitModel.model_path("bo105")), load("res://models/pits/bo105.png"))
	pit.pose_controls({}, 0.0)
	pit.pose_readings({"collective": 0.0})
	var box := pit.item("ldg_sw")
	var a := pit.grab_point(box)
	pit.pose_readings({"collective": 1.0})
	var b := pit.grab_point(box)
	ok(b.y - a.y > 0.10, "the switches ride up with the collective by %.0f mm" % ((b.y - a.y) * 1000.0))
	print("%d failed" % fails)
	quit(1 if fails else 0)
