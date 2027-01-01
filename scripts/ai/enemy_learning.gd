class_name EnemyLearning
extends Node
## The enemy learns from the player (Defense mode and the missions on the Germany map): PlayerHabits keeps what they
## see of his flights, and where he always flies or lands they send a team that lies in wait: an RPG gunner with his
## loader, machine guns and riflemen, or a missile team where he always passes high up. They hold their fire until
## he is close, then all shoot at once. The radio says it when they have noticed something, before anybody waits there.
## A team goes home when the way is no longer used, and after its ambush.

signal said(text: String, seconds: float)

const LOOK := 0.25
const THINK := 2.0
const OUT_OF_SIGHT := 2500.0         # m from the player: nobody sees them come and go
const APART := 1500.0                # m between two teams, and round a place that had one
const AGAIN_AFTER := 420.0           # s until they try the same place again
const BETWEEN := 60.0                # s between two teams sent out
const HIGH := 170.0                  # m above the ground: out of reach of rifles and RPGs
const SPRING := 270.0                # m: this close they open fire
const SPRING_LANDED := 380.0
const SPRING_MISSILE := 1500.0
const FROM_WAY := Vector2(70.0, 170.0)       # m beside the way
const FROM_WAY_FAR := Vector2(150.0, 230.0)  # where houses or woods leave no room closer by
const FROM_WAY_HIGH := Vector2(150.0, 700.0)     # a missile team
const FROM_LANDING := Vector2(215.0, 290.0)  # m from a landing zone: outside the position round it
const TRIES := 8
const ROOM := 10.0                   # m without house, road or trees round the place
const TREES_WORTH := 40.0            # m of height a wood behind them is worth to them
## Who comes: the first man has the launcher, the second carries for him. More with each `level`.
const TEAM := ["rpg", "rifleman", "machine_gunner", "rifleman", "machine_gunner", "rifleman", "rifleman"]
const MISSILE_TEAM := ["rifleman", "rifleman", "machine_gunner", "rifleman", "rifleman", "rifleman", "rifleman"]
const FEWEST := 5

var habits := PlayerHabits.new()
var heli: Helicopter
var battle: Battlefield
var limit := 0                       # how many teams may be out at a time; 0: they only watch
var level := 0                       # 0..2: how big the teams are
var landings := true                 # they also wait at landing zones
var ok := Callable()                 # (Vector2) -> bool: places left alone
var hold_back := 0.0                 # s until the first team
## {men, at: Vector3, place: Vector2, known_at: the noticed point it belongs to, kind, high, sprung, beaten}
var teams: Array[Dictionary] = []
var stats := {"met": 0, "beaten": 0}
## What the radio has said: {at, kind, t}. For the map as well.
var told: Array[Dictionary] = []
var _spent: Array = []               # [place, time]
var _betrayed := {}                  # the place a captured pilot has told them about, like those of targets()
var _look := 0.0
var _think := 0.0
var _time := 0.0
var _next := 0.0
var _rng := RandomNumberGenerator.new()


func setup(h: Helicopter, b: Battlefield, bases: Array) -> void:
	heli = h
	battle = b
	habits.bases = bases
	habits.load_from(MapLayout.current)
	_rng.randomize()


func _exit_tree() -> void:
	_save()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED:      # the phone may end the game without a word
		_save()


func _save() -> void:
	if battle:
		habits.save(MapLayout.current)


func _physics_process(dt: float) -> void:
	if battle == null:
		return
	_time += dt
	_look += dt
	if _look >= LOOK:
		var fm := heli.fm
		if not fm.crashed:
			habits.step(_look, Vector2(fm.pos.x, fm.pos.z), fm.radar_alt_ft() / HeliFlightModel.FT, fm.vel.length(), heli.is_landed())
		_look = 0.0
		for t in teams:
			_watch(t)
	_think += dt
	if _think >= THINK:
		_think = 0.0
		_review()


## What they have noticed that is worth waiting for.
func targets() -> Array:
	return habits.noticed(ok).filter(func(h: Dictionary) -> bool: return landings or h["kind"] == "route")


## Where he lands or flies most: {kind, at, up}. Before he has flown anywhere, the nearest landing zone.
func favourite() -> Dictionary:
	var best := {}
	var most := 0.0
	for p in habits.places:
		if float(p["n"]) > most:
			most = float(p["n"])
			best = {"kind": "landing", "at": p["at"], "up": 0.0}
	if best.is_empty():
		for l in habits.legs:
			var same := PlayerHabits.route_points(l, ok)
			if not same.is_empty():
				best = {"kind": "route", "at": l["pts"][same[0]], "up": l["up"][same[0]], "others": same.slice(1).map(func(i: int) -> Vector2: return l["pts"][i])}
	if best.is_empty():
		var bd := INF
		for z: Dictionary in MapLayout.LANDING_ZONES:
			var d := (z["center"] as Vector2).distance_to(_player())
			if d < bd and not habits.in_base(z["center"]):
				bd = d
				best = {"kind": "landing", "at": z["center"], "up": 0.0}
	return best if not best.is_empty() else {"kind": "landing", "at": _player(), "up": 0.0}


