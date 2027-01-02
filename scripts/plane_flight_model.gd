class_name PlaneFlightModel
extends HeliFlightModel
## Engine-independent flight model of an aeroplane (plain math, no scene nodes): the C-130H's propellers, and
## with `jet` the A-10's fans. It has the same inputs, state, damage hooks and crash physics as the helicopter model, so
## everything that reads or flies a Helicopter works with it:
##   collective  the power levers: 0 flight idle in the air; on the ground 0 is reverse and brakes
##   cyclic      the yoke: forward/back and left/right; on the ground left/right steers the nose wheel too
##   pedals      the rudder, and the nose wheel on the ground
##   rpm         the propellers' speed (they hold 100 % at any power)
##
## Lift and drag come from the wing's angle of attack and the airspeed, so it has to roll to take off, it
## stalls when it gets too slow or is pulled too hard, and the flaps make both speeds lower.
##
## ASSIST ON: the yoke sets how steeply it climbs or descends and how far it banks; let go, it flies level
## and straight. The wing is kept just short of the stall. AGILE: the same, steeper. ASSIST OFF: the yoke
## moves the elevator and the ailerons, and nothing stops a stall.
##
## With `free_roll` (a jet with the player at the stick) it goes all the way round. ASSIST ON: the yoke right at its left
## or right end rolls it for as long as it is held there; let go, it takes the shortest way back to level wings.
## AGILE: fly-by-wire for aerobatics. The yoke sets how fast it rolls and how hard it pulls, it stays where it
## is put, loops and rolls are free, and the wing is still kept short of the stall.

const RHO := 1.225
const ROLL_AT := 0.9                 # the share of the yoke's way that is for banking; past it the jet rolls round
const ROLL_LET_GO := 0.6
const ROLL_HOLD := 0.2               # s
const ROLL_ROUND := 1.25             # how much quicker than its banking it goes round
const ROLL_FLOOR := 45.0             # m over the ground: lower than this it only banks

# The wing and the airframe (C-130H).
var wing_area := 162.1
var span := 40.4
var lift_slope := 5.2                # per radian
var cl0 := 0.40                      # lift coefficient at zero angle of attack, flaps up
var cl_max := 1.65
var flap_cl0 := 1.0                 # what full flaps add
var flap_cl_max := 1.1
var cd0 := 0.030
var gear_cd := 0.022
var flap_cd := 0.058
var oswald := 0.8
var power_w := 13.4e6                # four engines at take-off power
var prop_efficiency := 0.84
var static_thrust := 192000.0        # N, standing still
var reverse_thrust := 75000.0
var wheelbase := 9.6                 # nose wheel to the middle of the main wheels, m
var main_z := 1.16                   # the rearmost main wheel, behind the origin
var wing_y := 4.2                    # the wing's height over the wheels
var tail_strike := deg_to_rad(9.5)   # nose-up on the wheels before the tail touches
var climb_angle := 12.0              # degrees, full yoke in ASSIST ON
var agile_climb_angle := 20.0
var pull_g := 0.9                    # how hard ASSIST pulls to get to that angle, g on top of the 1 g
var roll_gain := 1.5                 # how eagerly ASSIST rolls to the bank asked for, 1/s: the larger, the sooner it is there
var climb_gain := 1.0                # and how eagerly it takes up the climb angle
var max_g := 6.5                     # AGILE with free_roll: what the whole yoke pulls, as far as the wing gives it
var push_g := 0.8                    # how hard it pushes over to level off or go down, g under the 1 g
var flap_seconds := 6.0
var flap_limits_kt := [180.0, 145.0]      # above these the flaps can't go past half, past full
var jet := false                     # turbofans: they push from idle on, less the faster it flies
var jet_lapse := 0.0021              # share of the thrust lost for each m/s
## Fighters: thrust without the afterburner, N (static_thrust is with it); 0 = it has none. The burner lights past
## MIL on the lever.
var mil_thrust := 0.0
const MIL := 0.75
var wave_at := 9.0                   # Mach number where shock waves begin to cost drag; 9 = never gets there
var wave_cd := 0.03                  # what they have added at Mach 1.1
var store_cd := 0.0                  # the part of cd0 that the weapons hang into the wind
var max_g_clean := 0.0               # max_g once they are gone; 0 = the same
## The fighters' own curves, [[Mach, value], ...] (AircraftDef, checked by tools/plane_probe.gd -- figures); empty = the
## plain numbers above.
var lift_at: Array = []              # the most lift the wing gives, flaps up
var g_at: Array = []                 # the most g its structure takes at `g_mass` kg: at Mach 1 some take less
var g_mass := 0.0                    # heavier than that it takes less, in proportion
var induced := 0.0                   # drag for lift: cd = induced * cl^2; 0 = from the span and oswald
var induced_swept := 0.0             # the same with the wings right back
var loose_from := 0.6                # from this lift on the flow comes loose from the wing, and the drag climbs steeply
var loose_cd := 0.35
var limiter := false                 # fly-by-wire (F-16C): never past the wing's or the structure's limit, ASSIST or not
var swept_span := 0.0                # swinging wings right back; 0 = they don't swing
var swept_wave_at := 0.95
var control_speed := 75.0            # m/s from which the ailerons give the full roll rate and the tail its full grip
var lever_lag := 1.6                 # how fast the engines follow the power levers, 1/s
var air_brake_cd := 0.0              # speed brakes wide open; 0 = it has none
var air_brake_seconds := 2.2
var air_brake_dump := 0.0            # lift coefficient they spoil with the wheels on the ground
var wheel_brakes := 0.42             # what the tyres hold of the weight on them
# What the pilot is told, knots.
var glide_kt := 130.0
var engine_out_kt := 110.0
var gear_kt := 170.0                 # below it, low down: the wheels should be out; 20 faster: they should be in

