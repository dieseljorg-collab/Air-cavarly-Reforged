class_name SoldierBrain
extends RefCounted
## The decision making for one infantry soldier, friendly or enemy. Plain data and logic, no
## scene nodes, so it ports to Unity as a plain C# class. A Soldier node only draws it.
##
## Friendly squad:  RIDING -> DISMOUNT -> REGROUP -> ADVANCE -> TAKE_COVER <-> ENGAGE
##                  and back aboard with BOARD.
## Enemies:         GUARD -> TAKE_COVER <-> ENGAGE (and back to GUARD when it is quiet).
##
## The brain talks to the battlefield through `world`, which must provide:
##   obstacles: Array[AABB], enemies_of(team), report_contact(team, brain), contacts(team),
##   find_cover(brain, threat, max_travel, want_closer), release_cover(brain), fire(brain, target),
##   order(team), formation_anchor(brain), movers(team), team_size(team), door_point(brain).

enum State { RIDING, DISMOUNT, REGROUP, ADVANCE, TAKE_COVER, ENGAGE, BOARD, GUARD, DEAD, WOUNDED }
const STATE_NAMES := ["riding", "dismount", "regroup", "advance", "take cover", "engage", "board", "guard", "dead", "wounded"]

const FRIENDLY := 0
const ENEMY := 1

const SPRINT := 4.6
const WALK := 2.3
const VIEW_RANGE := 115.0
const CONTACT_MEMORY := 20.0     # seconds a reported enemy position stays useful
const MAG_SIZE := 30
const WOUND_CHANCE := 0.5        # a "killing" hit leaves the soldier wounded instead, this often
const BLEED_OUT := 180.0         # seconds a wounded soldier lasts without evacuation

var id := 0
var team := FRIENDLY
var callsign := ""
var is_leader := false
var slot := 0                    # place in the formation, 0 = leader
var skill := 1.0                 # accuracy multiplier

var pos := Vector3.ZERO
var facing := 0.0                # yaw in radians, Godot convention: 0 looks down -Z
var health := 100.0
var state := State.GUARD
var crouched := false
var moving := false
var firing := false              # true for a moment after each shot (muzzle flash)
var suppression := 0.0           # 0..1, from rounds landing close
var mag := MAG_SIZE

var target: SoldierBrain = null
var wounded := false             # stays true while riding, until treated back at the pad
var bleed := 0.0                 # seconds left before a wounded soldier dies
var carried_by: SoldierBrain = null
var carrying: SoldierBrain = null    # a wounded buddy this soldier is bringing to the helicopter
var cover_spot := Vector3.ZERO
var has_cover := false
var guard_post := Vector3.ZERO
var guard_facing := 0.0

# dismounting: the path out of the helicopter, refreshed by the battlefield (world space)
var exit_path: Array[Vector3] = []
var exit_delay := 0.0
# fast-roping: the exit path is in the helicopter's frame (it drifts in the hover), then the
# soldier slides down the rope hanging from rope_anchor to the ground
var exit_local := false
var exit_frame := Transform3D.IDENTITY     # helicopter transform, refreshed every frame
var rope_anchor := Vector3.ZERO            # helicopter frame
var fast_rope := false
var on_rope := false
const ROPE_SPEED := 4.5                    # m/s down the rope

var _goal := Vector3.ZERO        # where we are walking to
var _has_goal := false
var _goal_speed := WALK
var _waypoint := Vector3.ZERO    # detour around an obstacle on the way to _goal
var _has_waypoint := false
var _replan := 0.0
var _think := 0.0
var _no_target_time := 0.0
var _burst_left := 0
var _shot_cd := 0.0
var _peek_time := 0.0            # >0: standing up to shoot; <0: ducked
var _reload := 0.0
var _bound_cd := 0.0             # wait before moving up to the next cover
var _flash := 0.0
var _stuck_time := 0.0
var _stuck_dist := INF
var _threat_hint := Vector3.ZERO     # where shots came from, before we saw anyone
var _has_threat_hint := false
var _rng := RandomNumberGenerator.new()


