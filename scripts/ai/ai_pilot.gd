class_name AiPilot
extends RefCounted
## A computer pilot for a real HeliFlightModel: it moves the collective, cyclic and pedals the
## way a player would (attitude mode), so an AI aircraft flies with the same physics, damage and
## crash behaviour as the player's. Used by the enemy Mi-8s (EnemyHeli).
##
## Engine-free like AutoHover: it reads a HeliFlightModel and writes its controls, so it ports
## to Unity with the flight model.
##
## Modes (set with the calls below, then call step() every physics frame):
##   "idle"  - hands off: lever down, stick and pedals centred (parked, or the engines starting)
##   "hover" - hold `target` (x/z) at `height` above the ground, nose to `face_yaw` (or held)
##   "fly"   - fly to `target` at `speed`, `height` above the highest ground ahead, slow down to
##             a hover on arrival; `arrived()` says when it got there
##   "land"  - come to a hover over `target`, then sink onto it and lower the lever
##   "aim"   - point the nose at `target` and hold `aim_pitch` degrees of pitch (a rocket or gun
##             pass): the aircraft speeds up in the dive; it holds its height, never lower than
##             `height` above the ground

## Fly this far ahead when looking for high ground (seconds of flight at the current speed).
const LOOK_AHEAD := 10.0
## How hard it brakes approaching a point, m/s^2 (about a 12 degree nose-up flare).
const BRAKE := 2.2
const ARRIVE_RADIUS := 25.0

var mode := "idle"
var target := Vector3.ZERO           # x, z: the point; y unused
var height := 60.0                   # m above the ground (fly: above the highest ground ahead)
var speed := 40.0                    # m/s cruise in "fly"
var face_yaw := INF                  # world heading (rad, 0 = facing -Z) to hold in a hover
var min_height := 25.0               # never lower than this over the ground while flying
## Pitch and bank it allows itself, as a fraction of the airframe's attitude limits.
var max_stick := 0.85
## How it chases the commanded velocity (1/s): higher flies tighter, lower is gentler.
var vel_gain := 0.7
var aim_pitch := 0.0                 # degrees, nose up +, in "aim"
## "aim": the height (world y) to hold instead of the one it started the pass at (a gun run on a
## helicopter follows its height); INF = hold the entry height.
var aim_hold_y := INF

## A missile to turn hard away from while the flares go (Helicopter.break_from); INF = none. Not in a gun run or a landing.
var missile := Vector3.INF

var _break_side := 0.0
var _vel_i := Vector2.ZERO
var _vs_i := 0.0
var _landed_t := 0.0
var _aim_alt := INF
var _pitch_i := 0.0                  # aim: integral of the pitch error (trim the flight model leaves)
var _yaw_i := 0.0                    # aim: and of the heading error


func hover_at(p: Vector3, h: float, yaw := INF) -> void:
	if mode != "hover":
		_reset_i()
	mode = "hover"
	target = p
	height = h
	face_yaw = yaw


func fly_to(p: Vector3, cruise: float, h: float) -> void:
	if mode != "fly":
		_reset_i()
	mode = "fly"
	target = p
	speed = cruise
	height = h
	face_yaw = INF


func land_at(p: Vector3, yaw := INF) -> void:
	if mode != "land":
		_reset_i()
		_landed_t = 0.0
	mode = "land"
	target = p
	face_yaw = yaw


func aim_at(p: Vector3, pitch_deg: float, floor_height: float) -> void:
	if mode != "aim":
		_reset_i()
		_aim_alt = INF
		_pitch_i = 0.0
		_yaw_i = 0.0
	mode = "aim"
	target = p
	aim_pitch = pitch_deg
	height = floor_height


func idle() -> void:
	mode = "idle"


## Over the target (and, landing, sat down on it for a moment).
func arrived(fm: HeliFlightModel) -> bool:
	var d := Vector2(target.x - fm.pos.x, target.z - fm.pos.z).length()
	if mode == "land":
		return fm.on_ground and _landed_t > 1.0
	return d < ARRIVE_RADIUS


