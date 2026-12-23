class_name TankBrain
extends VehicleBrain
## The M1A1 the player drives and fights (TankDirector). It is a VehicleBrain like any other in
## the MotorPool, so the enemy sees it, shoots at it and meets its armour the usual way; only
## the driving and the gun come from the player. Plain data and logic, no scene nodes.
##
## Driving: tracks, so it pivots on the spot; 1500 hp for 57 t, so it pulls hard from rest, slows
## on a climb and tops out near 67 km/h. It fords 1.2 m of water, knocks down mud walls and trees
## and is stopped by buildings and steep ground.
## Gunnery: the turret and gun are stabilised: they hold the world direction asked for (aim_yaw,
## aim_pitch) while the hull turns and pitches under them, as fast as the drives allow.
## Main gun: 120 mm, SABOT (armour) or HEAT (everything else), loaded by hand in LOAD_TIME.

const GRAVITY := 9.81
const FORWARD_SPEED := 18.5          # m/s (67 km/h)
const REVERSE_SPEED := 8.5
const POWER := 14.0                  # W/kg at the sprockets
const TRACTION := 2.6                # m/s^2 at most, on the flat
const ROLLING := 0.45                # m/s^2 lost in the tracks
const BRAKES := 5.5
const PIVOT_RATE := 0.75             # rad/s standing still
const FAST_RATE := 0.3               # rad/s flat out
const MAX_CLIMB := deg_to_rad(33.0)
const FORD_DEPTH := 1.2
const CIRCLE := 1.75                 # m: it collides as two circles this big, this far fore and aft
const CIRCLE_AT := 2.1
const CRUSH_SPEED := 1.2

const TRAVERSE := deg_to_rad(42.0)   # rad/s
const ELEVATE := deg_to_rad(25.0)
const GUN_DOWN := deg_to_rad(-10.0)
const GUN_UP := deg_to_rad(20.0)
const CUPOLA_RATE := 2.4
const M2_DOWN := deg_to_rad(-10.0)
const M2_UP := deg_to_rad(65.0)

const LOAD_TIME := 5.5
const SHELLS := {"sabot": 22, "heat": 18}
const ROUND := {"sabot": "120x570", "heat": "120heat"}
const COAX_ROUNDS := 4000
const M2_ROUNDS := 900
const COAX_GAP := 0.08
const M2_GAP := 0.11

## Where the moving parts are, each from the one it sits on (Godot frame, as in m1a1.glb).
const RING := Vector3(0.0, 1.53, -0.12)
const TRUNNION := Vector3(0.0, 0.37, -1.38)
const MUZZLE := Vector3(0.0, 0.0, -4.46)
const COAX := Vector3(0.313, 0.145, -1.25)
const CUPOLA := Vector3(0.48, 0.86, 0.42)
const M2_AT := Vector3(-0.04, 0.325, -0.42)
const M2_MUZZLE := Vector3(0.0, 0.08, -1.47)

## What the player asks for: -1..1.
var throttle := 0.0
var steer := 0.0
## The world direction the gun is to hold, and the commander's .50 (yaw 0 = -Z, radians).
var aim_yaw := 0.0
var aim_pitch := 0.0
var m2_aim_yaw := 0.0
var m2_aim_pitch := 0.0

var attitude := Basis.IDENTITY       # the hull: heading, slope, squat and recoil
var turret := 0.0                    # on the hull, radians
var gun := 0.0
var cupola := 0.0                    # on the turret
var m2 := 0.0
var turret_rate := 0.0               # how fast the turret is turning (sound)
var yaw_rate := 0.0
var recoil := 0.0                    # 1 as the gun fires, back to 0
var track_l := 0.0                   # metres each track has run
var track_r := 0.0
var crunched := 0.0                  # > 0 just after hitting something solid
var blocked := ""                    # "water" | "slope" | "": what stops it now

var loaded := "heat"
var wanted := "heat"                 # what the loader puts in next
var load_left := 0.0
var shells := SHELLS.duplicate()
var coax_left := COAX_ROUNDS
var m2_left := M2_ROUNDS

## (at, along: Vector3) -> void: the hull pushes into something there (walls, trees).
var crush: Callable
var water_level := -INF

