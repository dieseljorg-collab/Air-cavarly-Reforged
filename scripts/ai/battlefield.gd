class_name Battlefield
extends Node3D
## The ground war: the squad riding in the Black Hawk's cabin, the enemy position they are
## dropped against, cover, gunfire and tracers. Each soldier's decisions are in SoldierBrain;
## this node gives the brains their world (obstacles, cover, contacts, orders) and draws them.
##
## DROP button (or B): landed with troops aboard, opens the cabin doors and the squad gets
## out both sides, regroups beside the aircraft and moves on the enemy. Landed with the cabin
## empty, it calls the squad back aboard.
##
## Besides the default position at `enemy_position` there can be more (`sites`, set before
## setup()): fighters among village compounds or on a sandbagged hilltop. A drop sends the squad
## at the nearest one within `objective_max_walk` that still has enemies.

const SQUAD_SIZE := 8
const PICKUP_RANGE := 400.0          # metres: soldiers this close run back when you press PICK UP
## How far out from the centreline men run past an aircraft to its rear sill (hull, wheels, pylons, open doors).
const REAR_BERTH := 4.6
const ROPE_MIN_HEIGHT := 2.0         # fast-rope hover window, metres above the ground
const ROPE_MAX_HEIGHT := 25.0
const ROPE_MAX_DRIFT := 4.0          # m/s over the ground; more than this and nobody else goes
const ROPE_ANCHORS := [Vector3(-1.45, 1.95, 0.0), Vector3(1.45, 1.95, 0.0)]   # helicopter frame
const AID_STATION_RADIUS := 20.0     # landing this close to the pad treats the wounded aboard
const ENEMY_COUNT := 6
const SQUAD_NAMES := ["Lead", "Alpha 2", "Alpha 3", "Alpha 4", "Bravo 1", "Bravo 2", "Bravo 3", "Bravo 4"]
## Co-op: the other pilots' squads are "Charlie 1".."Charlie 8" (slot 1), Delta (2), Echo (3).
const COOP_CALLSIGNS := ["Charlie", "Delta", "Echo"]
## Fire teams of four for the troops past the first eight (a Chinook seats many more; extra
## troops come from the FOB, see request_troops). Charlie/Delta/Echo are taken by co-op squads.
const EXTRA_TEAMS := ["Fox", "Golf", "Hotel", "India", "Kilo", "Lima", "Mike"]
## How many fresh troops one request at the FOB sends (a fire team).
const TROOP_REQUEST := 4
## The squad's weapons by seat: two machine gunners, an RPG gunner, a marksman and a medic.
const SQUAD_ROLES := ["rifleman", "machine_gunner", "rifleman", "medic", "rifleman", "rpg", "sniper", "machine_gunner"]
## The defenders of the default position.
const ENEMY_ROLES := ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "sniper"]
## Sites further than this from the base sleep: their fighters are put on the map only once an
## aircraft or a friendly soldier comes this close (the 12 km map has too many for a phone).
const SITE_WAKE := 3000.0
const ACTIVE_RADIUS := 500.0         # obstacles this close to the aircraft or a friendly count for sight
## Capturing a position: once its last defender is down, a friendly soldier has to stand at the
## flagpole in the middle for FLAG_TIME seconds to run the coalition flag up. Only then is the
## position taken (and a mission's "clear" objective done).
const FLAG_TIME := 8.0
const FLAG_RADIUS := 5.0
const FLAG_POLE := 6.0               # metres

## A wounded soldier landed on the pad was treated: [SoldierBrain].
signal wounded_treated(brains: Array)
## The coalition flag went up over a position (site index).
signal site_captured(site: int)
## Campaign: the enemy pulled the flag down at a captured position (`can_retake`).
signal site_lost(site: int, survivors: int)

## Where the enemy position is, and how far the squad will walk to it from a drop.
@export var enemy_position := Vector3(MapLayout.OBJECTIVE.x, 0, MapLayout.OBJECTIVE.y)
## No enemy spawns within this many metres of `safe_center` (the FOB); 0 turns it off (tests
## that fight right next to the pad).
var safe_radius := MapLayout.SAFE_RADIUS
var safe_center := Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y)
@export var objective_max_walk := 600.0
## More enemy positions: [{name, center: Vector2, kind: "village"|"outpost", roles: [..]}].
var sites: Array = []
## Indices into `sites` whose fighters are not spawned yet (see SITE_WAKE).
var sleeping: Array[int] = []
## Walls and buildings of the world (villages, the base) that block sight and movement.
var world_obstacles: Array[AABB] = []
## What heavy weapons knock down (Settlements.destructibles; set before setup()). The cover this
## battlefield builds itself is registered there too. Null: nothing falls (tests).
var destructibles: Destructibles
## A wall bay or building came down at `at` (sound). `big`: a whole building.
signal collapsed(at: Vector3, big: bool)
## How many of the squad ride in the cabin at the start (missions change it).
var squad_size := SQUAD_SIZE
## Whether the default enemy position (`enemy_position`) is manned.
var default_enemies := true
## A map with nobody to fight: no enemy position is built (Germany, for now).
var peaceful := false
## Friendly teams already on the ground, holding their position until picked up (set before
## setup()): [{name, center: Vector2, roles: [..], wounded: int, bleed: seconds}].
var friendly_groups: Array = []
## Brain id -> the group it belongs to: "squad", "enemy", or a friendly_groups name.
var group_of := {}
## Training: the gunnery range's boards (TrainingRange), hit before anything else on the ground.
var range_targets: TrainingRange

## Cabin seats in the model's frame: two rows facing out to the doors (floor at y 0.63).
const SEATS := [
	Vector3(-0.5, 0.63, -1.1), Vector3(0.5, 0.63, -1.1),
	Vector3(-0.5, 0.63, -0.35), Vector3(0.5, 0.63, -0.35),
	Vector3(-0.5, 0.63, 0.4), Vector3(0.5, 0.63, 0.4),
	Vector3(-0.5, 0.63, 1.1), Vector3(0.5, 0.63, 1.1),
]

var heli: Helicopter
var controls: TouchControls
var obstacles: Array[AABB] = []      # the ones near the action (see ACTIVE_RADIUS)
var all_obstacles: Array[AABB] = []
## For sound (GameAudio): a rifle, MG or sniper round fired from `at` by a soldier of `role`.
signal shot(at: Vector3, role: String, team: int)
## An RPG leaving the tube at `at`.
signal rocket(at: Vector3, team: int)
## Something exploded at `at`.
signal blast(at: Vector3)
## A squad message was shown (radio chatter picks a line from it).
signal said(text: String)
## A tracer of `round_id` flying from `from` to `to` (co-op: the host sends these on).
signal tracer(from: Vector3, to: Vector3, round_id: String)
## A message for everyone (trucks, enemy technicals): co-op hosts send these to all pilots.
signal announced(text: String)
## Co-op host: a message for the pilot `peer` about their own squad.
signal squad_said(peer: int, text: String, seconds: float)
## Co-op client: the pilot pressed DROP / PICK UP ("drop"); the host's game does it.
signal order_requested(what: String)
## Co-op client: landed at the FOB; the host sends the replacements and calls the squad back.
signal replenish_requested(base: Vector3, radius: float)
## Co-op client: a round came through our cabin; the host hits one of our riders.
signal passenger_hit_requested

var soldiers: Array[SoldierBrain] = []
var nodes := {}                      # brain id -> Soldier

var _cover: PackedVector3Array
var _cover_claims := {}              # cover index -> brain id
var _brain_cover := {}               # brain id -> cover index
var _contacts := [{}, {}]            # per team: enemy id -> [pos, time]
var _seat_of := {}                   # brain id -> seat index (in its squad's aircraft)
## The squads, by player slot (0 = this game's own aircraft). Co-op host: one per pilot.
var squads := {}
## Friendly brain id -> the slot of the squad it belongs to (the aircraft it last rode in).
## Friendlies not in this (a team holding its post) go with squad 0's orders.
var squad_of := {}
## Landing this close to one of these with wounded aboard gets them treated (co-op: every pad).
var aid_stations: Array[Vector3] = [Vector3.ZERO]
var _time := 0.0

# squad 0's state under its old names (tests and older code read these)
var _order: Array:
	get: return [local_squad().order, "guard"]
var _rally: Vector3:
	get: return local_squad().rally
	set(v): local_squad().rally = v
var _objective: Vector3:
	get: return local_squad().objective
	set(v): local_squad().objective = v
var _has_objective: bool:
	get: return local_squad().has_objective
	set(v): local_squad().has_objective = v
var _regroup_time: float:
	get: return local_squad().regroup_time
	set(v): local_squad().regroup_time = v
var _rope_pending: bool:
	get: return local_squad().rope_pending
var _roping: bool:
	get: return local_squad().roping
var _ropes: Array[MeshInstance3D]:
	get: return local_squad().ropes
var _boarding: bool:
	get: return local_squad().boarding
var _site: int:
	get: return local_squad().site
	set(v): local_squad().site = v
var _rng := RandomNumberGenerator.new()
var _site_names: Array[String] = []  # per site; site 0 is enemy_position
var _site_pos: Array[Vector3] = []
var _site_of := {}                   # enemy brain id -> site index
var _active_t := 0.0
var _blasts: Array = []              # [node, t]
var _cover_batch: MeshBatch
var _breakables: Array = []          # [kind, v0, v1, box, colour, floor] of our cover, for Destructibles
var _label: Label
var motor_pool: MotorPool             # ground vehicles: friendly gun trucks, enemy technicals
## Where replacements for the squad come from at the base (outside the operations building).
var barracks := Vector3(0, 0, 60)
## An extra line for the status label (the FOB service writes its progress here).
var status_extra := ""
## Co-op client: the host runs the battle. This battlefield builds the same cover and buildings
## but spawns nobody and runs no AI; CoopWorld creates and moves the soldiers and vehicles from
## the host's snapshots (mirror_soldier / mirror_vehicle) and replays its shots and blasts, so
## everything that draws or listens (Soldier, VehicleView, GameAudio) works unchanged.
var mirror := false
## Co-op host: the other players' aircraft. They count for which obstacles are active.
var other_aircraft: Array = []
## Enemy aircraft (Helicopter nodes, EnemyAirWing): coalition rounds, missiles and blasts hit them
## through their hit zones.
var air_targets: Array = []
## Co-op client: player slot -> that player's Helicopter, or null (for soldiers riding in it).
var mirror_aircraft: Callable
var _mirror_ropes := {}              # co-op client: slot -> [rope, rope]
## Co-op client: our player slot (our squad's soldiers come tagged with it).
var mirror_slot := -1
var _mirror_left: Array = []         # per site: enemies left, from the host
var _carrier_stub := SoldierBrain.new(-1, SoldierBrain.FRIENDLY, Vector3.ZERO)   # "being carried"
var _replaced := {}                  # dead squad member id -> true once someone took their place
var _tracers: Array = []             # [node, pos, vel, round id, age, flight time, to]
var _tracer_mesh: BoxMesh
var _tracer_mats := {}               # colour -> material
## Rounds and rockets still on their way: [seconds left, Callable to run when they arrive].
var _in_flight: Array = []
## Running count of the infantry fight for balance tests: "F shots", "E hits", "F down by E rpg"...
## (F = friendly, E = enemy; a key "<victim> down by <shooter team> <role>" per wound or death).
var tally := {}
## Riders who stay in the cabin when the squad gets out (brain id -> true): the player's Marine
## on STAY ABOARD, shooting from the door while the AI pilot flies overwatch (MarineDirector).
var keep_aboard := {}
var _nerve_said := -100.0            # when the squad last called out an insurgent breaking
## Site index -> true once the coalition flag is up there.
var captured := {}
var _flag_t := {}                    # site index -> seconds of flag raising done
var _flag_pos: Array[Vector3] = []   # per site: the flagpole
var _flag_cloth := {}                # site index -> the flag's Node3D (raised with _flag_t)
## Campaign: captured positions can be retaken. With nobody of ours left fighting within
## HOLD_RADIUS of the pole and insurgents there, they pull the flag down (FLAG_TIME).
var can_retake := false
const HOLD_RADIUS := 45.0
var _lowering := {}                  # site index -> true while the flag is coming down
## Campaign: site index -> roles of the coalition garrison that holds a captured position;
## spawned with the site (set `captured` for it before setup).
var garrisons := {}
## Snipers and RPG teams that go for the helicopters (HeliHunters): spawned with each insurgent
## position, not counted as its defenders (site -3). Off for tests that want plain sites
## (`hunters_default` = false before the world is built).
static var hunters_default := true
var heli_hunters := hunters_default
## The enemy is an army (the Soviets): uniforms, drill and steadier nerves (SoldierBrain.make_regular). The world
## sets it; off in the small tests of men without much training.
var regulars := false
## Air defence at the positions that have it (MapLayout.SITES "zu23" / "manpads"): ZU-23-2 guns
## (MotorPool) and MANPADS teams (`_spawn_manpads`). Tests switch it off with the static
## `air_defence_default` = false before the world is built.
static var air_defence_default := true
var air_defence := air_defence_default
## Sandbag walls and the like put up before the battle: [foot, size] each (Defense mode's positions).
var earthworks: Array = []
## The vehicles waiting at the FOB: [kind, place, yaw (optional)] each. A map sets its own before
## `setup`. The squad drives itself in them.
var friendly_vehicles: Array = MotorPool.FRIENDLY_TRUCKS
var hunters := HeliHunters.new()
## (centre: Vector3, radius) -> Array of roof AABBs (Settlements.roofs_near); empty = no roofs.
var roofs: Callable
var _hunter_rng := RandomNumberGenerator.new()


func _count(key: String, n := 1) -> void:
	tally[key] = int(tally.get(key, 0)) + n


static func _tk(team: int) -> String:
	return "F" if team == SoldierBrain.FRIENDLY else "E"


func setup(h: Helicopter, c: TouchControls, ui_layer: CanvasLayer, scan_root: Node) -> void:
	heli = h
	controls = c
	squads[0] = Squad.new(0, h)
	_rng.seed = 1234
	enemy_position.y = ground_y(enemy_position)
	_site_names.append("Objective")
	_site_pos.append(enemy_position)
	for st in sites:
		var sc: Vector2 = st["center"]
		_site_names.append(st["name"])
		_site_pos.append(Vector3(sc.x, CombatMath.ground_y(sc.x, sc.y), sc.y))
	_scan_buildings(scan_root)
	obstacles.append_array(world_obstacles)
	if not peaceful:
		_build_enemy_position()
		_build_field_cover()
	for e: Array in earthworks:
		_obstacle(e[0], e[1], _mat(Color(0.56, 0.50, 0.36)), true)
	for i in sites.size():
		if sites[i]["kind"] == "village":
			_build_village_nests(_site_pos[i + 1])
	_cover = CombatMath.cover_spots(obstacles)
	all_obstacles = obstacles.duplicate()
	if peaceful:
		_flag_pos.append(enemy_position)
	else:
		_build_flags()
	var place := destructibles.begin_place() if destructibles else -1
	if destructibles:
		for r: Array in _breakables:
			destructibles.register(r[0], place, r[1], r[2], r[3], r[4], r[5])
		destructibles.obstacles_changed.connect(_on_obstacles_changed)
		destructibles.fell.connect(_on_structure_fell)
		if destructibles.towns:
			destructibles.towns.house_fell.connect(_on_house_fell)
	if _cover_batch:
		var cover_mesh := MeshInstance3D.new()
		cover_mesh.name = "Cover"
		cover_mesh.mesh = _cover_batch.commit(MeshBatch.vertex_color_material())
		add_child(cover_mesh)
		if destructibles:
			destructibles.finish_place(place, cover_mesh, _cover_batch)
	if not mirror:
		_spawn_squad(local_squad())
		if default_enemies:
			_spawn_enemies()
		for g in friendly_groups:
			_spawn_friendly_group(g)
		for i in sites.size():
			if _site_pos[i + 1].distance_to(safe_center) > SITE_WAKE:
				sleeping.append(i)
			else:
				_spawn_site(i + 1, sites[i])
	motor_pool = MotorPool.new()
	motor_pool.name = "MotorPool"
	motor_pool.mirror = mirror
	add_child(motor_pool)
	motor_pool.setup(self)
	_update_active()
	if controls:
		controls.action.connect(_on_action)
	if ui_layer:
		_label = Label.new()
		_label.position = Vector2(170, 16)    # right of the collective slider
		_label.add_theme_font_size_override("font_size", 21)
		_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		_label.add_theme_constant_override("outline_size", 5)
		ui_layer.add_child(_label)
	_tracer_mesh = BoxMesh.new()
	_tracer_mesh.size = Vector3(0.06, 0.06, 1.0)


# --- scenery and spawning --------------------------------------------------------------
## Buildings already in the world (BoxMesh MeshInstances) block sight and movement too.
func _scan_buildings(root: Node) -> void:
	if root == null:
		return
	for n in root.get_children():
		var mi := n as MeshInstance3D
		if mi and mi.mesh is BoxMesh:
			var s: Vector3 = (mi.mesh as BoxMesh).size
			if s.y > 1.0:
				obstacles.append(AABB(mi.position - s * 0.5, s))


## Sandbag nests at the edge of a village, facing the way an attack would come from (the base).
func _build_village_nests(c: Vector3) -> void:
	var sand := _mat(Color(0.52, 0.45, 0.3))
	var toward := Vector3(-c.x, 0, -c.z).normalized()
	var side := toward.cross(Vector3.UP)
	for k in [-1.0, 0.0, 1.0]:
		var p: Vector3 = c + toward * 55.0 + side * k * 22.0
		var along := absf(toward.x) < absf(toward.z)
		var size := Vector3(5.0, 1.1, 0.9) if along else Vector3(0.9, 1.1, 5.0)
		p = CombatMath.clear_spot(Vector3(p.x, ground_y(p), p.z), obstacles, 3.0)
		_obstacle(p, size, sand)


func _build_enemy_position() -> void:
	var sand := _mat(Color(0.52, 0.45, 0.3))
	var wood := _mat(Color(0.45, 0.33, 0.2))
	var wall := _mat(Color(0.55, 0.5, 0.42))
	var e := enemy_position
	# two huts
	_obstacle(e + Vector3(-12, 0, -8), Vector3(6, 3, 5), wall)
	_obstacle(e + Vector3(10, 0, -12), Vector3(7, 3.2, 6), wall)
	# a sandbag line facing south (towards the landing zone), with gaps
	_obstacle(e + Vector3(-14, 0, 6), Vector3(7, 1.1, 0.9), sand)
	_obstacle(e + Vector3(-3, 0, 8), Vector3(6, 1.1, 0.9), sand)
	_obstacle(e + Vector3(8, 0, 7), Vector3(7, 1.1, 0.9), sand)
	_obstacle(e + Vector3(18, 0, 3), Vector3(0.9, 1.1, 6), sand)
	# crates inside
	_obstacle(e + Vector3(0, 0, -3), Vector3(1.4, 1.2, 1.4), wood)
	_obstacle(e + Vector3(-5, 0, -14), Vector3(2.4, 1.2, 1.2), wood)
	_obstacle(e + Vector3(4, 0, 0), Vector3(1.2, 1.2, 2.4), wood)


