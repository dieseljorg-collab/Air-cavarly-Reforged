class_name DefensePost
extends RefCounted
## One of the eight NATO positions of the Defense mode: who and what stands there, where the next one goes, what
## ammunition is left and whether it still holds. The slots lie in the frame of the position: `toward` points up the
## road to the enemy, `across` to the right of that. No scene nodes; Battlefield and MotorPool do the drawing.

## The houses that stop men, vehicles, rounds and looks in a fight for it: all this near the middle, and those in the
## field before it where the attackers spread out, `FIELD` m deep and as wide to each side.
const HOUSES := 70.0
const FIELD := Vector2(140.0, 420.0)
## More houses than this there: the attackers stay on the road, and only the houses along it count.
const STREET := 45
const ALONG_ROAD := 26.0             # m from the road
const REACH := 200.0                 # m from the middle: set down in here, it belongs to the position
const MEN := 16
const HOLES := 8                     # sandbag walls, two men behind each
const HOLE_GAP := 11.0
const FRONT := 22.0                  # m the line lies before the middle
## Where the heavy things go, [across, toward] m, and how many of each a position takes.
const SLOTS := {
	"tow": [Vector2(-62, 14), Vector2(62, 14), Vector2(-82, 2)],
	"m102": [Vector2(-22, -62), Vector2(22, -62), Vector2(46, -74)],
	"m167": [Vector2(-46, -22), Vector2(46, -22)],
	"m198": [Vector2(0, -80)],
	"m109": [Vector2(-34, -92), Vector2(34, -96)],
	"vehicle": [Vector2(-104, 6), Vector2(104, 6), Vector2(84, -26), Vector2(-84, -26)],
	"gepard": [Vector2(-66, -54), Vector2(70, -54)],
	"stinger": [Vector2(-30, -34), Vector2(30, -34), Vector2(0, -44)],
}
const ON_TRACKS := ["m2", "m113", "leo2", "marder"]      # these share the "vehicle" places
const LANDING := Vector2(0, -26)     # where the helicopters come down
const SHELLS := {"m102": 24, "m198": 14, "m109": 20}    # beside a gun when it comes
const SHELLS_BOX := {"m102": 30, "m198": 16, "m109": 20}     # what an ammunition load brings for each
const WORTH := {"tow": 4.0, "m102": 3.0, "m198": 4.0, "m109": 5.0, "m167": 2.0, "m2": 6.0, "m113": 2.0, "leo2": 9.0, "marder": 6.0, "gepard": 3.0, "stinger": 1.0, "man": 0.5}

var battle: Battlefield
var name := ""
var road := ""
var index := 0
var along := 0.0                     # m down its road
var center := Vector3.ZERO
var toward := Vector3.ZERO           # flat, to the enemy
var across := Vector3.ZERO
var lost := false
var men: Array[SoldierBrain] = []
var stingers: Array[SoldierBrain] = []       # the gunners
var guns: Array[VehicleBrain] = []           # everything on wheels, tracks or a tripod
var escorts: Array[SoldierBrain] = []        # the sections of its Bradleys and M113s, on foot beside them
var coming := 0                      # deliveries under way
## Who belongs here but is not drawn or stepped yet, because nobody is near enough to see him (wake()): his role, or
## [role, the vehicle he stands beside, which man of it he is].
var waiting: Array = []
var _built_up := false
var street := false                  # the enemy comes up the street, not over open fields (known after build_up)
var town := false                    # a TownPost: a few riflemen, nothing is brought here
var rearm := Callable()              # (gunner) -> void: a full set of Stingers for him


func _init(b: Battlefield, i: int, p: Dictionary = DefensePlan.positions[i]) -> void:
	battle = b
	index = i
	name = p["name"]
	road = p["road"]
	along = p["along"]
	var c: Vector2 = p["center"]
	center = _on_ground(Vector3(c.x, 0, c.y))
	toward = facing_of(p)
	across = Vector3(-toward.z, 0, toward.x)


## Flat direction from position `p` to where the enemy comes down its road.
static func facing_of(p: Dictionary) -> Vector3:
	var to: Vector2 = DefensePlan.at(p["road"], float(p["along"]) - 520.0) - (p["center"] as Vector2)
	to = to.normalized()
	return Vector3(to.x, 0, to.y)


static func _on_ground(p: Vector3) -> Vector3:
	p.y = CombatMath.ground_y(p.x, p.z)
	return p


func spot(slot: Vector2) -> Vector3:
	return _on_ground(center + across * slot.x + toward * slot.y)


func yaw() -> float:
	return atan2(-toward.x, -toward.z)


