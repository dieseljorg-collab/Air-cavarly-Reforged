extends SceneTree
## The A-10's cockpit as it works in flight, without the game round it: cold start by the checklist, the levers that
## move the aircraft, its weapons panel, damage. godot --headless --path . --script res://tests/a10_pit_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


## Like the game: the engines wind up, and what is asked for is done.
func run(s: A10PitSystems, seconds: float) -> void:
	for k in int(seconds * 30.0):
		s.step(1.0 / 30.0)
		var rpm: float = s.air["rpm"]
		s.air["rpm"] = minf(1.0, rpm + 1.0 / 200.0) if s.running else maxf(0.0, rpm - 1.0 / 300.0)
		if s.power_lever >= 0.0:
			s.air["collective"] = s.power_lever
			s.power_lever = -1.0
		for a: String in s.asks:
			did.append(a)
			if a.begins_with("flaps_"): s.air["flap_to"] = int(a.right(1)) * 0.5; s.air["flap"] = s.air["flap_to"]
			elif a == "gear": s.air["gear_up"] = not s.air["gear_up"]; s.air["gear"] = 0.0 if s.air["gear_up"] else 1.0
			elif a == "air_brake": s.air["air_brake_to"] = 1.0 - s.air["air_brake_to"]
			elif a.begins_with("canopy"): s.air["canopy_to"] = a == "canopy_open"; s.air["canopy"] = float(s.air["canopy_to"])
			elif a == "bottle": s.air["bottles"] -= 1
			elif a == "chaff": s.air["chaff"] -= 1
			elif a == "flare": s.air["flares"] -= 1
		s.asks.clear()

var did: Array[String] = []


func fresh() -> A10PitSystems:
	var s := A10PitSystems.new()
	s.setup(PitModel.table("a10"))
	s.air["canopy"] = 1.0
	s.air["canopy_to"] = true
	s.air["fuel_kg"] = 4000.0
	s.air["fuel_full"] = 4990.0
	s.air["chaff"] = 60
	s.air["flares"] = 30
	s.air["alt"] = 1000.0
	s.air["path"] = Vector2.ZERO
	s.air["stations"] = {4: 3, 5: 1, 7: 1, 8: 3}
	s.cold()
	did.clear()
	return s


func by_list(s: A10PitSystems) -> PitChecklist:
	var c := PitChecklist.new(s)
	var waited := 0.0
	while not c.over() and waited < 60.0:
		var st: Array = c.list[c.at]
		var it: Dictionary = s.items[st[1]]
		var springs: bool = PitTouch._springy(it, int(st[2])) or it["kind"] in ["button", "spot"]
		if waited == 0.0:
			s.sw[st[1]] = float(st[2])
			c.used(st[1])
			if it["kind"] in ["button", "spot"]: s.press(st[1])
		run(s, 0.2)
		waited += 0.2
		if waited > (0.7 if st[1] != "to_trim" else 5.0) and springs: s.sw[st[1]] = 1.0 if it.get("spring") != null else 0.0
		if c.update():
			waited = 0.0
			if springs: s.sw[st[1]] = 1.0 if it.get("spring") != null else 0.0
	return c


func said(s: A10PitSystems, words: String) -> bool:
	return s.says.any(func(w: String) -> bool: return w.contains(words))


func airborne(s: A10PitSystems) -> void:
	s.air.merge({"on_ground": false, "ias": 280.0, "alt": 3000.0, "agl": 2000.0, "gear": 0.0, "gear_up": true, "collective": 0.7, "path": Vector2(0, -2), "alpha": 2.0}, true)
	run(s, 1.0)