## Low walls, crates and rock piles scattered on the approach to the enemy position from the
## base side (up to 200 m out), so the squad has something to bound between.
func _build_field_cover() -> void:
	var stone := _mat(Color(0.42, 0.4, 0.36))
	var wood := _mat(Color(0.45, 0.33, 0.2))
	var to_base := Vector3(-enemy_position.x, 0, -enemy_position.z)
	var reach := minf(200.0, to_base.length() - 25.0)
	to_base = to_base.normalized() if to_base.length() > 1.0 else Vector3(0, 0, 1)
	var side := to_base.cross(Vector3.UP)
	var start := enemy_position + to_base * reach
	var end := enemy_position + to_base * 25.0
	for i in 22:
		var t := _rng.randf()
		var p := start.lerp(end, t) + side * _rng.randf_range(-35, 35) + to_base * _rng.randf_range(-6, 6)
		if Vector2(p.x, p.z).length() < 22.0:
			continue
		p.y = ground_y(p)
		var wide := _rng.randf() < 0.6
		var size := Vector3(_rng.randf_range(3.0, 6.0), 1.1, 0.9) if wide else Vector3(1.5, 1.2, 1.5)
		if wide and _rng.randf() < 0.3:
			size = Vector3(size.z, size.y, size.x)
		_obstacle(p, size, stone if wide else wood)


## A box standing on the ground at foot's x/z (y is taken from the ground; on a slope it is sunk
## in at the low side so it never floats).
## `bags`: drawn as rows of sandbags, not as one block.
func _obstacle(foot: Vector3, size: Vector3, mat: Material, bags := false) -> void:
	var g := ground_y(foot)
	for c in [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]:
		g = minf(g, ground_y(foot + c * size))
	var sunk := ground_y(foot) - g
	var s := Vector3(size.x, size.y + sunk, size.z)
	# all the cover is one mesh (one draw call)
	if _cover_batch == null:
		_cover_batch = MeshBatch.new()
	var col := (mat as StandardMaterial3D).albedo_color
	var v0 := _cover_batch.verts.size()
	if bags:
		_sandbags(Vector3(foot.x, g, foot.z), s, col)
	else:
		_cover_batch.box(Vector3(foot.x, g, foot.z), s, col)
	var box := AABB(Vector3(foot.x - size.x * 0.5, g, foot.z - size.z * 0.5), s)
	obstacles.append(box)
	# huts fall in, sandbags and stone walls breach, crates smash (Destructibles)
	var kind := "house" if size.y >= 2.5 else ("crate" if maxf(size.x, size.z) < 3.0 else ("sandbag" if col.r > 0.5 else "wall"))
	_breakables.append([kind, v0, _cover_batch.verts.size(), box, col, ground_y(foot)])


## A wall of `size` in three rows, each a little in from the one below, the bags in it of different shades.
func _sandbags(foot: Vector3, size: Vector3, col: Color) -> void:
	var along := Vector3.RIGHT if size.x > size.z else Vector3.BACK
	var length := maxf(size.x, size.z)
	var deep := minf(size.x, size.z)
	var row := size.y / 3.0
	for r in 3:
		var n := int(length / 1.0) - r % 2
		var one := length / int(length / 1.0)
		for k in n:
			var at := foot + along * (k - (n - 1) * 0.5) * one + Vector3(0, r * row, 0)
			var shade := 0.82 + 0.3 * fposmod(sin(foot.x * 3.1 + k * 12.99 + r * 78.2) * 43758.5, 1.0)
			var d := deep - r * 0.12
			_cover_batch.box(at, along * (one - 0.05) + Vector3(0, row - 0.02, 0) + Vector3(along.z, 0, along.x) * d, Color(col.r * shade, col.g * shade, col.b * shade))


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m


func _spawn_squad(sq: Squad, count := -1) -> void:
	if count < 0:
		count = squad_size
	count = mini(count, sq.def().seats.size())
	for i in count:
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.FRIENDLY, Vector3.ZERO)
		b.callsign = squad_callsign(sq.id, i)
		b.set_role(squad_role(i))
		b.slot = i
		b.is_leader = i == 0
		b.set_riding()
		_seat_of[b.id] = i
		group_of[b.id] = sq.group
		squad_of[b.id] = sq.id
		_add(b)


## The callsign of the squad member in formation place `i` of squad `sq_id`: the first eight
## are Lead, Alpha 2-4, Bravo 1-4, then fire teams Fox 1-4, Golf 1-4... (co-op squads: Charlie N).
static func squad_callsign(sq_id: int, i: int) -> String:
	if sq_id >= Airlift.FIRST_SQUAD:
		return "Airborne %d" % (i + 1)
	if sq_id != 0:
		return "%s %d" % [COOP_CALLSIGNS[(sq_id - 1) % COOP_CALLSIGNS.size()], i + 1]
	if i < SQUAD_NAMES.size():
		return SQUAD_NAMES[i]
	var k := i - SQUAD_NAMES.size()
	return "%s %d" % [EXTRA_TEAMS[(k / 4) % EXTRA_TEAMS.size()], k % 4 + 1]


## The weapon of formation place `i`: every fire team of four past the first eight is armed
## like the first two (rifleman, MG, rifleman, medic / rifleman, RPG, marksman, MG).
static func squad_role(i: int) -> String:
	return SQUAD_ROLES[i % SQUAD_ROLES.size()]


# --- squads ------------------------------------------------------------------------------
## This game's own aircraft's squad.
func local_squad() -> Squad:
	return squads[0]


## Co-op host: another pilot's aircraft gets its own squad of `count` (sitting in its cabin).
func add_squad(slot: int, h: Helicopter, peer: int, count := SQUAD_SIZE) -> Squad:
	if squads.has(slot):
		return squads[slot]
	var sq := Squad.new(slot, h, peer)
	squads[slot] = sq
	if not mirror:
		_spawn_squad(sq, count)
	return sq


## Co-op host: a pilot left. Their riders get out where the aircraft was, and the whole squad
## joins ours.
func remove_squad(slot: int) -> void:
	var sq: Squad = squads.get(slot)
	if sq == null or slot == 0:
		return
	var at := sq.heli.global_position if sq.heli and sq.heli.is_inside_tree() else Vector3.ZERO
	for s in soldiers:
		if squad_of.get(s.id, 0) != slot:
			continue
		squad_of[s.id] = 0
		if s.state == SoldierBrain.State.RIDING or s.state == SoldierBrain.State.BOARD or s.state == SoldierBrain.State.DISMOUNT:
			var p := CombatMath.clear_spot(at + Vector3(_rng.randf_range(-4, 4), 0, _rng.randf_range(-4, 4)), obstacles, 0.8)
			p.y = ground_y(p)
			_put_down(s, p)
	for r in sq.ropes:
		r.queue_free()
	squads.erase(slot)


## Co-op host: the pilot in `slot` left and the player in `to` flies his aircraft on (`peer` 0: we do),
## with the squad as it is.
func hand_squad(slot: int, to: int, peer: int) -> void:
	var sq: Squad = squads.get(slot)
	if sq == null or slot == to:
		return
	var old: Squad = squads.get(to)
	if old:
		for r in old.ropes:
			r.queue_free()
	squads.erase(slot)
	squads[to] = sq
	sq.id = to
	sq.peer = peer
	var was := sq.group
	sq.group = "squad" if to == 0 else "squad%d" % to
	for s in soldiers:
		if squad_of.get(s.id, 0) == slot:
			squad_of[s.id] = to
			if group_of.get(s.id, "") == was:
				group_of[s.id] = sq.group


func _put_down(s: SoldierBrain, p: Vector3) -> void:
	s.pos = p
	s.fast_rope = false
	s.on_rope = false
	if s.wounded:
		s.state = SoldierBrain.State.WOUNDED
	else:
		s.state = SoldierBrain.State.REGROUP


## The squad a friendly soldier takes orders from (squad 0 for those in none).
func squad_for(b: SoldierBrain) -> Squad:
	return squads.get(squad_of.get(b.id, 0), squads[0])


func _in_squad(s: SoldierBrain, sq: Squad) -> bool:
	return s.team == SoldierBrain.FRIENDLY and squad_of.get(s.id, 0) == sq.id


## Co-op host: the squad of the pilot on network peer `peer`.
func squad_of_peer(peer: int) -> Squad:
	for sq: Squad in squads.values():
		if sq.peer == peer:
			return sq
	return null


## A friendly team on the ground, holding its position (some of them wounded) until picked up.
func _spawn_friendly_group(g: Dictionary) -> void:
	var c2: Vector2 = g["center"]
	var c := Vector3(c2.x, 0, c2.y)
	var roles: Array = g["roles"]
	var hurt: int = g.get("wounded", 0)
	for i in roles.size():
		var a := TAU * float(i) / float(roles.size())
		var p := c + Vector3(cos(a), 0, sin(a)) * (6.0 + 2.0 * (i % 2))
		p = CombatMath.clear_spot(p, obstacles, 0.8)
		p.y = ground_y(p)
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.FRIENDLY, p)
		b.callsign = "%s %d" % [g["name"], i + 1]
		b.set_role(roles[i])
		b.slot = i
		b.holds_post = true
		b.state = SoldierBrain.State.GUARD
		b.guard_facing = atan2(-(p - c).x, -(p - c).z)     # facing outwards
		b.facing = b.guard_facing
		group_of[b.id] = g["name"]
		_add(b)
		if i < hurt:
			b.wound(float(g.get("bleed", SoldierBrain.BLEED_OUT)))


func _spawn_enemies() -> void:
	var e := enemy_position
	var posts := [Vector3(-14, 0, 4.6), Vector3(-5, 0, 6.6), Vector3(-1, 0, 6.6), Vector3(6, 0, 5.6),
		Vector3(10, 0, 5.6), Vector3(16.5, 0, 2), Vector3(-12, 0, -4), Vector3(8, 0, -7.5)]
	for i in ENEMY_COUNT:
		var at: Vector3 = e + posts[i % posts.size()]
		at.y = ground_y(at)
		if _too_close_to_base(at):
			continue
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.ENEMY, at)
		if regulars:
			b.make_regular()
		group_of[b.id] = "enemy"
		b.callsign = "Enemy %d" % (i + 1)
		b.set_role(ENEMY_ROLES[i % ENEMY_ROLES.size()])
		_site_of[b.id] = 0
		b.slot = i
		b.state = SoldierBrain.State.GUARD
		b.guard_facing = PI + _rng.randf_range(-0.6, 0.6)    # looking south, towards the pad
		b.facing = b.guard_facing
		_add(b)


## Fighters at a village or outpost: spread among the walls, looking towards the base.
func _spawn_site(index: int, st: Dictionary) -> void:
	var c := _site_pos[index]
	if captured.has(index):
		spawn_garrison(index, garrisons.get(index, []))
		return
	var roles: Array = st["roles"]
	if heli_hunters:
		_spawn_heli_hunters(index, st)
	if air_defence:
		_spawn_manpads(index, st)
	var spread := 30.0 if st["kind"] == "village" else 12.0
	for i in roles.size():
		var a := _rng.randf() * TAU
		var p := c + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(spread * 0.3, spread)
		p.y = ground_y(p)
		p = CombatMath.clear_spot(p, obstacles, 0.8)
		p.y = ground_y(p)
		if _too_close_to_base(p):
			continue
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.ENEMY, p)
		if regulars:
			b.make_regular()
		b.callsign = "%s %d" % [st["name"], i + 1]
		b.set_role(roles[i])
		b.slot = i
		group_of[b.id] = "enemy"
		b.state = SoldierBrain.State.GUARD
		var to_base := -p
		b.guard_facing = atan2(-to_base.x, -to_base.z) + _rng.randf_range(-0.8, 0.8)
		b.facing = b.guard_facing
		_site_of[b.id] = index
		_add(b)


## Snipers and RPG teams of position `index` (HeliHunters). A site can set "hunters":
## {"snipers": n, "rpg_teams": n}; default one of each.
func _spawn_heli_hunters(index: int, st: Dictionary) -> void:
	var c := _site_pos[index]
	_hunter_rng.seed = 7919 * index + 13
	hunters.safe_center = safe_center
	hunters.safe_radius = safe_radius
	var cfg: Dictionary = st.get("hunters", {"snipers": 1, "rpg_teams": 1})
	var village: bool = st.get("kind", "") == "village"
	var taken: Array = []
	var roof_list: Array = roofs.call(c, 70.0) if village and roofs.is_valid() else []
	roof_list.sort_custom(func(a: AABB, b: AABB) -> bool: return a.end.y > b.end.y)
	for k in int(cfg.get("snipers", 1)):
		var spot := Vector3.INF
		var facing := 0.0
		if not roof_list.is_empty():
			# the highest roof: at the edge that looks out towards the base (where helicopters come from)
			var box: AABB = roof_list.pop_front()
			var ctr := box.get_center()
			var out := Vector3(safe_center.x - ctr.x, 0, safe_center.z - ctr.z).normalized()
			spot = Vector3(clampf(ctr.x + out.x * box.size.x, box.position.x + 0.6, box.end.x - 0.6), box.end.y + 0.05,
				clampf(ctr.z + out.z * box.size.z, box.position.z + 0.6, box.end.z - 0.6))
			facing = atan2(-out.x, -out.z)
		else:
			spot = HeliHunters.ridge_spot(c, 120.0, 380.0, taken, _hunter_rng)
			if spot != Vector3.INF:
				facing = atan2(-(c.x - spot.x), -(c.z - spot.z))
			else:
				# no higher ground round it: at the edge of the houses or the hilltop, looking out towards the base
				var out := Vector3(safe_center.x - c.x, 0, safe_center.z - c.z).normalized()
				spot = c + (out * (75.0 if village else 30.0) + out.cross(Vector3.UP) * _hunter_rng.randf_range(-1.0, 1.0) * (40.0 if village else 15.0))
				spot.y = ground_y(spot)
				spot = CombatMath.clear_spot(spot, obstacles, 0.8)
				spot.y = ground_y(spot)
				facing = atan2(-out.x, -out.z)
		if spot == Vector3.INF or _too_close_to_base(spot):
			continue
		taken.append(spot)
		var b := _new_hunter(index, "sniper", "%s sniper" % st["name"], spot, facing)
		b.perch = true
		hunters.add_team("sniper", [b])
	for k in int(cfg.get("rpg_teams", 1)):
		var spot := Vector3.INF
		if not village:
			spot = HeliHunters.ridge_spot(c, 100.0, 320.0, taken, _hunter_rng)
		if spot == Vector3.INF:
			var a := _hunter_rng.randf() * TAU
			spot = c + Vector3(cos(a), 0, sin(a)) * _hunter_rng.randf_range(45.0, 70.0)
			spot.y = ground_y(spot)
			spot = CombatMath.clear_spot(spot, obstacles, 0.8)
			spot.y = ground_y(spot)
		if _too_close_to_base(spot):
			continue
		taken.append(spot)
		var facing := atan2(-(c.x - spot.x), -(c.z - spot.z)) + PI      # looking out, away from the position
		var gunner := _new_hunter(index, "rpg", "%s RPG team" % st["name"], spot, facing)
		var side := Vector3(cos(facing), 0, -sin(facing))
		var lp := CombatMath.clear_spot(spot + side * 3.0, obstacles, 0.8)
		lp.y = ground_y(lp)
		var loader := _new_hunter(index, "rifleman", "%s RPG loader" % st["name"], lp, facing)
		loader.heli_hunter = "rpg"
		gunner.buddy = loader
		loader.buddy = gunner
		hunters.add_team("rpg", [gunner, loader])


## MANPADS teams of position `index` (site key "manpads": how many): a gunner with the launcher
## and a loader carrying the spare, out on the high ground round the position where they see the
## sky. The capitals have the newer missile (Manpads.TYPES "igla"), the rest the older one.
const MANPADS_IGLA_AT := ["Bimbach", "Pilgerzell"]

func _spawn_manpads(index: int, st: Dictionary) -> void:
	var n := int(st.get("manpads", 0))
	if n <= 0:
		return
	var c := _site_pos[index]
	_hunter_rng.seed = 6151 * index + 29
	var taken: Array = []
	for k in n:
		var spot := HeliHunters.ridge_spot(c, 90.0, 260.0, taken, _hunter_rng)
		if spot == Vector3.INF:
			var a := _hunter_rng.randf() * TAU
			spot = c + Vector3(cos(a), 0, sin(a)) * _hunter_rng.randf_range(60.0, 110.0)
			spot.y = ground_y(spot)
			spot = CombatMath.clear_spot(spot, obstacles, 0.8)
			spot.y = ground_y(spot)
		if _too_close_to_base(spot):
			continue
		taken.append(spot)
		var facing := atan2(-(safe_center.x - spot.x), -(safe_center.z - spot.z))   # watching the way the aircraft come
		var gunner := _new_hunter(index, "rifleman", "%s MANPADS team" % st["name"], spot, facing)
		gunner.heli_hunter = "manpads"
		gunner.manpads = "igla" if MANPADS_IGLA_AT.has(st["name"]) else "strela"
		var side := Vector3(cos(facing), 0, -sin(facing))
		var lp := CombatMath.clear_spot(spot + side * 3.0, obstacles, 0.8)
		lp.y = ground_y(lp)
		var loader := _new_hunter(index, "rifleman", "%s MANPADS loader" % st["name"], lp, facing)
		loader.heli_hunter = "manpads"
		gunner.buddy = loader
		loader.buddy = gunner


func _new_hunter(index: int, role: String, callsign: String, at: Vector3, facing: float) -> SoldierBrain:
	var b := SoldierBrain.new(soldiers.size(), SoldierBrain.ENEMY, at)
	if regulars:
		b.make_regular()
	b.callsign = callsign
	b.set_role(role)
	b.heli_hunter = role
	b.skill = _hunter_rng.randf_range(0.85, 1.05)    # the best shots they have
	b.state = SoldierBrain.State.GUARD
	b.guard_post = at
	b.guard_facing = facing
	b.facing = facing
	b.holds_post = true
	group_of[b.id] = "enemy"
	_site_of[b.id] = -3
	b.set_meta("hunter_home", index)
	_add(b)
	return b


## The position fell: its snipers and RPG teams slip out to the high ground 300-450 m away (on
## the far side from the base) and go on watching the sky from there.
func _hunters_withdraw(index: int) -> void:
	var c := _site_pos[index]
	var away := Vector3(c.x - safe_center.x, 0, c.z - safe_center.z).normalized()
	for s in soldiers:
		if s.heli_hunter == "" or int(s.get_meta("hunter_home", -1)) != index or not s.fighting():
			continue
		var p := c + away.rotated(Vector3.UP, _hunter_rng.randf_range(-0.9, 0.9)) * _hunter_rng.randf_range(300.0, 450.0)
		p = CombatMath.clear_spot(p, obstacles, 0.8)
		p.y = ground_y(p)
		if not _too_close_to_base(p):
			s.target = null
			s.move_to(p, true)


## Spawn the fighters of sleeping sites that someone has come near.
func _wake_sites(centres: Array[Vector3]) -> void:
	if mirror or sleeping.is_empty():
		return
	for i in sleeping.duplicate():
		var c := _site_pos[i + 1]
		for p in centres:
			if Vector2(p.x - c.x, p.z - c.z).length() < SITE_WAKE:
				sleeping.erase(i)
				_spawn_site(i + 1, sites[i])
				break


## A Stinger team of NATO's: the gunner with the launcher on his shoulder and his team mate with the
## spare rounds, holding the place `at`. AirDefense.for_side fires for them. Returns the gunner.
func post_stinger(at: Vector3, facing: float) -> SoldierBrain:
	var pair: Array[SoldierBrain] = []
	for k in 2:
		var p := CombatMath.clear_spot(at + Vector3(cos(facing), 0, -sin(facing)) * 2.5 * k, obstacles, 0.8)
		p.y = ground_y(p)
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.FRIENDLY, p)
		b.callsign = ["Stinger gunner", "Stinger loader"][k]
		b.set_role("rifleman")
		if k == 0:
			b.manpads = "stinger"
		b.slot = k
		b.holds_post = true
		b.state = SoldierBrain.State.GUARD
		b.guard_post = p
		b.guard_facing = facing
		b.facing = facing
		group_of[b.id] = "Defence"
		_add(b)
		pair.append(b)
	pair[0].buddy = pair[1]
	pair[1].buddy = pair[0]
	return pair[0]


