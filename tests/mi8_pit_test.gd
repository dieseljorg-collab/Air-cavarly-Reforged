extends SceneTree
## The Mi-8's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/mi8_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: Mi8Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		var rpm: float = s.air["rpm"]          # a rotor that follows the engine, like the flight model's
		if s.running and rpm <= s.governor + 0.01: rpm = minf(s.governor, rpm + 1.0 / 300.0)
		else: rpm = maxf(0.0, rpm - 1.0 / 480.0)
		s.air["rpm"] = rpm


func fresh() -> Mi8Systems:
	var s := Mi8Systems.new()
	s.setup(PitModel.table("mi8"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: Mi8Systems, until := 99) -> int:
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
func set_up() -> Mi8Systems:
	var s := fresh()
	var upto := 0
	for st: Array in s.steps():
		if st[1] == "eng_start": break
		upto += 1
	by_list(s, upto)
	return s


func said(s: Mi8Systems, words: String) -> bool:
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
	for k: String in Mi8Systems.FLYING:
		if not s.items.has(k): bad.append(k)
		elif Mi8Systems.FLYING[k] is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == Mi8Systems.FLYING[k]): bad.append(k)
	ok(bad.is_empty(), "%d steps, unknown controls or settings: %s" % [s.steps().size(), bad])
	var src := FileAccess.get_file_as_string("res://scripts/pits/mi8_systems.gd")
	for m in RegEx.create_from_string("(?<![a-z_])(?:at|on|held|knob|put|_fed|_gyro_fed)\\(\"([a-zA-Z0-9_]+)\"[,)]").search_all(src):
		if not s.items.has(m.get_string(1)): bad.append(m.get_string(1))
	for m in RegEx.create_from_string("is_at\\(\"([a-zA-Z0-9_]+)\", \"([^\"]+)\"\\)").search_all(src):
		var it: Dictionary = s.items.get(m.get_string(1), {})
		if not it.get("pos", []).any(func(p: String) -> bool: return p.strip_edges() == m.get_string(2)): bad.append(m.get_string(0))
	for m in RegEx.create_from_string("\"([A-Z][A-Z0-9_]+)\": ").search_all(src):
		if not s.lit.has(m.get_string(1)): bad.append(m.get_string(1))
	ok(bad.is_empty(), "the systems only name controls, settings and lamps the cockpit has: %s" % [bad])
	for id: String in s.lit:
		if not src.contains("\"%s\":" % id) and not RegEx.create_from_string("^(B1_|B2_|W_B|I_S|R._OFF|L_[A-Z]+[12]$)").search(id): bad.append(id)
	ok(bad.is_empty(), "every lamp has a meaning: %s" % [bad])
	run(s, 0.2)
	for id: String in s.items:
		var d: String = s.items[id].get("drive", "") if s.items[id].get("drive") else ""
		if s.items[id]["kind"] in ["needle", "drum", "flag"] and not s.val.has(d): bad.append(id)
	ok(bad.is_empty(), "every needle has a reading: %s" % [bad])

	print("cold start by the checklist")
	s = fresh()
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s)" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0]])
	print("       took %d s; said: %s" % [roundi(s.t), s.says])
	run(s, 20.0)
	ok(s.running and s.share[0] == 1.0 and s.share[1] == 1.0 and float(s.val["nr"]) > 93.0, "both engines pull, rotor %d %%" % roundi(s.val["nr"]))
	ok(s.gen[0] and s.gen[1] and s.apu == 0.0 and s.rect[2] and s.main_hyd, "generators, rectifiers and hydraulics carry on without the APU")
	var on := []
	for k: String in s.lit:
		if k.begins_with("L_") and s.lit[k] > 0.0 and k != "L_DISS": on.append(k)
	ok(on.is_empty(), "no warnings: %s" % [on])
	ok(s.stab_ok and s.boost == 1.0 and s.ap_yaw and s.no_guns == "" and s.no_rockets == "", "autopilot steadies, weapons are live")
	print("shutting it down")
	s.quick_stop(); run(s, 3.0)
	ok(not s.eng[0].lit and not s.eng[1].lit and not s.running, "both stop-cocks shut")
	run(s, 60.0)
	ok(s.dc and not s.gen[0] and not s.main_hyd, "slow rotor: the batteries are alone")

	print("what goes wrong when a step is missed")
	s = fresh(); s.press("apu_start"); run(s, 0.3)
	ok(s.apu == 0.0 and said(s, "no power"), "no battery, no APU")
	s = fresh(); s.put("batt1", "ON"); run(s, 0.1); s.press("apu_start"); run(s, 0.3)
	ok(s.apu == 0.0 and said(s, "breaker"), "breakers down, no APU")
	s.put("cb1", "UP"); run(s, 0.1); ok(s.on("cb_apu") and s.on("cb_turn"), "the bar pushes its whole row up")
	s.put("cb1", "DOWN"); run(s, 0.1); ok(not s.on("cb_apu"), "and pulls it down")
	s = fresh(); s.put("batt1", "ON"); s.put("cb1", "UP"); run(s, 0.1); s.press("eng_start"); run(s, 0.3)
	ok(s.prog[0] == 0.0 and said(s, "no air"), "no APU, no starter")
	s = set_up(); ok(s.apu > 99.0, "APU on")
	s.put("rbrake", "ON"); s.press("eng_start"); ok(s.prog[0] == 0.0 and said(s, "ROTOR BRAKE"), "not against the rotor brake"); s.put("rbrake", "OFF")
	s.put("gen_apu", "ON"); s.press("eng_start"); ok(s.prog[0] == 0.0 and said(s, "GENERATOR"), "not while the APU feeds its generator"); s.put("gen_apu", "OFF")
	s.press("eng_start"); run(s, 12.0)
	ok(not s.eng[0].lit and said(s, "STOP-COCK"), "stop-cock shut: it turns, no fire")
	s.press("eng_abort"); run(s, 0.1); ok(s.prog[0] == 0.0, "the start can be stopped")
	s = set_up(); s.put("cut1", "OPEN"); s.press("eng_start"); run(s, 5.0)
	ok(said(s, "HOT START"), "stop-cock open too early: hot start")
	s = set_up(); s.press("eng_start"); run(s, 6.0); s.put("cut1", "OPEN"); run(s, 1.0); s.press("eng_start")
	ok(said(s, "one start at a time"), "one engine after the other")
	run(s, 30.0); ok(s.eng[0].driving() and s.prog[0] == 0.0, "the starter lets go by itself, idle at %d %%" % roundi(s.eng[0].ng))

	print("in flight")
	s = fresh(); s.air["on_ground"] = false; s.air["at_base"] = false; s.air["rpm"] = 1.0; s.air["pos"] = Vector3(3000, 100, 0); s.air["gun"] = 500; s.air["rockets"] = 40
	s.air["vel"] = Vector3(0, 0, -40); s.air["agl"] = 300.0
	s.quick_start(1.0); run(s, 6.0)
	ok(s.running and s.stab_ok and s.dc, "quick start: all there at once")
	ok(absf(wrapf(float(s.val["adf"]) - 270.0, -180, 180)) < 2.0, "the radio compass points to the base")
	s.put("ark9_d", "9"); run(s, 0.2); ok(not s.adf(), "another frequency: nothing there"); s.put("ark9_d", "6")
	ok(absf(float(s.val["gs_kmh"]) - 144.0) < 1.0 and absf(float(s.val["ralt"]) - 91.4) < 1.0, "Doppler 144 km/h, radar altimeter 91 m")
	s.press("dr_on"); run(s, 25.0); ok(absf(s.way - 1.0) < 0.05 and absf(s.side) < 0.01, "the computer counts 1 km in 25 s")
	s.press("ap_rp"); run(s, 0.1); ok(not s.stab_ok and s.lit["AP_RP"] == 0.0, "autopilot off: bare stick")
	s.press("ap_rp"); run(s, 0.1); ok(s.stab_ok, "and on again")
	s.press("ap_alt"); ok(s.asks.has("hover"), "HEIGHT asks for the hover hold"); s.asks.clear()
	s.put("n2_trim", 0); run(s, 2.0); s.put("n2_trim", 1); ok(s.governor > 1.01, "rotor trimmed to %.1f %%" % (s.governor * 95.0))
	s.put("rkt_n", "16"); run(s, 0.1); ok(s.salvo == 4, "bigger salvo")
	s.put("arm", "OFF"); run(s, 0.1); ok(s.no_guns != "" and s.no_rockets != "" and s.lit["W_MASTER"] == 0.0, "master switch off: safe"); s.put("arm", "ON")
	s.put("cb7", "DOWN"); run(s, 0.1); ok(s.no_rockets != "" and s.no_guns == "", "rocket breaker down"); s.put("cb7", "UP")
	s.press("flare"); ok(s.asks.has("flare"), "flares"); s.asks.clear()
	s.set_landing(true); run(s, 0.1); ok(s.landing_light, "landing light"); s.set_landing(false); run(s, 0.1); ok(not s.landing_light, "and off")
	s.air["fire"] = [true, false]; run(s, 0.1); ok(s.lit["F_ENG1"] > 0.0 and s.lit["F_ENG2"] == 0.0 and said(s, "LEFT ENGINE"), "fire lamp and the voice name the engine")
	s.press("fb2_1"); ok(s.asks.has("bottle"), "bottle"); s.asks.clear()
	s.put("fire_t1", "SHUT"); run(s, 0.3); ok(not s.eng[0].lit and s.lit["V_1"] > 0.0, "shut-off valve stops the engine")
	run(s, 2.0); ok(s.running and s.share[0] == 0.0 and s.share[1] == 1.0, "the right one flies on")
	s.air["hyd"] = [false, true, true]; run(s, 0.2); ok(s.boost == 1.0 and s.lit["H_STBY"] > 0.0 and not s.stab_ok, "standby hydraulics, no autopilot")
	s.air["hyd"] = [false, true, false]; run(s, 0.2); ok(s.boost < 1.0, "both lost: heavy")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("mi8", load(PitModel.model_path("mi8")), load("res://models/pits/mi8.png"))
	pit.pose_controls({}, 0.0)
	pit.pose_readings({"collective": 0.0})
	var lever := pit.item("collective")
	var box := pit.item("n2_trim")
	var a := pit.grab_point(box)
	pit.pose_readings({"collective": 1.0})
	var b := pit.grab_point(box)
	var pivot: Vector3 = lever["p"]
	ok(b.y - a.y > 0.05 and absf(a.distance_to(pivot) - b.distance_to(pivot)) < 0.001, "the switches ride up with the collective by %.0f mm" % ((b.y - a.y) * 1000.0))
	print("%d failed" % fails)
	quit(1 if fails else 0)
