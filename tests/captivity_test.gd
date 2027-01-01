extends SceneTree
## Taken prisoner: the rules of the questioning, the whole way through it in the Defense mode, and what the Soviets make
## of it in the next attack. Run: godot --headless --path . --fixed-fps 60 --script res://tests/captivity_test.gd

var failures := 0


func _initialize() -> void:
	_main.call_deferred()


func check(name: String, ok: bool, detail: Variant = "") -> void:
	print("  ", "ok   " if ok else "FAIL ", name, "" if ok else "  (%s)" % str(detail))
	failures += 0 if ok else 1


func _rules() -> void:
	print("the rules")
	var r := Interrogation.new()
	for i in 3:
		r.answer("truth", 0.5)
	check("who tells everything gives everything away", r.over() and r.knowledge() == {"positions": true, "tank": true, "air": true, "fly": true}, r.knowledge())
	r = Interrogation.new()
	var got: Array = []
	for i in 3:
		got.append(r.answer("silent", 0.5))
	check("two silences hold, then he breaks", got == ["held", "held", "broke"], got)
	check("only the last one is given away", r.knowledge() == {"positions": true, "tank": false, "air": false, "fly": true}, r.knowledge())
	r = Interrogation.new()
	check("a lie can be believed", r.answer("lie", 0.0) == "believed" and not r.knowledge()["tank"], r.knowledge())
	r = Interrogation.new()
	check("a lie can be caught, and costs nerve", r.answer("lie", 0.99) == "caught" and r.nerve < Interrogation.NERVE and not r.can_lie, [r.nerve, r.can_lie])
	var n := 0
	while not r.over() and n < 10:
		r.answer("silent", 0.5)
		n += 1
	check("it always ends", r.over(), n)
	var w: Dictionary = DefensePlan.WAVES[0]
	var i1 := DefensePlan.informed(w, {"air": true})
	check("another Hind comes and the guns fire", i1["guns"] and i1["air"][0][1] == int(w["air"][0][1]) + 1, i1["air"])
	check("the plan itself is not changed", not w["guns"] and w["air"][0][1] == 2)


func _main() -> void:
	_rules()
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "uh60"
	GameSettings.wingmen = 0
	MissionDirector.selected = ""
	CampaignDirector.on = false
	DefenseDirector.on = true
	var w: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	for i in 6:
		await process_frame
	var dd: DefenseDirector = w.get_node("Defense")
	for c in dd.layer.get_children():
		if c is DefenseMap:
			(c as DefenseMap).closed.emit()
	paused = false
	print("captured")
	var heli: Helicopter = w.get_node("BlackHawk")
	var evade: EvadeDirector = w.get_node("Evade")
	var at := Vector3(13600, 0, -16500)
	w.settle_map(at)
	at.y = float(heli.fm.ground_height.call(at))
	heli.fm.reset(at + Vector3(0, 5, 0), 40.0)
	heli.fm.on_ground = false
	heli.fm.vel = Vector3(1.0, -8.0, -2.0)
	heli.fm.rpm = 0.3
	for i in 900:
		await physics_frame
		if heli.controls.crash_dialog.get("bail", false):
			break
	evade.pilot_alive = true
	heli.controls.action.emit("crash_bail")
	await physics_frame
	check("the search party are Soviet soldiers", evade.hunters.size() > 0 and evade.hunters.all(func(b: SoldierBrain) -> bool: return b.regular))
	evade.pilot.wound(900.0)
	var h: SoldierBrain = evade.hunters[0]
	h.pos = evade.pilot.pos + Vector3(30.0, 0, 0)
	h.state = SoldierBrain.State.GUARD
	evade.give_up()                                  # he lies there, they are close: a surrender
	var c := evade.captivity
	check("giving up with the enemy near is a surrender", c != null and evade.result == "captured", evade.result)
	if c == null:
		quit(1)
		return
	c.set_process(false)
	check("no panel over it, and the battle waits", heli.controls.crash_dialog.is_empty() and paused)
	var seen: Array = [c.stage]
	var asked := 0
	var guard := 0
	while c.stage != "after" and guard < 6000:
		guard += 1
		c.step(1.0 / 30.0)
		if seen[-1] != c.stage:
			seen.append(c.stage)
		if c.choosing:
			asked += 1
			c.answer("truth")
		if guard % 30 == 0:
			await process_frame
	check("taken, the camp, the questions, what comes of it", seen == ["taken", "camp", "talk", "leaving", "after"], seen)
	check("three questions in under two minutes", asked == 3 and guard < 3600, [asked, guard / 30])
	check("everything is told", dd.betrayal == {"positions": true, "tank": true, "air": true, "fly": true}, dd.betrayal)
	c.finish()
	for i in 20:
		await process_frame
	check("back in a new aircraft at the base", not paused and evade.captivity == null and not evade.active and not root.disable_3d and evade.layer.visible)
	check("nothing is left over", evade.get_node_or_null("CaptivityLayer") == null)
	check("the map under the aircraft", Vector2(heli.fm.pos.x, heli.fm.pos.z).distance_to(Vector2(at.x, at.z)) > 3000.0, heli.fm.pos)

	print("the next attack")
	var road: String = dd.next_road
	var p: DefensePost = dd._first_post(road)
	p.add_gun("tow")
	p.add_gun("m167")
	dd.start_wave()
	check("their guns come along with the first attack", not dd.battery.is_empty() and dd._attack["guns"], dd.battery.size())
	check("three Hinds", dd._attack["air"].any(func(a: Array) -> bool: return a[0] == "mi24v" and a[1] >= 3), dd._attack["air"])
	var aims: Array = dd._aims(p)
	var tows: Array = p.guns.filter(func(v: VehicleBrain) -> bool: return v.kind in ["tow", "m2"])
	check("they aim at the TOWs", aims.size() == tows.size() and (aims[0] as Vector3).distance_to(tows[0].pos) < 0.1, aims)
	var first: Variant = dd._soviet_targets()
	check("their jets go for the Vulcan first", not (first as Array).is_empty() and first[0] is VehicleBrain and first[0].kind == "m167", (first as Array).size())
	dd.learning._next = 0.0
	for i in 40:
		if dd.learning.teams.any(func(t: Dictionary) -> bool: return t["betrayed"]):
			break
		dd.learning._review()
	check("an ambush waits on his way", dd.learning.teams.any(func(t: Dictionary) -> bool: return t["betrayed"]), dd.learning.teams.size())
	dd._end_wave()
	check("after it, what they knew is old", dd.betrayal.is_empty() and not dd.betrayed(dd.wave + 1))
	print("captivity_test: ", "all passed" if failures == 0 else "%d FAILED" % failures)
	quit(1 if failures else 0)
