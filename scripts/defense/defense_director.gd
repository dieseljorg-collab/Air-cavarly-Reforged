class_name DefenseDirector
extends Node3D
## DEFENSE: the Fulda Gap, autumn 1988. NATO has a quarter of an hour to get men, guns and ammunition to eight
## positions on the three roads to Fulda; then the Soviet Army attacks in three waves (DefensePlan.WAVES). Won when the
## third is over and no Soviet tank stands in Fulda.
##
## What comes to a position: a gun or ammunition on the player's hook (SlingOps) or out of the C-130 (CargoOps), the
## squad out of his cabin, a team he takes along (MENU > CREW > TAKE ALONG), and what he orders on the map
## (DefenseMap): two Black Hawks and a CH-53G (AlliedLift), the AI Hercules (Airlift), Bradleys by road, Cobras,
## A-10s, F-15s against their aircraft, Tornados against their guns, a photo Phantom that finds the corps artillery its targets. DefensePost keeps what stands where, SovietColumn drives an attack down a road, AirStrike flies for both sides.

signal over(won: bool)
signal phase_changed

## Chosen on the title screen before the world loads.
static var on := false

## Not in West Germany in 1988 (the player's choice of aircraft).
const NOT_HERE := ["gazelle", "gazelle_dg", "ah6", "mh6"]

const CREW_AFTER := 16.0             # s from setting a gun down until its crew is at it
const HAUL_REACH := 480.0            # m: from here the crew pulls in what a parachute let down
const HAUL_AFTER := 40.0
const RESTOCK := 45.0                # s until the depot has another one
const SQUAD_AFTER := 3.0             # s after the helicopter has gone the squad belongs to the position
const TEAMS := {"": "NOBODY", "tow": "TOW TEAM", "stinger": "STINGER TEAM", "ammo": "AMMUNITION"}
const TEAM_KG := 480.0
const TEAM_OUT := 4.0                # s on the ground until they are out
const BASE_RANGE := 260.0
const WALK_IN := 90.0                # m before its place a Bradley's section gets out and walks beside it
const ROAD_SPEED := 22.0             # m/s, a Bradley on its way from the west
const BARRAGE_EVERY := 170.0
## Aircraft that fight, by order: the AirStrike that flies them, how many and how far out they come.
const AIR := {"cobra": ["ah1f", 2, 5200.0], "a10": ["a10", 2, 9000.0], "f15": ["f15", 2, 9000.0], "tornado": ["tornado", 2, 11000.0], "rf4": ["rf4", 1, 9500.0]}
const WARM_UP := 3.0                 # s for the phone to load their model
## The corps artillery, far behind Fulda, fires at what the RF-4C photographed: shells, s until the first one and between them.
const CORPS := {"shells": 18, "after": 12.0, "gap": 0.8, "spread": 16.0, "blast": 20.0, "damage": 500.0, "clear_of_ours": 140.0}
const SEEN_FOR := 150.0              # s the photographed columns stay marked
const PHOTO_SPREAD := 9.0            # m the Soviet guns miss a photographed position by, instead of BLIND_SPREAD
const BLIND_SPREAD := 25.0
const BARRAGE_HEAVY := 140.0         # against a position full of missiles
const HOME_AREA := 2500.0            # m round the base: nobody waits there
const WHY_AFTER := 9.0               # s into an attack the radio says what they made of a weak position
const CHANGE_PLAN := 240.0           # s before an attack: later than this they no longer change its road
const BARRAGE_TOLD := 110.0          # when a prisoner has told them where to aim
const THEN_AFTER := 25.0             # s into an attack the radio says where the next one comes
const BY_ROAD := {"bradley": "m2", "leopard": "leo2", "marder": "marder", "gepard": "gepard", "m109": "m109"}
## The depot at Sickels: what a helicopter finds to lift, and the C-130 to load.
const DEPOT := [["stores", Vector2(-160, -29)], ["stores", Vector2(-157.5, -29)], ["stores", Vector2(-155, -29)],
	["stores", Vector2(-160, -26)], ["stores", Vector2(-157.5, -26)], ["stores", Vector2(-155, -26)],
	["m102", Vector2(-204, 12)], ["m102", Vector2(-204, 26)], ["m167", Vector2(-206, -16)], ["m167", Vector2(-206, -4)],
	["m198", Vector2(-206, 46)]]
## Every position and every town on the three roads (TownPost) has a few men from the first minute; the positions nearest
## the border an M113 with its section too. They are made when somebody comes near.
const FIRST_MEN := 4
const FIRST_SECTION := 4
const WAKE := 1400.0                 # m from the player
const WAKE_COLUMN := 1500.0          # m down the road from a column
const SLEEP := 2000.0                # a town with nobody this near
const HELD_UP := 15.0                # s a town the column starts behind has cost it
const HELD_UP_MOST := 45.0

var heli: Helicopter
var battle: Battlefield
var pool: MotorPool
var controls: TouchControls
var layer: CanvasLayer
var audio: GameAudio
var enemy_guns: AirDefense           # the enemy's air defence; it gets our aircraft as targets
var stingers: AirDefense             # and ours
var cargo: CargoOps
var sling: SlingOps
var airlift: Airlift
var learning: EnemyLearning          # the ways and landing zones the player uses too often
var lift: AlliedLift
var soviet: AirStrike
var nato: AirStrike                  # Cobras and A-10s
var fighters: AirStrike              # F-15s
var deep: AirStrike                  # Tornados
var photo: AirStrike                 # the RF-4C

var posts: Array[DefensePost] = []
var towns: Array[TownPost] = []      # the towns on the roads, held by a few men; not positions to supply
var columns: Array[SovietColumn] = []
var battery: Array[VehicleBrain] = []
var phase := "prepare"               # prepare, wave, lull, won, lost
var wave := -1                       # the one that runs or ran last
var time_left := DefensePlan.PREPARE
var time := 0.0                      # s since the start
var next_road := ""                  # where the next attack comes
var side_road := ""
var then_road := ""                  # and the one after the attack that runs, known from its start
var then_side := ""
var left := {}                       # what is left of DefensePlan.ORDERS
var marked: DefensePost              # the one the player chose on the map
var team := ""                       # who rides along (TEAMS)
var news: Array = []                 # [time, text], the latest last
var stats := {"vehicles": 0, "aircraft": 0, "sent": 0, "brought": 0}

