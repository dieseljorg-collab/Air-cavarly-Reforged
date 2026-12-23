class_name MedevacDirector
extends Node
## Random medevac calls in free flight and the campaign (MedevacSite): now and then a patrol is
## ambushed out in the open or a convoy truck hits a roadside bomb on one of the roads, and the
## unit radios a 9-line for its wounded. In the campaign, a garrison holding a captured position
## that takes casualties calls for a medevac too. One random call at a time, and none while a
## CSAR is running; garrison calls come whenever there are wounded. Off in missions and co-op.

const FIRST := Vector2(240.0, 420.0)     # s before the first random call
const NEXT := Vector2(480.0, 840.0)      # s after one is over before the next
const RANGE := Vector2(1200.0, 3500.0)   # metres from the base
const CLEAR_OF_SITES := 420.0
const GARRISON_WAIT := 8.0               # s a garrison's wounded lie before they call
const GARRISON_SCAN := 2.0
const HOT_CHANCE := 0.3                  # share of random calls that are troops in contact (HotLz)
const CALLSIGNS := ["WARHORSE 2-3", "GATOR 1-6", "IRONHORSE 3-1", "BULLDOG 2-2", "SABRE 1-5", "TALON 4-1"]

var battle: Battlefield
var heli: Helicopter
var hud: RadioMarkHud
var site: MedevacSite                    # the current random call
var garrison_sites: Array[MedevacSite] = []
var next_t := 0.0
var rng := RandomNumberGenerator.new()
var count := 0
var garrisons := false                   # the campaign: garrisons call for their wounded
var _scan_t := 0.0
var _down_since := {}                    # wounded garrison soldier id -> time first seen down
var _time := 0.0


func setup(b: Battlefield, h: Helicopter, p_hud: RadioMarkHud, p_garrisons := false) -> void:
	battle = b
	heli = h
	hud = p_hud
	garrisons = p_garrisons
	rng.randomize()
	next_t = rng.randf_range(FIRST.x, FIRST.y)
	if hud:
		hud.sources.append(_marks)


func _marks() -> Array:
	var out := []
	for s in all_sites():
		out.append_array(s.hud_marks())
	return out


func all_sites() -> Array[MedevacSite]:
	var out: Array[MedevacSite] = []
	if site and is_instance_valid(site) and not site.done:
		out.append(site)
	for g in garrison_sites:
		if is_instance_valid(g) and not g.done:
			out.append(g)
	return out


func _physics_process(dt: float) -> void:
	if battle == null or get_tree().paused:
		return
	step(dt)


## One tick (tests call it directly; it also steps the sites).
func step(dt: float) -> void:
	_time += dt
	for s in all_sites():
		s.step(dt)
	if garrisons:
		_scan_t -= dt
		if _scan_t <= 0.0:
			_scan_t = GARRISON_SCAN
			_scan_garrisons()
	if site and is_instance_valid(site) and not site.done:
		return
	var csar := get_parent().get_node_or_null("CSAR") as CsarDirector if get_parent() else null
	if csar and csar.site and is_instance_valid(csar.site) and not csar.site.done:
		return
	next_t -= dt
	if next_t <= 0.0:
		start_event()


## A random call now: `kind` "patrol", "convoy" or "hot" (or "" for any) at `at` (or a fitting spot).
## `hot`: HotLz settings for a hot call, over the random ones.
func start_event(kind := "", at := Vector2.INF, hot := {}) -> MedevacSite:
	if kind == "":
		var r := rng.randf()
		kind = "hot" if r < HOT_CHANCE else "convoy" if r < HOT_CHANCE + 0.35 else "patrol"
	if at == Vector2.INF:
		at = pick_road_spot() if kind == "convoy" else pick_spot()
	if site and is_instance_valid(site) and site.done:
		site.queue_free()
	site = MedevacSite.new()
	site.name = "Medevac_%d" % count
	site.callsign = CALLSIGNS[count % CALLSIGNS.size()]
	site.group = "Medevac %d" % count
	count += 1
	add_child(site)
	site.set_physics_process(false)     # stepped from here
	if kind == "hot":
		site.hot_cfg = {"roles": HotLz.CONTACT_ROLES.slice(0, rng.randi_range(3, 5)), "sniper": rng.randf() < 0.7,
			"rpg_team": rng.randf() < 0.7}
		site.hot_cfg.merge(hot, true)
		site.setup(battle, heli, "hot", at, 6, rng.randi_range(2, 3), rng.randi_range(1, 2))
	elif kind == "convoy":
		var hurt := rng.randi_range(2, 3)
		site.setup(battle, heli, "convoy", at, 4, hurt, rng.randi_range(1, 2), 0 if rng.randf() < 0.5 else rng.randi_range(3, 4), 650.0)
	else:
		var hurt2 := rng.randi_range(1, 3)
		site.setup(battle, heli, "patrol", at, 6, hurt2, 1, rng.randi_range(0, 5), rng.randf_range(450.0, 700.0))
	site.finished.connect(func(_s: int, _l: int) -> void: next_t = rng.randf_range(NEXT.x, NEXT.y))
	return site


