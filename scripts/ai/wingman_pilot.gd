class_name WingmanPilot
extends RefCounted
## Flies an AI wingman: a simple, predictable "kinematic" pilot rather than the full flight
## model, so formation flying, attack runs and landings come out tight every time. The aircraft
## still looks right: it leans into its acceleration (nose down to speed up, banked in turns),
## the rotor spools up and down, and the levers move.
##
## Plain data and maths, no scene nodes (ports to Unity as a plain class). Each frame the brain
## asks for a velocity (`steer`), a landing (`land`) or to sit still (`park`), and copies `pos`,
## `basis()`, `vel` and the rest onto the aircraft it draws.

const G := 9.81

# what the aircraft can do (configure() sets them from the aircraft's flight numbers)
var max_speed := 70.0            # m/s
var accel := 4.0                 # m/s^2 along the ground
var climb := 12.0                # m/s
var sink := 7.0                  # m/s
var yaw_rate := 0.9              # rad/s
var min_agl := 18.0              # metres: never lower than this while flying (except to land)
var spool_rate := 1.0 / 14.0     # rotor rpm per second

# state
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0                   # radians; 0 = nose to -Z, like Basis(UP, yaw)
var pitch := 0.0                 # nose up +
var roll := 0.0                  # right wing down +
var rpm := 0.0
var engine_on := false
var on_ground := true
var crashed := false
var collective := 0.0            # for the levers and the sound, 0..1
var cyclic := Vector2.ZERO
var pedals := 0.0
## Point the nose at this (world) instead of along the flight path; INF = off.
var aim_at := Vector3.INF
## The heading to settle on for the last few metres of a landing or a hover (a door towards the
## objective, say); ZERO = keep the heading it came in on.
var land_face := Vector3.ZERO

## A missile to turn hard away from while the flares go (Helicopter.break_from); INF = none.
var missile := Vector3.INF

const BREAK_ACCEL := 7.0         # m/s^2 in such a turn
const BREAK_AGL := 15.0          # m: not when about to land or on the ropes

var _break_side := 0.0
var _acc := Vector3.ZERO         # smoothed acceleration, for the lean
var _yaw_speed := 0.0


func configure(flight: Dictionary) -> void:
	var kt := float(flight.get("top_speed_kt", 140.0))
	max_speed = kt * 0.5144 * 0.95
	accel = clampf(max_speed / 14.0, 3.0, 5.0)
	yaw_rate = clampf(float(flight.get("yaw_rate", 1.0)) * 0.8, 0.6, 1.4)


func reset(at: Vector3, heading_rad: float) -> void:
	pos = at
	vel = Vector3.ZERO
	yaw = heading_rad
	pitch = 0.0
	roll = 0.0
	on_ground = true
	crashed = false
	_acc = Vector3.ZERO


func basis() -> Basis:
	return Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.BACK, -roll)


func forward() -> Vector3:
	return Vector3(-sin(yaw), 0.0, -cos(yaw))


func ready_to_fly() -> bool:
	return engine_on and rpm >= 0.97 and not crashed


## Height above the ground under the aircraft.
func agl(ground: Callable) -> float:
	return pos.y - float(ground.call(pos))


## Engines on or off; the rotor follows at its own pace.
func spool(dt: float, on: bool) -> void:
	engine_on = on and not crashed
	rpm = move_toward(rpm, 1.0 if engine_on else 0.0, dt * (spool_rate if engine_on else spool_rate * 0.6))


## Fly at `want` (world m/s). The pilot keeps clear of the ground: it looks ahead along its path
## and climbs over what is coming. `face`: the way to point the nose (ZERO = where it is going).
func steer(dt: float, want: Vector3, ground: Callable, face := Vector3.ZERO, floor_agl := -1.0) -> void:
	spool(dt, true)
	if crashed:
		return
	if not ready_to_fly():
		_sit(dt, ground)
		return
	if floor_agl < 0.0:
		floor_agl = min_agl
	var h := Vector3(want.x, 0.0, want.z)
	if h.length() > max_speed:
		h = h.normalized() * max_speed
	var vy := clampf(want.y, -sink, climb)
	# look ahead: the highest ground on the next few seconds of the path
	var hv := Vector3(vel.x, 0.0, vel.z)
	var need := -INF
	for t: float in [0.0, 1.0, 2.5, 4.5, 7.0]:
		var p := pos + hv * t
		need = maxf(need, float(ground.call(p)) + floor_agl)
	if on_ground:
		# lift off straight up before going anywhere
		h = Vector3.ZERO
		vy = climb * 0.6
		if agl(ground) > 4.0:
			on_ground = false
	elif pos.y < need:
		vy = maxf(vy, clampf((need - pos.y) * 0.8 + 1.0, 0.0, climb * 1.4))
		if pos.y < need - 8.0:
			h *= 0.6                 # slow down to climb over a ridge we came at too low
	var target := Vector3(h.x, vy, h.z)
	_move(dt, target, ground)
	_turn(dt, face)
	if not on_ground:
		var gy := float(ground.call(pos))
		if pos.y < gy + 2.0:
			pos.y = gy + 2.0
			vel.y = maxf(vel.y, 0.0)