var _arrivals: Array = []            # [seconds left, vehicle, post, pull in]
var _depot := {}                     # vehicle id -> its place at the depot
var _restock: Array = []             # [seconds left, kind, place]
var _back: Array = []                # [seconds left, pallet] used up, going back to the depot
var _road_jobs: Array = []           # what comes by road: {t, post, v, to, what, kind}
var _spare: Array[VehicleBrain] = []      # Soviet vehicles to use again
var _spare_guns: Array[VehicleBrain] = []
var _counted := {}                   # wrecks already in the stats
var _team_t := 0.0
var _squad_t := 0.0
var _slow := 0.0
var _wake_t := 0.0
var _ready_t := 3.0
var _models := {}                    # aircraft id -> its loaded model, kept for the next ones
var _barrage := 0.0
var photographed := {}               # DefensePost -> true: the Soviet guns know exactly where it is
var seen_until := 0.0                # `time` until our photos show where the columns are
var _corps: Array = []               # shells on their way: s left
var _overtime := 0.0
var _gates := 0.0                    # s left for a column that is past our last position
var _end_t := -1.0
var _warned := {}
var _attack := {}                    # the attack that runs, as they planned it (attack_plan)
## What a captured pilot has given away (Interrogation.knowledge), and for which attack they use it.
var betrayal := {}
var betrayed_wave := -1
var _rng := RandomNumberGenerator.new()


# --- before the world is built --------------------------------------------------------------------------------------
## The positions are landing and drop zones like the others: no trees there, and every cockpit can steer to them.
static func prepare_map() -> void:
	DefensePlan.load_ground()
	var zones: Array = []
	for p in DefensePlan.positions:
		zones.append({"name": p["name"], "center": p["center"]})
	var names := zones.map(func(z: Dictionary) -> String: return z["name"])
	MapLayout.LANDING_ZONES = zones + GermanyLayout.landing_zones.filter(func(z: Dictionary) -> bool: return z["name"] not in names)


static func configure_battle(b: Battlefield) -> void:
	for p in DefensePlan.positions:
		b.earthworks.append_array(DefensePost.earthworks(p))
	for t in DefensePlan.towns:
		b.earthworks.append_array(TownPost.earthworks(t))


# --- setting up -------------------------------------------------------------------------------------------------------
func setup(h: Helicopter, b: Battlefield, c: TouchControls, ui: CanvasLayer, a: GameAudio, enemy: AirDefense) -> void:
	heli = h
	battle = b
	pool = b.motor_pool
	controls = c
	layer = ui
	audio = a
	enemy_guns = enemy
	_rng.randomize()
	left = {}
	for k: String in DefensePlan.ORDERS:
		left[k] = int(DefensePlan.ORDERS[k]["count"])
	soviet = _strike("SovietAir", SoldierBrain.ENEMY)
	soviet.targets = _soviet_targets
	nato = _strike("NatoAir", SoldierBrain.FRIENDLY)
	nato.targets = _nato_targets
	fighters = _strike("NatoFighters", SoldierBrain.FRIENDLY)
	fighters.targets = func() -> Array: return []
	deep = _strike("NatoTornados", SoldierBrain.FRIENDLY)
	deep.targets = _deep_targets
	photo = _strike("NatoPhoto", SoldierBrain.FRIENDLY)
	photo.targets = func() -> Array: return []
	photo.photographed.connect(_our_photos)
	photo.lost.connect(func(_x: Helicopter) -> void: _news("THE RF-4C IS LOST"))
	soviet.photographed.connect(_their_photos)
	soviet.lost.connect(func(_x: Helicopter) -> void: stats["aircraft"] += 1)
	stingers = AirDefense.for_side(battle, soviet.live)
	add_child(stingers)
	soviet.prey = func() -> Array: return [heli] + battle.other_aircraft + nato_air()
	soviet.air_missiles = enemy_guns.missiles if enemy_guns else null
	fighters.prey = soviet.live
	fighters.air_missiles = stingers.missiles
	lift = AlliedLift.new()
	lift.name = "AlliedLift"
	add_child(lift)
	lift.setup(heli, battle, controls, audio, enemy_guns)
	lift.spare = _spare_gun
	lift.delivered.connect(_delivered_by_air)
	for i in DefensePlan.positions.size():
		var p := DefensePost.new(battle, i)
		p.rearm = stingers.missiles.logic.rearm
		posts.append(p)
		p.garrison(FIRST_MEN)
	for i in DefensePlan.towns.size():
		towns.append(TownPost.new(battle, i))
	for road: String in DefensePlan.roads:
		var first: DefensePost = _road_posts(road)[0]
		var carrier := first.add_gun("m113")
		for k in FIRST_SECTION:
			first.waiting.append([VehicleBrain.KINDS["m113"]["section"][k], carrier, k])
	for d: Array in DEPOT:
		_stock(d[0], d[1])
	if controls:
		for id in ["airlift"]:
			controls.hidden_buttons[id] = true
		controls.hidden_buttons.erase("defense_map")
		controls.action.connect(_on_action)
	learning = EnemyLearning.new()
	learning.name = "EnemyLearning"
	add_child(learning)
	learning.setup(heli, battle, [[Vector2.ZERO, HOME_AREA]])
	learning.said.connect(_news)
	learning.ok = _may_wait
	next_road = _choose_roads(0)[0]
	marked = _first_post(next_road)
	_news("PREPARE: THE FIRST ATTACK COMES ON THE %s" % DefensePlan.ROAD_NAMES[next_road])
	_team_label()


## The hook, the hold and the Hercules, once the world has them.
func attach(p_sling: SlingOps, p_cargo: CargoOps, p_airlift: Airlift) -> void:
	sling = p_sling
	cargo = p_cargo
	airlift = p_airlift
	sling.delivered.connect(_set_down)
	cargo.delivered.connect(_set_down)
	mark(marked)


func _strike(title: String, team_id: int) -> AirStrike:
	var s := AirStrike.new()
	s.name = title
	s.side = team_id
	s.battle = battle
	s.player = heli
	s.controls = controls
	s.audio = audio
	s.ground_height = heli.fm.ground_height
	s.friendly_aircraft = func() -> Array:
		return [heli] + battle.other_aircraft + nato_air() if team_id == SoldierBrain.ENEMY else []
	s.on_spawn = func(x: Helicopter) -> void:
		if audio == null:
			return
		audio.add_remote_aircraft(x)
		x.rockets.fired.connect(func(at: Vector3) -> void:
			audio.play_at(["s5_rocket_0", "s5_rocket_1"][randi() % 2], at, 0.0, randf_range(0.95, 1.05), false))
		x.missiles.fired.connect(func(at: Vector3) -> void: audio.play_at("hot_launch", at, 0.0, 0.9, false))
	add_child(s)
	return s


## Every NATO aeroplane and Cobra in the air.
func nato_air() -> Array:
	return nato.live() + fighters.live() + deep.live() + photo.live()


