extends SceneTree
## The F-104G's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/f104_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: F104Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		_aircraft(s)


## What FullPit makes of the levers' wishes.
func _aircraft(s: F104Systems) -> void:
	for a: String in s.asks.duplicate():
		if a.begins_with("flaps_"): s.air["flap_to"] = int(a.right(1)) * 0.5
		elif a == "chute_pull": s.air["chute"] = 1
		elif a == "chute_drop": s.air["chute"] = 2
		elif a == "air_brake": s.air["air_brake_to"] = 0.0 if s.air["air_brake_to"] > 0.5 else 1.0
		elif a == "gear": s.air["gear_up"] = not s.air["gear_up"]
		elif a.begins_with("canopy_"): s.air["canopy_to"] = a == "canopy_open"
		elif a.begins_with("pick_"): s.air["weapon"] = a.trim_prefix("pick_")
		else: continue
		s.asks.erase(a)
	s.air["canopy"] = move_toward(s.air["canopy"], 1.0 if s.air["canopy_to"] else 0.0, 1.0 / 90.0)
	s.air["gear"] = move_toward(s.air["gear"], 0.0 if s.air["gear_up"] else 1.0, 1.0 / 90.0)
	s.air["flap"] = move_toward(s.air["flap"], s.air["flap_to"], 1.0 / 60.0)
	if s.power_lever >= 0.0:
		s.air["collective"] = s.power_lever
		s.power_lever = -1.0


func fresh() -> F104Systems:
	var s := F104Systems.new()
	s.setup(PitModel.table("f104"))
	s.air["fuel_kg"] = 3900.0; s.air["canopy_to"] = true; s.air["canopy"] = 1.0
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: F104Systems, until := 99) -> int:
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


