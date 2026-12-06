class_name HeliFlightModel
extends RefCounted
## Engine-independent helicopter flight model (plain math, no scene nodes), so it ports
## to Unity or another engine later as-is.
##
## Axes follow Godot: -Z is forward (the nose), +Y is up, +X is right. Units are SI.
## The model's origin sits on the wheel contact plane, so "on the ground" is pos.y == ground.

const G := 9.81
const KT := 1.94384        # m/s -> knots
const FT := 3.28084        # m -> feet

# Airframe, loosely after a UH-60 at a light combat weight, tuned for a phone.
var mass := 7500.0
var max_thrust_ratio := 2.0          # full collective at full RPM lifts 2 g, so hover is about half collective
var spool_up_time := 9.0             # seconds from rest to full rotor RPM
var spool_down_time := 16.0
var pitch_rate := 1.0                # rad/s at full cyclic
var roll_rate := 1.6
var yaw_rate := 1.1
var response := 3.0                  # how quickly rates follow the stick
var rotor_diameter := 16.4
var thrust_lag := 0.25               # seconds for rotor thrust to follow the collective (blade inertia)
var max_ang_accel := Vector3(2.2, 1.6, 3.5)   # rad/s^2 the rotor can produce in pitch, yaw, roll
var flapback := 0.010                # nose-up tendency per m/s of forward speed (rad/s)
var torque_kick := 0.6               # rad/s of left yaw per unit of collective above the hover setting
var vrs_loss := 0.35                 # thrust lost at the heart of the vortex ring state
var turbulence := 1.0                # 0 = still air
var wind := Vector3(3.0, 0.0, -1.5)  # steady wind, m/s (world)

# Inputs, written by whoever owns the model (touch controls, keyboard, AI).
var collective := 0.0                # 0 = lever full down, 1 = full up
var cyclic := Vector2.ZERO           # x: +1 right roll, y: +1 forward (nose down)
var pedals := 0.0                    # +1 right pedal (nose right)
var engine_on := false
var assist := true                   # attitude mode with auto-level (off = rate mode)
var max_assist_pitch := 25.0         # degrees of nose-down at full forward stick in assist
var max_assist_bank := 40.0

# State.
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var basis := Basis.IDENTITY
var ang_vel := Vector3.ZERO          # body rates: x pitch (nose up +), y yaw (left +), z roll (left +)
var rpm := 0.0                       # rotor speed, 0..1 of nominal
var on_ground := true
var in_vortex_ring := false          # settling with power: read by the HUD
var crashed := false
var crash_reason := ""

# Damage hooks, written every step by HeliDamageModel (or anything else). Undamaged values are
# the defaults, so the flight model flies exactly as before without a damage model.
var power_available := 1.0           # fraction of full engine power (0 = both engines out)
var rotor_thrust_scale := 1.0        # main rotor lift (damaged blades lift less)
var rotor_brake := 0.0               # extra rotor RPM loss per second (seized transmission)
var yaw_authority := 1.0             # tail rotor effectiveness, scales the pedals
var tail_rotor_lost := false         # nothing opposes the main rotor torque: the nose swings right
var torque_yaw_rate := 2.2           # rad/s of yaw at full power with the tail rotor gone
var control_authority := 1.0         # pitch and roll response (wounded pilot, hydraulics)
var control_noise := 0.0             # uncommanded shaking of the attitude, 0..1
var _noise_t := 0.0
var _thrust_frac := 0.0              # lagged collective actually acting on the rotor
var _last_collective := 0.0
var _torque_yaw := 0.0
var _gust_t := 0.0
var _heading_hold := INF

## Height of the terrain under a world position. Replace with a real terrain query.
var ground_height: Callable = func(_p: Vector3) -> float: return 0.0


func reset(at: Vector3, heading_deg: float = 0.0) -> void:
	pos = at
	vel = Vector3.ZERO
	ang_vel = Vector3.ZERO
	basis = Basis(Vector3.UP, deg_to_rad(-heading_deg))
	on_ground = true
	crashed = false
	crash_reason = ""
	collective = 0.0
	_thrust_frac = 0.0
	_last_collective = 0.0
	_torque_yaw = 0.0
	_heading_hold = INF
	in_vortex_ring = false
	clear_damage()


