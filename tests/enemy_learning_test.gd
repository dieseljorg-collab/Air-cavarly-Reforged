extends SceneTree
## The enemy learns from the player: godot --headless --path . --script res://tests/enemy_learning_test.gd
## 1. PlayerHabits: flights and landings become known, are forgotten, are saved.
## 2. Attacks look for weak spots (DefensePlan.adapted).
## 3. In a Defense battle: a team waits on the way and at a landing zone, holds its fire, springs, goes home.
## 4. A mission on the same map: the way of earlier flights is watched, its own landing zones are not.
## `-- habits` runs 1 and 2 only (no world), `-- battle` 3, `-- mission` 4.

const SPEED := 10.0

var fails := 0
var w: Node3D
var dd: DefenseDirector
var heli: Helicopter
var learn: EnemyLearning


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["ok  " if ok else "FAIL", what, "  (%s)" % detail if detail != "" else ""])
	if not ok:
		fails += 1


func _main() -> void:
	var args := OS.get_cmdline_user_args()
	if args.is_empty() or "habits" in args:
		_habits()
		_weak_spots()
	if args.is_empty() or "battle" in args:
		await _battle()
	if args.is_empty() or "mission" in args:
		await _mission()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


## Flies `h` along `way` at 50 m/s, `up` m high; `land`: stands at the end.
func _fly(h: PlayerHabits, way: Array, up := 60.0, land := true) -> void:
	for i in way.size() - 1:
		var a: Vector2 = way[i]
		var b: Vector2 = way[i + 1]
		var n := int(a.distance_to(b) / 25.0)
		for k in range(1, n + 1):
			h.step(0.5, a.lerp(b, k / float(n)), up, 50.0, false)
	if land:
		for k in 4:
			h.step(0.5, way[-1], 0.0, 0.0, true)


func _new() -> PlayerHabits:
	var h := PlayerHabits.new()
	h.bases = [[Vector2.ZERO, 2500.0]]
	return h


func _known(h: PlayerHabits, kind: String) -> bool:
	return h.noticed().any(func(x: Dictionary) -> bool: return x["kind"] == kind and x["known"])


func _seen(h: PlayerHabits, kind: String) -> bool:
	return h.noticed().any(func(x: Dictionary) -> bool: return x["kind"] == kind)


