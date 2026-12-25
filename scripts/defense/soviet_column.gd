class_name SovietColumn
extends RefCounted
## One Soviet column of the Defense mode. It drives down its road in march order, faster while nobody is near,
## spreads out in front of a position that is held, fights for it with its sections on foot, and once it has fallen
## forms up again and drives on, as far as its wave may go (DefensePlan.WAVES "steps") or into Fulda. When its time is
## up what is left of it turns back.
##
## While it marches the column moves its vehicles along the road itself (VehicleBrain.marching); in the fight they
## drive themselves (VehicleBrain) and their crews shoot like all soldiers of the Battlefield.

const GAP := 32.0                    # m between two vehicles
const SPEED := 12.0                  # m/s on the road
const HURRY := 3.0                   # times that while the player is FAR away
const FAR := 4000.0
const SPREAD_AT := 470.0             # m of road before the position they leave it
const LINE := 250.0                  # m from the middle of the position they halt and shoot
const LINE_GAP := 42.0
const PRESS_EVERY := 35.0            # s: with nothing decided they go PRESS_STEP closer
const PRESS_STEP := 55.0
const CLOSEST := 70.0
const OUT_AT := 60.0                 # m from its place in the line a section gets out
const TAKEN := 6.0                   # s without a defender until the place is theirs
const FORM_UP := 26.0                # s to get back in and onto the road
const FULDA := 700.0                 # m before the end of the road: the first houses of the town
const HOME_AFTER := 100.0            # s after turning back they are gone

var plan_steps := 1                  # positions it may still take; Fulda counts as one
var road := ""
var name := ""
var state := "march"                 # march, fight, form, hold, back, gone
var head := 0.0                      # m down the road of the first vehicle
var vehicles: Array[VehicleBrain] = []
var men: Array[SoldierBrain] = []    # everybody who came with it, aboard or on foot
var post: DefensePost                # what it goes for; null: Fulda
var reached_fulda := false
var started_with := 0
var state_t := 0.0

var battle: Battlefield
var pool: MotorPool
var _posts: Array = []               # all of this road's, from the border inwards
var _line := LINE
var _press_t := 0.0
var _clear_t := 0.0
var _places := {}                    # vehicle id -> its place in the line
var _dismounted := {}                # vehicle id -> true

signal said(text: String)
signal taken(post: DefensePost)


func _init(b: Battlefield, p_road: String, posts: Array, steps: int, from: float) -> void:
	battle = b
	pool = b.motor_pool
	road = p_road
	name = DefensePlan.ROAD_NAMES[road]
	plan_steps = steps
	_posts = posts
	head = from
	post = _next_post()


## The vehicles, first one first; `spare`: old wrecks to use again.
func form(kinds: Array, spare: Callable) -> void:
	for i in kinds.size():
		var p := _at(head - i * GAP)
		var v: VehicleBrain = spare.call(kinds[i])
		v.pos = p
		v.heading = _yaw_at(head - i * GAP)
		v.marching = true
		var roles: Array = ["rifleman", "machine_gunner"] if v.armed() else ["rifleman", "rifleman"]
		pool.man(v, roles + VehicleBrain.KINDS[v.kind].get("section", []), v.display_name())
		vehicles.append(v)
		men.append_array(v.occupants())
	started_with = vehicles.size()


func _next_post() -> DefensePost:
	for p: DefensePost in _posts:
		if not p.lost and p.along > head - 300.0:
			return p
	return null


func _at(s: float) -> Vector3:
	var p := DefensePlan.at(road, s)
	return Vector3(p.x, CombatMath.ground_y(p.x, p.y), p.y)


func _yaw_at(s: float) -> float:
	var d := DefensePlan.at(road, s + 6.0) - DefensePlan.at(road, s - 6.0)
	return atan2(-d.x, -d.y)


# --- how it stands ------------------------------------------------------------------------------------------
func living() -> Array:
	return vehicles.filter(func(v: VehicleBrain) -> bool: return not v.destroyed and DefensePost.crewed(v))


func infantry() -> int:
	return men.filter(func(s: SoldierBrain) -> bool: return _on_foot(s) and not s.fled).size()


static func _on_foot(s: SoldierBrain) -> bool:
	return s.fighting() and s.on_ground()


## Nothing left that could take a position.
func beaten() -> bool:
	return state != "gone" and living().is_empty() and infantry() < 4


func over() -> bool:
	return state == "gone" or state == "hold"