# Inputs beside the helicopter's.
var flap_target := 0.0               # 0 up, 0.5 take-off, 1 landing
var park_brake := false              # set in the cockpit (FullPit): the wheels hold at any power
var toe_brakes := false              # a wheel brake pedal is held
var air_brake_target := 0.0
var ramp := 0.0                      # how far the cargo ramp is open: drag
## Metres: the lost engines' share of the power times how far right of the middle they sit (damage).
var thrust_offset := 0.0
## The brake parachute (DragChute): its drag coefficient times its area, m2. 0 = none out.
var chute_cds := 0.0
var pilot_g := INF                   # the most g the pilot pulls now (PilotG): less when he is worn out

# State.
var mach := 0.0
var sweep := 0.0                     # 0 forward, 1 right back
var stores_left := 1.0               # share of the weapons still hanging there
var flap := 0.0
var gear := 1.0                      # 1 down, 0 up (drag)
var air_brake := 0.0                 # 1 = wide open
var alpha := 0.0                     # angle of attack, rad
var beta := 0.0                      # sideslip, rad: + when the air comes from the right
var stalled := false
var stall_margin := 1.0              # 0 at the stall, 1 far from it
var reversing := false
var braking := false
var touchdown_fpm := 0.0             # how hard the last landing was
var thrust_now := 0.0
var buffet := 0.0                    # 0..1, how the airframe shakes: the wing near its limit, at speed
var over_g := 0.0                    # g past what the structure takes, now
var hard_turn := 0.0                 # ASSIST ON: 0..1, how much of a hard turn is asked for
var _thr := 0.0
var _nose := 0.0                     # nose-up on the wheels
var free_roll := false               # set by the helicopter node when the player flies a jet
var rolling := 0                     # ASSIST ON: -1 left, 1 right, while it goes round
var _roll_wish := 0.0                # s the yoke has been at its end
var _hit_level := false              # the last contact was the belly coming down flat on the ground
var _wing_drop := 1.0


func configure(d: Dictionary) -> void:
	super.configure(d)
	for k: String in d.get("plane", {}):
		set(k, d["plane"][k])
	contact_scale = maxf(1.0, mass / 13000.0)
	belly_drop = d.get("belly_drop", 0.6)
	gear_limits = d.get("gear_limits", [2.7, 5.0, 8.0])


func reset(at: Vector3, heading := 0.0) -> void:
	super.reset(at, heading)
	flap = 0.0
	flap_target = 0.0
	park_brake = false
	toe_brakes = false
	air_brake = 0.0
	air_brake_target = 0.0
	load_g = 1.0
	gear = 1.0
	alpha = 0.0
	beta = 0.0
	stalled = false
	stall_margin = 1.0
	buffet = 0.0
	over_g = 0.0
	hard_turn = 0.0
	pilot_g = INF
	reversing = false
	braking = false
	thrust_offset = 0.0
	chute_cds = 0.0
	_thr = 0.0
	_nose = 0.0
	rolling = 0
	_roll_wish = 0.0


## In the air already: `speed` m/s along the heading, level, engines running (AI aircraft, tests).
func start_flying(at: Vector3, heading: float, speed: float) -> void:
	reset(at, heading)
	on_ground = false
	vel = -basis.z * speed
	engine_on = true
	rpm = 1.0
	collective = 0.4
	_thr = 0.4


