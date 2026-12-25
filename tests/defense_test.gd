extends SceneTree
## The Defense mode: godot --headless --path . --script res://tests/defense_test.gd
## 1. The plan: positions and roads lie where they should, and the map has them as landing zones.
## 2. The start: garrisons in their holes, the depot full, the map's orders arrive by air and road, what the player
##    brings (gun, ammunition, squad, team) gets to the position.
## 3. An attack on a manned position, and one on an empty road.
## `-- orders`, `-- hand` or `-- attack` runs one part only.
## `-- match` plays whole battles without the player instead and prints how they go (`-- match full`: with orders).

const SPEED := 20.0

var fails := 0
var w: Node3D
var dd: DefenseDirector
var heli: Helicopter


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["ok  " if ok else "FAIL", what, "  (%s)" % detail if detail != "" else ""])
	if not ok:
		fails += 1


func _main() -> void:
	seed(7)
	var args := OS.get_cmdline_user_args()
	Engine.physics_ticks_per_second = 600
	Engine.max_physics_steps_per_frame = 64
	Engine.time_scale = SPEED
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "uh60"
	GameSettings.wingmen = 0
	MissionDirector.selected = ""
	CampaignDirector.on = false
	MarineDirector.on = false
	DefenseDirector.on = true
	if "match" in args:
		await _match("full" in args)
		quit()
		return
	await _load()
	var all := not ("orders" in args or "hand" in args or "attack" in args)
	_plan()
	if all or "orders" in args:
		await _orders()
	if all or "hand" in args:
		await _by_hand()
	if all or "attack" in args:
		await _attack()
	DefenseDirector.on = false
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _load() -> void:
	if w:
		w.queue_free()
		await process_frame
	w = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	Battery_off()
	await process_frame
	await process_frame
	dd = w.get_node("Defense")
	heli = w.get_node("BlackHawk")
	paused = false
	for c in dd.layer.get_children():
		if c is DefenseMap:
			(c as DefenseMap).closed.emit()


func Battery_off() -> void:
	var b := root.get_node_or_null("Battery")
	if b:
		b.set_process(false)
	Engine.physics_ticks_per_second = 600
	Engine.time_scale = SPEED


## Up to `seconds` of the game's time, or until `done`.
func _until(done: Callable, seconds: float) -> bool:
	var t := dd.time
	while dd.time - t < seconds and not paused:
		if done.call():
			return true
		await physics_frame
	return done.call()


func _wait(seconds: float) -> void:
	await _until(func() -> bool: return false, seconds)


func _put(at: Vector3) -> void:
	heli.fm.reset(at, 0.0)
	heli.fm.pos.y = float(heli.fm.ground_height.call(at)) + heli.fm.pos.y - at.y


func _plan() -> void:
	_check("eight positions on three roads", dd.posts.size() == 8 and DefensePlan.roads.size() == 3)
	var names := {}
	for z: Dictionary in MapLayout.LANDING_ZONES:
		names[z["name"]] = true
	var all_there: bool = DefensePlan.positions.all(func(p: Dictionary) -> bool: return MapLayout.LANDING_ZONES.any(func(z: Dictionary) -> bool: return z["name"] == p["name"] and z["center"] == p["center"]))
	_check("they are landing zones, no name twice  (%d zones)" % MapLayout.LANDING_ZONES.size(), all_there and names.size() == MapLayout.LANDING_ZONES.size())
	var worst := 0.0
	var steep := 0.0
	for p in dd.posts:
		worst = maxf(worst, Vector2(p.center.x, p.center.z).distance_to(DefensePlan.at(p.road, p.along)))
		steep = maxf(steep, absf(p.spot(DefensePost.LANDING + Vector2(8, 0)).y - p.spot(DefensePost.LANDING - Vector2(8, 0)).y))
	_check("each lies by its road", worst < 250.0, "%.0f m" % worst)
	_check("and a helicopter can land there", steep < 3.0, "%.1f m over 16 m" % steep)
	var ends := true
	for r: String in DefensePlan.roads:
		ends = ends and DefensePlan.at(r, 1e9).distance_to(Vector2(2800, -1000)) < 900.0
	_check("every road ends in Fulda", ends)