func in_contact() -> bool:
	return state == "fight"


## Where it is, for the map: the first vehicle that still drives.
func position() -> Vector3:
	var l := living()
	if not l.is_empty():
		return (l[0] as VehicleBrain).pos
	return _at(head)


func _go(s: String) -> void:
	state = s
	state_t = 0.0


# --- every step -------------------------------------------------------------------------------------------------
## `eyes`: where the player and his aircraft are.
func step(dt: float, eyes: Vector3) -> void:
	state_t += dt
	match state:
		"march":
			_march(dt, eyes)
		"fight":
			_fight(dt)
		"form":
			_form_up()
		"back":
			_back(dt, eyes)


func _march(dt: float, eyes: Vector3) -> void:
	var list := living()
	if list.is_empty():
		return
	var speed := SPEED
	var goal := post.along if post else DefensePlan.length(road)
	if goal - head > 1300.0 and _flat(eyes, _at(head)) > FAR:
		speed *= HURRY
	head += speed * dt
	_line_up(list, speed, dt)
	if post == null:
		if head > DefensePlan.length(road) - FULDA:
			reached_fulda = true
			_go("hold")
			_halt(list)
		return
	if post.lost:
		post = _next_post()
		return
	if not post.empty():
		if head > post.along - SPREAD_AT:
			_spread(list)
	elif head > post.along - 40.0:
		_take(true)


func _line_up(list: Array, speed: float, dt: float) -> void:
	for i in list.size():
		var v: VehicleBrain = list[i]
		var s := head - i * GAP
		var to := _at(s)
		# back from the fields it catches up with its place in the column
		var off := _flat(v.pos, to)
		if off > 14.0 and off < 900.0:
			var step := Vector3(to.x - v.pos.x, 0, to.z - v.pos.z).limit_length(speed * 1.6 * dt)
			v.pos += step
			v.pos.y = CombatMath.ground_y(v.pos.x, v.pos.z)
			v.heading = lerp_angle(v.heading, atan2(-step.x, -step.z), 0.08)
		else:
			v.pos = to
			v.heading = lerp_angle(v.heading, _yaw_at(s), 0.2)
		v.speed = speed


func _halt(list: Array) -> void:
	for v: VehicleBrain in list:
		v.marching = false
		v.stop()
		v.speed = 0.0


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


# --- the fight ------------------------------------------------------------------------------------------------------
func _spread(list: Array) -> void:
	_go("fight")
	_line = LINE
	_press_t = PRESS_EVERY
	_clear_t = 0.0
	_places.clear()
	_dismounted.clear()
	said.emit("SOVIET COLUMN ATTACKS %s" % post.name)
	_halt(list)
	_send_to_line(list)


## Tanks in the middle, a radar gun behind.
func _send_to_line(list: Array) -> void:
	var order := list.duplicate()
	order.sort_custom(func(a: VehicleBrain, b: VehicleBrain) -> bool:
		return VehicleBrain.KINDS[a.kind].has("cannon") and not VehicleBrain.KINDS[b.kind].has("cannon"))
	for i in order.size():
		var v: VehicleBrain = order[i]
		var side := (i + 1) / 2 * (1 if i % 2 == 1 else -1)
		var back := 170.0 if v.has_radar() else (15.0 if VehicleBrain.KINDS[v.kind].has("section") else 0.0)
		var to := post.center + post.toward * (_line + back) + post.across * side * LINE_GAP
		to.y = CombatMath.ground_y(to.x, to.z)
		_places[v.id] = to
		v.speed_cap = 9.0
		v.drive_to(to)


func _fight(dt: float) -> void:
	var list := living()
	if post.lost:
		_go("form")
		return
	for v: VehicleBrain in list:
		if not _dismounted.has(v.id) and _places.has(v.id) and (_flat(v.pos, _places[v.id]) < OUT_AT or v.arrived() or state_t > 50.0):
			_dismounted[v.id] = true
			_section_out(v)
	_press_t -= dt
	if _press_t <= 0.0:
		_press_t = PRESS_EVERY
		_line = maxf(_line - PRESS_STEP, CLOSEST)
		_send_to_line(list)
		for s in men:
			if _on_foot(s) and s.state == SoldierBrain.State.GUARD and not s.walking() and _flat(s.pos, post.center) > 40.0:
				s.move_to(_near_middle(s))
	if post.empty():
		_clear_t += dt
		if _clear_t > TAKEN and (not list.is_empty() or infantry() > 0):
			_take(false)
	else:
		_clear_t = 0.0


