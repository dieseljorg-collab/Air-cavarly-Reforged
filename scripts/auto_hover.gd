class_name AutoHover
extends RefCounted
## Hover hold, like the UH-60M's flight control computer "hover hold" / the AHHS upgrade: holds
## the height above the ground, the spot over the ground and the heading, and gives control back
## as soon as the pilot moves the collective, the cyclic or the pedals.
##
## Engine-free: it reads a HeliFlightModel and writes its collective and cyclic, so it ports to
## Unity with the flight model.

const MAX_ENGAGE_SPEED := 8.0        # m/s over the ground (about 15 kt): slow down first
const MIN_HEIGHT := 1.5              # m above the ground
const MAX_HEIGHT := 150.0            # radar altimeter range used by the hold
const MIN_HOLD_HEIGHT := 3.0         # engaged lower than this, it climbs to this
const MAX_DRIFT_SPEED := 4.0         # m/s it uses to fly back to the spot
const CYCLIC_OVERRIDE := 0.2         # pilot cyclic that takes over
const PEDAL_OVERRIDE := 0.15
const COLLECTIVE_OVERRIDE := 0.06

var engaged := false
var target_pos := Vector3.ZERO       # x, z: the spot held; y unused
var target_height := 0.0             # m above the ground
## A world heading (radians, 0 = facing -Z) to turn the nose to, or INF to hold the heading.
## The gunner sight sets it so the pilot keeps the nose towards where the gunner looks.
var face_yaw := INF
## How fast (m/s) it flies back to the spot; the gunner sight raises it to reposition quicker.
var drift_speed := MAX_DRIFT_SPEED
var collective_out := 0.0            # what it set last, so a pilot change can be spotted
var _vel_i := Vector2.ZERO           # integral of the velocity error (wind)
var _vs_i := 0.0


## Why it can't engage now, or "" when it can.
func engage_problem(fm: HeliFlightModel) -> String:
	if fm.crashed or not fm.engine_on or fm.rpm < 0.9:
		return "rotor not at flight RPM"
	if fm.on_ground:
		return "lift off first"
	var h := _height(fm)
	if h < MIN_HEIGHT:
		return "lift off first"
	if h > MAX_HEIGHT:
		return "below %d ft only" % int(MAX_HEIGHT * HeliFlightModel.FT)
	if Vector2(fm.vel.x, fm.vel.z).length() > MAX_ENGAGE_SPEED:
		return "slow below %d kt first" % int(MAX_ENGAGE_SPEED * HeliFlightModel.KT)
	if fm.tail_rotor_lost or fm.tail_rotor_struck:
		return "no tail rotor"
	return _failure(fm)


## A system failure the hover hold can't fly with, or "".
static func _failure(fm: HeliFlightModel) -> String:
	if fm.power_available <= 0.0:
		return "no engine power"
	if fm.control_lag < 1.0:
		return "no hydraulics"
	if fm.pedals_jammed:
		return "tail rotor control jammed"
	return ""


## Engage over where the aircraft will come to a stop. Returns "" or the reason it can't.
func engage(fm: HeliFlightModel) -> String:
	var why := engage_problem(fm)
	if why != "":
		return why
	engaged = true
	drift_speed = MAX_DRIFT_SPEED
	target_pos = fm.pos + Vector3(fm.vel.x, 0.0, fm.vel.z) * 1.5
	target_height = maxf(_height(fm), MIN_HOLD_HEIGHT)
	collective_out = fm.collective
	_vel_i = Vector2.ZERO
	_vs_i = 0.0
	return ""


## The AI pilot taking over for the gunner sight: like engage(), but it also brakes from cruise
## speed (it holds the spot it can stop at) and keeps clear of the ground.
const SIGHT_MAX_SPEED := 70.0
const SIGHT_MIN_HEIGHT := 15.0
func engage_for_sight(fm: HeliFlightModel) -> String:
	if fm.crashed or not fm.engine_on or fm.rpm < 0.9:
		return "rotor not at flight RPM"
	if fm.on_ground or _height(fm) < MIN_HEIGHT:
		return "lift off first"
	if fm.tail_rotor_lost or fm.tail_rotor_struck:
		return "no tail rotor"
	if _failure(fm) != "":
		return _failure(fm)
	var flat := Vector3(fm.vel.x, 0.0, fm.vel.z)
	if flat.length() > SIGHT_MAX_SPEED:
		return "too fast"
	engaged = true
	drift_speed = 10.0
	# hold the spot where it can stop: braking at about half the attitude limit
	var brake := HeliFlightModel.G * tan(deg_to_rad(fm.max_assist_pitch * 0.5))
	var stop := flat.length() * flat.length() / (2.0 * maxf(brake, 0.5))
	target_pos = fm.pos + flat.normalized() * stop if flat.length() > 0.5 else fm.pos
	target_height = clampf(_height(fm), SIGHT_MIN_HEIGHT, MAX_HEIGHT)
	collective_out = fm.collective
	_vel_i = Vector2.ZERO
	_vs_i = 0.0
	return ""