func _habits() -> void:
	var out := [Vector2.ZERO, Vector2(6000, 1000), Vector2(12000, -4000)]
	var back := out.duplicate()
	back.reverse()
	var north := [Vector2.ZERO, Vector2(2000, -9000), Vector2(12000, -4000)]
	var north_back := north.duplicate()
	north_back.reverse()
	var h := _new()
	_fly(h, out)
	_fly(h, back)
	_check("one trip there and back is nothing", h.legs.size() == 2 and h.noticed().is_empty(), "%d flights" % h.legs.size())
	_fly(h, out)
	_check("the third flight the same way is noticed", _seen(h, "route") and not _known(h, "route"))
	_check("the second landing at a place too", _seen(h, "landing") and not _known(h, "landing"))
	_fly(h, back)
	_check("after the fourth they wait there", _known(h, "route"))
	var r: Dictionary = h.noticed().filter(func(x: Dictionary) -> bool: return x["kind"] == "route")[0]
	var off := minf(Geometry2D.get_closest_point_to_segment(r["at"], out[0], out[1]).distance_to(r["at"]), Geometry2D.get_closest_point_to_segment(r["at"], out[1], out[2]).distance_to(r["at"]))
	_check("on the way itself, away from both ends", off < 60.0 and r["at"].distance_to(out[2]) >= PlayerHabits.NEAR_END - 1.0 and absf(float(r["up"]) - 60.0) < 1.0, "%.0f m beside it" % off)
	_fly(h, out)
	_check("the third landing: they wait there too", _known(h, "landing"))
	var saved: Variant = JSON.parse_string(JSON.stringify(h.to_data()))
	for i in 3:
		_fly(h, north_back)
		_fly(h, [Vector2.ZERO, Vector2(-3000, 5000), Vector2(-4000 - i * 900, 12000)])
	_check("another way and they forget the first", not h.noticed().any(func(x: Dictionary) -> bool: return x["kind"] == "route" and x["known"] and x["at"].y > -1500.0 and x["at"].x > 4000.0))
	# different ways to the same place
	h = _new()
	for i in 6:
		var goal := Vector2(12000, 9000)
		_fly(h, [Vector2.ZERO, goal + Vector2.from_angle(1.5 + i * 0.9) * 6000.0, goal])
		h.step(0.5, Vector2.ZERO, 0.0, 0.0, true)
	_check("six ways in from different sides are no habit", not _known(h, "route"))
	# without landing: a gunship out and back
	h = _new()
	for i in 2:
		_fly(h, out, 60.0, false)
		_fly(h, back, 60.0, false)
	_check("flights without a landing count each way", h.legs.size() == 4 and _known(h, "route"), "%d flights" % h.legs.size())
	_check("and are no landings", h.places.is_empty())
	# hovering with a load
	h = _new()
	_fly(h, out, 60.0, false)
	for i in 30:
		h.step(0.5, out[2], 20.0, 1.0, false)
	_check("a hover to set a load down is a landing, once", h.places.size() == 1 and float(h.places[0]["n"]) == 1.0)
	# from one battle to the next
	var again := _new()
	again.from_data(saved)
	_check("the next battle they remember half of it", again.legs.size() == 5 and not _known(again, "route") and not _known(again, "landing"))
	_fly(again, out)
	_fly(again, back)
	_fly(again, out)
	_check("and learn faster", _known(again, "route") and _known(again, "landing"))
	var t := Time.get_ticks_usec()
	for i in 24:
		_fly(again, [Vector2.ZERO, Vector2(9000, 9000 + i * 30), Vector2(20000, -9000)])
	_check("no flight list grows for ever", again.legs.size() == PlayerHabits.MAX_LEGS)
	t = Time.get_ticks_usec()
	again.noticed()
	var t_seen := Time.get_ticks_usec() - t
	_fly(again, [Vector2.ZERO, Vector2(9000, 9000), Vector2(20000, -9000)], 60.0, false)
	t = Time.get_ticks_usec()
	again._close()
	print("      closing a flight %.1f ms, a look %.1f ms" % [(Time.get_ticks_usec() - t) / 1000.0, t_seen / 1000.0])


func _weak_spots() -> void:
	var tanks: Dictionary = DefensePlan.WAVES[1]
	var none := DefensePlan.adapted(tanks, "X", 0, 0)
	var count := func(w: Dictionary, kinds: Array) -> int: return w["column"].filter(func(k: String) -> bool: return k in kinds).size()
	_check("no TOW: one more tank", count.call(none, DefensePlan.TANKS) == count.call(tanks, DefensePlan.TANKS) + 1 and none["column"].size() == tanks["column"].size(), none["why"])
	var hinds := func(p: Dictionary) -> int: return p["air"].reduce(func(n: int, a: Array) -> int: return n + (int(a[1]) if a[0] == "mi24v" else 0), 0)
	_check("one answer an attack", hinds.call(none) == hinds.call(tanks))
	var bare := DefensePlan.adapted(tanks, "X", 1, 0)
	_check("no Stingers: one more Hind", hinds.call(bare) == hinds.call(tanks) + 1 and bare["column"] == tanks["column"], bare["why"])
	var many := DefensePlan.adapted(tanks, "X", 3, 1)
	_check("many TOWs: more infantry and artillery", count.call(many, DefensePlan.CARRIERS) == count.call(tanks, DefensePlan.CARRIERS) + 1 and many["heavy"] and hinds.call(many) == hinds.call(tanks), many["why"])
	_check("a sound position gets the usual attack", DefensePlan.adapted(tanks, "X", 2, 1) == tanks)
	_check("scouts without a BMP", DefensePlan.adapted(DefensePlan.WAVES[0], "X", 0, 1)["column"].count("bmp1") == 1)


# --- in the game ------------------------------------------------------------------------------------------------
func _until(done: Callable, seconds: float) -> bool:
	var t := dd.time
	while dd.time - t < seconds:
		if done.call():
			return true
		await physics_frame
	return done.call()


