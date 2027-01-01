class_name EnemyHeli
extends RefCounted
## One enemy Mi-8 and its crew's decisions. The aircraft is a real Helicopter (same model, flight
## model, hit zones, battle damage and crash physics as the player's Mi-8), flown by an AiPilot.
## EnemyAirWing owns these and the world they live in.
##
## What the crew does:
##   parked   - engines off on its pad at the capital until the alarm goes
##   starting - engines spooling up (about 15 s), then a climb out over the pad
##   patrol   - circles the capital, looking for coalition aircraft and troops near it
##   guns     - circles a target with the door gun on that side firing (aircraft in the air, or
##              troops when the rockets are gone)
##   run_in / attack / break - a rocket pass at troops or a landed aircraft: line up 1.5 km out,
##              nose down, ripple S-5 pairs once the rockets would land on it, break away, again
##   rtb / landing / rearm - home when hurt, empty or with nothing left to fight; the ground
##              crew patch it up and reload it, then it waits for the next alarm
##   dead     - shot down (its wreck lies where it fell)

const PATROL_RADIUS := 1100.0
const PATROL_HEIGHT := 110.0
const PATROL_SPEED := 38.0
## It looks for targets this far from itself, and never chases one further than LEASH from home.
const DETECT := 2600.0
const LEASH := 4200.0
const GUN_RANGE := 900.0
const GUN_ORBIT := 480.0
const RUN_START := 2000.0           # rocket pass: lines up this far out, this high
const RUN_HEIGHT := 260.0
const FIRE_MIN := 500.0             # and fires between these ranges
const FIRE_MAX := 1700.0
const BREAK_AT := 420.0
const VOLLEY := Vector2i(4, 8)      # pairs per pass
const REARM_TIME := 120.0
const QUIET_RTB := 120.0            # seconds with nothing to fight before going home
const HURT := 0.55                  # airframe integrity below which it goes home
## Aiming error of the door gunner, radians (one sigma), and how fast his aim walks on.
const GUN_SPREAD := 0.012
const GUN_SLEW := deg_to_rad(70.0)
## Cannon runs with a fixed gun (EnemyGunship always; a Mi-8 with gun pods at troops).
const RUN_RANGE := 1300.0            # starts pointing the gun this far out
const CANNON_RANGE := 950.0          # fires within this range
const RUN_GROUND_HEIGHT := 140.0     # a run at troops starts this high above them
const BREAK_GROUND := 300.0          # and breaks off this close
const BREAK_AIR := 200.0             # a run at a helicopter breaks off this close
const RUN_TIME := 25.0               # a run that hasn't closed by now is given up
const LINE_UP := deg_to_rad(25.0)    # a gun run starts with the nose this close to the target
const ON_TARGET := 0.012             # radians between the barrel and the aim point to fire
const PILOT_ERROR := 0.007           # radians, one sigma of the pilot's aim wander

var heli: Helicopter
var pilot := AiPilot.new()
var capital: Dictionary
var home := Vector3.ZERO             # the pad
var home_yaw := 0.0                  # radians, world heading on the pad
var state := "parked"
var target: Variant = null          # Helicopter or SoldierBrain
var bullets: Bullets
var name := ""
var kills := 0
## Patrol pattern (a gunship ranges wider and faster than a Mi-8).
var patrol_radius := PATROL_RADIUS
var patrol_speed := PATROL_SPEED
var patrol_height := PATROL_HEIGHT

var _t := 0.0                        # seconds in this state
var _quiet := 0.0
var _rng := RandomNumberGenerator.new()
var _orbit_dir := 1.0
var _run_pitch := -6.0               # degrees, nose down in a rocket pass
var _volley_left := 0
var _fc_t := 0.0                     # fire control: seconds to the next impact prediction
var _impact := Vector3.INF
var _gun_side := ""
var _aim_err := Vector2.ZERO
var _gun_cd := 0.0
var _shot_sound_t := 0.0
var _break_to := Vector3.ZERO
var _down_t := 0.0
var _running_out := false
var _gun_err := Vector2.ZERO
var _cannon_sound_t := 0.0
var _burst_cd := 0.0


func _init(seed_value: int) -> void:
	_rng.seed = seed_value
	_orbit_dir = 1.0 if seed_value % 2 == 0 else -1.0


func alive() -> bool:
	return heli != null and is_instance_valid(heli) and not heli.fm.crashed and state != "dead"