func said(s: F104Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func airborne() -> F104Systems:
	var s := fresh()
	s.air["canopy_to"] = false; s.air["canopy"] = 0.0; s.cold()
	s.air["on_ground"] = false; s.air["ias"] = 350.0; s.air["collective"] = 0.6; s.air["alt"] = 5000.0; s.air["agl"] = 4000.0
	s.air["vel"] = Vector3(0, 0, -180)
	s.quick_start(1.0); run(s, 6.0)
	return s


func _go() -> void:
	print("cold and dark")
	var s := fresh()
	run(s, 1.0)
	ok(not s.dc and not s.running and s.share.size() == 1, "nothing has power")
	ok(s.lit.values().all(func(x: float) -> bool: return x == 0.0), "every lamp is dark")
	var bad := []
	for st: Array in s.steps():
		if not s.items.has(st[1]): bad.append(st[1])
	for k: String in F104Systems.FLYING:
		var x: Variant = F104Systems.FLYING[k]
		if not s.items.has(k): bad.append(k)
		elif x is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == x): bad.append(k + "=" + x)
	var src := FileAccess.get_file_as_string("res://scripts/pits/f104_systems.gd")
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
	ok(s.at("canopy") == 0, "the canopy stands open")
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s), %d s" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0], roundi(s.t)])
	run(s, 3.0)
	ok(s.running and s.share == [1.0] and absf(s.engine.rpm - 67.0) < 1.5, "the engine idles at %d %%" % roundi(s.engine.rpm))
	ok(s.val["egt1"] > 3.0 and s.val["egt1"] < 4.3 and s.val["oil1"] > 12.0 and s.val["ff1"] > 0.9 and s.val["ff1"] < 1.4 and s.val["noz1"] > 6.5, "EGT %d C, oil %d psi, fuel %d pounds an hour, nozzle %.1f, as the manual wants" % [roundi(s.val["egt1"] * 100.0), roundi(s.val["oil1"]), roundi(s.val["ff1"] * 1000.0), s.val["noz1"]])
	ok(s.main_gen == [true, true] and not s.ext and s.hyd == [true, true], "generators and pumps work, the cart is gone")
	ok(s.aligned and s.radar_on() and s.level() and s.trimmed, "platform, radar, gyros and trim are ready")
	ok(s.stab_ok and s.canopy_locked() and not s.brakes_set(), "dampers steady it, canopy locked, brake off")
	ok(s.no_guns == "" and s.hud_light() > 0.5, "gun armed, the sight's ring is lit")
	ok(s.air["flap_to"] == 0.5 and s.val["flap_te"] == 1.0, "flaps at TAKE OFF")
	var on := []
	for k: String in s.lit:
		if s.lit[k] > 0.0: on.append(k)
	on.sort()
	ok(on == ["g_l", "g_n", "g_r"], "three green lamps for the wheels, no other lamp: %s" % [on])
	ok(s.says.is_empty(), "nothing went wrong on the way: %s" % [s.says])
	print("shutting it down")
	s.quick_stop(); run(s, 6.0)
	ok(not s.running and s.sw["thr1"] < 0.0 and not s.ac and s.dc and s.lit["W_NO_1_GEN_OUT"] > 0.0, "throttle OFF: generators gone, the battery holds the warning lamps")
	run(s, 40.0); ok(not s.dc, "and then it is dark")

	print("what goes wrong when a step is missed")
	s = fresh(); s.put("start1", "START"); run(s, 0.3); ok(s.crank == 0.0 and said(s, "no current"), "no cart: no start")
	s = fresh(); s.put("ext_pwr", "ON"); run(s, 0.3); ok(s.ac, "the cart gives current"); s.put("start2", "START"); run(s, 0.2); ok(s.crank == 0.0 and said(s, "SHUT-OFF"), "fuel shut off: a word")
	s.put("start2", 1); s.put("fuel_so", "ON"); run(s, 0.2); s.put("start2", "START"); run(s, 1.5); s.put("start2", 1); s.sw["thr1"] = 0.0; run(s, 2.0); ok(s.engine.hot and said(s, "HOT START"), "fuel before 10 %: too hot")
	s.sw["thr1"] = -0.2; run(s, 45.0); ok(not s.engine.hot and s.crank == 0.0, "the starter has run out"); s.says.clear(); s.put("start1", "START"); run(s, 6.0); s.put("start1", "STOP"); run(s, 0.1); ok(s.crank == 0.0 and s.engine.rpm > 8.0, "STOP stops it"); s.put("start1", 1); s.sw["thr1"] = 0.0; run(s, 0.5); ok(said(s, "No spark"), "fuel without sparks: nothing burns")
	s.sw["thr1"] = -0.2; run(s, 0.1); s.put("start1", "START"); run(s, 5.0); s.put("start1", 1); s.sw["thr1"] = 0.0; run(s, 25.0); ok(s.running, "again from the beginning: it runs")
	s.put("gen1", "ON"); run(s, 0.2); ok(not s.main_gen[0], "generator ON without RESET: nothing"); s.put("gen1", "RESET"); run(s, 0.2); s.put("gen1", "ON"); s.put("ext_pwr", "OFF"); run(s, 3.0); ok(s.main_gen[0] and s.ac and s.lit["W_NO_1_GEN_OUT"] == 0.0 and s.lit["W_NO_2_GEN_OUT"] > 0.0, "RESET brings it on")
	s.put("ins", "NAV"); run(s, 1.0); ok(said(s, "not aligned") and not s.aligned, "INS straight to NAV: it tells you")
	s.put("canopy", "CLOSED"); run(s, 4.0); ok(s.canopy_locked() and s.lit["CANOPY"] == 0.0, "the canopy shuts"); s.put("canopy", "OPEN"); run(s, 4.0); ok(s.air["canopy"] == 1.0, "and opens")

	print("in flight")
	s = airborne()
	ok(s.running and s.ac and s.radar_on() and s.aligned and s.at("seat_arm") == 1 and not s.air["canopy_to"], "quick start: all there at once")
	s.sw["thr1"] = 1.0; run(s, 6.0); ok(s.air["collective"] == 1.0 and s.engine.nozzle > 60.0, "afterburner: nozzle %d %%, flow %.1f" % [s.engine.nozzle, s.val["ff1"]])
	s.put("noz_em", "OUT"); run(s, 4.0); ok(s.engine.nozzle < 20.0 and s.val["noz1"] < 2.0, "EMERGENCY NOZZLE CLOSURE pulled: nozzle shut, no afterburner"); s.put("noz_em", "IN"); s.sw["thr1"] = 0.6; run(s, 1.0)
	s.put("gear", "UP"); run(s, 1.0); ok(s.lit["GEAR_HANDLE"] > 0.0 and s.lit["g_n"] == 0.0, "wheels on their way: the lever glows"); run(s, 3.0); ok(s.air["gear_up"] and s.at("gear") == 0 and s.lit["GEAR_HANDLE"] == 0.0, "gear up, lamps out")
	s.put("flaps", "LAND"); run(s, 0.3); ok(s.air["flap_to"] == 1.0, "flaps LAND"); s.put("flaps", "UP"); run(s, 0.3); ok(s.air["flap_to"] == 0.0, "and up"); s.put("spd_brk", "OUT"); run(s, 0.3); ok(s.air["air_brake_to"] == 1.0, "speed brakes out")
	s.air["air_brake_to"] = 0.0; run(s, 0.1); ok(s.is_at("spd_brk", "IN"), "taken in by the MENU: the switch follows")
	s.air["hyd"] = [true, false, true]; run(s, 0.3); s.put("gear", "DN"); run(s, 1.5); ok(s.air["gear_up"] and said(s, "hydraulic system 2") and s.lit["W_HYD_SYS_OUT"] > 0.0 and s._master, "system 2 lost: MASTER CAUTION, the gear stays")
	s.put("chute", 1.0); run(s, 0.1); ok(s.air["chute"] == 1 and s.at("chute") == 1, "drag chute handle pulled: it opens")
	s.put("chute", 2.0); run(s, 0.1); ok(s.air["chute"] == 2 and s.at("chute") == 2, "turned and pulled on: let go"); run(s, 0.6); ok(s.at("chute") == 1, "the handle springs back to its first stop")
	s.air["chute"] = 0; run(s, 0.1); ok(s.at("chute") == 0 and s.air["chute"] == 0, "a new one packed: the handle is in"); s.air["chute"] = 1; run(s, 0.1); ok(s.at("chute") == 1 and s.air["chute"] == 1, "opened from the MENU: the handle follows"); s.air["chute"] = 0; run(s, 0.1)
	s.put("gear_em", 1); s.put("gear", "DN"); run(s, 4.0); ok(not s.air["gear_up"] and s.lit["g_l"] > 0.0, "MAN LDG GEAR pulled: the wheels fall out"); s.air["hyd"] = [true, true, true]
	s.air["weapon"] = "aim9"; run(s, 0.1); ok(s.is_at("wpn_sel", "MISSILE") and s.at("sta_3") == 1 and s.no_missiles == "", "WEAPON button to Sidewinder: the panel follows")
	s.air["locked"] = true; s.air["target_spot"] = Vector2(1, 1); run(s, 0.1); ok(s.lit["LOCK_L"] > 0.0 and s.lit["RANGE_R"] > 0.0, "the seeker holds a target: LOCK and RANGE beside the glass"); s.air["locked"] = false; s.air["target_spot"] = Vector2.INF
	s.sw["sta_3"] = 0.0; s.sw["sta_4"] = 0.0; run(s, 0.1); ok(s.no_missiles.contains("STATION"), "no station chosen: no missile")
	s.put("wpn_sel", "GUN"); run(s, 0.1); ok(s.air["weapon"] == "gun", "the panel's switch picks the gun")
	s.put("bomb_arm", "SAFE"); s.put("seq_sel", "SGL"); s.sw["sta_2"] = 1.0; run(s, 0.1); ok(s.air["weapon"] == "bomb" and s.bombs_from == [2], "station 2 pushed: one bomb, from the left wing"); ok(s.bombs_dud and s.bomb_run[0] == 1, "fuzes SAFE: a dud"); s.put("bomb_arm", "NOSE&TAIL"); s.sw["sta_5"] = 1.0; s.put("seq_sel", "PAIR"); s.put("bomb_rel", "AUTO"); run(s, 0.1); ok(not s.bombs_dud and s.bomb_run[0] == 2 and s.bombs_from.is_empty(), "both stations, PAIR: two live ones")
	s.sw["sta_2"] = 0.0; s.sw["sta_5"] = 0.0; run(s, 0.1); ok(s.air["weapon"] == "gun", "stations out: back to the gun")
	s.put("arm", "SAFE"); run(s, 0.1); ok(s.no_guns.contains("ARMT"), "ARMT & CAM at SAFE: nothing fires"); s.put("arm", "ARMT&CAM")
	s.sw["jett"] = 1.0; run(s, 1.0); ok(s.asks.has("jettison"), "EXT STORES JETTISON held: all falls"); s.asks.clear(); s.sw["jett"] = 0.0
	s.put("sgt_mode", "MAN"); s.put("depr_1", 8); run(s, 0.1); ok(not s.hud_modes()["moves"] and absf(s.hud_modes()["drop"] - 4.58) < 0.1, "sight in MAN: the ring stands 80 mils low"); s.put("sgt_pwr", "OFF"); ok(s.hud_light() == 0.0, "sight off: dark glass")
	s.air["alpha"] = 14.0; run(s, 1.0); ok(s.shaking and s.val["aoa"] > 3.6, "too much angle of attack: the stick shakes"); s.air["alpha"] = 3.0
	s.air["vel"] = Vector3(0, 0, -720); run(s, 9.0); ok(s.val["inlet"] > 121.0 and s.lit["INLET_TEMP"] > 0.0, "Mach 2.1: %d C in the inlet, SLOW" % roundi(s.val["inlet"])); s.air["vel"] = Vector3(0, 0, -180)
	s.air["fire"] = [true]; run(s, 0.1); ok(s.lit["FIRE"] > 0.0 and s._master, "fire: its lamp"); s.press("mc"); run(s, 0.1); ok(not s._master, "MASTER CAUTION pressed: out"); s.air["fire"] = [false]
	s = airborne(); s.air["pos"] = Vector3(18520, 100, 0); s.put("phi_sel", "TAC"); run(s, 2.0); ok(absf(wrapf(float(s.val["phi_brg"]) + float(s.val["hsi_card"]) - 270.0, -180, 180)) < 2.0 and absf(s.val["phi_dist"] - 10.0) < 0.6, "homing indicator at TAC: the base, 10 miles west")
	s.air["agl"] = 150.0; run(s, 2.0); ok(s.lit["RALT_LOW"] > 0.0 and absf(s.val["radalt"] - 150.0) < 20.0, "lower than the marker: LOW"); s.put("rad_mode", "TA"); s.hills = 0.6; run(s, 1.5); ok(s.val["gs"] > 0.5, "a hill ahead: the bar asks for a climb")
	for id: String in ["damp_p", "damp_r"]: s.put(id, "OFF")
	run(s, 0.1); ok(not s.stab_ok and s.lit["W_STAB_DAMPER_OUT"] > 0.0, "dampers off: you fly on the bare stick")
	s.air["engine_ok"] = [false]; s.air["ias"] = 200.0; run(s, 24.0); ok(not s.running and not s.ac and s.dc, "engine out: only the battery"); s.put("rat", "OUT"); run(s, 0.2); ok(s.ac and s.hyd[0] and not s.hyd[1] and s.lit["W_INST_ON_EMER_PWR"] > 0.0, "the ram air turbine gives current and pressure for the controls")
	s.air["engine_ok"] = [true]; s.quick_start(0.9); run(s, 5.0); ok(s.running and s.main_gen == [true, true], "and back from the MENU")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("f104", load(PitModel.model_path("f104")), load("res://models/pits/f104.png"))
	pit.pose_controls({"thr1": -0.2, "gear": 0.0}, 0.0)
	var a := pit.grab_point(pit.item("thr1"))
	pit.moved("thr1")
	pit.pose_controls({"thr1": 1.0}, 9.0)
	var far := a.z - pit.grab_point(pit.item("thr1")).z
	ok(far > 0.09 and far < 0.17, "the throttle slides %.3f m forward" % far)
	pit.pose_readings(s.val)
	ok(pit.screens != null and pit.item("stick") != null, "the scope has its glass")
	print("%d failed" % fails)
	quit(1 if fails else 0)