## Campaign: a garrison whose wounded have been lying a little while calls them in.
func _scan_garrisons() -> void:
	var taken := {}
	for g in all_sites():
		for s in g.casualties:
			taken[s.id] = true
	var by_site := {}
	for s in battle.soldiers:
		if not s.garrison and not s.wounded:
			continue
		var idx: int = battle._site_of.get(s.id, -1)
		if idx < 0 or s.team != SoldierBrain.FRIENDLY or not battle.group_of.get(s.id, "").begins_with("Garrison"):
			continue
		if not by_site.has(idx):
			by_site[idx] = {"hurt": [], "fit": []}
		if s.state == SoldierBrain.State.WOUNDED and not taken.has(s.id):
			if not _down_since.has(s.id):
				_down_since[s.id] = _time
			if _time - float(_down_since[s.id]) >= GARRISON_WAIT:
				by_site[idx]["hurt"].append(s)
		elif s.alive() and not s.wounded and s.garrison:
			by_site[idx]["fit"].append(s)
	for idx in by_site:
		var hurt: Array[SoldierBrain] = []
		hurt.assign(by_site[idx]["hurt"])
		if hurt.is_empty():
			continue
		var fit: Array[SoldierBrain] = []
		fit.assign(by_site[idx]["fit"])
		var g := MedevacSite.new()
		g.name = "Medevac_G%d" % count
		g.callsign = "%s GARRISON" % String(battle._site_names[idx]).to_upper()
		g.group = battle.group_of.get(hurt[0].id, "Garrison")
		count += 1
		add_child(g)
		g.set_physics_process(false)
		g.setup_existing(battle, heli, "garrison", hurt, fit, maxi(1, hurt.size() / 2))
		garrison_sites.append(g)
	garrison_sites = garrison_sites.filter(func(g: MedevacSite) -> bool: return is_instance_valid(g) and not g.done)


## Open ground in the province, away from the enemy positions and the villages.
func pick_spot() -> Vector2:
	for tries in 60:
		var a := rng.randf() * TAU
		var r := rng.randf_range(RANGE.x, RANGE.y)
		var p := MapLayout.FOB + Vector2(cos(a), sin(a)) * r
		if _usable(p):
			return p
	return Vector2(-1500, 600)


## A point on one of the roads (where a convoy would be), RANGE from the base.
func pick_road_spot() -> Vector2:
	for tries in 80:
		var road: Array = MapLayout.ROADS[rng.randi() % MapLayout.ROADS.size()]
		var i := rng.randi() % (road.size() - 1)
		var p: Vector2 = (road[i] as Vector2).lerp(road[i + 1], rng.randf())
		var d := p.distance_to(MapLayout.FOB)
		if d < RANGE.x or d > RANGE.y:
			continue
		if _usable(p):
			return p
	return pick_spot()


func _usable(p: Vector2) -> bool:
	if absf(p.x) > 5500.0 or absf(p.y) > 5500.0:
		return false
	if MapLayout.desert() and GulfLayout.near_fire(p):
		return false
	for s in MapLayout.SITES:
		if (s["center"] as Vector2).distance_to(p) < CLEAR_OF_SITES:
			return false
	for v in MapLayout.VILLAGES:
		if (v["center"] as Vector2).distance_to(p) < float(v["radius"]) + 150.0:
			return false
	var h := CombatMath.ground_y(p.x, p.y)
	if h <= Terrain.WATER_LEVEL + 0.5:
		return false
	var slope := absf(CombatMath.ground_y(p.x + 8.0, p.y) - h) + absf(CombatMath.ground_y(p.x, p.y + 8.0) - h)
	return slope <= 3.0