## Houses a battle on foot comes to (TownPost): they block sight, fire and the way from now on, and give cover.
func add_houses(boxes: Array[AABB]) -> void:
	if boxes.is_empty():
		return
	all_obstacles.append_array(boxes)
	_cover.append_array(CombatMath.cover_spots(boxes))
	_update_active()


## Enemies are never put inside the base's safe radius (MapLayout.SAFE_RADIUS).
func _too_close_to_base(p: Vector3) -> bool:
	if safe_radius <= 0.0 or Vector2(p.x - safe_center.x, p.z - safe_center.z).length() >= safe_radius:
		return false
	push_warning("enemy at %s is inside the FOB's %d m safe zone: not spawned" % [p, int(safe_radius)])
	return true


## A man for the battle outside the squads (Defense mode). He takes the place of one who fell long ago and far
## from the player's eyes, if there is one, so that an evening of attacks does not fill the field with bodies.
func enlist(team: int, role: String, at: Vector3, callsign: String) -> SoldierBrain:
	var id := soldiers.size()
	var eye := get_viewport().get_camera_3d() if is_inside_tree() else null
	for s in soldiers:
		if s.is_dead() and s.has_meta("spare") and (eye == null or s.pos.distance_to(eye.global_position) > Soldier.DRAW_RANGE):
			id = s.id
			break
	var b := SoldierBrain.new(id, team, at)
	b.callsign = callsign
	if team == SoldierBrain.ENEMY:
		b.make_regular()
	b.set_role(role)
	b.set_meta("spare", true)
	b.sparing = true
	b.state = SoldierBrain.State.GUARD
	group_of[id] = "Defence" if team == SoldierBrain.FRIENDLY else "enemy"
	squad_of[id] = -1                  # nobody's squad: the player's orders are not for him
	_site_of[id] = -2
	if id == soldiers.size():
		_add(b)
		return b
	release_cover(b)
	(nodes[id] as Node).queue_free()
	for known: Dictionary in _contacts:
		known.erase(id)
	for s in soldiers:                 # nobody goes on shooting at the man who had this number
		if s.target and s.target.id == id:
			s.target = null
	soldiers[id] = b
	nodes[id] = Soldier.new(b)
	add_child(nodes[id])
	return b


## He leaves the battle: nobody sees him go.
func dismiss(s: SoldierBrain) -> void:
	release_cover(s)
	s._die()
	s.vehicle = null
	s.vehicle_seat = -1
	s.pos = Vector3(0, -500, 0)
	s.set_meta("spare", true)


func _add(b: SoldierBrain) -> void:
	soldiers.append(b)
	var s := Soldier.new(b)
	add_child(s)
	nodes[b.id] = s


# --- the world interface the brains use ------------------------------------------------
func ground_y(p: Vector3) -> float:
	return CombatMath.ground_y(p.x, p.z)


## The nearest wounded teammate lying within `radius` that nobody is carrying or treating.
func wounded_near(b: SoldierBrain, radius: float) -> SoldierBrain:
	var best: SoldierBrain = null
	var best_d := radius
	for s in soldiers:
		if s.team != b.team or s.state != SoldierBrain.State.WOUNDED or s.carried_by != null:
			continue
		var taken := false
		for m in soldiers:
			if m != b and m.patient == s:
				taken = true
				break
		if taken:
			continue
		var d := b.pos.distance_to(s.pos)
		if d < best_d:
			best_d = d
			best = s
	return best


func enemies_of(team: int) -> Array:
	var out := []
	for s in soldiers:
		if s.team != team and s.alive() and s.on_ground():
			out.append(s)
	if motor_pool:
		out.append_array(motor_pool.gunners_against(team))
	return out


## Comrades of `b` within `radius`: x = down (dead, wounded, given up or run off), y = still
## fighting. An insurgent weighs his nerve by it (SoldierBrain._breaks).
func comrades_down(b: SoldierBrain, radius: float) -> Vector2i:
	var out := Vector2i.ZERO
	for s in soldiers:
		if s == b or s.team != b.team or not s.on_ground() or s.pos.distance_to(b.pos) > radius:
			continue
		if s.fighting() and not s.fled:
			out.y += 1
		else:
			out.x += 1
	return out


func report_contact(team: int, enemy: SoldierBrain) -> void:
	_contacts[team][enemy.id] = [enemy.pos, _time]


## A shot of `shooter`'s, heard and perhaps seen by `team`. Who has him in sight knows where he is; the others only know
## about where it came from, better with every shot.
func report_shot(team: int, shooter: SoldierBrain) -> void:
	shooter.flash_at = Sight.now
	var known: Array = _contacts[team].get(shooter.id, [])
	if known.size() == 2 and _time - float(known[1]) < 2.0:
		report_contact(team, shooter)
		return
	var near := INF
	for s in soldiers:
		if s.team == team and s.alive():
			near = minf(near, s.pos.distance_squared_to(shooter.pos))
	var off := float(known[2]) * 0.8 if known.size() == 3 and _time - float(known[1]) < SoldierBrain.CONTACT_MEMORY else 1.0
	var miss := minf(sqrt(near) * HEARD_OFF, 60.0) * off if near < INF else 0.0
	var at := shooter.pos + Vector3(miss, 0, 0).rotated(Vector3.UP, fmod(shooter.id * 2.4 + floorf(_time / 30.0), TAU))
	at.y = ground_y(at)
	_contacts[team][shooter.id] = [at, _time, off]


## How far off the ear places a shot, share of the distance.
const HEARD_OFF := 0.12


func contacts(team: int) -> Dictionary:
	var out := {}
	var d: Dictionary = _contacts[team]
	for k in d.keys():
		var e: SoldierBrain = soldiers[k]
		if not e.alive() or _time - d[k][1] > SoldierBrain.CONTACT_MEMORY:
			d.erase(k)
			continue
		out[k] = d[k][0]
	return out


func find_cover(b: SoldierBrain, threat: Vector3, max_travel: float, closer: bool) -> Variant:
	var best := -1
	var best_score := INF
	var reach := (max_travel + 1.0) * (max_travel + 1.0)
	for i in _cover.size():
		var cp := _cover[i]
		if (cp.x - b.pos.x) * (cp.x - b.pos.x) + (cp.z - b.pos.z) * (cp.z - b.pos.z) > reach:
			continue
		if _cover_claims.has(i) and _cover_claims[i] != b.id:
			continue
		var s := CombatMath.score_cover(_cover[i], b.pos, threat, obstacles, max_travel, closer)
		if s < best_score:
			best_score = s
			best = i
	if best < 0:
		return null
	_cover_claims[best] = b.id
	_brain_cover[b.id] = best
	return _cover[best]


func release_cover(b: SoldierBrain) -> void:
	if _brain_cover.has(b.id):
		_cover_claims.erase(_brain_cover[b.id])
		_brain_cover.erase(b.id)


## One round from `shooter` at `target`: roll the hit, suppress, and draw a tracer. The round
## takes its real time of flight (Ballistics) to get there, so the hit and the suppression land
## a moment after the shot, and the hit chance falls with how hard the drop and the target's
## movement are to allow for at that range.
func fire(shooter: SoldierBrain, target: SoldierBrain) -> void:
	if shooter.holds_fire:
		return
	var eye := shooter.pos + Vector3(0, CombatMath.EYE_STANDING if not shooter.crouched else CombatMath.EYE_CROUCHED, 0)
	var dist := shooter.pos.distance_to(target.pos)
	var expo := CombatMath.exposure(eye, target.pos, target.crouched, obstacles)
	if target.crouched and not target.has_cover and not target.moving:
		expo *= 0.5      # down low in the open: a small target, though not a hidden one
	var turret := target.is_vehicle_gunner() and target.vehicle.enclosed()
	if turret:
		expo = 1.0       # aiming at a whole armoured car: the round hits the armour, not the gunner
	elif target.is_vehicle_gunner():
		expo *= 0.5      # behind the gun shield / cab
	var skill := shooter.aim_skill()
	var dmg: Array = shooter.stat("damage")
	var blast := float(shooter.stat("blast"))
	var sup := float(shooter.stat("suppress"))
	var rid := shooter.round_id()
	var cannon := shooter.vehicle.cannon() if shooter.is_vehicle_gunner() else {}
	if turret and motor_pool and motor_pool.ground_fire and motor_pool.ground_fire.launch(shooter, target, dist):
		return
	if shooter.is_vehicle_gunner() and VehicleBrain.KINDS[shooter.vehicle.kind].has("missile_only"):
		return           # a TOW crew has no gun
	if not cannon.is_empty() and motor_pool and motor_pool.ground_fire and not motor_pool.ground_fire.spend(shooter.vehicle):
		return
	if not cannon.is_empty() and not turret:
		_fire_shell(shooter, target, eye, dist, maxf(expo, 0.6), skill, cannon)
		return
	if blast > 0.0:
		_fire_rocket(shooter, target, eye, dist, maxf(expo, 0.6), skill, blast)
		return
	var falloff := float(shooter.vehicle.stat("gun_falloff")) if shooter.is_vehicle_gunner() else float(shooter.stat("falloff"))
	var p := CombatMath.hit_chance(dist, expo, shooter.moving, shooter.suppression, skill, falloff)
	p *= CombatMath.ballistic_factor(dist, rid, skill, 3.0 if target.moving else 0.0)
	p *= shooter.burst_aim()
	if shooter.blind:
		p *= SoldierBrain.BLIND_HIT
		_count(_tk(shooter.team) + " blind shots")
	var hit := _rng.randf() < p
	_count(_tk(shooter.team) + " shots")
	shot.emit(eye, shooter.role if cannon.is_empty() else "cannon", shooter.team)
	# the shooter gives away where they are
	report_shot(target.team, shooter)
	var amount := _rng.randf_range(dmg[0], dmg[1])
	var stray := _rng.randf_range(dmg[0], dmg[1])
	var from_pos := shooter.pos
	var arrive := func() -> void:
		if turret:
			# inside the turret: the round meets the armour, the crew only hear it
			target.on_shot_at(from_pos, false, 0.0)
			if hit and motor_pool and target.vehicle:
				motor_pool.turret_round(target, amount, rid, from_pos)
		else:
			var up := target.alive()
			target.on_shot_at(from_pos, hit, amount)
			if hit:
				_count(_tk(shooter.team) + " hits")
				if shooter.has_method("landed_hit"):
					shooter.landed_hit(target, up and not target.alive())
			if up and not target.alive():
				_count("%s down by %s %s" % [_tk(target.team), _tk(shooter.team), shooter.role])
		if not hit and not turret and target.is_vehicle_gunner() and motor_pool:
			motor_pool.stray_round(target, stray, rid, from_pos)
		target.suppress(sup)
		# rounds landing close keep the target's buddies' heads down too
		for s in soldiers:
			if s != target and s.team == target.team and s.alive() and s.on_ground() and s.pos.distance_to(target.pos) < 3.0:
				s.suppress(sup)
	_in_flight.append([Ballistics.flight_time(rid, dist), arrive])
	if (shooter.id + int(_time * 10.0)) % 2 == 0 or shooter.role == "sniper":
		var to := target.pos + Vector3(0, CombatMath.CHEST_CROUCHED if target.crouched else CombatMath.CHEST_STANDING, 0)
		if not hit:
			to += Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-0.6, 1.0), _rng.randf_range(-1.5, 1.5))
		var from := shooter.pos + Basis(Vector3.UP, shooter.facing) * Vector3(0.14, 0.0, -0.9) + Vector3(0, eye.y - shooter.pos.y - 0.15, 0)
		_spawn_tracer(from, to, rid)


## An RPG: lands near the target (closer the better the shot), and the blast hurts and
## suppresses everyone close to the impact, behind low cover or not. The rocket flies its real
## time (slow off the launcher, then the motor), so the blast comes a little after the launch.
func _fire_rocket(shooter: SoldierBrain, target: SoldierBrain, eye: Vector3, dist: float, expo: float, skill: float, radius: float) -> void:
	var rid := shooter.round_id()
	var p := CombatMath.hit_chance(dist, expo, shooter.moving, shooter.suppression, skill, float(shooter.stat("falloff")))
	p *= CombatMath.ballistic_factor(dist, rid, skill, 3.0 if target.moving else 0.0)
	var miss := 0.6 if _rng.randf() < p * 1.5 else _rng.randf_range(3.0, 4.0 + dist * 0.06)
	var a := _rng.randf() * TAU
	rocket.emit(eye, shooter.team)
	var impact := target.pos + Vector3(cos(a), 0, sin(a)) * miss
	impact.y = ground_y(impact)
	report_shot(target.team, shooter)
	var dmg: Array = shooter.stat("damage")
	var full := _rng.randf_range(dmg[0], dmg[1])
	var from_pos := shooter.pos
	var who := _tk(shooter.team) + " rpg"
	_in_flight.append([Ballistics.flight_time(rid, dist), func() -> void: blast_at(impact, radius, full, from_pos, who)])
	_spawn_tracer(eye + Basis(Vector3.UP, shooter.facing) * Vector3(0.14, 0.0, -0.9), impact + Vector3(0, 0.5, 0), rid)


## A tank gun's shell at men in the open or behind a wall: bursts close to them, closer the better
## the shot. (At an armoured vehicle it goes through `fire` and meets the plate.)
func _fire_shell(shooter: SoldierBrain, target: SoldierBrain, eye: Vector3, dist: float, expo: float, skill: float, cannon: Dictionary) -> void:
	var rid := shooter.round_id()
	var p := CombatMath.hit_chance(dist, expo, shooter.moving, shooter.suppression, skill, float(shooter.vehicle.stat("gun_falloff")))
	p *= CombatMath.ballistic_factor(dist, rid, skill, 3.0 if target.moving else 0.0)
	var miss := 1.0 if _rng.randf() < p else _rng.randf_range(3.0, 5.0 + dist * 0.03)
	var a := _rng.randf() * TAU
	var impact := target.pos + Vector3(cos(a), 0, sin(a)) * miss
	impact.y = ground_y(impact)
	shot.emit(eye, "cannon", shooter.team)
	shooter.vehicle.last_shot = Time.get_ticks_msec()
	_count(_tk(shooter.team) + " tank shells")
	report_shot(target.team, shooter)
	var from_pos := shooter.pos
	var who := _tk(shooter.team) + " tank gun"
	_in_flight.append([Ballistics.flight_time(rid, dist), func() -> void: blast_at(impact, float(cannon["blast"]), float(cannon["damage"]), from_pos, who)])
	var barrel := Basis(Vector3.UP, shooter.facing) * Vector3(0, 0, -6.0)
	_spawn_tracer(eye + barrel, impact + Vector3(0, 0.5, 0), rid)


## Rounds and rockets in flight arrive.
func _update_in_flight(dt: float) -> void:
	var i := 0
	while i < _in_flight.size():
		var f: Array = _in_flight[i]
		f[0] = float(f[0]) - dt
		if float(f[0]) <= 0.0:
			_in_flight.remove_at(i)
			(f[1] as Callable).call()
			continue
		i += 1


## An explosion at `at`: damage falls off to nothing at `radius`; `from` is where it came from.
## A missile warhead on an aircraft is worth this many times its blast damage (direct hit, jet).
const MISSILE_ON_AIR := 1.6
## and goes off when it passes this close to an aircraft's middle without striking it (m).
const MISSILE_FUZE := 4.0


func blast_at(at: Vector3, radius: float, damage: float, from: Vector3, who := "blast") -> void:
	if mirror:
		# the host does the damage; here only the fireball and the bang
		blast.emit(at)
		_spawn_blast(at)
		return
	if motor_pool:
		motor_pool.blast(at, radius, damage)
	if range_targets:
		range_targets.blast(at, radius)
	if not air_targets.is_empty():
		EnemyAirWing.blast_aircraft(at, radius, damage, air_targets)
	if destructibles:
		# walls and buildings first: a wall this blast knocks down shelters nobody from it.
		# An RPG's shaped charge punches holes more than it knocks walls down.
		destructibles.blast(at, radius, damage, RPG_ON_WALLS if who.ends_with("rpg") else 1.0)
	for s in soldiers:
		if s.is_dead() or not s.on_ground():
			continue
		var d := s.pos.distance_to(at)
		if d < radius * 1.8:
			s.suppression = minf(1.0, s.suppression + 0.6 * (1.0 - d / (radius * 1.8)))
		if d < radius:
			var k := 1.0 - d / radius
			if d > 1.0 and (s.dug_in or _sheltered(at, s)):
				k *= SHELTER       # a wall or building between him and the burst takes most of it
			var up := s.alive()
			s.on_shot_at(from, k > 0.15, damage * k * k, true)
			if up and not s.alive():
				_count("%s down by %s" % [_tk(s.team), who])
	blast.emit(at)
	_spawn_blast(at)


## A cannon shell bursting (the Gazelle's 20 mm HEI): fragments hurt soldiers and vehicles close
## by, a small flash and dust. No `blast` signal (no big bang for every shell); co-op: each game
## flies every round itself, so the host does the damage and the others only show the flash.
func small_blast(at: Vector3, radius: float, damage: float, from: Vector3) -> void:
	if not mirror:
		if motor_pool:
			motor_pool.blast(at, radius, damage * 0.5, true)
		if destructibles:
			destructibles.blast(at, radius * 1.4, damage * 0.6)
		for s in soldiers:
			if s.is_dead() or not s.on_ground():
				continue
			var d := s.pos.distance_to(at)
			if d < radius * 2.5:
				s.suppression = minf(1.0, s.suppression + 0.35 * (1.0 - d / (radius * 2.5)))
			if d < radius:
				var k := 1.0 - d / radius
				s.on_shot_at(from, k > 0.3, damage * k)
	if _blasts.size() < 40:
		_spawn_blast(at, 0.22)


func _spawn_blast(at: Vector3, size := 1.0) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 1.0
	sm.height = 2.0
	sm.radial_segments = 10
	sm.rings = 5
	mi.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.7, 0.3, 0.9)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	mi.global_position = at + Vector3(0, 0.8 * size, 0)
	_blasts.append([mi, 0.0, size])


func _update_blasts(dt: float) -> void:
	var i := 0
	while i < _blasts.size():
		var bl: Array = _blasts[i]
		bl[1] = float(bl[1]) + dt
		var t: float = bl[1]
		var mi: MeshInstance3D = bl[0]
		if t > 1.6:
			mi.queue_free()
			_blasts.remove_at(i)
			continue
		var m := mi.material_override as StandardMaterial3D
		var sz: float = bl[2] if bl.size() > 2 else 1.0
		mi.scale = Vector3.ONE * (1.0 + t * 4.0) * sz
		# fireball, then grey dust
		var fire := clampf(1.0 - t / 0.25, 0.0, 1.0)
		m.albedo_color = Color(0.45, 0.42, 0.38).lerp(Color(1.0, 0.7, 0.3), fire)
		m.albedo_color.a = 0.85 * (1.0 - t / 1.6)
		mi.position.y += dt * 1.5
		i += 1


