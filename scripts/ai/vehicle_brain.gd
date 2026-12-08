class_name VehicleBrain
extends RefCounted
## One ground vehicle: a friendly gun truck or an enemy technical (a pickup with a machine gun in
## the bed). Plain data and logic, no scene nodes, so it ports to Unity as a plain C# class.
## The MotorPool decides who gets in and where it drives; a VehicleView draws it.
##
## Seats: DRIVER, GUNNER (standing in the hatch or the bed, on the mounted gun), then passengers.
## The gunner is a normal SoldierBrain in state IN_VEHICLE: it picks targets and fires through
## the battlefield like any soldier, and enemies can shoot back at it.

const DRIVER := 0
const GUNNER := 1

const KINDS := {
	# armour: fraction of bullet damage that gets through. health: hit points.
	# gun_view: how far the gunner spots targets; gun_falloff: hit chance drop-off with range.
	"gun_truck": {"seats": 5, "health": 400.0, "armour": 0.05, "max_speed": 15.0, "accel": 3.0,
		"length": 4.9, "width": 2.2, "height": 1.9, "gun_height": 1.55,
		"gun_view": 280.0, "gun_falloff": 420.0},
	"technical": {"seats": 4, "health": 160.0, "armour": 0.6, "max_speed": 17.0, "accel": 3.5,
		"length": 5.2, "width": 1.9, "height": 1.8, "gun_height": 1.1,
		# an old gun on a bouncing pickup bed: shorter reach and wilder than the trucks' turrets
		"gun_view": 150.0, "gun_falloff": 200.0},
}
const TURN_RADIUS := 7.0         # metres at low speed
const STOP_DISTANCE := 3.0
const ROUTE_REACH := 7.0         # a route point this close counts as passed

var id := 0
var team := SoldierBrain.FRIENDLY
var kind := "gun_truck"
var pos := Vector3.ZERO
var heading := 0.0               # yaw in radians, 0 looks down -Z
var speed := 0.0                 # m/s, forward positive
var health := 400.0
var destroyed := false
var seats: Array = []            # SoldierBrain or null per seat
var home := Vector3.ZERO
var speed_cap := INF             # set by whoever leads a convoy, to keep this one behind

var _goal := Vector3.ZERO
var _has_goal := false
var _route: Array[Vector3] = []  # points still to drive through before _goal (RoadRouter)
var _waypoint := Vector3.ZERO
var _has_waypoint := false
var _replan := 0.0
var _stuck_time := 0.0
var _stuck_dist := INF
var _still_from := Vector3.ZERO
var _still_time := 0.0
var _reverse := 0.0


func _init(p_id: int, p_team: int, p_kind: String, at: Vector3, p_heading: float) -> void:
	id = p_id
	team = p_team
	kind = p_kind
	pos = at
	home = at
	heading = p_heading
	health = float(stat("health"))
	seats.resize(int(stat("seats")))


func stat(key: String) -> Variant:
	return KINDS[kind][key]


func forward() -> Vector3:
	return Vector3(-sin(heading), 0, -cos(heading))


func right() -> Vector3:
	return Vector3(cos(heading), 0, -sin(heading))


func occupant(seat: int) -> SoldierBrain:
	return seats[seat]


func occupants() -> Array:
	return seats.filter(func(s): return s != null)


func driver() -> SoldierBrain:
	return seats[DRIVER]


func gunner() -> SoldierBrain:
	return seats[GUNNER]


func free_seats() -> int:
	return seats.count(null)


## Where a soldier stands to get into `seat`: beside the doors, or at the back for the gunner.
func door_point(seat: int) -> Vector3:
	var half_w := float(stat("width")) * 0.5 + 0.8
	var p: Vector3
	match seat:
		DRIVER:
			p = pos + right() * half_w + forward() * 0.4
		GUNNER:
			p = pos - forward() * (float(stat("length")) * 0.5 + 0.8)
		_:
			var side := -1.0 if seat % 2 == 0 else 1.0
			p = pos + right() * side * half_w - forward() * 0.6
	return p


## Where the occupant of `seat` is: the gunner up on the gun, the others inside.
func seat_point(seat: int) -> Vector3:
	if seat == GUNNER:
		return pos + Vector3(0, float(stat("gun_height")), 0) - forward() * (0.3 if kind == "gun_truck" else 1.4)
	return pos + Vector3(0, 0.6, 0)


func drive_to(p: Vector3) -> void:
	_route.clear()
	_goal = p
	_has_goal = true
	_replan = 0.0
	_stuck_time = 0.0
	_stuck_dist = INF
	_still_time = 0.0
	_still_from = pos


## Drive through `points` in order (gates, road bends) and stop at the last one.
func drive_route(points: Array) -> void:
	if points.is_empty():
		return
	drive_to(points[points.size() - 1])
	for k in points.size() - 1:
		_route.append(points[k])


func stop() -> void:
	_has_goal = false
	_route.clear()


func arrived() -> bool:
	return not _has_goal and absf(speed) < 0.5


func can_drive() -> bool:
	return not destroyed and driver() != null and driver().state == SoldierBrain.State.IN_VEHICLE


## Bullets and blasts. Returns true if this hit destroyed the vehicle.
func take_damage(amount: float, is_blast: bool) -> bool:
	if destroyed:
		return false
	health -= amount if is_blast else amount * float(stat("armour"))
	if health <= 0.0:
		health = 0.0
		destroyed = true
		speed = 0.0
		_has_goal = false
		return true
	return false


