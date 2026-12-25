class_name CargoLoad
extends RefCounted
## One pallet of cargo from the hold of an aeroplane to the ground: it stands on the rollers, rolls aft and
## off the ramp, and then either comes down under parachutes, slides along the ground behind its drag
## parachute (a low pass), or simply rolls off behind the aeroplane as it taxies. Plain math, no scene nodes.
##
## Its frame is that of the vehicle on it: -Z its front, +Y up, origin where the wheels stand. The pallet
## is PALLET thick below that.

enum { HOLD, ROLL, AIR, GROUND, DOWN }

const G := HeliFlightModel.G
const PALLET := 0.10
const ROLLERS := 0.03                # of its weight
const PUSH := 0.9                    # m/s2: the crew's shove when nothing else moves it
const SINK := 7.5                    # m/s under a full canopy (the real ones: 7 to 8.5)
const SHOCK := 3.0 * G               # the most the opening canopy pulls
const TUG := 11.0                    # m/s2 the extraction parachute pulls with at TUG_SPEED
const TUG_SPEED := 67.0
const DRAG_TUG := 6.0                # the same parachute behind a load that slides
const SLIDE := 0.55                  # friction on the ground
const COLLAPSE := 3.0                # s an empty canopy takes to fall over
const LIE := 14.0                    # s it lies there before it is gathered in

var kg := 1000.0
var half := Vector2(0.6, 0.6)        # half width and length
var by_tug := false                  # an extraction parachute pulls it out (vehicles, and every low pass)
var low_pass := false
var state := HOLD
var z := 0.0                         # its middle in the aircraft, m aft
var v := 0.0                         # m/s aft in the aircraft
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var yaw := 0.0
var up := Vector3.UP
var pull := Vector3.UP               # from the load to its canopy
var fill := 0.0                      # 0 packed .. 1 round
var tug := 0.0                       # the same for the extraction parachute
var fallen := 0.0                    # s since the canopy lost its load
var pressed := 0.0                   # 0..1: the pallet has settled into the ground
var hits: Array[float] = []          # speeds (m/s) it struck the ground or something else with
var _t := 0.0                        # s since it left the ramp


func setup(spec: Dictionary, p_by_tug: bool) -> void:
	kg = spec["kg"]
	half = spec["half"]
	by_tug = p_by_tug


## Along the hold: `aft` is what the aircraft's own movement does to it, m/s2.
func roll(dt: float, aft: float, airspeed: float, flying: bool) -> void:
	_t += dt
	var a := maxf(aft - ROLLERS * G, PUSH)
	if by_tug and flying:
		tug = minf(tug + dt / 0.7, 1.0)
		a += TUG * tug * pow(airspeed / TUG_SPEED, 2.0)
	v = maxf(v + a * dt, 0.3)
	z += v * dt


## Off the ramp: from here on it is on its own.
func leave(xf: Transform3D, speed: Vector3, flying: bool) -> void:
	pos = xf.origin
	vel = speed
	yaw = xf.basis.get_euler().y
	up = xf.basis.y
	pull = Vector3.UP if vel.length() < 1.0 else -vel.normalized()
	state = AIR
	_t = 0.0
	if not flying:
		low_pass = true               # no parachute for it
		by_tug = false


## Seconds from the ramp until its canopy starts to open, and until it is round.
func _delay() -> float:
	return 0.9 if by_tug else 0.3


func _open_time() -> float:
	return 2.4 if by_tug else 1.8


func step(dt: float, wind: Vector3, ground: Callable, obstacles := Callable()) -> void:
	_t += dt
	match state:
		AIR:
			_fall(dt, wind, ground)
		GROUND:
			_slide(dt, wind, ground)
		DOWN:
			pressed = minf(pressed + dt / 1.5, 1.0)
	if state in [GROUND, DOWN]:
		fallen += dt
	if obstacles.is_valid() and state in [AIR, GROUND] and vel.length() > 1.0:
		_strike(obstacles)


func _fall(dt: float, wind: Vector3, ground: Callable) -> void:
	vel.y -= G * dt
	var air := vel - wind
	var speed := air.length()
	if not low_pass:
		var s := clampf((_t - _delay()) / _open_time(), 0.0, 1.0)
		fill = s
		if by_tug:
			tug = 1.0 - smoothstep(0.0, 0.3, s)
		# drag that holds its weight at SINK, less while the canopy is still opening
		var a := G * speed * speed / (SINK * SINK) * lerpf(0.004, 1.0, s * s)
		vel -= air / maxf(speed, 0.01) * minf(minf(a, SHOCK + G) * dt, speed)
	elif by_tug:
		vel -= air / maxf(speed, 0.01) * DRAG_TUG * pow(speed / TUG_SPEED, 2.0) * dt
	pos += vel * dt
	if speed > 0.5:
		pull = pull.slerp(_safe(pull, -air / speed), 1.0 - exp(-dt * 5.0)).normalized()
	var want := Vector3.UP if low_pass else Vector3.UP.slerp(pull, clampf(fill * 2.0, 0.0, 0.85)).normalized()
	up = up.slerp(_safe(up, want), 1.0 - exp(-dt * 2.5)).normalized()
	var gy := float(ground.call(pos)) + PALLET
	if pos.y <= gy:
		pos.y = gy
		var n := _slope(ground)
		var into := -vel.dot(n)
		if into > 0.3:
			hits.append(into)
		vel += n * maxf(into, 0.0)
		state = GROUND
		fallen = 0.0