var _coax_cd := 0.0
var _m2_cd := 0.0
var _pitch := 0.0
var _roll := 0.0
var _squat := 0.0
var _rock := Vector2.ZERO            # recoil rocking the hull: pitch, roll
var _rock_v := Vector2.ZERO
var _settled := false


func _init(p_id: int, p_team: int, at: Vector3, p_heading: float) -> void:
	super(p_id, p_team, "m1a1", at, p_heading)
	player = true
	aim_yaw = p_heading
	m2_aim_yaw = p_heading
	attitude = Basis(Vector3.UP, p_heading)


# --- where things are ------------------------------------------------------------------------
func hull_xf() -> Transform3D:
	return Transform3D(attitude, pos)


func turret_xf() -> Transform3D:
	return hull_xf() * Transform3D(Basis(Vector3.UP, turret), RING)


func gun_xf() -> Transform3D:
	return turret_xf() * Transform3D(Basis(Vector3.RIGHT, gun), TRUNNION)


func cupola_xf() -> Transform3D:
	return turret_xf() * Transform3D(Basis(Vector3.UP, cupola), CUPOLA)


func m2_xf() -> Transform3D:
	return cupola_xf() * Transform3D(Basis(Vector3.RIGHT, m2), M2_AT)


func bore() -> Vector3:
	return -gun_xf().basis.z


static func direction(yaw: float, pitch: float) -> Vector3:
	return Vector3(-sin(yaw) * cos(pitch), sin(pitch), -cos(yaw) * cos(pitch))


## Lay the main gun on a point (the drives take it there).
func aim_at(p: Vector3) -> void:
	var d := p - gun_xf().origin
	aim_yaw = atan2(-d.x, -d.z)
	aim_pitch = atan2(d.y, Vector2(d.x, d.z).length())


func aim_m2_at(p: Vector3) -> void:
	var d := p - m2_xf().origin
	m2_aim_yaw = atan2(-d.x, -d.z)
	m2_aim_pitch = atan2(d.y, Vector2(d.x, d.z).length())


## How far the bore still is from where it was told to point (radians).
func lay_error() -> float:
	return bore().angle_to(direction(aim_yaw, aim_pitch))


## With a crew it is never parked: standing still, the turret turns and the loader works.
func parked() -> bool:
	return speed == 0.0 and not crewed() and recoil <= 0.0


func crewed() -> bool:
	return not destroyed and driver() != null and driver().state == SoldierBrain.State.IN_VEHICLE


# --- one step --------------------------------------------------------------------------------
func update(dt: float, obstacles: Array[AABB], ground: Callable) -> void:
	crunched = maxf(crunched - dt, 0.0)
	_drive(dt, obstacles, ground)
	_sit(dt, ground)
	if crewed():
		_lay(dt)
		_serve(dt)
	recoil = move_toward(recoil, 0.0, dt * 1.6)