func _wing(what: String) -> AirStrike:
	return {"f15": fighters, "tornado": deep, "rf4": photo}.get(what, nato)


func _stock(kind: String, place: Vector2) -> void:
	var v := VehicleBrain.new(pool.vehicles.size(), SoldierBrain.FRIENDLY, kind, Vector3(place.x, CombatMath.ground_y(place.x, place.y), place.y), PI * 0.5)
	v.drill = true
	pool._add(v)
	_depot[v.id] = place


func _road_posts(road: String) -> Array:
	return DefensePlan.on_road(road).map(func(i: int) -> DefensePost: return posts[i])


## Every place somebody holds on `road`, positions and towns, from the border inwards.
func _road_places(road: String) -> Array:
	var out := _road_posts(road) + towns.filter(func(t: TownPost) -> bool: return t.road == road)
	out.sort_custom(func(a: DefensePost, b: DefensePost) -> bool: return a.along < b.along)
	return out


## Makes the men of a place somebody comes near, one a step, and lets those of a quiet town go again.
func _wake_places() -> void:
	var eye := heli.fm.pos
	for p: DefensePost in posts + towns:
		if p.lost or (p.waiting.is_empty() and not p.town):
			continue
		var d := Vector2(p.center.x - eye.x, p.center.z - eye.z).length()
		var near := d < WAKE
		var column := false
		for c in columns:
			if c.road == p.road and c.state in ["march", "fight", "form"] and absf(p.along - c.head) < WAKE_COLUMN:
				column = true
		if (near or column) and not p.waiting.is_empty():
			p.wake()
			return
		if p.town and d > SLEEP and not column:
			(p as TownPost).sleep()


## The one an attack on `road` meets first, or null: the way to Fulda is open.
func _first_post(road: String) -> DefensePost:
	for p: DefensePost in _road_posts(road):
		if not p.lost:
			return p
	return null


## Where attack `n` comes: the weakest road, more or less, and for the last one a second road.
func _choose_roads(n: int) -> Array:
	var roads: Array = DefensePlan.roads.keys()
	var hard := {}
	for r: String in roads:
		hard[r] = road_strength(r) + _rng.randf() * 1.5
	roads.sort_custom(func(a: String, b: String) -> bool: return hard[a] < hard[b])
	return [roads[0], roads[1] if DefensePlan.WAVES[n].has("side") else ""]


func _news(text: String, seconds := 5.0) -> void:
	for n: Array in news:                  # six pallets land one after the other: said once
		if n[1] == text and time - float(n[0]) < 40.0:
			return
	news.append([time, text])
	if controls:
		controls.show_message(text, seconds)


func _on_action(id: String) -> void:
	if id == "defense_map":
		open_map()
	elif id == "team":
		next_team()


func open_map() -> void:
	if phase in ["won", "lost"] or get_tree().paused:
		return
	controls.menu_open = false
	var m := DefenseMap.new()
	m.director = self
	layer.add_child(m)
	get_tree().paused = true
	m.closed.connect(func() -> void:
		get_tree().paused = false
		m.queue_free())


## The position the HUD leads to and the C-130 drops at.
func mark(p: DefensePost) -> void:
	marked = p
	if cargo and p:
		cargo.zone = {"name": p.name, "center": Vector2(p.center.x, p.center.z)}
		cargo._smoke_t = 0.0
		cargo._labels()


# --- orders -------------------------------------------------------------------------------------------------------------
## Why `what` cannot go to `p` now, or "".
func why_not(what: String, p: DefensePost) -> String:
	if p.lost and not AIR.has(what):
		return "POSITION LOST"
	if int(left[what]) <= 0:
		return "NONE LEFT"
	const KIND := {"squad": "man", "para": "man", "tow": "tow", "stinger": "stinger", "gun": "m102", "c130": "m102", "vulcan": "m167", "bradley": "m2", "leopard": "leo2", "marder": "marder", "gepard": "gepard", "m109": "m109"}
	if KIND.has(what) and not p.has_room(KIND[what], _coming(KIND[what], p)):
		return "FULL"
	match what:
		"cobra", "a10", "tornado", "rf4":
			if (_deep_targets() if what == "tornado" else _columns_out() if what == "rf4" else _nato_targets()).is_empty():
				return "NO TARGET YET"
		"f15":
			if phase != "wave":
				return "WHEN THEY ATTACK"
	if AIR.has(what) and _wing(what).running():
		return "ON THE WAY"
	if what in ["c130", "para"]:
		return "" if airlift and airlift.ready_planes() > 0 else "ALL FLYING"
	if DefensePlan.ORDERS[what]["by"][0] in ["uh60", "ch53"] and lift.free_craft(what) < 0:
		var t := lift.next_ready()
		return "ALL FLYING" if t < 0.0 else "READY IN " + MenuCanvas.clock(t)
	return ""


## How many of `kind` are on their way to `p`.
func _coming(kind: String, p: DefensePost) -> int:
	var n := 0
	for f in lift.flights:
		if f.post == p:
			n += int({"squad": 8, "tow": 1, "stinger": 1, "gun": 1, "vulcan": 1}.get(f.what, 0)) if kind == {"squad": "man", "gun": "m102", "vulcan": "m167"}.get(f.what, f.what) else 0
	if airlift and kind == "man":
		for f in airlift.flights:
			if f.para and f.zone["name"] == p.name:
				n += f.para.men.size() + f.para.out.size()
	for j: Dictionary in _road_jobs:
		n += int(j["post"] == p and j["v"] == null and (j["kind"] == kind or (j["kind"] in DefensePost.ON_TRACKS and kind in DefensePost.ON_TRACKS)))
	for a: Array in _arrivals:
		n += int(a[2] == p and (a[1] as VehicleBrain).kind == kind)
	if airlift and kind == "m102":
		for f in airlift.flights:
			n += int(f.zone["name"] == p.name and f.ops.hold.any(func(c: Dictionary) -> bool: return (c["v"] as VehicleBrain).kind == kind))
	return n


func order(what: String, p: DefensePost) -> bool:
	if why_not(what, p) != "":
		return false
	left[what] = int(left[what]) - 1
	stats["sent"] += 1
	match what:
		"bradley", "leopard", "marder", "gepard", "m109":
			var t := (DefensePlan.length(p.road) - p.along) / ROAD_SPEED + 20.0
			_road_jobs.append({"t": t, "post": p, "v": null, "to": Vector3.ZERO, "what": what, "kind": BY_ROAD[what]})
			p.coming += 1
			_news("%s ON THE ROAD TO %s, %s" % [DefensePlan.ORDERS[what]["name"], p.name, MenuCanvas.clock(t)], 3.0)
		"c130":
			airlift.send(4, {"name": p.name, "center": Vector2(p.center.x, p.center.z)})
		"para":
			_jump_in(p)
		"cobra", "a10", "f15", "tornado", "rf4":
			_order_air(what, p)
		_:
			lift.send(what, p)
	return true