func _slide(dt: float, wind: Vector3, ground: Callable) -> void:
	var n := _slope(ground)
	vel = vel.slide(n)
	var speed := vel.length()
	var rub := SLIDE * G
	if low_pass and by_tug:
		rub += DRAG_TUG * pow((vel - wind).length() / TUG_SPEED, 2.0)
	vel = vel.move_toward(Vector3.ZERO, rub * dt)
	pos += vel * dt
	pos.y = float(ground.call(pos)) + PALLET
	up = up.slerp(n, 1.0 - exp(-dt * 9.0)).normalized()
	if low_pass and by_tug:
		tug = clampf(speed / 12.0, 0.0, 1.0)
		if speed > 1.0:
			pull = pull.slerp(_safe(pull, (-vel / speed + Vector3.UP * 0.1).normalized()), 1.0 - exp(-dt * 6.0)).normalized()
	else:
		# the empty canopy goes over with the wind
		var over := Vector3(wind.x, 0, wind.z)
		over = over.normalized() if over.length() > 0.5 else Vector3(sin(yaw), 0, cos(yaw))
		pull = pull.slerp(_safe(pull, (over + Vector3.UP * 0.04).normalized()), 1.0 - exp(-dt * 1.2)).normalized()
	if speed < 0.05 and up.dot(n) > 0.9995:
		vel = Vector3.ZERO
		state = DOWN


## Houses and trunks stop it, tree crowns brush it.
func _strike(obstacles: Callable) -> void:
	var r := minf(half.x, half.y)
	for o: Array in obstacles.call(pos, maxf(half.x, half.y) + 1.0):
		if o[1] == "foliage":
			continue
		var b := (o[0] as AABB).grow(r)
		if not b.has_point(pos):
			continue
		var depth := b.end.y - pos.y
		var n := Vector3.UP
		var side := INF                   # the nearest edge of what it is in, and the way there
		var off := Vector3.ZERO
		for f: Array in [[pos.x - b.position.x, Vector3.LEFT], [b.end.x - pos.x, Vector3.RIGHT],
				[pos.z - b.position.z, Vector3.FORWARD], [b.end.z - pos.z, Vector3.BACK]]:
			if f[0] < side:
				side = f[0]
				off = f[1]
			if f[0] < depth:
				depth = f[0]
				n = f[1]
		pos += n * depth
		var into := -vel.dot(n)
		if into > 0.0:
			if into > 1.0:
				hits.append(into)
			vel += n * into * 1.1
		if n == Vector3.UP:
			vel += off * maxf(3.0 - vel.dot(off), 0.0)      # it slides off the roof


func _slope(ground: Callable) -> Vector3:
	var e := 1.0
	return Vector3(float(ground.call(pos - Vector3(e, 0, 0))) - float(ground.call(pos + Vector3(e, 0, 0))), 2.0 * e,
		float(ground.call(pos - Vector3(0, 0, e))) - float(ground.call(pos + Vector3(0, 0, e)))).normalized()


## slerp has no way between opposite directions.
func _safe(from: Vector3, to: Vector3) -> Vector3:
	return to if from.dot(to) > -0.999 else (to + Vector3(0.05, 0.03, 0.02)).normalized()


## Where the vehicle on the pallet stands; the pallet sinks into the ground under it once it lies still.
func frame() -> Transform3D:
	var b := Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, yaw)
	return Transform3D(b, pos - Vector3(0, PALLET * 0.85 * pressed, 0))


func airborne() -> bool:
	return state == AIR


## Where this load would come down if it left an aircraft at `at` with `speed` now.
static func predict(spec: Dictionary, tugged: bool, lapes: bool, at: Vector3, speed: Vector3, wind: Vector3, ground: Callable) -> Vector3:
	var l := CargoLoad.new()
	l.setup(spec, tugged)
	l.low_pass = lapes
	l.leave(Transform3D(Basis.IDENTITY, at), speed, true)
	for i in 400:
		l.step(0.05, wind, ground)
		if l.state in [GROUND, DOWN]:
			if not lapes or l.vel.length() < 0.5:
				break
		elif l.fill >= 1.0 and l._t > l._delay() + l._open_time() + 3.0:
			# from here it only drifts with the wind
			var h := l.pos.y - float(ground.call(l.pos))
			return l.pos + Vector3(wind.x, 0, wind.z) * (h / SINK) - Vector3(0, h, 0)
	return l.pos