func disengage() -> void:
	engaged = false
	face_yaw = INF
	drift_speed = MAX_DRIFT_SPEED


## True when the pilot's own inputs should take over: cyclic or pedals moved, or the collective
## moved away from where the hold left it.
func pilot_override(cyclic: Vector2, pedals: float, collective: float) -> bool:
	return cyclic.length() > CYCLIC_OVERRIDE or absf(pedals) > PEDAL_OVERRIDE \
		or absf(collective - collective_out) > COLLECTIVE_OVERRIDE


## Fly the aircraft for one step: writes fm.collective and fm.cyclic and keeps the pedals
## centred so the flight model's heading hold keeps the nose where it is. Drops out when the
## aircraft can't hover any more (landed, crashed, engine or tail rotor gone).
func step(fm: HeliFlightModel, dt: float) -> void:
	if not engaged:
		return
	if fm.crashed or fm.on_ground or not fm.engine_on or fm.rpm < 0.8 or fm.tail_rotor_lost or fm.tail_rotor_struck \
			or fm.tumbling or _failure(fm) != "":
		engaged = false
		return
	fm.assist = true
	fm.pedals = 0.0
	if face_yaw != INF:
		var f := -fm.basis.z
		var err := wrapf(face_yaw - atan2(-f.x, -f.z), -PI, PI)
		if absf(err) > 0.08:
			fm.pedals = clampf(-err * 1.5, -0.6, 0.6)     # + = nose right = heading down

	# --- height: climb or sink gently to the held height, the collective does the work
	var h := _height(fm)
	var want_vs := clampf((target_height - h) * 0.6, -1.5, 2.0)
	var vs_err := want_vs - fm.vel.y
	_vs_i = clampf(_vs_i + vs_err * dt, -1.5, 1.5)
	# collective that just balances the weight right now (rotor speed, ground effect, tilt)
	var ge := 1.0 + 0.15 * clampf(1.0 - h / fm.rotor_diameter, 0.0, 1.0)
	var lift_per_unit := fm.max_thrust_ratio * fm.rpm * fm.rpm * maxf(fm.rotor_thrust_scale, 0.2) * ge * maxf(fm.basis.y.y, 0.5)
	# with a load on the hook it holds up both, and stops short of the lever that droops the rotor
	var loaded := fm.ext_force.y < 0.0
	var ff := (fm.mass * HeliFlightModel.G - fm.ext_force.y) / (maxf(lift_per_unit, 0.3) * fm.rated_weight())
	collective_out = clampf(ff + vs_err * 0.08 + _vs_i * 0.05, 0.0, 0.92 if loaded else 1.0)
	if fm.vortex > 0.3:
		collective_out = minf(collective_out, ff * 0.75)     # caught in a vortex ring: fly out of it first
	fm.collective = collective_out

	# --- position: a gentle velocity toward the spot, the attitude follows the velocity error
	var off := Vector2(target_pos.x - fm.pos.x, target_pos.z - fm.pos.z)
	var want_v := (off * 0.35).limit_length(drift_speed)
	var v := Vector2(fm.vel.x, fm.vel.z)
	var err := want_v - v
	_vel_i = (_vel_i + err * dt).limit_length(4.0)
	var accel := err * 0.9 + _vel_i * 0.25           # m/s^2 wanted, world x/z
	if loaded:
		accel = err * 0.4 + _vel_i * 0.06            # a firmer hand would set the load swinging
	# into the body frame: forward is -basis.z, right is basis.x (flattened)
	var fwd := Vector2(-fm.basis.z.x, -fm.basis.z.z).normalized()
	var right := Vector2(fm.basis.x.x, fm.basis.x.z).normalized()
	var a_fwd := accel.dot(fwd)
	var a_right := accel.dot(right)
	# in attitude mode full stick is max_assist_pitch / bank; tilting by angle a gives g*tan(a)
	var pitch_cmd := atan(a_fwd / HeliFlightModel.G) / deg_to_rad(fm.assist_pitch_limit())
	var bank_cmd := atan(a_right / HeliFlightModel.G) / deg_to_rad(fm.assist_bank_limit())
	fm.cyclic = Vector2(clampf(bank_cmd, -0.5, 0.5), clampf(pitch_cmd, -0.5, 0.5))
	if fm.vortex > 0.3:
		fm.cyclic = Vector2(0.0, 0.8)


## How far the aircraft is from the held spot, metres over the ground.
func drift(fm: HeliFlightModel) -> float:
	return Vector2(target_pos.x - fm.pos.x, target_pos.z - fm.pos.z).length()


func _height(fm: HeliFlightModel) -> float:
	return fm.pos.y - float(fm.ground_height.call(fm.pos))
