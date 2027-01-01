class_name SovietColumn
extends RefCounted
## One Soviet column of the Defense mode. It drives down its road in march order, faster while nobody is near,
## spreads out in front of a position or a town that is held, lets its sections out and goes on at walking pace with
## them beside the armour (FootEscort), and once the place has fallen forms up again and drives on, as far as its wave
## may go (DefensePlan.WAVES "steps", towns do not count) or into Fulda. When its time is
## up what is left of it turns back.
##
## While it marches the column moves its vehicles along the road itself (VehicleBrain.marching); in the fight they
## drive themselves (VehicleBrain) and their crews shoot like all soldiers of the Battlefield.

const GAP := 32.0                    # m between two vehicles
const SPEED := 12.0                  # m/s on the road
const HURRY := 3.0                   # times that while the player is FAR away
const FAR := 4000.0
const SPREAD_AT := 470.0             # m of road before the position they leave it
const OUT_LINE := 350.0              # m from the middle of the position the sections get out
const OUT_WAIT := 24.0               # s at most until the last one is out
const LINE := 250.0                  # m from it they halt and shoot
const STORM := 150.0                 # m: from here the men on foot go ahead into it
const STREET_GAP := 17.0             # m between two vehicles that fight their way up a street
const ESCORT := 4                    # men beside one vehicle before the next one gets some
const LINE_GAP := 42.0
const PRESS_EVERY := 30.0            # s: with nothing decided they go PRESS_STEP closer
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
var _out := false                    # the sections are on foot and the line goes on
var _beside := {}                    # soldier id -> [the vehicle he walks beside, which man of it he is]
var _beside_t := 0.0
var _on_road := {}                   # vehicle id -> m down the road, for a fight up a street
var held_up := 0.0                   # s it still waits at its start: border towns fought before it came through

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
	return state != "gone" and infantry() < 4 and not living().any(func(v: VehicleBrain) -> bool: return not VehicleBrain.KINDS[v.kind].has("sam"))


func over() -> bool:
	return state == "gone" or state == "hold"


func in_contact() -> bool:
	return state == "fight"


## Our last position on its road has fallen and it may go on: only the town's own men are left before Fulda, and
## the clock does not save the town from it.
func at_the_gates() -> bool:
	if plan_steps <= 0 or beaten() or state not in ["march", "fight", "form"]:
		return false
	return not _posts.any(func(p: DefensePost) -> bool: return not p.town and not p.lost and p.along > head - 300.0)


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
	if held_up > 0.0:
		held_up -= dt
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
			_hold(list)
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
	_line = OUT_LINE
	_out = false
	_clear_t = 0.0
	_places.clear()
	_dismounted.clear()
	_beside.clear()
	post.build_up()
	said.emit("SOVIET COLUMN ATTACKS %s" % post.name)
	for i in list.size():
		_on_road[list[i].id] = head - i * GAP
	_halt(list)
	_send_to_line(list, 9.0)


## Tanks in the middle, a radar gun behind.
func _send_to_line(list: Array, speed: float) -> void:
	# a position lies beside the road: the last stretch goes over its own fields
	if post.street and (post.town or _line >= LINE):
		_send_up_street(list, speed)
		return
	var order := list.duplicate()
	order.sort_custom(func(a: VehicleBrain, b: VehicleBrain) -> bool:
		return VehicleBrain.KINDS[a.kind].has("cannon") and not VehicleBrain.KINDS[b.kind].has("cannon"))
	for i in order.size():
		var v: VehicleBrain = order[i]
		var side := (i + 1) / 2 * (1 if i % 2 == 1 else -1)
		var back := 300.0 if v.kind == "sa8" else 170.0 if v.has_radar() else (15.0 if VehicleBrain.KINDS[v.kind].has("section") else 0.0)
		var to := post.center + post.toward * (_line + back) + post.across * side * LINE_GAP
		to = CombatMath.clear_spot(pool._ground_at(to), battle.all_obstacles, 4.0)     # not in a house
		to.y = CombatMath.ground_y(to.x, to.z)
		_places[v.id] = to
		v.speed_cap = speed
		v.drive_to(to)


## Between houses they stay on the road, one behind the other, left and right of its middle in turn.
func _send_up_street(list: Array, speed: float) -> void:
	var s := post.along - _line
	for v: VehicleBrain in list:
		if v.has_radar():
			s -= 60.0
		var from: float = _on_road.get(v.id, s)
		var to := maxf(from, s)
		var pts: Array = []
		for q in DefensePlan.stretch(road, from, to):
			pts.append(Vector3(q.x, CombatMath.ground_y(q.x, q.y), q.y))
		var yaw := _yaw_at(to)
		var last := _at(to) + Vector3(cos(yaw), 0, -sin(yaw)) * (2.4 if v.id % 2 == 0 else -2.4)
		last.y = CombatMath.ground_y(last.x, last.z)
		pts[-1] = last
		_on_road[v.id] = to
		_places[v.id] = last
		v.speed_cap = speed
		v.drive_route(pts.slice(1))
		s = to - STREET_GAP