func distance_to_target(fm: HeliFlightModel) -> float:
	return Vector2(target.x - fm.pos.x, target.z - fm.pos.z).length()


## The flat (x, z) distance it needs to stop from `v` m/s.
static func stopping_distance(v: float) -> float:
	return v * v / (2.0 * BRAKE)


func _reset_i() -> void:
	_vel_i = Vector2.ZERO
	_vs_i = 0.0


## One step: writes fm.collective, fm.cyclic and fm.pedals.
func step(fm: HeliFlightModel, dt: float) -> void:
	fm.assist = true
	if mode == "idle" or fm.crashed or fm.rpm < 0.85:
		fm.collective = 0.0 if (mode == "idle" or fm.on_ground) else fm.collective
		fm.cyclic = Vector2.ZERO
		fm.pedals = 0.0
		return
	var pos2 := Vector2(fm.pos.x, fm.pos.z)
	var off := Vector2(target.x, target.z) - pos2
	var dist := off.length()
	var v := Vector2(fm.vel.x, fm.vel.z)

	# --- where to go: the velocity wanted over the ground
	var want_v := Vector2.ZERO
	match mode:
		"fly":
			var cap := minf(speed, sqrt(2.0 * BRAKE * maxf(dist - 10.0, 0.0)))
			want_v = off.normalized() * cap if dist > 0.5 else Vector2.ZERO
			if dist < 60.0:
				want_v = (off * 0.35).limit_length(maxf(cap, 4.0))
		"hover", "land":
			# fly back to the spot from further off at a sensible speed, braking in time
			var cap := minf(30.0, sqrt(2.0 * BRAKE * maxf(dist - 5.0, 0.0)))
			want_v = (off * 0.35).limit_length(maxf(cap, minf(dist * 0.35, 4.0)))

	var stick := max_stick
	if missile == Vector3.INF or mode != "fly":
		_break_side = 0.0
	else:
		if _break_side == 0.0:
			_break_side = Manpads.break_side(fm.pos, fm.vel, missile)
		var way := Manpads.break_way(fm.vel if v.length() > 3.0 else -fm.basis.z, _break_side, maxf(v.length(), speed * 0.7))
		want_v = Vector2(way.x, way.z)
		stick = 1.0

	# --- the heading: along the path when going somewhere, else the one asked for
	var yaw_want := face_yaw
	if mode == "aim":
		yaw_want = atan2(-off.x, -off.y)
	elif want_v.length() > 6.0:
		yaw_want = atan2(-want_v.x, -want_v.y)
	var fwd_speed := maxf(-(fm.basis.inverse() * fm.vel).z, 0.0)
	fm.pedals = 0.0
	if yaw_want != INF:
		var f := -fm.basis.z
		var err := wrapf(yaw_want - atan2(-f.x, -f.z), -PI, PI)
		# fast forward flight turns by banking (the velocity loop below); the pedals only help
		var fade := 1.0 - (0.2 if mode == "aim" else 0.75) * smoothstep(12.0, 25.0, fwd_speed)
		if mode == "aim":
			_yaw_i = clampf(_yaw_i + err * dt, -0.3, 0.3)
			fm.pedals = clampf(-(err * 1.6 + _yaw_i * 1.2), -0.7, 0.7) * fade
		elif absf(err) > 0.04:
			fm.pedals = clampf(-err * 1.6, -0.7, 0.7) * fade

	# --- height: above the highest ground on the path ahead
	var gh: float = fm.ground_height.call(fm.pos)
	var agl := fm.pos.y - gh
	var want_vs := 0.0
	if mode == "land":
		var over := dist < 6.0 and v.length() < 2.5
		want_vs = (-2.0 if agl > 8.0 else -0.9) if over else clampf((15.0 - agl) * 0.5, -3.0, 3.0)
		if fm.on_ground:
			_landed_t += dt
			fm.collective = maxf(fm.collective - dt * 0.4, 0.0)
			fm.cyclic = Vector2.ZERO
			fm.pedals = 0.0
			return
	elif mode == "aim":
		if _aim_alt == INF:
			_aim_alt = fm.pos.y
		if aim_hold_y != INF:
			_aim_alt = aim_hold_y
		var floor_y := gh + height
		for i in range(1, 5):
			floor_y = maxf(floor_y, float(fm.ground_height.call(fm.pos + Vector3(fm.vel.x, 0.0, fm.vel.z) * (i * 1.0))) + height)
		want_vs = clampf((maxf(_aim_alt, floor_y) - fm.pos.y) * 0.5, -4.0, 10.0)
	else:
		var top := gh
		var ahead := Vector3(fm.vel.x, 0.0, fm.vel.z)
		if mode == "fly":
			ahead = Vector3(want_v.x, 0.0, want_v.y).lerp(ahead, 0.5)
		for i in range(1, 8):
			var p := fm.pos + ahead * (LOOK_AHEAD * i / 7.0)
			top = maxf(top, float(fm.ground_height.call(p)))
		var want_y := top + maxf(height, min_height if mode == "fly" else 3.0)
		want_vs = clampf((want_y - fm.pos.y) * 0.5, -6.0, 10.0)
		# climb hard if the ground ahead is close under the path
		if agl < min_height * 0.5 and mode == "fly":
			want_vs = maxf(want_vs, 6.0)
	var vs_err := want_vs - fm.vel.y
	_vs_i = clampf(_vs_i + vs_err * dt, -6.0, 6.0)
	var ff := fm.lever_for(fm.mass * HeliFlightModel.G / maxf(fm.basis.y.y, 0.5), want_vs)
	fm.collective = clampf(ff + vs_err * 0.07 + _vs_i * 0.03, 0.0, 1.0)

	if mode == "aim":
		# pitch as asked; the bank kills any sideways drift so the nose stays on the line
		var right3 := Vector2(fm.basis.x.x, fm.basis.x.z).normalized()
		var side_v := v.dot(right3)
		# and at speed a little bank towards the target swings the nose on (coordinated turn)
		var f3 := -fm.basis.z
		var hdg_err := wrapf(atan2(-off.x, -off.y) - atan2(-f3.x, -f3.z), -PI, PI)
		var turn := -hdg_err * 0.8 * smoothstep(12.0, 25.0, fwd_speed)
		var bank_aim := (atan(-side_v * 0.6 / HeliFlightModel.G) + turn) / deg_to_rad(fm.max_assist_bank)
		var real_pitch := rad_to_deg(asin(clampf(-fm.basis.z.y, -1.0, 1.0)))
		_pitch_i = clampf(_pitch_i + (aim_pitch - real_pitch) * dt, -10.0, 10.0)
		# (gentle on the trim and damped by the pitch rate: the rotor answers the stick late, and a quick
		# integral kept the nose nodding three degrees up and down through the whole run)
		var pitch_out := aim_pitch + _pitch_i * 0.4 - rad_to_deg(fm.ang_vel.x) * 0.25
		fm.cyclic = Vector2(clampf(bank_aim, -0.5, 0.5), clampf(-pitch_out / fm.max_assist_pitch, -1.0, 1.0))
		return
	# --- attitude from the velocity error (plus what holds the speed against the drag)
	var err_v := want_v - v
	_vel_i = (_vel_i + err_v * dt).limit_length(6.0)
	var accel := err_v * vel_gain + _vel_i * 0.15
	var spd := v.length()
	if spd > 3.0:
		accel += v / spd * (fm.drag_at(spd) / fm.mass)
	var fwd := Vector2(-fm.basis.z.x, -fm.basis.z.z).normalized()
	var right := Vector2(fm.basis.x.x, fm.basis.x.z).normalized()
	var pitch_cmd := atan(accel.dot(fwd) / HeliFlightModel.G) / deg_to_rad(fm.max_assist_pitch)
	var bank_cmd := atan(accel.dot(right) / HeliFlightModel.G) / deg_to_rad(fm.max_assist_bank)
	fm.cyclic = Vector2(clampf(bank_cmd, -stick, stick), clampf(pitch_cmd, -max_stick, max_stick))