## Drive one step. `obstacles` are boxes to steer round; `ground` gives the height at x, z.
func update(dt: float, obstacles: Array[AABB], ground: Callable) -> void:
	if destroyed or not can_drive():
		speed = move_toward(speed, 0.0, 8.0 * dt)
		_move(dt, obstacles, ground)
		return
	var want_speed := 0.0
	var steer := 0.0
	if _has_goal:
		# the next route point, passed once close, or once beside it and heading on past it
		while not _route.is_empty():
			var next: Vector3 = _goal if _route.size() == 1 else _route[1]
			var d0 := _flat_dist(_route[0])
			var past := Vector2(pos.x - _route[0].x, pos.z - _route[0].z).dot(Vector2(next.x - _route[0].x, next.z - _route[0].z)) > 0.0
			if d0 < ROUTE_REACH or (d0 < 20.0 and past):
				_route.pop_front()
				_has_waypoint = false
				_replan = 0.0
				_stuck_dist = INF
			else:
				break
		var target := _goal if _route.is_empty() else _route[0]
		var to := Vector3(target.x - pos.x, 0, target.z - pos.z)
		var dist := to.length()
		if _route.is_empty() and dist < STOP_DISTANCE:
			_has_goal = false
		else:
			_replan -= dt
			if _replan <= 0.0:
				_replan = 0.6
				_plan_detour(obstacles, target)
			var aim := _waypoint if _has_waypoint else target
			var ta := Vector3(aim.x - pos.x, 0, aim.z - pos.z)
			if _has_waypoint and ta.length() < 3.0:
				_has_waypoint = false
				_replan = 0.0
			var want_heading := atan2(-ta.x, -ta.z)
			steer = clampf(wrapf(want_heading - heading, -PI, PI), -1.0, 1.0)
			# slow for sharp turns, for the bend at the next route point and for the stop
			want_speed = float(stat("max_speed")) * (1.0 - 0.7 * absf(steer))
			if _route.is_empty():
				want_speed = minf(want_speed, sqrt(2.0 * 2.5 * maxf(dist - STOP_DISTANCE * 0.5, 0.0)) + 1.0)
			else:
				var after: Vector3 = _goal if _route.size() == 1 else _route[1]
				var leg_in := Vector2(target.x - pos.x, target.z - pos.z).normalized()
				var leg_out := Vector2(after.x - target.x, after.z - target.z).normalized()
				var bend := absf(leg_in.angle_to(leg_out))
				var corner := lerpf(float(stat("max_speed")), 4.0, clampf(bend / (PI * 0.5), 0.0, 1.0))
				want_speed = minf(want_speed, sqrt(2.0 * 2.5 * maxf(dist - ROUTE_REACH, 0.0)) + corner)
			# stuck against something: back up for a moment. Stuck is not moving for 3 s, or
			# moving without getting closer for 12 s; a U-turn is neither.
			_stuck_time += dt
			_still_time += dt
			if dist < _stuck_dist - 1.0:
				_stuck_dist = dist
				_stuck_time = 0.0
			if _flat_dist(_still_from) > 2.0:
				_still_from = pos
				_still_time = 0.0
			if _stuck_time > 12.0 or _still_time > 3.0:
				_reverse = 1.5
				_stuck_time = 0.0
				_still_time = 0.0
				_stuck_dist = INF
	want_speed = minf(want_speed, speed_cap)
	if _reverse > 0.0:
		_reverse -= dt
		want_speed = -3.0
		steer = -steer
	speed = move_toward(speed, want_speed, float(stat("accel")) * 2.0 * dt if absf(want_speed) < absf(speed) else float(stat("accel")) * dt)
	var turn_rate := absf(speed) / TURN_RADIUS
	heading = wrapf(heading + steer * turn_rate * dt * signf(speed if speed != 0.0 else 1.0), -PI, PI)
	_move(dt, obstacles, ground)


func _move(dt: float, obstacles: Array[AABB], ground: Callable) -> void:
	var p := pos + forward() * speed * dt
	var pushed := CombatMath.push_out(p, obstacles, float(stat("width")) * 0.5 + 0.3)
	if pushed.distance_to(p) > 0.01:
		speed *= 0.5                    # scraped along something
	pos = pushed
	pos.y = ground.call(pos.x, pos.z)


func _flat_dist(p: Vector3) -> float:
	return Vector2(p.x - pos.x, p.z - pos.z).length()


func _plan_detour(obstacles: Array[AABB], target: Vector3) -> void:
	_has_waypoint = false
	var a := Vector3(pos.x, pos.y + 0.8, pos.z)
	var b := Vector3(target.x, target.y + 0.8, target.z)
	var pad := float(stat("width")) * 0.5 + 0.6
	var blocking: AABB
	var found := false
	var best_t := INF
	for box in obstacles:
		var g := box.grow(pad)
		if g.has_point(b):
			continue
		if CombatMath.segment_hits_box(a, b, g):
			var t := a.distance_to(g.get_center())
			if t < best_t:
				best_t = t
				blocking = g
				found = true
	if not found:
		return
	var best := INF
	var c := blocking.get_center()
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var corner := Vector3(c.x + sx * (blocking.size.x * 0.5 + 2.0), pos.y, c.z + sz * (blocking.size.z * 0.5 + 2.0))
			if Vector2(corner.x - pos.x, corner.z - pos.z).length() < 2.5:
				continue
			var cost := pos.distance_to(corner) + corner.distance_to(target)
			if cost < best:
				best = cost
				_waypoint = corner
				_has_waypoint = true