## Back to an undamaged aircraft.
func clear_damage() -> void:
	power_available = 1.0
	rotor_thrust_scale = 1.0
	rotor_brake = 0.0
	yaw_authority = 1.0
	tail_rotor_lost = false
	control_authority = 1.0
	control_noise = 0.0


func step(dt: float) -> void:
	if crashed:
		return
	# --- rotor RPM -------------------------------------------------------------------------
	var weight := mass * G
	var gh: float = ground_height.call(pos)
	var height := pos.y - gh
	var vb0 := basis.inverse() * vel
	var power := power_available if engine_on else 0.0
	if power > 0.0:
		# the engines hold full RPM while they have the power for the collective pulled; with
		# one engine out, pulling hard droops the rotor (hover is about half collective)
		var demand := maxf(collective * 1.1, 0.05)
		var hold := minf(1.0, power / demand)
		if rpm < hold:
			rpm = minf(hold, rpm + dt / spool_up_time)
		else:
			rpm = maxf(hold, rpm - dt / 4.0)
	else:
		# unpowered: the rotor slows, faster with the lever up, and air coming up through the
		# disc in a descent keeps it turning (autorotation: lever down, let it sink, flare)
		rpm -= dt * (1.0 / spool_down_time + collective * 0.12)
		if not on_ground:
			rpm += dt * maxf(-vb0.y, 0.0) * 0.009
	rpm = clampf(rpm - rotor_brake * dt, 0.0, 1.05)
	var authority := clampf((rpm - 0.35) / 0.65, 0.0, 1.0)

	# --- thrust ----------------------------------------------------------------------------
	# the blades take a moment to change pitch and the inflow to build: thrust lags the lever
	_thrust_frac = lerpf(_thrust_frac, collective, 1.0 - exp(-dt / thrust_lag))
	var thrust := _thrust_frac * max_thrust_ratio * weight * rpm * rpm * rotor_thrust_scale
	# ground effect: up to +15 % within one rotor diameter of the ground
	var ge := 0.15 * clampf(1.0 - height / rotor_diameter, 0.0, 1.0)
	# translational lift: up to +12 % between about 10 and 25 kt
	var etl := 0.12 * smoothstep(5.0, 13.0, Vector2(vel.x, vel.z).length())
	thrust *= 1.0 + ge + etl
	# vortex ring state: sinking into your own downwash with power on and little forward speed
	# (over about 800 ft/min down, under about 15 kt) the rotor loses lift and shudders
	var air := vel - _wind_at(dt)
	var sink := -air.y
	var horiz := Vector2(air.x, air.z).length()
	var vrs := smoothstep(3.5, 7.0, sink) * (1.0 - smoothstep(5.0, 9.0, horiz)) * smoothstep(0.25, 0.4, _thrust_frac)
	in_vortex_ring = vrs > 0.3 and not on_ground
	thrust *= 1.0 - vrs_loss * vrs

	var up := basis.y
	var force := up * thrust + Vector3.DOWN * weight

	# --- drag in body axes -----------------------------------------------------------------
	var vb := basis.inverse() * air
	var k := Vector3(weight / (30.0 * 30.0), weight / (25.0 * 25.0), weight / (80.0 * 80.0))
	var drag_b := Vector3(-k.x * vb.x * absf(vb.x), -k.y * vb.y * absf(vb.y), -k.z * vb.z * absf(vb.z))
	drag_b.y -= mass * 0.5 * vb.y * rpm        # rotor heave damping
	force += basis * drag_b

	vel += force / mass * dt

	# --- attitude --------------------------------------------------------------------------
	var fwd := -basis.z
	var right := basis.x
	var pitch := asin(clampf(fwd.y, -1.0, 1.0))        # nose up +
	var bank := -asin(clampf(right.y, -1.0, 1.0))      # right wing down +

	var target: Vector3
	if assist:
		# attitude mode: the stick sets a pitch and bank angle, and letting go levels the aircraft
		var want_pitch := -cyclic.y * deg_to_rad(max_assist_pitch)
		var want_bank := cyclic.x * deg_to_rad(max_assist_bank)
		target = Vector3((want_pitch - pitch) * 2.2, -pedals * yaw_rate, -(want_bank - bank) * 2.2)
		target.x = clampf(target.x, -pitch_rate, pitch_rate)
		target.z = clampf(target.z, -roll_rate, roll_rate)
	else:
		# rate mode: the stick sets how fast the aircraft pitches and rolls, like the real thing
		target = Vector3(-cyclic.y * pitch_rate, -pedals * yaw_rate, -cyclic.x * roll_rate)
	target.x *= control_authority
	target.z *= control_authority
	target.y *= yaw_authority
	# coordinated turn and weathervaning once moving
	var fwd_speed := maxf(-vb.z, 0.0)
	var turn_blend := smoothstep(12.0, 25.0, fwd_speed)
	target.y += -G * tan(clampf(bank, -1.2, 1.2)) / maxf(fwd_speed, 12.0) * turn_blend
	target.y += -vb.x * 0.04 * turn_blend
	target *= authority
	# flapback: the advancing blade lifts more, tipping the disc and the nose up with speed;
	# assist trims it out, in rate mode you hold a little forward stick at cruise
	target.x += flapback * fwd_speed * authority * (0.15 if assist else 1.0)
	# torque reaction: the tail rotor is trimmed for the hover; more collective than that swings
	# the nose left (less swings it right) until the pedals, or assist's heading hold, catch it
	_last_collective = collective
	_torque_yaw = (_thrust_frac - 0.5) * torque_kick * rpm * minf(power * 2.0, 1.0)
	target.y += _torque_yaw * authority
	# assist: hold the heading while the pedals are centred and the aircraft is slow
	if assist and absf(pedals) < 0.05 and fwd_speed < 12.0 and not on_ground and not tail_rotor_lost:
		var hdg := atan2(basis.z.x, basis.z.z)
		if _heading_hold == INF:
			_heading_hold = hdg
		target.y += clampf(wrapf(_heading_hold - hdg, -PI, PI) * 4.0, -yaw_rate, yaw_rate) * authority * yaw_authority - _torque_yaw * authority * 0.8
	else:
		_heading_hold = INF
	if vrs > 0.0:
		var t2 := _gust_t * 9.0
		target += Vector3(sin(t2 * 1.3), 0.3 * sin(t2 * 0.7), sin(t2 * 1.7 + 1.0)) * vrs * 0.5
	# main rotor torque swings the nose right when the tail rotor is gone; less with the power
	# off (autorotation) and in fast forward flight, where the tail fin keeps it straight
	if tail_rotor_lost:
		var torque := collective * rpm * minf(power * 2.0, 1.0)
		target.y -= torque_yaw_rate * torque * (1.0 - 0.85 * smoothstep(15.0, 45.0, fwd_speed))
	if control_noise > 0.0:
		_noise_t += dt
		var t := _noise_t
		target += Vector3(sin(t * 2.3) + 0.5 * sin(t * 7.1), 0.6 * sin(t * 1.7 + 1.0), sin(t * 3.1 + 2.0) + 0.5 * sin(t * 6.3)) * control_noise * 0.6

	if on_ground:
		target.x = 0.0
		target.z = 0.0
		target.y *= 0.5
	# the airframe has inertia: rates move toward the target no faster than the rotor can push
	var want := ang_vel.lerp(target, 1.0 - exp(-dt * response))
	var step_max := max_ang_accel * dt * maxf(authority, 0.2)
	ang_vel += Vector3(clampf(want.x - ang_vel.x, -step_max.x, step_max.x),
		clampf(want.y - ang_vel.y, -step_max.y, step_max.y),
		clampf(want.z - ang_vel.z, -step_max.z, step_max.z))

	basis = basis * Basis(Vector3.RIGHT, ang_vel.x * dt)
	basis = basis * Basis(Vector3.UP, ang_vel.y * dt)
	basis = basis * Basis(Vector3.BACK, ang_vel.z * dt)
	basis = basis.orthonormalized()

	pos += vel * dt

	# --- ground contact --------------------------------------------------------------------
	gh = ground_height.call(pos)
	if pos.y <= gh:
		if not on_ground:
			if vel.y < -7.0:
				_crash("Hard landing (%d ft/min)" % int(-vel.y * FT * 60.0))
			elif absf(bank) > deg_to_rad(35.0) or absf(pitch) > deg_to_rad(30.0):
				_crash("Rolled over on landing")
		pos.y = gh
		vel.y = maxf(vel.y, 0.0)
		on_ground = true
	elif pos.y > gh + 0.05:
		on_ground = false

	if on_ground:
		# wheels with brakes on: bleed off horizontal speed, settle level, keep heading
		var f := exp(-dt * 2.5)
		vel.x *= f
		vel.z *= f
		# sit on the slope: keep the heading, match the ground's tilt under the wheels
		var n := _ground_normal()
		var f2 := -basis.z
		f2 = (f2 - n * f2.dot(n)).normalized()
		if f2.length() < 0.5:
			f2 = Vector3.FORWARD
		var settled := Basis(n.cross(-f2).normalized(), n, -f2).orthonormalized()
		basis = Basis(basis.get_rotation_quaternion().slerp(settled.get_rotation_quaternion(), 1.0 - exp(-dt * 4.0)))
		# too steep to sit on: it slides and rolls
		if n.y < cos(deg_to_rad(18.0)) and rpm < 0.5:
			_crash("Rolled over on a slope")
		# blades hitting the ground at speed
		if Vector2(vel.x, vel.z).length() > 15.0:
			_crash("Rolled on the ground too fast")


