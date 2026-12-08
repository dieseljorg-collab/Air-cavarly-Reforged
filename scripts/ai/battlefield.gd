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
const ROPE_MIN_HEIGHT := 2.0         # fast-rope hover window, metres above the ground
const ROPE_MAX_HEIGHT := 25.0
const ROPE_MAX_DRIFT := 4.0          # m/s over the ground; more than this and nobody else goes
const ROPE_ANCHORS := [Vector3(-1.45, 1.95, 0.0), Vector3(1.45, 1.95, 0.0)]   # helicopter frame
const AID_STATION_RADIUS := 20.0     # landing this close to the pad treats the wounded aboard
const ENEMY_COUNT := 6
const SQUAD_NAMES := ["Lead", "Alpha 2", "Alpha 3", "Alpha 4", "Bravo 1", "Bravo 2", "Bravo 3", "Bravo 4"]
## The squad's weapons by seat: two machine gunners, an RPG gunner, a marksman and a medic.
const SQUAD_ROLES := ["rifleman", "machine_gunner", "rifleman", "medic", "rifleman", "rpg", "sniper", "machine_gunner"]
## The defenders of the default position.
const ENEMY_ROLES := ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "sniper"]
const ACTIVE_RADIUS := 500.0         # obstacles this close to the aircraft or a friendly count for sight

## A wounded soldier landed on the pad was treated: [SoldierBrain].
signal wounded_treated(brains: Array)

## Where the enemy position is, and how far the squad will walk to it from a drop.
@export var enemy_position := Vector3(MapLayout.OBJECTIVE.x, 0, MapLayout.OBJECTIVE.y)
## No enemy spawns within this many metres of `safe_center` (the FOB); 0 turns it off (tests
## that fight right next to the pad).
var safe_radius := MapLayout.SAFE_RADIUS
var safe_center := Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y)
@export var objective_max_walk := 600.0
## More enemy positions: [{name, center: Vector2, kind: "village"|"outpost", roles: [..]}].
var sites: Array = []
## Walls and buildings of the world (villages, the base) that block sight and movement.
var world_obstacles: Array[AABB] = []
## How many of the squad ride in the cabin at the start (missions change it).
var squad_size := SQUAD_SIZE
## Whether the default enemy position (`enemy_position`) is manned.
var default_enemies := true
## Friendly teams already on the ground, holding their position until picked up (set before
## setup()): [{name, center: Vector2, roles: [..], wounded: int, bleed: seconds}].
var friendly_groups: Array = []
## Brain id -> the group it belongs to: "squad", "enemy", or a friendly_groups name.
var group_of := {}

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

var soldiers: Array[SoldierBrain] = []
var nodes := {}                      # brain id -> Soldier

var _cover: PackedVector3Array
var _cover_claims := {}              # cover index -> brain id
var _brain_cover := {}               # brain id -> cover index
var _contacts := [{}, {}]            # per team: enemy id -> [pos, time]
var _order := ["regroup", "guard"]
var _rally := Vector3.ZERO
var _objective := Vector3.ZERO
var _has_objective := false
var _regroup_time := 0.0
var _seat_of := {}                   # brain id -> seat index
var _drop_pending := false
var _rope_pending := false
var _roping := false
var _rope_linger := 0.0
var _ropes: Array[MeshInstance3D] = []
var _boarding := false
var _time := 0.0
var _secured_said := false
var _rng := RandomNumberGenerator.new()
var _site_names: Array[String] = []  # per site; site 0 is enemy_position
var _site_pos: Array[Vector3] = []
var _site_of := {}                   # enemy brain id -> site index
var _site := 0                       # the site the squad is going for
var _active_t := 0.0
var _blasts: Array = []              # [node, t]
var _cover_batch: MeshBatch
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
## Co-op client: player slot -> that player's aircraft transform (for soldiers riding in it).
var mirror_frame: Callable
var _mirror_left: Array = []         # per site: enemies left, from the host
var _carrier_stub := SoldierBrain.new(-1, SoldierBrain.FRIENDLY, Vector3.ZERO)   # "being carried"
var _replaced := {}                  # dead squad member id -> true once someone took their place
var _tracers: Array = []             # [node, pos, vel, round id, age, flight time, to]
var _tracer_mesh: BoxMesh
var _tracer_mats := {}               # colour -> material
## Rounds and rockets still on their way: [seconds left, Callable to run when they arrive].
var _in_flight: Array = []