func airborne() -> bool:
	return alive() and not heli.fm.on_ground


func set_state(s: String) -> void:
	state = s
	_t = 0.0


## The alarm: start up if parked (`delay` seconds from now, so a pair doesn't start together).
func scramble(delay: float) -> void:
	if state == "parked" or state == "rearm":
		set_state("starting")
		_t = -delay


## One step of the crew's decisions; `wing` gives them targets and the world.
func think(wing: EnemyAirWing, dt: float) -> void:
	_t += dt
	var fm := heli.fm
	# down: crashed, or forced down away from home (engines or crew gone, or put down hard)
	if not fm.crashed and fm.on_ground and not state in ["parked", "starting", "landing", "rearm"]:
		_down_t += dt
	else:
		_down_t = 0.0
	var forced := _down_t > 3.0 and (not heli.damage.can_fly() or fm.power_available < 0.3 \
			or fm.main_rotor_struck or fm.tail_rotor_struck or heli.fm.pos.distance_to(home) > 60.0)
	if fm.crashed or forced:
		if state != "dead":
			set_state("dead")
			_guns_off()
		heli.ai_cannon_trigger = false
		return
	if fm.tail_off and not fm.on_ground:
		# the tail boom is gone (a missile, a burst of cannon): no crew flies that. It spins
		# against the rotor torque, the nose drops and it goes in.
		if state != "going_down":
			set_state("going_down")
			_guns_off()
		heli.ai_cannon_trigger = false
		pilot.idle()
		fm.ang_vel.y = move_toward(fm.ang_vel.y, 2.4, 1.6 * dt)
		return
	_gun_cd = maxf(_gun_cd - dt, 0.0)
	heli.ai_cannon_trigger = false       # the fixed gun fires only while a gun run holds it
	match state:
		"parked":
			pilot.idle()
			fm.engine_on = false
		"starting":
			if pilot.mode != "hover":
				pilot.idle()
			if _t >= 0.0:
				fm.engine_on = true
			if fm.rpm > 0.9 or pilot.mode == "hover":
				pilot.hover_at(home, 35.0, home_yaw)
				if fm.pos.y - float(fm.ground_height.call(fm.pos)) > 25.0:
					_patrol_leg(wing)
					set_state("patrol")
		"patrol":
			if pilot.arrived(fm) or pilot.mode != "fly":
				_patrol_leg(wing)
			target = wing.pick_target(self)
			_quiet = 0.0 if target != null else _quiet + dt
			if target != null:
				_engage(wing)
			elif _quiet > QUIET_RTB and not wing.alarm(capital):
				_go_home()
		"guns":
			if not wing.still_valid(self, target):
				_after_attack(wing)
			else:
				_guns_attack(wing, dt)
				if _t > 25.0 and _rockets_for(target):
					_engage(wing)          # switch to a rocket pass now and then
		"run_in":
			if not wing.still_valid(self, target):
				_after_attack(wing)
			else:
				var tp := wing.target_point(target)
				var d := _flat(tp - fm.pos).length()
				var agl := fm.pos.y - float(fm.ground_height.call(fm.pos))
				var lined_up := _facing(tp) < deg_to_rad(15.0) and agl > RUN_HEIGHT * 0.6 and fm.vel.length() > 25.0
				if not _running_out and lined_up and d > FIRE_MAX * 0.85 and d < RUN_START * 1.2:
					set_state("attack")
					var h := maxf(fm.pos.y - tp.y, 20.0)
					_run_pitch = -rad_to_deg(atan(h / 1100.0))
					_volley_left = _rng.randi_range(VOLLEY.x, VOLLEY.y)
					pilot.aim_at(tp, _run_pitch, 60.0)
				elif _running_out:
					if pilot.arrived(fm) or d > RUN_START * 1.15:
						_running_out = false
						pilot.fly_to(tp, 45.0, RUN_HEIGHT)
				elif d < FIRE_MAX * 0.85:
					# too close to line up: fly out and come round again
					_running_out = true
					var away := _flat(fm.pos - tp).normalized()
					pilot.fly_to(tp + Vector3(away.x, 0.0, away.y) * RUN_START, 45.0, RUN_HEIGHT)
				elif pilot.mode != "fly":
					pilot.fly_to(tp, 45.0, RUN_HEIGHT)
				else:
					pilot.target = tp
		"attack":
			_rocket_pass(wing, dt)
		"break":
			if pilot.arrived(fm) or _t > 20.0:
				_after_attack(wing)
		"rtb":
			if pilot.distance_to_target(fm) < 120.0:
				pilot.land_at(home, home_yaw)
				set_state("landing")
		"landing":
			if pilot.arrived(fm):
				fm.engine_on = false
				pilot.idle()
				set_state("rearm")
		"rearm":
			pilot.idle()
			fm.engine_on = false
			if _t > REARM_TIME:
				_repair()
				set_state("parked")
	# whatever it is doing: door guns on anything hostile in reach
	if state in ["patrol", "guns", "run_in", "break", "rtb", "attack"]:
		_door_guns(wing, dt)
	else:
		_guns_off()
	# hurt or empty: home
	if state in ["patrol", "guns", "run_in", "break"] and _should_go_home():
		_go_home()