## Behind which sandbags man `i` lies: in pairs, from the middle outwards.
static func hole(i: int) -> Vector2:
	var k := i / 2
	var side := (k + 1) / 2 * (1 if k % 2 == 1 else -1)
	return Vector2((side + 0.5) * HOLE_GAP + (0.9 if i % 2 == 0 else -0.9), FRONT - absf(side) * 1.6)


func hole_at(k: int) -> Vector3:
	return spot(hole(k))


## The sandbag walls of position `p` (before the battle is set up): [foot, size] each.
static func earthworks(p: Dictionary) -> Array:
	var c: Vector2 = p["center"]
	var f := facing_of(p)
	var r := Vector3(-f.z, 0, f.x)
	var out := []
	for k in HOLES:
		var at := hole(k * 2)
		var foot := Vector3(c.x, 0, c.y) + r * (at.x - 0.9) + f * (at.y + 1.1)
		var wide := absf(f.z) > absf(f.x)      # the walls lie along the axes of the map
		out.append([_on_ground(foot), Vector3(4.2, 0.95, 0.7) if wide else Vector3(0.7, 0.95, 4.2)])
	return out


# --- what is here ----------------------------------------------------------------------------------------------
func update() -> void:
	men.assign(men.filter(func(s: SoldierBrain) -> bool: return not s.is_dead()))
	escorts.assign(escorts.filter(func(s: SoldierBrain) -> bool: return not s.is_dead()))
	stingers.assign(stingers.filter(func(s: SoldierBrain) -> bool: return not s.is_dead()))
	guns.assign(guns.filter(func(v: VehicleBrain) -> bool: return not v.destroyed and not v.slung))


func fit_men() -> int:
	var up := func(s: SoldierBrain) -> bool: return s.alive()
	return waiting.size() + men.filter(up).size() + escorts.filter(up).size()


## Riflemen with a place of their own in the line, those not awake yet too.
func in_line() -> int:
	return men.size() + waiting.filter(func(w: Variant) -> bool: return w is String).size()


static func crewed(v: VehicleBrain) -> bool:
	return v.occupants().any(func(s: SoldierBrain) -> bool: return s.state == SoldierBrain.State.IN_VEHICLE)


func count(kind: String) -> int:
	if kind == "stinger":
		return stingers.size()
	return guns.filter(func(v: VehicleBrain) -> bool: return v.kind == kind).size()


func count_of(kinds: Array) -> int:
	return guns.filter(func(v: VehicleBrain) -> bool: return v.kind in kinds).size()


## Nobody left who could stop a tank or a rifleman: the crews of howitzers and Stingers cannot.
func empty() -> bool:
	return fit_men() == 0 and not guns.any(func(v: VehicleBrain) -> bool: return crewed(v) and not VehicleBrain.KINDS[v.kind].has("artillery"))


func held() -> bool:
	return not lost and not empty()


## How hard it is to take, for whoever plans the attack.
func strength() -> float:
	var sum := fit_men() * float(WORTH["man"]) + stingers.size() * float(WORTH["stinger"])
	for v in guns:
		if crewed(v):
			sum += float(WORTH.get(v.kind, 1.0))
	return sum


## "8 MEN  2 TOW  1 GUN" for the map and the HUD.
func summary() -> String:
	if lost:
		return "LOST"
	var parts := PackedStringArray()
	if fit_men() > 0:
		parts.append("%d MEN" % fit_men())
	for k: Array in [["tow", "TOW"], ["m102", "M102"], ["m198", "M198"], ["m109", "M109"], ["m167", "VULCAN"], ["stinger", "STINGER"], ["m2", "M2"], ["m113", "M113"], ["leo2", "LEOPARD"],
			["marder", "MARDER"], ["gepard", "GEPARD"]]:
		if count(k[0]) > 0:
			parts.append("%d %s" % [count(k[0]), k[1]])
	return "NOBODY THERE" if parts.is_empty() else ", ".join(parts)


## "TOW 9, SHELLS 40": what is left to fire, or "".
func ammunition() -> String:
	var fire := battle.motor_pool.ground_fire
	var tow := 0
	var any_tow := false
	var shells := 0
	var any_gun := false
	for v in guns:
		if VehicleBrain.KINDS[v.kind].has("missile"):
			any_tow = true
			tow += fire.missiles_left(v)
		if fire.shells.has(v.id):
			any_gun = true
			shells += int(fire.shells[v.id])
	var parts := PackedStringArray()
	if any_tow:
		parts.append("MISSILES %d" % tow)
	if any_gun:
		parts.append("SHELLS %d" % shells)
	return ", ".join(parts)