func _init(p_id: int, p_team: int, at: Vector3) -> void:
	id = p_id
	team = p_team
	pos = at
	guard_post = at
	_rng.seed = p_id * 7919 + 13
	_think = _rng.randf() * 0.3        # spread the thinking across frames
	skill = _rng.randf_range(1.0, 1.25) if team == FRIENDLY else _rng.randf_range(0.55, 0.9)


## Able to fight or move: not dead and not lying wounded.
func alive() -> bool:
	return state != State.DEAD and state != State.WOUNDED


func is_dead() -> bool:
	return state == State.DEAD


func state_name() -> String:
	return STATE_NAMES[state]


func on_ground() -> bool:
	return state != State.RIDING and state != State.DISMOUNT


# --- called by the battlefield ------------------------------------------------------------
func update(dt: float, world) -> void:
	if state == State.WOUNDED:
		moving = false
		firing = false
		bleed -= dt
		if bleed <= 0.0:
			_die()
		elif carried_by:
			pos = carried_by.pos
			facing = carried_by.facing
		return
	if state == State.DEAD or state == State.RIDING:
		moving = false
		return
	_flash -= dt
	firing = _flash > 0.0
	suppression = maxf(0.0, suppression - dt * 0.22)
	_shot_cd -= dt
	_bound_cd -= dt
	if _reload > 0.0:
		_reload -= dt
		if _reload <= 0.0:
			mag = MAG_SIZE

	if state == State.DISMOUNT:
		_dismount(dt)
		return

	_think -= dt
	if _think <= 0.0:
		_think = 0.3
		_perceive(world)
		_decide(world)

	match state:
		State.ENGAGE:
			_engage(dt, world)
		State.GUARD:
			crouched = false
			if _has_goal:
				_walk(dt, world)
			else:
				facing = lerp_angle(facing, guard_facing, 1.0 - exp(-dt * 2.0))
		_:
			_walk(dt, world)


## A round passed close or hit. `from` is where it came from.
func on_shot_at(from: Vector3, hit: bool, damage: float) -> void:
	if state == State.DEAD:
		return
	suppression = minf(1.0, suppression + (0.35 if hit else 0.12))
	if hit:
		health -= damage
		if health <= 0.0:
			if state == State.WOUNDED or state == State.RIDING or damage > 200.0 or _rng.randf() > WOUND_CHANCE:
				_die()
			else:
				_wound()
			return
	if state == State.WOUNDED:
		return
	if state == State.GUARD or state == State.REGROUP or state == State.ADVANCE:
		_threat_hint = from
		_has_threat_hint = true


func _wound() -> void:
	health = 1.0
	state = State.WOUNDED
	wounded = true
	bleed = BLEED_OUT
	moving = false
	firing = false
	crouched = true
	target = null
	_drop_carry()


func _die() -> void:
	health = 0.0
	state = State.DEAD
	moving = false
	firing = false
	carried_by = null
	_drop_carry()


func _drop_carry() -> void:
	if carrying:
		carrying.carried_by = null
		carrying = null


## Treated at base: back to full health (while riding).
func heal() -> void:
	health = 100.0
	wounded = false
	bleed = 0.0


## Start getting out: walk the exit path after `delay` seconds.
func start_dismount(path: Array[Vector3], delay: float) -> void:
	exit_path = path
	exit_delay = delay
	exit_local = false
	fast_rope = false
	state = State.DISMOUNT
	crouched = true


## Fast-rope out of a hover: `path` (helicopter frame) to the door, then down the rope at `anchor`.
func start_fast_rope(path: Array[Vector3], anchor: Vector3, delay: float) -> void:
	start_dismount(path, delay)
	exit_local = true
	fast_rope = true
	rope_anchor = anchor


