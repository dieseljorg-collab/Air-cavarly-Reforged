extends SceneTree
## The Apache's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/ah64_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: Ah64Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		var rpm: float = s.air["rpm"]          # a rotor that follows the engine, like the flight model's
		if s.running and rpm <= s.governor + 0.01: rpm = minf(s.governor, rpm + 1.0 / 300.0)
		else: rpm = maxf(0.0, rpm - 1.0 / 480.0)
		s.air["rpm"] = rpm


func fresh() -> Ah64Systems:
	var s := Ah64Systems.new()
	s.setup(PitModel.table("ah64"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: Ah64Systems, until := 99) -> int:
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
			if it["kind"] == "button": s.sw[st[1]] = 0.0      # the finger lets go
	return c.at


## All set for the first starter.
func set_up() -> Ah64Systems:
	var s := fresh()
	var upto := 0
	for st: Array in s.steps():
		if st[1] == "start1": break
		upto += 1
	by_list(s, upto)
	return s


## Warning and caution lights that are on.
func burning(s: Ah64Systems) -> Array:
	return s.lit.keys().filter(func(k: String) -> bool: return s.lit[k] > 0.0 and (k.begins_with("C_") or k in ["MC", "LOW_RPM", "HIGH_RPM", "ENG1_OUT", "ENG2_OUT", "CHOP", "T1", "T2", "APU_T", "BUCS", "FIRE_APU", "EMER_PWR"]))


func said(s: Ah64Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func _go() -> void:
	print("cold and dark")
	var s := fresh()
	run(s, 1.0)
	ok(not s.dc and not s.ac and not s.running, "nothing has power")
	ok(s.lit.values().all(func(x: float) -> bool: return x == 0.0), "every lamp is dark")
	var bad := []
	for st: Array in s.steps():
		if not s.items.has(st[1]): bad.append(st[1])
	for k: String in Ah64Systems.FLYING:
		if not s.items.has(k): bad.append(k)
		elif Ah64Systems.FLYING[k] is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == Ah64Systems.FLYING[k]): bad.append(k)
	ok(bad.is_empty(), "%d steps, unknown controls or settings: %s" % [s.steps().size(), bad])
	var src := FileAccess.get_file_as_string("res://scripts/pits/ah64_systems.gd") + FileAccess.get_file_as_string("res://scripts/pits/ah64_screens.gd")
	for m in RegEx.create_from_string("(?<![a-z_])(?:at|on|held|knob|_lamp|put)\\(\"([a-zA-Z0-9_]+)\"[,)]").search_all(src):
		var k := m.get_string(1)
		if not s.items.has(k) and not s.lit.has(k): bad.append(k)
	for m in RegEx.create_from_string("is_at\\(\"([a-zA-Z0-9_]+)\", \"([^\"]+)\"\\)").search_all(src):
		var it: Dictionary = s.items.get(m.get_string(1), {})
		if not it.get("pos", []).any(func(p: String) -> bool: return p.strip_edges() == m.get_string(2)): bad.append(m.get_string(0))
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
	run(s, 10.0)
	ok(s.running and s.share[0] == 1.0 and s.share[1] == 1.0 and float(s.air["rpm"]) > 0.98, "both engines pull, rotor %d %%" % roundi(s.air["rpm"] * 100.0))
	ok(s.gen[0] and s.gen[1] and s.apu == 0.0 and s.ac and s.hyd[0] and s.hyd[1], "generators and hydraulics carry on without the APU")
	ok(burning(s).is_empty(), "no warning light is left: %s" % [burning(s)])
	ok(s.stab_ok and s.boost == 1.0 and s.flares_auto and s.nav_lights and s.no_guns == "" and s.no_rockets == "" and s.no_missiles == "", "steadied, flares armed, lights on, weapons ready")
	ok(s.val["hsi_flag"] == 0.0 and s.val["ng1_dig"] > 80.0 and s.val["ralt_dig"] >= 0.0, "compass, engine numbers and radar altimeter live")
	print("shutting it down")
	s.quick_stop(); run(s, 3.0)
	ok(not s.eng[0].lit and not s.eng[1].lit and not s.running, "both power levers at OFF")
	run(s, 60.0)
	ok(s.dc and not s.ac and s.at("ase_pitch") == 1 and s.lit["C_GEN_1"] > 0.0, "slow rotor: the battery is alone, the ASE switches fell to OFF")

	print("what goes wrong when a step is missed")
	s = fresh(); s.put("start1", 0); run(s, 0.3)
	ok(not s.eng[0].starter and said(s, "no electrical power"), "no battery, no starter")
	s = fresh(); s.put("batt", 0); s.put("start1", 0); run(s, 0.3)
	ok(not s.eng[0].starter and said(s, "MASTER IGN"), "no key, no starter")
	s.put("start1", 1); run(s, 0.1); s.put("ign", 1); s.put("start1", 0); run(s, 0.3)
	ok(not s.eng[0].starter and said(s, "no air"), "no APU, no air")
	s = fresh(); s.put("apu_sw", 0); run(s, 0.3); s.put("apu_sw", 1); run(s, 1.0)
	ok(s.apu == 0.0 and said(s, "ELEC PWR to BATT"), "no battery, no APU")
	s = set_up()
	ok(s.apu > 95.0 and s.ac and s.gen[0] and s.hyd[0] and s.lit["C_APU_ON"] > 0.0, "the APU gives electricity and pressure")
	s.put("fsel1", "OFF"); s.put("start1", 0); run(s, 0.1); s.put("start1", 1); run(s, 9.0); s.put("pcl1", "IDLE"); run(s, 6.0)
	ok(not s.eng[0].lit and said(s, "FUEL panel"), "no fuel: it turns and does not light")
	s.put("rbrake", "LOCK"); s.put("fsel1", "ON"); run(s, 30.0)
	ok(s.eng[0].driving() and not s.running and s.braked, "engine 1 idles against the locked rotor")
	s.put("rbrake", "OFF"); run(s, 1.0); ok(s.running, "brake off: the rotor turns")
	s = set_up(); s.put("pcl1", "IDLE"); s.put("start1", 0); run(s, 0.1); s.put("start1", 1); run(s, 6.0)
	ok(said(s, "HOT START"), "lever forward before the air: hot start")
	s = set_up(); s.put("ase_pitch", 0); run(s, 0.1)
	ok(s.at("ase_pitch") == 1 and said(s, "HARS"), "ASE will not hold before the HARS is aligned")

	s = fresh(); s.quick_start(0.0); run(s, 14.0)
	ok(s.ac and s.stab_ok and s.val["hsi_flag"] == 0.0 and s.lit["C_ASE"] == 0.0, "started from the MENU on the ground: compass and ASE come up with the generators")
	print("in flight")
	s = fresh(); s.air["on_ground"] = false; s.air["at_base"] = false; s.air["rpm"] = 1.0; s.air["pos"] = Vector3(3000, 100, 0); s.air["rockets"] = 38; s.air["flares"] = 30
	s.quick_start(1.0); run(s, 4.0)
	ok(s.running and s.ac and s.stab_ok and burning(s).is_empty(), "quick start: all there at once %s" % [burning(s)])
	ok(s.no_guns == "" and s.no_rockets == "" and s.no_missiles == "" and s.lit["ARM"] > 0.0, "armed")
	ok(s.val["zone0"] == 24.0 and s.val["zone1"] == 14.0 and s.salvo == 1, "38 rockets in two zones")
	s.put("rkt_qty", 1); s.put("msl", "OFF"); run(s, 0.1); ok(s.salvo == 2 and s.no_missiles.contains("MSL") and s.no_rockets == "", "QTY 4, missiles off")
	s.put("master_arm", "SAFE"); run(s, 0.1); ok(s.no_guns.contains("SAFE") and s.lit["SAFE"] > 0.0 and s.lit["ARM"] == 0.0, "SAFE holds everything")
	s.put("ase_pitch", "OFF"); s.put("ase_roll", "OFF"); run(s, 0.1); ok(not s.stab_ok and s.lit["C_ASE"] > 0.0 and s._master, "PITCH and ROLL off: bare stick, master caution")
	s.put("ase_pitch", "ON"); run(s, 0.1); ok(s.stab_ok, "and on again")
	s.put("att_hold", "ON"); s.step(0.03); ok(s.asks.has("hover"), "HOVER HOLD asks for the hover"); s.air["hover"] = true; s.asks.clear(); run(s, 0.3); ok(s.asks.is_empty() and s.on("att_hold"), "and stays on while it holds")
	s.air["hover"] = false; run(s, 0.2); ok(s.is_at("att_hold", "OFF") and s.asks.is_empty(), "the switch falls off with it")
	s.put("noe", "ON"); s.air["ias"] = 60.0; run(s, 5.0); ok(absf(s.stab - 25.0) < 0.1, "NOE holds the stabilator down"); s.put("noe", "OFF")
	s.put("stab_man", "NU"); run(s, 1.0); s.put("stab_man", 1); run(s, 1.0); ok(s.stab < 24.0 and s.lit["C_MAN_STAB"] > 0.0, "stabilator by hand"); s.press("stab_reset"); run(s, 0.1); ok(s.stab_auto, "and back")
	s.put("chop", "CHOP"); run(s, 0.2); ok(s.governor < 0.7 and s.lit["CHOP"] > 0.0, "CHOP: both engines to idle"); s.put("chop", "NORM"); run(s, 0.1)
	s.put("pcl1", "LOCKOUT"); run(s, 0.1); ok(s.governor > 1.02 and said(s, "LOCKOUT"), "LOCKOUT: ungoverned"); s.put("pcl1", "FLY")
	s.put("srch", "ON"); run(s, 0.1); ok(s.landing_light, "searchlight")
	s.put("adf_mode", "COMP"); run(s, 3.0); ok(s.heard == "BASE" and absf(wrapf(float(s.val["brg2"]) - float(s.val["brg1"]), -180.0, 180.0)) < 2.0, "ADF at 200: both needles to the base")
	s.put("adf_f1", 1); run(s, 1.0); ok(s.heard != "" and s.heard != "BASE", "210: " + s.heard)
	s.put("vdu", "CPG"); s.put("plrt", 0); run(s, 0.1); s.put("plrt", 1); run(s, 0.1); ok(s.black_hot, "PLRT turns the heat picture round")
	s.air["fire"] = [true, false]; run(s, 0.1); ok(s.lit["T1"] > 0.0 and s.lit["T2"] == 0.0, "engine 1 burns: its handle lights")
	s.put("fire_btl", 0); run(s, 0.1); ok(not s.asks.has("bottle") and said(s, "FIRE handle first"), "the bottle waits for the handle"); s.put("fire_btl", 1); run(s, 0.1)
	s.put("fire_t1", 1); run(s, 0.2); s.put("fire_btl", 0); run(s, 0.1); ok(s.asks.has("bottle") and not s.eng[0].lit and s.lit["BD_PRI"] > 0.0, "fuel cut, bottle fired")
	run(s, 7.0); ok(s.running and s.share[0] == 0.0 and s.share[1] == 1.0 and s.lit["ENG1_OUT"] > 0.0, "engine 2 flies on")
	s.put("cb_vdu", 0); s.put("cb_enginst", 0); run(s, 0.1); ok(s.val["displays"] == 0.0 and s.val["ng2_dig"] == -1.0, "a circuit breaker out: the engine gauges are dark")

	ok((load(FullPit.SCREENS["ah64"]) as GDScript).can_instantiate(), "the display painter loads")
	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("ah64", load(PitModel.model_path("ah64")), load("res://models/pits/ah64.png"))
	pit.pose_controls({}, 0.0)
	pit.pose_readings({"collective": 0.0})
	var lever := pit.item("collective")
	var box := pit.item("srch")
	var a := pit.grab_point(box)
	pit.pose_readings({"collective": 1.0})
	var b := pit.grab_point(box)
	var pivot: Vector3 = lever["p"]
	ok(b.y - a.y > 0.08 and absf(a.distance_to(pivot) - b.distance_to(pivot)) < 0.001, "the switches ride up with the collective by %.0f mm" % ((b.y - a.y) * 1000.0))
	print("%d failed" % fails)
	quit(1 if fails else 0)