func step(dt: float) -> void:
	_t += dt
	_prev_pos = pos
	_prev_basis = basis
	_gather_near(dt)
	_propellers(dt)
	# on the runway with the levers back they open by themselves to help the wheels
	var brake_to := maxf(air_brake_target, 1.0 if on_ground and braking and vel.length() > 12.0 else 0.0) if air_brake_cd > 0.0 else 0.0
	air_brake = move_toward(air_brake, brake_to, dt / air_brake_seconds)
	flap = move_toward(flap, minf(flap_target, _flap_room()), dt / flap_seconds)
	var air := vel - _wind_at(dt)
	mach = air.length() / (340.3 * sqrt(maxf(1.0 - 0.0000225577 * maxf(pos.y, 0.0), 0.75)))
	if swept_span > 0.0:
		sweep = move_toward(sweep, sweep_wanted(air.length() * KT, flap, gear, load_g), dt / 7.0)
	if tumbling:
		_wreck_step(dt, air)
	elif on_ground:
		_roll(dt, air)
	else:
		_fly(dt, air)
	_check_flooded()


## Bank to the right; with `free_roll` all the way round: 180 is upside down. (The computer's pilots never go past 90
## and are tuned to the plain angle of the wings.)
func bank_deg() -> float:
	if not free_roll:
		return super.bank_deg()
	return rad_to_deg(atan2(-basis.x.y, basis.y.y))


## ASSIST ON: does the yoke ask for a whole roll? Not near the ground, slow or with the wheels out.
func _watch_roll(dt: float) -> void:
	var x := cyclic.x
	if rolling != 0:
		if x * rolling < ROLL_LET_GO:
			rolling = 0
		return
	var may := free_roll and assist and not agile and gear < 0.5 and not stalled and vel.length() > 1.25 * stall_speed() \
			and pos.y - float(ground_height.call(pos)) > ROLL_FLOOR and hard_turn < 0.2 and -cyclic.y < 0.35
	_roll_wish = _roll_wish + dt if may and absf(x) > ROLL_AT + 0.03 else 0.0
	if _roll_wish > ROLL_HOLD:
		rolling = int(signf(x))
		_roll_wish = 0.0


## Wings that swing: forward to land, take off and turn slowly, back at speed.
## Never further back than half way in a hard turn: that is where they carry best at speed.
static func sweep_wanted(kt: float, flaps: float, wheels: float, g := 1.0) -> float:
	return 0.0 if flaps > 0.02 or wheels > 0.5 else 0.5 * smoothstep(300.0, 380.0, kt) + 0.5 * smoothstep(480.0, 580.0, kt) * (1.0 - smoothstep(2.0, 3.0, g))


## The value at `x` of a curve [[x, y], ...].
static func curve(c: Array, x: float) -> float:
	if x <= float(c[0][0]):
		return c[0][1]
	for i in range(1, c.size()):
		if x < float(c[i][0]):
			return lerpf(c[i - 1][1], c[i][1], (x - float(c[i - 1][0])) / (float(c[i][0]) - float(c[i - 1][0])))
	return c[-1][1]


## The most g the structure takes now: by what still hangs under it, its weight and the Mach number.
func g_limit() -> float:
	var most := lerpf(max_g_clean, max_g, clampf((stores_left - 0.2) / 0.6, 0.0, 1.0)) if max_g_clean > 0.0 else max_g
	if not g_at.is_empty():
		most = minf(most, curve(g_at, mach) * (minf(g_mass / mass, 1.25) if g_mass > 0.0 else 1.0))
	return most


## The g the wing gives now, at the speed it flies and up to the edge of the stall.
func g_wing(air_speed: float) -> float:
	return _cl_max_now() * 0.5 * _density() * air_speed * air_speed * wing_area / (mass * G)


## How far the flaps can stay out at this speed.
func _flap_room() -> float:
	var kt := airspeed_kt()
	if kt > float(flap_limits_kt[0]) + 8.0:
		return 0.0
	return 0.5 if kt > float(flap_limits_kt[1]) + 8.0 else 1.0


func _propellers(dt: float) -> void:
	var power := power_available if engine_on and not crashed else 0.0
	if power > 0.0:
		rpm = minf(minf(governor, 1.0), rpm + dt / spool_up_time)
	else:
		rpm = maxf(0.0, rpm - dt / spool_down_time)
	_thr = lerpf(_thr, clampf(collective, 0.0, 1.0), 1.0 - exp(-dt * lever_lag))


func _density() -> float:
	return RHO * exp(-maxf(pos.y, 0.0) / 9200.0)


