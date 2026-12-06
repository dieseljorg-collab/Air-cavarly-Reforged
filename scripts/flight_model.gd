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
	var thrust := collective * max_thrust_ratio * weight * rpm * rpm * rotor_thrust_scale
	# ground effect: up to +15 % within one rotor diameter of the ground
	var ge := 0.15 * clampf(1.0 - height / rotor_diameter, 0.0, 1.0)
	# translational lift: up to +12 % between about 10 and 25 kt
	var etl := 0.12 * smoothstep(5.0, 13.0, Vector2(vel.x, vel.z).length())
	thrust *= 1.0 + ge + etl

	var up := basis.y
	var force := up * thrust + Vector3.DOWN * weight

	# --- drag in body axes -----------------------------------------------------------------
	var vb := basis.inverse() * vel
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
	ang_vel = ang_vel.lerp(target, 1.0 - exp(-dt * response))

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
		var yaw_only := Basis(Vector3.UP, atan2(basis.z.x, basis.z.z))
		basis = Basis(basis.get_rotation_quaternion().slerp(yaw_only.get_rotation_quaternion(), 1.0 - exp(-dt * 4.0)))
		# blades hitting the ground at speed
		if Vector2(vel.x, vel.z).length() > 15.0:
			_crash("Rolled on the ground too fast")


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