func _should_go_home() -> bool:
	var d := heli.damage
	if d.integrity() < HURT or not d.can_fly() or d.any_fire() or d.fuel_leak > 3.0:
		return true
	# a crew that has felt a system go (an engine, the gearbox, a rotor, a pilot hit) doesn't stay
	for id in ["engine_1", "engine_2", "transmission", "main_rotor", "rotor_head", "tail_rotor"]:
		if d.status(id) >= HeliDamageModel.Status.CRITICAL:
			return true
	if d.status("pilot") == HeliDamageModel.Status.DESTROYED or d.status("copilot") == HeliDamageModel.Status.DESTROYED:
		return true
	if heli.fm.power_available < 0.75 or heli.fm.tail_rotor_lost:
		return true
	var ammo := heli.cannon.ammo if heli.cannon and heli.cannon.fitted() else 0
	for side in heli.guns.guns:
		ammo += (heli.guns.guns[side] as DoorGunner).ammo
	return ammo == 0 and heli.rockets.left == 0


func _go_home() -> void:
	target = null
	pilot.fly_to(home, 42.0, 70.0)
	set_state("rtb")
	_guns_off()


func _repair() -> void:
	heli.damage.reset()
	heli.fm.clear_damage()
	heli.mended()
	heli.rockets.rearm()
	heli.guns.rearm()
	if heli.cannon:
		heli.cannon.rearm()


func _patrol_leg(wing: EnemyAirWing) -> void:
	var c := wing.capital_point(capital)
	var a := _rng.randf() * TAU
	var p := c + Vector3(cos(a), 0.0, sin(a)) * patrol_radius * _rng.randf_range(0.6, 1.0)
	pilot.fly_to(p, patrol_speed, patrol_height)


func _rockets_for(t: Variant) -> bool:
	if heli.rockets.left <= 0:
		return false
	if t is Helicopter:
		return (t as Helicopter).fm.on_ground      # rockets only burst on the ground
	return true


func _engage(wing: EnemyAirWing) -> void:
	pilot.aim_hold_y = INF
	_gun_err = Vector2(_rng.randfn(0.0, 2.0), _rng.randfn(0.0, 2.0)) * PILOT_ERROR
	# with gun pods too, a strafing run now and then instead of rockets
	if _rockets_for(target) and not (_has_cannon() and not target is Helicopter and _rng.randf() < 0.35):
		set_state("run_in")
		_running_out = false
		pilot.fly_to(wing.target_point(target), 45.0, RUN_HEIGHT)
	else:
		set_state("guns")


func _after_attack(wing: EnemyAirWing) -> void:
	target = wing.pick_target(self)
	if target != null:
		_engage(wing)
	else:
		_patrol_leg(wing)
		set_state("patrol")


## The "guns" state, one step: a Mi-8 circles a helicopter with its door gun; troops it strafes
## with its gun pods when it has them (EnemyGunship makes cannon runs at everything).
func _guns_attack(wing: EnemyAirWing, dt: float) -> void:
	var air := target is Helicopter and not (target as Helicopter).fm.on_ground
	if not air and _has_cannon():
		_cannon_run(wing, dt)
	else:
		_gun_orbit(wing, dt)


func _has_cannon() -> bool:
	return heli.cannon != null and heli.cannon.fitted() and heli.cannon.ammo > 0


