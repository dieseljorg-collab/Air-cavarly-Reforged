class_name EnemyAntiAir
extends RefCounted
## Enemy riflemen shooting at the helicopter. Plain logic with no scene nodes (ports to Unity):
## it decides who fires, when, and with what launch velocity; EnemyRounds then flies each round
## (Ballistics: drop, drag, time of flight) and traces it through the aircraft's hit zones.
##
## Riflemen fire short bursts at an aircraft in the air within `range_airborne`, or one sitting on
## the ground within `range_landed`, if they can see it. They aim at where it will be when the
## round arrives and hold over for the drop, but most under-lead a moving target and guess the
## range (so the holdover) only roughly, and suppression spoils their aim. A soldier busy with
## infantry close by keeps fighting them instead.
##
## Rounds: AK 7.62x39 for riflemen, PKM / SVD 7.62x54R for machine gunners and snipers, PG-7V
## rockets for RPG gunners (slow and arcing: much harder to lead, but it hurts). Gunners on the
## technicals' DShK fire 12.7x108 armour-piercing incendiary: the round that gets through the
## armour plate the rifles cannot.

const MUZZLE_VELOCITY := 715.0       # m/s, the AK's 7.62x39 (the default round)
const ROUND := "762x39"

var range_airborne := 380.0
var range_landed := 110.0
var ground_fight_range := 60.0       # a ground target this close takes priority over the aircraft
var round_damage := 9.0
var spread_deg := 0.9                # aiming error of an average shooter, one sigma
var range_error := 0.15              # how far off an average shooter's range guess is, one sigma
var burst := Vector2i(3, 6)
var burst_gap := 0.11
var rest := Vector2(1.2, 2.8)

## Per role, where it differs from the rifle: round (Ballistics.ROUNDS), damage, spread (deg, one
## sigma), burst (min, max rounds), gap and rest (seconds), range (fraction of the rifle's range),
## tracer (every n-th round of a shooter is a tracer).
const ROLE_FIRE := {
	"machine_gunner": {"round": "762x54r", "burst": Vector2i(8, 16), "gap": 0.075, "spread": 1.3, "rest": Vector2(1.5, 3.0),
		"tracer": 3},
	"sniper": {"round": "762x54r", "burst": Vector2i(1, 1), "spread": 0.35, "damage": 14.0, "rest": Vector2(2.5, 4.5),
		"range": 1.2, "range_error": 0.07},
	"dshk": {"round": "127x108", "burst": Vector2i(5, 10), "gap": 0.1, "spread": 0.55, "damage": 40.0,
		"rest": Vector2(1.5, 3.0), "range": 1.6, "range_error": 0.12, "tracer": 3},
	# KPVT 14.5 mm in a BPU-1 turret (BRDM-2, BTR-70): steadier than a DShK on a pickup, longer reach
	"kpvt": {"round": "145x114", "burst": Vector2i(4, 8), "gap": 0.1, "spread": 0.45, "damage": 60.0,
		"rest": Vector2(1.5, 3.0), "range": 1.8, "range_error": 0.1, "tracer": 3},
	"rpg": {"round": "pg7v", "burst": Vector2i(1, 1), "spread": 1.2, "damage": 150.0, "rest": Vector2(9.0, 14.0),
		"range": 0.75, "rocket": true, "tracer": 1},
}

## How fast a shoulder-fired burst opens up (times 1 - the side's recoil trait, per round).
const SPRAY_CLIMB := 1.2

var _state := {}                     # brain id -> {cd, left}
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 99) -> void:
	_rng.seed = seed_value