func setup(h: Helicopter, c: TouchControls, ui_layer: CanvasLayer, scan_root: Node) -> void:
	heli = h
	controls = c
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
	_build_enemy_position()
	_build_field_cover()
	for i in sites.size():
		if sites[i]["kind"] == "village":
			_build_village_nests(_site_pos[i + 1])
	_cover = CombatMath.cover_spots(obstacles)
	all_obstacles = obstacles.duplicate()
	if _cover_batch:
		var cover_mesh := MeshInstance3D.new()
		cover_mesh.name = "Cover"
		cover_mesh.mesh = _cover_batch.commit(MeshBatch.vertex_color_material())
		add_child(cover_mesh)
	if not mirror:
		_spawn_squad()
		if default_enemies:
			_spawn_enemies()
		for g in friendly_groups:
			_spawn_friendly_group(g)
		for i in sites.size():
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
		_label.add_theme_font_size_override("font_size", 18)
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
		p = CombatMath.push_out(Vector3(p.x, ground_y(p), p.z), obstacles, 3.0)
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
func _obstacle(foot: Vector3, size: Vector3, mat: Material) -> void:
	var g := ground_y(foot)
	for c in [Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)]:
		g = minf(g, ground_y(foot + c * size))
	var sunk := ground_y(foot) - g
	var s := Vector3(size.x, size.y + sunk, size.z)
	# all the cover is one mesh (one draw call)
	if _cover_batch == null:
		_cover_batch = MeshBatch.new()
	_cover_batch.box(Vector3(foot.x, g, foot.z), s, (mat as StandardMaterial3D).albedo_color)
	obstacles.append(AABB(Vector3(foot.x - size.x * 0.5, g, foot.z - size.z * 0.5), s))


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m


func _spawn_squad() -> void:
	for i in squad_size:
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.FRIENDLY, Vector3.ZERO)
		b.callsign = SQUAD_NAMES[i]
		b.set_role(SQUAD_ROLES[i])
		b.slot = i
		b.is_leader = i == 0
		b.set_riding()
		_seat_of[b.id] = i
		group_of[b.id] = "squad"
		_add(b)


## A friendly team on the ground, holding its position (some of them wounded) until picked up.
func _spawn_friendly_group(g: Dictionary) -> void:
	var c2: Vector2 = g["center"]
	var c := Vector3(c2.x, 0, c2.y)
	var roles: Array = g["roles"]
	var hurt: int = g.get("wounded", 0)
	for i in roles.size():
		var a := TAU * float(i) / float(roles.size())
		var p := c + Vector3(cos(a), 0, sin(a)) * (6.0 + 2.0 * (i % 2))
		p = CombatMath.push_out(p, obstacles, 0.8)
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
	var roles: Array = st["roles"]
	var spread := 30.0 if st["kind"] == "village" else 12.0
	for i in roles.size():
		var a := _rng.randf() * TAU
		var p := c + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(spread * 0.3, spread)
		p.y = ground_y(p)
		p = CombatMath.push_out(p, obstacles, 0.8)
		p = CombatMath.push_out(p, obstacles, 0.8)
		p.y = ground_y(p)
		if _too_close_to_base(p):
			continue
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.ENEMY, p)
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


## Enemies are never put inside the base's safe radius (MapLayout.SAFE_RADIUS).
func _too_close_to_base(p: Vector3) -> bool:
	if safe_radius <= 0.0 or Vector2(p.x - safe_center.x, p.z - safe_center.z).length() >= safe_radius:
		return false
	push_warning("enemy at %s is inside the FOB's %d m safe zone: not spawned" % [p, int(safe_radius)])
	return true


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