## One step of a cannon run at `target` with the fixed gun (the Mi-2's NR-23, the Mi-8's UPK-23
## pods): the pilot points the nose at where the target will be when the shells get there, at its
## height when it is a helicopter, dives at it when it is on the ground, fires bursts when the
## barrel lies on that point and breaks away before he gets too close; then comes round again.
func _cannon_run(wing: EnemyAirWing, dt: float) -> void:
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
	# flying towards it with the nose about on it? Coming round after a break it is still going the other way:
	# pointing the gun from there left it sliding backwards, out of range for the whole run
	var to := _flat(tp - fm.pos).normalized()
	var lined_up := pilot.mode == "aim" or (_facing(tp) < LINE_UP and _flat(fm.vel).dot(to) > 12.0)
	if dist > RUN_RANGE or not lined_up:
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




## Circle the target at gun range, the door gun towards it doing the work.
func _gun_orbit(wing: EnemyAirWing, _dt: float) -> void:
	var fm := heli.fm
	var tp := wing.target_point(target)
	var from := _flat(fm.pos - tp)
	if from.length() < 1.0:
		from = Vector2(1, 0)
	var ang := atan2(from.y, from.x) + 0.45 * _orbit_dir
	var p := tp + Vector3(cos(ang), 0.0, sin(ang)) * GUN_ORBIT
	var h := 90.0
	if target is Helicopter:
		var th := target as Helicopter
		h = clampf(th.fm.pos.y - float(fm.ground_height.call(th.fm.pos)) + 20.0, 50.0, 250.0)
	pilot.fly_to(p, 30.0, h)
	pilot.target = p


## The rocket pass: hold the nose on the target, adjust the dive until the predicted impact sits
## on it, then ripple the pairs; break off when close.
func _rocket_pass(wing: EnemyAirWing, dt: float) -> void:
	var fm := heli.fm
	if not wing.still_valid(self, target):
		_break_off(wing.target_point(target) if target != null else fm.pos - fm.basis.z * 300.0)
		return
	var tp := wing.target_point(target)
	var d := _flat(tp - fm.pos).length()
	_fc_t -= dt
	if _fc_t <= 0.0:
		_fc_t = 0.12
		_impact = predict_impact(heli, fm.ground_height)
		# the dive that puts the rockets on the target from here (flown, not guessed: they come
		# off the rails slowly and droop before the motor gets them going)
		var yaw := atan2(-(tp - fm.pos).x, -(tp - fm.pos).z)
		var lo := -25.0
		var hi := 5.0
		for k in 10:
			var mid := (lo + hi) * 0.5
			var hit := predict_impact(heli, fm.ground_height, yaw, mid)
			# no impact (flies off) or long: more nose down; short: less
			if hit == Vector3.INF or _flat(hit - fm.pos).length() > d:
				hi = mid
			else:
				lo = mid
		_run_pitch = move_toward(_run_pitch, (lo + hi) * 0.5, 0.12 * 6.0)
	pilot.aim_at(tp, _run_pitch, 60.0)
	if _impact != Vector3.INF and d > FIRE_MIN and d < FIRE_MAX and _volley_left > 0 and _t > 2.5:
		if _flat(_impact - tp).length() < 30.0 + d * 0.02:
			var had := heli.rockets.left
			heli.rockets.fire_pair()
			if heli.rockets.left < had:          # not while the next pair is still being made ready
				_volley_left -= 1
	if d < BREAK_AT or _volley_left <= 0 and d < FIRE_MAX * 0.7 or _t > 30.0 or heli.rockets.left <= 0:
		_break_off(tp)


func _break_off(tp: Vector3) -> void:
	heli.ai_cannon_trigger = false
	pilot.aim_hold_y = INF
	var fm := heli.fm
	var fwd := -fm.basis.z
	fwd.y = 0.0
	var side := fwd.normalized().cross(Vector3.UP) * _orbit_dir
	_break_to = tp + fwd.normalized() * 900.0 + side * 700.0
	pilot.fly_to(_break_to, 48.0, 120.0)
	set_state("break")


