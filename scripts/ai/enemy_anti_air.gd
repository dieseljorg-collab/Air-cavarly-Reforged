class_name EnemyAntiAir
extends RefCounted
## Enemy riflemen shooting at the helicopter. Plain logic with no scene nodes (ports to Unity):
## it decides who fires, when, and along which line; the caller traces that line through the
## helicopter's hit zones (HeliDamageModel) and draws the tracer.
##
## Riflemen fire short bursts at an aircraft in the air within `range_airborne`, or one sitting on
## the ground within `range_landed`, if they can see it. They aim at where it will be when the
## round arrives, but most under-lead a moving target, and suppression spoils their aim. A soldier
## busy with infantry close by keeps fighting them instead.
##
## Machine gunners fire long bursts with more spread; snipers single, careful shots; RPG gunners
## one slow rocket at a time (much harder to lead, but it hurts) at a closer range.

const MUZZLE_VELOCITY := 800.0       # m/s, a 7.62 mm rifle

var range_airborne := 380.0
var range_landed := 110.0
var ground_fight_range := 60.0       # a ground target this close takes priority over the aircraft
var round_damage := 9.0
var spread_deg := 0.9                # aiming error of an average shooter, one sigma
var burst := Vector2i(3, 6)
var burst_gap := 0.11
var rest := Vector2(1.2, 2.8)

## Per role, where it differs from the rifle: velocity (m/s), damage, spread (deg, one sigma),
## burst (min, max rounds), gap and rest (seconds), range (fraction of the rifle's range).
const ROLE_FIRE := {
	"machine_gunner": {"burst": Vector2i(8, 16), "gap": 0.075, "spread": 1.3, "rest": Vector2(1.5, 3.0)},
	"sniper": {"burst": Vector2i(1, 1), "spread": 0.35, "damage": 14.0, "rest": Vector2(2.5, 4.5), "range": 1.2},
	"rpg": {"burst": Vector2i(1, 1), "velocity": 140.0, "spread": 1.2, "damage": 150.0, "rest": Vector2(9.0, 14.0),
		"range": 0.75, "rocket": true},
}

var _state := {}                     # brain id -> {cd, left}
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 99) -> void:
	_rng.seed = seed_value


## One step. `shooters`: SoldierBrains that may fire (enemies of the aircraft). `aim_point`: the
## aircraft's centre in world space, `vel` its velocity. Returns the rounds fired this step as
## {shooter, from (muzzle), dir (unit), test_from, damage}; trace `test_from` + `dir` against the
## aircraft where it is now (the origin is shifted back by how far it moves while the round flies).
func update(dt: float, shooters: Array, aim_point: Vector3, vel: Vector3, airborne: bool, obstacles: Array[AABB]) -> Array:
	var shots := []
	var max_range := range_airborne if airborne else range_landed
	for b: SoldierBrain in shooters:
		if not b.alive() or not b.on_ground():
			_state.erase(b.id)
			continue
		var st: Dictionary = _state.get(b.id, {"cd": _rng.randf_range(0.0, rest.y), "left": 0})
		_state[b.id] = st
		st["cd"] = float(st["cd"]) - dt
		var rf: Dictionary = ROLE_FIRE.get(b.role, {})
		var eye := b.pos + Vector3(0, CombatMath.EYE_STANDING, 0)
		var dist := eye.distance_to(aim_point)
		if dist > max_range * float(rf.get("range", 1.0)):
			st["left"] = 0
			continue
		if b.target != null and b.target.alive() and b.target.pos.distance_to(b.pos) < ground_fight_range:
			continue
		if float(st["cd"]) > 0.0:
			continue
		if int(st["left"]) <= 0:
			if not CombatMath.has_los(eye, aim_point, obstacles):
				st["cd"] = 0.5
				continue
			var bu: Vector2i = rf.get("burst", burst)
			st["left"] = _rng.randi_range(bu.x, bu.y)
		st["left"] = int(st["left"]) - 1
		var re: Vector2 = rf.get("rest", rest)
		st["cd"] = float(rf.get("gap", burst_gap)) if int(st["left"]) > 0 else _rng.randf_range(re.x, re.y) * (1.0 + b.suppression)
		var tf := dist / float(rf.get("velocity", MUZZLE_VELOCITY))
		var lead := _rng.randf_range(0.3, 1.0)
		var aim := aim_point + vel * tf * lead
		var sigma := deg_to_rad(float(rf.get("spread", spread_deg)) * (1.0 + 2.5 * b.suppression) / maxf(b.skill, 0.3))
		var dir := _scatter((aim - eye).normalized(), sigma)
		shots.append({"shooter": b, "from": eye, "dir": dir, "test_from": eye - vel * tf,
			"damage": float(rf.get("damage", round_damage)), "rocket": rf.get("rocket", false)})
	return shots


## Turn `d` by a random angle with a normal spread of `sigma` radians.
func _scatter(d: Vector3, sigma: float) -> Vector3:
	var side := d.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(d).normalized()
	return (d + side * _rng.randfn(0.0, sigma) + up * _rng.randfn(0.0, sigma)).normalized()