## Is there a place for another `kind`, with `on_the_way` of them still coming?
func has_room(kind: String, on_the_way := 0) -> bool:
	if lost:
		return false
	match kind:
		"man": return in_line() + on_the_way < MEN
		"m2", "m113", "leo2", "marder": return count_of(ON_TRACKS) + on_the_way < (SLOTS["vehicle"] as Array).size()
		"stores": return true
	return SLOTS.has(kind) and count(kind) + on_the_way < (SLOTS[kind] as Array).size()


# --- what comes --------------------------------------------------------------------------------------------------
## `s` belongs to the garrison: off to his foxhole.
func take_man(s: SoldierBrain) -> void:
	men.append(s)
	battle.squad_of[s.id] = -1
	battle.group_of[s.id] = "Defence"
	s.set_meta("spare", true)
	s.holds_post = true
	s.garrison = true
	s.dug_in = true
	var used := {}
	for m in men:
		if m != s and m.has_meta("hole"):
			used[int(m.get_meta("hole"))] = true
	var k := 0
	while used.has(k):
		k += 1
	s.set_meta("hole", k)
	s.guard_post = hole_at(k % MEN)
	s.guard_facing = yaw() + (k % 5 - 2) * 0.12
	battle.release_cover(s)
	s._set_state(SoldierBrain.State.GUARD)
	s._go(s.guard_post, SoldierBrain.SPRINT)


## `n` fresh riflemen climb out at `from` and run to their holes. Their roles make a squad with what is there.
func add_men(n: int, from: Vector3) -> void:
	for i in n:
		if in_line() >= MEN:
			return
		var at := from + across * ((i % 4 - 1.5) * 1.6) + toward * (3.0 + i / 4 * 1.8)
		var s := battle.enlist(SoldierBrain.FRIENDLY, Battlefield.SQUAD_ROLES[in_line() % Battlefield.SQUAD_ROLES.size()], _on_ground(at), "%s %d" % [name, in_line() + 1])
		s.facing = yaw()
		take_man(s)


# --- those who were here from the start ----------------------------------------------------------------------------
## `n` men belong here from the first minute. They are made when somebody comes near.
func garrison(n: int) -> void:
	for i in n:
		waiting.append(Battlefield.SQUAD_ROLES[i % Battlefield.SQUAD_ROLES.size()])


## One of those waiting takes his place, already in it. (One a step: making a soldier takes a moment.)
func wake() -> void:
	if waiting.is_empty() or lost:
		return
	var w: Variant = waiting.pop_front()
	if w is String:
		var s := battle.enlist(SoldierBrain.FRIENDLY, w, center, "%s %d" % [name, men.size() + 1])
		take_man(s)
		_settle(s)
	elif not (w[1] as VehicleBrain).destroyed:
		var s := battle.enlist(SoldierBrain.FRIENDLY, w[0], center, "%s %s %d" % [name, w[1].stat("name"), int(w[2]) + 3])
		take_escort(s, w[1], w[2])
		_settle(s)


static func _settle(s: SoldierBrain) -> void:
	s.pos = s.guard_post
	s._has_goal = false
	s.facing = s.guard_facing


## `s` fights on foot beside `v`, as man `k` of its section, and goes along with it while it still drives.
func take_escort(s: SoldierBrain, v: VehicleBrain, k: int) -> void:
	escorts.append(s)
	battle.squad_of[s.id] = -1
	battle.group_of[s.id] = "Defence"
	s.set_meta("spare", true)
	s.set_meta("beside", [v, k])
	s.holds_post = true
	s.garrison = true
	s.dug_in = true
	battle.release_cover(s)
	s._set_state(SoldierBrain.State.GUARD)
	s.guard_post = _on_ground(FootEscort.place(v, k, toward))
	s.guard_facing = yaw()


## The riflemen in the back of `v` get out.
func section_out(v: VehicleBrain) -> void:
	var k := 0
	for seat in range(2, v.seats.size()):
		var s: SoldierBrain = v.seats[seat]
		if s == null or s.state != SoldierBrain.State.IN_VEHICLE:
			continue
		v.seats[seat] = null
		s.leave_vehicle(battle.motor_pool._ground_at(v.door_point(seat)))
		take_escort(s, v, k)
		k += 1


## Beside a vehicle that still drives they keep up with it (FootEscort).
func walk_along() -> void:
	for s in escorts:
		var b: Array = s.get_meta("beside")
		if not (b[0] as VehicleBrain).destroyed:
			FootEscort.follow(s, b[0], b[1], toward)


