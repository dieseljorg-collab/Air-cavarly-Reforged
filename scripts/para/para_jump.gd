class_name ParaJump
extends RefCounted
## One paratrooper's jump, from his seat in the aircraft to his feet on the ground (SoldierBrain.jump). ParaDrop
## steps it, Soldier draws the man by it, and the canopy is a Parachute of its own.
##
## Inside he moves in the aircraft's frame (`at`, `yaw`), outside he is a ParachuteFall, on the ground he lands on
## his side, rolls over and gets out of his harness. Then he is an ordinary soldier again.

enum { SIT, UP, STAND, DOOR, EXIT, AIR, ROLL, GET_UP, DONE }

const RATE := 30.0                   # the clips' frames a second
const UP_TIME := 42.0 / RATE
const EXIT_TIME := 16.0 / RATE
const ROLL_TIME := 38.0 / RATE
const GET_UP_TIME := 84.0 / RATE
const SHOULDERS := 1.42              # m from his soles to where the risers hold him
const SHUFFLE := 1.5                 # m/s to the door with all that on
const TURN := 3.6                    # rad/s
const STATIC_LINE := 4.57            # m, 15 ft of yellow webbing
const LINE := 4.6                    # m he lets his rucksack down
const LOWER_AT := 75.0               # m over the ground
const READY_AT := 3.2                # s before he lands: feet and knees together
const LEAP := 2.2                    # m/s out of the door
const AISLE := 0.66                  # m from the middle of the cabin he shuffles along
const SILL := 0.28                   # m inside the skin he stands in the door

var brain: SoldierBrain
var stage := SIT
var t := 0.0                         # s in this stage
var side := 1.0                      # +1 the right door, -1 the left
var at := Vector3.ZERO               # in the aircraft, his boots
var yaw := 0.0
var seat := Vector3.ZERO
var seat_yaw := 0.0
var moving := false
var steerable := false               # the MC1-1B, for the player
var hooked := false                  # his static line is on the cable
var fall: ParachuteFall
var canopy: Parachute
var hook := Vector3.ZERO             # in the world: where his static line leaves the door
var ruck := 0.0                      # 0 on his legs, 1 at the end of its line
var touch := Vector3.INF             # where he landed
var slip := Vector3.ZERO             # m/s he pulls himself sideways to come down clear
var hurt := false                    # he will stay lying there
var wait := 0.0                      # s before he gets up from his seat
var _drift := Vector3.ZERO
var _lean := Vector3.UP              # which way his head points in the air
var _slipped := false


func _init(b: SoldierBrain) -> void:
	brain = b


func to(s: int) -> void:
	stage = s
	t = 0.0


## Still inside the aircraft.
func inside() -> bool:
	return stage <= EXIT


func in_air() -> bool:
	return stage == AIR


## Shuffles to `goal` (aircraft frame), then looks `want`. True once he is there.
func walk(dt: float, goal: Vector3, want: float, pace := SHUFFLE) -> bool:
	var way := goal - at
	way.y = 0.0
	var far := way.length()
	moving = far > 0.05
	if moving:
		at += way / far * minf(far, pace * dt)
		if far > 0.35:                                   # else he only squares up
			want = atan2(-way.x, -way.z)
	at.y = goal.y
	yaw = rotate_toward(yaw, want, TURN * dt)
	return not moving and absf(wrapf(want - yaw, -PI, PI)) < 0.06


## Out of the door: `x` the aircraft, `speed` its speed.
func leave(x: Transform3D, speed: Vector3) -> void:
	var feet := x * at
	fall = ParachuteFall.make("mc1" if steerable else "t10", feet + Vector3(0, SHOULDERS, 0), speed + x.basis.x * side * LEAP + Vector3(0, 0.4, 0))
	_lean = Vector3.UP
	hook = x * Vector3(at.x, at.y + 1.9, at.z)
	to(AIR)