## One step. `shooters`: SoldierBrains that may fire (enemies of the aircraft). `aim_point`: the
## aircraft's centre in world space, `vel` its velocity. Returns the rounds fired this step as
## {shooter, from (muzzle), dir (unit), vel (launch velocity), round, damage, rocket, tracer}:
## hand them to EnemyRounds.fire to fly them.
func update(dt: float, shooters: Array, aim_point: Vector3, vel: Vector3, airborne: bool, obstacles: Array[AABB]) -> Array:
	var shots := []
	var max_range := range_airborne if airborne else range_landed
	for b: SoldierBrain in shooters:
		var mounted := b.is_vehicle_gunner()
		if not b.fighting() or not (b.on_ground() or mounted):
			_state.erase(b.id)
			continue
		var st: Dictionary = _state.get(b.id, {"cd": _rng.randf_range(0.0, rest.y), "left": 0, "n": 0})
		_state[b.id] = st
		st["cd"] = float(st["cd"]) - dt
		var rf: Dictionary = ROLE_FIRE.get(String(b.vehicle.stat("aa_fire")), ROLE_FIRE["dshk"]) if mounted else ROLE_FIRE.get(b.role, {})
		# a mounted gunner stands in the truck bed behind the gun
		var eye := b.pos + Vector3(0, 1.3 if mounted else CombatMath.EYE_STANDING, 0)
		var dist := eye.distance_to(aim_point)
		if dist > max_range * float(rf.get("range", 1.0)):
			st["left"] = 0
			continue
		if b.target != null and b.target.alive() and (mounted or b.target.pos.distance_to(b.pos) < ground_fight_range):
			continue      # busy with the fight on the ground (a mounted gun has one barrel)
		if float(st["cd"]) > 0.0:
			continue
		if not mounted and b.suppression > float(b.team_trait("pinned")):
			# pinned down (the door gunners hosing his position): head down, no aimed fire
			st["left"] = 0
			st["cd"] = 0.3
			continue
		if int(st["left"]) <= 0:
			if not CombatMath.has_los(eye, aim_point, obstacles):
				st["cd"] = 0.5
				continue
			var bu: Vector2i = rf.get("burst", burst)
			st["left"] = _rng.randi_range(bu.x, bu.y)
			# each burst starts from a fresh guess of the range (so of the holdover)
			st["range_guess"] = 1.0 + _rng.randfn(0.0, float(rf.get("range_error", range_error)) / maxf(_skill(b, mounted), 0.3))
			st["i"] = 0
		st["left"] = int(st["left"]) - 1
		st["n"] = int(st.get("n", 0)) + 1
		var re: Vector2 = rf.get("rest", rest)
		st["cd"] = float(rf.get("gap", burst_gap)) if int(st["left"]) > 0 else _rng.randf_range(re.x, re.y) * (1.0 + b.suppression)
		var rid: String = rf.get("round", ROUND)
		var v0 := Ballistics.velocity(rid)
		# where it will be when the round gets there (most under-lead), and the holdover for the
		# drop on the way, from the range they think it is at
		var tf := Ballistics.flight_time(rid, dist)
		var lead := _rng.randf_range(0.3, 1.0)
		var aim := aim_point + vel * tf * lead
		var guess := maxf(float(st.get("range_guess", 1.0)), 0.2)
		var held := Ballistics.aim_dir(eye, eye + (aim - eye) * guess, rid, Vector3.ZERO, 1)
		var sigma := deg_to_rad(float(rf.get("spread", spread_deg)) * (1.0 + 2.5 * b.suppression) / maxf(_skill(b, mounted), 0.3))
		# held on full auto from the shoulder, the muzzle climbs off the aircraft round by round
		if not mounted and b.role != "machine_gunner":
			sigma *= 1.0 + SPRAY_CLIMB * float(st.get("i", 0)) * (1.0 - float(b.team_trait("recoil")))
		st["i"] = int(st.get("i", 0)) + 1
		var dir := _scatter(held, sigma)
		var every := int(rf.get("tracer", 2 if b.id % 2 == 0 else 0))
		shots.append({"shooter": b, "from": eye, "dir": dir, "vel": dir * v0, "round": rid,
			"damage": float(rf.get("damage", round_damage)), "rocket": rf.get("rocket", false),
			"tracer": every > 0 and int(st["n"]) % every == 0})
	return shots


## The shooter's marksmanship with this weapon (a mounted gun: just their own).
func _skill(b: SoldierBrain, mounted: bool) -> float:
	if mounted:
		return b.skill
	var rs: Dictionary = b.team_trait("role_skill")
	return b.skill * float(rs.get(b.role, 1.0))


## Turn `d` by a random angle with a normal spread of `sigma` radians.
func _scatter(d: Vector3, sigma: float) -> Vector3:
	var side := d.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(d).normalized()
	return (d + side * _rng.randfn(0.0, sigma) + up * _rng.randfn(0.0, sigma)).normalized()