func _drive(dt: float, obstacles: Array[AABB], ground: Callable) -> void:
	var on := crewed()
	var want := clampf(throttle, -1.0, 1.0) if on else 0.0
	var turn := clampf(steer, -1.0, 1.0) if on else 0.0
	var top := FORWARD_SPEED if want >= 0.0 else REVERSE_SPEED
	var target := want * top * (1.0 - 0.25 * absf(turn))
	var grade := GRAVITY * sin(_pitch)           # pulls back while climbing
	var was := speed
	if absf(want) < 0.05 or signf(target) * speed < -0.2:
		# off the throttle or asking for the other way: brakes, which also hold it on a slope
		speed = move_toward(speed, 0.0, (BRAKES if absf(want) >= 0.05 or not on else BRAKES * 0.55) * dt)
	elif absf(speed) > absf(target):
		speed = move_toward(speed, target, 2.0 * dt)
	else:
		var along := signf(target)
		var hold := maxf(grade * along, 0.0)
		var push := minf(TRACTION + hold, POWER / maxf(absf(speed), 0.5)) - ROLLING - grade * along
		speed = move_toward(speed, target, maxf(push, 0.0) * dt) if push > 0.0 else move_toward(speed, 0.0, -push * dt)
	_squat = lerpf(_squat, clampf((speed - was) / maxf(dt, 0.001), -5.0, 3.0) * 0.008, 1.0 - exp(-dt * 5.0))
	# neutral steer on the spot, gentler as it speeds up; the wheel works backwards in reverse
	var k := clampf(absf(speed) / FORWARD_SPEED, 0.0, 1.0)
	var rate := -turn * lerpf(PIVOT_RATE, FAST_RATE, sqrt(k)) * (-1.0 if speed < -0.5 else 1.0)
	yaw_rate = lerpf(yaw_rate, rate, 1.0 - exp(-dt * 5.0))
	if absf(yaw_rate) < 0.001:
		yaw_rate = 0.0
	heading = wrapf(heading + yaw_rate * dt, -PI, PI)
	track_l += (speed + yaw_rate * 1.4) * dt
	track_r += (speed - yaw_rate * 1.4) * dt
	blocked = ""
	if absf(speed) < 0.01 and yaw_rate == 0.0:
		return
	var next := pos + forward() * speed * dt
	if absf(speed) > 0.01:
		var ahead := next + forward() * signf(speed) * 3.2
		var h0 := float(ground.call(pos.x, pos.z))
		var h1 := float(ground.call(ahead.x, ahead.z))
		if h1 < water_level - FORD_DEPTH and h1 < h0:
			blocked = "water"
		elif atan2(h1 - h0, 3.2) > MAX_CLIMB:
			blocked = "slope"
		if blocked != "":
			speed = 0.0
			next = pos
	pos = _clear(next, obstacles)


## Out of the walls and other boxes: what gives way is crushed, the rest stops the tank.
func _clear(p: Vector3, obstacles: Array[AABB]) -> Vector3:
	var f := forward()
	var push := Vector3.ZERO
	for side: float in [1.0, -1.0]:
		var c := p + f * CIRCLE_AT * side
		var out := CombatMath.push_out(c, obstacles, CIRCLE)
		var d := Vector3(out.x - c.x, 0.0, out.z - c.z)
		if d.length() < 0.02:
			continue
		if crush.is_valid() and absf(speed) > CRUSH_SPEED and d.dot(f * signf(speed)) < 0.0:
			crush.call(c - d.normalized() * CIRCLE, f * signf(speed))
		push += d
	if push != Vector3.ZERO:
		if absf(speed) > 2.0 and crunched <= 0.0:
			crunched = 0.6
		speed *= 0.6 if push.normalized().dot(f * signf(speed)) < -0.3 else 0.97
	return p + push


## On the ground: height, slope, squat under power and the rock of the gun.
func _sit(dt: float, ground: Callable) -> void:
	var f := forward()
	var r := right()
	var at := func(o: Vector3) -> float: return float(ground.call(pos.x + o.x, pos.z + o.z))
	var hf: float = at.call(f * 2.7)
	var hb: float = at.call(f * -2.7)
	var hl: float = at.call(r * -1.4)
	var hr: float = at.call(r * 1.4)
	var mid: float = at.call(Vector3.ZERO)
	var y := maxf(mid, maxf((hf + hb) * 0.5, (hl + hr) * 0.5))
	var k := 1.0 - exp(-dt * 9.0) if _settled else 1.0
	pos.y = lerpf(pos.y, y, k) if absf(pos.y - y) < 3.0 else y
	_pitch = lerp_angle(_pitch, atan2(hf - hb, 5.4), k)
	_roll = lerp_angle(_roll, atan2(hl - hr, 2.8), k)
	_settled = true
	_rock_v += (-_rock * 90.0 - _rock_v * 9.0) * dt
	_rock += _rock_v * dt
	attitude = Basis(Vector3.UP, heading) * Basis(Vector3.RIGHT, _pitch + _squat + _rock.x) * Basis(Vector3.FORWARD, _roll + _rock.y)


func slope() -> float:
	return _pitch


