class_name VehicleRide
extends Node3D
## The player in a ground vehicle of his side (MarineDirector makes one; he walks up and gets in).
## He takes any of its places and changes between them:
##   driver    drives it himself with the stick, head out of the hatch or in the cab
##   gunner    aims its gun with his view (laser range, the round's drop), missiles where it has them
##   rider     sits on the deck, under the canvas or beside the driver and shoots his own weapon
## The other places get an AI crew; the AI driver goes where he is sent, by road on the Germany map
## (RideRoads). The squad can climb on as well. The vehicle is the same VehicleBrain the battle knows:
## the enemy shoots at it, armour counts, and when it is knocked out he is thrown clear, badly hurt.
## Places and guns per vehicle: RideSpots. Views: view(); buttons: MarineControls.

const REACH := 4.5                    # m from its side: he can get in
const CALL_REACH := 3000.0
const MISSILE_HIT := 0.92
const MAX_RANGE := 4000.0
const FAR_POINT := 1500.0
const LASER_EVERY := 0.1
const SIT_DROP := 0.45                # a sitting man's hips are this far above his node
const SENS := 0.005
const SIGHT_FOV := 40.0
const ZOOM_FOV := 9.0
const BASE_REACH := 400.0             # stopped this near the base it takes on ammunition
const REARM_TIME := 8.0
const SQUAD_REACH := 70.0
const COAX_GAP := 0.09

var director: MarineDirector
var battle: Battlefield
var audio: GameAudio
var v: VehicleBrain
var post := ""                        # "driver", "gunner", "rider"; "" on foot
var outside := false                  # looking at it from behind
var zoomed := false
var look_yaw := 0.0                   # gunner: in the world, else from the vehicle's nose
var look_pitch := 0.0
var order := ""                       # what the AI driver is doing, for the screen
var aim_point := Vector3.INF
var aim_vehicle: VehicleBrain
var range_m := 0.0
var trigger := false
var coax := false
var ammo := {}                        # vehicle id -> rounds left for its gun
var called: VehicleBrain              # on its way to him with an AI crew

var _laser: GunnerSight
var _guns: Bullets
var _shells: TankShells
var _next_round := 0.0
var _next_coax := 0.0
var _tracer := 0
var _laser_t := 0.0
var _near_t := 0.0
var _rearm_t := 0.0
var _kick := 0.0
var _mag := 0
var _hired: Array[SoldierBrain] = []  # AI crew that only exists while he is out here
var _stood_up := {}                   # seat -> the man who gave it up for him
var _flags := {}                      # vehicle id -> [vehicle, drill, posted] as it was found
var _plans: Array[Dictionary] = []    # ways being worked out: {v, way, last, stale, task}
var _far := {}                        # vehicle id -> where it is bound for beyond this stage
var _engine: AudioStreamPlayer3D
var _tracks: AudioStreamPlayer3D
var _rng := RandomNumberGenerator.new()


func setup(d: MarineDirector) -> void:
	director = d
	battle = d.battle
	audio = d.audio
	_rng.randomize()
	_laser = GunnerSight.new()
	_laser.ground_height = d.ground
	_laser.ray = battle.sight_ray
	add_child(_laser)
	_guns = Bullets.new()
	_guns.ground_height = d.ground
	_guns.hit_test = _round_step
	_guns.impact = battle.round_impact
	_guns.explode = func(at: Vector3, radius: float, damage: float, from: Vector3) -> void:
		battle.small_blast(at, radius, damage, from)
		_mine(at, radius * 1.5)
	add_child(_guns)
	_shells = TankShells.new()
	_shells.battle = battle
	_shells.ground_height = d.ground
	_shells.landed.connect(func(at: Vector3, _id: String, _hit: VehicleBrain) -> void: _mine(at, TankShells.HEAT_RADIUS))
	add_child(_shells)


func riding() -> bool:
	return v != null


## Looking over the sight of a gun: an enclosed turret, a tank gun, a missile launcher.
func sighted() -> bool:
	return post == "gunner" and (v.enclosed() or not v.cannon().is_empty() or bool(VehicleBrain.KINDS[v.kind].get("missile_only", false)))


func in_sight() -> bool:
	return riding() and sighted() and not outside


# --- getting in and out ----------------------------------------------------------------------------
## The vehicle of his side he stands beside, or null.
func at_hand() -> VehicleBrain:
	var m := director.marine
	if m == null or riding() or not m.alive() or not m.on_ground() or m.state == SoldierBrain.State.WOUNDED or battle.motor_pool == null:
		return null
	var best: VehicleBrain = null
	var near := REACH
	for x in battle.motor_pool.vehicles:
		if x.team != SoldierBrain.FRIENDLY or not RideSpots.can_ride(x) or x.pos.distance_squared_to(m.pos) > 200.0:
			continue
		var d := _gap(x, m.pos)
		if d < near:
			near = d
			best = x
	return best


## How far `p` is from the side of `x`.
static func _gap(x: VehicleBrain, p: Vector3) -> float:
	var l := Basis(Vector3.UP, x.heading).inverse() * (p - x.pos)
	return Vector2(maxf(absf(l.x) - float(x.stat("width")) * 0.5, 0.0), maxf(absf(l.z) - float(x.stat("length")) * 0.5, 0.0)).length()