## Steady wind plus gusts that grow with height above the ground (turbulence 0 = still air).
func _wind_at(dt: float) -> Vector3:
	_gust_t += dt
	var t := _gust_t
	var h := clampf((pos.y - float(ground_height.call(pos))) / 60.0, 0.2, 1.0)
	var gust := Vector3(sin(t * 0.37) + 0.5 * sin(t * 1.13 + 2.0), 0.35 * sin(t * 0.71 + 1.0), sin(t * 0.29 + 4.0) + 0.5 * sin(t * 0.97))
	return (wind + gust * 1.6) * turbulence * h


func _ground_normal() -> Vector3:
	var d := 2.0
	var hx: float = ground_height.call(pos + Vector3(d, 0, 0)) - ground_height.call(pos - Vector3(d, 0, 0))
	var hz: float = ground_height.call(pos + Vector3(0, 0, d)) - ground_height.call(pos - Vector3(0, 0, d))
	return Vector3(-hx, 2.0 * d, -hz).normalized()


func _crash(reason: String) -> void:
	crashed = true
	crash_reason = reason
	vel = Vector3.ZERO
	ang_vel = Vector3.ZERO


# --- readouts for the instruments and HUD ------------------------------------------------
func airspeed_kt() -> float:
	return vel.length() * KT

func altitude_ft() -> float:
	return pos.y * FT

func radar_alt_ft() -> float:
	return maxf(0.0, pos.y - float(ground_height.call(pos))) * FT

func vertical_speed_fpm() -> float:
	return vel.y * FT * 60.0

func heading_deg() -> float:
	var f := -basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)

func pitch_deg() -> float:
	return rad_to_deg(asin(clampf(-basis.z.y, -1.0, 1.0)))

func bank_deg() -> float:
	return rad_to_deg(-asin(clampf(basis.x.y, -1.0, 1.0)))

## Stabilator schedule like the real aircraft: trailing edge 40 deg down in the hover,
## streamlining to about -5 deg at cruise.
func stabilator_deg() -> float:
	return lerpf(40.0, -5.0, clampf((airspeed_kt() - 30.0) / 110.0, 0.0, 1.0))