const PARA_MEN := 12
const PARA_TIME := Airlift.ENTRY / (Airlift.CRUISE_KT / Airlift.KT) + 50.0      # s until they stand by their holes


## A stick of paratroopers comes down behind `p` and goes into its line.
func _jump_in(p: DefensePost) -> void:
	var at := p.center - p.toward * 90.0
	var f := airlift.send(Airlift.TROOPS, {"name": p.name, "center": Vector2(at.x, at.z)}, {"count": PARA_MEN, "quiet": true})
	_news("HERCULES WITH %d PARATROOPERS FOR %s, %s" % [PARA_MEN, p.name, MenuCanvas.clock(PARA_TIME)], 3.0)
	f.para.landed.connect(func(s: SoldierBrain) -> void:
		if s.alive() and s.state != SoldierBrain.State.WOUNDED and not p.lost and p.in_line() < DefensePost.MEN:
			p.take_man(s))


func _order_air(what: String, p: DefensePost) -> void:
	var wing := _wing(what)
	var from := _first_post(p.road)
	match what:
		"f15":
			wing.focus = p.center
			wing.heading = p.toward
		_:
			var prey: Array = _deep_targets() if what == "tornado" else _columns_out() if what == "rf4" else _nato_targets()
			wing.focus = wing.point(prey[0])
			var way := wing.focus - (from.center if from else heli.fm.pos)
			wing.heading = Vector3(way.x, 0, way.z).normalized() if Vector2(way.x, way.z).length() > 50.0 else Vector3(0.973, 0, 0.23)
	var a: Array = AIR[what]
	if not _models.has(a[0]):
		_models[a[0]] = null
		ResourceLoader.load_threaded_request(AircraftDef.by_id(a[0]).model_path)
	wing.launch(a[0], a[1], a[2], WARM_UP)
	match what:
		"f15": _news("TWO F-15 ON THEIR WAY TO %s" % p.name, 3.0)
		"rf4": _news("RF-4C INBOUND: OUR GUNS FIRE WHEN IT IS BACK WITH THE PHOTOS", 4.0)
		"tornado": _news("2 TORNADOS INBOUND TO %s" % ("THE SOVIET GUNS" if battery_left() > 0 else "THE COLUMN"), 3.0)
		_: _news("%s INBOUND" % DefensePlan.ORDERS[what]["name"], 3.0)


# --- photographs --------------------------------------------------------------------------------------------------------
## The RF-4C is away with them: the columns are on every map for a while, and the corps artillery fires at them.
func _our_photos(_kind: String, _at: Vector3) -> void:
	seen_until = time + SEEN_FOR
	if _columns_out().is_empty():
		_news("PHOTOS: NOBODY LEFT ON THE ROAD")
		return
	for i in int(CORPS["shells"]):
		_corps.append(float(CORPS["after"]) + i * float(CORPS["gap"]))
	_news("PHOTOS OF THE COLUMN: CORPS ARTILLERY FIRES, %d SECONDS" % int(CORPS["after"]))


## The player's own pictures (JetWeapons), with Soviet vehicles on them.
func player_photos(at: Vector3) -> void:
	_our_photos("", at)


func _their_photos(_kind: String, at: Vector3) -> void:
	var p := post_near(at)
	if p == null:
		return
	photographed[p] = true
	_barrage = minf(_barrage, 30.0)
	_news("THE SOVIETS HAVE PHOTOS OF %s: THEIR GUNS WILL HIT" % p.name if battery_left() > 0 else "THE SOVIETS HAVE PHOTOS OF %s" % p.name)


func _corps_fire(dt: float) -> void:
	for i in range(_corps.size() - 1, -1, -1):
		_corps[i] -= dt
		if _corps[i] > 0.0:
			continue
		_corps.remove_at(i)
		var prey: Array = _columns_out().filter(_clear_of_ours)
		if prey.is_empty():
			continue
		var v: VehicleBrain = prey[_rng.randi() % prey.size()]
		var r := float(CORPS["spread"])
		var to := v.pos + Vector3(_rng.randfn(0.0, r * 0.5), 0, _rng.randfn(0.0, r * 0.5))
		to.y = battle.ground_y(to)
		battle.blast_at(to, CORPS["blast"], CORPS["damage"], to + Vector3(-9000, 3000, 0), "friendly artillery")
		battle._spawn_blast(to + Vector3(0, 3, 0), 2.2, true)


## Nobody of ours near enough for our own shells.
func _clear_of_ours(v: VehicleBrain) -> bool:
	var r := float(CORPS["clear_of_ours"])
	if heli.fm.pos.distance_to(v.pos) < r:
		return false
	return (posts + towns).all(func(p: DefensePost) -> bool: return p.lost or p.empty() or Vector2(p.center.x - v.pos.x, p.center.z - v.pos.z).length() > r)


func _delivered_by_air(what: String, p: DefensePost, at: Vector3) -> void:
	if p.lost:
		return
	match what:
		"squad": p.add_men(8, at)
		"tow": p.add_gun("tow")
		"stinger": p.add_stinger()
		"ammo": p.resupply()
	_news("%s: %s HAS ARRIVED" % [p.name, DefensePlan.ORDERS[what]["name"]], 2.5)


## Tanks, Bradleys, Marders, Gepards and M109s come from Fulda. Nobody watches them the whole way: they turn up on the road behind the position.
func _drive_jobs(dt: float) -> void:
	for k in range(_road_jobs.size() - 1, -1, -1):
		var j: Dictionary = _road_jobs[k]
		var p: DefensePost = j["post"]
		j["t"] = float(j["t"]) - dt
		if j["v"] == null:
			if p.lost:
				p.coming -= 1
				left[j["what"]] += 1
				_road_jobs.remove_at(k)
			elif float(j["t"]) <= 0.0:
				var s := minf(p.along + 700.0, DefensePlan.length(p.road))
				var at := DefensePlan.at(p.road, s)
				var next := DefensePlan.at(p.road, s - 10.0) - at
				var v := pool.post(j["kind"], Vector3(at.x, 0, at.y), atan2(-next.x, -next.y), false)
				pool.man(v, ["rifleman", "machine_gunner"] + VehicleBrain.KINDS[v.kind].get("section", []), "%s %s" % [p.name, v.stat("name")])
				j["to"] = p.free_spot(v.kind)
				var pts: Array = []
				for q in DefensePlan.stretch(p.road, s - 15.0, p.along + 40.0):
					pts.append(Vector3(q.x, CombatMath.ground_y(q.x, q.y), q.y))
				pts.append(j["to"])
				v.drive_route(pts)
				j["v"] = v
				j["t"] = 190.0
				p.guns.append(v)
				p.first_load(v)
				p.coming -= 1
			continue
		var car: VehicleBrain = j["v"]
		# the last stretch its section walks beside it
		if not car.destroyed and not j.has("out") and Vector2(car.pos.x - j["to"].x, car.pos.z - j["to"].z).length() < WALK_IN:
			j["out"] = true
			car.speed_cap = FootEscort.WALKING
			p.section_out(car)
		if car.destroyed or car.arrived() or float(j["t"]) <= 0.0:
			car.stop()
			car.speed_cap = INF
			if not j.has("out") and not car.destroyed:
				p.section_out(car)
			car.home = car.pos
			_road_jobs.remove_at(k)
			if not car.destroyed:
				_news("%s: %s IN POSITION" % [p.name, car.stat("name")], 2.5)