## A Stinger team in its place, or where a helicopter put it down.
func add_stinger() -> void:
	var at := spot(SLOTS["stinger"][mini(stingers.size(), 2)])
	var pair: Array[SoldierBrain] = []
	for k in 2:
		var s := battle.enlist(SoldierBrain.FRIENDLY, "rifleman", _on_ground(at + across * 2.5 * k), "%s Stinger %d" % [name, k + 1])
		s.holds_post = true
		s.garrison = true
		s.dug_in = true
		s.guard_post = s.pos
		s.guard_facing = yaw()
		s.facing = yaw()
		pair.append(s)
	pair[0].manpads = "stinger"
	pair[0].buddy = pair[1]
	pair[1].buddy = pair[0]
	# (dressed before he had the launcher)
	(battle.nodes[pair[0].id] as Node).queue_free()
	battle.nodes[pair[0].id] = Soldier.new(pair[0])
	battle.add_child(battle.nodes[pair[0].id])
	stingers.append(pair[0])
	if rearm.is_valid():
		rearm.call(pair[0])


## A gun or vehicle of `kind` in the next free place, with its crew.
func add_gun(kind: String, at := Vector3.INF, heading := INF) -> VehicleBrain:
	var slot := free_spot(kind)
	var v := battle.motor_pool.post(kind, slot if at == Vector3.INF else at, yaw() if heading == INF else heading, false)
	man_gun(v)
	return v


func free_spot(kind: String) -> Vector3:
	var all: Array = SLOTS["vehicle" if kind in ON_TRACKS else kind]
	for s: Vector2 in all:
		var p := spot(s)
		if not guns.any(func(v: VehicleBrain) -> bool: return Vector2(v.pos.x - p.x, v.pos.z - p.z).length() < 9.0):
			return p
	return spot(all[-1])


## A gun that stands here gets a crew, and its first ammunition.
func man_gun(v: VehicleBrain) -> void:
	v.drill = false
	v.posted = true
	v.dug_in = bool(VehicleBrain.KINDS[v.kind].get("static", false))
	v.home = v.pos
	v.home_heading = v.heading
	battle.motor_pool.man(v, ["rifleman", "machine_gunner"], "%s %s" % [name, v.stat("name")])
	first_load(v)
	if v not in guns:
		guns.append(v)


## The shells a gun comes with.
func first_load(v: VehicleBrain) -> void:
	if SHELLS.has(v.kind) and not battle.motor_pool.ground_fire.shells.has(v.id):
		battle.motor_pool.ground_fire.shells[v.id] = SHELLS[v.kind]


## An ammunition load: missiles, shells and Stingers for what stands here. False if nothing here needs any.
func resupply() -> bool:
	var fire := battle.motor_pool.ground_fire
	var used := false
	for v in guns:
		if VehicleBrain.KINDS[v.kind].has("missile"):
			fire.add_missiles(v, 4)
			used = true
		if SHELLS_BOX.has(v.kind):
			fire.shells[v.id] = int(fire.shells.get(v.id, 0)) + int(SHELLS_BOX[v.kind])
			used = true
	for s in stingers:
		if rearm.is_valid():
			rearm.call(s)
	return used or not stingers.is_empty() or not men.is_empty()


## The houses a fight for `at` is about, with the enemy coming from `f`.
static func field(ground: Terrain, at: Vector2, f: Vector2) -> Array[AABB]:
	return GermanyTowns.boxes(ground, at + f * FIELD.y * 0.5, FIELD.y).filter(func(b: AABB) -> bool:
		var to := Vector2(b.get_center().x, b.get_center().z) - at
		return to.length() < HOUSES or (to.dot(f) > 0.0 and to.dot(f) < FIELD.y and absf(to.cross(f)) < FIELD.x))


## Once there is a fight coming.
func build_up() -> void:
	if _built_up:
		return
	_built_up = true
	var at := Vector2(center.x, center.z)
	var houses := field(CombatMath.ground, at, Vector2(toward.x, toward.z))
	street = houses.size() > STREET
	if street:
		var way := DefensePlan.stretch(road, along - FIELD.y, along + 20.0)
		var before := at + Vector2(toward.x, toward.z) * (0.0 if town else 80.0)
		houses = houses.filter(func(b: AABB) -> bool:
			var c := Vector2(b.get_center().x, b.get_center().z)
			var near := INF
			for i in way.size() - 1:
				near = minf(near, Geometry2D.get_closest_point_to_segment(c, way[i], way[i + 1]).distance_to(c))
			var reach := minf(b.size.x, b.size.z) * 0.5
			return near > reach + 2.5 and (near < ALONG_ROAD or c.distance_to(before) < (HOUSES * 0.6 if town else 110.0)))
	battle.add_houses(houses)


## Overrun: the guns are blown up and whoever is left gives up the place.
func fall() -> void:
	lost = true
	for v in guns:
		if not v.destroyed:
			v.health = 0.0
			v.destroyed = true
			battle.motor_pool._destroyed(v)
	guns.clear()
	men.clear()
	escorts.clear()
	waiting.clear()
	stingers.clear()