func report_contact(team: int, enemy: SoldierBrain) -> void:
	_contacts[team][enemy.id] = [enemy.pos, _time]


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
	var eye := shooter.pos + Vector3(0, CombatMath.EYE_STANDING if not shooter.crouched else CombatMath.EYE_CROUCHED, 0)
	var dist := shooter.pos.distance_to(target.pos)
	var expo := CombatMath.exposure(eye, target.pos, target.crouched, obstacles)
	if target.crouched and not target.has_cover and not target.moving:
		expo *= 0.5      # down low in the open: a small target, though not a hidden one
	if target.is_vehicle_gunner():
		expo *= 0.5      # behind the gun shield / cab
	var skill := shooter.skill * float(shooter.stat("skill"))
	var dmg: Array = shooter.stat("damage")
	var blast := float(shooter.stat("blast"))
	var sup := float(shooter.stat("suppress"))
	var rid := shooter.round_id()
	if blast > 0.0:
		_fire_rocket(shooter, target, eye, dist, maxf(expo, 0.6), skill, blast)
		return
	var falloff := float(shooter.vehicle.stat("gun_falloff")) if shooter.is_vehicle_gunner() else float(shooter.stat("falloff"))
	var p := CombatMath.hit_chance(dist, expo, shooter.moving, shooter.suppression, skill, falloff)
	p *= CombatMath.ballistic_factor(dist, rid, skill, 3.0 if target.moving else 0.0)
	var hit := _rng.randf() < p
	shot.emit(eye, shooter.role, shooter.team)
	# the shooter gives away where they are
	report_contact(target.team, shooter)
	var amount := _rng.randf_range(dmg[0], dmg[1])
	var stray := _rng.randf_range(dmg[0], dmg[1])
	var from_pos := shooter.pos
	var arrive := func() -> void:
		target.on_shot_at(from_pos, hit, amount)
		if not hit and target.is_vehicle_gunner() and motor_pool:
			motor_pool.stray_round(target, stray)
		target.suppression = minf(1.0, target.suppression + sup)
		# rounds landing close keep the target's buddies' heads down too
		for s in soldiers:
			if s != target and s.team == target.team and s.alive() and s.on_ground() and s.pos.distance_to(target.pos) < 3.0:
				s.suppression = minf(1.0, s.suppression + sup)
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
	report_contact(target.team, shooter)
	var dmg: Array = shooter.stat("damage")
	var full := _rng.randf_range(dmg[0], dmg[1])
	var from_pos := shooter.pos
	_in_flight.append([Ballistics.flight_time(rid, dist), func() -> void: blast_at(impact, radius, full, from_pos)])
	_spawn_tracer(eye + Basis(Vector3.UP, shooter.facing) * Vector3(0.14, 0.0, -0.9), impact + Vector3(0, 0.5, 0), rid)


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
func blast_at(at: Vector3, radius: float, damage: float, from: Vector3) -> void:
	if mirror:
		# the host does the damage; here only the fireball and the bang
		blast.emit(at)
		_spawn_blast(at)
		return
	if motor_pool:
		motor_pool.blast(at, radius, damage)
	for s in soldiers:
		if s.is_dead() or not s.on_ground():
			continue
		var d := s.pos.distance_to(at)
		if d < radius * 1.8:
			s.suppression = minf(1.0, s.suppression + 0.6 * (1.0 - d / (radius * 1.8)))
		if d < radius:
			var k := 1.0 - d / radius
			s.on_shot_at(from, k > 0.15, damage * k * k)
	blast.emit(at)
	_spawn_blast(at)


func _spawn_blast(at: Vector3) -> void:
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
	mi.global_position = at + Vector3(0, 0.8, 0)
	_blasts.append([mi, 0.0])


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
		mi.scale = Vector3.ONE * (1.0 + t * 4.0)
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
	for s in soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.on_ground() and not s.is_dead():
			centres.append(s.pos)
	var r2 := ACTIVE_RADIUS * ACTIVE_RADIUS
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
func bullet_step(a: Vector3, b: Vector3, shooter := Vector3.INF) -> bool:
	if shooter == Vector3.INF:
		shooter = heli.global_position
	if motor_pool and motor_pool.bullet_step(a, b):
		return true
	var stop := false
	for box in obstacles:
		if CombatMath.segment_hits_box(a, b, box):
			stop = true
			break
	var seg := b - a
	var len2 := seg.length_squared()
	if len2 < 1e-6:
		return stop
	for s in soldiers:
		if not s.alive() or not s.on_ground():
			continue
		var top := CombatMath.EYE_CROUCHED + 0.15 if s.crouched else CombatMath.EYE_STANDING + 0.15
		# closest point of the step to the soldier's centre line
		var c := s.pos + Vector3(0, top * 0.5, 0)
		var t := clampf((c - a).dot(seg) / len2, 0.0, 1.0)
		var p := a + seg * t
		var flat := Vector2(p.x - s.pos.x, p.z - s.pos.z).length()
		if flat < 0.35 and p.y > s.pos.y and p.y < s.pos.y + top:
			if not mirror:
				s.on_shot_at(shooter, true, _rng.randf_range(45.0, 70.0))
			return true
		if flat < 3.0 and p.y < s.pos.y + top + 2.0 and not mirror:
			s.suppression = minf(1.0, s.suppression + 0.08)
	return stop


func order(team: int) -> String:
	return _order[team]


## Where this soldier should be in the formation right now.
func formation_anchor(b: SoldierBrain) -> Vector3:
	var lead := leader(b.team)
	if _order[b.team] == "advance" and lead:
		var f := (_objective - lead.pos)
		f.y = 0.0
		f = f.normalized() if f.length() > 0.1 else Vector3.FORWARD
		if b == lead:
			return _objective
		var right := f.cross(Vector3.UP)
		var k := _rank(b)
		var side := -1.0 if k % 2 == 1 else 1.0
		var rank := float((k + 1) / 2)
		var q := lead.pos - f * rank * 3.5 + right * side * rank * 3.5
		q.y = ground_y(q)
		return q
	# regroup: a ring around the rally point, leader in the middle
	if b == lead:
		return _rally
	var k2 := _rank(b)
	var a := TAU * float(k2) / float(maxi(1, _alive_on_ground(b.team) - 1))
	var p := _rally + Vector3(sin(a), 0, cos(a)) * 4.0
	p.y = ground_y(p)
	return p