## The obstacles that matter right now: near the aircraft or any friendly on the ground.
## Keeps line-of-sight checks cheap with whole villages on the map.
func _update_active() -> void:
	var centres: Array[Vector3] = []
	if heli:
		centres.append(heli.global_position if heli.is_inside_tree() else heli.position)
	for h: Node3D in other_aircraft:
		if is_instance_valid(h):
			centres.append(h.global_position if h.is_inside_tree() else h.position)
	var garrison_at: Array[Vector3] = []
	for s in soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.on_ground() and not s.is_dead():
			if s.garrison:
				# a garrison doesn't wake its neighbours, but its walls count while it fights
				var near := false
				for p in garrison_at:
					if p.distance_to(s.pos) < 120.0:
						near = true
						break
				if not near:
					garrison_at.append(s.pos)
			else:
				centres.append(s.pos)
	if motor_pool:
		for v in motor_pool.vehicles:
			if v.player and not v.destroyed and not v.occupants().is_empty():
				centres.append(v.pos)       # the player out in the tank
	_wake_sites(centres)
	centres.append_array(garrison_at)
	var r2 := ACTIVE_RADIUS * ACTIVE_RADIUS
	_box_grid_n = -1
	obstacles.clear()
	for box in all_obstacles:
		var c := box.get_center()
		for p in centres:
			if (c.x - p.x) * (c.x - p.x) + (c.z - p.z) * (c.z - p.z) < r2:
				obstacles.append(box)
				break


## One step of a door-gun round, from `a` to `b`. Hits the first soldier on the ground whose body
## the step passes through (a 0.35 m thick column, lower when crouched), puts the heads down of
## anyone it passes close to, and stops on walls, crates and buildings. Returns true if it hit.
## `shooter`: where the round was fired from (another player's aircraft in co-op); INF = ours.
## On a co-op client (`mirror`) rounds stop on soldiers and walls but hurt nobody: the host's copy
## of each round does that.
## Structures knocked down (Destructibles): their old boxes leave sight, fire and movement,
## what is left (wall stubs, a rubble mound) takes their place.
const RPG_ON_WALLS := 0.6            # an RPG's share of a rocket's effect on walls
const SHELTER := 0.35                # share of a blast that reaches a man behind a wall
const CRUSH := [90.0, 160.0]         # a building falling in on a man
const DEBRIS := 45.0                 # a wall bay falling on someone right beside it (less further off)
const DEBRIS_REACH := 3.5

func _on_obstacles_changed(removed: Array, added: Array) -> void:
	for b: AABB in removed:
		all_obstacles.erase(b)
		obstacles.erase(b)
	var low: Array[AABB] = []
	for b: AABB in added:
		all_obstacles.append(b)
		obstacles.append(b)          # dropped again by _update_active if far from the action
		if b.size.y < 1.6:
			low.append(b)
	_box_grid_n = -1                 # rebuild the hit grid
	# a rubble mound is cover to fight from
	for p in CombatMath.cover_spots(low):
		if CombatMath.push_out(p, obstacles, 0.45) == p:
			_cover.append(p)


## A town's house came down. Only the houses a fight goes on among are in our list (add_houses, GermanyBattle.houses).
func _on_house_fell(standing: Array, rubble: Array) -> void:
	var removed := []
	var added := []
	for i in standing.size():
		if all_obstacles.has(standing[i]):
			removed.append(standing[i])
			added.append(rubble[i])
	if not removed.is_empty():
		_on_obstacles_changed(removed, added)


## A bay of wall or a whole building came down: whoever was in it or right beside it is hurt
## (a building falling in on a man mostly kills him), and everyone close keeps his head down.
func _on_structure_fell(f: AABB, _kind: String, big: bool) -> void:
	var c := f.get_center()
	collapsed.emit(Vector3(c.x, f.position.y, c.z), big)
	if mirror:
		return
	var reach := DEBRIS_REACH * (1.5 if big else 1.0)
	for s in soldiers:
		if s.is_dead() or not s.on_ground():
			continue
		var p := Vector2(s.pos.x, s.pos.z)
		var r := Rect2(f.position.x, f.position.z, f.size.x, f.size.z)
		var d := Vector2(maxf(maxf(r.position.x - p.x, p.x - r.end.x), 0.0), maxf(maxf(r.position.y - p.y, p.y - r.end.y), 0.0)).length()
		# (+4 m: a sniper up on a room built on the roof comes down with it)
		if d > reach + 4.0 or s.pos.y > f.end.y + 4.0 or s.pos.y < f.position.y - 3.0:
			continue
		s.suppression = minf(1.0, s.suppression + 0.5)
		if big and d < 0.5 and s.pos.y > f.position.y + 2.5:
			# up on the roof: down with it, onto the rubble
			s.pos.y = ground_y(s.pos) + Destructibles.RUBBLE_H
			s.perch = false
		var dmg := 0.0
		if big and d < 0.5:
			dmg = _rng.randf_range(CRUSH[0], CRUSH[1])
		elif d < reach:
			dmg = DEBRIS * (1.0 - d / reach) * (1.6 if big else 1.0)
		if dmg > 0.0:
			var up := s.alive()
			s.on_shot_at(Vector3(c.x, s.pos.y, c.z), true, dmg, true)
			if up and not s.alive():
				_count("%s down by collapse" % _tk(s.team))


## Is there a wall or building between a burst at `at` and the man `s` (his chest)?
func _sheltered(at: Vector3, s: SoldierBrain) -> bool:
	var b := s.pos + Vector3(0, (CombatMath.EYE_CROUCHED if s.crouched else CombatMath.EYE_STANDING) * 0.7, 0)
	var a := at + Vector3(0, 0.3, 0)
	a += (b - a).normalized() * 0.4      # off the face it burst on, so only a wall in between counts
	if destructibles:
		return destructibles.segment_hit(a, b) != Vector3.INF     # every structure, near the action or not
	for box in all_obstacles:
		if CombatMath.segment_hits_box(a, b, box):
			return true
	return false


## The gunner sight's laser from a to b: [the first point it touches on a wall, building or
## vehicle (Vector3.INF if none), 1 for a wall or building / 2 for a vehicle, the vehicle or null].
## Checks every building on the map (not just the ones near the action); hurts nobody.
func sight_ray(a: Vector3, b: Vector3) -> Array:
	var best := INF
	var out := [Vector3.INF, 0, null]
	for box in all_obstacles:
		var hit = box.intersects_segment(a, b)
		if hit != null:
			var d := a.distance_squared_to(hit)
			if d < best:
				best = d
				out = [hit, 1, null]
	if motor_pool:
		var vr := motor_pool.vehicle_ray(a, b)
		if vr[1] != null and a.distance_squared_to(vr[0]) <= best:
			out = [vr[0], 2, vr[1]]
	return out


## What a fire control radar at `from` can find within `max_range`: enemy vehicles still in
## the fight and enemy aircraft in the air, as [{"pos", "air", "node"}]. The caller checks the
## hills in the way and its own scan arc.
func radar_contacts(from: Vector3, max_range: float) -> Array:
	var out := []
	var r2 := max_range * max_range
	if motor_pool:
		for v in motor_pool.vehicles:
			if v.destroyed or v.team != SoldierBrain.ENEMY:
				continue
			if from.distance_squared_to(v.pos) <= r2:
				out.append({"pos": v.pos, "air": false, "node": v})
	for a in air_targets:
		if not is_instance_valid(a) or a.dormant or a.fm.crashed:
			continue
		var p: Vector3 = a.global_position
		if from.distance_squared_to(p) <= r2:
			out.append({"pos": p, "air": not a.fm.on_ground, "node": a})
	return out


## A door-gun round striking the ground or a wall at `at`: everyone within IMPACT_RADIUS gets
## his head pushed down, more the closer it lands (a burst walking round a position pins it
## even when it hits nobody).
const IMPACT_RADIUS := 8.0
const IMPACT_SUPPRESS := 0.12

func round_impact(at: Vector3) -> void:
	if mirror:
		return
	var r2 := IMPACT_RADIUS * IMPACT_RADIUS
	_refresh_hit_grids()
	var c0 := _hit_cell(at.x - IMPACT_RADIUS - 1.0, at.z - IMPACT_RADIUS - 1.0)
	var c1 := _hit_cell(at.x + IMPACT_RADIUS + 1.0, at.z + IMPACT_RADIUS + 1.0)
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var men = _man_grid.get(Vector2i(cx, cz))
			if men == null:
				continue
			for s: SoldierBrain in men:
				if not s.alive() or not s.on_ground():
					continue
				var d2 := s.pos.distance_squared_to(at)
				if d2 < r2:
					s.suppress(IMPACT_SUPPRESS * (1.0 - sqrt(d2) / IMPACT_RADIUS))


func bullet_step(a: Vector3, b: Vector3, shooter := Vector3.INF) -> bool:
	if shooter == Vector3.INF:
		shooter = heli.global_position
	if not air_targets.is_empty() and _air_step(a, b, shooter):
		return true
	if Bullets.step_clear:
		return false        # high over everything on the ground
	if range_targets and range_targets.bullet_step(a, b):
		return true
	if motor_pool and motor_pool.bullet_step(a, b):
		return true
	_refresh_hit_grids()
	# only the grid cells the step (plus the near-miss reach round a man) passes over
	var lo := Vector2(minf(a.x, b.x), minf(a.z, b.z))
	var hi := Vector2(maxf(a.x, b.x), maxf(a.z, b.z))
	var c0 := _hit_cell(lo.x - MAN_REACH, lo.y - MAN_REACH)
	var c1 := _hit_cell(hi.x + MAN_REACH, hi.y + MAN_REACH)
	var brute := (c1.x - c0.x + 1) * (c1.y - c0.y + 1) > HIT_MAX_CELLS    # a very long step
	var stop := false
	var wall := AABB()
	if brute:
		for box in obstacles:
			if CombatMath.segment_hits_box(a, b, box):
				stop = true
				wall = box
				break
	else:
		var b0 := _hit_cell(lo.x, lo.y)
		var b1 := _hit_cell(hi.x, hi.y)
		for cx in range(b0.x, b1.x + 1):
			for cz in range(b0.y, b1.y + 1):
				var boxes = _box_grid.get(Vector2i(cx, cz))
				if boxes == null:
					continue
				for box: AABB in boxes:
					if CombatMath.segment_hits_box(a, b, box):
						stop = true
						wall = box
						break
				if stop:
					break
			if stop:
				break
	if stop and destructibles and not mirror and Bullets.step_round != "":
		destructibles.round_hit(wall, a, b, Bullets.step_round)   # .50 cal and up chew mud brick
	var seg := b - a
	var len2 := seg.length_squared()
	if len2 < 1e-6:
		return stop
	if brute:
		for s in soldiers:
			if _round_meets(s, a, seg, len2, shooter):
				return true
		return stop
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var men = _man_grid.get(Vector2i(cx, cz))
			if men == null:
				continue
			for s: SoldierBrain in men:
				if _round_meets(s, a, seg, len2, shooter):
					return true
	return stop


## One round's step (from a, along seg) and one soldier: true if it hits him; a near miss keeps
## his head down.
func _round_meets(s: SoldierBrain, a: Vector3, seg: Vector3, len2: float, shooter: Vector3) -> bool:
	if not s.alive() or not s.on_ground():
		return false
	var top := CombatMath.EYE_CROUCHED + 0.15 if s.crouched else CombatMath.EYE_STANDING + 0.15
	# closest point of the step to the soldier's centre line
	var c := s.pos + Vector3(0, top * 0.5, 0)
	var t := clampf((c - a).dot(seg) / len2, 0.0, 1.0)
	var p := a + seg * t
	var flat := Vector2(p.x - s.pos.x, p.z - s.pos.z).length()
	if round_in_body(s, a, seg):
		if not mirror:
			s.on_shot_at(shooter, true, _gun_damage(s))
		return true
	if flat < 3.0 and p.y < s.pos.y + top + 2.0 and not mirror:
		s.suppress(0.08)
	return false


## Does a round's step (from a, along seg) pass through this man? His body is an upright cylinder
## from his boots to the top of his head: the part of the step between those heights has to come
## within BODY_RADIUS of his middle, so a round coming down steeply counts on the head and legs too.
const BODY_RADIUS := 0.35

static func round_in_body(s: SoldierBrain, a: Vector3, seg: Vector3) -> bool:
	var top := CombatMath.EYE_CROUCHED + 0.15 if s.crouched else CombatMath.EYE_STANDING + 0.15
	var lo := s.pos.y - a.y
	var hi := lo + top
	var t0 := 0.0
	var t1 := 1.0
	if absf(seg.y) < 1e-6:
		if lo > 0.0 or hi < 0.0:
			return false
	else:
		t0 = maxf(0.0, minf(lo / seg.y, hi / seg.y))
		t1 = minf(1.0, maxf(lo / seg.y, hi / seg.y))
		if t0 > t1:
			return false
	var to := Vector2(s.pos.x - a.x, s.pos.z - a.z)
	var along := Vector2(seg.x, seg.z)
	var l2 := along.length_squared()
	var t := clampf(to.dot(along) / l2, t0, t1) if l2 > 1e-9 else t0
	return to.distance_squared_to(along * t) < BODY_RADIUS * BODY_RADIUS


## What an aircraft's gun round (Bullets.step_round) does to the man it hits. An insurgent has no
## body armour: one full-power 7.62 mm round or bigger kills him outright (over 200 = dead, not
## wounded). Our own men keep the chance their plates and the medics give them.
const GUN_KILL_CAL := 7.62
const GUN_KILL := 250.0

func _gun_damage(s: SoldierBrain) -> float:
	var rid := Bullets.step_round if Bullets.step_round != "" else "762x51"
	if s.team == SoldierBrain.ENEMY and float(Ballistics.terminal(rid).get("cal", 7.62)) >= GUN_KILL_CAL:
		return GUN_KILL
	return _rng.randf_range(45.0, 70.0)


## Rounds in flight: hundreds of steps a frame (every AI door gun too), each looking only at the
## walls and men in the grid cells it crosses instead of every one near the action.
const HIT_CELL := 32.0
const MAN_REACH := 4.0          # m: the near-miss reach (3 m) plus a frame or two of walking
const HIT_MAX_CELLS := 36
var _box_grid := {}             # Vector2i -> Array[AABB]: `obstacles`, by every cell they cover
var _box_grid_of: Array[AABB] = []
var _box_grid_n := -1
var _man_grid := {}             # Vector2i -> Array[SoldierBrain]: alive, on the ground
var _man_grid_frame := -1
var _man_grid_n := -1


func _hit_cell(x: float, z: float) -> Vector2i:
	return Vector2i(floori(x / HIT_CELL), floori(z / HIT_CELL))


func _refresh_hit_grids() -> void:
	if not is_same(_box_grid_of, obstacles) or _box_grid_n != obstacles.size():
		_box_grid_of = obstacles
		_box_grid_n = obstacles.size()
		_box_grid.clear()
		for box in obstacles:
			var c0 := _hit_cell(box.position.x, box.position.z)
			var c1 := _hit_cell(box.end.x, box.end.z)
			for cx in range(c0.x, c1.x + 1):
				for cz in range(c0.y, c1.y + 1):
					var k := Vector2i(cx, cz)
					if not _box_grid.has(k):
						_box_grid[k] = []
					(_box_grid[k] as Array).append(box)
	var frame := Engine.get_physics_frames()
	if frame != _man_grid_frame or _man_grid_n != soldiers.size():
		_man_grid_frame = frame
		_man_grid_n = soldiers.size()
		_man_grid.clear()
		for s in soldiers:
			if not s.alive() or not s.on_ground():
				continue
			var k := _hit_cell(s.pos.x, s.pos.z)
			if not _man_grid.has(k):
				_man_grid[k] = []
			(_man_grid[k] as Array).append(s)


## A round's step passing through an enemy aircraft: its hit zones and armour decide what it does
## (Bullets.step_round / step_speed say what the round is). Not the aircraft that fired it.
func _air_step(a: Vector3, b: Vector3, shooter: Vector3) -> bool:
	var seg := b - a
	var len := seg.length()
	if len < 1e-4:
		return false
	var mid := (a + b) * 0.5
	var reach := len * 0.5 + EnemyRounds.NEAR
	for h: Helicopter in air_targets:
		if not is_instance_valid(h):
			continue
		var c := h.global_position
		if c.distance_squared_to(mid) > reach * reach or h.fm.crashed or not h.visible:
			continue
		if c.distance_to(shooter) < 25.0 or EnemyRounds._seg_dist(a, b, c) > EnemyRounds.NEAR:
			continue
		var rid := Bullets.step_round if Bullets.step_round != "" else "762x51"
		var res := h.take_round(a, seg / len, 0.0 if mirror else EnemyAirWing.air_damage(rid), len, rid, Bullets.step_speed)
		if res["hit"]:
			if h.fx:
				h.fx.spark(res["point"])
			return true
	return false


## A missile's step from a to b striking an enemy aircraft: the warhead goes off on its hit zones
## (HEAT: burst plus jet through whatever is behind), enough to bring down any helicopter it hits
## squarely. Rifle-calibre `_air_step` rules would let a missile bounce off a Mi-8 skin.
func missile_air_step(a: Vector3, b: Vector3, damage: float) -> bool:
	if air_targets.is_empty():
		return false
	var seg := b - a
	var len := seg.length()
	if len < 1e-4:
		return false
	var mid := (a + b) * 0.5
	var reach := len * 0.5 + EnemyRounds.NEAR + 4.0
	for h: Helicopter in air_targets:
		if not is_instance_valid(h) or h.fm.crashed or not h.visible:
			continue
		var c := h.global_position
		if c.distance_squared_to(mid) > reach * reach:
			continue
		if EnemyRounds._seg_dist(a, b, c) > EnemyRounds.NEAR + 4.0:
			continue
		var dmg := 0.0 if mirror else damage * MISSILE_ON_AIR
		var res := h.take_round(a, seg / len, dmg, len + 1.0, "atgm", 0.0)
		if res["hit"]:
			return true
		# a near miss: the fuze's graze/proximity function sets it off beside the aircraft and the
		# blast and fragments go into it (aimed at its middle from the closest point of the pass)
		var hp := h.aim_point()
		var t := clampf((hp - a).dot(seg) / (len * len), 0.0, 1.0)
		var close := a + seg * t
		if close.distance_to(hp) < MISSILE_FUZE and t < 1.0:
			var to := (hp - close).normalized() if close.distance_to(hp) > 0.05 else seg / len
			h.take_round(close - to * 0.3, to, dmg * 0.6, MISSILE_FUZE + 3.0, "atgm", 0.0)
			return true
	return false


## Squad 0's order ("guard" for the enemy).
func order(team: int) -> String:
	return local_squad().order if team == SoldierBrain.FRIENDLY else "guard"


## The order this soldier's squad is under.
func order_of(b: SoldierBrain) -> String:
	return squad_for(b).order if b.team == SoldierBrain.FRIENDLY else "guard"


## Where this soldier should be in the formation right now.
func formation_anchor(b: SoldierBrain) -> Vector3:
	var sq := squad_for(b)
	var lead := leader_of(sq) if b.team == SoldierBrain.FRIENDLY else leader(b.team)
	if b.team == SoldierBrain.FRIENDLY and sq.order == "advance" and lead:
		var f := (sq.objective - lead.pos)
		f.y = 0.0
		f = f.normalized() if f.length() > 0.1 else Vector3.FORWARD
		if b == lead:
			return sq.objective
		var right := f.cross(Vector3.UP)
		var k := _rank(b)
		var side := -1.0 if k % 2 == 1 else 1.0
		var rank := float((k + 1) / 2)
		var q := lead.pos - f * rank * 3.5 + right * side * rank * 3.5
		q.y = ground_y(q)
		return q
	# regroup: a ring around the rally point, leader in the middle
	if b == lead:
		return sq.rally
	var k2 := _rank(b)
	var a := TAU * float(k2) / float(maxi(1, _alive_on_ground_like(b) - 1))
	var p := sq.rally + Vector3(sin(a), 0, cos(a)) * 4.0
	p.y = ground_y(p)
	return p