## Newtons along the nose at airspeed v (the levers as they act now).
func _thrust(v: float) -> float:
	var turn := smoothstep(0.3, 0.95, rpm)
	var power := power_available if engine_on and not crashed else 0.0
	if jet and mil_thrust > 0.0:
		# in the aircraft a sixth of the test bench thrust is lost standing still. The air rammed in brings it
		# back with speed, and to the afterburner more than that (F110 in an F-14: 104 kN standing, 134 at Mach 0.9)
		var thin := _density() / RHO
		var m := minf(mach, 1.5)
		var mil := mil_thrust * (0.86 - 0.12 * m + 0.16 * m * m) * pow(thin, 0.8)
		var burn := static_thrust * (0.84 + 0.10 * m + 0.20 * m * m) * pow(thin, 0.85)
		var give := lerpf(0.05, 1.0, _thr / MIL) * mil if _thr < MIL else lerpf(mil, burn, (_thr - MIL) / (1.0 - MIL))
		return give * turn * power - 0.5 * _density() * v * v * 0.35 * (1.0 - minf(power, 1.0))
	if jet:
		var push := static_thrust * lerpf(0.06, 1.0, _thr) * turn * power * maxf(1.0 - jet_lapse * v, 0.3)
		return push * _density() / RHO - 0.5 * _density() * v * v * 0.35 * (1.0 - minf(power, 1.0))
	if on_ground and reversing:
		return -reverse_thrust * power * turn * smoothstep(1.0, 12.0, v)
	var idle := 0.05 if on_ground else 0.02
	var lever := lerpf(idle, 1.0, _thr) * turn * power
	var at_speed := power_w * prop_efficiency * lever / maxf(v, 1.0)
	var standing := static_thrust * lever
	# the propeller goes from what it can grip standing to what the engine can drive at speed
	var t := pow(pow(standing, -4.0) + pow(at_speed, -4.0), -0.25) if lever > 0.001 else 0.0
	# idling or stopped propellers drag
	return t * sqrt(_density() / RHO) - 0.5 * _density() * v * v * (2.2 * (1.0 - minf(_thr * 4.0, 1.0)) + 1.5 * (1.0 - minf(power, 1.0)))


func _cl0_now() -> float:
	return cl0 + flap_cl0 * flap - (air_brake_dump * air_brake if on_ground else 0.0)


func _cl_max_now() -> float:
	# shock waves on top of the wing break the flow away sooner; a swept wing lifts less
	var clean := cl_max * (1.0 - 0.35 * smoothstep(0.5, 1.0, mach)) if jet else cl_max
	if not lift_at.is_empty():
		clean = curve(lift_at, mach)
	return (clean * (1.0 - 0.25 * sweep) + flap_cl_max * flap + 0.2 * _thr * flap) * rotor_thrust_scale


## How steeply the lift grows with the angle of attack: more near the speed of sound (Prandtl and Glauert), less swept.
func _slope() -> float:
	var s := lift_slope * (1.0 - 0.3 * sweep)
	return s / sqrt(1.0 - 0.6 * minf(mach, 0.9) * minf(mach, 0.9)) if jet else s


## The angle of attack at which the wing stalls now, rad.
func stall_alpha() -> float:
	return maxf((_cl_max_now() - _cl0_now()) / _slope(), 0.02)


## The stalling speed in level flight with this weight and these flaps, m/s.
func stall_speed() -> float:
	return sqrt(2.0 * mass * G / (_density() * wing_area * maxf(_cl_max_now(), 0.1)))


## Lift and drag coefficients at angle of attack `a`.
func _coefficients(a: float) -> Vector2:
	var top := stall_alpha()
	var slope := _slope()
	var cl := _cl0_now() + slope * a
	var broken := 0.0
	if a > top:
		broken = smoothstep(0.0, 0.12, a - top)
		cl = lerpf(_cl_max_now(), 0.95 * sin(2.0 * a), broken)
	elif cl < -0.9:
		broken = smoothstep(0.0, 0.15, -(cl + 0.9) / slope)
		cl = lerpf(-0.9, 0.95 * sin(2.0 * a), broken)
	# close to the ground the wing drags less
	var h := clampf((pos.y - float(ground_height.call(pos)) + wing_y) * 16.0 / span, 0.2, 100.0)
	var ground := h * h / (1.0 + h * h)
	var wide := lerpf(span, swept_span, sweep) if swept_span > 0.0 else span
	var cd := cd0 - store_cd * (1.0 - stores_left) + _wave_drag(cl) + gear_cd * gear + flap_cd * pow(flap, 1.4) + 0.012 * ramp + air_brake_cd * air_brake \
		+ ground * cl * cl * (lerpf(induced, induced_swept if induced_swept > 0.0 else induced, sweep) if induced > 0.0 else 1.0 / (PI * oswald * wide * wide / wing_area)) + 1.5 * broken * sin(a) * sin(a)
	return Vector2(cl, cd)