func enter(x: VehicleBrain, where := "") -> bool:
	if riding() or not RideSpots.can_ride(x):
		return false
	if absf(x.speed) > 1.5:
		director._say("WAIT FOR IT TO STOP", 1.5)
		return false
	var posts := RideSpots.posts(x)
	if where == "" or where not in posts:
		where = posts[0]
	var m := director.marine
	m.heal_left = 0.0
	m.aiming = false
	battle.release_cover(m)
	_adopt(x)
	v = x
	order = ""
	if x == called:
		called = null
	_mag = m.mag
	outside = false
	_shells.tank = v
	_start_engine()
	_sit(where)
	director._say("%s: %s" % [v.display_name(), _place_name()], 2.5)
	return true


## The next place in the vehicle.
func next_post() -> void:
	if not riding():
		return
	var posts := RideSpots.posts(v)
	if posts.size() < 2:
		return
	_sit(posts[(posts.find(post) + 1) % posts.size()])
	director._say(_place_name(), 1.5)


func can_change() -> bool:
	return riding() and RideSpots.posts(v).size() > 1


func _place_name() -> String:
	match post:
		"driver": return "YOU DRIVE"
		"gunner": return "ON THE GUN"
	return "RIDING IN BACK" if RideSpots.under_cover(v) and RideSpots.cab_seat(v).is_empty() else ("BESIDE THE DRIVER" if RideSpots.under_cover(v) else "RIDING ON TOP")


func _sit(where: String) -> void:
	var m := director.marine
	_let_go()
	if post != "":                        # up from the seat he had; the man he moved gets it back
		v.seats[m.vehicle_seat] = null
		v.perch.erase(m.vehicle_seat)
		_back_to_seat(m.vehicle_seat)
	var seat := _seat_for(where)
	_stand_up(seat)
	post = where
	v.seats[seat] = m
	m.vehicle = v
	m.vehicle_seat = seat
	m.enter_vehicle()
	m.mag = _mag
	m.rides_outside = where == "rider"
	m.trigger = false
	m.aiming = false
	if where == "rider":
		_perch(seat)
	m.pos = v.seat_point(seat)
	_crew_up(v)
	v.by_hand = where == "driver"
	if where == "driver":
		_forget_way(v)
		order = ""
	zoomed = false
	coax = false
	aim_point = Vector3.INF
	aim_vehicle = null
	look_pitch = -0.06
	match where:
		"driver":
			look_yaw = 0.0
		"gunner":
			var view := _view()
			look_yaw = v.heading + (view.turret.rotation.y if view and view.turret else 0.0)
			look_pitch = view.gun.rotation.x if view and view.gun else 0.0
		"rider":
			# under the canvas he starts looking out over the tailboard
			look_yaw = PI * signf(_rider_faces()) if RideSpots.under_cover(v) and RideSpots.cab_seat(v).is_empty() else _rider_faces()


## Hands off wheel and gun.
func _let_go() -> void:
	v.by_hand = false
	v.hand = Vector2.ZERO
	v.lay = Vector2.INF
	v.lay_rate = 0.0
	trigger = false
	if post == "rider":
		_mag = director.marine.mag


func _seat_for(where: String) -> int:
	match where:
		"driver": return VehicleBrain.DRIVER
		"gunner": return VehicleBrain.GUNNER
	return _free_place(v) if _free_place(v) >= 0 else RideSpots.rider_from(v)


## A free seat for one more man to ride in, one with a place to sit; -1 when full.
func _free_place(x: VehicleBrain) -> int:
	var from := RideSpots.rider_from(x)
	var spots := RideSpots.places(x)
	for seat in range(from, x.seats.size()):
		if x.seats[seat] == null and (spots.is_empty() or seat - from < spots.size()):
			return seat
	return -1


## The man in `seat` sits outside (or on the bench) from now on.
func _perch(seat: int, x: VehicleBrain = null) -> void:
	if x == null:
		x = v
	var spots := RideSpots.places(x)
	if spots.is_empty():
		return
	var spot: Array = spots[mini(seat - RideSpots.rider_from(x), spots.size() - 1)]
	x.perch[seat] = [(spot[0] as Vector3) - Vector3(0, SIT_DROP, 0), spot[1]]


## Whoever sits in `seat` makes room: into a free place, else he gets out and waits.
func _stand_up(seat: int) -> void:
	var s: SoldierBrain = v.seats[seat]
	if s == null or s == director.marine:
		return
	v.seats[seat] = null
	v.perch.erase(seat)
	if s in _hired:
		_hired.erase(s)
		battle.dismiss(s)
		return
	_stood_up[seat] = s
	var to := _free_place(v)
	if to >= 0 and to != seat and s.state == SoldierBrain.State.IN_VEHICLE:
		v.seats[to] = s
		s.vehicle_seat = to
		_perch(to)
	else:
		_step_out(s, seat)


func _step_out(s: SoldierBrain, seat: int) -> void:
	s.leave_vehicle(battle.motor_pool._ground_at(v.door_point(seat)))