func _fight(dt: float) -> void:
	var list := living()
	if post.lost:
		_go("form")
		return
	if not _out:
		var all_out := true
		for v: VehicleBrain in list:
			if not _dismounted.has(v.id) and _places.has(v.id):
				if _flat(v.pos, _places[v.id]) < OUT_AT or v.arrived() or state_t > OUT_WAIT:
					_dismounted[v.id] = true
					_section_out(v)
				else:
					all_out = false
		if all_out:
			_out = true
			_line = LINE
			_press_t = PRESS_EVERY + (OUT_LINE - LINE) / FootEscort.WALKING
			_send_to_line(list, FootEscort.WALKING)
	else:
		_press_t -= dt
		if _press_t <= 0.0:
			_press_t = PRESS_EVERY
			_line = maxf(_line - PRESS_STEP, CLOSEST)
			_send_to_line(list, FootEscort.WALKING)
			if _line < STORM or list.is_empty():
				_storm()
	_beside_t -= dt
	if _beside_t <= 0.0:
		_beside_t = 0.5
		_walk_beside(list)
	if post.empty():
		_clear_t += dt
		if _clear_t > TAKEN and (not list.is_empty() or infantry() > 0):
			_take(false)
	else:
		_clear_t = 0.0


## Whoever has nobody to shoot at runs into the position.
func _storm() -> void:
	for s in men:
		_beside.erase(s.id)
		if _on_foot(s) and s.state == SoldierBrain.State.GUARD and not s.walking() and _flat(s.pos, post.center) > 40.0:
			s.move_to(_near_middle(s))


## The men on foot keep up with the armour, a few beside each vehicle, tanks too.
func _walk_beside(list: Array) -> void:
	if list.is_empty() or (_out and _line < STORM):
		return
	var has := {}                      # vehicle id -> the places taken beside it
	var free: Array[SoldierBrain] = []
	for s in men:
		if not _on_foot(s) or s.fled:
			continue
		var b: Array = _beside.get(s.id, [])
		if b.is_empty() or b[0] not in list:
			free.append(s)
			continue
		if not has.has(b[0].id):
			has[b[0].id] = {}
		has[b[0].id][b[1]] = true
	for s in free:
		var best: VehicleBrain = null
		var least := INF
		for v: VehicleBrain in list:
			if v.has_radar():
				continue                 # stays behind
			var n: int = has.get(v.id, {}).size()
			var cost := _flat(v.pos, s.pos) + (400.0 if n >= ESCORT else 0.0) + n * 12.0
			if not VehicleBrain.KINDS[v.kind].has("section") and n < ESCORT - 1:
				cost -= 200.0            # a tank brings nobody of its own
			if cost < least:
				least = cost
				best = v
		if best == null:
			return
		var k := 0
		if not has.has(best.id):
			has[best.id] = {}
		while has[best.id].has(k):
			k += 1
		has[best.id][k] = true
		_beside[s.id] = [best, k]
	for s in men:
		if _beside.has(s.id) and _on_foot(s) and not s.fled:
			FootEscort.follow(s, _beside[s.id][0], _beside[s.id][1], post.toward)
	# and the armour does not leave them behind
	if not _out:
		return
	for v: VehicleBrain in list:
		var late := 0
		for s in men:
			if _beside.has(s.id) and _beside[s.id][0] == v and _on_foot(s) and s.state == SoldierBrain.State.GUARD and s.target == null and _flat(s.pos, v.pos) > 13.0:
				late += 1
		v.speed_cap = FootEscort.WALKING if late < 2 else FootEscort.WALKING * 0.35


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


func _take(quiet: bool) -> void:
	var it := post
	it.fall()
	said.emit("%s HAS FALLEN" % it.name if not quiet else "%s TAKEN WITHOUT A FIGHT" % it.name)
	taken.emit(it)
	if not it.town:
		plan_steps -= 1
	if quiet:
		_move_on()
	else:
		_go("form")


func _move_on() -> void:
	if plan_steps <= 0:
		_hold(living())
		return
	post = _next_post()
	_go("march")
	for v: VehicleBrain in living():
		v.stop()
		v.speed_cap = INF
		v.marching = true
	if post == null:
		said.emit("%s: THE WAY TO FULDA IS OPEN" % name)


## As far as it goes: the vehicles stand, their sections get out and keep watch round them.
func _hold(list: Array) -> void:
	_go("hold")
	_halt(list)
	for v: VehicleBrain in list:
		if not VehicleBrain.KINDS[v.kind].has("section"):
			continue
		for seat in range(2, v.seats.size()):
			var s: SoldierBrain = v.seats[seat]
			if s == null or s.state != SoldierBrain.State.IN_VEHICLE:
				continue
			v.seats[seat] = null
			s.leave_vehicle(pool._ground_at(v.door_point(seat)))
			var a := v.heading + (seat - 2) * TAU / (v.seats.size() - 2) + 0.4
			var out := Vector3(-sin(a), 0, -cos(a))
			var to := v.pos + out * (9.0 + seat % 3 * 3.0)
			to.y = CombatMath.ground_y(to.x, to.z)
			s.move_to(to, false)
			s.guard_facing = a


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
