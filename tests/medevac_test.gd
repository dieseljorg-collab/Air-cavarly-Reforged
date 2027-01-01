extends SceneTree
## Medevac: godot --headless --path . --script res://tests/medevac_test.gd
## 1. Random call spots: open ground (patrols) and points on the roads (convoys), 1.2-3.5 km out,
##    clear of enemy positions.
## 2. A convoy hit by an IED: wreck, crew, casualties with URGENT/PRIORITY clocks, 9-line on the
##    radio, HUD mark with the clock; green smoke when the aircraft comes near; landed close, the
##    buddies carry the wounded aboard and go back to their posts (the squad stays aboard); the
##    clock runs slower aboard; landing on the pad delivers them and they leave the cabin.
## 3. Left too long, casualties bleed out on the ground and the call ends with none saved; one
##    can die aboard too.
## 4. Campaign: a garrison's wounded call for a medevac; its buddies carry them and stay garrison.
## 5. Mission Golden Hour: two calls set up, objectives count the delivered; no random calls in
##    missions.

const DT := 1.0 / 30.0

var fails := 0
var heli: Helicopter
var battle: Battlefield
var med: MedevacDirector


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run(seconds: float, until: Callable = Callable()) -> float:
	var t := 0.0
	while t < seconds:
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		med.step(DT)
		t += DT
		if until.is_valid() and until.call():
			break
	return t


func _land_near(at: Vector3, off := Vector3(35, 0, 30)) -> void:
	var land := at + off
	land.y = battle.ground_y(land)
	heli.fm.reset(land)
	heli.global_position = heli.fm.pos


