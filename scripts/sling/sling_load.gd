class_name SlingLoad
extends RefCounted
## One load hanging under a helicopter (or falling, once it is let go): a heavy body on a stretching
## cable that swings, drags through the air, lands and slides. Plain math like HeliFlightModel, no scene
## nodes, so it ports with it. step() moves the load and leaves the cable's pull on the aircraft in
## fm.ext_force / ext_moment, which the flight model adds to its own forces.
##
## The load's own frame: -Z its front, +Y up, origin on the ground under its middle (as VehicleBrain).

const G := HeliFlightModel.G
const SUBSTEP := 0.005               # s: the cable is stiff
const STRETCH := 0.12                # m the cable gives under the load's own weight
const DAMPING := 0.30                # of critical, in the cable
const SNAP := 4.5                    # the cable breaks at this many times the load's weight
const FRICTION := 0.55
const SPIN_DAMPING := 0.45
## What the helicopter's own middle is above the hook: the arm the cable's sideways pull works on.
const PULL_ARM := 1.2
## The turn that pull gives the aircraft, no faster than this (rad/s2): the pilot's hand is on the stick.
const PULL_TURN := 0.25

var kg := 1000.0
var cg := Vector3(0, 0.8, 0)         # the load's centre of gravity, in its frame
var apex := 3.0                      # height of the ring the four legs meet in, in its frame
var pendant := 2.5                   # m of cable from the ring up to the hook
var drag_area := 3.0                 # drag coefficient x area, m2
var steady_kt := 90.0                # faster than this it starts to swing by itself
var half := Vector2(1.0, 1.5)        # half width and length

var pos := Vector3.ZERO              # of the centre of gravity
var vel := Vector3.ZERO
var yaw := 0.0
var yaw_rate := 0.0
var up := Vector3.UP                 # which way its top points
var hooked := true
var on_ground := false
var tension := 0.0                   # N in the cable, mean of the last step
var hook_at := Vector3.ZERO          # world, end of the last step
var broke := false                   # the cable snapped
var hits: Array[float] = []          # speeds (m/s) it struck the ground or an obstacle with
var _t := 0.0
var _air_t := 0.0


## Take the load as it stands: `xf` is its frame on the ground.
func setup(spec: Dictionary, xf: Transform3D) -> void:
	kg = spec["kg"]
	cg = spec["cg"]
	apex = spec["apex"]
	drag_area = spec["drag"]
	steady_kt = spec["max_kt"]
	half = spec["half"]
	pos = xf * cg
	up = xf.basis.y
	yaw = xf.basis.get_euler().y
	on_ground = true


## From the hook to the load's centre when the cable is straight.
func length() -> float:
	return pendant + apex - cg.y


## The load's frame in the world.
func frame() -> Transform3D:
	var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
	return Transform3D(b, pos - b * cg)


## How far the cable leans from straight down, rad.
func swing() -> float:
	return (hook_at - pos).angle_to(Vector3.UP) if hooked and not on_ground else 0.0


## `ground`: height at a point. `obstacles`: as HeliFlightModel.obstacles, or an empty Callable.
func step(dt: float, fm: HeliFlightModel, hook: Vector3, ground: Callable, obstacles := Callable()) -> void:
	_t += dt
	var start := fm.pos + fm.basis * hook
	var speed := fm.vel + fm.basis * fm.ang_vel.cross(hook)
	var wind := fm.wind_now()
	var n := maxi(1, ceili(dt / SUBSTEP))
	var h := dt / n
	var l := length()
	var k := kg * G / STRETCH
	var c := 2.0 * DAMPING * sqrt(k * kg * fm.mass / (kg + fm.mass))
	var pull := Vector3.ZERO
	var gy := float(ground.call(pos))
	for i in n:
		var acc := Vector3.DOWN * G
		hook_at = start + speed * (h * (i + 1))
		if hooked:
			var d := hook_at - pos
			var dist := d.length()
			if dist > l:
				var dir := d / dist
				var f := maxf(k * (dist - l) + c * (speed - vel).dot(dir), 0.0)
				if f > SNAP * kg * G:
					broke = true
					hooked = false
				else:
					acc += dir * (f / kg)
					pull += dir * f
		if not on_ground:
			acc += _air_force(wind) / kg
		vel += acc * h
		pos += vel * h
		_touch(gy, acc, h)
	pull /= n
	tension = pull.length()
	if hooked and not on_ground:
		fm.ext_force = -pull
		var side := fm.basis.inverse() * -pull
		var turn := Vector3(0, -PULL_ARM, 0).cross(Vector3(side.x, 0, side.z)) / fm.inertia
		fm.ext_moment = turn.limit_length(PULL_TURN) * fm.inertia
	elif hooked:
		# standing on the ground on a tight cable: it holds the aircraft back
		fm.ext_force = -pull
		fm.ext_moment = Vector3.ZERO
	else:
		fm.ext_force = Vector3.ZERO
		fm.ext_moment = Vector3.ZERO
	if obstacles.is_valid() and not on_ground:
		_strike(obstacles, dt)
	_turn(dt, wind, ground)