## The man who gave up `seat` for the player gets it back, if he is still about.
func _back_to_seat(seat: int) -> void:
	var s: SoldierBrain = _stood_up.get(seat)
	_stood_up.erase(seat)
	if s == null or not s.alive() or s.state == SoldierBrain.State.WOUNDED or v.destroyed or v.seats[seat] != null:
		return
	if s.vehicle == v:
		v.seats[s.vehicle_seat] = null
		v.perch.erase(s.vehicle_seat)
	elif s.vehicle != null or not s.on_ground() or s.pos.distance_to(v.pos) > 40.0:
		return
	s.vehicle = v
	s.vehicle_seat = seat
	v.seats[seat] = s
	s.enter_vehicle()
	s.pos = v.seat_point(seat)


## A driver and a gunner for `x` where there is none.
func _crew_up(x: VehicleBrain) -> void:
	if x.is_static():
		return
	for seat: int in [VehicleBrain.DRIVER, VehicleBrain.GUNNER] if x.armed() else [VehicleBrain.DRIVER]:
		if x.seats[seat] != null:
			continue
		var s := battle.enlist(x.team, "machine_gunner" if seat == VehicleBrain.GUNNER else "rifleman", x.pos, "%s %s" % [x.display_name(), "gunner" if seat == VehicleBrain.GUNNER else "driver"])
		s.guard_facing = x.heading
		s.facing = x.heading
		s.vehicle = x
		s.vehicle_seat = seat
		x.seats[seat] = s
		s.enter_vehicle()
		s.pos = x.seat_point(seat)
		_hired.append(s)


## His for now: the squad's convoys and the vehicle drill leave it alone.
func _adopt(x: VehicleBrain) -> void:
	if not _flags.has(x.id):
		_flags[x.id] = [x, x.drill, x.posted]
	x.drill = false
	x.posted = true
	x.player = true


## GET OUT: beside it, the squad too. False when it is still moving.
func leave(quiet := false) -> bool:
	if not riding():
		return true
	if absf(v.speed) > 2.0 and not quiet:
		director._say("STOP FIRST", 1.5)
		return false
	var m := director.marine
	var seat := m.vehicle_seat
	_let_go()
	v.seats[seat] = null
	v.perch.erase(seat)
	m.leave_vehicle(_beside(seat))
	m.state = SoldierBrain.State.GUARD
	m.mag = _mag
	_back_to_seat(seat)
	squad_out()
	_forget_way(v)
	_left()
	return true


## On the ground by his door, or on the other side when a wall is in the way.
func _beside(seat: int) -> Vector3:
	var at := v.door_point(seat)
	if director.obstacle_index:
		var boxes := director.obstacle_index.near(at, 4.0).filter(func(e: Array) -> bool: return e[1] != "foliage")
		for p: Vector3 in [at, v.pos * 2.0 - at, v.pos - v.forward() * (float(v.stat("length")) * 0.5 + 1.2)]:
			if not boxes.any(func(e: Array) -> bool: return (e[0] as AABB).grow(0.3).has_point(p + Vector3.UP * 0.8)):
				at = p
				break
	return battle.motor_pool._ground_at(at)


## He is out of it, however that came about.
func _left() -> void:
	var m := director.marine
	m.rides_outside = false
	m.trigger = false
	if v:
		v.by_hand = false
		v.hand = Vector2.ZERO
		v.lay = Vector2.INF
		v.lay_rate = 0.0
		v.close_by.clear()
	var yaw := world_yaw()
	v = null
	post = ""
	order = ""
	zoomed = false
	_stood_up.clear()
	_stop_engine()
	if director.cam:
		director.cam.yaw = yaw
		director.cam._apply_view()


## Back in the pilot's seat: the hired men go, the vehicles are what they were.
func stand_down() -> void:
	leave(true)
	called = null
	for s in _hired:
		if s.vehicle and s.vehicle_seat >= 0 and s.vehicle.seats[s.vehicle_seat] == s:
			s.vehicle.seats[s.vehicle_seat] = null
		if not s.is_dead():
			battle.dismiss(s)
	_hired.clear()
	for id: int in _flags:
		var x: VehicleBrain = _flags[id][0]
		x.drill = _flags[id][1]
		x.posted = _flags[id][2]
		x.player = false
		x.stop()
		x.close_by.clear()
	_flags.clear()


# --- the squad -----------------------------------------------------------------------------------------
func _squad_near(at: Vector3) -> Array:
	var sq := battle.local_squad()
	return battle.soldiers.filter(func(s: SoldierBrain) -> bool:
		return s != director.marine and battle._in_squad(s, sq) and s.alive() and s.on_ground() and s.state != SoldierBrain.State.WOUNDED \
			and s.state != SoldierBrain.State.BOARD and s.state != SoldierBrain.State.MOUNT and s.pos.distance_to(at) < SQUAD_REACH)


func squad_can_mount() -> bool:
	return riding() and not v.is_static() and _free_place(v) >= 0 and not _squad_near(v.pos).is_empty()


func squad_aboard() -> int:
	if not riding():
		return 0
	var sq := battle.local_squad()
	var n := 0
	for s: SoldierBrain in v.occupants():
		if s != director.marine and battle._in_squad(s, sq) and s.state == SoldierBrain.State.IN_VEHICLE:
			n += 1
	return n


## The squad runs to it and climbs on, as many as there is room for.
func squad_mount() -> int:
	var n := 0
	for s: SoldierBrain in _squad_near(v.pos):
		var seat := _free_place(v)
		if seat < 0:
			break
		battle.release_cover(s)
		v.seats[seat] = s
		_perch(seat)
		s.start_mount(v, seat)
		n += 1
	return n