# --- what the player brings ---------------------------------------------------------------------------------------------
func post_near(at: Vector3, reach := DefensePost.REACH) -> DefensePost:
	var best: DefensePost = null
	var bd := reach
	for p in posts:
		var d := Vector2(at.x - p.center.x, at.z - p.center.z).length()
		if d < bd and not p.lost:
			bd = d
			best = p
	return best


## Off a hook or out of a C-130, standing on the ground now.
func _set_down(v: VehicleBrain, at: Vector3, intact: bool) -> void:
	if not intact:
		return
	var near := post_near(at)
	var far := near if near else post_near(at, HAUL_REACH)
	if far == null:
		return                               # out in the country, or back at the base
	_arrivals.append([CREW_AFTER if near else HAUL_AFTER, v, far, near == null])
	if v.kind == "stores":
		_news("%s HAS THE AMMUNITION" % far.name, 3.0)
	else:
		_news("%s: %s" % [far.name, "THE CREW IS ON ITS WAY TO THE GUN" if near else "THEY ARE HAULING THE GUN IN"], 3.0)


func _crews(dt: float) -> void:
	for k in range(_arrivals.size() - 1, -1, -1):
		var a: Array = _arrivals[k]
		a[0] = float(a[0]) - dt
		if float(a[0]) > 0.0:
			continue
		_arrivals.remove_at(k)
		var v: VehicleBrain = a[1]
		var p: DefensePost = a[2]
		if v.destroyed or v.slung or p.lost or not v.occupants().is_empty():
			continue
		if v.kind == "stores":
			p.resupply()
			stats["brought"] += 1
			_back.append([20.0, v])
			_news("%s: %s" % [p.name, p.ammunition() if p.ammunition() != "" else "AMMUNITION HANDED OUT"], 3.0)
			continue
		if not DefensePost.SLOTS.has(v.kind):
			continue
		if a[3]:
			v.pos = p.free_spot(v.kind)
			pool.moved(v)
		v.heading = p.yaw()
		p.man_gun(v)
		stats["brought"] += 1
		if airlift:
			airlift._stock.erase(v)
		if _depot.has(v.id):
			_restock.append([RESTOCK, v.kind, _depot[v.id]])
			_depot.erase(v.id)
		_news("%s: %s READY TO FIRE" % [p.name, v.stat("name")], 3.0)
	for k in range(_restock.size() - 1, -1, -1):
		_restock[k][0] -= dt
		if _restock[k][0] <= 0.0:
			var r: Array = _restock.pop_at(k)
			_stock(r[1], r[2])
	for k in range(_back.size() - 1, -1, -1):
		_back[k][0] -= dt
		if _back[k][0] > 0.0:
			continue
		var v: VehicleBrain = _back.pop_at(k)[1]
		if v.slung or v.destroyed:
			continue
		if _depot.has(v.id):
			var place: Vector2 = _depot[v.id]
			v.pos = Vector3(place.x, CombatMath.ground_y(place.x, place.y), place.y)
			v.heading = PI * 0.5
			v.home = v.pos
			pool.moved(v)
		else:
			pool.put_away(v)                 # the Hercules brings the same pallets again
			v.home = Vector3.INF


## Our squad on the ground at a position, and the helicopter gone: they stay.
func _squad_stays(dt: float) -> void:
	var sq := battle.local_squad()
	if heli.is_landed() or sq == null or sq.boarding or sq.roping:
		_squad_t = 0.0
		return
	_squad_t += dt
	if _squad_t < SQUAD_AFTER:
		return
	_squad_t = 0.0
	var who := {}
	for s in battle.soldiers:
		if s.team != SoldierBrain.FRIENDLY or battle.squad_of.get(s.id, 0) != 0 or s.garrison or not s.alive() or not s.on_ground() \
				or s.state in [SoldierBrain.State.BOARD, SoldierBrain.State.MOUNT]:
			continue
		var p := post_near(s.pos)
		if p == null or not p.has_room("man") or Vector2(heli.fm.pos.x - s.pos.x, heli.fm.pos.z - s.pos.z).length() < 45.0:
			continue
		p.take_man(s)
		who[p] = int(who.get(p, 0)) + 1
	for p: DefensePost in who:
		stats["brought"] += 1
		_news("%s: %d MEN DIG IN" % [p.name, who[p]], 3.0)


func at_base() -> bool:
	return heli.is_landed() and Vector2(heli.fm.pos.x, heli.fm.pos.z).length() < BASE_RANGE


func can_carry_team() -> bool:
	return not heli.def.plane and not heli.def.seats.is_empty()


## MENU > CREW > TAKE ALONG, at the base: who else gets in.
func next_team() -> void:
	if not can_carry_team():
		return
	if not at_base():
		controls.show_message("LAND AT THE BASE TO TAKE A TEAM ALONG", 2.5)
		return
	var all := TEAMS.keys()
	set_team(all[(all.find(team) + 1) % all.size()])
	controls.show_message("TAKE ALONG: " + String(TEAMS[team]) + ("" if team == "" else ". LAND AT A POSITION AND THEY GET OUT"), 3.0)


func set_team(id: String) -> void:
	team = id
	_team_t = 0.0
	if not heli.def.plane:
		heli.cargo_kg = TEAM_KG if team != "" else 0.0
	_team_label()


func _team_label() -> void:
	if controls == null:
		return
	if can_carry_team():
		controls.hidden_buttons.erase("team")
	else:
		controls.hidden_buttons["team"] = true
		team = ""
	controls.labels["team"] = "TAKE ALONG: " + String(TEAMS[team])