## The first of the team on the ground (squad 0's for friendlies).
func leader(team: int) -> SoldierBrain:
	if team == SoldierBrain.FRIENDLY:
		return leader_of(local_squad())
	for s in soldiers:
		if s.team == team and s.alive() and s.on_ground() and not s.holds_post:
			return s
	return null


func leader_of(sq: Squad) -> SoldierBrain:
	for s in soldiers:
		if _in_squad(s, sq) and s.alive() and s.on_ground() and not s.holds_post:
			return s
	return null


## Whether `s` moves with `b` (same team, and the same squad for friendlies).
func _same_unit(s: SoldierBrain, b: SoldierBrain) -> bool:
	if s.team != b.team:
		return false
	return b.team != SoldierBrain.FRIENDLY or squad_of.get(s.id, 0) == squad_of.get(b.id, 0)


## Position among the living teammates on the ground (0 = leader).
func _rank(b: SoldierBrain) -> int:
	var k := 0
	for s in soldiers:
		if s == b:
			return k
		if _same_unit(s, b) and s.alive() and s.on_ground() and not s.holds_post:
			k += 1
	return k


func _alive_on_ground_like(b: SoldierBrain) -> int:
	var n := 0
	for s in soldiers:
		if _same_unit(s, b) and s.alive() and s.on_ground() and not s.holds_post:
			n += 1
	return n


func _alive_on_ground(sq: Squad) -> int:
	var n := 0
	for s in soldiers:
		if _in_squad(s, sq) and s.alive() and s.on_ground() and not s.holds_post:
			n += 1
	return n


func movers(team: int) -> int:
	var n := 0
	for s in soldiers:
		if s.team == team and s.state == SoldierBrain.State.TAKE_COVER:
			n += 1
	return n


## Teammates of `b` (its squad, for friendlies) dashing between cover right now.
func movers_of(b: SoldierBrain) -> int:
	var n := 0
	for s in soldiers:
		if _same_unit(s, b) and s.state == SoldierBrain.State.TAKE_COVER:
			n += 1
	return n


func team_size(team: int) -> int:
	var n := 0
	for s in soldiers:
		if s.team == team and s.alive() and s.on_ground() and not s.holds_post:
			n += 1
	return n


## How many of `b`'s unit (its squad, for friendlies) are up and on the ground.
func team_size_of(b: SoldierBrain) -> int:
	return _alive_on_ground_like(b)


## Just outside the cabin door, on the soldier's seat side, of its squad's aircraft.
func door_point(b: SoldierBrain) -> Vector3:
	var sq := squad_for(b)
	var d := sq.def()
	var side := -1.0 if b.slot % 2 == 0 else 1.0
	var p := sq.heli.global_transform * Vector3(side * (d.cabin_half_width + 1.35), 0, d.door_z)
	if d.ramp_exit != Vector3.ZERO:       # rear-loader: up the ramp
		p = sq.heli.global_transform * (d.ramp_exit + Vector3(side * 0.5, 0, 1.2))
	if d.rear_jump:                       # where he jumps up onto the rear sill from
		p = sq.heli.global_transform * (d.ramp_exit * Vector3(side, 1, 1))
	p.y = ground_y(p)
	return p


## Where a soldier on his way aboard runs to next: door_point, but round the tail end of an
## aircraft with a rear sill instead of through its hull and its open clamshells.
func board_point(b: SoldierBrain) -> Vector3:
	var door := door_point(b)
	var sq := squad_for(b)
	var d := sq.def()
	if not d.rear_jump:
		return door
	var x := sq.heli.global_transform
	var at := x.affine_inverse() * b.pos
	var lane := (x.affine_inverse() * door).x
	var behind := d.ramp_exit.z + 1.6     # clear of the open doors
	var side := -1.0 if at.x < 0.0 else 1.0
	var p := Vector3(lane, 0.0, behind)
	if at.z > d.ramp_exit.z - 1.0 and absf(at.x - lane) < 0.6:
		return door                          # lined up: straight in
	if at.z < behind - 0.7:
		p = Vector3(side * REAR_BERTH, 0.0, behind)
		if at.z < -4.0 and absf(at.x) < REAR_BERTH - 1.0:
			p.z = -2.0                       # from ahead: round the nose first
	p = x * p
	p.y = ground_y(p)
	return p


# --- DROP / BOARD ------------------------------------------------------------------------
func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_B and controls:
		controls.action.emit("drop")


func _on_action(id: String) -> void:
	if id != "drop":
		return
	if mirror:
		order_requested.emit("drop")      # co-op client: the host's game moves our squad
	else:
		request_drop()


## Riders in the squad's aircraft (squad 0's by default).
func aboard(sq: Squad = null) -> int:
	if sq == null:
		sq = local_squad()
	var n := 0
	for s in soldiers:
		if _in_squad(s, sq) and s.state == SoldierBrain.State.RIDING:
			n += 1
	return n


## Riders who can get out and fight (the wounded stay in the cabin).
func fit_aboard(sq: Squad = null) -> int:
	if sq == null:
		sq = local_squad()
	var n := 0
	for s in soldiers:
		if _in_squad(s, sq) and s.state == SoldierBrain.State.RIDING and not s.wounded and not keep_aboard.has(s.id):
			n += 1
	return n


## Friendlies on the ground that a pickup here would reach: [fit, wounded]. Anyone's squad, or
## a team holding its post: whoever is picked up joins this aircraft's squad.
func in_pickup_range(sq: Squad = null) -> Array:
	if sq == null:
		sq = local_squad()
	var fit := 0
	var hurt := 0
	if sq and sq.heli and sq.heli.def.plane and sq.heli.def.seats.is_empty():
		return [0, 0]
	for s in soldiers:
		if not _pickable(s, sq):
			continue
		if s.state == SoldierBrain.State.WOUNDED:
			hurt += 1
		else:
			fit += 1
	return [fit, hurt]


## On the ground near the aircraft and not already running to another pilot's aircraft.
func _pickable(s: SoldierBrain, sq: Squad) -> bool:
	if s.team != SoldierBrain.FRIENDLY or not s.on_ground() or s.is_dead() or s.garrison:
		return false
	if s.pos.distance_to(sq.heli.global_position) > PICKUP_RANGE:
		return false
	if s.state == SoldierBrain.State.BOARD and squad_of.get(s.id, 0) != sq.id:
		return false
	# another pilot's squad standing next to their own landed aircraft stays theirs
	var own: Squad = squads.get(squad_of.get(s.id, -1))
	if own and own != sq and own.heli and own.heli.is_landed() and s.pos.distance_to(own.heli.global_position) < s.pos.distance_to(sq.heli.global_position):
		return false
	return true


## DROP / PICK UP button: landed with fit troops aboard, they get out; otherwise everyone on the
## ground within PICKUP_RANGE runs back and boards, carrying their wounded, wherever you landed.
func request_drop(sq: Squad = null) -> void:
	if sq == null:
		sq = local_squad()
	var h := sq.heli
	if sq.boarding:
		_say("WAITING FOR %d TO BOARD" % _count_state(SoldierBrain.State.BOARD, sq), 2.0, sq)
		return
	if fit_aboard(sq) > 0:
		if sq.roping or sq.rope_pending:
			_say("FAST-ROPING: HOLD THE HOVER", 2.0, sq)
			return
		if not h.is_landed():
			if h.def.plane and sq.para and sq.para.fitted():
				sq.para.press()
				return
			if h.def.plane:
				_say("LAND AND STOP TO LET THE TROOPS OUT", 2.5, sq)
				return
			var why := hover_problem_of(h)
			if why != "":
				_say(why, 2.5, sq)
				return
			h.set_cabin_doors(true)
			sq.rope_pending = true
			_say("ROPES OUT: HOLD THE HOVER", 2.5, sq)
			return
		h.set_cabin_doors(true)
		sq.drop_pending = true
		_say("DOORS OPEN: TROOPS OUT", 2.0, sq)
		return
	if sq.def().seats.is_empty():
		# a gunship (AH-6, door-gun Gazelle) has no cabin: nobody can board it
		_say("NO ROOM FOR TROOPS IN THE %s" % sq.def().display_name, 2.5, sq)
		return
	if h.hold_full:
		_say("NO ROOM: THE HOLD IS FULL OF CARGO", 2.5, sq)
		return
	if not h.is_landed():
		_say("LAND NEAR THE SQUAD TO PICK THEM UP", 2.0, sq)
		return
	var runners: Array = []
	var hurt: Array = []
	_board(soldiers, sq, runners, hurt)
	for s in soldiers:
		# still on their way out of the door: back in as soon as they are down
		if s.state == SoldierBrain.State.DISMOUNT and _in_squad(s, sq):
			s.called_back = true
			runners.append(s)
	if runners.is_empty():
		_say("NO TROOPS WITHIN %d M" % int(PICKUP_RANGE) if hurt.is_empty() else "NOBODY LEFT TO CARRY THE WOUNDED", 2.5, sq)
		return
	_board_wounded(runners, hurt, sq)


## Some soldiers on the ground (a downed crew) run for squad `sq`'s landed aircraft on their own,
## carrying their wounded, whatever is aboard. Returns how many are coming.
func call_aboard(who: Array, sq: Squad = null) -> int:
	if sq == null:
		sq = local_squad()
	if sq.def().seats.is_empty() or sq.heli.hold_full or not sq.heli.is_landed():
		return 0
	var runners: Array = []
	var hurt: Array = []
	_board(who, sq, runners, hurt)
	if runners.is_empty():
		return 0
	_board_wounded(runners, hurt, sq)
	return runners.size()


func _board(who: Array, sq: Squad, runners: Array, hurt: Array) -> void:
	for s: SoldierBrain in who:
		if not _pickable(s, sq) or s.state == SoldierBrain.State.BOARD:
			continue
		if s.state == SoldierBrain.State.WOUNDED:
			hurt.append(s)
		else:
			s.start_board()
			release_cover(s)
			squad_of[s.id] = sq.id
			runners.append(s)


func _board_wounded(runners: Array, hurt: Array, sq: Squad) -> void:
	var h := sq.heli
	# each wounded soldier gets the nearest free buddy
	var carried := 0
	for w in hurt:
		var best: SoldierBrain = null
		for r in runners:
			if r.carrying == null and (best == null or r.pos.distance_to(w.pos) < best.pos.distance_to(w.pos)):
				best = r
		if best:
			best.carry(w)
			squad_of[w.id] = sq.id
			carried += 1
	h.set_cabin_doors(true)
	sq.boarding = true
	_say("PICKUP: %d COMING%s" % [runners.size(), "" if carried == 0 else ", CARRYING %d WOUNDED" % carried], 2.5, sq)


# --- back at the base: replacements -----------------------------------------------------
## Squad members killed in action that nobody has replaced yet.
func replacements_needed(sq: Squad = null) -> int:
	if sq == null:
		sq = local_squad()
	var n := 0
	for s in soldiers:
		if s.is_dead() and group_of.get(s.id, "") == sq.group and not _replaced.has(s.id):
			n += 1
	return n


## Landed at the base: fresh soldiers walk out of the barracks to fill the seats of the squad's
## dead, and squad members on the ground within `radius` of `base` get back in too. Returns
## [replacements sent, soldiers re-boarding]. Co-op client: asks the host, returns [0, 0].
func replenish_squad(base: Vector3, radius: float, sq: Squad = null) -> Array:
	if mirror:
		replenish_requested.emit(base, radius)
		return [0, 0]
	if sq == null:
		sq = local_squad()
	var h := sq.heli
	if h == null or not h.is_landed():
		return [0, 0]
	var seats := sq.def().seats.size()
	var taken := aboard(sq) + _count_state(SoldierBrain.State.BOARD, sq)
	var runners := 0
	for s in soldiers:
		if group_of.get(s.id, "") != sq.group or not s.on_ground() or not s.alive() or s.state == SoldierBrain.State.BOARD:
			continue
		if Vector2(s.pos.x - base.x, s.pos.z - base.z).length() > radius or taken >= seats:
			continue
		s.start_board()
		release_cover(s)
		squad_of[s.id] = sq.id
		runners += 1
		taken += 1
	var fresh := 0
	for i in soldiers.size():
		var dead: SoldierBrain = soldiers[i]
		if taken >= seats:
			break
		if not dead.is_dead() or group_of.get(dead.id, "") != sq.group or _replaced.has(dead.id):
			continue
		_replaced[dead.id] = true
		var k := fresh
		var at := barracks + Vector3((k % 4 - 1.5) * 1.6, 0, (k / 4) * 1.6)
		at.y = ground_y(at)
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.FRIENDLY, at)
		b.callsign = dead.callsign
		b.set_role(dead.role)
		b.slot = dead.slot
		b.is_leader = dead.is_leader
		group_of[b.id] = sq.group
		squad_of[b.id] = sq.id
		_add(b)
		b.start_board()
		fresh += 1
		taken += 1
	if runners + fresh > 0:
		h.set_cabin_doors(true)
		sq.boarding = true
	return [fresh, runners]


## Seats in the squad's aircraft with nobody in them or walking to them.
func free_seats(sq: Squad = null) -> int:
	if sq == null:
		sq = local_squad()
	return maxi(0, sq.def().seats.size() - aboard(sq) - _count_state(SoldierBrain.State.BOARD, sq))


## Landed at the base, the pilot asks for more troops: up to `count` fresh soldiers (a fire team)
## walk out of the barracks and take empty seats, so a big aircraft (the Chinook) can carry far
## more than the squad it started with. They join the squad (next formation places, callsigns
## Fox 1-4, Golf 1-4...). Returns how many were sent. Co-op client: asks the host, returns -1.
func request_troops(count := TROOP_REQUEST, sq: Squad = null) -> int:
	if mirror:
		order_requested.emit("troops")
		return -1
	if sq == null:
		sq = local_squad()
	var h := sq.heli
	if h == null or not h.is_landed():
		return 0
	var n := mini(count, free_seats(sq))
	if n <= 0:
		return 0
	var next := 0                    # the next formation place in the squad
	for s in soldiers:
		if group_of.get(s.id, "") == sq.group:
			next = maxi(next, s.slot + 1)
	for k in n:
		var at := barracks + Vector3((k % 4 - 1.5) * 1.6, 0, 3.2 + (k / 4) * 1.6)
		at.y = ground_y(at)
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.FRIENDLY, at)
		b.slot = next + k
		b.callsign = squad_callsign(sq.id, b.slot)
		b.set_role(squad_role(b.slot))
		group_of[b.id] = sq.group
		squad_of[b.id] = sq.id
		_add(b)
		b.start_board()
	h.set_cabin_doors(true)
	sq.boarding = true
	return n


## The pilot is changing aircraft at the base: everyone riding gets out and waits beside it
## (the ground crew sends them aboard the new one, as many as it seats).
func unload_for_swap(sq: Squad = null) -> int:
	if sq == null:
		sq = local_squad()
	var h := sq.heli
	var n := 0
	var healed := []
	for s in soldiers:
		if not _in_squad(s, sq) or (s.state != SoldierBrain.State.RIDING and s.state != SoldierBrain.State.BOARD):
			continue
		if s.wounded and s.state == SoldierBrain.State.RIDING:
			s.heal()                 # carried straight to the aid station at the base
			healed.append(s)
		var side := -1.0 if n % 2 == 0 else 1.0
		var at := h.global_transform * Vector3(side * (5.0 + (n / 2) * 0.2), 0, -3.0 + (n / 2) * 1.5)
		at.y = ground_y(at)
		at = CombatMath.clear_spot(at, obstacles, 0.8)
		if s.state == SoldierBrain.State.BOARD:
			s.abort_board()
		_put_down(s, at)
		n += 1
	if not healed.is_empty():
		wounded_treated.emit(healed)
	sq.boarding = false
	sq.rally = h.global_transform * Vector3(-8, 0, 0)
	sq.rally.y = ground_y(sq.rally)
	sq.order = "regroup"
	sq.has_objective = false
	sq.regroup_time = 0.0
	return n


## A round came through the cabin of the squad's aircraft: it hits one of the riders. Co-op
## client: asks the host.
func hit_passenger(sq: Squad = null) -> void:
	if mirror:
		passenger_hit_requested.emit()
		return
	if sq == null:
		sq = local_squad()
	var riding := []
	for s in soldiers:
		if _in_squad(s, sq) and s.state == SoldierBrain.State.RIDING:
			riding.append(s)
	if riding.is_empty():
		return
	var s: SoldierBrain = riding[_rng.randi() % riding.size()]
	var at := sq.heli.global_position
	s.on_shot_at(at, true, _rng.randf_range(40.0, 80.0))
	if not s.alive():
		s.pos = Vector3(at.x, ground_y(at), at.z)   # falls out
		_say("%s HIT IN THE CABIN" % s.callsign.to_upper(), 2.0, sq)


## Why we can't fast-rope right now ("" = we can): too high, too low or drifting.
func hover_problem() -> String:
	return hover_problem_of(heli)


func hover_problem_of(h: Helicopter) -> String:
	var gh: float = h.fm.pos.y - (h.fm.ground_height.call(h.fm.pos) if h.fm.ground_height.is_valid() else ground_y(h.fm.pos))
	var v := h.fm.vel
	if gh > ROPE_MAX_HEIGHT:
		return "TOO HIGH TO FAST-ROPE: DESCEND BELOW %d M" % int(ROPE_MAX_HEIGHT)
	if gh < ROPE_MIN_HEIGHT:
		return "LAND OR CLIMB TO %d M TO FAST-ROPE" % int(ROPE_MIN_HEIGHT)
	if Vector2(v.x, v.z).length() > ROPE_MAX_DRIFT or absf(v.y) > 2.0:
		return "HOLD A STEADY HOVER TO FAST-ROPE"
	return ""


func _start_fast_rope(sq: Squad) -> void:
	var d := sq.def()
	var x := sq.heli.global_transform
	var per_side := [0, 0]
	for s in soldiers:
		if not _in_squad(s, sq) or s.state != SoldierBrain.State.RIDING or s.wounded or keep_aboard.has(s.id):
			continue
		var seat: Vector3 = d.seats[_seat_of[s.id]]
		var side := -1.0 if seat.x < 0.0 else 1.0
		var i := 0 if side < 0 else 1
		var path: Array[Vector3] = [Vector3(side * d.cabin_half_width, d.cabin_floor, _door_z_clamp(seat.z, d)), Vector3(side * (d.cabin_half_width + 0.45), d.cabin_floor, d.door_z)]
		if d.ramp_exit != Vector3.ZERO:       # rear-loader: the ropes hang off the ramp
			path = [Vector3(side * 0.35, d.cabin_floor, seat.z), Vector3(side * 0.35, d.ramp_hinge.y, d.ramp_hinge.z + 0.8)]
		if d.rear_jump:
			path = d.way_aft(seat.z, side)
		s.pos = x * seat
		s.exit_frame = x
		s.facing = _yaw_of(_seat_xf(s, sq))
		s.low_seat = d.low_cabin
		s.low_roof = d.low_roof
		# one sill for both ropes: the two sides take turns
		s.start_fast_rope(path, d.rope_anchors[i], 0.5 + per_side[i] * 1.4 + (0.7 * i if d.rear_jump else 0.0))
		per_side[i] += 1
	sq.roping = true
	_set_rally(sq)