## Where the next pair of rockets would land if fired now (Vector3.INF if past 12 s). Flies one
## rocket from the middle of the pods the way HeliRockets does. With `yaw` / `pitch_deg` given:
## where they would land with the aircraft at that heading (radians) and pitch (degrees).
static func predict_impact(h: Helicopter, ground: Callable, yaw := INF, pitch_deg := 0.0) -> Vector3:
	var xf := h.global_transform
	if yaw != INF:
		xf.basis = Basis.from_euler(Vector3(deg_to_rad(pitch_deg), yaw, 0.0))
	var mid := Vector3.ZERO
	for m in h.def.rocket_muzzles:
		mid += m
	if not h.def.rocket_muzzles.is_empty():
		mid /= h.def.rocket_muzzles.size()
	var p := xf * mid
	var dir := -xf.basis.z.normalized()
	var v := h.fm.vel + dir * HeliRockets.LAUNCH_SPEED
	var t := 0.0
	var step := 0.1
	while t < HeliRockets.MAX_LIFE:
		if t < HeliRockets.BURN_TIME:
			v += dir * HeliRockets.BOOST_ACCEL * step
		v += Vector3.DOWN * HeliRockets.GRAVITY * step
		p += v * step
		t += step
		var g: float = ground.call(p)
		if p.y <= g:
			p.y = g
			return p
	return Vector3.INF


## The door gunners: the gun on the side the target is on swings on and fires bursts.
func _door_guns(wing: EnemyAirWing, dt: float) -> void:
	var guns := heli.guns
	if guns == null or guns.guns.is_empty():
		return
	var tgt: Variant = target if target != null and wing.still_valid(self, target) else wing.nearest_threat(self, GUN_RANGE)
	if tgt == null:
		_guns_off()
		return
	var g_round := String(heli.def.gun.get("round", "127x108"))
	var best := ""
	var best_dir := Vector3.ZERO
	for side in guns.guns:
		var g: DoorGunner = guns.guns[side]
		if g.stowed or g.ammo <= 0:
			continue
		var from := g.muzzle_point()
		var aim := wing.target_point(tgt)
		var dist := from.distance_to(aim)
		if dist > GUN_RANGE:
			continue
		var tv: Vector3 = (tgt as Helicopter).fm.vel if tgt is Helicopter else Vector3.ZERO
		var tf := Ballistics.flight_time(g_round, dist)
		aim += tv * tf * 0.8
		var dir := Ballistics.aim_dir(from, aim, g_round, heli.fm.vel, 2, g.muzzle_velocity)
		var a := g.angles_for(dir)
		if a.x >= g.yaw_limits.x and a.x <= g.yaw_limits.y and a.y >= g.pitch_limits.x and a.y <= g.pitch_limits.y:
			if wing.can_see(from, wing.target_point(tgt)):
				best = side
				best_dir = dir
				break
	if best == "":
		_guns_off()
		return
	# the gunner's error walks about and shrinks as he settles on to the target
	_aim_err = _aim_err * exp(-dt * 0.6) + Vector2(_rng.randfn(0.0, 1.0), _rng.randfn(0.0, 1.0)) * GUN_SPREAD * sqrt(dt) * 2.0
	if best != _gun_side:
		_aim_err = Vector2(_rng.randfn(0.0, 2.5), _rng.randfn(0.0, 2.5)) * GUN_SPREAD
	_gun_side = best
	var side_v := best_dir.cross(Vector3.UP).normalized()
	var up_v := side_v.cross(best_dir).normalized()
	var aimed := (best_dir + side_v * _aim_err.x + up_v * _aim_err.y).normalized()
	var gun: DoorGunner = guns.guns[best]
	var on := gun.slew_to(aimed, dt, GUN_SLEW) and gun.barrel_dir().angle_to(aimed) < 0.05
	guns.sight_side = best
	# bursts of 1-2 s with short pauses
	if on and _gun_cd <= 0.0:
		guns.sight_trigger = true
		if _rng.randf() < dt / 1.6:
			_gun_cd = _rng.randf_range(0.8, 2.0)
	else:
		guns.sight_trigger = false
	if guns.sight_trigger:
		_shot_sound_t -= dt
		if _shot_sound_t <= 0.0:
			_shot_sound_t = 0.11
			wing.gun_sound(gun.muzzle_point())


func _guns_off() -> void:
	if heli and heli.guns:
		heli.guns.sight_trigger = false


## Where its fights are tied to: it never chases a target more than LEASH from here.
func leash_center(wing: EnemyAirWing) -> Vector3:
	return wing.capital_point(capital)


## The kind of aircraft, for messages ("MI-8", "MI-2", "HUEY").
func short_name() -> String:
	if heli.def.id.begins_with("uh1"):
		return "HUEY"
	return "MI-2" if heli.def.id == "mi2" else "MI-8"


func _facing(p: Vector3) -> float:
	var f := _flat(-heli.fm.basis.z).normalized()
	var to := _flat(p - heli.fm.pos).normalized()
	return absf(f.angle_to(to))


static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