func _main() -> void:
	preload("res://tests/sample_missions.gd").add()
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	med = world.get_node_or_null("Medevac")
	_check("free flight has the medevac calls", med != null)
	for n in [heli, battle, world.get_node("AirDefense"), world.get_node("FobService"), med, world.get_node("RadioCalls"), world.get_node("CSAR")]:
		n.set_process(false)
		n.set_physics_process(false)
	var said: Array[String] = []
	battle.said.connect(func(t: String) -> void: said.append(t))
	var has := func(k: String) -> bool:
		for s in said:
			if s.contains(k):
				return true
		return false

	# 1. spots
	var ok := true
	for i in 20:
		for p: Vector2 in [med.pick_spot(), med.pick_road_spot()]:
			var d := p.distance_to(MapLayout.FOB)
			var near := INF
			for s in MapLayout.SITES:
				near = minf(near, (s["center"] as Vector2).distance_to(p))
			if d < MedevacDirector.RANGE.x - 1.0 or d > MedevacDirector.RANGE.y + 1.0 or near < MedevacDirector.CLEAR_OF_SITES:
				ok = false
				print("  bad spot ", p, " d ", d, " near ", near)
	_check("40 random call spots are 1.2-3.5 km out and clear of enemy positions", ok)
	_check("the first call is scheduled in %d s" % int(med.next_t), med.next_t >= MedevacDirector.FIRST.x and med.next_t <= MedevacDirector.FIRST.y)

	# 2. a convoy hit by an IED
	var site := med.start_event("convoy", Vector2(1040, 213))
	print("  " + site.nine_line())
	_check("9-line on the radio", has.call("9-LINE MEDEVAC") and has.call("KM") and has.call("URGENT"))
	var urgent := 0
	for s in site.casualties:
		if site.urgent.has(s.id):
			urgent += 1
			ok = s.bleed >= MedevacSite.URGENT.x and s.bleed <= MedevacSite.URGENT.y
		elif s.bleed < MedevacSite.PRIORITY.x:
			ok = false
	_check("%d casualties (%d urgent) with their clocks, %d buddies" % [site.casualties.size(), urgent, site.escorts.size()],
		site.casualties.size() >= 2 and urgent >= 1 and site.escorts.size() >= 1 and ok)
	_check("the truck wreck is there", site.get_node_or_null("Wreck") != null)
	var marks := site.hud_marks()
	print("  HUD: " + (marks[0]["label"] if marks.size() > 0 else "-"))
	_check("the HUD marks the call with the clock", marks.size() == 1 and String(marks[0]["label"]).contains(":"))

	said.clear()
	heli.fm.reset(site.at + Vector3(0, 60, 700))
	heli.fm.on_ground = false
	heli.global_position = heli.fm.pos
	site.step(DT)
	_check("green smoke when the aircraft comes near", has.call("GREEN SMOKE OUT"))

	said.clear()
	_land_near(site.at)
	_run(0.5)
	var t := _run(150.0, func() -> bool: return site.waiting()[0] == 0)
	var w := site.waiting()
	_check("landed close: the wounded are carried aboard in %.0f s (%d aboard)" % [t, w[1]], w[0] == 0 and w[1] == site.casualties.size())
	_run(4.0)
	var back := true
	for e in site.escorts:
		if e.state == SoldierBrain.State.RIDING or e.state == SoldierBrain.State.BOARD:
			back = false
	_check("the bearers got out again and stay with their unit", back)
	_check("the squad is still aboard (%d)" % battle.fit_aboard(), battle.fit_aboard() == 8)
	_check("PATIENTS LOADED on the radio", has.call("PATIENTS LOADED"))
	var c0: SoldierBrain = site.casualties[0]
	var b0 := c0.bleed
	_run(10.0)
	_check("aboard, the clock runs at %.1fx (%.1f s in 10 s)" % [MedevacSite.ABOARD_BLEED, b0 - c0.bleed], absf((b0 - c0.bleed) - 10.0 * MedevacSite.ABOARD_BLEED) < 0.3)
	_check("the HUD now points to the aid station", site.hud_marks().size() == 1 and String(site.hud_marks()[0]["label"]).begins_with("AID STATION"))

	said.clear()
	heli.fm.reset(Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y))
	_run(1.5)
	_check("landing on the pad delivers them (%d saved, %d lost)" % [site.saved, site.lost], site.done and site.saved == site.casualties.size())
	_check("AT THE AID STATION on the radio", has.call("AT THE AID STATION"))
	var off := true
	for s in site.casualties:
		off = off and s.state != SoldierBrain.State.RIDING and not s.wounded
	_check("the patients are out of the cabin, squad still aboard", off and battle.fit_aboard() == 8)
	_check("the next call is scheduled (%d s)" % int(med.next_t), med.next_t >= MedevacDirector.NEXT.x)

	# 3. too late
	said.clear()
	var site2 := med.start_event("patrol", Vector2(1800, 1300))
	for s in site2.casualties:
		s.bleed = 2.0
	_run(4.0)
	_check("left too long, they bleed out: call over, none saved (%d lost)" % site2.lost, site2.done and site2.saved == 0 and site2.lost == site2.casualties.size())
	_check("the HUD mark goes", site2.hud_marks().is_empty() and med.all_sites().is_empty())

	var site3 := med.start_event("convoy", Vector2(1040, 213))
	_land_near(site3.at)
	_run(0.5)
	_run(150.0, func() -> bool: return site3.waiting()[0] == 0)
	var c3: SoldierBrain = site3.casualties[0]
	c3.bleed = 0.5
	_run(3.0)
	_check("one can die aboard too", c3.is_dead() and site3.lost >= 1 and c3.pos.distance_to(heli.global_position) < 3.0)
	heli.fm.reset(Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y))
	_run(1.5)
	_check("the rest are delivered (%d saved, %d lost)" % [site3.saved, site3.lost], site3.done and site3.saved == site3.casualties.size() - 1)

	# 4. campaign garrison
	med.garrisons = true
	var idx := battle._site_names.find("Haimbach")
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s.pos.distance_to(battle.site_position(idx)) < 1100.0:
			s._die()          # a quiet garrison, so the test is about the medevac
	battle.spawn_garrison(idx, ["rifleman", "machine_gunner", "rifleman", "medic"])
	var gar: Array[SoldierBrain] = []
	for s in battle.soldiers:
		if s.garrison and battle._site_of.get(s.id, -1) == idx and s.alive():
			gar.append(s)
	gar[0].wound(100.0)
	gar[1].wound(100.0)
	_run(MedevacDirector.GARRISON_WAIT + 3.0)
	var gs: MedevacSite = med.garrison_sites[0] if not med.garrison_sites.is_empty() else null
	_check("a garrison with wounded calls for a medevac", gs != null and gs.casualties.size() == 2 and gs.kind == "garrison" and has.call("HAIMBACH GARRISON"))
	if gs:
		_land_near(gs.at, Vector3(25, 0, -25))
		_run(0.5)
		var t4 := _run(150.0, func() -> bool: return gs.waiting()[0] == 0)
		print("  landed %s d %.0f" % [heli.is_landed(), heli.global_position.distance_to(gs.at)])
		for s in gs.casualties + gs.escorts:
			print("  %s %s garrison %s carried %s pos %s" % [s.callsign, SoldierBrain.STATE_NAMES[s.state], s.garrison, s.carried_by != null, s.pos])
		_run(4.0)
		var stays := true
		for e in gs.escorts:
			stays = stays and e.garrison and e.state != SoldierBrain.State.RIDING
		_check("their buddies load them (%.0f s) and stay on as the garrison" % t4, gs.waiting()[1] == 2 and stays)
		heli.fm.reset(Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y))
		_run(1.5)
		_check("delivered; they no longer count as the garrison", gs.done and gs.saved == 2 and battle.garrison_left(idx) == 2)
	world.queue_free()
	await process_frame

	# 5. the mission
	var m := MissionDefs.find("t_medevac")
	_check("the mission exists with two calls", not m.is_empty() and m.get("medevac", []).size() == 2)
	MissionDirector.selected = "t_medevac"
	var w2: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(w2)
	await process_frame
	var md: MissionDirector = w2.get_node("Mission")
	_check("the mission sets both calls up", md.medevac_sites.size() == 2 and md.medevac_sites[0].casualties.size() == 3)
	_check("no random calls in a mission", w2.get_node_or_null("Medevac") == null)
	var lg := MissionLogic.new(m)
	var fw := FakeWorld.new()
	lg.update(DT, fw)
	_check("first objective: the convoy", lg.active()["group"] == "Convoy")
	fw.done = {"Convoy": 2}
	lg.update(DT, fw)
	_check("two delivered: next, the patrol", lg.active()["group"] == "Patrol")
	fw.done = {"Convoy": 3, "Patrol": 2}
	lg.update(DT, fw)
	_check("all delivered: success with the bonus", lg.result == MissionLogic.Result.SUCCESS and lg.objectives[2]["state"] == MissionLogic.ObjState.DONE)
	w2.queue_free()
	MissionDirector.selected = ""
	await process_frame
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


class FakeWorld:
	var done := {}
	func heli_position() -> Vector3: return Vector3.ZERO
	func heli_landed() -> bool: return true
	func heli_lost() -> bool: return false
	func doors_open() -> bool: return false
	func fit_near(_g: String, _at: Vector2, _r: float) -> int: return 0
	func group_status(_g: String) -> Dictionary: return {"fit": 3, "wounded": 3, "dead": 0, "aboard": 0, "on_ground": 4}
	func enemies_left(_s: String) -> int: return 0
	func flag_progress(_s: String) -> float: return 1.0
	func enemies_killed() -> int: return 0
	func treated(g: String) -> int: return done.get(g, 0)
	func aircraft_damage() -> float: return 0.0