func squad_out() -> int:
	var sq := battle.local_squad()
	var n := 0
	for seat in v.seats.size():
		var s: SoldierBrain = v.seats[seat]
		if s == null or s == director.marine or not battle._in_squad(s, sq) or _stood_up.values().has(s) or seat < RideSpots.rider_from(v):
			continue
		v.seats[seat] = null
		v.perch.erase(seat)
		if s.state == SoldierBrain.State.IN_VEHICLE:
			_step_out(s, seat)
			n += 1
		elif s.vehicle == v:
			s.vehicle = null
			s.vehicle_seat = -1
			s.state = SoldierBrain.State.REGROUP
	return n


# --- the AI driver -----------------------------------------------------------------------------------------
func can_order() -> bool:
	return riding() and post != "driver" and not v.is_static()


func drive_to(at: Vector3, name_ := "") -> void:
	if not can_order():
		return
	_send(v, at)
	order = "DRIVING TO %s" % (name_ if name_ != "" else "THE SPOT YOU MARKED")
	director._say("DRIVER: %s, %s" % ["ON THE WAY TO " + name_ if name_ != "" else "MOVING", RadioMarkHud._dist(v.pos.distance_to(at))], 2.5)


func halt() -> void:
	if can_order():
		_forget_way(v)
		order = ""
		director._say("DRIVER: STOPPING", 1.5)


const STAGE := 9500.0                 # m planned at a time

## By road where there is one. The way is worked out on another thread (a second or so on a phone).
func _send(x: VehicleBrain, at: Vector3) -> void:
	at.y = battle.ground_y(at)
	x.stop()
	for p in _plans:
		if p["v"] == x:
			p["stale"] = true
	_far.erase(x.id)
	var land := CombatMath.ground as Terrain
	if land == null or land.germany == null:
		battle.motor_pool._drive(x, at)
		return
	var from := Vector2(x.pos.x, x.pos.z)
	var to := Vector2(at.x, at.z)
	var last := true
	if from.distance_to(to) > RideRoads.MAX_LENGTH:
		_far[x.id] = at
		to = from.move_toward(to, STAGE)
		last = false
	var plan := {"v": x, "way": PackedVector2Array(), "last": last, "stale": false}
	var data := land.germany
	plan["task"] = WorkerThreadPool.add_task(func() -> void: plan["way"] = RideRoads.route(data, from, to))
	_plans.append(plan)


## The ways that are ready: off they go. `wait`: do not go on before they are.
func take_plans(wait := false) -> void:
	for p: Dictionary in _plans.duplicate():
		if not wait and not WorkerThreadPool.is_task_completed(p["task"]):
			continue
		WorkerThreadPool.wait_for_task_completion(p["task"])
		_plans.erase(p)
		var x: VehicleBrain = p["v"]
		if p["stale"] or x.destroyed or x.by_hand or not _flags.has(x.id):
			continue
		var way: PackedVector2Array = p["way"]
		if not p["last"] and way.size() > 1:
			way.remove_at(way.size() - 1)        # a stage ends on the road
		var pts := []
		for q in way:
			pts.append(Vector3(q.x, CombatMath.ground_y(q.x, q.y), q.y))
		x.drive_route(pts)


func _planning(x: VehicleBrain) -> bool:
	return _plans.any(func(p: Dictionary) -> bool: return p["v"] == x and not p["stale"])


func _forget_way(x: VehicleBrain) -> void:
	x.stop()
	_far.erase(x.id)
	for p in _plans:
		if p["v"] == x:
			p["stale"] = true


## Still under way: planning, driving, or with another stage to go.
func under_way(x: VehicleBrain) -> bool:
	if _planning(x) or not x.arrived():
		return true
	if _far.has(x.id):
		_send(x, _far[x.id])
		return true
	return false


func _exit_tree() -> void:
	take_plans(true)


## Places to send him: [name, where], the nearest first.
func places() -> Array:
	var out := []
	var here := v.pos if riding() else director.marine.pos
	var home := Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y)
	if home.distance_to(Vector3(here.x, 0, here.z)) > 350.0:
		out.append(["BASE", home])
	for z: Dictionary in MapLayout.LANDING_ZONES:
		var c: Vector2 = z["center"]
		out.append([String(z.get("name", "LANDING ZONE")).to_upper(), Vector3(c.x, 0, c.y)])
	for i in battle.site_count():
		if battle.site_open(i) and not MapLayout.peaceful():
			var p := battle.site_position(i)
			out.append([battle.site_name(i).to_upper(), p + (here - p).normalized() * 260.0])
	out = out.filter(func(e: Array) -> bool: return Vector2(e[1].x - here.x, e[1].z - here.z).length() > 200.0)
	out.sort_custom(func(a: Array, b: Array) -> bool: return Vector2(a[1].x - here.x, a[1].z - here.z).length() < Vector2(b[1].x - here.x, b[1].z - here.z).length())
	return out


