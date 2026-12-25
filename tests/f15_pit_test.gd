extends SceneTree
## The F-15C's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/f15_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: F15Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		_aircraft(s)


## What FullPit makes of the levers' wishes.
func _aircraft(s: F15Systems) -> void:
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


func fresh() -> F15Systems:
	var s := F15Systems.new()
	s.setup(PitModel.table("f15"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: F15Systems, until := 99) -> int:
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


func said(s: F15Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func airborne() -> F15Systems:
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
	for k: String in F15Systems.FLYING:
		var x: Variant = F15Systems.FLYING[k]
		if not s.items.has(k): bad.append(k)
		elif x is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == x): bad.append(k + "=" + x)
	var src := FileAccess.get_file_as_string("res://scripts/pits/f15_systems.gd")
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
	ok(s.running and s.share == [1.0, 1.0] and s.engines.all(func(e: PitTurbofan) -> bool: return absf(e.rpm - 67.0) < 1.0), "both engines idle at %d %%" % roundi(s.engines[0].rpm))
	ok(s.at("jfs") == 0 and not s.jfs_on and s.jfs_oil == 2 and s.main_gen == [true, true] and not s.emer and s.hyd == [true, true, true], "the starter shut down, generators and pumps work")
	ok(s.engines.all(func(e: PitTurbofan) -> bool: return e.ftit < 680.0), "no engine got too hot")
	ok(s.aligned and s.radar_on() and s.rwr_on and s.hud_light() > 0.5 and s.mpcd_on(), "platform, radar, warner, head-up display and displays work")
	ok(s.stab_ok and s.radar_jam == "auto" and s.canopy_locked() and not s.brakes_set(), "CAS steadies it, jammer ready, canopy locked, brake off")
	ok(s.no_guns == "GEAR IS DOWN", "the weapons wait for the gear to come up")
	ok(s.air["flap_to"] == 1.0, "flaps for take-off")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	ok(on.is_empty(), "no cautions: %s" % [on])
	for k: String in s.lit:
		if (k.begins_with("C_") or k.begins_with("BIT_") or k.begins_with("FIRE_") or k == "CANOPY_UNLOCKED") and s.lit[k] > 0.0: on.append(k)
	ok(on.is_empty(), "nor any lamp that says something is wrong: %s" % [on])
	ok(s.says.is_empty(), "nothing went wrong on the way: %s" % [s.says])
	print("shutting it down")
	s.quick_stop(); run(s, 12.0)
	ok(not s.running and s.sw["thr1"] < 0.0 and s.sw["thr2"] < 0.0 and s.lit["C_L_GEN"] == 0.0 and not s.ac, "throttles OFF: generators gone, the panel dark")

	print("what goes wrong when a step is missed")
	s = fresh(); s.put("jfs", "PULLED"); run(s, 1.0); ok(not s.jfs_on and said(s, "switch") and s.at("jfs") == 0, "the starter's switch is off: its handle does nothing")
	s = starter(); ok(s.jfs_ready() and s.lit["JFS_READY"] > 0.0 and s.at("jfs") == 0 and s.jfs_oil == 1, "READY, one accumulator used")
	ok(not s.ess and s.val["rpm2"] == 0.0 and s.dc, "no main power yet, the gauges are dead")
	s.press("lift2"); run(s, 1.0); ok(s.crank == -1 and said(s, "MASTER"), "ENGINE MASTER off: the fingerlift does nothing"); s.put("mst2", "ON"); s.put("mst1", "ON")
	s.press("lift2"); run(s, 2.0); s.sw["thr2"] = 0.0; run(s, 6.0); ok(s.engines[1].hot and said(s, "HOT START") and s.engines[1].ftit > 680.0, "fuel too early: hot start, %d C" % roundi(s.engines[1].ftit))
	s.sw["thr2"] = -0.2; run(s, 10.0); s.sw["thr2"] = 0.0; run(s, 30.0); ok(s.engines[1].driving() and s.share == [0.0, 0.85], "OFF, let it turn, IDLE again: the right engine runs")
	ok(s.ess and not s.ac and s.val["rpm2"] > 60.0 and not s.radar_on(), "generators off: only the emergency generator wakes the gauges"); s.put("emer_gen", "AUTO")
	s.put("gen2", "ON"); run(s, 0.2); ok(s.ac and s.lit["C_L_GEN"] > 0.0, "R GEN brings the rest, L GEN light on"); ok(s.jfs_on and s.jfs_oil == 2, "the starter runs on for the other engine")
	s.press("lift1"); run(s, 9.0); s.sw["thr1"] = 0.0; run(s, 14.0); ok(s.share == [0.85, 0.85] and not s.jfs_on, "left engine: the starter stops. ENGINE CONTROL off: less power")
	s = fresh(); s.jfs_oil = 0; s.put("jfs_sw", "ON"); s.put("jfs", "PULLED"); run(s, 0.3); ok(not s.jfs_on and said(s, "accumulators"), "empty accumulators: no starter")
	s = fresh(); s.air["canopy_to"] = true; s.air["canopy"] = 1.0; s.cold(); run(s, 0.2); ok(s.at("canopy") == 0, "canopy open: its handle stands at UP")
	s.put("canopy", "LOCKED"); run(s, 0.2); ok(s.at("canopy") == 2 and said(s, "close first"), "LOCKED too early: it closes first"); run(s, 4.0); s.put("canopy", "LOCKED"); run(s, 0.2); ok(s.canopy_locked(), "then it locks")
	s.put("canopy", "UP"); run(s, 4.0); ok(s.air["canopy"] == 1.0 and s.at("canopy") == 0, "UP opens it again")

	print("in flight")
	s = airborne()
	ok(s.running and s.ac and s.radar_on() and s.aligned and s.at("seat_arm") == 1, "quick start: all there at once")
	s.sw["thr1"] = 1.0; run(s, 5.0); ok(s.air["collective"] == 1.0 and s.sw["thr2"] == 1.0 and s.engines[1].nozzle > 70.0 and s.engines[0].flow > 45000.0, "one throttle takes the other along: afterburners, nozzles %d %%" % s.engines[0].nozzle)
	s.put("gear", "UP"); run(s, 4.0); ok(s.air["gear_up"] and s.at("gear") == 0 and s.lit["G_NOSE"] == 0.0 and s.no_guns == "" and s.no_missiles == "", "gear up: the weapons are free")
	s.put("flaps", "UP"); run(s, 0.3); ok(s.air["flap_to"] == 0.0, "flaps up"); s.put("spd_brk", "OUT"); run(s, 1.0); s.air["air_brake"] = 1.0; run(s, 0.1)
	ok(s.air["air_brake_to"] == 1.0 and s.at("spd_brk") == 1 and s.lit["C_SPD_BK_OUT"] > 0.0 and s.lit["MASTER_CAUTION"] == 0.0, "speed brake out, its light without MASTER CAUTION")
	s.air["air_brake_to"] = 0.0; run(s, 0.1); ok(s.at("spd_brk") == 0, "taken in by the MENU: the switch follows")
	s.air["hyd"] = [true, true, false]; run(s, 0.3); s.put("gear", "DN"); run(s, 1.5); ok(s.air["gear_up"] and said(s, "no utility pressure") and s.lit["C_HYDRAULIC"] > 0.0, "utility pressure lost: the gear stays")
	s.put("alt_gear", 1); s.put("gear", "DN"); run(s, 4.0); ok(not s.air["gear_up"] and s.lit["G_LEFT"] > 0.0, "EMERG LG lets it fall"); s.air["hyd"] = [true, true, true]
	s.put("wpn", "SRM"); run(s, 0.1); ok(s.air["weapon"] == "aim9", "the throttle's switch picks the Sidewinders"); s.press("mpcd_6"); run(s, 0.2); ok(s.air["weapon"] == "aim7" and s.at("wpn") == 0, "key 6 the Sparrows, the switch follows")
	s.air["weapon"] = "gun"; run(s, 0.1); ok(s.at("wpn") == 2 and s.asks.is_empty(), "the WEAPON button moves it too")
	s.air["target_spot"] = Vector2(1, 1); s.air["weapon"] = "aim9"; run(s, 0.2); ok(s.lit["LOCK_SHOOT"] > 0.0, "LOCK light"); s.air["target_spot"] = Vector2.INF
	for k in [5, 5]: s.press("mpcd_5")
	ok(s.page == "BIT", "the display's keys turn its pages"); s.put("master_arm", "SAFE"); run(s, 0.1); ok(s.no_guns != "" and s.hud_modes()["arm"] == "SAFE", "MASTER ARM off: nothing fires, SAFE in the glass")
	s.air["fire"] = [true, false]; run(s, 0.1); ok(s.lit["FIRE_1"] > 0.0 and s.lit["FIRE_2"] == 0.0 and s.lit["MASTER_CAUTION"] > 0.0, "left engine burns: its light")
	s.put("fire_sw", "DISCH"); run(s, 0.1); ok(not s.asks.has("bottle") and said(s, "FIRE light"), "the bottle needs the light pressed first"); s.put("fire_sw", "OFF"); run(s, 0.1)
	s.put("fire_e1", 1); run(s, 0.1); s.put("fire_sw", "DISCH"); run(s, 0.1); ok(s.asks.has("bottle") and not s.engines[0].lit and s.share[1] == 1.0, "pressed, DISCHARGE: that engine off, the bottle goes"); s.asks.clear(); s.air["fire"] = [false, false]
	run(s, 12.0); ok(s.ac and s.emer and s.lit["C_L_GEN"] > 0.0 and s.lit["C_EMER_BST_ON"] > 0.0 and s.running, "on one engine: the emergency generator helps")
	s.press("mc"); run(s, 0.1); ok(s.lit["MASTER_CAUTION"] == 0.0, "MASTER CAUTION pressed: out")
	s = airborne(); s.air["pos"] = Vector3(3704, 100, 0); s.put("steer_mode", "TCN"); run(s, 2.0); ok(absf(wrapf(float(s.val["hsi_brg"]) + float(s.val["hsi_card"]) - 270.0, -180, 180)) < 2.0 and s.val["dme"] == 20.0, "HSI: the base, 2.0 miles west")
	s.press("nk_2"); ok(s.stpt == 2 and s.nav_lines()[0].begins_with("DEST 2"), "the keys pick a steerpoint")
	for k in 5: s.put("nav_sel", k); bad.append_array([] if s.nav_lines().size() == 2 else [k])
	ok(bad.is_empty(), "every setting of the data window has its lines")
	s.put("cas_roll", "OFF"); s.put("cas_pitch", "OFF"); run(s, 0.1); ok(not s.stab_ok and s.lit["C_CAS_ROLL"] > 0.0, "CAS off: you fly on the bare stick"); s.put("cas_roll", "RESET"); s.put("cas_pitch", "RESET"); run(s, 0.1); ok(s.stab_ok, "RESET brings it back")
	s.air["radars"] = [{"level": RadarDefence.Level.LOCK, "tag": "8", "pos": Vector3.ZERO}]; run(s, 0.05); ok(s.lit["CM_ICS"] > 0.0, "a radar follows us: the jammer sends"); s.set_radar_jam("off"); run(s, 0.1); ok(s.radar_jam == "off" and s.is_at("ics_op", "STBY"), "switched off in the MENU: its switch follows")
	s.press("disp_fl"); ok(s.asks.has("flare"), "a flare"); s.asks.clear()
	s.put("ins", "OFF"); run(s, 0.2); ok(s.val["att_flag"] == 1.0 and not s.hud_modes()["ladder"] and s.val["sai_flag"] == 0.0, "platform off: flag, no ladder, the standby horizon carries on")
	s.air["engine_ok"] = [false, false]; run(s, 6.0); ok(not s.running and s.emer and s.ess and not s.ac, "both engines out: they still windmill, the emergency generator holds on")
	s.air["engine_ok"] = [true, true]; s.quick_start(0.3); run(s, 5.0); ok(s.running, "and back from the MENU")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("f15", load(PitModel.model_path("f15")), load("res://models/pits/f15.png"))
	pit.pose_controls({"thr1": -0.2, "thr2": -0.2, "gear": 0.0}, 0.0)
	for id: String in ["thr1", "thr2"]:
		var a := pit.grab_point(pit.item(id))
		pit.moved(id)
		pit.pose_controls({id: 1.0}, 9.0)
		var far := a.z - pit.grab_point(pit.item(id)).z
		ok(far > 0.12 and far < 0.2, "%s slides %.3f m forward" % [id, far])
	pit.pose_readings(s.val)
	ok(pit.screens != null, "the displays have their glass")
	print("%d failed" % fails)
	quit(1 if fails else 0)


## The jet fuel starter runs, nothing else.
func starter() -> F15Systems:
	var s := fresh()
	s.put("jfs_sw", "ON"); s.put("jfs", "PULLED")
	run(s, 6.0)
	return s