func _put(at: Vector2, up: float, vel := Vector3.ZERO) -> void:
	var y := CombatMath.ground_y(at.x, at.y)
	heli.fm.reset(Vector3(at.x, y, at.y), 0.0)
	if up > 0.0:
		heli.fm.pos.y = y + up
		heli.fm.on_ground = false
	heli.fm.vel = vel


## Keeps the aircraft at `at`, `up` m high, for up to `seconds`.
func _hold(at: Vector2, up: float, done: Callable, seconds: float) -> bool:
	var t := dd.time
	while dd.time - t < seconds and not done.call():
		_put(at, up)
		await physics_frame
	return done.call()


func _battle() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerHabits.path("germany")))
	seed(5)
	Engine.max_physics_steps_per_frame = 64
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "uh60"
	GameSettings.wingmen = 0
	MissionDirector.selected = ""
	CampaignDirector.on = false
	MarineDirector.on = false
	DefenseDirector.on = true
	w = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	var b := root.get_node_or_null("Battery")
	if b:
		b.set_process(false)
	Engine.physics_ticks_per_second = 600
	Engine.time_scale = SPEED
	await process_frame
	await process_frame
	dd = w.get_node("Defense")
	heli = w.get_node("BlackHawk")
	for c in dd.layer.get_children():
		if c is DefenseMap:
			(c as DefenseMap).closed.emit()
	learn = dd.learning
	learn._rng.seed = 3
	var post: DefensePost = dd.posts[4]        # Wiesen
	var goal := Vector2(post.center.x, post.center.z)
	var way := [Vector2.ZERO, Vector2(5200, -900), goal]
	var back := way.duplicate()
	back.reverse()
	for i in 2:
		_fly(learn.habits, way)
		_fly(learn.habits, back)
	_fly(learn.habits, way)
	learn.habits.step(0.1, Vector2.ZERO, 0.0, 0.0, true)
	await _until(func() -> bool: return learn.told.size() >= 2, 20.0)
	_check("the radio says they noticed the way and the landing zone", learn.told.size() >= 2 and dd.news.any(func(n: Array) -> bool: return "THE WAY YOU FLY" in n[1]), str(dd.news.map(func(n: Array) -> String: return n[1])))
	_check("nobody waits before the first attack", learn.teams.is_empty())
	dd.next_road = "north"
	dd.start_now()
	await _until(func() -> bool: return learn.teams.size() > 0, 20.0)
	_check("in the first attack one team goes out", learn.teams.size() == 1)
	learn.limit = 2
	learn._next = 0.0
	await _until(func() -> bool: return learn.teams.size() > 1, 20.0)
	_check("then the second", learn.teams.size() == 2 and learn.teams[0]["kind"] != learn.teams[1]["kind"])
	await _until(func() -> bool: return false, 1.0)
	for t in learn.teams:
		var lead: SoldierBrain = t["men"][0]
		_check("%s: RPG, loader, machine gunner, all hidden" % t["kind"], lead.role == "rpg" and lead.buddy == t["men"][1] and t["men"].any(func(s: SoldierBrain) -> bool: return s.role == "machine_gunner")
			and t["men"].all(func(s: SoldierBrain) -> bool: return s.lies_in_wait and s.crouched and s.regular), "%.0f m from the place" % Vector2(t["at"].x, t["at"].z).distance_to(t["place"]))
	var rounds: Array = []
	dd.battle.shot.connect(func(_at: Vector3, _role: String, team: int) -> void:
		if team == SoldierBrain.ENEMY:
			rounds.append("gun"))
	dd.battle.rocket.connect(func(_at: Vector3, team: int) -> void:
		if team == SoldierBrain.ENEMY:
			rounds.append("rpg"))
	var route: Dictionary = learn.teams.filter(func(t: Dictionary) -> bool: return t["kind"] == "route")[0]
	var lz: Dictionary = learn.teams.filter(func(t: Dictionary) -> bool: return t["kind"] == "landing")[0]
	# 600 m off: they keep still
	var dir: Vector2 = (route["place"] - Vector2(route["at"].x, route["at"].z)).normalized()
	heli.fm.crashed = false
	await _hold(route["place"] + dir * 450.0, 90.0, func() -> bool: return route["sprung"], 6.0)
	_check("they hold their fire while he is far off", not route["sprung"] and rounds.is_empty(), "%d rounds, %d m, %s" % [rounds.size(), route["at"].distance_to(heli.fm.pos),
		str(route["men"].map(func(s: SoldierBrain) -> Array: return [s.state_name(), s.suppression, s.target != null]))])
	await _hold(route["place"], 60.0, func() -> bool: return route["sprung"], 6.0)
	_check("over the place the ambush is sprung", route["sprung"] and learn.stats["met"] == 1)
	await _hold(route["place"], 60.0, func() -> bool: return "rpg" in rounds and rounds.count("gun") > 10, 20.0)
	_check("with rifles, machine guns and the RPG", "rpg" in rounds and rounds.count("gun") > 10, "%d rounds, %d rockets" % [rounds.count("gun"), rounds.count("rpg")])
	for s: SoldierBrain in route["men"]:
		s.on_shot_at(s.pos + Vector3(5, 0, 0), true, 999.0)
		s.on_shot_at(s.pos + Vector3(5, 0, 0), true, 999.0)
	await _hold(route["place"], 60.0, func() -> bool: return route["beaten"], 6.0)
	_check("beaten", learn.stats["beaten"] == 1)
	# the landing zone
	rounds.clear()
	await _hold(lz["place"], 0.0, func() -> bool: return lz["sprung"], 8.0)
	_check("landing at the known zone springs the other", lz["sprung"])
	await _hold(lz["place"], 0.0, func() -> bool: return rounds.size() > 10, 25.0)
	_check("they shoot at the aircraft on the ground", rounds.size() > 10, "%d" % rounds.size())
	var men: Array = lz["men"].duplicate()
	learn.limit = 0
	await _hold(Vector2.ZERO, 0.0, func() -> bool: return learn.teams.is_empty(), 10.0)
	_check("once he is gone they go home", learn.teams.is_empty() and men.all(func(s: SoldierBrain) -> bool: return s.is_dead()))
	learn.limit = 2
	await _hold(Vector2.ZERO, 0.0, func() -> bool: return not learn.teams.is_empty(), 12.0)
	_check("not to the same place again at once", learn.teams.is_empty())
	# high up: the missile team
	_check("a team against a high flyer", learn.send({"kind": "route", "at": Vector2(5200, -900), "up": 260.0, "known": true}) and learn.teams[-1]["men"][0].manpads == "strela")
	w.queue_free()
	await process_frame
	_check("what they know is saved", FileAccess.file_exists(PlayerHabits.path("germany")))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerHabits.path("germany")))
	DefenseDirector.on = false