func _team_out(dt: float) -> void:
	if team == "" or not heli.is_landed():
		_team_t = 0.0
		return
	var p := post_near(heli.fm.pos)
	if p == null:
		return
	if team != "ammo" and not p.has_room(team):
		if _team_t == 0.0:
			_team_t = 0.01
			controls.show_message("%s HAS NO ROOM FOR ANOTHER %s" % [p.name, TEAMS[team]], 3.0)
		return
	if _team_t == 0.0:
		heli.set_cabin_doors(true)
		controls.show_message("%s OUT: STAY ON THE GROUND" % TEAMS[team], 2.5)
	_team_t += dt
	if _team_t < TEAM_OUT:
		return
	var what := team
	set_team("")
	stats["brought"] += 1
	_delivered_by_air(what, p, heli.fm.pos + p.toward * 5.0)


# --- the attack -----------------------------------------------------------------------------------------------------------
func _spare_vehicle(kind: String) -> VehicleBrain:
	return _fetch(_spare, kind, SoldierBrain.ENEMY)


func _spare_gun(kind: String) -> VehicleBrain:
	var v := _fetch(_spare_guns, kind, SoldierBrain.FRIENDLY)
	v.drill = true
	return v


## One put away before, or an old wreck nobody looks at, or a new one.
func _fetch(from: Array[VehicleBrain], kind: String, side: int) -> VehicleBrain:
	var eye := heli.fm.pos
	for v in from:
		if v.kind != kind or not (v.slung or (v.destroyed and Vector2(v.pos.x - eye.x, v.pos.z - eye.z).length() > 1500.0)):
			continue
		pool.put_away(v)
		pool.restore(v)
		pool.ground_fire.forget(v)
		_counted.erase(v.id)
		v.slung = false
		v.drill = false
		(pool.views[v.id] as Node3D).visible = true
		return v
	var n := VehicleBrain.new(pool.vehicles.size(), side, kind, Vector3(0, -500, 0), 0.0)
	pool._add(n)
	from.append(n)
	return n


## No ambush within reach of a position that is manned: its men would find them. (Landing zones have their own rule.)
func _may_wait(at: Vector2) -> bool:
	return not (posts + towns).any(func(p: DefensePost) -> bool: return p.held() and at.distance_to(Vector2(p.center.x, p.center.z)) < 700.0)


## Attack `n` as they send it down `road`, after a look at what stands at its first position.
func attack_plan(n: int, road: String) -> Dictionary:
	var p := _first_post(road)
	var w: Dictionary = DefensePlan.WAVES[n]
	if p != null and p.held():
		w = DefensePlan.adapted(w, p.name, p.count_of(DefensePlan.ARMOUR_KILLERS), p.count("stinger") + p.count_of(DefensePlan.SKY_GUNS))
	return DefensePlan.informed(w, betrayal) if betrayed(n) else w


# --- what a prisoner gives away ---------------------------------------------------------------------------------------------
func betrayed(n: int) -> bool:
	return n == betrayed_wave and not betrayal.is_empty()


## For Captivity: the map they have found on him, and what he can answer.
func captive_facts() -> Dictionary:
	var p := _first_post(next_road)
	var at := p.name.capitalize() if p else "Fulda"
	var tow := p.count_of(DefensePlan.ARMOUR_KILLERS) if p else 0
	var sky := p.count("stinger") + p.count_of(DefensePlan.SKY_GUNS) if p else 0
	return {"photos": not photographed.is_empty(),
		"marks": posts.map(func(x: DefensePost) -> Array: return [Vector2(x.center.x, x.center.z), x.name, x.lost]),
		"truth": {"tank": "%s at %s, beside the road." % [_teams(tow), at] if tow > 0 else "There are none at %s yet." % at,
			"air": "%s at %s, behind the line." % [_teams(sky), at] if sky > 0 else "Nothing at %s. Only rifles." % at,
			"fly": "We come in %s, always the same way." % EnemyLearning.where(learning.favourite()["at"]).to_lower().capitalize().replace("Near", "near")},
		"lies": {"tank": "They were all sent south this morning." if tow > 0 else "A dozen of them, in every wood.",
			"air": "None. We have only machine guns." if sky > 0 else "Stingers behind every hedge.",
			"fly": "Far in the south, along the Rhon hills."},
		"results_title": "IN THE FIGHT NOW" if phase == "wave" and wave >= DefensePlan.WAVES.size() - 1 else "IN THE NEXT ATTACK",
		"results": betray}


static func _teams(n: int) -> String:
	return "One team" if n == 1 else "%s teams" % (["", "", "Two", "Three", "Four", "Five", "Six"][n] if n < 7 else str(n))


## They know: for the next attack, or for the last one that is running. Returns what comes of it, line by line.
func betray(know: Dictionary) -> Array:
	if phase in ["won", "lost"]:
		return []
	betrayal = know.duplicate()
	betrayed_wave = mini(wave + 1, DefensePlan.WAVES.size() - 1)
	var out := ["Their artillery aims exactly at your positions, and opens fire at once."]
	if phase == "wave" and betrayed_wave == wave:
		_attack = DefensePlan.informed(_attack, betrayal)
		_place_battery()
		_barrage = minf(_barrage, 20.0)
	else:
		# they look for the road where least stands in the way
		var easy := _weakest_road()
		var now := then_road if phase == "wave" else next_road
		if easy != now and (phase == "wave" or time_left > CHANGE_PLAN) and road_strength(easy) < road_strength(now) * 0.7:
			if phase == "wave":
				then_side = then_road if then_side != "" else ""
				then_road = easy
			else:
				side_road = next_road if side_road != "" else ""
				next_road = easy
				mark(_first_post(easy))
			out.append("They change their plan: the attack now comes on the %s, your weakest." % DefensePlan.ROAD_NAMES[easy].to_lower())
	if know.get("tank", false):
		out.append("Their guns fire at your anti-tank weapons first.")
	if know.get("air", false):
		out.append("One more Hind comes, and their jets go for your air defence first.")
	if know.get("fly", false):
		var place := learning.betray()
		out.append("An ambush waits %s, where you land or fly most." % EnemyLearning.where(place).to_lower().capitalize().replace("Near", "near"))
	_news("THEY HAVE YOUR MAP: EXPECT EXACT ARTILLERY", 6.0)
	return out


## What stands on a road, the first position counting most.
func road_strength(road: String) -> float:
	var sum := 0.0
	var weight := 1.0
	for p: DefensePost in _road_posts(road):
		if not p.lost:
			sum += p.strength() * weight
			weight = 0.4
	return sum


func _weakest_road() -> String:
	var roads: Array = DefensePlan.roads.keys()
	roads.sort_custom(func(a: String, b: String) -> bool: return road_strength(a) < road_strength(b))
	return roads[0]