## CALL A VEHICLE: the nearest free one of his side comes to him with an AI crew.
func call_vehicle() -> void:
	var m := director.marine
	var best: VehicleBrain = null
	var near := CALL_REACH
	for x in battle.motor_pool.vehicles:
		if x.team != SoldierBrain.FRIENDLY or not RideSpots.can_ride(x) or x.is_static() or (x.posted and not _flags.has(x.id)) or x.occupants().size() > (2 if _flags.has(x.id) else 0):
			continue
		var d := x.pos.distance_to(m.pos)
		if d < near:
			near = d
			best = x
	if best == null:
		director._say("NO FREE VEHICLE WITHIN %d KM" % int(CALL_REACH / 1000.0), 2.5)
		return
	if _gap(best, m.pos) < 12.0:
		director._say("THE %s IS RIGHT HERE" % best.display_name(), 2.0)
		return
	_adopt(best)
	_crew_up(best)
	called = best
	_send(best, m.pos + (best.pos - m.pos).normalized() * (float(best.stat("length")) * 0.5 + 3.0))
	director._say("%s: COMING TO YOU, %s" % [best.display_name(), RadioMarkHud._dist(near)], 3.0)


# --- every step --------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	_shells.step(dt)
	_next_round -= dt
	_next_coax -= dt
	_near_t -= dt
	if _near_t <= 0.0:
		_near_t = 0.25
		for x: VehicleBrain in [v, called]:
			if x and not x.destroyed:
				x.close_by = _around(x)
	take_plans()
	if called and (called.destroyed or not under_way(called)):
		if not called.destroyed:
			director._say("%s: HERE WE ARE, GET IN" % called.display_name(), 2.5)
		called.close_by.clear()
		called = null
	if not riding():
		return
	var m := director.marine
	if v.destroyed or m.vehicle != v or m.state != SoldierBrain.State.IN_VEHICLE:
		if v.destroyed:
			director._say("YOUR %s IS KNOCKED OUT" % v.display_name(), 3.5)
		v.perch.clear()
		if m.vehicle == v:
			m.leave_vehicle(battle.motor_pool._ground_at(v.door_point(maxi(m.vehicle_seat, 0))))
		m.mag = _mag
		_left()
		return
	m.door_open = post == "rider" and _clear_shot()
	m.aboard_moving = absf(v.speed) > 3.0
	if post != "driver" and order != "" and not under_way(v):
		order = ""
		director._say("DRIVER: WE'RE HERE", 2.0)
	if post == "gunner":
		_aim(dt)
		if trigger:
			fire()
		if coax:
			_fire_coax()
	_rearm(dt)
	_run_engine()


## Houses, tree trunks and other vehicles it could drive into.
func _around(x: VehicleBrain) -> Array[AABB]:
	var out: Array[AABB] = []
	var reach := 14.0 + absf(x.speed)
	if director.obstacle_index:
		for e: Array in director.obstacle_index.near(x.pos, reach):
			if e[1] != "foliage" and (e[0] as AABB).end.y > x.pos.y + 0.5:
				out.append(e[0])
	for o in battle.motor_pool.vehicles:
		if o == x or o.destroyed or o.slung or o.pos.distance_squared_to(x.pos) > reach * reach * 2.0:
			continue
		var ext := (Basis(Vector3.UP, o.heading) * Vector3(float(o.stat("width")), 0, float(o.stat("length")))).abs()
		var turned := (Basis(Vector3.UP, o.heading) * Vector3(-float(o.stat("width")), 0, float(o.stat("length")))).abs()
		ext = Vector3(maxf(ext.x, turned.x), float(o.stat("height")), maxf(ext.z, turned.z))
		out.append(AABB(o.pos - Vector3(ext.x * 0.5, 0, ext.z * 0.5), ext))
	return out


## Stopped at the base: more ammunition.
func _rearm(dt: float) -> void:
	var g := RideSpots.gun_of(v)
	var full: bool = g.is_empty() or rounds() >= int(g["ammo"])
	if v.stat("health") > v.health or not full:
		if absf(v.speed) < 0.3 and Vector2(v.pos.x - MapLayout.FOB.x, v.pos.z - MapLayout.FOB.y).length() < BASE_REACH:
			_rearm_t += dt
			if _rearm_t > REARM_TIME:
				_rearm_t = 0.0
				ammo.erase(v.id)
				v.health = float(v.stat("health"))
				if VehicleBrain.KINDS[v.kind].has("missile"):
					battle.motor_pool.ground_fire._missiles_left.erase(v.id)
				director._say("%s REPAIRED AND REARMED" % v.display_name(), 2.5)
			return
	_rearm_t = 0.0


# --- the gun -------------------------------------------------------------------------------------------------
func _view() -> VehicleView:
	return battle.motor_pool.views.get(v.id) if v else null


func has_gun() -> bool:
	return post == "gunner" and not RideSpots.gun_of(v).is_empty() and not bool(VehicleBrain.KINDS[v.kind].get("missile_only", false))


func has_missiles() -> bool:
	return post == "gunner" and VehicleBrain.KINDS[v.kind].has("missile")


func has_coax() -> bool:
	return post == "gunner" and RideSpots.gun_of(v).has("coax")


func rounds() -> int:
	var gf := battle.motor_pool.ground_fire
	if gf and gf.shells.has(v.id):
		return int(gf.shells[v.id])
	return int(ammo.get(v.id, int(RideSpots.gun_of(v).get("ammo", 0))))


func _spend() -> bool:
	if rounds() <= 0:
		return false
	var gf := battle.motor_pool.ground_fire
	if gf and gf.shells.has(v.id):
		return gf.spend(v)
	ammo[v.id] = rounds() - 1
	return true