## Drag of the shock waves, and of the flow coming loose from the wing before it stalls.
func _wave_drag(cl: float) -> float:
	if not jet:
		return 0.0
	var from := lerpf(wave_at, swept_wave_at, sweep) - 0.05 * absf(cl)      # a hard turn brings them on sooner
	if not lift_at.is_empty():
		# flaps keep the flow on the wing for longer
		return wave_cd * smoothstep(from, 1.1, mach) + loose_cd * pow(maxf(absf(cl) - loose_from - (flap_cl0 + 0.3) * flap, 0.0), 1.5)
	var loose := maxf(absf(cl) - 0.6 * cl_max, 0.0)
	return wave_cd * smoothstep(from, 1.1, mach) + 0.25 * loose * loose


## Everything the air and the propellers do, N (world), and the angles that go with it.
func _air_force(air: Vector3) -> Vector3:
	var vb := basis.inverse() * air
	var v := air.length()
	var push := -basis.z * _thrust(maxf(-vb.z, 0.0))
	thrust_now = push.dot(-basis.z)
	if v < 1.0:
		alpha = 0.0
		beta = 0.0
		stalled = false
		stall_margin = 1.0
		return push
	alpha = atan2(-vb.y, maxf(-vb.z, 0.01))
	beta = asin(clampf(vb.x / v, -1.0, 1.0))
	var c := _coefficients(alpha)
	var top := stall_alpha()
	stalled = not on_ground and alpha > top
	stall_margin = clampf((top - alpha) / 0.12, 0.0, 1.0)
	var qs := 0.5 * _density() * v * v * wing_area
	buffet = smoothstep(0.72, 1.0, alpha / top) * smoothstep(70.0, 150.0, v) if jet and not on_ground else 0.0
	var along := air / v
	var up := basis.x.cross(along).normalized()
	return push + up * c.x * qs - along * (c.y * qs + 0.5 * _density() * v * v * chute_cds) - basis.x * qs * 0.9 * sin(beta)


# --- in the air ------------------------------------------------------------------------------------
func _fly(dt: float, air: Vector3) -> void:
	var force := _air_force(air)
	var lift_acc := (force + basis.z * thrust_now).dot(basis.y) / mass
	load_g = lerpf(load_g, force.dot(basis.y) / mass / G, 1.0 - exp(-dt * 8.0))
	over_g = maxf(load_g - g_limit(), 0.0) if jet else 0.0
	vel += (force + ext_force) / mass * dt + Vector3.DOWN * G * dt
	_turn(dt, air, lift_acc)
	_rotate(dt)
	pos += vel * dt
	if _sweep_obstacles():
		return
	var hit := _first_contact(0)
	if hit < 0:
		return
	var part: String = CONTACTS[hit][1]
	var n: Vector3 = _hit_probe[1]
	var across := absf(vel.dot(basis.x))
	if part == "gear" and _hit_probe[2] == "ground" and not _on_belly() and n.y > cos(deg_to_rad(12.0)) \
			and absf(bank_deg()) < 12.0 and pitch_deg() > -4.0 and across < 9.0:
		_touch_down(n)
	else:
		_start_tumbling(part, _hit_probe)


## The wheels meet the ground: from here it rolls.
func _touch_down(n: Vector3) -> void:
	var down := -minf(vel.dot(n), 0.0)
	touchdown_fpm = down * FT * 60.0
	_classify_hit("gear", down)
	if crashed:
		_start_tumbling("")
		return
	on_ground = true
	vel += n * down
	_nose = clampf(deg_to_rad(pitch_deg()) - _slope_ahead(n), 0.0, tail_strike)
	ang_vel = Vector3.ZERO
	pos.y = _solid_h(pos) + _tail_down_lift()


