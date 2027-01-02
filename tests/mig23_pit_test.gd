extends SceneTree
## The MiG-23M's full cockpit without the game round it: its systems alone, then the moving model.
## godot --headless --path . --script res://tests/mig23_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func run(s: MiG23Systems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		_aircraft(s)


## What FullPit makes of the levers' wishes.
func _aircraft(s: MiG23Systems) -> void:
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


func fresh() -> MiG23Systems:
	var s := MiG23Systems.new()
	s.setup(PitModel.table("mig23"))
	s.cold()
	return s


## Do what the checklist says, the way a finger would.
func by_list(s: MiG23Systems, until := 99) -> int:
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


func said(s: MiG23Systems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func airborne() -> MiG23Systems:
	var s := fresh()
	s.air["on_ground"] = false; s.air["ias"] = 350.0; s.air["collective"] = 0.6; s.air["alt"] = 5000.0; s.air["agl"] = 4000.0
	s.air["vel"] = Vector3(0, 0, -180)
	s.quick_start(1.0); run(s, 6.0)
	s.air["chute"] = 0; run(s, 0.1); s.put("chute", 1); run(s, 0.1); ok(s.air["chute"] == 1, "the red handle: the brake parachute is out"); s.press("chute_off"); run(s, 0.1); ok(s.air["chute"] == 2 and s.at("chute") == 1, "its button lets it go"); s.air["chute"] = 0; run(s, 0.1); ok(s.at("chute") == 0, "a new one: the handle is in"); s.air["chute"] = 1; run(s, 0.1); ok(s.at("chute") == 1 and s.air["chute"] == 1, "from the MENU: the handle follows"); s.air["chute"] = 0; run(s, 0.1)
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
	var sets: Dictionary = MiG21Systems.SETTINGS.merged(MiG23Systems.SETTINGS_23, true)
	for k: String in sets:
		var x: Variant = sets[k]
		if not s.items.has(k): bad.append(k)
		elif x is String and not s.items[k]["pos"].any(func(p: String) -> bool: return p.strip_edges() == x): bad.append(k + "=" + x)
	var src := FileAccess.get_file_as_string("res://scripts/pits/mig23_systems.gd") + FileAccess.get_file_as_string("res://scripts/pits/mig23_hud.gd")
	for m in RegEx.create_from_string("(?<![a-z_])(?:at|on|held|knob|_lamp|put|_mark)\\(\"([a-zA-Z0-9_]+)\"[,)]").search_all(src):
		var k := m.get_string(1)
		if not s.items.has(k) and not s.lit.has(k): bad.append(k)
	for m in RegEx.create_from_string("(?:is_at|put)\\(\"([a-zA-Z0-9_]+)\", \"([^\"]+)\"[ )]").search_all(src):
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
	s.put("bat", "ON"); s.sw["lamp_test"] = 1.0; run(s, 0.1)
	var dark := s.lit.keys().filter(func(k: String) -> bool: return s.lit[k] == 0.0)
	ok(dark.is_empty(), "the lamp test lights every one: %s" % [dark])

	print("cold start by the checklist")
	s = fresh()
	var n := by_list(s)
	ok(n == s.steps().size(), "all steps can be done (%d of %d, stuck at %s), %d s" % [n, s.steps().size(), "" if n == s.steps().size() else s.steps()[n][0], roundi(s.t)])
	run(s, 3.0)
	ok(s.running and s.share == [1.0] and absf(s.engines[0].rpm - 42.0) < 1.0, "the engine idles at %d %%" % roundi(s.engines[0].rpm))
	ok(not s.apu_on and s.crank == -1 and s.ac and s.hyd == [true, true] and s.volts > 27.0, "the starter let go, generators and pumps work")
	ok(s.engines[0].ftit < 620.0 and not s.engines[0].hot, "it did not get too hot")
	ok(s.ready() and s.rwr_on and s.hud_light() > 0.5 and s.radar_on(), "gyros, warner, sight and radar work")
	ok(s.stab_ok and s.canopy_locked() and s.sealed() and not s.brakes_set() and s.landing_light and s.nav_lights, "dampers on, canopy locked and sealed, brake off, lights")
	ok(s.no_guns == "GEAR IS DOWN" and s.air["flap_to"] == 0.5 and s.lit["G_NOSE"] > 0.0, "the gun waits for the gear to come up, flaps for take-off")
	var on := []
	for k: String in s.warn:
		if s.warn[k]: on.append(k)
	ok(on.is_empty(), "nothing warns: %s" % [on])
	ok(s.says.is_empty(), "nothing went wrong on the way: %s" % [s.says])
	print("shutting it down")
	s.quick_stop(); run(s, 16.0)
	ok(not s.running and s.sw["thr1"] < 0.0 and not s.ac and s.ess, "throttle at СТОП: only the battery is left")
	s.put("bat", "OFF"); run(s, 0.2); s.put("o2_valve", "ЗАКР"); run(s, 0.1); ok(s.lit.values().all(func(x: float) -> bool: return x == 0.0), "battery off: dark")

	print("what goes wrong when a step is missed")
	s = fresh(); s.press("gnd_start"); run(s, 0.5); ok(said(s, "АККУМ") and not s.apu_on, "no battery: no start")
	s.put("bat", "ON"); run(s, 0.1); s.press("gnd_start"); ok(said(s, "ТУРБОСТАРТЕР"), "nor without the starter's power")
	s.put("apu_pw", "ON"); run(s, 0.1); s.press("gnd_start"); ok(said(s, "НАСОС"), "nor without the fuel pump"); s.put("pumpr", "ON")
	s.put("start_sel", "ЗАПУСК"); s.sw["thr1"] = 0.0; s.put("fuel_cock", "ЗАКР"); run(s, 0.1); s.press("gnd_start"); ok(said(s, "ПЕРЕКР КРАН"), "nor with the fuel cock shut")
	s.put("fuel_cock", "ОТКР"); run(s, 0.1); s.press("gnd_start"); run(s, 25.0); ok(s.running and not s.ac, "then it runs; without its switch the generator stays off line")
	s = fresh(); s.air["canopy_to"] = true; s.air["canopy"] = 1.0; s.cold(); run(s, 0.2); ok(s.at("canopy") == 0, "canopy open: its lever stands at ОТКР")
	s.put("canopy", "ЗАКР"); run(s, 0.2); s.put("seal", "ГЕРМ"); run(s, 0.2); ok(s.at("seal") == 0 and said(s, "close first"), "ГЕРМ too early: it waits"); run(s, 4.0); s.put("seal", "ГЕРМ"); run(s, 0.2); ok(s.canopy_locked() and s.at("seal") == 1, "then it seals")

	print("in flight")
	s = airborne()
	ok(s.running and s.ac and s.ready() and s.radar_on() and s.at("seat_arm") == 1 and not s.brakes_set(), "quick start: all there at once")
	ok(absf(s.val["ias_r"] - 648.2) < 0.5 and absf(s.val["alt_kmf"] - 1.524) < 0.01, "metric: %d km/h, %.2f km" % [s.val["ias_r"], s.val["alt_kmf"]])
	ok(s.sw["sweep"] == 1.0 and absf(s.val["wing_i"] - 16.0) < 0.5 and s.lit["T_WFWD"] > 0.0 and s.lit["T_WAFT"] == 0.0, "wings forward: lever, dial and lamp say 16")
	s.air["sweep"] = 1.0; run(s, 2.0); ok(s.sw["sweep"] == 0.0 and absf(s.val["wing_i"] - 72.0) < 0.5 and s.lit["T_WAFT"] > 0.0 and s.lit["T_WFWD"] == 0.0 and absf(s.val["lim_m"] - 2.35) < 0.01, "wings back: they say 72, the limits rise")
	s.air["sweep"] = 0.5; s.says.clear(); run(s, 1.0); s.sw["sweep"] = 1.0; run(s, 0.2); ok(s.sw["sweep"] == 0.5 and said(s, "by themselves"), "pulled by hand: it says why it does not stay")
	s.air["sweep"] = 0.0
	s.put("gear_lock", "ОТКР"); s.put("gear", "UP"); run(s, 4.0); ok(s.air["gear_up"] and s.lit["G_NOSE"] == 0.0 and s.no_guns == "", "gear up, the gun is free")
	s.press("fl_up"); run(s, 0.1); ok(s.air["flap_to"] == 0.0, "flaps up")
	s.put("spd_brk", "ВЫП"); run(s, 1.0); ok(s.air["air_brake_to"] == 1.0, "speed brakes out"); s.air["air_brake_to"] = 0.0; run(s, 0.1); ok(s.at("spd_brk") == 0, "taken in by the MENU: the switch follows")
	ok(s.air["weapon"] == "gun" and s.at("wsel") == 0 and s.hud_modes()["gun"] and s.lit["L_RDY"] > 0.0, "the gun is chosen and ready")
	s.put("wsel", 1); run(s, 0.2); ok(s.air["weapon"] == "r23" and s.no_missiles == "" and not s.hud_modes()["gun"] and s.lit["W_R1"] > 0.0 and s.lit["W_R2"] > 0.0, "К-23 picks the big missiles")
	s.air["locked"] = true; s.air["target_km"] = 12.0; run(s, 0.1); ok(s.hud_modes()["locked"] and s.hud_modes()["reach"] == 25.0 and s.lit["P_SS"] > 0.0, "locked: the ring, its reach 25 km")
	s.put("rdr_pwr", "ПОДГОТ"); run(s, 0.1); ok(s.no_missiles.contains("RADAR") and not s.hud_modes()["locked"], "the radar does not send: no R-23"); s.put("rdr_pwr", "ИЗЛУЧ"); s.put("chan", "Т"); run(s, 0.1); ok(s.no_missiles.contains("RADAR"), "nor in РЕЖИМ Т"); s.put("chan", "Р"); run(s, 0.1); ok(s.no_missiles == "", "back: free")
	s.put("pw_12", "OFF"); run(s, 0.1); ok(s.no_missiles.contains("К-23"), "К-23 off: no launch"); s.put("pw_12", "ON")
	s.put("wsel", 2); s.air["target_km"] = 2.0; run(s, 0.2); ok(s.air["weapon"] == "r60" and s.no_missiles == "" and s.hud_modes()["reach"] == 8.0, "К-60 picks the small ones"); s.put("pw_ss", "OFF"); run(s, 0.1); ok(s.no_missiles != "" and s.lit["P_SS"] == 0.0, "a cold seeker: no launch"); s.put("pw_ss", "ON"); s.air["locked"] = false
	s.says.clear(); s.put("wsel", 3); run(s, 0.2); ok(s.air["weapon"] == "r60" and s.no_guns != "" and s.no_missiles != "" and said(s, "neither rockets"), "rockets: nothing hangs there, nothing fires")
	s.air["weapon"] = "gun"; run(s, 0.1); ok(s.at("wsel") == 0 and s.asks.is_empty(), "the WEAPON button turns the switch"); s.put("pw_gun", "OFF"); run(s, 0.1); ok(s.no_guns != "" and s.lit["L_RDY"] == 0.0, "ПУШКА off: nothing fires"); s.put("pw_gun", "ON")
	print("the radar's picture")
	s.air["hdg"] = 0.0; s.air["pos"] = Vector3(0, 3000, 0); s.air["aloft"] = [Vector3(5000, 4000, -30000), Vector3(0, 3000, 30000), Vector3(0, 3000, -70000), Vector3(-4000, 2000, -15000)]
	var b := s.blips(); ok(b.size() == 2 and b[0][0] > 0.0 and absf(b[0][1] - 0.507) < 0.01 and b[0][2] > 500.0 and b[1][0] < 0.0 and b[1][2] < -500.0, "two in front are seen, the one behind and the one too far are not: %s" % [b])
	s.put("rdr_zone", 2); ok(s.blips().size() == 1 and s.blips()[0][0] < 0.0, "ЗОНА to the right moves the picture"); s.put("rdr_zone", 1); s.put("rdr_pwr", "ВЫКЛ"); run(s, 0.1); ok(s.blips().is_empty() and not s.hud_modes()["radar"], "radar off: no picture"); s.put("rdr_pwr", "ИЗЛУЧ")
	s.put("pw_asp", "OFF"); ok(s.hud_light() == 0.0, "the sight's switch off: a clear glass"); s.put("pw_asp", "ON")
	print("fire, relight, beacons")
	s.air["fire"] = [true]; run(s, 0.1); ok(s.lit["T_FIRE"] > 0.0 and s._master and s.fire_first() == "fuel_cock", "engine burns: lamp and master warning, first the cock")
	s.put("fire_ext", 0); run(s, 0.1); ok(not s.asks.has("bottle") and said(s, "ПЕРЕКР КРАН"), "the bottle needs the fuel shut off first"); s.put("fire_ext", 1); run(s, 0.1)
	s.put("fuel_cock", "ЗАКР"); run(s, 2.0); ok(not s.engines[0].lit and s.fire_first() == "", "the cock shuts the engine down"); s.put("fire_ext", 0); run(s, 0.1); ok(s.asks.has("bottle"), "then the bottle goes"); s.asks.clear(); s.air["fire"] = [false]
	s.put("fuel_cock", "ОТКР"); s.put("fire_ext", 1); run(s, 16.0); ok(not s.running, "open again: it does not light by itself"); s.put("relight", "ЗАП"); run(s, 14.0); ok(s.running, "ЗАПУСК В ВОЗДУХЕ does")
	s.quick_stop(); run(s, 16.0); s.quick_start(0.3); run(s, 5.0); ok(s.running and s.at("relight") == 1, "and back from the MENU")
	s = airborne(); s.air["pos"] = Vector3(12000, 100, 0); run(s, 2.0); ok(s.val["way_km"] == 12.0 and s.lit["AER_1"] > 0.0 and s.lit["NEAR_40"] > 0.0, "beacon 1: the base, 12 km")
	s.press("aer_2"); run(s, 2.0); var z: Vector2 = MapLayout.LANDING_ZONES[0]["center"]; var want := roundf(Vector2(12000, 0).distance_to(z) / 1000.0)
	ok(s.lit["AER_2"] > 0.0 and s.lit["AER_1"] == 0.0 and s.val["way_km"] == minf(want, 999.0), "beacon 2: the first landing place, %d km" % s.val["way_km"])
	s.says.clear(); s.press("ppm_3"); ok(said(s, "nothing is stored") or s.key == "PPM_3", "a turning point's key works or says that it is empty")
	s.air["radars"] = [{"level": RadarDefence.Level.LOCK, "tag": "23", "pos": s.air["pos"] + Vector3(2000, 0, -1200)}]; run(s, 0.5); ok(s.lit["SPO_FR"] > 0.0 and s.lit["SPO_FL"] == 0.0 and s.lit["SPO_RR"] == 0.0, "the warner: a gun follows us from the front right")
	s.put("spo_on", "ОТКЛ"); run(s, 0.1); ok(not s.rwr_on and s.lit["SPO_FR"] == 0.0, "switched off: silent")
	s.put("gyro1", "OFF"); s.put("gyro2", "OFF"); run(s, 0.2); ok(s.val["att_flag"] == 1.0 and s.val["hsi_flag"] == 1.0, "gyros off: flags")

	print("the model")
	var pit := PitModel.new()
	root.add_child(pit)
	pit.setup("mig23", load(PitModel.model_path("mig23")), load("res://models/pits/mig23.png"))
	pit.pose_controls({"thr1": -0.2, "sweep": 0.0}, 0.0)
	for id: String in ["thr1", "sweep"]:
		var a := pit.grab_point(pit.item(id))
		pit.moved(id)
		pit.pose_controls({id: 1.0}, 9.0)
		var far := a.z - pit.grab_point(pit.item(id)).z
		ok(far > 0.05 and far < 0.2, "%s slides %.3f m forward" % [id, far])
	pit.pose_readings(s.val)
	print("%d failed" % fails)
	quit(1 if fails else 0)