## Every frame while roping: soldiers follow the drifting helicopter; if the hover is lost,
## the ones not on a rope yet sit back down.
func _update_fast_rope(sq: Squad, dt: float) -> void:
	var h := sq.heli
	if sq.rope_pending and h.cabin_doors_open() > 0.85:
		sq.rope_pending = false
		if hover_problem_of(h) == "":
			_start_fast_rope(sq)
		else:
			_say("HOVER LOST: NOBODY WENT", 2.0, sq)
	var on_ropes := 0
	var waiting := 0
	var lost := hover_problem_of(h) != "" or h.is_landed() or h.fm.crashed
	for s in soldiers:
		if s.state != SoldierBrain.State.DISMOUNT or not s.fast_rope or not _in_squad(s, sq):
			continue
		s.exit_frame = h.global_transform
		if s.exit_delay > 0.0:
			s.pos = h.global_transform * (sq.def().seats[_seat_of[s.id]] as Vector3)   # still in the seat
		if s.can_cancel_exit():
			if lost and not h.is_landed():
				s.set_riding()
				waiting += 1
				continue
		on_ropes += 1
	if waiting > 0:
		_say("HOVER LOST: %d STAYED ABOARD" % waiting, 2.5, sq)
	if sq.roping and on_ropes == 0:
		sq.roping = false
		sq.rope_linger = 1.5
	sq.rope_linger -= dt
	_draw_ropes(sq.ropes, h, sq.roping or sq.rope_pending or sq.rope_linger > 0.0)


## Two ropes hanging from `h`'s rope anchors to the ground (made on first use into `ropes`).
func _draw_ropes(ropes: Array, h: Helicopter, show: bool) -> void:
	var d: AircraftDef = h.def if h and h.def else fallback_def()
	if ropes.is_empty():
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.12, 0.1, 0.08)
		for a in d.rope_anchors:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.035
			cm.bottom_radius = 0.035
			cm.height = 1.0
			cm.radial_segments = 6
			cm.material = m
			mi.mesh = cm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			ropes.append(mi)
	for i in ropes.size():
		var r: MeshInstance3D = ropes[i]
		r.visible = show and h != null and not h.is_landed()
		if not r.visible:
			continue
		var top: Vector3 = h.global_transform * d.rope_anchors[i]
		var len := maxf(top.y - ground_y(top), 0.1)
		r.global_transform = Transform3D(Basis().scaled(Vector3(1, len, 1)), Vector3(top.x, top.y - len * 0.5, top.z))


## Friendlies in state `st` (in squad `sq` if given).
func _count_state(st: int, sq: Squad = null) -> int:
	var n := 0
	for s in soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state == st and (sq == null or _in_squad(s, sq)):
			n += 1
	return n


func _start_dismount(sq: Squad) -> void:
	var d := sq.def()
	var x := sq.heli.global_transform
	if d.rear_jump:
		_start_rear_jump(sq)
		_set_rally(sq)
		return
	var per_side := [0, 0]
	for s in soldiers:
		if not _in_squad(s, sq) or s.state != SoldierBrain.State.RIDING or s.wounded or keep_aboard.has(s.id):
			continue
		var seat: Vector3 = d.seats[_seat_of[s.id]]
		var side := -1.0 if seat.x < 0.0 else 1.0
		var z := _door_z_clamp(seat.z, d)
		var path: Array[Vector3] = [
			x * Vector3(side * d.cabin_half_width, d.cabin_floor, z),
			x * Vector3(side * (d.cabin_half_width + 1.55), 0.0, z - 0.1),
		]
		if d.ramp_exit != Vector3.ZERO:   # rear-loader: down the middle and out over the ramp
			path = [
				x * Vector3(side * 0.35, d.cabin_floor, seat.z),
				x * Vector3(side * 0.35, d.ramp_hinge.y, d.ramp_hinge.z),
				x * (d.ramp_exit + Vector3(side * 0.6, 0.0, 1.5)),
			]
		if d.low_cabin:
			path.remove_at(0)
		elif d.low_roof:                  # along the middle to the opening first, not through the door post
			path.insert(0, x * Vector3(seat.x * 0.7, d.cabin_floor, z))
		var k: int = per_side[0 if side < 0 else 1]
		# then run clear of the blades' wash, fanning out, before looking to the rally point
		if d.ramp_exit != Vector3.ZERO:
			path.append(x * (d.ramp_exit + Vector3(side * (1.4 + 0.7 * (k % 3)), 0.0, 6.0)))
		else:
			path.append(x * Vector3(side * (d.cabin_half_width + 5.5), 0.0, z - 1.6 + 1.1 * (k % 4)))
		for i in range(path.size() - 2, path.size()):
			path[i].y = ground_y(path[i])
		per_side[0 if side < 0 else 1] = k + 1
		s.pos = x * seat
		s.facing = _yaw_of(_seat_xf(s, sq))
		s.low_seat = d.low_cabin
		s.low_roof = d.low_roof
		s.start_dismount(path, 0.5 + k * 0.6, d.ramp_exit == Vector3.ZERO)
	_set_rally(sq)


## Out of the back of an aircraft whose side doors are full of guns: the men nearest the sill go
## first, one behind the other down the aisle, jump off to their own side and run clear.
func _start_rear_jump(sq: Squad) -> void:
	var seats := sq.def().seats
	var going: Array[SoldierBrain] = []
	for s in soldiers:
		if _in_squad(s, sq) and s.state == SoldierBrain.State.RIDING and not s.wounded and not keep_aboard.has(s.id):
			going.append(s)
	going.sort_custom(func(a: SoldierBrain, b: SoldierBrain) -> bool:
		var za := seats[_seat_of[a.id]].z
		var zb := seats[_seat_of[b.id]].z
		return za > zb if za != zb else a.id < b.id)
	for k in going.size():
		send_out_back(going[k], sq, 0.5 + k * 0.4, k)


## `s` gets up from his seat after `delay` and jumps out over the rear sill (rear_jump aircraft).
## `k` fans the men out on the ground.
func send_out_back(s: SoldierBrain, sq: Squad, delay: float, k := 0) -> void:
	var d := sq.def()
	var x := sq.heli.global_transform
	var seat: Vector3 = d.seats[_seat_of[s.id]]
	var side := -1.0 if seat.x < 0.0 else 1.0
	var path: Array[Vector3] = []
	for p in d.way_aft(seat.z, side):
		path.append(x * p)
	var out := d.ramp_exit * Vector3(side, 1, 1)
	for p: Vector3 in [out, out + Vector3(0, 0, 1.3), out + Vector3(side * (1.6 + 0.8 * ((k / 2) % 3)), 0, 5.0)]:
		p = x * p
		p.y = ground_y(p)
		path.append(p)
	s.pos = x * seat
	s.facing = _yaw_of(_seat_xf(s, sq))
	s.low_seat = false
	s.low_roof = d.low_roof
	s.start_dismount(path, delay, true)


## The aircraft crashed with the squad aboard. How hard it hit decides who lives: a crashworthy
## cabin (stroking seats, a cage round the cabin) gets most people through a hit the gear could
## nearly take, and almost nobody through a high-speed one. Once the wreck lies still, the fit
## climb out and drag the wounded with them, and the squad gathers by the wreck to be picked up.
func _crash_aboard(sq: Squad, dt: float) -> void:
	var h := sq.heli
	var fm := h.fm
	if not sq.crash_rolled:
		sq.crash_rolled = true
		sq.crash_out = false
		sq.crash_still = 0.0
		_wreck_spots.clear()
		var hit := crash_severity(fm.worst_impact if not h.remote else 12.0, fm.ditched, fm.main_rotor_struck)
		var died := 0
		var hurt := 0
		for s in soldiers:
			if s.state != SoldierBrain.State.RIDING or not _in_squad(s, sq):
				continue
			var roll := _rng.randf()
			if roll < hit.x:
				s.on_shot_at(h.global_position, true, 999.0)
				s.set_meta("crash_dead", true)       # laid beside the wreck with the others (leave_wreck)
				s.pos = Vector3(0, -500, 0)
				died += 1
			elif roll < hit.x + hit.y or s.wounded:
				s.set_meta("crash_hurt", true)
				hurt += 1
		sq.crash_note = "Squad: %d killed, %d wounded in the crash" % [died, hurt] if died + hurt > 0 else ""
	_show_crash_note(sq)
	if sq.crash_out:
		return
	# wait for the wreck to stop moving (and the blades to stop) before anyone gets out
	if fm.vel.length() < 0.7 and fm.ang_vel.length() < 0.3 and fm.rpm < 0.3:
		sq.crash_still += dt
	else:
		sq.crash_still = 0.0
	if sq.crash_still >= 1.5:
		leave_wreck(sq)


## Everyone in the cabin of the crashed aircraft gets out now: the fit climb out, the wounded are pulled
## clear, and the men the crash killed are laid beside the wreck. Nobody is left inside.
func leave_wreck(sq: Squad = null) -> void:
	if sq == null:
		sq = local_squad()
	if not sq.crash_rolled or sq.crash_out:
		return
	sq.crash_out = true
	var x := sq.heli.global_transform
	var d := sq.def()
	var k := 0
	var out_n := 0
	for s in soldiers:
		if not _in_squad(s, sq) or s.state != SoldierBrain.State.RIDING and not s.has_meta("crash_dead"):
			continue
		var seats: Array[Vector3] = d.seats
		var seat := Vector3(0, 1.0, 0) if seats.is_empty() else seats[_seat_of.get(s.id, 0) % seats.size()]
		if s.has_meta("crash_dead"):
			s.remove_meta("crash_dead")
			s.pos = wreck_side(sq.heli, seat)
			continue
		var exit := wreck_side(sq.heli, seat)
		s.pos = x * seat
		if s.has_meta("crash_hurt"):
			s.remove_meta("crash_hurt")
			s.pos = exit                     # pulled clear by the others
			s.wound()
		else:
			var path: Array[Vector3] = [exit]
			s.start_dismount(path, 0.3 + k * 0.5)
			out_n += 1
		k += 1
	if k > 0:
		_set_rally(sq)
		sq.crash_note = "Squad is out of the wreck: %d fit, %d wounded" % [out_n, k - out_n]
		_show_crash_note(sq)


## A dry place beside the wreck of `h`, about level with `seat` (the aircraft's frame), that nobody else
## from this wreck got: room for a man lying down.
var _wreck_spots: Array[Vector3] = []
const SPOT_GAP := 1.9

func wreck_side(h: Helicopter, seat: Vector3) -> Vector3:
	var x := h.global_transform
	var side_dir := x.basis.x
	side_dir.y = 0.0
	side_dir = side_dir.normalized() if side_dir.length() > 0.1 else Vector3.RIGHT
	var along := x.basis.z
	along.y = 0.0
	along = along.normalized() if along.length() > 0.1 else Vector3.BACK
	var side := -1.0 if seat.x < 0.0 else 1.0
	var centre := Vector3(x.origin.x, 0.0, x.origin.z)
	var p := Vector3.INF
	for i in 20:
		# level with him first, then a little ahead and behind, then a row further out
		var row := i / 5
		var step: float = [0.0, 1.0, -1.0, 2.0, -2.0][i % 5] * 2.0
		p = _dry_spot(centre + side_dir * side * (h.def.cabin_half_width + 2.5 + 2.0 * row) + along * (seat.z * 0.6 + step))
		if not _wreck_spots.any(func(o: Vector3) -> bool: return Vector2(o.x - p.x, o.z - p.z).length() < SPOT_GAP):
			break
	_wreck_spots.append(p)
	return p


## Tell the pilot about the squad on the crash panel (plain messages are hidden under it).
func _show_crash_note(sq: Squad) -> void:
	if not sq.is_local() or controls == null or sq.crash_note == "" or controls.crash_dialog.is_empty() \
			or controls.crash_dialog.get("evade", false):
		return
	if str(controls.crash_dialog.get("squad", "")) == sq.crash_note:
		return
	var dlg := controls.crash_dialog.duplicate()
	dlg["squad"] = sq.crash_note
	controls.crash_dialog = dlg


## Chances for each person in the cabin, from how hard the crash was (m/s into the ground):
## x = killed, y = wounded. Drowning in a flooded cabin and blades through the cabin add some.
static func crash_severity(speed: float, ditched := false, rotor_strike := false) -> Vector2:
	var die := smoothstep(11.0, 26.0, speed) * 0.95
	var hurt := smoothstep(4.0, 14.0, speed) * 0.7
	if ditched:
		die += 0.1
		hurt += 0.15
	if rotor_strike:
		hurt += 0.1
	die = clampf(die, 0.0, 1.0)
	return Vector2(die, clampf(hurt, 0.0, 1.0 - die))


## A spot on dry ground near `p` (out of the river, clear of walls), for someone getting out.
func _dry_spot(p: Vector3) -> Vector3:
	var best := p
	if ground_y(p) < Terrain.WATER_LEVEL:
		var found := false
		for r in [6.0, 12.0, 20.0, 30.0, 45.0, 60.0]:
			for i in 12:
				var q: Vector3 = p + Vector3(cos(TAU * i / 12.0), 0.0, sin(TAU * i / 12.0)) * r
				if ground_y(q) >= Terrain.WATER_LEVEL:
					best = q
					found = true
					break
			if found:
				break
	best = CombatMath.clear_spot(best, obstacles, 0.8)
	best.y = ground_y(best)
	return best


## Rally beside the aircraft (on the ground below it), towards the objective if one is in reach.
func _set_rally(sq: Squad) -> void:
	var h := sq.heli
	_pick_site(h.global_position, sq)
	var target_pos := _site_pos[sq.site]
	sq.has_objective = h.global_position.distance_to(target_pos) < objective_max_walk and site_open(sq.site)
	# stop short of the position, on the side we come from
	var from := h.global_position - target_pos
	from.y = 0.0
	sq.objective = target_pos + (from.normalized() * 30.0 if from.length() > 1.0 else Vector3(0, 0, 30))
	if sq.site == 0:
		sq.objective = enemy_position + Vector3(0, 0, 30)
	sq.objective.y = ground_y(sq.objective)
	var away := h.global_transform.basis.x
	if sq.has_objective:
		var d := target_pos - h.global_position
		d.y = 0
		away = d.normalized()
	away.y = 0
	sq.rally = h.global_position + away.normalized() * 14.0
	var adef := sq.def()
	if adef.ramp_exit != Vector3.ZERO:
		# off the ramp: gather behind and out to the side the objective is on, so the walk
		# on from there passes the aircraft instead of going through it
		var lx := (h.global_transform.basis.inverse() * away).x
		sq.rally = h.global_transform * (Vector3(0, 0, adef.ramp_exit.z) + Vector3(9.0 if lx >= 0.0 else -9.0, 0.0, 6.0))
	sq.rally.y = ground_y(sq.rally)
	sq.rally = CombatMath.clear_spot(sq.rally, obstacles, 1.0)
	sq.order = "regroup"
	sq.regroup_time = 0.0
	sq.secured_said = false


# --- capturing positions -----------------------------------------------------------------------
## Positions that had defenders: the default one if it is manned, and every other site.
func _garrisoned(i: int) -> bool:
	return i > 0 or default_enemies


## Still to be taken: defenders left, or nobody has raised the flag yet.
func site_open(i: int) -> bool:
	if mirror:
		return _enemies_left(i) > 0
	return _garrisoned(i) and not captured.has(i)


## The coalition flag is up there (co-op client: the host decides; here, once it is cleared).
func site_taken(i: int) -> bool:
	if mirror:
		return _enemies_left(i) == 0
	return captured.has(i)


## 0..1 of the flag run up.
func flag_progress(i: int) -> float:
	if site_taken(i):
		if _lowering.has(i):
			return clampf(float(_flag_t.get(i, FLAG_TIME)) / FLAG_TIME, 0.0, 1.0)
		return 1.0
	return clampf(float(_flag_t.get(i, 0.0)) / FLAG_TIME, 0.0, 1.0)


func flag_position(i: int) -> Vector3:
	return _flag_pos[i] if i < _flag_pos.size() else _site_pos[i]


## A bare pole in the middle of each position (clear of walls), the flag folded at its foot:
## dark blue with a white diamond, the coalition flag.
func _build_flags() -> void:
	_flag_pos.clear()
	var pole_mat := _mat(Color(0.62, 0.62, 0.6))
	var cloth_mat := StandardMaterial3D.new()
	cloth_mat.albedo_color = Color(0.12, 0.22, 0.55)
	cloth_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var star_mat := StandardMaterial3D.new()
	star_mat.albedo_color = Color(0.95, 0.95, 0.92)
	star_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	for i in _site_pos.size():
		var p := CombatMath.clear_spot(_site_pos[i], obstacles, 1.2)
		p = CombatMath.clear_spot(p, obstacles, 1.2)
		p.y = ground_y(p)
		_flag_pos.append(p)
		if not _garrisoned(i):
			continue
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.04
		cm.bottom_radius = 0.06
		cm.height = FLAG_POLE
		cm.radial_segments = 6
		cm.rings = 1
		pole.mesh = cm
		pole.material_override = pole_mat
		pole.position = p + Vector3(0, FLAG_POLE * 0.5, 0)
		pole.name = "Flagpole_%d" % i
		add_child(pole)
		var cloth := Node3D.new()
		cloth.name = "Flag_%d" % i
		var field := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.5, 0.9)
		field.mesh = qm
		field.material_override = cloth_mat
		field.position = Vector3(0.8, -0.45, 0)
		cloth.add_child(field)
		var star := MeshInstance3D.new()
		var sm := QuadMesh.new()
		sm.size = Vector2(0.34, 0.34)
		star.mesh = sm
		star.material_override = star_mat
		star.position = Vector3(0.8, -0.45, 0.01)
		star.rotation.z = PI / 4.0
		cloth.add_child(star)
		cloth.position = p + Vector3(0, 1.0, 0)
		cloth.visible = false
		add_child(cloth)
		_flag_cloth[i] = cloth


## Friendlies at a cleared position's pole run the flag up; once it is up it stays up.
func _update_flags(dt: float) -> void:
	var left := PackedInt32Array()     # enemies left per site, counted once (one pass, not one per site)
	for i in _site_pos.size():
		if can_retake and captured.has(i) and not mirror:
			_update_hold(i, dt)
			left = PackedInt32Array()      # a lost position can take over another's survivors
			continue
		if left.is_empty():
			left = _enemies_left_all()
		if not site_open(i) or left[i] > 0:
			continue
		var fp := flag_position(i)
		var someone := motor_pool != null and motor_pool.player_near(fp, FLAG_RADIUS)
		for s in soldiers:
			if s.team == SoldierBrain.FRIENDLY and s.alive() and s.on_ground() \
					and Vector2(s.pos.x - fp.x, s.pos.z - fp.z).length() < FLAG_RADIUS:
				someone = true
				break
		if not someone:
			continue
		var was := float(_flag_t.get(i, 0.0))
		_flag_t[i] = was + dt
		if was <= 0.0:
			_say("%s: RAISING THE FLAG" % _site_names[i].to_upper(), 3.0)
		if _flag_t[i] >= FLAG_TIME:
			_flag_t[i] = FLAG_TIME
			captured[i] = true
			_count("sites captured")
			_say("%s CAPTURED: coalition flag is up. Land and press PICK UP for the squad" % _site_names[i].to_upper(), 5.0)
			_hunters_withdraw(i)
			site_captured.emit(i)
	for i in _flag_cloth:
		var c: Node3D = _flag_cloth[i]
		var k := flag_progress(i)
		c.visible = k > 0.0
		c.position = flag_position(i) + Vector3(0, lerpf(1.0, FLAG_POLE - 0.05, k), 0)
		c.rotation.y = sin(_time * 1.7 + float(i)) * 0.25      # flutter