func leader(team: int) -> SoldierBrain:
	for s in soldiers:
		if s.team == team and s.alive() and s.on_ground() and not s.holds_post:
			return s
	return null


## Position among the living teammates on the ground (0 = leader).
func _rank(b: SoldierBrain) -> int:
	var k := 0
	for s in soldiers:
		if s == b:
			return k
		if s.team == b.team and s.alive() and s.on_ground() and not s.holds_post:
			k += 1
	return k


func _alive_on_ground(team: int) -> int:
	var n := 0
	for s in soldiers:
		if s.team == team and s.alive() and s.on_ground() and not s.holds_post:
			n += 1
	return n


func movers(team: int) -> int:
	var n := 0
	for s in soldiers:
		if s.team == team and s.state == SoldierBrain.State.TAKE_COVER:
			n += 1
	return n


func team_size(team: int) -> int:
	return _alive_on_ground(team)


## Just outside the cabin door on the soldier's seat side.
func door_point(b: SoldierBrain) -> Vector3:
	var side := -1.0 if b.slot % 2 == 0 else 1.0
	var p := heli.global_transform * Vector3(side * (_def().cabin_half_width + 1.35), 0, _def().door_z)
	p.y = ground_y(p)
	return p


# --- DROP / BOARD ------------------------------------------------------------------------
func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_B and controls:
		controls.action.emit("drop")


func _on_action(id: String) -> void:
	if id == "drop" and not mirror:
		request_drop()


func aboard() -> int:
	var n := 0
	for s in soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state == SoldierBrain.State.RIDING:
			n += 1
	return n


## Riders who can get out and fight (the wounded stay in the cabin).
func fit_aboard() -> int:
	var n := 0
	for s in soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state == SoldierBrain.State.RIDING and not s.wounded:
			n += 1
	return n


## Friendlies on the ground that a pickup here would reach: [fit, wounded].
func in_pickup_range() -> Array:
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


## DROP / PICK UP button: landed with fit troops aboard, they get out; otherwise everyone on the
## ground within PICKUP_RANGE runs back and boards, carrying their wounded, wherever you landed.
func request_drop() -> void:
	if _boarding:
		_say("WAITING FOR %d TO BOARD" % _count_state(SoldierBrain.State.BOARD), 2.0)
		return
	if fit_aboard() > 0:
		if _roping or _rope_pending:
			_say("FAST-ROPING: HOLD THE HOVER", 2.0)
			return
		if not heli.is_landed():
			var why := hover_problem()
			if why != "":
				_say(why, 2.5)
				return
			heli.set_cabin_doors(true)
			_rope_pending = true
			_say("ROPES OUT: HOLD THE HOVER", 2.5)
			return
		heli.set_cabin_doors(true)
		_drop_pending = true
		_say("DOORS OPEN: TROOPS OUT", 2.0)
		return
	if not heli.is_landed():
		_say("LAND NEAR THE SQUAD TO PICK THEM UP", 2.0)
		return
	var runners: Array = []
	var hurt: Array = []
	for s in soldiers:
		if s.team != SoldierBrain.FRIENDLY or not s.on_ground() or s.is_dead():
			continue
		if s.pos.distance_to(heli.global_position) > PICKUP_RANGE:
			continue
		if s.state == SoldierBrain.State.WOUNDED:
			hurt.append(s)
		else:
			s.start_board()
			release_cover(s)
			runners.append(s)
	if runners.is_empty():
		_say("NO TROOPS WITHIN %d M" % int(PICKUP_RANGE) if hurt.is_empty() else "NOBODY LEFT TO CARRY THE WOUNDED", 2.5)
		return
	# each wounded soldier gets the nearest free buddy
	var carried := 0
	for w in hurt:
		var best: SoldierBrain = null
		for r in runners:
			if r.carrying == null and (best == null or r.pos.distance_to(w.pos) < best.pos.distance_to(w.pos)):
				best = r
		if best:
			best.carry(w)
			carried += 1
	heli.set_cabin_doors(true)
	_boarding = true
	_say("PICKUP: %d COMING%s" % [runners.size(), "" if carried == 0 else ", CARRYING %d WOUNDED" % carried], 2.5)


# --- back at the base: replacements -----------------------------------------------------
## Squad members killed in action that nobody has replaced yet.
func replacements_needed() -> int:
	var n := 0
	for s in soldiers:
		if s.is_dead() and group_of.get(s.id, "") == "squad" and not _replaced.has(s.id):
			n += 1
	return n


