class_name AttackHeli
extends EnemyHeli
## An attack helicopter on its way to a target and back (the Mi-24V and the AH-1F), not one with a pad at a capital: it comes
## low over the ground, stops short of the target to send off its guided missiles, makes rocket passes with
## its nose gun firing, and goes home. The rocket passes and the gunner are EnemyHeli's. AirStrike owns it.

const LOW := 32.0                    # m over the woods and hills
const CRUISE := 66.0                 # m/s, or what a slower one can keep up
const STAND_OFF := Vector2(1700.0, 3300.0)      # m: the missiles go between these
const MISSILES := 2                  # a visit
const AIMED := deg_to_rad(4.0)
const RUN_SPEED := 64.0
const RUN_LOW := 150.0               # m over the ground on the run in
const RUN_OUT := 2700.0              # m it flies out before it turns back in
const OPEN_FIRE := 1650.0            # m: the nose goes on the target
const SALVOS := Vector2i(6, 9)       # a pass, one rocket from each pod at a time

var strike: AirStrike
var passes := 0
var max_passes := 3
var gone := false
var cruise := CRUISE
var _missiles_left := MISSILES
var _msl_target: Variant = null


func _init(seed_value: int) -> void:
	super._init(seed_value)
	state = "ingress"


func arm() -> void:
	cruise = cruise_of(heli.def)
	heli.missiles.target_point = func() -> Vector3:
		return strike.point(_msl_target) if _msl_target != null else Vector3.INF


static func cruise_of(d: AircraftDef) -> float:
	return minf(CRUISE, float(d.flight["top_speed_kt"]) * 0.5144 * 0.88)


func think(wing: EnemyAirWing, dt: float) -> void:
	super.think(wing, dt)
	var fm := heli.fm
	match state:
		"ingress":
			target = strike.pick(self)
			if target == null:
				_go_home()
				return
			var p := strike.point(target)
			pilot.fly_to(p, cruise, LOW)
			_door_guns(wing, dt)
			if _flat(p - fm.pos).length() < STAND_OFF.y:
				if _missiles_left > 0 and heli.missiles.left > 0:
					set_state("missiles")
				else:
					_engage(wing)
		"missiles":
			if heli.missiles.in_flight() == 0 and (target == null or not strike.valid(target)):
				target = strike.pick(self)
			if target == null or _should_go_home():
				_go_home()
				return
			var p := strike.point(target)
			var d := _flat(p - fm.pos).length()
			# it slows down with the nose on the target, high enough to see it
			pilot.aim_at(p, -4.0, 45.0)
			pilot.aim_hold_y = maxf(p.y + 70.0, float(fm.ground_height.call(fm.pos)) + 55.0)
			var away := heli.missiles.in_flight()
			if away == 0 and _missiles_left > 0 and heli.missiles.left > 0 and d > STAND_OFF.x * 0.6 \
					and _facing(p) < AIMED and wing.can_see(heli.aim_point(), p + Vector3(0, 1.5, 0)):
				_msl_target = target
				if heli.missiles.fire() == "":
					_missiles_left -= 1
			if (away == 0 and (_missiles_left <= 0 or heli.missiles.left == 0)) or d < STAND_OFF.x * 0.6 or _t > 60.0:
				_engage(wing)
		"approach":
			if not strike.valid(target):
				_after_attack(wing)
				return
			var p := strike.point(target)
			var d := _flat(p - fm.pos).length()
			_door_guns(wing, dt)
			if _should_go_home():
				_go_home()
			elif _running_out:
				if d > RUN_OUT or _t > 45.0:
					_running_out = false
					pilot.fly_to(p, minf(RUN_SPEED, cruise), RUN_LOW)
			elif d < OPEN_FIRE * 0.7:
				_run_out(p)
			elif d < OPEN_FIRE and _facing(p) < deg_to_rad(12.0):
				set_state("attack")
				_run_pitch = -6.0
				_volley_left = _rng.randi_range(SALVOS.x, SALVOS.y)
				pilot.aim_at(p, _run_pitch, 60.0)
			else:
				pilot.fly_to(p, minf(RUN_SPEED, cruise), RUN_LOW)
		"egress":
			target = null
			pilot.fly_to(strike.exit_point(), cruise, LOW)
			if _flat(fm.pos - strike.focus).length() > strike.GONE:
				gone = true
		"going_down", "dead":
			pass


func _engage(_wing: EnemyAirWing) -> void:
	pilot.aim_hold_y = INF
	if passes >= max_passes or heli.rockets.left <= 0:
		_go_home()
		return
	set_state("approach")
	var p := strike.point(target)
	if _flat(p - heli.fm.pos).length() < OPEN_FIRE * 1.1:
		_run_out(p)


func _run_out(p: Vector3) -> void:
	_running_out = true
	var away := _flat(heli.fm.pos - p).normalized()
	pilot.fly_to(p + Vector3(away.x, 0.0, away.y) * (RUN_OUT + 500.0), minf(RUN_SPEED, cruise), RUN_LOW * 0.6)


func _after_attack(wing: EnemyAirWing) -> void:
	passes += 1
	target = strike.pick(self)
	if target == null:
		_go_home()
	else:
		_engage(wing)


func _go_home() -> void:
	target = null
	pilot.aim_hold_y = INF
	set_state("egress")
	_guns_off()


func leash_center(_wing: EnemyAirWing) -> Vector3:
	return strike.focus


func short_name() -> String:
	return heli.def.display_name.get_slice(" ", 0)