func step_air(dt: float, wind: Vector3, plane: Transform3D, ground: float) -> void:
	t += dt
	if fall.stage == ParachuteFall.FALL:
		hook = plane * Vector3(at.x, at.y + 1.9, at.z)
		if fall.pos.distance_to(hook) > STATIC_LINE and fall.opening == INF:
			fall.open()
	fall.step(dt, wind)
	if fall.hanging():
		fall.pos += slip * dt
	var h := fall.pos.y - ground
	if fall.hanging() and h < LOWER_AT:
		ruck = minf(ruck + dt / 1.6, 1.0)
	var want := fall.up
	if fall.stage == ParachuteFall.FALL:
		want = (Vector3.UP * 1.2 - (fall.vel - wind).normalized()).normalized()
	_lean = _lean.slerp(want, 1.0 - exp(-dt * (5.0 if not fall.hanging() else 12.0))).normalized()
	_drift = fall.vel
	if h <= SHOULDERS * maxf(_lean.y, 0.5) + 0.02:
		touch = Vector3(fall.pos.x - _lean.x * SHOULDERS, ground, fall.pos.z - _lean.z * SHOULDERS)
		fall.land(ground + SHOULDERS)
		to(ROLL)


## Seconds until he is down.
func time_left(ground: float) -> float:
	return fall.time_to(ground + SHOULDERS) if fall and stage == AIR else 0.0


func ready() -> bool:
	return stage == AIR and fall.hanging() and time_left(touch_height()) < READY_AT


var _ground := 0.0

func touch_height() -> float:
	return _ground


## Once, on the way down: pick a clear place near where the wind takes him. `clear` is (point) -> bool.
func choose_spot(ground: float, wind: Vector3, clear: Callable) -> void:
	_ground = ground
	if _slipped or steerable or not fall.hanging() or fall.pos.y - ground > 90.0:
		return
	_slipped = true
	var left := maxf(time_left(ground), 1.0)
	var down := fall.pos + Vector3(wind.x, 0, wind.z) * left
	for r: float in [0.0, 5.0, 10.0, 16.0, 22.0, 30.0]:
		for i in (1 if r == 0.0 else 10):
			var q := down + Vector3(cos(TAU * i / 10.0 + r), 0, sin(TAU * i / 10.0 + r)) * r
			if clear.call(q):
				slip = (Vector3(q.x - down.x, 0, q.z - down.z) / left).limit_length(3.5)
				return


func step_ground(dt: float) -> void:
	t += dt
	if stage == ROLL:
		touch += Vector3(_drift.x, 0, _drift.z) * dt * 0.5 * maxf(0.0, 1.0 - t / 0.5)
		if t >= ROLL_TIME:
			to(GET_UP)
			fall.heading = wrapf(fall.heading + PI, -PI, PI)
	elif stage == GET_UP and t >= GET_UP_TIME:
		to(DONE)


## Where his boots are and how he stands or hangs, in the world. `plane` is the aircraft he is in.
func frame(plane: Transform3D, ahead := 0.0) -> Transform3D:
	if stage <= EXIT:
		return plane * Transform3D(Basis(Vector3.UP, yaw), at)
	if stage == AIR:
		var b := Basis(Quaternion(Vector3.UP, _lean)) * Basis(Vector3.UP, fall.heading)
		return Transform3D(b, fall.pos + fall.vel * ahead - _lean * SHOULDERS)
	var k := clampf(t / 0.25, 0.0, 1.0) if stage == ROLL else 1.0
	return Transform3D(Basis(Quaternion(Vector3.UP, _lean.slerp(Vector3.UP, k).normalized())) * Basis(Vector3.UP, fall.heading), touch)


## [clip, speed, blend] for Soldier.
func clip() -> Array:
	match stage:
		SIT:
			return ["JumpSit", 1.0, 0.3]
		UP:
			return ["JumpUp", 1.0, 0.1]
		STAND:
			return ["JumpShuffle", 1.3, 0.15] if moving else ["JumpStand", 1.0, 0.25]
		DOOR:
			return ["JumpShuffle", 1.5, 0.15] if moving else ["JumpDoor", 1.0, 0.25]
		EXIT:
			return ["JumpExit", 1.0, 0.06]
		AIR:
			if not fall.hanging():
				return ["JumpFall", 1.0, 0.15]
			return ["JumpReady", 1.0, 0.5] if ready() else ["JumpHang", 1.0, 0.7]
		ROLL:
			return ["JumpRoll", 1.0, 0.05]
	return ["JumpGetUp", 1.0, 0.0]


## His main pack is still closed.
func packed() -> bool:
	return fall == null or fall.stage < ParachuteFall.STREAM