## Landed at the base: fresh soldiers walk out of the barracks to fill the seats of the squad's
## dead, and squad members on the ground within `radius` of `base` get back in too. Returns
## [replacements sent, soldiers re-boarding].
func replenish_squad(base: Vector3, radius: float) -> Array:
	if heli == null or not heli.is_landed() or mirror:
		return [0, 0]
	var seats := _def().seats.size()
	var taken := aboard() + _count_state(SoldierBrain.State.BOARD)
	var runners := 0
	for s in soldiers:
		if group_of.get(s.id, "") != "squad" or not s.on_ground() or not s.alive() or s.state == SoldierBrain.State.BOARD:
			continue
		if Vector2(s.pos.x - base.x, s.pos.z - base.z).length() > radius or taken >= seats:
			continue
		s.start_board()
		release_cover(s)
		runners += 1
		taken += 1
	var fresh := 0
	for i in soldiers.size():
		var dead: SoldierBrain = soldiers[i]
		if taken >= seats:
			break
		if not dead.is_dead() or group_of.get(dead.id, "") != "squad" or _replaced.has(dead.id):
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
		group_of[b.id] = "squad"
		_add(b)
		b.start_board()
		fresh += 1
		taken += 1
	if runners + fresh > 0:
		heli.set_cabin_doors(true)
		_boarding = true
	return [fresh, runners]


## Why we can't fast-rope right now ("" = we can): too high, too low or drifting.
func hover_problem() -> String:
	var h: float = heli.fm.pos.y - heli.fm.ground_height.call(heli.fm.pos)
	var v := heli.fm.vel
	if h > ROPE_MAX_HEIGHT:
		return "TOO HIGH TO FAST-ROPE: DESCEND BELOW %d M" % int(ROPE_MAX_HEIGHT)
	if h < ROPE_MIN_HEIGHT:
		return "LAND OR CLIMB TO %d M TO FAST-ROPE" % int(ROPE_MIN_HEIGHT)
	if Vector2(v.x, v.z).length() > ROPE_MAX_DRIFT or absf(v.y) > 2.0:
		return "HOLD A STEADY HOVER TO FAST-ROPE"
	return ""


func _start_fast_rope() -> void:
	var per_side := [0, 0]
	for s in soldiers:
		if s.team != SoldierBrain.FRIENDLY or s.state != SoldierBrain.State.RIDING or s.wounded:
			continue
		var seat: Vector3 = _def().seats[_seat_of[s.id]]
		var side := signf(seat.x)
		var i := 0 if side < 0 else 1
		var path: Array[Vector3] = [Vector3(side * _def().cabin_half_width, _def().cabin_floor, _door_z_clamp(seat.z)), Vector3(side * (_def().cabin_half_width + 0.45), _def().cabin_floor, _def().door_z)]
		s.pos = heli.global_transform * seat
		s.exit_frame = heli.global_transform
		s.start_fast_rope(path, _def().rope_anchors[i], 0.3 + per_side[i] * 1.4)
		per_side[i] += 1
	_roping = true
	_set_rally()


## Every frame while roping: soldiers follow the drifting helicopter; if the hover is lost,
## the ones not on a rope yet sit back down.
func _update_fast_rope(dt: float) -> void:
	if _rope_pending and heli.cabin_doors_open() > 0.85:
		_rope_pending = false
		if hover_problem() == "":
			_start_fast_rope()
		else:
			_say("HOVER LOST: NOBODY WENT", 2.0)
	var on_ropes := 0
	var waiting := 0
	var lost := hover_problem() != "" or heli.is_landed() or heli.fm.crashed
	for s in soldiers:
		if s.state != SoldierBrain.State.DISMOUNT or not s.fast_rope:
			continue
		s.exit_frame = heli.global_transform
		if s.exit_delay > 0.0:
			s.pos = heli.global_transform * (_def().seats[_seat_of[s.id]] as Vector3)   # still in the seat
		if s.can_cancel_exit():
			if lost and not heli.is_landed():
				s.set_riding()
				waiting += 1
				continue
		on_ropes += 1
	if waiting > 0:
		_say("HOVER LOST: %d STAYED ABOARD" % waiting, 2.5)
	if _roping and on_ropes == 0:
		_roping = false
		_rope_linger = 1.5
	_rope_linger -= dt
	_draw_ropes(_roping or _rope_pending or _rope_linger > 0.0)


func _draw_ropes(show: bool) -> void:
	if _ropes.is_empty():
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.12, 0.1, 0.08)
		for a in _def().rope_anchors:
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
			_ropes.append(mi)
	for i in _ropes.size():
		var r := _ropes[i]
		r.visible = show and not heli.is_landed()
		if not r.visible:
			continue
		var top: Vector3 = heli.global_transform * _def().rope_anchors[i]
		var len := maxf(top.y, 0.1)
		r.global_transform = Transform3D(Basis().scaled(Vector3(1, len, 1)), Vector3(top.x, top.y * 0.5, top.z))


func _count_state(st: int) -> int:
	var n := 0
	for s in soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state == st:
			n += 1
	return n