## Drag, and past its steady speed a sideways push that comes and goes with its own swing.
func _air_force(wind: Vector3) -> Vector3:
	var air := vel - wind
	var v := air.length()
	var q := 0.6 * v * v * drag_area
	if v < 1.0:
		return Vector3.ZERO
	var f := -air / v * q
	var wild := smoothstep(1.0, 1.25, v * HeliFlightModel.KT / steady_kt)
	if wild > 0.0:
		f += air.cross(Vector3.UP) / v * q * 0.8 * wild * sin(_t * sqrt(G / length()))
	return f


func _touch(gy: float, acc: Vector3, h: float) -> void:
	var low := gy + cg.y
	if pos.y > low:
		if pos.y > low + 0.05:
			on_ground = false
		return
	pos.y = low
	if vel.y < 0.0:
		if not on_ground and vel.y < -0.3:
			hits.append(-vel.y)
		vel.y = 0.0
	on_ground = true
	var flat := Vector2(vel.x, vel.z)
	var rub := FRICTION * maxf(-acc.y, 0.0) * h
	flat = flat.move_toward(Vector2.ZERO, rub)
	vel.x = flat.x
	vel.z = flat.y


## Houses and trunks stop it, tree crowns brush it.
func _strike(obstacles: Callable, dt: float) -> void:
	var r := minf(half.x, half.y)
	for o: Array in obstacles.call(pos, maxf(half.x, half.y) + 1.0):
		if o[1] == "foliage":
			if (o[0] as AABB).has_point(pos):
				vel *= exp(-0.8 * dt)
			continue
		var b := (o[0] as AABB).grow(r)
		if not b.has_point(pos):
			continue
		var depth := b.end.y - pos.y
		var n := Vector3.UP
		for f: Array in [[pos.x - b.position.x, Vector3.LEFT], [b.end.x - pos.x, Vector3.RIGHT],
				[pos.z - b.position.z, Vector3.FORWARD], [b.end.z - pos.z, Vector3.BACK]]:
			if f[0] < depth:
				depth = f[0]
				n = f[1]
		pos += n * depth
		var into := -vel.dot(n)
		if into > 0.0:
			if into > 1.0:
				hits.append(into)
			vel += n * into * 1.2


## It hangs in line with the cable, turns its length into the airflow, and lies on the slope once down.
func _turn(dt: float, wind: Vector3, ground: Callable) -> void:
	var want := Vector3.UP
	if on_ground:
		var e := 1.0
		want = Vector3(float(ground.call(pos - Vector3(e, 0, 0))) - float(ground.call(pos + Vector3(e, 0, 0))), 2.0 * e,
			float(ground.call(pos - Vector3(0, 0, e))) - float(ground.call(pos + Vector3(0, 0, e)))).normalized()
		yaw_rate *= exp(-6.0 * dt)
	elif hooked and tension > kg * G * 0.1:
		want = (hook_at - pos).normalized()
	up = up.slerp(want, 1.0 - exp(-dt * 7.0)).normalized()
	if not on_ground:
		var air := vel - wind
		var v2 := air.x * air.x + air.z * air.z
		if v2 > 4.0:
			yaw_rate -= sin(yaw - atan2(-air.x, -air.z)) * minf(v2 * 0.0012, 1.5) * dt
		yaw_rate += 0.02 * sin(_t * 0.23) * dt
	yaw_rate *= exp(-SPIN_DAMPING * dt)
	yaw = wrapf(yaw + yaw_rate * dt, -PI, PI)