func missiles() -> int:
	return battle.motor_pool.ground_fire.missiles_left(v)


## Seconds until the next missile can go.
func missile_wait() -> float:
	var gf := battle.motor_pool.ground_fire
	return maxf(float(gf._ready_at.get(v.id, 0.0)) - gf._time, 0.0)


func reload_left() -> float:
	return maxf(_next_round, 0.0) if RideSpots.gun_of(v).has("shell") else 0.0


## Where the player looks, in the world.
func world_yaw() -> float:
	if not riding():
		return look_yaw
	return wrapf(look_yaw if post == "gunner" else v.heading + look_yaw, -PI, PI)


func line() -> Vector3:
	return Basis(Vector3.UP, world_yaw()) * Basis(Vector3.RIGHT, look_pitch) * Vector3.FORWARD


## Where his sight looks from.
func _sight_from() -> Vector3:
	var view := _view()
	if view == null or view.gun == null or not view.is_inside_tree():
		return v.pos + Vector3(0, float(v.stat("height")) + 0.3, 0)
	if sighted():
		return view.gun.global_position + v.stance * Vector3(0, 0.42, 0)
	# behind an open gun, turning with it
	var frame := v.stance * Basis(Vector3.UP, view.turret.rotation.y if view.turret else 0.0)
	return view.gun.global_position + frame * Vector3(0, 0.3, 0.75)


## The gun follows the middle of his view: laser range, the round's drop, the target's movement.
func _aim(dt: float) -> void:
	var from := _sight_from()
	var dir := line()
	_laser_t -= dt
	if _laser_t <= 0.0:
		_laser_t = LASER_EVERY
		battle.motor_pool.firing = v
		var hit := _laser.cast(from + dir * 2.0, dir, MAX_RANGE)
		battle.motor_pool.firing = null
		aim_point = hit[0]
		aim_vehicle = hit[2] as VehicleBrain
		range_m = from.distance_to(aim_point) if aim_point != Vector3.INF else 0.0
	var way := _lay_dir(String(v.stat("gun_round")), dir)
	var local := v.stance.inverse() * way
	var up := float(VehicleView.MAX_ELEVATION.get(v.kind, RideSpots.UP.get(v.kind, 0.6)))
	v.lay = Vector2(wrapf(v.heading + atan2(-local.x, -local.z), -PI, PI), clampf(asin(clampf(local.y, -1.0, 1.0)), RideSpots.DOWN, up))
	v.lay_rate = float(RideSpots.gun_of(v).get("slew", 0.6))
	director.marine.facing = v.lay.x


## The line a round of `id` has to leave along to land in the middle of the view.
func _lay_dir(id: String, dir: Vector3) -> Vector3:
	var at := muzzle()
	var to := aim_point if aim_point != Vector3.INF else _sight_from() + dir * FAR_POINT
	if at.distance_to(to) < 12.0:
		return dir
	var carrier := v.forward() * v.speed
	if aim_vehicle:
		carrier -= aim_vehicle.forward() * aim_vehicle.speed      # lead: as if the target stood still
	return Ballistics.aim_dir(at, to, id, carrier) if aim_point != Vector3.INF else (to - at).normalized()


func muzzle() -> Vector3:
	return battle.motor_pool.ground_fire._spot(v, "Muzzle")


## Which way the barrel points now.
func bore() -> Vector3:
	var view := _view()
	return -view.gun.global_basis.z.normalized() if view and view.gun and view.is_inside_tree() else line()


## The gun is on what he looks at.
func laid() -> bool:
	return bore().angle_to(_lay_dir(String(v.stat("gun_round")), line())) < 0.02


## Where a round would land now, for the ring on the screen.
func bore_point() -> Vector3:
	var id := String(v.stat("gun_round"))
	var d := range_m if range_m > 0.0 else FAR_POINT
	return muzzle() + bore() * d + Vector3.DOWN * (Ballistics.drop_at(d, Ballistics.velocity(id), Ballistics.drag(id)) if has_gun() else 0.0)


func fire() -> void:
	if not has_gun() or _next_round > 0.0:
		return
	var g := RideSpots.gun_of(v)
	if not _spend():
		director._say("OUT OF AMMUNITION: STOP AT THE BASE FOR MORE", 2.0)
		_next_round = 2.0
		return
	_next_round = float(g["gap"]) + (maxf(_next_round, -0.016) if not g.has("shell") else 0.0)
	var id := String(v.stat("gun_round"))
	var at := muzzle()
	var dir := bore()
	v.last_shot = Time.get_ticks_msec()
	if g.has("shell"):
		_shells.fire(at, dir, v.forward() * v.speed, id)
		var gf := battle.motor_pool.ground_fire
		for k in 5:
			gf._puff(at + dir * (0.6 + k * 0.9), dir * _rng.randf_range(2.0, 6.0) + gf._loose(1.5), 1.6, 1.7)
		_kick = 0.05
	else:
		dir = (dir + Vector3(_rng.randfn(0, 0.0012), _rng.randfn(0, 0.0012), _rng.randfn(0, 0.0012))).normalized()
		_tracer += 1
		_guns.fire(at, dir, v.forward() * v.speed, _tracer % 4 == 0 or float(g["gap"]) > 0.15, id)
		_kick = minf(_kick + 0.004, 0.012)
	if audio:
		var s: Array = g["sound"]
		audio.play_at("%s_%d" % [s[0], _tracer % 2], at, s[1], float(s[2]) * _rng.randf_range(0.97, 1.03))
	if g.has("shell") or _tracer % 10 == 0:
		_heard()


