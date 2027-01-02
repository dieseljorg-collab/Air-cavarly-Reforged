extends SceneTree
## The RF-4C's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/rf4_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: Rf4Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		_aircraft(s)


## What FullPit makes of the levers' wishes.
func _aircraft(s: Rf4Systems) -> void:
	for a: String in s.asks.duplicate():
		if a.begins_with("flaps_"): s.air["flap_to"] = int(a.right(1)) * 0.5
		elif a == "air_brake": s.air["air_brake_to"] = 0.0 if s.air["air_brake_to"] > 0.5 else 1.0
		elif a == "gear": s.air["gear_up"] = not s.air["gear_up"]
		elif a == "chute_pull": s.air["chute"] = 1
		elif a == "chute_drop": s.air["chute"] = 2
		elif a.begins_with("canopy_"): s.air["canopy_to"] = a == "canopy_open"
		elif a.begins_with("pick_"): s.air["weapon"] = a.trim_prefix("pick_")
		else: continue
		s.asks.erase(a)
	s.air["canopy"] = move_toward(s.air["canopy"], 1.0 if s.air["canopy_to"] else 0.0, 1.0 / 90.0)
	s.air["gear"] = move_toward(s.air["gear"], 0.0 if s.air["gear_up"] else 1.0, 1.0 / 90.0)
	if s.power_lever >= 0.0:
		s.air["collective"] = s.power_lever
		s.power_lever = -1.0


func fresh() -> Rf4Systems:
	var s := Rf4Systems.new()
	s.setup(PitModel.table("rf4"))
	s.air["fuel_kg"] = 5600.0; s.air["canopy_to"] = true; s.air["canopy"] = 1.0
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: Rf4Systems, until := 99) -> int:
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