## Still in the cabin (has not reached the rope): can be called back if the hover is lost.
func can_cancel_exit() -> bool:
	return state == State.DISMOUNT and fast_rope and not on_rope


func start_board() -> void:
	if not on_ground() or not alive():
		return
	_set_state(State.BOARD)
	has_cover = false
	target = null


## Bring a wounded buddy along when boarding.
func carry(w: SoldierBrain) -> void:
	carrying = w


## The helicopter left before we got in: put down whoever we carry and look after ourselves.
func abort_board() -> void:
	_drop_carry()
	_set_state(State.REGROUP)


func set_riding() -> void:
	state = State.RIDING
	carried_by = null
	carrying = null
	target = null
	has_cover = false
	_has_goal = false
	crouched = true
	moving = false
	suppression = 0.0
	mag = MAG_SIZE
	_reload = 0.0


# --- perception and decisions ------------------------------------------------------------
func _eye() -> Vector3:
	return pos + Vector3(0, CombatMath.EYE_CROUCHED if crouched else CombatMath.EYE_STANDING, 0)


func can_see(other: SoldierBrain, obstacles: Array[AABB]) -> bool:
	if pos.distance_to(other.pos) > VIEW_RANGE:
		return false
	return CombatMath.exposure(_eye(), other.pos, other.crouched, obstacles) > 0.0


func _perceive(world) -> void:
	# keep the current target while we can still see it, else take the nearest visible enemy
	if target and (not target.alive() or not can_see(target, world.obstacles)):
		target = null
	var best_d := INF
	for e in world.enemies_of(team):
		var d := pos.distance_to(e.pos)
		if d > VIEW_RANGE:
			continue
		if can_see(e, world.obstacles):
			world.report_contact(team, e)
			if target == null and d < best_d:
				best_d = d
				target = e


## The enemy position to worry about: who we see, else the nearest the team knows of.
func _threat(world) -> Variant:
	if target:
		return target.pos
	var best: Variant = null
	var best_d := INF
	var known: Dictionary = world.contacts(team)
	for k in known:
		var p: Vector3 = known[k]
		var d := pos.distance_to(p)
		if d < best_d and d < VIEW_RANGE + 20.0:
			best_d = d
			best = p
	if best == null and _has_threat_hint:
		best = _threat_hint
	return best


func _decide(world) -> void:
	var threat: Variant = _threat(world)
	match state:
		State.REGROUP, State.ADVANCE, State.GUARD:
			if threat != null:
				_take_cover_from(threat, world, 30.0, false)
				return
			if state == State.REGROUP:
				var anchor: Vector3 = world.formation_anchor(self)
				_go(anchor, WALK if pos.distance_to(anchor) < 15.0 else SPRINT)
				crouched = not moving
				if world.order(team) == "advance":
					_set_state(State.ADVANCE)
			elif state == State.ADVANCE:
				if world.order(team) == "regroup":
					_set_state(State.REGROUP)
					return
				var a: Vector3 = world.formation_anchor(self)
				_go(a, WALK if pos.distance_to(a) < 10.0 else SPRINT)
				crouched = false
		State.TAKE_COVER:
			if not _has_goal:
				_set_state(State.ENGAGE)
		State.ENGAGE:
			if threat == null:
				_no_target_time += 0.3
				if _no_target_time > 6.0:
					# all quiet
					world.release_cover(self)
					has_cover = false
					_has_threat_hint = false
					if team == FRIENDLY:
						_set_state(State.REGROUP)
					else:
						_set_state(State.GUARD)
						_go(guard_post, WALK)
				return
			if target == null:
				_no_target_time += 0.3
				# we know where they are but cannot see them from here: move up
				if _no_target_time > 4.0 and _bound_cd <= 0.0 and world.movers(team) < maxi(1, world.team_size(team) / 2):
					_take_cover_from(threat, world, 35.0, true)
			else:
				_no_target_time = 0.0
				# friendlies bound forward from cover to cover while the others shoot
				var far: bool = pos.distance_to(target.pos) > 30.0
				if team == FRIENDLY and far and suppression < 0.3 and _bound_cd <= 0.0 \
						and world.movers(team) < maxi(1, world.team_size(team) / 2):
					_take_cover_from(target.pos, world, 25.0, true)
		State.BOARD:
			crouched = false
			if carrying and carrying.state == State.WOUNDED and carrying.carried_by != self:
				# fetch the wounded buddy first
				if pos.distance_to(carrying.pos) < 1.2:
					carrying.carried_by = self
				else:
					_go(carrying.pos, SPRINT)
					return
			elif carrying and carrying.state != State.WOUNDED:
				carrying = null       # died meanwhile
			var door: Vector3 = world.door_point(self)
			_go(door, WALK if carrying else SPRINT)