func _start_dismount() -> void:
	var x := heli.global_transform
	var per_side := [0, 0]
	for s in soldiers:
		if s.team != SoldierBrain.FRIENDLY or s.state != SoldierBrain.State.RIDING or s.wounded:
			continue
		var seat: Vector3 = _def().seats[_seat_of[s.id]]
		var side := signf(seat.x)
		var z := _door_z_clamp(seat.z)
		var path: Array[Vector3] = [
			x * Vector3(side * _def().cabin_half_width, _def().cabin_floor, z),
			x * Vector3(side * (_def().cabin_half_width + 0.45), _def().cabin_floor, z),
			x * Vector3(side * (_def().cabin_half_width + 1.45), 0.0, z + 0.3),
		]
		path[2].y = ground_y(path[2])
		var k: int = per_side[0 if side < 0 else 1]
		per_side[0 if side < 0 else 1] = k + 1
		s.pos = x * seat
		s.start_dismount(path, 0.2 + k * 0.6)
	_set_rally()


## Rally beside the aircraft (on the ground below it), towards the objective if one is in reach.
func _set_rally() -> void:
	_pick_site(heli.global_position)
	var target_pos := _site_pos[_site]
	_has_objective = heli.global_position.distance_to(target_pos) < objective_max_walk and _enemies_left() > 0
	# stop short of the position, on the side we come from
	var from := heli.global_position - target_pos
	from.y = 0.0
	_objective = target_pos + (from.normalized() * 30.0 if from.length() > 1.0 else Vector3(0, 0, 30))
	if _site == 0:
		_objective = enemy_position + Vector3(0, 0, 30)
	_objective.y = ground_y(_objective)
	var away := heli.global_transform.basis.x
	if _has_objective:
		var d := target_pos - heli.global_position
		d.y = 0
		away = d.normalized()
	away.y = 0
	_rally = heli.global_position + away.normalized() * 14.0
	_rally.y = ground_y(_rally)
	_rally = CombatMath.push_out(_rally, obstacles, 1.0)
	_order[SoldierBrain.FRIENDLY] = "regroup"
	_regroup_time = 0.0
	_secured_said = false


## Enemies still fighting at the site the squad is going for (or at `site`).
func _enemies_left(site := -1) -> int:
	if mirror:
		if site < 0:
			var n := 0
			for k in _mirror_left:
				n += int(k)
			return n
		return int(_mirror_left[site]) if site < _mirror_left.size() else 0
	if site < 0:
		site = _site
	var n := 0
	for s in soldiers:
		if s.team == SoldierBrain.ENEMY and s.alive() and _site_of.get(s.id, 0) == site:
			n += 1
	return n


## Go for the nearest position (to `from`) that still has enemies; the default one if none do.
func _pick_site(from: Vector3) -> void:
	var best := -1
	var best_d := INF
	for i in _site_pos.size():
		if _enemies_left(i) == 0:
			continue
		var d := from.distance_to(_site_pos[i])
		if d < best_d:
			best_d = d
			best = i
	_site = best if best >= 0 else 0


func site_name(i: int) -> String:
	return _site_names[i]


func site_count() -> int:
	return _site_pos.size()


func site_position(i: int) -> Vector3:
	return _site_pos[i]


# --- frame update ------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if heli == null:
		return
	_time += dt
	_active_t -= dt
	if _active_t <= 0.0:
		_active_t = 1.0
		_update_active()
	if mirror:
		return
	if _drop_pending and heli.cabin_doors_open() > 0.85:
		_drop_pending = false
		_start_dismount()
	if heli.fm.crashed:
		for s in soldiers:
			if s.state == SoldierBrain.State.RIDING:
				s.on_shot_at(heli.global_position, true, 999.0)
	_update_in_flight(dt)
	_update_boarding()
	_update_fast_rope(dt)
	_treat_wounded()
	_update_orders(dt)
	if motor_pool:
		motor_pool.update(dt)
	for s in soldiers:
		s.update(dt, self)
		if not s.alive():
			release_cover(s)


func _update_boarding() -> void:
	if not _boarding:
		return
	var landed := heli.is_landed() and heli.cabin_doors_open() > 0.85
	var still := 0
	var left_behind := 0
	for s in soldiers:
		if s.state != SoldierBrain.State.BOARD:
			continue
		if not heli.is_landed():
			s.abort_board()                         # the aircraft left without them
			left_behind += 1
			continue
		still += 1
		if landed and s.pos.distance_to(door_point(s)) < 0.8:
			var w: SoldierBrain = s.carrying
			s.set_riding()
			_take_seat(s)
			if w and w.carried_by == s:
				w.set_riding()
				_take_seat(w)
	if left_behind > 0:
		var lead := leader(SoldierBrain.FRIENDLY)
		if lead:
			_hold(lead.pos)
		_say("%d LEFT BEHIND" % left_behind, 2.5)
	if still == 0:
		_boarding = false
		if aboard() > 0 and heli.is_landed():
			_say("%d ABOARD: DOORS CLOSING" % aboard(), 2.0)
			heli.set_cabin_doors(false)