func _fire_coax() -> void:
	if not has_coax() or _next_coax > 0.0:
		return
	_next_coax = COAX_GAP
	_tracer += 1
	var id: String = RideSpots.gun_of(v)["coax"]
	var at := _sight_from() + bore() * 1.5 - v.stance.y * 0.4
	var dir := _lay_dir(id, line()) if laid() else bore()
	dir = (dir + Vector3(_rng.randfn(0, 0.0014), _rng.randfn(0, 0.0014), _rng.randfn(0, 0.0014))).normalized()
	_guns.fire(at, dir, v.forward() * v.speed, _tracer % 5 == 0, id)
	if audio:
		audio.play_at("m60_shot_%d" % (_tracer % 2), at, -4.0)
	if _tracer % 10 == 0:
		_heard()


## A missile at the vehicle under his sight.
func fire_missile() -> void:
	if not has_missiles():
		return
	var d: Dictionary = v.stat("missile")
	var reach: Vector2 = d["reach"]
	var prey := aim_vehicle
	var why := ""
	if missiles() <= 0:
		why = "NO MISSILES LEFT"
	elif missile_wait() > 0.0:
		why = "MISSILE LOADING: %d S" % ceili(missile_wait())
	elif absf(v.speed) > 1.0:
		why = "STOP TO FIRE A MISSILE"
	elif prey == null or prey.destroyed:
		why = "HOLD THE SIGHT ON A VEHICLE"
	elif prey.team == SoldierBrain.FRIENDLY and not prey.drill:
		why = "THAT IS ONE OF OURS"
	elif v.pos.distance_to(prey.pos) < reach.x:
		why = "TOO CLOSE FOR A MISSILE"
	elif v.pos.distance_to(prey.pos) > reach.y:
		why = "OUT OF REACH"
	if why != "":
		director._say(why, 1.5)
		return
	var gf := battle.motor_pool.ground_fire
	gf._missiles_left[v.id] = missiles() - 1
	gf.fire_missile(v, prey, MISSILE_HIT - (0.12 if absf(prey.speed) > 3.0 else 0.0))
	_mine(prey.pos, 4.0, 6.0)
	_heard()


func _round_step(a: Vector3, b: Vector3) -> bool:
	battle.motor_pool.firing = v
	var hit := battle.bullet_step(a, b, v.pos if v else director.marine.pos)
	battle.motor_pool.firing = null
	if hit:
		_mine(b, 5.0)
	return hit


## His rounds came down here: enemies who fall in the next moment count for him.
func _mine(at: Vector3, radius: float, seconds := 0.5) -> void:
	var m := director.marine
	if m == null:
		return
	for e: SoldierBrain in battle.soldiers:
		if e.team == SoldierBrain.ENEMY and e.alive() and e.pos.distance_squared_to(at) < radius * radius:
			m.shot_at[e] = seconds
			m.hit_flash = 0.2


## The enemy hears and sees it.
func _heard() -> void:
	battle.report_contact(SoldierBrain.ENEMY, director.marine)


# --- views ----------------------------------------------------------------------------------------------------
func toggle_view() -> void:
	outside = not outside
	zoomed = false


func _rider_faces() -> float:
	if v.perch.has(director.marine.vehicle_seat):
		return float(v.perch[director.marine.vehicle_seat][1])
	var cab := RideSpots.cab_seat(v)
	return float(cab[1]) if not cab.is_empty() else -PI * 0.5


## Out from under the canvas only over the tailboard, out of a cab only through his own window.
func _clear_shot() -> bool:
	if not RideSpots.under_cover(v):
		return true
	if RideSpots.cab_seat(v).is_empty():
		return absf(wrapf(look_yaw - PI, -PI, PI)) < 0.9
	return absf(wrapf(look_yaw - _rider_faces(), -PI, PI)) < 1.0


## His eye, in the vehicle's frame.
func eye() -> Vector3:
	if post == "driver":
		return RideSpots.driver_eye(v)
	var seat := director.marine.vehicle_seat
	if v.perch.has(seat):
		var turn := Basis(Vector3.UP, float(v.perch[seat][1]))
		return (v.perch[seat][0] as Vector3) + Vector3(0, SIT_DROP + 0.72, 0) + turn * Vector3(0, 0, -0.12)
	var cab := RideSpots.cab_seat(v)
	return cab[0] if not cab.is_empty() else Vector3(0.4, float(v.stat("height")) + 0.6, 0)


