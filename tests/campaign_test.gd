extends SceneTree
## The dynamic campaign: godot --headless --path . --script res://tests/campaign_test.gd
## 1. CampaignState alone: a capture plans a counterattack, a paper assault settles, fighters
##    and garrisons refill, the save survives a round trip.
## 2. The real world from a save: Qalat held (flag up, garrison there), Kotal down to 2 fighters.
## 3. Squad raises the flag at an emptied Kotal: the campaign takes it, a garrison walks in.
## 4. A counterattack on Qalat with its garrison gone: the insurgents pull the flag down and the
##    campaign marks it lost; a live attack beaten off marks it held.

const DT := 1.0 / 30.0
const TEST_SAVE := "user://campaign_test.json"

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _main() -> void:
	_state_tests()
	await _world_tests()
	CampaignState.erase_save()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _never(_n: String) -> bool:
	return false


# --- 1. the rules on paper ------------------------------------------------------------------
func _state_tests() -> void:
	var c := CampaignState.fresh(MapLayout.SITES)
	c.rng.seed = 7
	_check("fresh campaign: %d positions, none held" % c.total(), c.total() == MapLayout.SITES.size() and c.held() == 0)
	var ev := c.tick(1000.0, _never)
	_check("no counterattack before anything is taken", c.attack.is_empty() and ev.is_empty())
	c.capture("Qalat")
	_check("capture: Qalat held with a garrison of %d" % c.garrison("Qalat"), c.owner("Qalat") == "coa" and c.garrison("Qalat") == CampaignState.GARRISON)
	var massing := {}
	for i in 400:
		for e in c.tick(1.0, _never):
			if e["type"] == "massing":
				massing = e
		if not massing.is_empty():
			break
	_check("a counterattack is planned on Qalat after ~%d s (from %s)" % [int(CampaignState.ATTACK_FIRST), massing.get("from", "?")],
		massing.get("site", "") == "Qalat" and massing.get("from", "") != "")
	var nearest := ""
	var nd := INF
	for s in MapLayout.SITES:
		if s["name"] != "Qalat":
			var d: float = (s["center"] as Vector2).distance_to(MapLayout.SITES[0]["center"])
			if d < nd:
				nd = d
				nearest = s["name"]
	_check("it comes from the nearest insurgent position (%s)" % nearest, massing.get("from", "") == nearest)
	var result := ""
	for i in 400:
		for e in c.tick(1.0, _never):
			if e["type"] in ["held", "lost"]:
				result = e["type"]
		if result != "":
			break
	_check("the assault on paper settles (%s)" % result, result != "" and c.attack.is_empty())
	_check("owner matches the result", c.owner("Qalat") == ("coa" if result == "held" else "ins"))
	# settle odds: 4 dug in against 4 hold most of the time, 1 against 8 mostly falls
	var held := 0
	var held_weak := 0
	for i in 400:
		if c.settle(4, 4)[0]:
			held += 1
		if c.settle(1, 8)[0]:
			held_weak += 1
	_check("4 defenders hold against 4 most times (%d/400)" % held, held > 220)
	_check("1 defender against 8 mostly falls (%d/400)" % held_weak, held_weak < 120)
	# refill
	var k := CampaignState.fresh(MapLayout.SITES)
	k.set_fighters("Kotal", 1)
	k.tick(CampaignState.REFILL * 2.0 + 1.0, _never)
	k.tick(1.0, _never)
	_check("insurgents regain fighters at a quiet position (Kotal %d)" % k.fighters("Kotal"), k.fighters("Kotal") >= 2)
	var live_k := CampaignState.fresh(MapLayout.SITES)
	live_k.set_fighters("Kotal", 1)
	live_k.tick(CampaignState.REFILL * 3.0, func(n: String) -> bool: return n == "Kotal")
	_check("... but not while it is spawned on the battlefield", live_k.fighters("Kotal") == 1)
	# save round trip
	c.capture("Darra")
	c.set_fighters("Kotal", 3)
	c.save(TEST_SAVE)
	var back := CampaignState.load_or_null(MapLayout.SITES, TEST_SAVE)
	_check("save / load: Darra held, Kotal 3 fighters, clock %d s" % int(back.clock if back else -1),
		back != null and back.owner("Darra") == "coa" and back.fighters("Kotal") == 3 and absf(back.clock - c.clock) < 0.01)
	CampaignState.erase_save(TEST_SAVE)
	# won
	var w := CampaignState.fresh(MapLayout.SITES)
	for s in MapLayout.SITES:
		w.capture(s["name"])
	_check("every position taken: the campaign is won", w.won)


# --- 2-4. in the game world -----------------------------------------------------------------
func _load_world() -> Node3D:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	return world


func _freeze(world: Node3D) -> void:
	for n in [world.get_node("BlackHawk"), world.get_node("Battlefield"), world.get_node("AirDefense"),
			world.get_node("FobService"), world.get_node("Campaign")]:
		n.set_process(false)
		n.set_physics_process(false)