## Soldiers who were not in the cabin at the start need a seat (the first free one; when the
## cabin is full they squeeze in on top of someone).
func _take_seat(s: SoldierBrain) -> void:
	if _seat_of.has(s.id) and _seat_free(_seat_of[s.id], s):
		return
	for i in _def().seats.size():
		if _seat_free(i, s):
			_seat_of[s.id] = i
			return
	_seat_of[s.id] = s.id % _def().seats.size()


func _seat_free(i: int, me: SoldierBrain) -> bool:
	for o in soldiers:
		if o != me and o.state == SoldierBrain.State.RIDING and _seat_of.get(o.id, -1) == i:
			return false
	return true


## Landing back on the pad (the aid station) with wounded aboard gets them treated.
func _treat_wounded() -> void:
	if not heli.is_landed() or Vector2(heli.global_position.x, heli.global_position.z).length() > AID_STATION_RADIUS:
		return
	var n := 0
	var treated := []
	for s in soldiers:
		if s.state == SoldierBrain.State.RIDING and s.wounded:
			s.heal()
			treated.append(s)
			n += 1
	if n > 0:
		wounded_treated.emit(treated)
		_say("%d WOUNDED TREATED: BACK IN THE FIGHT" % n, 3.0)


func _update_orders(dt: float) -> void:
	var f := SoldierBrain.FRIENDLY
	if _order[f] == "regroup":
		_regroup_time += dt
		var all_there := true
		var n := 0
		for s in soldiers:
			if s.team != f or not s.alive() or not s.on_ground() or s.holds_post:
				continue
			n += 1
			if s.state != SoldierBrain.State.REGROUP or s.pos.distance_to(formation_anchor(s)) > 2.5:
				all_there = false
		if n > 0 and _has_objective and _enemies_left() > 0 and (all_there or _regroup_time > 15.0) and _regroup_time > 3.0:
			_order[f] = "advance"
			_say("SQUAD MOVING OUT", 2.0)
	elif _order[f] == "advance":
		var lead := leader(f)
		if lead and lead.pos.distance_to(_objective) < 4.0 and contacts(f).is_empty():
			# reached the objective with nobody around: hold there, or push on if enemies are left
			if _enemies_left() > 0:
				_objective = _site_pos[_site]
				if lead.pos.distance_to(_site_pos[_site]) < 6.0:
					_hold(_site_pos[_site])
			else:
				_hold(lead.pos)
	if _enemies_left() == 0 and not _secured_said and _alive_on_ground(f) > 0:
		_secured_said = true
		_say("%s SECURE: land and press PICK UP to collect the squad" % _site_names[_site].to_upper(), 5.0)
		_hold(leader(f).pos)


## Send the squad on from `at` (where the trucks dropped them) to the nearest enemy position.
func move_squad_to(at: Vector3) -> void:
	_pick_site(at)
	var target_pos := _site_pos[_site]
	var from := at - target_pos
	from.y = 0.0
	_objective = target_pos + (from.normalized() * 30.0 if from.length() > 1.0 else Vector3(0, 0, 30))
	_objective.y = ground_y(_objective)
	_rally = CombatMath.push_out(at, obstacles, 1.0)
	_rally.y = ground_y(_rally)
	_order[SoldierBrain.FRIENDLY] = "regroup"
	_has_objective = _enemies_left() > 0 and at.distance_to(target_pos) < objective_max_walk
	_regroup_time = 0.0
	_secured_said = false


func _hold(at: Vector3) -> void:
	_rally = at
	_order[SoldierBrain.FRIENDLY] = "regroup"
	_has_objective = _enemies_left() > 0 and at.distance_to(_site_pos[_site]) < objective_max_walk
	_regroup_time = 0.0


func _process(dt: float) -> void:
	if heli == null:
		return
	if mirror:
		mirror_smooth(dt)
	var x := heli.global_transform
	for s in soldiers:
		var node: Soldier = nodes[s.id]
		if s.state == SoldierBrain.State.RIDING and mirror:
			# in a player's cabin: the host sends the seat in that aircraft's frame
			var frame: Transform3D = mirror_frame.call(int(s.get_meta("net_slot", 0))) if mirror_frame.is_valid() else Transform3D.IDENTITY
			node.sync(dt, frame * Transform3D(Basis(Vector3.UP, s.facing), s.pos), true)
		elif s.state == SoldierBrain.State.RIDING:
			var seat: Vector3 = _def().seats[_seat_of[s.id]]
			# face out of the nearer door
			var b := Basis(Vector3.UP, PI * 0.5 if seat.x < 0 else -PI * 0.5)
			node.sync(dt, x * Transform3D(b, seat), true)
		else:
			node.sync(dt, Transform3D.IDENTITY, false)
	_update_tracers(dt)
	_update_blasts(dt)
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