func _take_cover_from(threat: Vector3, world, max_travel: float, closer: bool) -> void:
	world.release_cover(self)
	var spot: Variant = world.find_cover(self, threat, max_travel, closer)
	_bound_cd = _rng.randf_range(5.0, 9.0)
	_no_target_time = 0.0
	if spot == null:
		# nothing nearby: get down where we are and fight
		has_cover = false
		_has_goal = false
		_set_state(State.ENGAGE)
		return
	if closer and pos.distance_to(spot) < 3.0:
		# no better cover closer in: stay and keep shooting, unless we outnumber them,
		# then rush straight at them instead of sitting here
		if world.team_size(team) <= world.contacts(team).size():
			has_cover = pos.distance_to(spot) < 1.0
			_set_state(State.ENGAGE)
			return
		world.release_cover(self)
		has_cover = false
		var dir := threat - pos
		dir.y = 0.0
		_set_state(State.TAKE_COVER)
		_go(pos + dir.normalized() * minf(15.0, dir.length() - 8.0), SPRINT)
		return
	cover_spot = spot
	has_cover = true
	_set_state(State.TAKE_COVER)
	_go(spot, SPRINT)


func _set_state(s: int) -> void:
	state = s
	_has_goal = false
	_has_waypoint = false
	_peek_time = -_rng.randf_range(0.3, 1.0)
	_no_target_time = 0.0


# --- actions -----------------------------------------------------------------------------
func _engage(dt: float, world) -> void:
	moving = false
	var aim_at: Variant = target.pos if target else _threat(world)
	if aim_at != null:
		var d: Vector3 = aim_at - pos
		facing = lerp_angle(facing, atan2(-d.x, -d.z), 1.0 - exp(-dt * 8.0))
	if mag <= 0 and _reload <= 0.0:
		_reload = 2.6
	# ducked (negative) or up shooting (positive)
	if _peek_time < 0.0:
		crouched = true
		_peek_time += dt
		if _peek_time >= 0.0:
			if _reload > 0.0 or suppression > 0.75:
				_peek_time = -_rng.randf_range(0.5, 1.2)       # stay down
			else:
				_peek_time = _rng.randf_range(2.0, 4.0)
				_burst_left = 0
				_shot_cd = _rng.randf_range(0.25, 0.6)            # time to aim
		return
	# no cover: fight crouched (the hard part of the soldier is not hidden, just smaller)
	crouched = not has_cover
	_peek_time -= dt
	if _peek_time <= 0.0:
		_peek_time = -_rng.randf_range(1.2, 2.6) * (1.0 + suppression)
		return
	if target == null or _reload > 0.0 or _shot_cd > 0.0:
		return
	if _burst_left <= 0:
		_burst_left = _rng.randi_range(2, 4)
	world.fire(self, target)
	mag -= 1
	_flash = 0.06
	_burst_left -= 1
	_shot_cd = 0.11 if _burst_left > 0 else _rng.randf_range(0.6, 1.4)