## Campaign: a captured position under attack. Enemies at the pole with none of ours left
## fighting near it pull the flag down; ours coming back run it up again.
func _update_hold(i: int, dt: float) -> void:
	var fp := flag_position(i)
	var ours := 1 if motor_pool and motor_pool.player_near(fp, HOLD_RADIUS) else 0
	var theirs := 0
	for s in soldiers:
		if not s.fighting() or not s.on_ground():
			continue
		if Vector2(s.pos.x - fp.x, s.pos.z - fp.z).length() > HOLD_RADIUS:
			continue
		if s.team == SoldierBrain.FRIENDLY:
			ours += 1
		elif not s.fled:
			theirs += 1
	var t := float(_flag_t.get(i, FLAG_TIME))
	if theirs > 0 and ours == 0:
		if not _lowering.has(i):
			_lowering[i] = true
			_say("%s: %s AT THE FLAG" % [_site_names[i].to_upper(), MapLayout.ENEMY.to_upper()], 3.0)
		t -= dt
		if t <= 0.0:
			_flag_t[i] = 0.0
			_lowering.erase(i)
			captured.erase(i)
			# whoever took it stays there as its new garrison
			var survivors := 0
			for s in soldiers:
				if s.team == SoldierBrain.ENEMY and s.fighting() and not s.fled \
						and Vector2(s.pos.x - fp.x, s.pos.z - fp.z).length() < 250.0:
					_site_of[s.id] = i
					s.remove_meta("attacker")
					s.guard_post = s.pos
					survivors += 1
			_count("sites lost")
			_say("%s LOST: %s pulled the coalition flag down" % [_site_names[i].to_upper(), MapLayout.ENEMY], 5.0)
			site_lost.emit(i, survivors)
			return
	elif ours > 0 and _lowering.has(i):
		t += dt
		if t >= FLAG_TIME:
			t = FLAG_TIME
			_lowering.erase(i)
	_flag_t[i] = t


## Campaign: the coalition garrison of position `index`, holding posts round the flag. `from`:
## where they walk in from (INF: already in place).
func spawn_garrison(index: int, roles: Array, from := Vector3.INF) -> void:
	var c := flag_position(index)
	var spread := 14.0
	for i in roles.size():
		var a := TAU * (float(i) + 0.5) / float(roles.size())
		var p := c + Vector3(cos(a), 0, sin(a)) * spread * (0.6 + 0.4 * float(i % 2))
		p = CombatMath.clear_spot(p, obstacles, 0.8)
		p.y = ground_y(p)
		var start := p
		if from != Vector3.INF:
			start = from + Vector3(cos(a), 0, sin(a)) * 3.0
			start = CombatMath.clear_spot(start, obstacles, 0.8)
			start.y = ground_y(start)
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.FRIENDLY, start)
		b.callsign = "%s garrison %d" % [_site_names[index], i + 1]
		b.set_role(roles[i])
		b.slot = i
		b.holds_post = true
		b.garrison = true
		b.guard_post = p
		b.state = SoldierBrain.State.GUARD
		b.guard_facing = atan2(-(p - c).x, -(p - c).z)     # facing outwards
		b.facing = b.guard_facing
		group_of[b.id] = "Garrison " + _site_names[index]
		_site_of[b.id] = index
		_add(b)
		if from != Vector3.INF:
			b._go(p, SoldierBrain.SPRINT)


## Campaign: enemies counterattacking position `index`, coming from `from` (a point a few
## hundred metres out). They run for the flag and fight whoever is there.
func spawn_attack(index: int, roles: Array, from: Vector3) -> int:
	var c := flag_position(index)
	var n := 0
	for i in roles.size():
		var a := _rng.randf() * TAU
		var p := from + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(2.0, 14.0)
		p = CombatMath.clear_spot(p, obstacles, 0.8)
		p.y = ground_y(p)
		if _too_close_to_base(p):
			continue
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.ENEMY, p)
		if regulars:
			b.make_regular()
		b.callsign = "%s attacker %d" % [_site_names[index], i + 1]
		b.set_role(roles[i])
		b.slot = i
		group_of[b.id] = "enemy"
		b.set_meta("attacker", true)
		var post := c + Vector3(_rng.randf_range(-HOLD_RADIUS, HOLD_RADIUS), 0, _rng.randf_range(-HOLD_RADIUS, HOLD_RADIUS)) * 0.4
		post = CombatMath.clear_spot(post, obstacles, 0.8)
		post.y = ground_y(post)
		b.guard_post = post
		b.state = SoldierBrain.State.GUARD
		b.guard_facing = atan2(-(c - p).x, -(c - p).z)
		b.facing = b.guard_facing
		_site_of[b.id] = index
		_add(b)
		b._go(post, SoldierBrain.SPRINT)
		n += 1
	return n


## Enemies hunting for something at `target` (a downed crew): they come from `from` and run
## for it, fighting whoever they meet. Not part of any position (site -2).
func spawn_hunters(target: Vector3, roles: Array, from: Vector3, tag := "Hunter") -> Array[SoldierBrain]:
	var out: Array[SoldierBrain] = []
	for i in roles.size():
		var a := _rng.randf() * TAU
		var p := from + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(2.0, 14.0)
		p = CombatMath.clear_spot(p, obstacles, 0.8)
		p.y = ground_y(p)
		if _too_close_to_base(p):
			continue
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.ENEMY, p)
		b.callsign = "%s %d" % [tag, i + 1]
		if regulars:
			b.make_regular()
		b.set_role(roles[i])
		b.slot = i
		group_of[b.id] = "enemy"
		var post := target + Vector3(_rng.randf_range(-12, 12), 0, _rng.randf_range(-12, 12))
		post = CombatMath.clear_spot(post, obstacles, 0.8)
		post.y = ground_y(post)
		b.guard_post = post
		b.state = SoldierBrain.State.GUARD
		b.guard_facing = atan2(-(target - p).x, -(target - p).z)
		b.facing = b.guard_facing
		_site_of[b.id] = -2
		_add(b)
		b._go(post, SoldierBrain.SPRINT)
		out.append(b)
	return out


## Soldiers who leave the fight for good (a rescued crew walking into the base): out of the
## cabin, standing by the barracks, never picked up again.
func retire(s: SoldierBrain, at: Vector3) -> void:
	if s.wounded:
		s.heal()
	_put_down(s, at)
	s.pos.y = ground_y(s.pos)
	s.holds_post = true
	s.garrison = true
	s.guard_post = s.pos
	s.state = SoldierBrain.State.GUARD


## Campaign: counterattackers at `index` still in the fight.
func attackers_left(index: int) -> int:
	var n := 0
	for s in soldiers:
		if s.team == SoldierBrain.ENEMY and s.has_meta("attacker") and s.fighting() and not s.fled \
				and _site_of.get(s.id, -1) == index:
			n += 1
	return n


## Campaign: the garrison of `index` still standing (wounded don't count).
func garrison_left(index: int) -> int:
	var n := 0
	for s in soldiers:
		if s.garrison and s.alive() and not s.wounded and _site_of.get(s.id, -1) == index:
			n += 1
	return n


## Whether position `index` has been spawned (someone came within SITE_WAKE).
func site_awake(index: int) -> bool:
	return index == 0 or not ((index - 1) in sleeping)


## Enemies still fighting at the site squad 0 is going for (or at `site`).
func _enemies_left(site := -1) -> int:
	if mirror:
		if site < 0:
			var n := 0
			for k in _mirror_left:
				n += int(k)
			return n
		return int(_mirror_left[site]) if site < _mirror_left.size() else 0
	if site < 0:
		site = local_squad().site
	if site > 0 and (site - 1) in sleeping:
		return (sites[site - 1]["roles"] as Array).size()     # nobody has been there yet
	var n := 0
	for s in soldiers:
		if s.team == SoldierBrain.ENEMY and s.fighting() and not s.fled and _site_of.get(s.id, 0) == site:
			n += 1
	return n


## _enemies_left() for every site at once, in one pass over the soldiers.
func _enemies_left_all() -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(_site_pos.size())
	if mirror:
		for i in out.size():
			out[i] = int(_mirror_left[i]) if i < _mirror_left.size() else 0
		return out
	for s in soldiers:
		if s.team == SoldierBrain.ENEMY and s.fighting() and not s.fled:
			var site: int = _site_of.get(s.id, 0)
			if site >= 0 and site < out.size():
				out[site] += 1
	for i in out.size():
		if i > 0 and (i - 1) in sleeping:
			out[i] = (sites[i - 1]["roles"] as Array).size()     # nobody has been there yet
	return out


## Go for the nearest position (to `from`) that still has enemies; the default one if none do.
func _pick_site(from: Vector3, sq: Squad = null) -> void:
	if sq == null:
		sq = local_squad()
	var best := -1
	var best_d := INF
	for i in _site_pos.size():
		if not site_open(i):
			continue
		var d := from.distance_to(_site_pos[i])
		if d < best_d:
			best_d = d
			best = i
	sq.site = best if best >= 0 else 0


func site_name(i: int) -> String:
	return _site_names[i]


func site_count() -> int:
	return _site_pos.size()


func site_position(i: int) -> Vector3:
	return _site_pos[i]


## Soldiers step every physics frame within STEP_NEAR metres of the camera, every second one out
## to STEP_FAR and every third beyond it.
const STEP_NEAR := 180.0
const STEP_AWAY := 1500.0            # and the men of a Defense battle this far off every sixth
const STEP_FAR := 900.0
var _step_n := 0
var _flags_owed := 0.0
var _orders_owed := 0.0
var _label_t := 0.0


# --- frame update ------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if heli == null:
		return
	_time += dt
	_active_t -= dt
	if _active_t <= 0.0:
		_active_t = 1.0
		_update_active()
		hunters.prune()
	if mirror:
		return
	Sight.now += dt
	for sq: Squad in squads.values():
		if not is_instance_valid(sq.heli):
			continue
		if sq.drop_pending and sq.heli.cabin_doors_open() > 0.85:
			sq.drop_pending = false
			if sq.heli.is_landed():
				_start_dismount(sq)
			else:
				# lifted off again before the doors were open: nobody jumps out up here
				_say("BACK IN THE AIR: TROOPS STAY ABOARD", 2.5, sq)
		if sq.heli.fm.crashed:
			_crash_aboard(sq, dt)
		elif sq.crash_rolled:
			sq.crash_rolled = false          # a new aircraft (restart): ready for the next one
			sq.crash_out = false
			sq.crash_still = 0.0
			sq.crash_note = ""
	_update_in_flight(dt)
	# flags and the squad line at the top change slowly: ten and five times a second
	_flags_owed += dt
	if _flags_owed >= 0.1:
		_update_flags(_flags_owed)
		_flags_owed = 0.0
	# the squads' orders (who is where, is the position clear) go over every soldier: ten a second
	_orders_owed += dt
	var orders := _orders_owed >= 0.1
	for sq: Squad in squads.values():
		if not is_instance_valid(sq.heli):
			continue
		_update_boarding(sq, dt)
		_update_fast_rope(sq, dt)
		_treat_wounded(sq)
		if orders:
			_update_orders(sq, _orders_owed)
	if orders:
		_orders_owed = 0.0
	if motor_pool:
		motor_pool.update(dt)
	_step_n += 1
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := cam.global_position if cam else Vector3.INF
	for s in soldiers:
		# far from the camera his step comes every 2nd or 3rd time, as long as the ones it covers
		var every := 1
		if cam and s.state != SoldierBrain.State.RIDING and not s is PilotBrain:      # (the player on foot: always)
			var d2 := s.pos.distance_squared_to(eye)
			every = 1 if d2 < STEP_NEAR * STEP_NEAR else 2 if d2 < STEP_FAR * STEP_FAR else 3
			if s.sparing and d2 > STEP_AWAY * STEP_AWAY:
				every = 6
		s.owed += dt
		if every > 1 and (_step_n + s.id) % every != 0:
			continue
		s.update(s.owed, self)
		s.owed = 0.0
		if not s.alive():
			release_cover(s)
		if s.news != "":
			_nerve_news(s)


## An insurgent broke: count it, and the squad calls it out (not too often).
func _nerve_news(s: SoldierBrain) -> void:
	var what := s.news
	s.news = ""
	_count("E " + ("surrendered" if what == "surrender" else "fled"))
	if _time - _nerve_said < 8.0:
		return
	_nerve_said = _time
	_say("Enemy surrendering, hold fire on him" if what == "surrender" else "They're breaking, enemy running", 3.0)

func _update_boarding(sq: Squad, dt: float) -> void:
	sq.climbing = maxf(0.0, sq.climbing - dt)
	if sq.close_doors and (sq.climbing <= 0.0 or not sq.heli.is_landed()):
		sq.close_doors = false
		if not sq.roping and not sq.rope_pending and _count_state(SoldierBrain.State.DISMOUNT, sq) == 0:
			sq.heli.set_cabin_doors(false)
	if not sq.boarding:
		return
	var h := sq.heli
	var landed := h.is_landed() and h.cabin_doors_open() > 0.85
	var still := 0
	var left_behind := 0
	for s in soldiers:
		if s.called_back and _in_squad(s, sq):
			if s.state == SoldierBrain.State.DISMOUNT and h.is_landed():
				still += 1                             # not down yet
				continue
			s.called_back = false
			if h.is_landed() and s.on_ground() and s.alive():
				s.start_board()
				release_cover(s)
		if s.state != SoldierBrain.State.BOARD or not _in_squad(s, sq):
			continue
		if not h.is_landed():
			s.abort_board()                         # the aircraft left without them
			left_behind += 1
			continue
		still += 1
		if s.carrying == null:
			# empty-handed: pick up a buddy who has nobody coming for them (their carrier was hit)
			var lone := _unclaimed_wounded(s.pos, sq)
			if lone:
				s.carry(lone)
		var fetching: bool = s.carrying != null and s.carrying.state == SoldierBrain.State.WOUNDED and s.carrying.carried_by != s
		if landed and not fetching and s.pos.distance_to(door_point(s)) < 0.8:
			var w: SoldierBrain = s.carrying
			if w and w.carried_by == s:
				w.set_riding()
				squad_of[w.id] = sq.id
				_take_seat(w, sq)
				s.carrying = null
			var next := _unclaimed_wounded(s.pos, sq)
			if next and s.carrying == null:
				# more wounded out there than hands to carry them: go back for the next one
				s.carry(next)
				_say("GOING BACK FOR THE WOUNDED", 2.0, sq)
				continue
			s.set_riding()
			_take_seat(s, sq)
			_climb_in(s, sq)
			var node: Soldier = nodes.get(s.id)
			sq.climbing = maxf(sq.climbing, node.climb_left() if node else 0.0)
	if left_behind > 0:
		var lead := leader_of(sq)
		if lead:
			_hold(lead.pos, sq)
		_say("%d LEFT BEHIND" % left_behind, 2.5, sq)
	if still == 0:
		sq.boarding = false
		if aboard(sq) > 0 and h.is_landed():
			_say("%d ABOARD: DOORS CLOSING" % aboard(sq), 2.0, sq)
			if sq.climbing <= 0.0:
				h.set_cabin_doors(false)
			else:
				sq.close_doors = true       # once the last man is through the door


## The nearest friendly lying wounded that squad `sq`'s pickup can reach (see _pickable) and that
## nobody is carrying or on the way to fetch, or null.
func _unclaimed_wounded(near: Vector3, sq: Squad) -> SoldierBrain:
	var claimed := {}
	for s in soldiers:
		if s.state == SoldierBrain.State.BOARD and s.carrying:
			claimed[s.carrying.id] = true
	var best: SoldierBrain = null
	for w in soldiers:
		if w.state != SoldierBrain.State.WOUNDED or w.carried_by or claimed.has(w.id) or not _pickable(w, sq):
			continue
		if best == null or w.pos.distance_to(near) < best.pos.distance_to(near):
			best = w
	return best


## The aircraft a paratrooper is still in, as it is drawn.
func sq_frame(s: SoldierBrain) -> Transform3D:
	var h := squad_for(s).heli
	return h.global_transform if is_instance_valid(h) else Transform3D.IDENTITY


## Where a rider sits, in the world.
func _seat_xf(s: SoldierBrain, sq: Squad) -> Transform3D:
	var seats: Array[Vector3] = sq.def().seats
	var si: int = _seat_of[s.id] % maxi(seats.size(), 1)
	var seat := Vector3(0, 1.0, 0) if seats.is_empty() else seats[si]
	# the seat's own facing, else out of the nearer door
	var yaws: Array[float] = sq.def().seat_yaws
	var b := Basis(Vector3.UP, yaws[si] if si < yaws.size() else (PI * 0.5 if seat.x < 0 else -PI * 0.5))
	return sq.heli.global_transform * Transform3D(b, seat)


func _yaw_of(x: Transform3D) -> float:
	return atan2(x.basis.z.x, x.basis.z.z)


## He counts as aboard at once; his body still has to jump up through the door and sit down.
func _climb_in(s: SoldierBrain, sq: Squad) -> void:
	if not s is PilotBrain:
		_draw_climb(s, sq.heli, sq.def(), _seat_xf(s, sq))


## `s`, standing at the door of `h`, is drawn getting in and sitting down on `seat` (world).
func _draw_climb(s: SoldierBrain, h: Helicopter, d: AircraftDef, seat: Transform3D) -> void:
	var node: Soldier = nodes.get(s.id)
	if node == null:
		return
	var x := h.global_transform
	s.low_roof = d.low_roof
	var at := x.affine_inverse() * s.pos
	if d.rear_jump:
		# up over the rear sill and forward down the aisle to his place
		var to := x.affine_inverse() * seat.origin
		var way: Array[Vector3] = []
		for p in d.way_aft(to.z, -1.0 if to.x < 0.0 else 1.0):
			way.push_front(x * p)
		node.climb_in(seat, way[0], true, way.slice(1))
	elif d.ramp_exit != Vector3.ZERO:
		node.climb_in(seat, x * Vector3(clampf(at.x, -0.5, 0.5), d.ramp_hinge.y, d.ramp_hinge.z), false)
	elif d.low_cabin:
		node.climb_in(seat, seat.origin, true)
	else:
		var side := -1.0 if at.x < 0.0 else 1.0
		var z := _door_z_clamp((x.affine_inverse() * seat.origin).z, d)
		node.climb_in(seat, x * Vector3(side * (d.cabin_half_width - 0.1), d.cabin_floor, z), true)


## Soldiers who were not in the cabin at the start need a seat (the first free one; when the
## cabin is full they squeeze in on top of someone).
func _take_seat(s: SoldierBrain, sq: Squad = null) -> void:
	if sq == null:
		sq = squad_for(s)
	var n := sq.def().seats.size()
	if n == 0:
		_seat_of[s.id] = 0     # no seats (never boarded; kept safe)
		return
	if _seat_of.has(s.id) and _seat_of[s.id] < n and _seat_free(_seat_of[s.id], s, sq):
		return
	for i in n:
		if _seat_free(i, s, sq):
			_seat_of[s.id] = i
			return
	_seat_of[s.id] = s.id % n


func _seat_free(i: int, me: SoldierBrain, sq: Squad) -> bool:
	for o in soldiers:
		if o != me and o.state == SoldierBrain.State.RIDING and _in_squad(o, sq) and _seat_of.get(o.id, -1) == i:
			return false
	return true