func _go() -> void:
	var s := fresh()
	run(s, 1.0)
	ok(not s.running and not s.dc and s.no_guns != "", "cold and dark: nothing runs, the gun is dead")
	var c := by_list(s)
	ok(c.over(), "the checklist starts it by hand (%d of %d, %s)" % [c.at, c.list.size(), "" if c.over() else c.list[c.at][0]])
	ok(s.running and s.share[0] == 1.0 and s.share[1] == 1.0, "both engines push")
	ok(did.has("canopy_shut") and not s.air["canopy_to"], "its canopy switch shuts the canopy")
	ok(did.has("flaps_1"), "the flap lever sets the flaps")
	ok(s.no_guns.contains("WEIGHT"), "the gun is blocked by the weight on the wheels only: " + s.no_guns)
	ok(s.no_bombs == "" and s.bomb_run[0] == 2 and s.bombs_from.size() == 4 and not s.bombs_dud, "bombs: a pair, from four pylons, fuzed (%s)" % s.no_bombs)
	ok(s.stab_ok, "SAS steadies it")

	print("from the MENU")
	s = fresh()
	s.quick_start(0.0)
	run(s, 0.5)
	ok(s.running, "the engines start")
	run(s, 12.0)
	ok(not s.jet.spool and s.running and s.jet.core[0] > 56.0 and s.jet.ac, "and come to idle with the generators on")
	ok(not s.jet.ruined[0] and s.stab_ok, "no damage, SAS on")
	var dark: Array = s.lit.keys().filter(func(k: String) -> bool: return k.begins_with("C_") and s.lit[k] > 0.0)
	ok(dark.size() <= 1, "the caution panel is dark: %s" % [dark])

	print("in flight")
	airborne(s)
	ok(s.no_guns == "", "the gun is live " + s.no_guns)
	ok(is_equal_approx(s.sw["thr_l"], 0.7), "the throttles stand where POWER is")
	s.sw["thr_l"] = 0.4
	run(s, 0.1)
	ok(is_equal_approx(s.air["collective"], 0.4) and is_equal_approx(s.sw["thr_r"], 0.4), "a finger on a throttle moves POWER")
	did.clear()
	s.sw["speedbrake"] = 2.0
	run(s, 0.5)
	ok(did.count("air_brake") == 1 and s.air["air_brake_to"] == 1.0, "the speed brake switch opens them once")
	s.air["air_brake_to"] = 0.0
	run(s, 0.2)
	ok(s.at("speedbrake") == 0, "and goes back when the MENU shuts them")
	s.sw["gear"] = 1.0
	run(s, 0.3)
	ok(did.count("gear") == 1 and not s.air["gear_up"], "the gear handle lets the wheels down")
	s.sw["pickle"] = 1.0
	s.press("pickle")
	run(s, 0.1)
	ok(did.count("bomb") == 1, "the red button drops")
	s.sw["trigger"] = 1.0
	run(s, 0.1)
	ok(s.trigger, "the trigger fires the gun")
	s.sw["trigger"] = 0.0
	s.sw["ale_chaff"] = 1.0; s.sw["ale_flare"] = 1.0
	did.clear()
	s.press("dispense")
	run(s, 0.5)
	ok(did.count("chaff") == 1 and did.count("flare") == 1, "chaff and flares leave together %s" % [did])
	s.sw["master_arm"] = 1.0
	run(s, 0.1)
	ok(s.no_guns != "" and s.no_bombs != "" and s.jet.gun_spot == Vector2.INF, "MASTER ARM at SAFE stops them")
	s.sw["sas_pit_l"] = 1.0; s.sw["sas_pit_r"] = 1.0
	run(s, 0.1)
	ok(not s.stab_ok, "without the pitch SAS it flies on the bare stick")
	s.press("jett_ext")
	run(s, 0.1)
	ok(did.has("jettison") and s.jet.jett.size() == 4, "EXT STORES jettison throws the bombs off")

	print("damage")
	s = fresh()
	s.quick_start(1.0)
	airborne(s)
	s.air["fire"] = [true, false]
	run(s, 0.2)
	ok(s.lit.get("FIRE_L", 0.0) > 0.0 and s.lit.get("FIRE_R", 0.0) == 0.0, "the left FIRE handle lights")
	did.clear()
	s.sw["fire_disch"] = 0.0
	run(s, 0.2)
	ok(not did.has("bottle") and said(s, "FIRE handle first"), "no bottle before the handle is pulled")
	s.sw["fire_disch"] = 1.0
	run(s, 0.1)
	s.sw["fire_l"] = 1.0
	s.sw["fire_disch"] = 0.0
	run(s, 0.5)
	ok(did.count("bottle") == 1, "then one goes in")
	run(s, 3.0)
	ok(s.running and s.share[0] == 0.0 and s.share[1] == 1.0, "that engine is shut down, the other one pushes")
	s.air["engine_ok"] = [false, false]
	run(s, 2.0)
	ok(not s.running, "without engines nothing runs")
	s = fresh()
	s.quick_start(1.0)
	airborne(s)
	s.air["hyd"] = [false, true, true]
	run(s, 0.2)
	s.sw["flap_lever"] = 2.0
	did.clear()
	run(s, 1.5)
	ok(not did.has("flaps_2") and s.at("flap_lever") == 0 and s.no_guns.contains("hydraulic") and s.boost < 1.0, "without the left hydraulics: no flaps, no gun, heavier stick (%s)" % s.no_guns)

	s.sw["gear"] = 1.0
	run(s, 0.3)
	ok(did.has("gear"), "the wheels still fall down by themselves")

	print("the model")
	var m := A10PitModel.new()
	root.add_child(m)
	m.setup("a10", null, null)
	var lost: Array = []
	for st: Array in s.steps():
		if not m.index.has(st[1]): lost.append(st[1])
	ok(lost.is_empty(), "every step's control is in the cockpit %s" % [lost])
	var eye := AircraftDef.by_id("a10").cockpit_eye
	var p := m.grab_point(m.item("master_arm"))
	ok(p.distance_to(eye) < 1.0 and p.z < eye.z, "its panel stands before the pilot's eyes")
	print("FAILURES: ", fails)
	quit(1 if fails else 0)