## Fly to `at` (ground point) and put down there. Returns true once it sits on the ground.
func land(dt: float, at: Vector3, ground: Callable, cruise_agl := 40.0) -> bool:
	spool(dt, true)
	if crashed:
		return false
	var d := Vector3(at.x - pos.x, 0.0, at.z - pos.z)
	var dist := d.length()
	if on_ground:
		if dist <= 10.0:
			_sit(dt, ground)
			return true
		if not ready_to_fly():
			return false
		# somewhere else: lift off straight up first
		_move(dt, Vector3(0.0, climb * 0.6, 0.0), ground)
		if agl(ground) > 4.0:
			on_ground = false
		return false
	if not ready_to_fly():
		return false
	var gy := float(ground.call(at))
	var want_h := Vector3.ZERO
	var vy := 0.0
	if dist > 2.0:
		# arrive at a walk: the speed that still lets us stop in the distance left
		var sp := minf(max_speed, sqrt(2.0 * accel * 0.7 * dist))
		want_h = d / dist * sp
		# glide down as we come in (about a 1:6 slope), not below the cruise height until close
		var tgt := gy + clampf(dist / 6.0, 0.0, cruise_agl)
		vy = clampf((tgt - pos.y) * 0.5, -sink, climb)
	var hv := Vector3(vel.x, 0.0, vel.z)
	if dist <= 6.0 and hv.length() < 2.5:
		want_h = d * 0.8
		var h := pos.y - gy
		vy = -clampf(h * 0.4 + 0.6, 0.6, 4.0)
	var face := d if dist > 12.0 else land_face
	_move(dt, Vector3(want_h.x, vy, want_h.z), ground)
	_turn(dt, face)
	var floor_y := float(ground.call(pos))
	if pos.y <= floor_y + 0.05 and dist < 8.0:
		pos.y = floor_y
		vel = Vector3.ZERO
		on_ground = true
		return true
	if pos.y < floor_y:
		pos.y = floor_y
		vel.y = 0.0
	return false


## Fly to `at` and hold a steady hover `hover_agl` metres over the ground there (fast-roping),
## nose to `land_face` once close. Comes in like a landing: a glide down, slowing to a walk, then
## holds the spot against drift. Returns true while it hangs steady over the spot.
func hover_at(dt: float, at: Vector3, ground: Callable, hover_agl := 12.0, cruise_agl := 40.0) -> bool:
	spool(dt, true)
	if crashed:
		return false
	if not ready_to_fly():
		_sit(dt, ground)
		return false
	if on_ground:
		_move(dt, Vector3(0.0, climb * 0.6, 0.0), ground)
		if agl(ground) > 4.0:
			on_ground = false
		return false
	var d := Vector3(at.x - pos.x, 0.0, at.z - pos.z)
	var dist := d.length()
	var gy := maxf(float(ground.call(at)), float(ground.call(pos)))
	var want_h := Vector3.ZERO
	var tgt := gy + hover_agl
	if dist > 3.0:
		var sp := minf(max_speed, sqrt(2.0 * accel * 0.7 * dist))
		want_h = d / dist * sp
		tgt = gy + clampf(hover_agl + dist / 6.0, hover_agl, cruise_agl)
	else:
		want_h = d * 0.9                     # small corrections: hold the spot
	var vy := clampf((tgt - pos.y) * 0.6, -sink * 0.6, climb)
	var face := d if dist > 15.0 else land_face
	_move(dt, Vector3(want_h.x, vy, want_h.z), ground)
	_turn(dt, face)
	var floor_y := float(ground.call(pos))
	if pos.y < floor_y + 2.0:
		pos.y = floor_y + 2.0
		vel.y = maxf(vel.y, 0.0)
	var drift := Vector2(vel.x, vel.z).length()
	return dist < 3.0 and drift < 1.5 and absf(vel.y) < 1.0 and absf(pos.y - tgt) < 2.0


## Sitting on the ground (engines as they are).
func park(dt: float, ground: Callable, engines := false) -> void:
	spool(dt, engines)
	_sit(dt, ground)