## The turning: what the yoke and the pedals ask for, as far as the air over the tail allows.
func _turn(dt: float, air: Vector3, lift_acc: float) -> void:
	var v := maxf(air.length(), 5.0)
	var grip := clampf(v * v / (55.0 * 55.0), 0.0, 1.0)
	var control := grip * control_authority
	var bank := deg_to_rad(bank_deg())
	var pitch := deg_to_rad(pitch_deg())
	var path := asin(clampf(air.y / v, -1.0, 1.0))
	var qs := 0.5 * _density() * v * v * wing_area
	var top := stall_alpha()
	# the angle of attack the elevator holds
	var want: float
	# ASSIST ON: over to one side and back at the same time is a hard turn, as hard as the yoke comes back
	var hard := 0.0
	if free_roll and assist and not agile and gear < 0.5 and rolling == 0:
		hard = smoothstep(0.3, 0.6, absf(cyclic.x)) * smoothstep(0.15, 0.68, -cyclic.y)
	hard_turn = move_toward(hard_turn, hard, dt * 4.0)
	var turn_g := clampf(minf(minf(g_limit(), pilot_g), _slope() * (top * 0.93) * qs / (mass * G) + _cl0_now() * qs / (mass * G)), 1.0, 20.0) * lerpf(0.45, 1.0, hard_turn)
	turn_g = maxf(turn_g, 1.05)
	_watch_roll(dt)
	var fbw := free_roll and assist and agile
	if fbw:
		var pull := -cyclic.y
		var limit := maxf(minf(g_limit(), pilot_g), 1.5)
		var g_load := minf(cos(path) * cos(bank) + pull * (limit - 1.0 if pull > 0.0 else 2.5), limit)
		want = clampf((g_load * mass * G / qs - _cl0_now()) / _slope(), -0.12, top * 0.95)
	elif assist:
		var aim := -cyclic.y * deg_to_rad(agile_climb_angle if agile else climb_angle)
		var g_load := cos(path) / maxf(cos(bank), 0.45) + clampf(climb_gain * v * (aim - path) / G, -push_g, pull_g)
		if free_roll and cos(bank) < 0.35:
			# on its side or its back: pull or push so that the path stays where it is, as far as that goes
			var up_g := cos(path) + clampf(climb_gain * v * (aim - path) / G, -1.0, 1.0)
			g_load = lerpf(up_g * cos(bank), g_load, clampf(cos(bank) / 0.35, 0.0, 1.0))
		# once it lies on its side it pulls: the bank holds the height then
		g_load = lerpf(g_load, turn_g, hard_turn * smoothstep(0.5, 0.9, absf(bank)))
		want = (g_load * mass * G / qs - _cl0_now()) / _slope()
		want = clampf(want, -0.10, top * lerpf(0.86, 0.94, hard_turn))
		if pos.y - float(ground_height.call(pos)) < 6.0:
			want = minf(want, tail_strike - deg_to_rad(1.0) - path)       # mind the tail in the flare
	else:
		want = (cos(path) * mass * G / qs - _cl0_now()) / _slope()
		want = clampf(want, -0.08, top * 0.92) - cyclic.y * 0.17
		if jet:
			# a strong man pulls it a good deal past what it is built for; the F-16's computer does not let him
			var most_g := g_limit() * (1.0 if limiter else 1.35)
			most_g = minf(most_g, pilot_g)
			want = clampf(want, (-3.0 * mass * G / qs - _cl0_now()) / _slope(), (most_g * mass * G / qs - _cl0_now()) / _slope())
		want = clampf(want, -0.14, top * 0.97 if limiter else top + 0.10)
	if tail_off:
		want = -0.35                     # nothing holds the nose up any more
		control = maxf(control, 0.3)
	# the nose follows the flight path round, and the tail pulls it to that angle
	var target := Vector3.ZERO
	target.x = (lift_acc - G * cos(path) * cos(bank)) / v * grip + (want - alpha) * 2.4 * control - (1.0 - grip) * 0.25
	target.x = clampf(target.x, -pitch_rate, pitch_rate)
	# ailerons
	var roll: float
	if fbw:
		roll = cyclic.x * roll_rate * ROLL_ROUND
	elif rolling != 0:
		roll = rolling * roll_rate * ROLL_ROUND
	elif assist:
		var full := deg_to_rad(assist_bank_limit())
		if not agile:
			# no steeper than the wing can carry it round without losing height
			var most := (_cl0_now() + _slope() * top * 0.80) * qs / (mass * G)
			full = minf(full, maxf(acos(clampf(1.0 / maxf(most, 1.0), 0.0, 1.0)), deg_to_rad(15.0)))
		var asked := clampf(cyclic.x / ROLL_AT, -1.0, 1.0) if free_roll else cyclic.x
		var lean := asked * full
		if hard_turn > 0.0:
			var level := acos(clampf((cos(path) - clampf(climb_gain * v * path / G, -2.0, 2.0)) / turn_g, -0.2, 0.9))
			lean = lerpf(lean, signf(cyclic.x) * level, hard_turn)
		roll = clampf(wrapf(lean - bank, -PI, PI) * roll_gain, -roll_rate, roll_rate)
	else:
		roll = cyclic.x * roll_rate
	# ailerons turn it a set angle for each metre flown, so slower flight rolls slower; close to the stall they
	# lose their grip, and very fast the wing twists against them
	var bite := clampf(v / control_speed, 0.0, 1.0) * (1.0 - 0.5 * smoothstep(0.5, 1.0, alpha / top)) * (1.0 - 0.3 * smoothstep(260.0, 380.0, v))
	target.z = -roll * control * (bite if absf(roll) > roll_rate * 0.3 else 1.0)
	# rudder and fin: the nose turns into the air and round the turn
	var rudder := jammed_pedals if pedals_jammed else pedals * yaw_authority
	var fin := 0.25 if tail_off else 1.0
	target.y = -G * sin(bank) * cos(pitch) / v * grip - (beta + rudder * 0.2) * 1.8 * grip * fin
	# engines lost on one side: the nose swings to them; ASSIST holds most of it with the rudder
	var swing := -thrust_now * thrust_offset / maxf(qs * span * 0.12, 1.0)
	target.y += clampf(swing, -0.6, 0.6) * 1.8 * grip * (0.3 if assist and yaw_authority > 0.5 else 1.0)
	if stalled:
		# the wing drops to one side and the whole aircraft shakes
		if _wing_drop == 0.0:
			_wing_drop = 1.0 if sin(_t * 7.3) > 0.0 else -1.0
		var deep := clampf((alpha - top) / 0.12, 0.0, 1.0)
		target.z += _wing_drop * 0.55 * deep
		target.x -= 0.22 * deep
		target += Vector3(sin(_t * 41.0), 0.0, sin(_t * 33.0)) * 0.12 * deep
	else:
		_wing_drop = 0.0
	if turbulence > 0.0:
		var t := _gust_t
		target += Vector3(sin(t * 1.7) + 0.4 * sin(t * 3.9), 0.3 * sin(t * 1.1 + 2.0), sin(t * 2.0 + 1.5) + 0.4 * sin(t * 4.6)) \
			* 0.012 * minf(turbulence, 1.8) * gust_response
	if control_noise > 0.0:
		_noise_t += dt
		var t2 := _noise_t
		target += Vector3(sin(t2 * 2.3), 0.4 * sin(t2 * 1.7 + 1.0), sin(t2 * 3.1 + 2.0)) * control_noise * 0.25
	# the tail damps and steers in proportion to the air going over it
	var quick := response * clampf(_density() / RHO * v / control_speed, 0.4, 1.3)
	var follow := ang_vel.lerp(target, 1.0 - exp(-dt * quick * control_lag))
	var most := max_ang_accel * dt
	ang_vel += (follow - ang_vel).clamp(-most, most)