## Landing back on a pad (an aid station) with wounded aboard gets them treated.
func _treat_wounded(sq: Squad) -> void:
	var h := sq.heli
	if not h.is_landed():
		return
	var near := false
	for a in aid_stations:
		if Vector2(h.global_position.x - a.x, h.global_position.z - a.z).length() <= AID_STATION_RADIUS:
			near = true
			break
	if not near:
		return
	var n := 0
	var treated := []
	for s in soldiers:
		if s.state == SoldierBrain.State.RIDING and s.wounded and _in_squad(s, sq):
			s.heal()
			treated.append(s)
			n += 1
	if n > 0:
		wounded_treated.emit(treated)
		_say("%d WOUNDED TREATED: BACK IN THE FIGHT" % n, 3.0, sq)


func _update_orders(sq: Squad, dt: float) -> void:
	if sq.order == "regroup":
		sq.regroup_time += dt
		var all_there := true
		var n := 0
		for s in soldiers:
			if not _in_squad(s, sq) or not s.alive() or not s.on_ground() or s.holds_post:
				continue
			n += 1
			if s.state != SoldierBrain.State.REGROUP or s.pos.distance_to(formation_anchor(s)) > 2.5:
				all_there = false
		# (counting the enemy goes over every soldier: last)
		if n > 0 and sq.has_objective and (all_there or sq.regroup_time > 15.0) and sq.regroup_time > 3.0 and _enemies_left(sq.site) > 0:
			sq.order = "advance"
			_say("SQUAD MOVING OUT", 2.0, sq)
	elif sq.order == "advance":
		var lead := leader_of(sq)
		if lead and lead.pos.distance_to(sq.objective) < 4.0 and contacts(SoldierBrain.FRIENDLY).is_empty():
			# reached the objective with nobody around: hold there, or push on if enemies are left
			if _enemies_left(sq.site) > 0:
				sq.objective = _site_pos[sq.site]
				if lead.pos.distance_to(_site_pos[sq.site]) < 6.0:
					_hold(_site_pos[sq.site], sq)
			elif site_open(sq.site):
				_hold(flag_position(sq.site), sq)       # to the flagpole
			else:
				_hold(lead.pos, sq)
	if not sq.secured_said and _alive_on_ground(sq) > 0 and _enemies_left(sq.site) == 0:
		var lead2 := leader_of(sq)
		var fp := flag_position(sq.site)
		if lead2 and site_open(sq.site) and lead2.on_ground() and lead2.pos.distance_to(fp) < objective_max_walk:
			# last defender down: the squad goes to the pole in the middle and runs the flag up
			sq.secured_said = true
			_say("%s CLEAR: squad moving to raise the flag" % _site_names[sq.site].to_upper(), 4.0, sq)
			_hold(fp, sq)
		elif not site_open(sq.site):
			sq.secured_said = true


## Everyone of the squad who is on the ground or still coming down gathers at `at` (paratroopers).
func gather_squad(at: Vector3, sq: Squad) -> void:
	sq.rally = _dry_spot(at)
	sq.order = "regroup"
	sq.has_objective = false
	sq.regroup_time = 0.0
	sq.secured_said = true


## Send the squad on from `at` (where the trucks dropped them) to the nearest enemy position.
func move_squad_to(at: Vector3, sq: Squad = null) -> void:
	if sq == null:
		sq = local_squad()
	_pick_site(at, sq)
	var target_pos := _site_pos[sq.site]
	var from := at - target_pos
	from.y = 0.0
	sq.objective = target_pos + (from.normalized() * 30.0 if from.length() > 1.0 else Vector3(0, 0, 30))
	sq.objective.y = ground_y(sq.objective)
	sq.rally = CombatMath.clear_spot(at, obstacles, 1.0)
	sq.rally.y = ground_y(sq.rally)
	sq.order = "regroup"
	sq.has_objective = site_open(sq.site) and at.distance_to(target_pos) < objective_max_walk
	sq.regroup_time = 0.0
	sq.secured_said = false


func _hold(at: Vector3, sq: Squad = null) -> void:
	if sq == null:
		sq = local_squad()
	sq.rally = at
	sq.order = "regroup"
	sq.has_objective = site_open(sq.site) and at.distance_to(_site_pos[sq.site]) < objective_max_walk
	sq.regroup_time = 0.0


const DRAW_FAR_EVERY := 3
var _draw_n := 0

func _process(dt: float) -> void:
	if heli == null:
		return
	if mirror:
		mirror_smooth(dt)
	_draw_n += 1
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var eye := cam.global_position if cam else Vector3.ZERO
	for s in soldiers:
		var node: Soldier = nodes[s.id]
		if s.jump:
			node.sync(dt, sq_frame(s), false)
			continue
		if s.state != SoldierBrain.State.RIDING:
			# men further off are placed every third frame (a step of a few centimetres)
			node.owed_draw += dt
			node.skipped += 1
			if cam and (_draw_n + s.id) % DRAW_FAR_EVERY != 0 and eye.distance_squared_to(s.pos) > STEP_NEAR * STEP_NEAR:
				continue
			node.sync(node.owed_draw, Transform3D.IDENTITY, false)
			node.owed_draw = 0.0
			node.skipped = 0
			continue
		if mirror:
			# in a player's cabin: the host sends the seat in that aircraft's frame
			var h: Helicopter = mirror_aircraft.call(int(s.get_meta("net_slot", 0))) if mirror_aircraft.is_valid() else null
			var frame := h.global_transform if h else Transform3D.IDENTITY
			node.sync(dt, frame * Transform3D(Basis(Vector3.UP, s.facing), s.pos), true)
		else:
			var sq := squad_for(s)
			s.low_seat = sq.def().low_cabin
			s.low_roof = sq.def().low_roof
			node.sync(dt, _seat_xf(s, sq), true)
	if mirror:
		_mirror_draw_ropes()
	_update_tracers(dt)
	_update_blasts(dt)
	_label_t -= dt
	if _label_t <= 0.0:
		_label_t = 0.2
		_update_label()


## A tracer of `round_id` from `from` to `to`, flown for real: fired a little high so the drop
## brings it down onto `to`, at the round's own (slowing) speed, burning out at its tracer range.
## The same arc on every co-op screen, since it only depends on these three values.
func _spawn_tracer(from: Vector3, to: Vector3, round_id := "762x39") -> void:
	tracer.emit(from, to, round_id)
	var dist := from.distance_to(to)
	if dist < 0.5:
		return
	var rd := Ballistics.round_data(round_id)
	var mi := MeshInstance3D.new()
	mi.mesh = _tracer_mesh
	mi.material_override = _tracer_mat(rd["colour"])
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	var v0 := Ballistics.aim_dir(from, to, round_id) * float(rd["velocity"])
	var t := minf(Ballistics.flight_time(round_id, dist), Ballistics.time_to(float(rd["tracer"]), float(rd["velocity"]), float(rd["k"])))
	_tracers.append([mi, from, v0, round_id, 0.0, t, to, 2.0 if rd.has("burn") or round_id == "at4" else 1.0])
	if _tracers.size() > 60:
		(_tracers[0][0] as Node).queue_free()
		_tracers.remove_at(0)


func _tracer_mat(c: Color) -> StandardMaterial3D:
	if not _tracer_mats.has(c):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 4.0
		_tracer_mats[c] = m
	return _tracer_mats[c]


func _update_tracers(dt: float) -> void:
	var i := 0
	while i < _tracers.size():
		var tr: Array = _tracers[i]
		var mi: MeshInstance3D = tr[0]
		var age: float = float(tr[4]) + dt
		tr[4] = age
		if age > float(tr[5]):
			mi.queue_free()
			_tracers.remove_at(i)
			continue
		var rid: String = tr[3]
		var v: Vector3 = tr[2]
		var nv := Ballistics.step_velocity(v, Ballistics.drag(rid), dt, Ballistics.thrust_at(rid, age - dt))
		var p: Vector3 = tr[1] + (v + nv) * 0.5 * dt
		tr[1] = p
		tr[2] = nv
		var len := clampf(nv.length() * dt * 1.5, 1.0, 10.0)
		var fwd := nv.normalized()
		mi.global_transform = Transform3D(Ballistics.stretch(Basis.looking_at(fwd, Vector3.UP if absf(fwd.y) < 0.99 else Vector3.RIGHT), float(tr[7]), len), p - fwd * len * 0.5)
		i += 1


## The soldiers of this game's own squad (co-op client: from the host's snapshots).
func _my_squad() -> Array:
	var out := []
	for s in soldiers:
		if s.team != SoldierBrain.FRIENDLY:
			continue
		if mirror:
			if int(s.get_meta("net_squad", -1)) == mirror_slot:
				out.append(s)
		elif squad_of.get(s.id, 0) == 0:
			out.append(s)
	return out


func _update_label() -> void:
	var mine := _my_squad()
	var aboard_n := 0
	var fit_n := 0
	var boarding_n := 0
	var roping_n := 0
	var ground := 0
	var down := 0
	var hurt_ground := 0
	var hurt_aboard := 0
	var states := {}
	for s: SoldierBrain in mine:
		if s.is_dead():
			if not (_replaced.has(s.id) or s.get_meta("net_replaced", false)):
				down += 1
		elif s.state == SoldierBrain.State.RIDING:
			aboard_n += 1
			if s.wounded:
				hurt_aboard += 1
			else:
				fit_n += 1
		elif s.state == SoldierBrain.State.WOUNDED:
			hurt_ground += 1
		elif s.state == SoldierBrain.State.IN_VEHICLE and s.vehicle == null:
			pass                             # the pilot, back in his cockpit after a walk (MarineDirector.release)
		else:
			ground += 1
			states[s.state_name()] = states.get(s.state_name(), 0) + 1
			if s.state == SoldierBrain.State.BOARD:
				boarding_n += 1
			elif s.state == SoldierBrain.State.DISMOUNT:
				roping_n += 1
	var boarding := local_squad().boarding if not mirror else boarding_n > 0
	var roping := (local_squad().roping or local_squad().rope_pending) if not mirror else (roping_n > 0 and not heli.is_landed())
	# the button says what it will do
	if controls:
		var para := local_squad().para
		controls.labels["drop"] = para.title() if para and para.fitted() and para.in_flight() and fit_n > 0 else ("DROP TROOPS" if heli.is_landed() or heli.def.plane else "FAST ROPE") if fit_n > 0 else "PICK UP"
	if _label == null:
		return
	var lines := PackedStringArray()
	if heli.def.plane and heli.def.seats.is_empty():
		states.clear()                       # a jet has no squad to look after
	elif not mine.is_empty() or not mirror:
		lines.append("SQUAD  %d aboard   %d on the ground   %d wounded   %d dead" % [aboard_n, ground, hurt_ground + hurt_aboard, down])
	if not states.is_empty():
		var parts := PackedStringArray()
		for k in states:
			parts.append("%s %d" % [k, states[k]])
		lines.append("       " + ", ".join(parts))
	var near := _nearest_site_with_enemies(heli.global_position)
	if near >= 0:
		var sp := _site_pos[near]
		var left := _enemies_left(near)
		var what := "%d left" % left if left > 0 else "clear, raise the flag %d%%" % int(100.0 * flag_progress(near))
		lines.append("ENEMY  %s: %s   (%d m %s)" % [_site_names[near].to_upper(), what,
			int(Vector2(sp.x - heli.global_position.x, sp.z - heli.global_position.z).length()), _compass(sp - heli.global_position)])
	elif not peaceful and (not mirror or not _mirror_left.is_empty()):
		lines.append("ENEMY  all positions captured")
	if heli.is_landed() and not boarding:
		if fit_n > 0:
			lines.append("Press DROP TROOPS (B) to put the squad down")
		else:
			var r := in_pickup_range() if not mirror else _mirror_pickup_range()
			if r[0] > 0:
				lines.append("Press PICK UP (B): %d in range%s" % [r[0], "" if r[1] == 0 else ", %d wounded" % r[1]])
	elif fit_n > 0 and not heli.is_landed() and not roping and not heli.def.plane:
		var why := hover_problem()
		lines.append("FAST ROPE (B): ready" if why == "" else "Fast rope: " + why.to_lower())
	if hurt_aboard > 0:
		lines.append("%d wounded aboard: land on the pad to treat them" % hurt_aboard)
	if not mirror and motor_pool and motor_pool.status_line() != "":
		lines.append(motor_pool.status_line())
	if status_extra != "":
		lines.append(status_extra)
	_label.text = "\n".join(lines)


## Co-op client: friendlies on the ground near us that PICK UP would call over: [fit, wounded].
func _mirror_pickup_range() -> Array:
	var fit := 0
	var hurt := 0
	for s in soldiers:
		if s.team != SoldierBrain.FRIENDLY or not s.on_ground() or s.is_dead():
			continue
		if s.pos.distance_to(heli.global_position) > PICKUP_RANGE:
			continue
		if s.state == SoldierBrain.State.WOUNDED:
			hurt += 1
		else:
			fit += 1
	return [fit, hurt]


## Co-op client: ropes under any pilot's aircraft while its squad is fast-roping out.
func _mirror_draw_ropes() -> void:
	if not mirror_aircraft.is_valid():
		return
	var roping := {}
	for s in soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state == SoldierBrain.State.DISMOUNT:
			roping[int(s.get_meta("net_squad", -1))] = true
	for slot in roping.keys():
		if not _mirror_ropes.has(slot):
			_mirror_ropes[slot] = []
	for slot in _mirror_ropes.keys():
		var h: Helicopter = mirror_aircraft.call(int(slot))
		var show: bool = roping.has(slot) and h != null and h.fm.pos.y - ground_y(h.fm.pos) > 1.5
		_draw_ropes(_mirror_ropes[slot], h, show)


# --- co-op client: the host's soldiers and vehicles ------------------------------------------
## Create or update soldier `d.id` from the host (see NetProto.read_soldiers). A soldier riding in
## an aircraft comes with its seat in that aircraft's frame and `seat` = the owner's player slot.
func mirror_soldier(d: Dictionary) -> SoldierBrain:
	var id: int = d["id"]
	var b: SoldierBrain = null
	if nodes.has(id):
		b = (nodes[id] as Soldier).brain
	else:
		b = SoldierBrain.new(id, d["team"], d["pos"])
		if regulars and b.team == SoldierBrain.ENEMY:
			b.make_regular()
		b.set_role(d["role"])
		_add_mirrored(b)
	var riding_before := b.state == SoldierBrain.State.RIDING
	var boarding_before := b.state == SoldierBrain.State.BOARD
	b.state = d["state"]
	b.crouched = d["crouched"]
	b.moving = d["moving"]
	b.firing = d["firing"]
	b.wounded = d["wounded"]
	b.carried_by = _carrier_stub if d["carried"] else null
	b.set_meta("net_squad", int(d.get("squad", -1)))
	b.set_meta("net_replaced", bool(d.get("replaced", false)))
	b.low_seat = d.get("low_seat", false)
	b.low_roof = d.get("low_roof", false)
	b.mirror_act(int(d.get("act", 0)), float(d.get("act_a", 0.0)), float(d.get("act_b", 0.0)))
	var riding := b.state == SoldierBrain.State.RIDING
	var to: Vector3 = d["pos"]
	if riding and boarding_before:
		# just got aboard: he jumps in and sits down here too (from where we last saw him)
		var h: Helicopter = mirror_aircraft.call(int(d["seat"])) if mirror_aircraft.is_valid() else null
		if h:
			_draw_climb(b, h, h.def, h.global_transform * Transform3D(Basis(Vector3.UP, float(d["facing"])), to))
	# snap on big jumps (getting in or out, first sight); otherwise mirror_smooth eases pos to `to`
	if riding or riding_before or b.pos.distance_to(to) > 12.0:
		b.pos = to
		b.facing = d["facing"]
	b.set_meta("net_pos", to)
	b.set_meta("net_facing", float(d["facing"]))
	if riding:
		b.set_meta("net_slot", int(d["seat"]))
		return b
	var vid: int = d["vehicle"]
	if vid >= 0 and motor_pool.views.has(vid):
		var v: VehicleBrain = (motor_pool.views[vid] as VehicleView).v
		b.vehicle = v
		b.vehicle_seat = d["seat"]
		if b.vehicle_seat >= 0 and b.vehicle_seat < v.seats.size():
			v.seats[b.vehicle_seat] = b
	elif b.vehicle:
		var old := b.vehicle
		for i in old.seats.size():
			if old.seats[i] == b:
				old.seats[i] = null
		b.vehicle = null
		b.vehicle_seat = -1
	return b


func _add_mirrored(b: SoldierBrain) -> void:
	soldiers.append(b)
	var s := Soldier.new(b)
	add_child(s)
	nodes[b.id] = s


## Ease mirrored soldiers towards their last reported spot (snapshots come 10 times a second).
func mirror_smooth(dt: float) -> void:
	var k := 1.0 - exp(-dt * 10.0)
	for b in soldiers:
		if not b.has_meta("net_pos") or b.state == SoldierBrain.State.RIDING:
			continue
		var to: Vector3 = b.get_meta("net_pos")
		b.mirror_act_step(dt)
		b.pos = b.pos.lerp(to, k)
		b.facing = lerp_angle(b.facing, float(b.get_meta("net_facing")), k)


func mirror_sites(left: Array) -> void:
	_mirror_left = left


## Replays one of the host's soldier shots: the sound, and the tracer if it had one.
func mirror_shot(at: Vector3, role: String, team: int) -> void:
	shot.emit(at, role, team)


func mirror_rocket(at: Vector3, team: int) -> void:
	rocket.emit(at, team)


func mirror_tracer(from: Vector3, to: Vector3, round_id := "762x39") -> void:
	_spawn_tracer(from, to, round_id)


func mirror_said(text: String) -> void:
	_say(text, 3.0)


func _nearest_site_with_enemies(from: Vector3) -> int:
	var best := -1
	var best_d := INF
	for i in _site_pos.size():
		if not site_open(i):
			continue
		var d := from.distance_to(_site_pos[i])
		if d < best_d:
			best_d = d
			best = i
	return best


## A warning for the pilot of `h` (theirs only, in co-op).
func warn_aircraft(h: Helicopter, text: String) -> void:
	if h.crew_seats and h.crew_out.has("pilot"):
		return                       # the crew has ejected: nobody in there to hear it
	for sq: Squad in squads.values():
		if sq.heli == h:
			_say(text, 4.0, sq)
			return


func _compass(d: Vector3) -> String:
	var deg := fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0)
	return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][int(round(deg / 45.0)) % 8]


## Show a message. `sq`: about that squad (co-op: goes to its pilot only); none = for everyone.
func _say(text: String, seconds: float, sq: Squad = null) -> void:
	if sq and not sq.is_local():
		squad_said.emit(sq.peer, text, seconds)
		return
	if sq == null:
		announced.emit(text)
	said.emit(text)
	if controls:
		controls.show_message(text, seconds)
	else:
		print("[battlefield] ", text)


static var _fallback_def: AircraftDef

## The Black Hawk's cabin layout, for squads with no aircraft definition.
static func fallback_def() -> AircraftDef:
	if _fallback_def == null:
		_fallback_def = AircraftDef.new()
	return _fallback_def


## This game's own aircraft's cabin layout (seats, doors, rope anchors).
func _def() -> AircraftDef:
	if heli and heli.def:
		return heli.def
	return fallback_def()


func _door_z_clamp(z: float, d: AircraftDef = null) -> float:
	if d == null:
		d = _def()
	# a man's shoulders have to clear the frame as well
	var half := maxf(d.door_half - 0.35, minf(d.door_half, 0.3))
	return clampf(z, d.door_z - half, d.door_z + half)