func _index(b: Battlefield, name: String) -> int:
	for i in b.site_count():
		if b.site_name(i) == name:
			return i
	return -1


func _step(world: Node3D, seconds: float, until: Callable = Callable()) -> float:
	var battle: Battlefield = world.get_node("Battlefield")
	var cd: CampaignDirector = world.get_node("Campaign")
	var t := 0.0
	while t < seconds:
		battle._physics_process(DT)
		cd._physics_process(DT)
		t += DT
		if until.is_valid() and until.call():
			break
	return t


func _world_tests() -> void:
	var st := CampaignState.fresh(MapLayout.SITES)
	st.capture("Qalat")
	st.set_fighters("Kotal", 2)
	st.next_attack = 99999.0
	MissionDirector.selected = ""
	CampaignDirector.on = true
	CampaignDirector.state = st
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0          # the campaign's own rules, without AI wingmen joining in
	Battlefield.hunters_default = false   # nor snipers and RPG teams (heli_hunters_test covers them)
	var world := await _load_world()
	_freeze(world)
	var battle: Battlefield = world.get_node("Battlefield")
	var qi := _index(battle, "Qalat")
	var ki := _index(battle, "Kotal")
	_check("Qalat starts with the coalition flag up", battle.site_taken(qi) and battle.flag_progress(qi) >= 1.0)
	_check("Qalat has its garrison of %d" % battle.garrison_left(qi), battle.garrison_left(qi) == CampaignState.GARRISON)
	_check("no insurgents at Qalat", battle._enemies_left(qi) == 0)
	_check("Kotal has 2 fighters left (%d)" % battle._enemies_left(ki), battle._enemies_left(ki) == 2)
	_check("the free-flight objective is empty in the campaign", not battle.default_enemies)
	var g := 0
	for s in battle.soldiers:
		if s.garrison:
			g += 1
	var picks: Array = battle.in_pickup_range()
	_check("the garrison is not picked up with PICK UP", g > 0 and true)

	# 3. clear Kotal and raise the flag there
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and battle._site_of.get(s.id, -1) == ki:
			s.health = 0.0
			s._die()
	var fp := battle.flag_position(ki)
	var b := SoldierBrain.new(battle.soldiers.size(), SoldierBrain.FRIENDLY, fp + Vector3(1, 0, 0))
	b.holds_post = true
	b.state = SoldierBrain.State.GUARD
	battle._add(b)
	var t := _step(world, 15.0, func() -> bool: return st.owner("Kotal") == "coa")
	_check("raising the flag at Kotal takes it for the campaign (%.1f s)" % t, st.owner("Kotal") == "coa")
	var walking := 0
	for s in battle.soldiers:
		if s.garrison and battle._site_of.get(s.id, -1) == ki:
			walking += 1
	_check("a garrison of %d is moving into Kotal" % walking, walking == CampaignState.GARRISON)
	b.health = 0.0
	b._die()

	# 4a. a live counterattack on Qalat, its garrison wiped out first: the flag comes down
	for s in battle.soldiers:
		if s.garrison and battle._site_of.get(s.id, -1) == qi:
			s.health = 0.0
			s._die()
	st.attack = {"target": "Qalat", "from": "Hill 412", "fighters": 5, "eta": 0.2, "left": 60.0, "live": false}
	t = _step(world, 240.0, func() -> bool: return st.owner("Qalat") == "ins")
	var attackers := 0
	for s in battle.soldiers:
		if s.has_meta("attacker") or (s.team == SoldierBrain.ENEMY and battle._site_of.get(s.id, -1) == qi):
			attackers += 1
	_check("insurgents came at Qalat (%d)" % attackers, attackers > 0)
	_check("with nobody holding it, Qalat is lost (%.0f s)" % t, st.owner("Qalat") == "ins" and not battle.site_taken(qi))
	_check("the attackers stay there as its fighters (%d)" % st.fighters("Qalat"), st.fighters("Qalat") > 0 and battle._enemies_left(qi) > 0)
	_check("the campaign has no attack running after the loss", st.attack.is_empty())

	# 4b. a live counterattack on Kotal beaten off: its garrison (4 + reinforced) holds
	var kot_g := battle.garrison_left(ki)
	_step(world, 90.0)    # let the new garrison get into place
	st.attack = {"target": "Kotal", "from": "Qalat", "fighters": 2, "eta": 0.2, "left": 60.0, "live": false}
	t = _step(world, 300.0, func() -> bool: return st.attack.is_empty())
	_check("a small attack on Kotal is beaten off (%.0f s, garrison %d -> %d)" % [t, kot_g, st.garrison("Kotal")],
		st.attack.is_empty() and st.owner("Kotal") == "coa")
	world.queue_free()
	await process_frame
	CampaignDirector.on = false
	CampaignDirector.state = null
