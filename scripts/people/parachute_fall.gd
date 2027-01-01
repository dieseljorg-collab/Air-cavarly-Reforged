class_name ParachuteFall
extends RefCounted
## A person falling, and hanging under a round canopy. No nodes in here: whoever owns it calls step() and draws it with a
## Parachute. Used by the paratroopers and by the ejection seats.
##
## FALL: the body alone in the air. STREAM: the canopy comes out of its pack and the lines stretch. FILL: it fills and
## brakes him. OPEN: hanging under it. DOWN: on the ground.

enum { FALL, STREAM, FILL, OPEN, DOWN }

const G := 9.81
const TERMINAL := 53.0                # m/s, a body falling flat
const FILL_SPEED := 130.0             # m/s: a canopy opened faster than this would burst, so it waits
const SWING := 9.0                    # m from the man to the middle of his canopy

var pos := Vector3.ZERO               # between his shoulders
var vel := Vector3.ZERO
var stage := FALL
var opening := INF                    # s until the canopy is pulled out; INF: by hand, with open()
var stream_time := 0.7
var fill_time := 1.5
var shock := 5.0                      # g, the hardest the opening pulls (spreader, sleeve, reefed skirt)
var sink := 6.9                       # m/s under the full canopy: T-10C with a soldier and his kit
var glide := 0.0                      # m/s forward; the MC1-1B's openings push it along
var turn_rate := 0.0                  # rad/s at a full pull on one line
var heading := 0.0                    # yaw the canopy looks to (0 = -Z, as in Node3D.rotation.y)
var left := 0.0                       # 0..1, how far each steering line is pulled
var right := 0.0
var fill := 0.0                       # 0..1 how full the canopy is
var stream := 0.0                     # 0..1 how far it is out of the pack
var age := 0.0                        # s in this stage
var up := Vector3.UP                  # from the man to his canopy
var load_g := 0.0                     # what the harness pulls him with just now

var _lean := Vector3.ZERO             # speed of `up`
var _spin := 0.0


## "t10": round, drifts with the wind. "mc1": the steerable one. "pilot": the 28 ft canopy of an ejection seat.
static func make(kind: String, at: Vector3, speed: Vector3) -> ParachuteFall:
	var f := ParachuteFall.new()
	f.pos = at
	f.vel = speed
	match kind:
		"mc1":
			f.sink = 6.1
			f.glide = 4.1                                 # 8 knots
			f.turn_rate = TAU / 8.5
		"pilot":
			f.sink = 6.4
			f.stream_time = 0.35
			f.fill_time = 1.1
			f.shock = 14.0
	if Vector2(speed.x, speed.z).length() > 1.0:
		f.heading = atan2(-speed.x, -speed.z)
	return f


## Pull the canopy out now, or `after` seconds from now.
func open(after := 0.0) -> void:
	if stage == FALL:
		opening = after


func falling() -> bool:
	return stage != DOWN


## Under a canopy that carries him.
func hanging() -> bool:
	return stage == OPEN or (stage == FILL and fill > 0.6)


func step(dt: float, wind := Vector3.ZERO) -> void:
	if stage == DOWN:
		return
	age += dt
	var air := vel - wind
	match stage:
		FALL:
			opening -= dt
			if opening <= 0.0 and air.length() < FILL_SPEED:
				_to(STREAM)
		STREAM:
			stream = clampf(age / stream_time, 0.0, 1.0)
			if stream >= 1.0:
				_to(FILL)
		FILL:
			fill = clampf(age / fill_time, 0.0, 1.0)
			if fill >= 1.0:
				_to(OPEN)
	if stage >= FILL:
		_steer(dt)
	# the canopy flies forward by itself; drag pulls him towards the way it flies
	var brake := minf(left, right)
	var ahead := Vector3(-sin(heading), 0.0, -cos(heading)) * glide * fill * (1.0 - brake)
	var body := G / (TERMINAL * TERMINAL)
	# area grows slowly at first: the top fills before the skirt opens
	var s := sink * (1.0 + 0.10 * absf(left - right) - 0.06 * brake)
	var k := body + (G / (s * s) - body) * pow(fill, 2.6) + body * 1.5 * stream
	var rel := air - ahead
	var v := rel.length()
	var old := rel
	if v > 0.01:
		rel *= 1.0 / (1.0 + k * v * dt)               # stays calm at any speed and time step
		var most := shock * G * dt
		if stage >= STREAM and old.distance_to(rel) > most:
			rel = old.move_toward(rel, most)
	load_g = old.distance_to(rel) / maxf(dt, 1e-5) / G
	vel = rel + ahead + wind + Vector3.DOWN * G * dt
	pos += vel * dt
	_swing(dt, -(rel + ahead * 0.35))


## Seconds until he is at height `ground` at the speed he has now.
func time_to(ground: float) -> float:
	return (pos.y - ground) / maxf(-vel.y, 0.1)


func land(ground: float) -> void:
	pos.y = ground
	left = 0.0
	right = 0.0
	_to(DOWN)


## How he hangs: his feet away from the canopy, his front to `heading`.
func hang_basis() -> Basis:
	return Basis(Quaternion(Vector3.UP, up)) * Basis(Vector3.UP, heading)


func _to(s: int) -> void:
	stage = s
	age = 0.0


func _steer(dt: float) -> void:
	_spin = lerpf(_spin, (left - right) * turn_rate * fill, 1.0 - exp(-dt * 2.2))
	heading = wrapf(heading + _spin * dt, -PI, PI)


## He swings under his canopy like a weight on a 9 m line; while it streams it simply trails behind him.
func _swing(dt: float, pull: Vector3) -> void:
	if stage == FALL or pull.length() < 0.1:
		return
	var w := lerpf(7.0, sqrt(G / SWING), fill)
	var damp := lerpf(1.0, 0.16, fill)
	var want := pull.normalized()
	if absf(left - right) > 0.1:                              # a turn throws him outwards
		want = (want + Vector3(-cos(heading), 0.0, sin(heading)) * (left - right) * 0.16 * fill).normalized()
	if stage == STREAM and age < dt * 1.5:
		up = want
		_lean = Vector3.ZERO
	var n := ceili(dt * 30.0)
	for i in n:
		var h := dt / n
		_lean += ((want - up) * w * w - _lean * 2.0 * damp * w) * h
		up = (up + _lean * h).normalized()
	_lean -= up * _lean.dot(up)