## Shot down: it comes down in an autorotation, slowing, and hits hard. Returns true on impact.
func fall(dt: float, ground: Callable) -> bool:
	if crashed:
		return true
	engine_on = false
	rpm = move_toward(rpm, 0.7, dt * 0.05)
	var hv := Vector3(vel.x, 0.0, vel.z) * maxf(0.0, 1.0 - 0.25 * dt)
	vel = Vector3(hv.x, move_toward(vel.y, -11.0, 6.0 * dt), hv.z)
	pos += vel * dt
	_yaw_speed = move_toward(_yaw_speed, 1.6, dt * 0.8)   # the tail swings round
	yaw += _yaw_speed * dt
	roll = move_toward(roll, 0.35, dt * 0.3)
	pitch = move_toward(pitch, -0.15, dt * 0.3)
	collective = 0.1
	var gy := float(ground.call(pos))
	if pos.y <= gy:
		pos.y = gy
		vel = Vector3.ZERO
		crashed = true
		on_ground = true
		rpm = 0.0
		roll = 0.5
		pitch = -0.1
		return true
	return false


func _sit(dt: float, ground: Callable) -> void:
	vel = Vector3.ZERO
	_acc = Vector3.ZERO
	pos.y = float(ground.call(pos))
	pitch = move_toward(pitch, 0.0, dt)
	roll = move_toward(roll, 0.0, dt)
	collective = move_toward(collective, 0.0, dt)
	cyclic = Vector2.ZERO
	on_ground = true


func _move(dt: float, target: Vector3, ground: Callable) -> void:
	var old := vel
	var push := accel
	if missile == Vector3.INF or agl(ground) < BREAK_AGL:
		_break_side = 0.0
	else:
		if _break_side == 0.0:
			_break_side = Manpads.break_side(pos, vel, missile)
		var way := Manpads.break_way(vel if Vector2(vel.x, vel.z).length() > 3.0 else forward(), _break_side, maxf(Vector2(vel.x, vel.z).length(), max_speed * 0.6))
		target = Vector3(way.x, target.y, way.z)
		push = BREAK_ACCEL
	var dh := Vector3(target.x - vel.x, 0.0, target.z - vel.z)
	var step := push * dt
	if dh.length() > step:
		dh = dh.normalized() * step
	vel.x += dh.x
	vel.z += dh.z
	vel.y = move_toward(vel.y, target.y, 4.0 * dt)
	pos += vel * dt
	var a := (vel - old) / maxf(dt, 1e-4)
	_acc = _acc.lerp(a, 1.0 - exp(-dt * 3.0))
	# lean into it: nose down to speed up (and to hold speed against the drag), bank in turns
	var f := forward()
	var r := Vector3(cos(yaw), 0.0, -sin(yaw))
	var speed_f := Vector3(vel.x, 0.0, vel.z).dot(f)
	var want_pitch := -atan2(_acc.dot(f), G) - clampf(speed_f / max_speed, -0.4, 1.0) * 0.16
	var want_roll := atan2(_acc.dot(r), G)
	if aim_at != Vector3.INF:
		var to := aim_at - pos
		var flat := Vector2(to.x, to.z).length()
		want_pitch = clampf(atan2(to.y, flat), -0.6, 0.25)
	pitch = move_toward(pitch, clampf(want_pitch, -0.45, 0.3), dt * 0.9)
	roll = move_toward(roll, clampf(want_roll, -0.7, 0.7), dt * 1.2)
	collective = clampf(0.55 + vel.y * 0.04 + absf(speed_f) / max_speed * 0.15, 0.0, 1.0)
	cyclic = Vector2(clampf(roll / 0.7, -1.0, 1.0), clampf(-pitch / 0.45, -1.0, 1.0))


func _turn(dt: float, face: Vector3) -> void:
	var want := yaw
	if aim_at != Vector3.INF:
		var to := aim_at - pos
		if Vector2(to.x, to.z).length() > 1.0:
			want = atan2(-to.x, -to.z)
	elif face.length_squared() > 0.01:
		want = atan2(-face.x, -face.z)
	else:
		var hv := Vector3(vel.x, 0.0, vel.z)
		if hv.length() > 6.0:
			want = atan2(-hv.x, -hv.z)
	var diff := wrapf(want - yaw, -PI, PI)
	var rate := yaw_rate * (1.6 if aim_at != Vector3.INF else 1.0)
	var turn := clampf(diff, -rate * dt, rate * dt)
	yaw = wrapf(yaw + turn, -PI, PI)
	pedals = clampf(turn / maxf(rate * dt, 1e-4), -1.0, 1.0)
