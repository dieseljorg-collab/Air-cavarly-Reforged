extends SceneTree
## The Black Hawk's full cockpit without the cockpit: its systems alone, then on a helicopter.
## godot --headless --path . --script res://tests/uh60_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: Uh60Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		# a rotor that follows the engines, like the flight model's
		var pull := s.share[0] + s.share[1]
		var rpm: float = s.air["rpm"]
		if pull > 0.0 and rpm <= s.governor + 0.01: rpm = minf(s.governor, rpm + 1.0 / 270.0)
		else: rpm = maxf(0.0, rpm - 1.0 / 480.0)
		s.air["rpm"] = rpm


func fresh() -> Uh60Systems:
	var s := Uh60Systems.new()
	s.setup(PitModel.table("uh60"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: Uh60Systems, until := 99) -> int:
	var c := PitChecklist.new(s)
	var waited := 0.0
	while not c.over() and c.at < until and waited < 90.0:
		var st: Array = c.list[c.at]
		var it: Dictionary = s.items[st[1]]
		if waited == 0.0:
			s.sw[st[1]] = float(st[2])
			c.used(st[1])
			if it["kind"] in ["button", "spot"]: s.press(st[1])
		run(s, 0.2)
		waited += 0.2
		if waited > 0.7 and (it.get("spring") != null or it["kind"] in ["button", "spot"] and not it.get("latch", false)):
			s.sw[st[1]] = 1.0 if it.get("spring") != null else 0.0
		if c.update():
			waited = 0.0
			if it.get("spring") != null: s.sw[st[1]] = 1.0
			elif it["kind"] in ["button", "spot"] and not it.get("latch", false): s.sw[st[1]] = 0.0
	return c.at


func _go() -> void:
	print("cold and dark")
	var s := fresh()
	run(s, 1.0)
	ok(not s.dc and not s.ac and not s.running, "nothing has power")
	ok(s.lit["C_1_GEN"] == 0.0 and s.val["displays"] == 0.0 and s.val["fuel_total"] == -1.0, "lamps and displays are dark")
	print("every step names a control that is there")
	var bad := []
	for st: Array in s.steps():
		if not s.items.has(st[1]): bad.append(st[1])
	ok(bad.is_empty(), "%d steps, unknown: %s" % [s.steps().size(), bad])
	bad.clear()
	for k: String in Uh60Systems.FLYING:
		if not s.items.has(k): bad.append(k)
		elif Uh60Systems.FLYING[k] is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == Uh60Systems.FLYING[k]): bad.append(k)
	ok(bad.is_empty(), "quick start settings all exist: %s" % [bad])
	bad.clear()
	for it: Dictionary in s.items.values():
		if it["kind"] in PitModel.READINGS and it["kind"] not in ["adi_ball", "hsi_card"] and not s.val.has(it.get("drive", it["id"])): bad.append(it.get("drive", it["id"]))
		if it["kind"] == "lamp" and not s.lit.has(it["id"]): bad.append(it["id"])
		if it.has("lamp") and not s.lit.has(it["lamp"]): bad.append(it["lamp"])
	ok(bad.is_empty(), "every instrument and lamp is driven: %s" % [bad])
	print("cold start by the checklist")
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s)" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0]])
	ok(s.eng[0].driving() and s.eng[1].driving() and s.air["rpm"] > 0.97, "both engines drive the rotor at %d %%" % roundi(s.air["rpm"] * 100.0))
	ok(s.gen[0] and s.gen[1] and s.ac and s.apu < 99.0, "main generators carry the load, the APU is off")
	ok(s.stab_ok and s.boost == 1.0, "stability system on")
	run(s, 20.0)
	var on := []
	for k: String in s.lit:
		if k.begins_with("C_") and s.lit[k] > 0.0: on.append(k)
	ok(on.is_empty(), "caution panel dark: %s" % [on])
	ok(s.lit["p_MC"] == 0.0 and s.lit["p_LOW_RPM"] == 0.0 and s.lit["p_ENG1_OUT"] == 0.0, "no master warnings")
	ok(s.eng[0].tgt > 450.0 and s.eng[0].tgt < 850.0, "TGT %d" % roundi(s.eng[0].tgt))
	print("what goes wrong when a step is missed")
	s = fresh()
	s.put("batt", 1); s.press("starter1"); run(s, 3.0)
	ok(s.eng[0].ng < 1.0 and not s.says.is_empty(), "no air, no start: " + str(s.says))
	s = fresh()
	s.put("batt", 1); s.put("apu_contr", 1); run(s, 15.0)
	ok(s.apu < 50.0 and s.apu_fail and s.lit["C_APU_FAIL"] > 0.0, "APU without its boost pump fails")
	s.put("apu_contr", 0); s.put("fuel_pump", "APU BOOST"); run(s, 6.0); s.put("apu_contr", 1); run(s, 20.0)
	ok(s.apu > 99.0, "and starts the second time")
	s.put("air_src", "APU"); s.put("fsel1", "DIR"); s.press("starter1"); run(s, 1.0); s.put("pcl1", "IDLE"); run(s, 12.0)
	ok(not s.eng[0].lit, "no ignition key, no light-off")
	s.put("ign_key", 1); run(s, 25.0)
	ok(s.eng[0].driving() and not s.eng[0].starter, "it lights with the key ON")
	ok(absf(s.air["rpm"] - 0.62) < 0.02, "one lever at IDLE holds the rotor at %d %%" % roundi(s.air["rpm"] * 100.0))
	print("in flight")
	s = fresh(); s.air["on_ground"] = false; s.air["at_base"] = false; s.air["rpm"] = 1.0
	s.quick_start(1.0); run(s, 5.0)
	ok(s.running and s.share[0] == 1.0 and s.share[1] == 1.0 and s.ac, "quick start runs at once")
	s.air["fire"] = [true, false]; run(s, 0.2)
	ok(s.lit["T1"] == 1.0 and s.lit["p_FIRE"] == 1.0 and s.lit["T2"] == 0.0, "fire lights the right handle")
	s.put("fire_ext", "MAIN"); run(s, 0.2); ok(s.asks.is_empty(), "no bottle without the handle")
	s.put("fire_ext", "OFF"); run(s, 0.1); s.put("fire_t1", 1); s.put("fire_ext", "MAIN"); run(s, 0.2)
	ok("bottle" in s.asks and s.share[0] == 0.0 and s.share[1] == 1.0, "handle out: engine 1 stops, the bottle goes")
	run(s, 8.0)
	ok(s.lit["p_ENG1_OUT"] == 1.0 and s.lit["p_MC"] == 1.0 and s.lit["C_1_ENGINE_OIL_PRESS"] == 1.0, "ENG OUT, oil pressure, master caution")
	s.put("sas1", 0); s.put("sas2", 0); s.put("fps", 0); run(s, 0.1)
	ok(not s.stab_ok and s.lit["C_SAS_OFF"] == 1.0, "SAS and FPS off: no stability")
	for k: String in ["wpt", "5", "2", "0", "4", "9", "0", "ent"]: s.press("fk_" + k)
	ok(s.dest is Vector3 and absf(s.goal().x - 2050.0) < 1.0 and absf(s.goal().z - 950.0) < 1.0, "grid 520490 is 2 km east, 1 km south: %s" % s.goal())
	ok(Uh60Systems.to_grid(s.goal()) == "520490", "and reads back")
	s.put("batt", 0); s.put("gen1", "OFF"); s.put("gen2", "OFF"); run(s, 0.2)
	ok(not s.dc and s.val["displays"] == 0.0 and s.running, "no electricity: dark displays, engine 2 runs on")

	print("on the helicopter")
	var fm := HeliFlightModel.new()
	fm.reset(Vector3.ZERO)
	fm.engine_on = true
	fm.governor = 0.62
	for k in 1200: fm.step(1.0 / 60.0)
	ok(absf(fm.rpm - 0.62) < 0.02, "levers at idle: rotor %d %%" % roundi(fm.rpm * 100.0))
	fm.governor = 1.0
	for k in 600: fm.step(1.0 / 60.0)
	ok(fm.rpm > 0.99, "levers at FLY: rotor %d %%" % roundi(fm.rpm * 100.0))
	fm.governor = 0.62
	fm.step(1.0 / 60.0)
	for k in 60: fm.step(1.0 / 60.0)
	ok(fm.rpm > 0.9, "pulled back it coasts down, not at once (%d %%)" % roundi(fm.rpm * 100.0))
	print("%d failed" % fails)
	quit(1 if fails else 0)