## A captured pilot has told them where he flies: a team of its own goes there. Returns the place.
func betray() -> Vector2:
	_betrayed = favourite()
	_betrayed["known"] = true
	_next = 0.0
	hold_back = 0.0
	return _betrayed["at"]


func forget_betrayal() -> void:
	_betrayed = {}


func _review() -> void:
	for i in range(teams.size() - 1, -1, -1):
		_look_after(teams[i])
		if (teams[i]["men"] as Array).is_empty():
			teams.remove_at(i)
	var all := targets()
	told = told.filter(func(x: Dictionary) -> bool: return all.any(func(h: Dictionary) -> bool: return _same(h, x)))
	for h: Dictionary in all:
		if not told.any(func(x: Dictionary) -> bool: return _same(h, x)):
			told.append({"at": h["at"], "kind": h["kind"]})
			said.emit(("THEY HAVE NOTICED WHERE YOU LAND %s. USE ANOTHER PLACE" if h["kind"] == "landing" \
				else "THEY HAVE NOTICED THE WAY YOU FLY %s. TAKE ANOTHER ROUTE") % where(h["at"]), 6.0)
			break                                # one thing at a time on the radio
	if _time < maxf(hold_back, _next):
		return
	if not _betrayed.is_empty() and not teams.any(func(t: Dictionary) -> bool: return t["betrayed"]):
		for at: Vector2 in [_betrayed["at"]] + (_betrayed.get("others", []) as Array).slice(0, TRIES):
			if _free(at) and send(_betrayed.merged({"at": at, "known_at": _betrayed["at"], "betrayed": true}, true)):
				_next = _time + BETWEEN
				return
	if teams.filter(func(t: Dictionary) -> bool: return not t["betrayed"]).size() >= limit:
		return
	for h: Dictionary in all:
		if not h["known"] or not _free(h["at"]):
			continue
		# in a forest or a town there may be no room: then somewhere else on the same stretch
		for at: Vector2 in [h["at"]] + (h.get("others", []) as Array).slice(0, TRIES):
			if _free(at) and send(h.merged({"at": at, "known_at": h["at"]}, true)):
				_next = _time + BETWEEN
				return
		_spent.append([h["at"], _time])          # nothing there: no need to look again every two seconds
		return


static func _same(a: Dictionary, b: Dictionary) -> bool:
	return a["kind"] == b["kind"] and (a["at"] as Vector2).distance_to(b["at"]) < APART


func _free(at: Vector2) -> bool:
	if at.distance_to(_player()) < OUT_OF_SIGHT:
		return false
	for t in teams:
		if at.distance_to(t["place"]) < APART:
			return false
	for s: Array in _spent:
		if at.distance_to(s[0]) < APART and _time - float(s[1]) < AGAIN_AFTER:
			return false
	return true


func _player() -> Vector2:
	return Vector2(heli.fm.pos.x, heli.fm.pos.z)


## "NEAR HUNFELD", from the nearest landing zone with a name.
static func where(at: Vector2) -> String:
	var best := ""
	var bd := INF
	for z: Dictionary in MapLayout.LANDING_ZONES:
		var d := at.distance_to(z["center"])
		if d < bd:
			bd = d
			best = z["name"]
	return "NEAR " + best if best != "" else "THERE"


# --- the teams ---------------------------------------------------------------------------------------------------
## A team for the noticed place `h`. False if the land has no spot for it.
func send(h: Dictionary) -> bool:
	var place: Vector2 = h["at"]
	var landing: bool = h["kind"] == "landing"
	var high: bool = not landing and float(h["up"]) > HIGH
	var up := clampf(float(h["up"]), 25.0, 300.0)
	var spot := _spot(place, FROM_LANDING if landing else FROM_WAY_HIGH if high else FROM_WAY, up)
	if spot == Vector3.INF and not landing and not high:
		spot = _spot(place, FROM_WAY_FAR, up)
	if spot == Vector3.INF:
		return false
	var roles: Array = (MISSILE_TEAM if high else TEAM).slice(0, FEWEST + clampi(level, 0, 2))
	var way := Vector3(place.x - spot.x, 0, place.y - spot.z).normalized()
	var across := Vector3(-way.z, 0, way.x)
	var men: Array[SoldierBrain] = []
	for i in roles.size():
		# the launcher in the middle with the loader beside it, the others spread to both sides
		var side := [0.0, 2.5, -9.0, 10.0, -17.0, 18.0, -24.0][i] as float
		var at := spot + across * side - way * (absf(side) * 0.25)
		at.y = battle.ground_y(at)
		var s := battle.enlist(SoldierBrain.ENEMY, roles[i], at, "Ambush %d" % (i + 1))
		s.holds_post = true
		s.guard_post = at
		s.guard_facing = atan2(-way.x, -way.z)
		s.facing = s.guard_facing
		s.lies_in_wait = true
		s.set_meta("lz_threat", true)            # they shoot at an aircraft on the ground from as far as at one in the air
		men.append(s)
	men[0].buddy = men[1]
	men[1].buddy = men[0]
	men[0].heli_hunter = "manpads" if high else "rpg"
	men[1].heli_hunter = men[0].heli_hunter
	if high:
		men[0].manpads = "strela"
		(battle.nodes[men[0].id] as Node).queue_free()      # (dressed before he had the launcher)
		battle.nodes[men[0].id] = Soldier.new(men[0])
		battle.add_child(battle.nodes[men[0].id])
	teams.append({"men": men, "at": spot, "place": place, "known_at": h.get("known_at", place), "kind": h["kind"], "high": high, "sprung": false, "beaten": false, "betrayed": h.get("betrayed", false)})
	return true