func _near_middle(s: SoldierBrain) -> Vector3:
	var a := s.id * 2.399
	var p := post.center + Vector3(cos(a), 0, sin(a)) * (6.0 + s.id % 7 * 4.0)
	p.y = CombatMath.ground_y(p.x, p.z)
	return p


func _section_out(v: VehicleBrain) -> void:
	if not VehicleBrain.KINDS[v.kind].has("section"):
		return
	for seat in range(2, v.seats.size()):
		var s: SoldierBrain = v.seats[seat]
		if s == null or s.state != SoldierBrain.State.IN_VEHICLE:
			continue
		v.seats[seat] = null
		s.leave_vehicle(pool._ground_at(v.door_point(seat)))
		s.guard_facing = atan2(post.toward.x, post.toward.z)
		s.move_to(_near_middle(s))


func _take(quiet: bool) -> void:
	var it := post
	it.fall()
	said.emit("%s HAS FALLEN" % it.name if not quiet else "%s TAKEN WITHOUT A FIGHT" % it.name)
	taken.emit(it)
	plan_steps -= 1
	if quiet:
		_move_on()
	else:
		_go("form")


func _move_on() -> void:
	if plan_steps <= 0:
		_go("hold")
		_halt(living())
		return
	post = _next_post()
	_go("march")
	for v: VehicleBrain in living():
		v.stop()
		v.speed_cap = INF
		v.marching = true
	if post == null:
		said.emit("%s: THE WAY TO FULDA IS OPEN" % name)


# --- on again ----------------------------------------------------------------------------------------------------------
## The sections run back to their vehicles; who is not in when the column leaves stays behind.
func _form_up() -> void:
	if state_t < 0.1:
		for v: VehicleBrain in living():
			v.stop()
			for seat in range(2, v.seats.size()):
				if v.seats[seat] != null or not VehicleBrain.KINDS[v.kind].has("section"):
					continue
				var best: SoldierBrain = null
				for s in men:
					if _on_foot(s) and s.state != SoldierBrain.State.MOUNT and (best == null or _flat(s.pos, v.pos) < _flat(best.pos, v.pos)):
						best = s
				if best and _flat(best.pos, v.pos) < 150.0:
					battle.release_cover(best)
					v.seats[seat] = best
					best.start_mount(v, seat)
	if state_t < FORM_UP:
		return
	for v: VehicleBrain in living():
		for seat in v.seats.size():
			var s: SoldierBrain = v.seats[seat]
			if s and s.state == SoldierBrain.State.MOUNT:
				v.seats[seat] = null
				s.vehicle = null
				s.vehicle_seat = -1
				s.state = SoldierBrain.State.GUARD
				s.guard_post = s.pos
	head = maxf(head, post.along - 60.0)
	_move_on()


## Its time is up, or it has what it came for: home.
func turn_back() -> void:
	if state in ["back", "gone"]:
		return
	_go("back")
	for v: VehicleBrain in living():
		v.stop()
		v.marching = true
	for s in men:
		if _on_foot(s):
			s.fled = true
			battle.release_cover(s)
			s._set_state(SoldierBrain.State.FLEE)
			s._go(_at(head - 700.0), SoldierBrain.SPRINT)


func _back(dt: float, eyes: Vector3) -> void:
	var list := living()
	head = maxf(head - SPEED * dt, 0.0)
	for i in list.size():
		var v: VehicleBrain = list[i]
		var to := _at(head - i * GAP)
		var step := Vector3(to.x - v.pos.x, 0, to.z - v.pos.z).limit_length(SPEED * 1.3 * dt)
		v.pos += step
		v.pos.y = CombatMath.ground_y(v.pos.x, v.pos.z)
		if step.length() > 0.02:
			v.heading = lerp_angle(v.heading, atan2(-step.x, -step.z), 0.06)
		v.speed = SPEED
	if state_t > HOME_AFTER or (state_t > 8.0 and _flat(eyes, position()) > 2500.0):
		leave()


## Everything of it that is still whole goes out of the battle; the wrecks and the dead stay.
func leave() -> void:
	for v: VehicleBrain in vehicles:
		if not v.destroyed:
			pool.put_away(v)
	for s in men:
		if not s.is_dead() and s.state != SoldierBrain.State.IN_VEHICLE and battle.soldiers[s.id] == s:
			battle.dismiss(s)
	men.clear()
	_go("gone")