## Turret, gun and the commander's .50 towards where they are told to point.
func _lay(dt: float) -> void:
	var d := attitude.inverse() * direction(aim_yaw, aim_pitch)
	var step := wrapf(atan2(-d.x, -d.z) - turret, -PI, PI)
	var turned := clampf(step, -TRAVERSE * dt, TRAVERSE * dt)
	turret = wrapf(turret + turned, -PI, PI)
	turret_rate = turned / maxf(dt, 0.001)
	# over the back deck the gun can't go down
	var low := GUN_DOWN if absf(turret) < 2.2 else 0.0
	gun = move_toward(gun, clampf(asin(clampf(d.y, -1.0, 1.0)), low, GUN_UP), ELEVATE * dt)
	var t := turret_xf().basis.inverse() * direction(m2_aim_yaw, m2_aim_pitch)
	cupola = wrapf(cupola + clampf(wrapf(atan2(-t.x, -t.z) - cupola, -PI, PI), -CUPOLA_RATE * dt, CUPOLA_RATE * dt), -PI, PI)
	m2 = move_toward(m2, clampf(asin(clampf(t.y, -1.0, 1.0)), M2_DOWN, M2_UP), CUPOLA_RATE * dt)


## The loader and the machine guns' rate of fire.
func _serve(dt: float) -> void:
	_coax_cd = maxf(_coax_cd - dt, 0.0)
	_m2_cd = maxf(_m2_cd - dt, 0.0)
	if load_left > 0.0:
		load_left -= dt
		if load_left <= 0.0:
			load_left = 0.0
			if int(shells[wanted]) > 0:
				shells[wanted] -= 1
				loaded = wanted
	elif loaded == "" and int(shells[wanted]) > 0:
		load_left = LOAD_TIME


## SABOT / HEAT: what goes in next. A round already in the breech is taken out first.
func choose(kind: String) -> void:
	if kind == wanted:
		return
	wanted = kind
	if loaded != "" and loaded != kind:
		if int(shells[kind]) <= 0:
			return
		shells[loaded] += 1
		loaded = ""
		load_left = LOAD_TIME
	elif load_left > 0.0:
		load_left = LOAD_TIME


## Pull the trigger on the main gun: the cartridge that leaves (Ballistics id), or "".
func fire_main() -> String:
	if loaded == "" or not crewed():
		return ""
	var id: String = ROUND[loaded]
	loaded = ""
	if int(shells[wanted]) <= 0:
		wanted = "heat" if wanted == "sabot" else "sabot"
	recoil = 1.0
	# the hull rocks away from the shot, less across its length than its width
	_rock_v += Vector2(cos(turret), -sin(turret) * 1.4) * 0.42
	return id


func fire_coax() -> bool:
	if _coax_cd > 0.0 or coax_left <= 0 or not crewed():
		return false
	_coax_cd = COAX_GAP
	coax_left -= 1
	return true


func fire_m2() -> bool:
	if _m2_cd > 0.0 or m2_left <= 0 or not crewed():
		return false
	_m2_cd = M2_GAP
	m2_left -= 1
	return true


func rearmed() -> bool:
	return shells["sabot"] + shells["heat"] + (1 if loaded != "" else 0) >= SHELLS["sabot"] + SHELLS["heat"] \
		and coax_left >= COAX_ROUNDS and m2_left >= M2_ROUNDS


func rearm() -> void:
	shells = SHELLS.duplicate()
	if loaded != "":
		shells[loaded] -= 1
	coax_left = COAX_ROUNDS
	m2_left = M2_ROUNDS


## A shaped charge striking the tank does what the armour there lets it: next to nothing on the
## frontal arc, a real hole in the engine at the back.
func take_damage(amount: float, is_blast: bool, direct := false) -> bool:
	if is_blast and direct and last_blast_at != Vector3.INF:
		amount *= blast_share(last_blast_at)
	return super(amount, is_blast, direct)


func blast_share(at: Vector3) -> float:
	var d := Basis(Vector3.UP, heading).inverse() * (at - pos)
	d.y = 0.0
	if d.length() < 0.5:
		return 0.5                           # down on the roof
	var a := absf(atan2(d.x, -d.z))
	if a < deg_to_rad(35.0):
		return 0.08
	return 0.7 if a > deg_to_rad(145.0) else 0.4


## The crew: they are in the enemy's sights (the gunner, as in any armoured car) but the player
## does the fighting, so they do nothing on their own.
class Crew:
	extends SoldierBrain

	func update(_dt: float, _world) -> void:
		moving = false
		firing = false