## A place `ring` metres from `at` with a clear view of an aircraft `up` metres over it: the best of those looked at,
## high up and with trees close behind.
func _spot(at: Vector2, ring: Vector2, up: float) -> Vector3:
	var land: Terrain = CombatMath.ground
	var over := Vector3(at.x, land.height(at.x, at.y) + up, at.y)
	var best := Vector3.INF
	var most := -INF
	var turn := _rng.randf() * TAU
	for i in 48:
		var out := Vector2.from_angle(turn + i * 2.399)
		var p := at + out * lerpf(ring.x, ring.y, _rng.randf())
		var foot := Vector3(p.x, land.height(p.x, p.y), p.y)
		var worth := foot.y + (TREES_WORTH if _trees(land, p + out * 30.0) or _trees(land, p + out * 45.0) else 0.0)
		if worth > most and FieldFinder.open(land, p, ROOM) and land.clear_line(foot + Vector3(0, 1.2, 0), over):
			best = foot
			most = worth
	return best


static func _trees(land: Terrain, p: Vector2) -> bool:
	return land.germany != null and land.germany.cover_at(p.x, p.y) in [GermanyData.Cover.CONIFER, GermanyData.Cover.BROAD, GermanyData.Cover.SCRUB, GermanyData.Cover.ORCHARD]


## Four times a second: is it time?
func _watch(t: Dictionary) -> void:
	if t["sprung"]:
		return
	var men: Array = t["men"]
	var found := men.any(func(s: SoldierBrain) -> bool: return not s.fighting() or s.suppression > 0.1 or s.target != null)
	var d := (t["at"] as Vector3).distance_to(heli.fm.pos)
	var reach := SPRING
	if t["high"] and heli.fm.radar_alt_ft() / HeliFlightModel.FT > 60.0:
		reach = SPRING_MISSILE
	elif heli.fm.vel.length() < HeliHunters.SETTLE_SPEED:
		reach = SPRING_LANDED
	if found or (d < reach and not heli.fm.crashed):
		_spring(t, d)


func _spring(t: Dictionary, d: float) -> void:
	t["sprung"] = true
	for s: SoldierBrain in t["men"]:
		s.lies_in_wait = false
	if not t["high"]:
		battle.hunters.add_team("rpg", (t["men"] as Array).slice(0, 2))
	if d < SPRING_MISSILE:
		stats["met"] += 1
		var way: Vector3 = (t["at"] as Vector3) - heli.fm.pos
		said.emit("AMBUSH %s, %d M: THEY WERE WAITING FOR YOU" % [battle._compass(way), int(Vector2(way.x, way.z).length())], 4.0)


func _look_after(t: Dictionary) -> void:
	var men: Array = t["men"]
	var up := men.any(func(s: SoldierBrain) -> bool: return s.fighting() and not s.fled)
	var place: Vector2 = t["place"]
	if not up and not t["beaten"]:
		t["beaten"] = true
		_spent.append([place, _time])
		if t["sprung"] and place.distance_to(_player()) < OUT_OF_SIGHT:
			stats["beaten"] += 1
			said.emit("THE AMBUSH IS BEATEN", 3.0)
	if place.distance_to(_player()) < OUT_OF_SIGHT:
		return
	if not t["sprung"]:
		if t["betrayed"] and not _betrayed.is_empty():
			return
		if limit > 0 and habits.noticed(ok).any(func(h: Dictionary) -> bool: return h["kind"] == t["kind"] and (t["known_at"] as Vector2).distance_to(h["at"]) < APART):
			return
	if not t["beaten"]:
		_spent.append([place, _time])
	for s: SoldierBrain in men:
		if not s.is_dead() and battle.soldiers[s.id] == s:
			battle.dismiss(s)
	men.clear()
	battle.hunters.prune()