# --- on the wheels -----------------------------------------------------------------------------------
func _slope_ahead(n: Vector3) -> float:
	var f := -basis.z
	f.y = 0.0
	f = f.normalized() if f.length() > 0.01 else Vector3.FORWARD
	return asin(clampf(f.slide(n).normalized().y, -1.0, 1.0))


## Nose up, it stands on the rear main wheels: the origin goes up by this much.
func _tail_down_lift() -> float:
	return main_z * sin(maxf(_nose, 0.0))


## The speed at which to lift the nose, m/s.
func rotate_speed() -> float:
	return 1.02 * stall_speed()


func _roll(dt: float, air: Vector3) -> void:
	var gh := _solid_h(pos)
	var n := _ground_normal()
	if _on_belly():
		_start_tumbling("")
		return
	var flat := Vector3(-basis.z.x, 0.0, -basis.z.z).normalized()
	var fwd := flat.slide(n).normalized()
	var side := fwd.cross(n).normalized()
	var ahead := vel.dot(fwd)
	# levers right back: reverse and brakes until it stands still, then the brakes hold it
	braking = collective < 0.04 or park_brake or toe_brakes
	if collective >= 0.04 or ahead < 2.5 or reverse_thrust <= 0.0:
		reversing = false
	elif rpm > 0.6 and ahead > 6.0:
		reversing = true
	var force := _air_force(air)
	load_g = 1.0
	# --- nose wheel up or down
	var speed_air := maxf((basis.inverse() * air).z * -1.0, 0.0)
	var elevator := smoothstep(0.62, 0.92, speed_air / maxf(rotate_speed(), 1.0)) * control_authority
	var want_nose := clampf(-cyclic.y * 1.3, 0.0, 1.0) * tail_strike * 0.95 * elevator
	_nose = move_toward(_nose, want_nose, dt * deg_to_rad(6.0 if want_nose > _nose else 3.0))
	# --- does it still weigh on the wheels
	var up_acc := force.dot(n) / mass - G * n.y
	if up_acc > 0.0 and speed_air > 20.0:
		on_ground = false
		vel += n * maxf(up_acc, 0.3) * dt
		pos.y += 0.02
		ang_vel = Vector3.ZERO
		return
	var press := -up_acc * mass
	# --- along
	var acc := force.dot(fwd) / mass - G * fwd.y
	var rub := (0.025 + (wheel_brakes if braking else 0.0)) * press / mass
	ahead += acc * dt
	ahead = move_toward(ahead, 0.0, rub * dt)
	# --- the tyres hold it sideways; the nose wheel and the rudder steer it
	var slip := vel.dot(side)
	slip = move_toward(slip, 0.0, 0.6 * press / mass * dt)
	slip *= exp(-dt * 3.0)
	var steer := pedals * yaw_authority
	var most := 3.2 / maxf(absf(ahead), 3.0)               # what the tyres hold, rad/s
	var turn := clampf(ahead * tan(steer * deg_to_rad(58.0)) / wheelbase, -most, most)
	# tilting left and right (the yoke) steers as well: a share of the tightest turn at this speed
	var tightest := minf(most * 0.8, absf(ahead) * tan(deg_to_rad(50.0)) / wheelbase)
	var yoke := clampf(cyclic.x * lerpf(2.5, 1.0, smoothstep(10.0, 40.0, absf(ahead))), -1.0, 1.0)
	turn = clampf(turn + yoke * tightest * signf(ahead) * yaw_authority, -most, most)
	var swing := -thrust_now * thrust_offset / 4.0e7 * smoothstep(3.0, 20.0, absf(ahead))
	ang_vel = Vector3(0.0, lerpf(ang_vel.y, -turn + swing, 1.0 - exp(-dt * 4.0)), 0.0)
	flat = flat.rotated(Vector3.UP, ang_vel.y * dt)
	vel = fwd * ahead + side * slip
	pos += vel * dt
	# --- sit on the ground: settle to its slope, the nose as high as the elevator holds it
	var f2 := flat.slide(n).normalized()
	var b := Basis(f2.cross(n).normalized(), n, -f2) * Basis(Vector3.RIGHT, _nose)
	basis = Basis(basis.get_rotation_quaternion().slerp(b.get_rotation_quaternion(), 1.0 - exp(-dt * 14.0))).orthonormalized()
	var rest := _solid_h(pos) + _tail_down_lift()
	var fall := (rest - pos.y) / dt - vel.y
	if fall < -2.5 and absf(ahead) > 25.0 and rest < pos.y - 0.05:
		on_ground = false                       # the ground drops away from under it
		return
	pos.y = rest
	if absf(gh - _solid_h(pos)) > 0.6 or n.y < cos(deg_to_rad(14.0)):
		_start_tumbling("")                     # over an edge or into a bank
		return
	if _sweep_obstacles():
		return
	var touch := _first_contact(GEAR_COUNT)
	if touch >= 0 and _hit_probe[2] != "ground":
		_start_tumbling(CONTACTS[touch][1], _hit_probe)