func _orders() -> void:
	var held := dd.posts.filter(func(p: DefensePost) -> bool: return p.held())
	_check("three of them have a garrison", held.size() == 3, held[0].summary() if held.size() else "")
	_check("the depot is full", dd._depot.size() == DefenseDirector.DEPOT.size())
	_check("nobody attacks yet", dd.phase == "prepare" and dd.columns.is_empty() and w.get_node_or_null("AirStrike") == null)
	var p: DefensePost = dd.posts[1]
	_check("squad ordered", dd.order("squad", p) and dd.order("gun", p) and dd.order("tow", p))
	_check("all three helicopters fly", dd.lift.flights.size() == 3 and dd.why_not("ammo", p) == "ALL FLYING", str(dd.lift.flights.size()))
	_check("a Bradley sets off", dd.order("bradley", p) and dd.why_not("cobra", p) != "")
	_check("the C-130 too", dd.order("c130", dd.posts[2]))
	await _until(func() -> bool: return p.men.size() >= 8 and p.count("m102") > 0 and p.count("tow") > 0, 420.0)
	_check("the squad, the gun and the TOW are there", p.men.size() == 8 and p.count("m102") == 1 and p.count("tow") == 1, p.summary())
	await _until(func() -> bool: return dd.lift.ready_count() == 3, 420.0)
	_check("and the helicopters are ready again", dd.lift.ready_count() == 3, "%d" % dd.lift.ready_count())
	await _until(func() -> bool: return dd._road_jobs.is_empty(), 900.0)
	var m2 := p.guns.filter(func(v: VehicleBrain) -> bool: return v.kind == "m2")
	_check("the Bradley is there", m2.size() == 1 and _flat(m2[0].pos, p.center) < 160.0, "" if m2.is_empty() else "%.0f m" % _flat(m2[0].pos, p.center))
	var in_holes := p.men.filter(func(s: SoldierBrain) -> bool: return _flat(s.pos, s.guard_post) < 6.0).size()
	_check("the men are in their holes", in_holes >= 7, "%d of %d" % [in_holes, p.men.size()])
	var q: DefensePost = dd.posts[2]
	await _until(func() -> bool: return q.count("m102") > 0, 200.0)
	_check("the Hercules' gun is manned", q.count("m102") == 1, q.summary())
	_check("with ammunition", q.ammunition() != "", q.ammunition())


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _by_hand() -> void:
	var p: DefensePost = dd.posts[4]
	var gun: VehicleBrain = null
	for v in dd.pool.vehicles:
		if v.kind == "m102" and dd._depot.has(v.id):
			gun = v
	gun.pos = p.free_spot("m102")
	dd.pool.moved(gun)
	dd.sling.delivered.emit(gun, gun.pos, true)
	var box: VehicleBrain = null
	for v in dd.pool.vehicles:
		if v.kind == "stores" and dd._depot.has(v.id):
			box = v
	await _until(func() -> bool: return p.count("m102") == 1, 40.0)
	_check("a gun off the hook gets its crew", p.count("m102") == 1 and DefensePost.crewed(gun))
	var before := int(dd.pool.ground_fire.shells.get(gun.id, 0))
	box.pos = p.spot(Vector2(10, -20))
	dd.pool.moved(box)
	dd.sling.delivered.emit(box, box.pos, true)
	await _wait(45.0)
	_check("ammunition gives it more shells", int(dd.pool.ground_fire.shells.get(gun.id, 0)) > before, "%d, then %d" % [before, int(dd.pool.ground_fire.shells.get(gun.id, 0))])
	_check("the pallet is back at the depot", box.pos.distance_to(box.home) < 1.0 and Vector2(box.pos.x, box.pos.z).length() < 300.0)
	await _wait(30.0)
	_check("and there is another gun", dd.pool.vehicles.filter(func(v: VehicleBrain) -> bool: return v.kind == "m102" and dd._depot.has(v.id)).size() == 2)
	# a team in the cabin
	_put(Vector3.ZERO)
	await _wait(1.0)
	dd.next_team()
	_check("a TOW team gets in", dd.team == "tow" and heli.cargo_kg > 0.0, dd.team)
	_put(p.spot(DefensePost.LANDING))
	await _wait(8.0)
	_check("and out at the position", dd.team == "" and p.count("tow") == 1 and heli.cargo_kg == 0.0, p.summary())
	# the squad
	_put(Vector3.ZERO)
	heli.set_cabin_doors(true)
	await _until(func() -> bool: return dd.battle.aboard() >= 8, 60.0)
	_check("the squad is aboard", dd.battle.aboard() >= 8, "%d" % dd.battle.aboard())
	_put(p.spot(DefensePost.LANDING))
	await _wait(1.0)
	dd.battle.request_drop()
	await _until(func() -> bool: return dd.battle.aboard() == 0, 60.0)
	await _wait(4.0)
	_check("nobody digs in while the helicopter stands there", p.men.is_empty())
	_put(Vector3.ZERO)
	heli.fm.pos.y += 80.0
	await _until(func() -> bool: return p.men.size() >= 8, 20.0)
	_check("a squad left there digs in", p.men.size() >= 8, "%d men" % p.men.size())
	_put(Vector3.ZERO)
	await _wait(8.0)
	_check("and a new one can be asked for", dd.battle.request_troops(8) > 0 or dd.battle.free_seats() < 11, "%d free seats" % dd.battle.free_seats())