func _mission() -> void:
	var tann := GermanyMissions.TANN
	var badger := GermanyMissions.BADGER
	var known := _new()
	known.bases = [[tann, 2000.0]]
	var out := [tann, Vector2(30000, -12600), badger]
	var back := out.duplicate()
	back.reverse()
	for i in 6:
		_fly(known, out if i % 2 == 0 else back)
	for l in known.legs:
		l["w"] = float(l["w"]) / PlayerHabits.OLD        # as well known as if it had been today
	known.save("germany")
	DefenseDirector.on = false
	CampaignDirector.on = false
	MarineDirector.on = false
	Engine.time_scale = 1.0
	Engine.physics_ticks_per_second = 60
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	MissionDirector.selected = "stolen_maps"
	w = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	learn = w.get_node("Mission/EnemyLearning")
	for i in 900:
		await physics_frame
		if not learn.teams.is_empty():
			break
	_check("in a mission one team waits on the way he flew before", learn.teams.size() == 1 and learn.teams[0]["kind"] == "route")
	if not learn.teams.is_empty():
		var place: Vector2 = learn.teams[0]["place"]
		_check("away from its landing zones", place.distance_to(badger) > 2000.0 and place.distance_to(GermanyMissions.LYNX) > 2000.0 and place.distance_to(tann) > 2000.0, "%.0f m from LZ BADGER" % place.distance_to(badger))
	_check("and none at the landing zone itself", learn.targets().all(func(h: Dictionary) -> bool: return h["kind"] == "route"))
	MissionDirector.selected = ""
	w.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(PlayerHabits.path("germany")))