# --- off its wheels ------------------------------------------------------------------------------------
func _wreck_step(dt: float, air: Vector3) -> void:
	var force := _air_force(air)
	if crashed:
		force = -air * air.length() * 0.5 * RHO * wing_area * 0.12
	vel += (force + ext_force) / mass * dt + Vector3.DOWN * G * dt
	_rigid_step(dt)
	_leave_tumbling(dt)


## Lying on its belly at rest it counts as landed; a wreck stays where it is.
func _leave_tumbling(dt: float) -> void:
	super._leave_tumbling(dt)
	if tumbling and on_ground and not crashed and _on_belly() and vel.length() < 1.5 and basis.y.y > 0.9:
		_impact("BELLY LANDING", 1, "gear", 0.0, false)
		_crash("Wheels-up landing: everyone walks away")


## Coming down flat on its belly it slides: only the speed into the ground counts, not the speed along it.
func _hit_part(part: String, surface: String, n: Vector3) -> String:
	_hit_level = surface == "ground" and n.y > 0.95 and basis.y.dot(n) > 0.96
	return super._hit_part(part, surface, n)


func _hit_speed(part: String, vn: float, vt: float) -> float:
	if _hit_level and part in ["fuselage", "tail"]:
		return maxf(-vn, 0.0)
	return super._hit_speed(part, vn, vt)


## Propellers instead of rotors: they are part of the contact points.
func _rotor_strikes() -> void:
	pass


## No stabilator like a helicopter's.
func stabilator_deg() -> float:
	return 0.0
