class_name EnemyGunship
extends EnemyHeli
## An enemy Mi-2URN: a light gunship with the NR-23 23 mm cannon fixed on the left of the cabin
## and two pods of 16 S-5 rockets. It lives on its own pad at a capital (EnemyAirWing) and does
## everything an EnemyHeli does (start-up, patrol, rocket passes, home when hurt or empty), but it
## has no door gunners: its "guns" state is a cannon run. The pilot points the nose at where the
## target will be when the shells get there, at its height when it is a helicopter, dives at it
## when it is on the ground, fires bursts when the barrel lies on that point, and breaks away
## before he gets too close; then he comes round again.
##
## It ranges wider and faster than a Mi-8 (a hunter), so it is often the first thing a coalition
## helicopter meets near a capital.

const RUN_RANGE := 1300.0            # starts pointing the gun this far out
const CANNON_RANGE := 950.0          # fires within this range
const RUN_GROUND_HEIGHT := 140.0     # a run at troops starts this high above them
const BREAK_GROUND := 300.0          # and breaks off this close
const BREAK_AIR := 200.0             # a run at a helicopter breaks off this close
const RUN_TIME := 25.0               # a run that hasn't closed by now is given up
const ON_TARGET := 0.022             # radians between the barrel and the aim point to fire
const PILOT_ERROR := 0.007           # radians, one sigma of the pilot's aim wander

var _gun_err := Vector2.ZERO
var _cannon_sound_t := 0.0
var _burst_cd := 0.0


func _init(seed_value: int) -> void:
	super._init(seed_value)
	patrol_radius = 1800.0
	patrol_speed = 45.0
	patrol_height = 95.0


## One step of a cannon run at `target` (EnemyHeli.think calls this in the "guns" state).
func _guns_attack(wing: EnemyAirWing, dt: float) -> void:
	var fm := heli.fm
	var c := heli.cannon
	if c == null or not c.fitted() or c.ammo <= 0:
		_gun_orbit(wing, dt)              # nothing to shoot with: keep its distance, then home
		return
	var tp := wing.target_point(target)
	var air := target is Helicopter and not (target as Helicopter).fm.on_ground
	var muzzle := c.muzzle_transform().origin
	var dist := muzzle.distance_to(tp)
	var flat := _flat(tp - fm.pos).length()
	var gh := float(fm.ground_height.call(fm.pos))
	if _t > RUN_TIME or flat < (BREAK_AIR if air else BREAK_GROUND):
		_break_off(tp)
		return
	if dist > RUN_RANGE:
		# close in: at its height for a helicopter, else high enough for a shallow dive
		var h := RUN_GROUND_HEIGHT
		if air:
			h = clampf(tp.y - float(fm.ground_height.call(tp)), 40.0, 300.0)
		if pilot.mode != "fly":
			pilot.fly_to(tp, 50.0, h)
		else:
			pilot.target = tp
		pilot.aim_hold_y = INF
		_t = minf(_t, 0.0)                # the run's clock starts once it is in range
		return
	# lead: where the target will be when the shells arrive, relative to us (they keep our speed)
	var tvel: Vector3 = (target as Helicopter).fm.vel if target is Helicopter else Vector3.ZERO
	var tof := Ballistics.flight_time(c.round_id(), dist, c.velocity())
	var aim := tp + (tvel - fm.vel) * tof
	# the pilot's error wanders about and shrinks as he settles on to the target
	_gun_err = _gun_err * exp(-dt * 0.5) + Vector2(_rng.randfn(0.0, 1.0), _rng.randfn(0.0, 1.0)) * PILOT_ERROR * sqrt(dt) * 2.0
	var dir := Ballistics.aim_dir(muzzle, aim, c.round_id(), fm.vel, 2, c.velocity())
	var side := dir.cross(Vector3.UP).normalized()
	var up := side.cross(dir).normalized()
	dir = (dir + side * _gun_err.x + up * _gun_err.y).normalized()
	# the nose pitch that lays the gun on it (the gun sits a little below the nose line)
	var down := float(heli.def.fixed_gun.get("depression_deg", 0.0))
	var lim := float(fm.max_assist_pitch) * 0.95
	var pitch := clampf(rad_to_deg(asin(clampf(dir.y, -1.0, 1.0))) + down, -lim, lim)
	pilot.aim_hold_y = maxf(tp.y, gh + 30.0) if air else INF
	pilot.aim_at(fm.pos + Vector3(dir.x, 0.0, dir.z).normalized() * 500.0, pitch, 30.0)
	# fire in bursts when the barrel is on and nothing is in the way
	_burst_cd = maxf(_burst_cd - dt, 0.0)
	var barrel := -c.muzzle_transform().basis.z
	var on := barrel.angle_to(dir) < ON_TARGET and dist < CANNON_RANGE and wing.can_see(muzzle, tp)
	if on and _burst_cd <= 0.0:
		heli.ai_cannon_trigger = true
		if _rng.randf() < dt / 1.2:
			_burst_cd = _rng.randf_range(0.5, 1.3)
	if heli.ai_cannon_trigger and c.firing:
		_cannon_sound_t -= dt
		if _cannon_sound_t <= 0.0:
			_cannon_sound_t = 0.09
			wing.gun_sound(muzzle)


func _break_off(tp: Vector3) -> void:
	heli.ai_cannon_trigger = false
	pilot.aim_hold_y = INF
	super._break_off(tp)


func _engage(wing: EnemyAirWing) -> void:
	pilot.aim_hold_y = INF
	super._engage(wing)
	if state == "guns":
		_gun_err = Vector2(_rng.randfn(0.0, 2.0), _rng.randfn(0.0, 2.0)) * PILOT_ERROR