func said(s: Rf4Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func airborne() -> Rf4Systems:
	var s := fresh()
	s.air["canopy_to"] = false; s.air["canopy"] = 0.0; s.cold()
	s.air["on_ground"] = false; s.air["ias"] = 350.0; s.air["collective"] = 0.6; s.air["alt"] = 5000.0; s.air["agl"] = 4000.0
	s.air["vel"] = Vector3(0, 0, -180)
	s.quick_start(1.0); run(s, 6.0)
	s.air["chute"] = 0; run(s, 0.1); s.put("chute", 1); run(s, 0.1); ok(s.air["chute"] == 1 and s.at("chute") == 1, "drag chute handle back: it is out"); s.put("chute", 0); run(s, 0.1); ok(s.air["chute"] == 2, "put back: let go"); s.put("chute", 1); run(s, 0.1); ok(s.air["chute"] == 2 and s.at("chute") == 0, "used up"); s.air["chute"] = 0; run(s, 0.1); s.air["chute"] = 1; run(s, 0.1); ok(s.at("chute") == 1 and s.air["chute"] == 1, "from the MENU: the handle follows"); s.air["chute"] = 0; run(s, 0.1)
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
	for k: String in Rf4Systems.FLYING:
		var x: Variant = Rf4Systems.FLYING[k]
		if not s.items.has(k): bad.append(k)
		elif x is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == x): bad.append(k + "=" + x)
	var src := FileAccess.get_file_as_string("res://scripts/pits/rf4_systems.gd")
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
	ok(s.at("canopy") == 0, "the canopies stand open")
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s), %d s" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0], roundi(s.t)])
	run(s, 3.0)
	ok(s.running and s.share == [1.0, 1.0] and s.engines.all(func(e: PitTurbofan) -> bool: return absf(e.rpm - 65.0) < 1.5), "both engines idle at %d %%" % roundi(s.engines[0].rpm))
	ok(s.main_gen == [true, true] and s.hyd == [true, true, true], "generators and pumps work")
	ok(s.engines.all(func(e: PitTurbofan) -> bool: return e.ftit < 680.0 and not e.hot), "no engine got too hot")
	ok(s.aligned and s.rwr_on and s.tfr_on() and s.level() and s.spc and s.synced and s.viewfinder() > 0.5, "platform, warner, terrain radar, gyros, compass and viewfinder work")
	ok(s.stab_ok and s.radar_jam == "auto" and s.canopy_locked() and not s.brakes_set(), "STAB AUG steadies it, jammer ready, canopy locked, brake off")
	ok(s.no_missiles == "" and s.cameras_on() == 9, "nine cameras ready")
	ok(s.air["flap_to"] == 0.5, "flaps at 1/2 for take-off")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	ok(on.is_empty(), "no telelights that warn: %s" % [on])
	for k: String in s.lit:
		if (k.begins_with("T_") or k.begins_with("FIRE_") or k.begins_with("OVHT_") or k in ["WHEELS", "LOW_ALT", "INST_PWR", "GEAR_HANDLE", "MASTER_CAUTION"]) and s.lit[k] > 0.0: on.append(k)
	ok(on == ["T_CAMERA_DOOR"], "one lamp says the camera doors are open, nothing else: %s" % [on])
	ok(s.says.is_empty(), "nothing went wrong on the way: %s" % [s.says])
	print("shutting it down")
	s.quick_stop(); run(s, 14.0)
	ok(not s.running and s.sw["thr1"] < 0.0 and s.sw["thr2"] < 0.0 and not s.ac and s.dc and s.lit["T_L_GEN_OUT"] > 0.0, "throttles OFF: generators gone, the battery holds the telelights")

	print("what goes wrong when a step is missed")
	s = fresh(); s.put("start", "R"); run(s, 0.5); ok(s.cart == [0.0, 0.0] and said(s, "MASTER"), "no battery: no cartridge")
	s = fresh(); s.put("mst2", "ON"); run(s, 0.1); s.press("ign2"); ok(said(s, "does not turn") and s.spark[1] == 0.0, "ignition before the engine turns: a word")
	s.put("start", "R"); run(s, 1.0); s.put("start", "OFF"); ok(s.cart[1] > 0.0 and s.cart[0] == 0.0, "the right cartridge burns"); s.sw["thr2"] = 0.0; run(s, 5.0); ok(not s.engines[1].lit and said(s, "No spark"), "fuel without the button: no spark")
	s.sw["thr2"] = -0.2; run(s, 20.0); ok(s.cart[1] == 0.0 and s.engines[1].rpm < 26.0, "the cartridge burns out"); run(s, 20.0); s.put("start", "R"); run(s, 0.2); ok(s.cart[1] > 0.0, "and a new one can be fired")
	s.put("start", "OFF"); run(s, 4.0); s.press("ign2"); s.sw["thr2"] = 0.0; run(s, 25.0); ok(s.engines[1].driving() and s.share == [0.0, 1.0], "button and IDLE: the right engine runs alone")
	ok(not s.ac and s.lit["T_R_GEN_OUT"] > 0.0 and s.val["displays"] == 0.0 and s.val["rpm2"] > 60.0, "no generator yet: only the battery's lamps and the engine's own gauges"); s.put("gen2", "ON"); run(s, 4.0); ok(s.ac and s.lit["T_R_GEN_OUT"] == 0.0 and s.val["utl"] > 2.4 and s.val["pc1"] < 0.2 and s.val["pc2"] > 2.5, "R GEN ON: current everywhere, utility and PC-2 have pressure")
	s.put("ins", "NAV"); run(s, 1.0); ok(said(s, "not aligned") and not s.aligned, "INS straight to NAV: it tells you")
	s.put("canopy", "CLOSED"); run(s, 4.0); ok(s.canopy_locked() and s.lit["T_CANOPY_UNLOCKED"] == 0.0, "the canopy shuts"); s.put("canopy", "OPEN"); run(s, 4.0); ok(s.air["canopy"] == 1.0, "and opens")

	print("in flight")
	s = airborne()
	ok(s.running and s.ac and s.tfr_on() and s.aligned and s.at("seat_arm") == 1 and not s.air["canopy_to"], "quick start: all there at once")
	s.sw["thr1"] = 1.0; run(s, 6.0); ok(s.air["collective"] == 1.0 and s.sw["thr2"] == 1.0 and s.engines[1].nozzle > 60.0, "one throttle takes the other along: afterburner, nozzles %d %%, flow %.1f" % [s.engines[0].nozzle, s.val["ff1"]])
	s.put("gear", "UP"); run(s, 1.0); ok(s.lit["GEAR_HANDLE"] > 0.0 and s.val["g_n"] == 1.0, "wheels on their way: the handle glows, striped flags"); run(s, 3.0); ok(s.air["gear_up"] and s.at("gear") == 0 and s.lit["GEAR_HANDLE"] == 0.0 and s.val["g_n"] == 0.0, "gear up")
	s.put("flaps", "DN"); run(s, 0.3); ok(s.air["flap_to"] == 1.0, "flaps down"); s.put("flaps", "UP"); run(s, 0.3); ok(s.air["flap_to"] == 0.0, "and up"); s.put("spd_brk", "OUT"); run(s, 0.3); ok(s.air["air_brake_to"] == 1.0, "speed brakes out")
	s.air["air_brake_to"] = 0.0; run(s, 0.1); ok(s.is_at("spd_brk", "IN"), "taken in by the MENU: the switch follows")
	s.air["hyd"] = [true, true, false]; run(s, 0.3); s.put("gear", "DN"); run(s, 1.5); ok(s.air["gear_up"] and said(s, "no utility pressure") and s.lit["T_CHECK_HYD_GAGES"] > 0.0 and s._master, "utility pressure lost: MASTER CAUTION, the gear stays")
	s.put("gear_em", 1); s.put("gear", "DN"); run(s, 4.0); ok(not s.air["gear_up"] and s.val["g_l"] == 2.0, "EMER PULL blows it down"); s.air["hyd"] = [true, true, true]
	s = airborne(); s.air["gear_up"] = true; s.air["gear"] = 0.0; s.cold(); s.quick_start(1.0); run(s, 1.0)
	s.put("cam_op", "STBY"); run(s, 0.1); ok(s.no_missiles.contains("OPR"), "RECON SELECTOR at STBY: no pictures"); s.put("cam_op", "OPR"); s.press("cam_9"); run(s, 0.1); ok(s.cameras_on() == 0 and s.no_missiles != "", "ALL pressed: every camera off"); s.sw["cam_2"] = 1.0; run(s, 0.1); ok(s.no_missiles == "" and s.lit["CAM_2"] > 0.0 and s.lit["CAM_1"] == 0.0, "VERT alone is enough")
	s.air["camera_left"] = 58; run(s, 0.1); ok(s.val["film"] == 58.0 and s.val["exp"] == 2.0, "two pictures taken: the counters say so")
	s.air["fire"] = [true, false]; run(s, 0.1); ok(s.lit["FIRE_1"] > 0.0 and s.lit["FIRE_2"] == 0.0, "left engine burns: its lamp"); s.put("mst1", "OFF"); run(s, 12.0); ok(s.share == [0.0, 1.0] and s.ac and s.running, "L MASTER OFF stops it, the right generator carries on"); s.air["fire"] = [false, false]
	s.press("mc"); run(s, 0.1); ok(not s._master and s.lit["MASTER_CAUTION"] == 0.0, "MASTER CAUTION pressed: out")
	s = airborne(); s.air["pos"] = Vector3(3704, 100, 0); s.put("nav_fn", "TAC"); run(s, 2.0); ok(absf(wrapf(float(s.val["hsi_brg"]) + float(s.val["hsi_card"]) - 270.0, -180, 180)) < 2.0 and absf(s.val["dme"] - 20.0) < 1.1, "TACAN: the base, 2 miles west")
	s.air["agl"] = 150.0; run(s, 2.0); ok(s.lit["RALT_LOW"] > 0.0 and absf(s.val["radalt"] - 150.0) < 20.0, "lower than the marker: LOW"); s.hills = 0.6; run(s, 1.5); ok(s.val["gs"] > 0.5, "a hill ahead: the pointer asks for a climb")
	s.air["radars"] = [{"level": RadarDefence.Level.SEARCH, "tag": "23", "pos": Vector3.ZERO}]; run(s, 0.05); ok(s.lit["RW_SRCH"] > 0.0 and s.lit["RW_AI"] == 0.0, "a radar looks at us: SEARCH"); s.set_radar_jam("off"); run(s, 0.1); ok(s.radar_jam == "off", "jammer off by the MENU")
	s.press("disp_fl"); ok(s.asks.has("flare"), "a flare from the console"); s.asks.clear()
	for id: String in ["aug_pitch", "aug_roll", "aug_yaw"]: s.put(id, "OFF")
	run(s, 0.1); ok(not s.stab_ok and s.lit["T_PITCH_AUG_OFF"] > 0.0, "STAB AUG off: you fly on the bare stick")
	s.air["engine_ok"] = [false, false]; s.air["ias"] = 200.0; run(s, 14.0); ok(not s.running and not s.ac and s.dc, "both engines out: only the battery"); s.put("rat", "OUT"); run(s, 0.2); ok(s.ac and s.val["displays"] == 1.0, "the wind turbine gives current again")
	s.air["engine_ok"] = [true, true]; s.quick_start(0.9); run(s, 5.0); ok(s.running, "and back from the MENU")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("rf4", load(PitModel.model_path("rf4")), load("res://models/pits/rf4.png"))
	pit.pose_controls({"thr1": -0.2, "thr2": -0.2, "gear": 0.0}, 0.0)
	for id: String in ["thr1", "thr2"]:
		var a := pit.grab_point(pit.item(id))
		pit.moved(id)
		pit.pose_controls({id: 1.0}, 9.0)
		var far := a.z - pit.grab_point(pit.item(id)).z
		ok(far > 0.12 and far < 0.17, "%s slides %.3f m forward" % [id, far])
	pit.pose_readings(s.val)
	ok(pit.screens != null and pit.item("stick") != null, "the displays have their glass")
	print("%d failed" % fails)
	quit(1 if fails else 0)