func _update_label() -> void:
	if mirror:
		_update_mirror_label()
		return
	# the button says what it will do
	if controls:
		controls.labels["drop"] = ("DROP TROOPS" if heli.is_landed() else "FAST ROPE") if fit_aboard() > 0 else "PICK UP"
	if _label == null:
		return
	var ground := 0
	var down := 0
	var hurt_ground := 0
	var hurt_aboard := 0
	var states := {}
	for s in soldiers:
		if s.team != SoldierBrain.FRIENDLY:
			continue
		if s.is_dead():
			if not _replaced.has(s.id):
				down += 1
		elif s.state == SoldierBrain.State.RIDING:
			if s.wounded:
				hurt_aboard += 1
		elif s.state == SoldierBrain.State.WOUNDED:
			hurt_ground += 1
		else:
			ground += 1
			states[s.state_name()] = states.get(s.state_name(), 0) + 1
	var lines := PackedStringArray()
	lines.append("SQUAD  %d aboard   %d on the ground   %d wounded   %d dead" % [aboard(), ground, hurt_ground + hurt_aboard, down])
	if not states.is_empty():
		var parts := PackedStringArray()
		for k in states:
			parts.append("%s %d" % [k, states[k]])
		lines.append("       " + ", ".join(parts))
	var near := _nearest_site_with_enemies(heli.global_position)
	if near >= 0:
		var sp := _site_pos[near]
		lines.append("ENEMY  %s: %d left   (%d m %s)" % [_site_names[near].to_upper(), _enemies_left(near),
			int(Vector2(sp.x - heli.global_position.x, sp.z - heli.global_position.z).length()), _compass(sp - heli.global_position)])
	else:
		lines.append("ENEMY  all positions cleared")
	if heli.is_landed() and not _boarding:
		if fit_aboard() > 0:
			lines.append("Press DROP TROOPS (B) to put the squad down")
		else:
			var r := in_pickup_range()
			if r[0] > 0:
				lines.append("Press PICK UP (B): %d in range%s" % [r[0], "" if r[1] == 0 else ", %d wounded" % r[1]])
	elif fit_aboard() > 0 and not heli.is_landed() and not _roping and not _rope_pending:
		var why := hover_problem()
		lines.append("FAST ROPE (B): ready" if why == "" else "Fast rope: " + why.to_lower())
	if hurt_aboard > 0:
		lines.append("%d wounded aboard: land on the pad to treat them" % hurt_aboard)
	if motor_pool and motor_pool.status_line() != "":
		lines.append(motor_pool.status_line())
	if status_extra != "":
		lines.append(status_extra)
	_label.text = "\n".join(lines)


## Co-op client: no squad of our own yet, so only where the enemy is.
func _update_mirror_label() -> void:
	if _label == null:
		return
	var lines := PackedStringArray()
	var near := _nearest_site_with_enemies(heli.global_position)
	if near >= 0:
		var sp := _site_pos[near]
		lines.append("ENEMY  %s: %d left   (%d m %s)" % [_site_names[near].to_upper(), _enemies_left(near),
			int(Vector2(sp.x - heli.global_position.x, sp.z - heli.global_position.z).length()), _compass(sp - heli.global_position)])
	elif not _mirror_left.is_empty():
		lines.append("ENEMY  all positions cleared")
	if status_extra != "":
		lines.append(status_extra)
	_label.text = "\n".join(lines)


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
		b.set_role(d["role"])
		_add_mirrored(b)
	var riding_before := b.state == SoldierBrain.State.RIDING
	b.state = d["state"]
	b.crouched = d["crouched"]
	b.moving = d["moving"]
	b.firing = d["firing"]
	b.wounded = d["wounded"]
	b.carried_by = _carrier_stub if d["carried"] else null
	var riding := b.state == SoldierBrain.State.RIDING
	var to: Vector3 = d["pos"]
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
		if _enemies_left(i) == 0:
			continue
		var d := from.distance_to(_site_pos[i])
		if d < best_d:
			best_d = d
			best = i
	return best


func _compass(d: Vector3) -> String:
	var deg := fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0)
	return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][int(round(deg / 45.0)) % 8]


func _say(text: String, seconds: float) -> void:
	said.emit(text)
	if controls:
		controls.show_message(text, seconds)
	else:
		print("[battlefield] ", text)


static var _fallback_def: AircraftDef

## The flown aircraft's cabin layout (seats, doors, rope anchors); the Black Hawk's without one.
func _def() -> AircraftDef:
	if heli and heli.def:
		return heli.def
	if _fallback_def == null:
		_fallback_def = AircraftDef.new()
	return _fallback_def


func _door_z_clamp(z: float) -> float:
	var d := _def()
	return clampf(z, d.door_z - d.door_half, d.door_z + d.door_half)