## The next wave's vehicles and aircraft are made one at a time while it is quiet, so that nothing stutters when it comes.
func _make_ready(dt: float) -> void:
	if phase == "wave" or wave >= DefensePlan.WAVES.size() - 1:
		return
	_ready_t -= dt
	if _ready_t > 0.0:
		return
	_ready_t = 1.0
	var w := attack_plan(wave + 1, next_road)
	for a: Array in w["air"]:
		if not _models.has(a[0]):
			_models[a[0]] = null
			ResourceLoader.load_threaded_request(AircraftDef.by_id(a[0]).model_path)
			return
	for id: String in _models:
		var path := AircraftDef.by_id(id).model_path
		if _models[id] == null and ResourceLoader.load_threaded_get_status(path) == ResourceLoader.THREAD_LOAD_LOADED:
			_models[id] = ResourceLoader.load_threaded_get(path)
	var need := {}
	for kind: String in w["column"] + w.get("side", []) + (DefensePlan.BATTERY.map(func(b: Array) -> String: return b[0]) if w["guns"] and battery.is_empty() else []):
		need[kind] = int(need.get(kind, 0)) + 1
	for v in _spare:
		if v.slung and need.has(v.kind):
			need[v.kind] -= 1
	for kind: String in need:
		if need[kind] > 0:
			pool.put_away(_fetch(_spare, kind, SoldierBrain.ENEMY))
			return


func start_wave() -> void:
	wave += 1
	phase = "wave"
	_attack = attack_plan(wave, next_road)
	var w := _attack
	learning.limit = wave + 1
	learning.level = wave
	time_left = w["seconds"]
	_overtime = DefensePlan.OVERTIME
	_gates = DefensePlan.GATES
	_warned.clear()
	columns.clear()
	_send_column(next_road, w["column"], w["steps"])
	if w.has("side") and side_road != "":
		_send_column(side_road, w["side"], mini(int(w["steps"]), 2))
	var target := _first_post(next_road)
	soviet.focus = target.center if target else _fulda()
	soviet.heading = -target.toward if target else Vector3(-0.973, 0, -0.23)
	for a: Array in w["air"]:
		soviet.launch(a[0], a[1], a[2], a[3])
	if w["guns"]:
		_place_battery()
		_barrage = 8.0
	if betrayed(wave):
		_news("THEIR GUNS KNOW WHERE YOUR POSITIONS ARE", 4.0)
	_news("%s ON THE %s: %s" % [w["name"], DefensePlan.ROAD_NAMES[next_road], w["say"]], 7.0)
	then_road = ""
	then_side = ""
	if wave < DefensePlan.WAVES.size() - 1:
		var then := _choose_roads(wave + 1)
		then_road = then[0]
		then_side = then[1]
	phase_changed.emit()


func _send_column(road: String, kinds: Array, steps: int) -> void:
	var p := _first_post(road)
	var from := (p.along if p else DefensePlan.length(road) - 3000.0) - 2200.0
	var c := SovietColumn.new(battle, road, _road_places(road), steps, from)
	_overrun(c, from)
	c.form(kinds, _spare_vehicle)
	c.said.connect(func(text: String) -> void: _news(text, 5.0))
	c.taken.connect(func(it: DefensePost) -> void:
		if marked == it:
			var next := _first_post(it.road)
			if next:
				mark(next))
	columns.append(c)


## The towns the column starts behind have fallen by then, but each cost it time.
func _overrun(c: SovietColumn, from: float) -> void:
	var names := PackedStringArray()
	for t in towns:
		if t.road == c.road and not t.lost and t.along < from + 300.0:
			t.fall()
			names.append(t.name)
	if names.is_empty():
		return
	c.held_up = minf(names.size() * HELD_UP, HELD_UP_MOST)
	_news("%s HELD THEM UP AND %s LOST" % [names[0] if names.size() == 1 else "%d TOWNS ON THE %s" % [names.size(), DefensePlan.ROAD_NAMES[c.road]],
		"IS" if names.size() == 1 else "ARE"], 5.0)


func _fulda() -> Vector3:
	return Vector3(2850, CombatMath.ground_y(2850, -1000), -1000)


## The guns across the border come once and stay until somebody destroys them.
func _place_battery() -> void:
	if not battery.is_empty():
		return
	for b: Array in DefensePlan.BATTERY:
		var at: Vector2 = b[1]
		var v := _spare_vehicle(b[0])
		v.pos = Vector3(at.x, CombatMath.ground_y(at.x, at.y), at.y)
		v.heading = PI * 0.5
		pool.man(v, ["rifleman", "machine_gunner"], v.display_name())
		pool.moved(v)
		battery.append(v)


func battery_left() -> int:
	return battery.filter(func(v: VehicleBrain) -> bool: return not v.destroyed and VehicleBrain.KINDS[v.kind].has("artillery")).size()


func _shell(dt: float) -> void:
	_barrage -= dt
	if _barrage > 0.0 or battery_left() == 0:
		return
	var told := betrayed(wave)
	_barrage = BARRAGE_TOLD if told else BARRAGE_HEAVY if _attack.get("heavy", false) else BARRAGE_EVERY
	var c: SovietColumn = columns[0]
	var at := c.post
	if told and at and at.town:              # they know where the real defences are: not the houses, the position behind
		var next := _first_post(c.road)
		at = next if next and next.held() else at
	var exact: bool = photographed.has(at) or told
	if at == null or not (c.state == "march" or (exact and c.state == "fight")):
		return                               # not into their own men, unless they know just where to aim
	var r := PHOTO_SPREAD if exact else BLIND_SPREAD
	var aims := _aims(at)
	var k := 0
	for v in battery:
		if not v.destroyed and VehicleBrain.KINDS[v.kind].has("artillery"):
			pool.ground_fire.fire_mission(v, (aims[k % aims.size()] as Vector3) + Vector3(_rng.randf_range(-r, r), 0, _rng.randf_range(-r, r)))
			k += 1


## Where their guns aim at `p`: its middle, or what a prisoner has told them about.
func _aims(p: DefensePost) -> Array:
	var out: Array = []
	if betrayed(wave) and betrayal.get("tank", false):
		for v in p.guns:
			if v.kind in DefensePlan.ARMOUR_KILLERS:
				out.append(v.pos)
	return out if not out.is_empty() else [p.center]


func _soviet_targets() -> Array:
	var out: Array = []
	for c in columns:
		var at := c.post
		if at and at.town:                   # bombs are for the position behind it: a few men in houses are the column's work
			var next := _first_post(c.road)
			at = next if next and next.held() else at
		if at == null or at.lost:
			continue
		for v in at.guns:
			if DefensePost.crewed(v):
				if v.kind in DefensePlan.SKY_GUNS and betrayed(wave) and betrayal.get("air", false):
					out.push_front(v)
				else:
					out.append(v)
		if out.is_empty() and at.fit_men() > 0:
			out.append(at.center + (Vector3.ZERO if at.town else at.toward * DefensePost.FRONT))
	return out


