class_name PilotBrain
extends SoldierBrain
## The player on foot after a crash (EvadeDirector): a soldier on our side whom the touch
## controls drive instead of the AI. The enemy sees, hunts and shoots him like any of ours.
##
## Each frame the controls set `move` (stick: x right, y forward, in the camera's frame),
## `view_yaw` (where the camera looks), `running`, `hiding` (crouched, slow, hard to spot) and
## `trigger` (the carbine). Lying low in the bushes, still, at night is the best way to stay
## unseen; running, standing in the open and above all shooting give him away.
##
## Engine-free like SoldierBrain.

const WALK_SPEED := 2.3
const RUN_SPEED := 4.8
const CROUCH_SPEED := 1.1
const CRAWL_SPEED := 0.45          # hit and down: he can still drag himself somewhere
const LIMP := 0.65                 # speed left once he has been hit (under half health)
const FIRE_GAP := 0.2              # s between aimed shots
const AIM_CONE := deg_to_rad(28.0) # enemies this far either side of the view get aimed at
const AIM_RANGE := 180.0
const SPARE_MAGS := 3              # aircrew carry a carbine and a few magazines
const NOISE_TIME := 5.0            # s that a shot gives away where he is
const DOWN_BLEED := 240.0          # s he lasts once badly hit, without the rescue

var move := Vector2.ZERO
var view_yaw := 0.0
var view_pitch := 0.0
var running := false
var hiding := false
var trigger := false
## Set by the director: cover the enemy can't see through (bushes, trees, a wall close by).
var in_vegetation := false
var dark := false
## Tree trunks and walls round him (set by the director from the map's obstacle index).
var blocks: Array[AABB] = []
var spare := SPARE_MAGS * MAG_SIZE
## Tuning a subclass (MarineBrain) changes: seconds between aimed shots, how far and how wide
## either side of the view the weapon picks its target, and a walking/running speed multiplier.
var fire_gap := FIRE_GAP
var aim_range := AIM_RANGE
var aim_cone := AIM_CONE
var speed_mul := 1.0
var noise := 0.0
var shots := 0
var _gap := 0.0


func _init(p_id: int, at: Vector3) -> void:
	super(p_id, FRIENDLY, at)
	callsign = "You"
	set_role("rifleman")
	skill = 0.9                    # a pilot, not an infantryman
	state = State.GUARD


## The way he is going on the ground, in the world (unit length or zero).
func move_dir() -> Vector3:
	var m := move.limit_length(1.0)
	if m.length() < 0.08:
		return Vector3.ZERO
	return Basis(Vector3.UP, view_yaw) * Vector3(m.x, 0.0, -m.y)


func update(dt: float, world) -> void:
	if state == State.DISMOUNT or state == State.BOARD:
		# getting out of / into an aircraft: the soldier's own drill walks him (MarineBrain)
		super(dt, world)
		return
	if state == State.DEAD or state == State.RIDING or state == State.IN_VEHICLE or state == State.JUMP:
		moving = false
		firing = false
		concealment = 0.0
		return
	_flash -= dt
	firing = _flash > 0.0
	noise = maxf(0.0, noise - dt)
	suppression = maxf(0.0, suppression - dt * 0.35)
	if state == State.WOUNDED:
		# hit hard: down, bleeding, crawling at best; the rescue crew will carry him
		bleed -= dt
		if bleed <= 0.0:
			_die()
			return
		crouched = true
		if carried_by:
			pos = carried_by.pos
			facing = carried_by.facing
			return
		_step(dt, world, CRAWL_SPEED)
		concealment = clampf(0.45 + (0.25 if in_vegetation else 0.0) + (0.2 if dark else 0.0), 0.0, 0.85)
		return
	if _reload > 0.0:
		_reload -= dt
		if _reload <= 0.0:
			var take := mini(mag_size(), spare)
			spare -= take
			mag = take
	crouched = hiding
	var speed := WALK_SPEED
	if hiding:
		speed = CROUCH_SPEED
	elif running:
		speed = RUN_SPEED
	if health < max_health() * 0.5:
		speed *= LIMP
	speed *= speed_mul
	speed *= 1.0 - 0.35 * suppression
	_step(dt, world, speed * move.limit_length(1.0).length())
	_gap -= dt
	target = _aim_target(world)
	if target:
		facing = lerp_angle(facing, atan2(-(target.pos - pos).x, -(target.pos - pos).z), 1.0 - exp(-dt * 12.0))
	if trigger:
		_shoot(world)
	concealment = conceal()


