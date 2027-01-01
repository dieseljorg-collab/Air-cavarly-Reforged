extends SceneTree
## Hot LZ dust-offs: godot --headless --path . --script res://tests/hot_lz_test.gd
## 1. A "troops in contact" call: the unit and its wounded, the enemy line 210-290 m out on one
##    side (walked in until they can see the LZ; holding, facing it), a sniper on high ground and an RPG team further out; the
##    9-line says where the enemy is; HUD marks the hot LZ and the enemy line.
## 2. Coming in: the unit says where to come in from, waves the aircraft off while the enemy line
##    is shooting, and calls it in once their heads are down.
## 3. The door gunners put the enemy at the LZ (and snipers) first, and rest less on the LZ.
## 4. The enemy line shoots at an aircraft sitting on the LZ from rifle range (a plain insurgent
##    that far off does not).
## 5. Sitting there: the enemy push in after PUSH_AFTER s, more come after REINFORCE_AFTER s.
## 6. Loaded and flown to the pad: saved, counted as a hot LZ dust-off, crew back to normal.
## 7. Mission Danger Close sets it all up.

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


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _main() -> void:
	preload("res://tests/sample_missions.gd").add()
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	med = world.get_node("Medevac")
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
	_check("some random calls are hot (%d %%)" % int(MedevacDirector.HOT_CHANCE * 100.0), MedevacDirector.HOT_CHANCE > 0.0 and MedevacDirector.HOT_CHANCE < 1.0)

	# 1. the call
	var spot := Vector2(1280, 515)
	med.rng.seed = 3
	var site := med.start_event("hot", spot, {"sniper": true, "rpg_team": true, "seed": 11})
	var hot := site.hot
	print("  " + site.nine_line())
	_check("a hot call has its enemy (HotLz)", hot != null and site.kind == "hot")
	_check("9-line: troops in contact, where the enemy is, hot LZ", has.call("TROOPS IN CONTACT") and has.call("LZ HOT") and has.call(" M,"))
	var line_ok := not hot.contact.is_empty()
	for m in hot.contact:
		var d := _flat(m.pos, site.at)
		var side := Vector3(m.pos.x - site.at.x, 0, m.pos.z - site.at.z).normalized().dot(hot.sector)
		line_ok = line_ok and m.team == SoldierBrain.ENEMY and m.has_meta("lz_threat") and d > 105.0 and d < 340.0 and side > 0.7 and m.holds_post
	_check("enemy line of %d, %.0f m out on the %s side, holding" % [hot.contact.size(), _flat(hot.enemy_at, site.at), RadioCalls._compass_word(hot.sector)], line_ok)
	var sn := hot.sniper
	_check("sniper on high ground %.0f m away (%.0f m above the LZ)" % [_flat(sn.pos, site.at) if sn else 0.0, sn.pos.y - site.at.y if sn else 0.0],
		sn != null and sn.perch and sn.heli_hunter == "sniper" and _flat(sn.pos, site.at) > 200.0)
	_check("RPG team (gunner + loader) waiting %.0f m out" % (_flat(hot.rpg_team[0].pos, site.at) if hot.rpg_team.size() > 0 else 0.0),
		hot.rpg_team.size() == 2 and hot.rpg_team[0].buddy == hot.rpg_team[1] and _flat(hot.rpg_team[0].pos, site.at) > HotLz.RPG_FROM.x - 20.0)
	var in_hunters := 0
	for t: Dictionary in battle.hunters.teams:
		for m in t["members"]:
			if m == sn or hot.rpg_team.has(m):
				in_hunters += 1
	_check("sniper and RPG team hunt helicopters (HeliHunters)", in_hunters == 3)
	var marks := site.hud_marks()
	var labels := marks.map(func(k: Dictionary) -> String: return k["label"])
	print("  HUD: ", labels)
	_check("HUD: the hot LZ with its clock and the enemy line", marks.size() == 2 and String(labels[0]).begins_with("HOT LZ") and String(labels[1]).begins_with("ENEMY"))

	# 2. coming in
	said.clear()
	heli.fm.reset(site.at + Vector3(0, 80, 1500))
	heli.fm.on_ground = false
	heli.global_position = heli.fm.pos
	site.step(DT)
	_check("talked in: enemy side and which way to come in", has.call("LZ IS HOT") and has.call("COME IN FROM THE %s" % RadioCalls._compass_word(-hot.sector)))
	heli.fm.reset(site.at + Vector3(0, 80, 600))
	heli.fm.on_ground = false
	heli.global_position = heli.fm.pos
	site.step(DT)
	_check("waved off while the enemy line is shooting (heat %d)" % hot.heat(), hot.heat() >= HotLz.TOO_HOT and has.call("WAVE OFF"))
	for m in hot.contact:
		m.suppress(1.0)
	site.step(DT)
	_check("heads down: called in (heat %d)" % hot.heat(), hot.heat() < HotLz.TOO_HOT and has.call("COME IN NOW"))

	# 3. the door gunners
	var crew: CrewGunners = heli.guns.crew
	var pri := {}
	for t: Dictionary in crew.targets.call():
		pri[t["key"]] = float(t["priority"])
	var plain := -INF
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s.fighting() and not s.has_meta("lz_threat") and s.heli_hunter == "" and s.role == "rifleman" and pri.has("s%d" % s.id):
			plain = pri["s%d" % s.id]
			break
	var rifle_at_lz := -INF
	for m in hot.contact:
		if m.role == "rifleman":
			rifle_at_lz = pri.get("s%d" % m.id, -INF)
			break
	_check("crew: a rifleman at the LZ comes before one elsewhere (%.0f vs %.0f)" % [rifle_at_lz, plain], rifle_at_lz >= plain + HotLz.CREW_PRIORITY - 1.0)
	_check("crew: the sniper comes first (%.0f)" % pri.get("s%d" % sn.id, -INF), pri.get("s%d" % sn.id, -INF) >= 120.0 + HotLz.CREW_PRIORITY)

	# 4. the enemy line shoots at an aircraft on the ground from rifle range
	var aa := EnemyAntiAir.new(7)
	var lz_man: SoldierBrain = null
	var aim := site.at + Vector3(0, 2.0, 0)
	var sighted := 0
	for m in hot.contact:
		if CombatMath.has_los(m.pos + Vector3(0, 1.6, 0), aim, battle.obstacles):
			sighted += 1
			if lz_man == null and m.role != "rpg":
				lz_man = m
	_check("%d of %d in the enemy line can see the LZ" % [sighted, hot.contact.size()], sighted * 2 > hot.contact.size())
	if lz_man == null:
		lz_man = hot.contact[0]
	lz_man.suppression = 0.0
	lz_man.target = null
	var probe := SoldierBrain.new(9999, SoldierBrain.ENEMY, lz_man.pos + Vector3(2, 0, 2))
	probe.set_role("rifleman")
	var n_lz := 0
	var n_plain := 0
	for i in 600:
		for shot in aa.update(DT, [lz_man, probe], aim, Vector3.ZERO, false, [] as Array[AABB]):
			if shot["shooter"] == lz_man:
				n_lz += 1
			else:
				n_plain += 1
	_check("on the LZ: the enemy line fires at it from %.0f m (%d rounds), a plain insurgent there doesn't (%d)" % [lz_man.pos.distance_to(aim), n_lz, n_plain], n_lz > 0 and n_plain == 0)

	# 5. sitting on the LZ
	for m in hot.contact:
		m.suppression = 0.0
	var rest0 := crew.rest
	said.clear()
	var land := site.at + Vector3(-25, 0, -20) - hot.sector * 20.0
	land.y = battle.ground_y(land)
	heli.fm.reset(land)
	heli.global_position = heli.fm.pos
	_run(1.0)
	_check("down on the LZ: the unit says where the fire comes from", has.call("TAKING FIRE FROM THE"))
	_check("crew rest %.1f-%.1f s between bursts on the LZ (was %.1f-%.1f)" % [crew.rest.x, crew.rest.y, rest0.x, rest0.y], is_equal_approx(crew.rest.x, rest0.x * HotLz.CREW_REST))
	var d0 := 0.0
	var alive0 := 0
	for m in hot.contact:
		if m.fighting():
			d0 += _flat(m.guard_post, site.at)
			alive0 += 1
	var t_load := _run(HotLz.PUSH_AFTER + 1.0, func() -> bool: return hot.pushed)
	var d1 := 0.0
	var alive1 := 0
	for m in hot.contact:
		if m.fighting() and not m.fled:
			d1 += _flat(m.guard_post, site.at)
			alive1 += 1
	print("  loaded %s after %.0f s on the ground: %s" % [str(site.waiting()), hot.ground_time, ""])
	_check("after %.0f s they push in (posts %.0f m -> %.0f m out)" % [hot.ground_time, d0 / maxf(1, alive0), d1 / maxf(1, alive1)],
		hot.pushed and (alive1 == 0 or d1 / maxf(1, alive1) < minf(d0 / maxf(1, alive0) - 15.0, HotLz.PUSH_TO + 40.0)) and has.call("PUSHING IN"))
	_run(HotLz.REINFORCE_AFTER - HotLz.PUSH_AFTER + 1.0, func() -> bool: return hot.reinforced)
	_check("after %.0f s more of them come (%d)" % [hot.ground_time, hot.reinforcements.size()], hot.reinforced and hot.reinforcements.size() == HotLz.REINFORCE_ROLES.size() and has.call("MORE OF THEM"))
	var hm := hot.hud_marks()
	_check("the enemy line's mark follows them (%s)" % (hm[0]["label"] if hm.size() > 0 else "-"), hm.size() == 1 or hot.heat() == 0)

	# 6. loaded and away
	_run(120.0, func() -> bool: return site.waiting()[0] == 0)
	var w := site.waiting()
	_check("the wounded are aboard (%d)" % w[1], w[0] == 0 and w[1] > 0)
	heli.fm.reset(Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y))
	heli.global_position = heli.fm.pos
	_run(2.0)
	_check("lifting off puts the crew back to normal (%.1f s)" % crew.rest.x, is_equal_approx(crew.rest.x, rest0.x))
	_check("on the pad: delivered (%d saved, %d lost), %.0f s on the LZ in all" % [site.saved, site.lost, hot.total_ground], site.done and site.saved > 0)
	_check("counted as a hot LZ dust-off", int(battle.tally.get("hot lz dust-offs", 0)) == 1)
	world.queue_free()
	await process_frame

	# 7. the mission
	var md_def := MissionDefs.find("t_hot")
	_check("the mission exists with a hot call", not md_def.is_empty() and md_def["medevac"][0]["kind"] == "hot")
	MissionDirector.selected = "t_hot"
	var w2: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(w2)
	await process_frame
	var md: MissionDirector = w2.get_node("Mission")
	var ms: MedevacSite = md.medevac_sites[0] if md.medevac_sites.size() > 0 else null
	_check("the mission sets the hot LZ up: 3 wounded, enemy line of 6, sniper, RPG team",
		ms != null and ms.hot != null and ms.casualties.size() == 3 and ms.hot.contact.size() == 6 and ms.hot.sniper != null and ms.hot.rpg_team.size() == 2)
	if ms:
		_check("enemy to the north-east", RadioCalls._compass_word(ms.hot.sector) == "NORTH-EAST")
	var no_others := true
	var b2: Battlefield = w2.get_node("Battlefield")
	for s in b2.soldiers:
		if s.team == SoldierBrain.ENEMY and _flat(s.pos, ms.at) > 900.0:
			no_others = false
	_check("no other enemy on the map", no_others)
	w2.queue_free()
	MissionDirector.selected = ""
	await process_frame
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