func _nato_targets() -> Array:
	var out: Array = []
	for c in columns:
		out.append_array(c.living())
	if out.is_empty():
		out = battery.filter(func(v: VehicleBrain) -> bool: return not v.destroyed)
	return out


func _columns_out() -> Array:
	var out: Array = []
	for c in columns:
		if c.state != "gone" and c.state != "back":
			out.append_array(c.living())
	return out


## The guns behind the border first: nobody else gets there.
func _deep_targets() -> Array:
	var guns := battery.filter(func(v: VehicleBrain) -> bool: return not v.destroyed and VehicleBrain.KINDS[v.kind].has("artillery"))
	return guns if not guns.is_empty() else _columns_out()


func _roads_text(road: String, side: String) -> String:
	return "%s%s" % [DefensePlan.ROAD_NAMES[road], " AND " + DefensePlan.ROAD_NAMES[side] if side != "" else ""]


func _wave_step(dt: float) -> void:
	time_left -= dt
	if then_road != "" and not _warned.has("then") and time_left < float(DefensePlan.WAVES[wave]["seconds"]) - THEN_AFTER:
		_warned["then"] = true
		_news("INTELLIGENCE: THE ATTACK AFTER THIS ONE COMES ON THE %s" % _roads_text(then_road, then_side), 6.0)
	if _attack.has("why") and not _warned.has("why") and time_left < float(DefensePlan.WAVES[wave]["seconds"]) - WHY_AFTER:
		_warned["why"] = true
		_news("THEY SAW THE WEAK SPOT: " + String(_attack["why"]), 5.0)
	for c in columns:
		c.step(dt, heli.fm.pos)
		if c.reached_fulda:
			_finish(false)
			return
	if _attack.get("guns", false):
		_shell(dt)
	var fighting := columns.any(func(c: SovietColumn) -> bool: return c.in_contact() and not c.beaten())
	if time_left <= 0.0 and fighting and _overtime > 0.0:
		_overtime -= dt
		return
	if time_left <= 0.0 and _gates > 0.0 and columns.any(func(c: SovietColumn) -> bool: return c.at_the_gates()):
		_gates -= dt
		if not _warned.has("gates"):
			_warned["gates"] = true
			_news("STOP THE COLUMN BEFORE IT IS IN FULDA", 6.0)
		return
	var done := columns.all(func(c: SovietColumn) -> bool: return c.beaten() or c.over())
	if not done and time_left > 0.0:
		return
	if done and soviet.running() and time_left > 0.0:
		return                               # their aircraft are still about
	_end_wave()


func _end_wave() -> void:
	var beaten := columns.all(func(c: SovietColumn) -> bool: return c.beaten())
	for c in columns:
		c.turn_back()
	_count_losses()
	if betrayed(wave):                       # what he told them is old now
		betrayal = {}
		learning.forget_betrayal()
	_news("%s BEATEN" % DefensePlan.WAVES[wave]["name"] if beaten else "THE %s IS OVER" % DefensePlan.WAVES[wave]["name"], 5.0)
	if wave >= DefensePlan.WAVES.size() - 1:
		_finish(true)
		return
	phase = "lull"
	time_left = DefensePlan.LULL
	next_road = then_road
	side_road = then_side
	then_road = ""
	then_side = ""
	var target := _first_post(next_road)
	if marked == null or marked.lost or marked.road != next_road:
		mark(target)
	_news("NEXT ATTACK: " + _roads_text(next_road, side_road), 6.0)
	phase_changed.emit()


func _count_losses() -> void:
	for v in _spare:
		if v.destroyed and not _counted.has(v.id):
			_counted[v.id] = true
			stats["vehicles"] += 1


## One line on where they are or will be.
func threat() -> String:
	if phase == "wave":
		for c in columns:
			if c.in_contact():
				return "%s UNDER ATTACK" % c.post.name
		for c in columns:
			if c.state == "march":
				return "COLUMN %s" % ("HEADS FOR FULDA" if c.post == null else "HEADS FOR " + c.post.name)
		return "THEY ARE STOPPED"
	if phase in ["prepare", "lull"]:
		return "EXPECTED ON THE %s" % DefensePlan.ROAD_NAMES[next_road]
	return "%d OF %d POSITIONS HELD" % [positions_held(), posts.size()]


func towns_held() -> int:
	return towns.filter(func(t: TownPost) -> bool: return not t.lost).size()


func positions_held() -> int:
	return posts.filter(func(p: DefensePost) -> bool: return not p.lost).size()


func _finish(won: bool) -> void:
	phase = "won" if won else "lost"
	_count_losses()
	_news("FULDA HOLDS" if won else "SOVIET TANKS ARE IN FULDA", 6.0)
	_end_t = 4.0
	phase_changed.emit()


func start_now() -> void:
	if phase in ["prepare", "lull"]:
		time_left = minf(time_left, 5.0)


# --- every step ----------------------------------------------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if battle == null:
		return
	time += dt
	match phase:
		"prepare", "lull":
			time_left -= dt
			for t: float in [300.0, 120.0, 60.0]:
				if time_left < t and time_left > t - 5.0 and not _warned.has(t):
					_warned[t] = true
					_news("%d MINUTE%s UNTIL THE ATTACK ON THE %s" % [int(t / 60.0), "" if t < 90.0 else "S", DefensePlan.ROAD_NAMES[next_road]], 4.0)
			for c in columns:                # what is still on its way home
				if c.state == "back":
					c.step(dt, heli.fm.pos)
			if time_left <= 0.0:
				start_wave()
		"wave":
			_wave_step(dt)
		_:
			if _end_t > 0.0:
				_end_t -= dt
				if _end_t <= 0.0:
					over.emit(phase == "won")
	_corps_fire(dt)
	_crews(dt)
	_drive_jobs(dt)
	_make_ready(dt)
	_squad_stays(dt)
	_team_out(dt)
	_wake_t -= dt
	if _wake_t <= 0.0:
		_wake_t = 0.1
		_wake_places()
	_slow -= dt
	if _slow <= 0.0:
		_slow = 0.5
		for p: DefensePost in posts + towns:
			p.update()
		for j: Dictionary in _road_jobs:
			if j.has("out"):
				(j["post"] as DefensePost).walk_along()
		_count_losses()
		var seen: Array = [heli] + battle.other_aircraft + nato_air()
		if enemy_guns:
			enemy_guns.targets = seen