func _attack() -> void:
	dd.next_road = "north"
	dd.side_road = ""
	dd.start_now()
	await _until(func() -> bool: return dd.phase == "wave", 10.0)
	_check("the attack begins", dd.phase == "wave" and dd.columns.size() == 1 and dd.columns[0].living().size() == 4)
	_check("with aircraft", dd.soviet.running())
	var rasdorf: DefensePost = dd.posts[0]
	await _until(func() -> bool: return dd.columns[0].state == "fight" or rasdorf.lost, 260.0)
	_check("they reach the first position", dd.columns[0].state == "fight" or rasdorf.lost, dd.columns[0].state)
	var men := dd.columns[0].men
	_check("as Soviet soldiers", men.all(func(s: SoldierBrain) -> bool: return s.regular and s.team == SoldierBrain.ENEMY), "%d men" % men.size())
	await _until(func() -> bool: return dd.phase != "wave", 600.0)
	_check("the wave ends", dd.phase == "lull", dd.phase)
	_check("and the next road is told", dd.next_road != "" and dd.time_left > 200.0, dd.next_road)
	await _wait(130.0)
	_check("those left have gone home", dd.columns.all(func(c: SovietColumn) -> bool: return c.state == "gone" or c.living().is_empty()),
		str(dd.columns.map(func(c: SovietColumn) -> String: return c.state)))
	# nobody on the road: straight into Fulda
	for p in dd.posts:
		p.fall()
	dd.start_now()
	await _until(func() -> bool: return dd.phase in ["won", "lost"], 700.0)
	_check("without defenders Fulda falls", dd.phase == "lost", dd.phase)
	await _wait(5.0)                   # (the end screen pauses the game)
	var end := dd.layer.get_children().filter(func(c: Node) -> bool: return c is DefenseEnd)
	_check("and the result is shown", end.size() == 1 and paused)
	paused = false


## `-- match 2`: only that one.
func args_number() -> int:
	for a in OS.get_cmdline_user_args():
		if a.is_valid_int():
			return a.to_int()
	return -1


# --- whole battles ----------------------------------------------------------------------------------------------
func _match(full: bool) -> void:
	var only := args_number()
	for n in ([only] if only >= 0 else range(3)):
		seed(100 + n)
		await _load()
		var said := 0
		var t0 := Time.get_ticks_msec()
		var last := ""
		var tick := -1
		while not dd.phase in ["won", "lost"] and dd.time < 4200.0:
			await physics_frame
			while said < dd.news.size():
				print("   %s  %s" % [MenuCanvas.clock(dd.news[said][0]), dd.news[said][1]])
				said += 1
			if last != dd.phase:
				last = dd.phase
				for p in dd.posts:
					print("      %-10s %-7s %s  [%s]" % [p.name, p.road, p.summary(), p.ammunition()])
			if int(dd.time / 30.0) != tick:
				tick = int(dd.time / 30.0)
				var say := ""
				for f in dd.lift.flights:
					say += " %s %s %s %s agl %.0f far %.0f t %.0f" % [f.craft[1], f.state, f.what, f.post.name, f.pilot.pos.y - float(dd.lift.ground.call(f.pilot.pos)), _flat(f.pilot.pos, f.to), f.t]
				for c in dd.columns:
					say += " COL %s %s %d veh %d men" % [c.road, c.state, c.living().size(), c.infantry()]
				print("     .. ", MenuCanvas.clock(dd.time), say, " away ", dd.lift.away.values().map(func(x: float) -> int: return int(x)))
			if full:
				_commander()
			else:
				dd.start_now()
		print("MATCH %d %s: %s at %s, wave %d, held %d, vehicles %d, aircraft %d, sent %d, real %d s, %d soldiers, %d vehicles" % [n, "full" if full else "bare", dd.phase, MenuCanvas.clock(dd.time),
			dd.wave + 1, dd.positions_held(), dd.stats["vehicles"], dd.stats["aircraft"], dd.stats["sent"], (Time.get_ticks_msec() - t0) / 1000, dd.battle.soldiers.size(), dd.pool.vehicles.size()])


## Somebody who only uses the map: the threatened road first.
func _commander() -> void:
	for road: String in [dd.then_road, dd.then_side, dd.next_road, dd.side_road, "north", "centre", "south"]:
		if road == "":
			continue
		for p: DefensePost in dd._road_posts(road):
			if p.lost:
				continue
			for what: String in ["tow", "squad", "stinger", "bradley", "gun", "c130", "vulcan"]:
				if p.coming < 3 and not (what in ["gun", "c130"] and p.count("m102") > 0) and not (what == "tow" and p.count("tow") >= 2) and not (what == "stinger" and p.count("stinger") > 0):
					dd.order(what, p)
	if dd.phase == "wave" and dd.time_left < 380.0:
		dd.order("cobra", dd.posts[0])
		dd.order("a10", dd.posts[0])
