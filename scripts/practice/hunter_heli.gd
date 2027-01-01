class_name HunterHeli
extends AttackHeli
## A Mi-24V of the practice fights: it circles round where the player is, and once he flies (or drives a vehicle) it
## goes for him with the gun in its nose, and with rockets when he is on the ground. The fight itself is EnemyHeli's; like an
## AttackHeli it has no pad and leaves over the border when it is hurt, empty or finds nobody.

const FAST := 68.0                   # m/s on the way in
const SLOW_FROM := 1100.0            # m: from here it slows down and shoots
const GUN_SPEED := 42.0
const PAST := 230.0                  # m: it turns away


func arm() -> void:
	super()
	capital = {"name": "practice"}
	patrol_radius = 1500.0
	patrol_speed = 50.0
	set_state("patrol")


func think(wing: EnemyAirWing, dt: float) -> void:
	if strike.hold_fire and not strike.targets.call().is_empty():
		_quiet = 0.0                  # flies about as a target for as long as somebody hunts it
	super(wing, dt)


## The gun in the nose turns only 60 degrees to a side, so no circling round him as the ones with door guns do: fast up to
## him, straight at him while it fires, past him and round again.
func _gun_orbit(wing: EnemyAirWing, _dt: float) -> void:
	var tp := wing.target_point(target)
	var d := _flat(tp - heli.fm.pos).length()
	if d < PAST:
		_orbit_dir = -_orbit_dir
		_break_off(tp)
		return
	var gh := float(heli.fm.ground_height.call(tp))
	pilot.fly_to(tp, FAST if d > SLOW_FROM else GUN_SPEED, clampf(tp.y - gh + 25.0, 50.0, 1500.0))


func _engage(wing: EnemyAirWing) -> void:
	pilot.aim_hold_y = INF
	if _rockets_for(target):
		set_state("run_in")
		_running_out = false
		pilot.fly_to(wing.target_point(target), 45.0, RUN_HEIGHT)
	else:
		set_state("guns")


func _after_attack(wing: EnemyAirWing) -> void:
	target = wing.pick_target(self)
	if target != null:
		_engage(wing)
	else:
		_patrol_leg(wing)
		set_state("patrol")