func _dismount(dt: float) -> void:
	moving = false
	if exit_delay > 0.0:
		exit_delay -= dt
		return
	if exit_path.is_empty():
		if fast_rope:
			# hands on the rope, slide down under the drifting helicopter
			on_rope = true
			crouched = false
			var a := exit_frame * rope_anchor
			pos = Vector3(a.x, minf(pos.y, a.y) - ROPE_SPEED * dt, a.z)
			if pos.y > 0.0:
				return
			pos.y = 0.0
			on_rope = false
			fast_rope = false
		_set_state(State.REGROUP)
		crouched = false
		return
	var p: Vector3 = exit_frame * exit_path[0] if exit_local else exit_path[0]
	var to := p - pos
	var step := 2.2 * dt
	if to.length() <= step:
		pos = p
		exit_path.remove_at(0)
	else:
		pos += to.normalized() * step
		facing = atan2(-to.x, -to.z)
		moving = true
	crouched = exit_path.size() > 1      # duck through the door, stand up outside


func _go(p: Vector3, speed: float) -> void:
	if not _has_goal or _goal.distance_to(p) > 1.0:
		_replan = 0.0
		_stuck_time = 0.0
		_stuck_dist = INF
	_goal = p
	_goal_speed = speed
	_has_goal = true


func _walk(dt: float, world) -> void:
	if not _has_goal:
		moving = false
		return
	var flat := Vector3(_goal.x - pos.x, 0, _goal.z - pos.z)
	if flat.length() < 0.35:
		_has_goal = false
		moving = false
		return
	# not getting any closer for 2 s (wedged against something): stop here
	_stuck_time += dt
	if flat.length() < _stuck_dist - 0.3:
		_stuck_dist = flat.length()
		_stuck_time = 0.0
	elif _stuck_time > 2.0:
		_has_goal = false
		moving = false
		if has_cover and pos.distance_to(cover_spot) > 1.5:
			has_cover = false
		return
	_replan -= dt
	if _replan <= 0.0:
		_replan = 0.5
		_plan_detour(world.obstacles)
	var aim := _waypoint if _has_waypoint else _goal
	var to := Vector3(aim.x - pos.x, 0, aim.z - pos.z)
	if _has_waypoint and to.length() < 0.5:
		_has_waypoint = false
		_replan = 0.0
		return
	var speed := _goal_speed * (0.6 if crouched else 1.0) * (1.0 - 0.3 * suppression)
	var stepv := to.normalized() * minf(speed * dt, to.length())
	pos = CombatMath.push_out(pos + stepv, world.obstacles, 0.35)
	pos.y = 0.0
	facing = lerp_angle(facing, atan2(-to.x, -to.z), 1.0 - exp(-dt * 10.0))
	moving = true


## If an obstacle is in the way, head for its nearest corner that gets us around it.
func _plan_detour(obstacles: Array[AABB]) -> void:
	_has_waypoint = false
	var a := Vector3(pos.x, 0.5, pos.z)
	var b := Vector3(_goal.x, 0.5, _goal.z)
	var blocking: AABB
	var found := false
	var best_t := INF
	for box in obstacles:
		var g := box.grow(0.3)
		if g.has_point(b):
			continue      # the goal is right against it (cover): fine
		if CombatMath.segment_hits_box(a, b, g):
			var t := a.distance_to(g.get_center())
			if t < best_t:
				best_t = t
				blocking = g
				found = true
	if not found:
		return
	var best := INF
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := blocking.get_center()
			var corner := Vector3(c.x + sx * (blocking.size.x * 0.5 + 0.9), 0, c.z + sz * (blocking.size.z * 0.5 + 0.9))
			if pos.distance_to(corner) < 0.7:
				continue      # standing on it already: go on to the next corner
			var cost := pos.distance_to(corner) + corner.distance_to(_goal)
			if not CombatMath.segment_hits_box(a, Vector3(corner.x, 0.5, corner.z), blocking.grow(-0.2)) and cost < best:
				best = cost
				_waypoint = corner
				_has_waypoint = true