## How hard he is to spot right now (see SoldierBrain.concealment).
func conceal() -> float:
	if noise > 0.0:
		return 0.0                 # they heard the shots
	var c := 0.0
	if crouched:
		c += 0.3 if moving else 0.5
	elif not moving:
		c += 0.15
	elif running:
		c -= 0.15
	if in_vegetation:
		c += 0.25
	if dark:
		c += 0.25
	return clampf(c, 0.0, 0.85)


func _step(dt: float, world, speed: float) -> void:
	var dir := move_dir()
	if dir == Vector3.ZERO or speed <= 0.01:
		moving = false
		return
	var next: Vector3 = CombatMath.push_out(pos + dir * speed * dt, world.obstacles, 0.35)
	if not blocks.is_empty():
		next = CombatMath.push_out(next, blocks, 0.35)
	next.y = world.ground_y(next)
	# no swimming: the river is too deep to wade past its edge
	if next.y < Terrain.WATER_LEVEL - 0.7 and next.y < pos.y:
		moving = false
		return
	pos = next
	moving = true
	if target == null or state == State.WOUNDED:
		facing = lerp_angle(facing, atan2(-dir.x, -dir.z), 1.0 - exp(-dt * 10.0))


## The enemy nearest the middle of the view that he can see, within reach.
func _aim_target(world) -> SoldierBrain:
	var best: SoldierBrain = null
	var best_score := INF
	var fwd := Vector3(-sin(view_yaw), 0.0, -cos(view_yaw))
	for e: SoldierBrain in world.enemies_of(team):
		var to: Vector3 = e.pos - pos
		to.y = 0.0
		var d := to.length()
		if d > aim_range or d < 0.5:
			continue
		var off := fwd.angle_to(to / d)
		if off > aim_cone:
			continue
		if CombatMath.exposure(_eye(), e.pos, e.crouched, world.obstacles) <= 0.0:
			continue
		var score := off * 60.0 + d * 0.2
		if score < best_score:
			best_score = score
			best = e
	return best


func _shoot(world) -> void:
	if _gap > 0.0 or _reload > 0.0:
		return
	if mag <= 0:
		if spare > 0:
			_reload = float(stat("reload"))
		return
	_gap = fire_gap
	mag -= 1
	shots += 1
	_flash = 0.08
	noise = NOISE_TIME
	_burst_n = 0
	if target:
		world.fire(self, target)
	else:
		# nothing to aim at: a shot down the view, for the noise and the tracer
		var eye := _eye()
		world.shot.emit(eye, role, team)
		var fwd := Basis(Vector3.UP, view_yaw) * Basis(Vector3.RIGHT, view_pitch) * Vector3.FORWARD
		world._spawn_tracer(eye + fwd * 0.8, eye + fwd * 120.0, round_id())
	# everyone out there within earshot now knows roughly where he is
	world.report_contact(ENEMY, self)
	if mag <= 0 and spare > 0:
		_reload = float(stat("reload"))


## Hit: a pilot without body armour goes down sooner; badly hit he is down and bleeding, not dead.
func on_shot_at(from: Vector3, hit: bool, damage: float, blast := false) -> void:
	if state == State.DEAD or state == State.RIDING:
		return
	suppression = minf(1.0, suppression + (0.35 if hit else 0.1))
	if not hit:
		return
	health -= damage
	if health > 0.0:
		return
	if state == State.WOUNDED or damage > 200.0:
		_die()
	else:
		_wound()
		bleed = DOWN_BLEED
		wounded = true


## For the HUD: rounds in the magazine / spare.
func ammo_text() -> String:
	if _reload > 0.0:
		return "RELOADING"
	return "%d / %d" % [mag, spare]