## MarineCamera hands over while he rides.
func view(cam: MarineCamera, dt: float) -> void:
	var d := cam.controls.take_look_delta() if cam.controls else Vector2.ZERO
	var fine := cam.fov / 70.0
	look_yaw -= d.x * SENS * fine
	var up := 0.8
	if post == "gunner":
		up = float(VehicleView.MAX_ELEVATION.get(v.kind, RideSpots.UP.get(v.kind, 0.6)))
	look_pitch = clampf(look_pitch - d.y * SENS * fine, -1.0 if post != "gunner" else -0.45, up)
	if post == "gunner":
		look_yaw = wrapf(look_yaw, -PI, PI)
	elif outside:
		look_yaw = wrapf(look_yaw, -PI, PI)
	elif post == "driver":
		var side := 2.4 if RideSpots.hatch(v) else 1.7
		look_yaw = clampf(wrapf(look_yaw, -PI, PI), -side, side)
	else:
		var at := _rider_faces()
		var side := 1.9 if v.perch.has(director.marine.vehicle_seat) else 1.5
		look_yaw = at + clampf(wrapf(look_yaw - at, -PI, PI), -side, side)
	_kick = move_toward(_kick, 0.0, dt * 0.12)
	var level := Basis(Vector3.UP, world_yaw()) * Basis(Vector3.RIGHT, look_pitch + _kick)
	cam.yaw = world_yaw()
	cam.pitch = look_pitch
	cam.rel_pitch = look_pitch
	var want := 62.0 if outside else 70.0
	if in_sight():
		want = ZOOM_FOV if zoomed else SIGHT_FOV
	elif post == "rider" and not outside:
		want = cam._zoom_fov
	elif zoomed:
		want = 22.0
	cam.fov = want
	cam._hide_body(not outside)
	cam._hide_neighbours(false)
	if outside:
		cam.near = 0.1
		_chase(cam, level, dt)
		return
	if post == "gunner":
		cam.near = 0.25 if sighted() else 0.05
		cam.global_transform = Transform3D(level, _sight_from())
		return
	cam.near = 0.05
	cam.global_position = v.pos + v.stance * eye()
	# head and body lean with the vehicle
	cam.global_basis = v.stance * Basis(Vector3.UP, look_yaw) * Basis(Vector3.RIGHT, look_pitch)


## Behind and above it, looking the way he aims.
func _chase(cam: MarineCamera, level: Basis, _dt: float) -> void:
	var focus := v.pos + Vector3(0, float(v.stat("height")) + 1.0, 0)
	var back := level * Vector3(0, 0, float(v.stat("length")) * 1.1 + 4.0)
	var k := 1.0
	if director.obstacle_index:
		var boxes := director.obstacle_index.near(focus + back * 0.5, back.length())
		while k > 0.3 and cam._inside(focus + back * k, boxes):
			k -= 0.1
	var pos := focus + back * k
	pos.y = maxf(pos.y, float(director.ground.call(pos)) + 1.2)
	cam.global_transform = Transform3D(level, pos)


# --- sound ------------------------------------------------------------------------------------------------------
func _start_engine() -> void:
	if audio == null or v.is_static():
		return
	var tracked := v.kind in VehicleBrain.TRACKED
	_engine = audio._3d("Aircraft", 10.0)
	_engine.stream = audio._looped("track_engine_loop" if tracked else "truck_engine_loop")
	add_child(_engine)
	_engine.play()
	if tracked:
		_tracks = audio._3d("Aircraft", 8.0)
		_tracks.stream = audio._looped("track_clatter_loop")
		_tracks.volume_db = -60.0
		add_child(_tracks)
		_tracks.play()


func _run_engine() -> void:
	if _engine == null:
		return
	var k := clampf(absf(v.speed) / float(v.stat("max_speed")), 0.0, 1.0)
	var work := absf(v.hand.y) if v.by_hand else minf(k * 2.0, 1.0)
	_engine.global_position = v.pos + Vector3.UP
	_engine.pitch_scale = lerpf(_engine.pitch_scale, 0.62 + 0.55 * k + 0.22 * work, 0.06)
	_engine.volume_db = -9.0 + 5.0 * work
	if _tracks:
		_tracks.global_position = v.pos
		_tracks.pitch_scale = 0.45 + 0.85 * k
		_tracks.volume_db = -40.0 if k < 0.02 else -16.0 + 10.0 * k


func _stop_engine() -> void:
	for p: AudioStreamPlayer3D in [_engine, _tracks]:
		if p:
			p.queue_free()
	_engine = null
	_tracks = null


func _to_go() -> String:
	if _planning(v):
		return "FINDING THE WAY"
	var at: Vector3 = _far.get(v.id, v._goal)
	return RadioMarkHud._dist(Vector2(at.x - v.pos.x, at.z - v.pos.z).length())


# --- for the screen ------------------------------------------------------------------------------------------------
func status_lines() -> Array:
	var out := []
	var kmh := int(round(absf(v.speed) * 3.6))
	out.append("%s: %d%%   %d KM/H%s" % [v.display_name(), int(ceil(v.health / float(v.stat("health")) * 100.0)), kmh, "" if v.speed > -0.3 else " BACK"])
	if v.held_up != "" and post == "driver":
		out.append("TOO DEEP" if v.held_up == "water" else "TOO STEEP")
	elif order != "":
		out.append(order + ", " + _to_go())
	if post == "gunner":
		var s := ""
		if has_gun():
			s = "%s: %d" % [RideSpots.gun_of(v)["name"], rounds()]
			if reload_left() > 0.0:
				s += "  LOADING %d S" % ceili(reload_left())
		if has_missiles():
			s += ("   " if s != "" else "") + "MISSILES: %d%s" % [missiles(), "  LOADING %d S" % ceili(missile_wait()) if missile_wait() > 0.0 and missiles() > 0 else ""]
		out.append(s)
	var n := squad_aboard()
	if n > 0:
		out.append("SQUAD ABOARD: %d" % n)
	return out
