class_name HeliHunters
extends RefCounted
## Soviet snipers and RPG teams whose job is to bring down helicopters. Plain logic with no
## scene nodes (ports to Unity): Battlefield spawns the men, AirDefense lets them shoot (through
## EnemyAntiAir) and calls update() every physics frame.
##
## Snipers sit up on a flat roof in a village or on a ridgeline above a position and stay there.
## They aim at the pilot's seat, not the middle of the aircraft, from further out than a rifle.
## RPG teams (gunner + loader) set up at the edge of a village or on a ridge, and when a
## helicopter slows to a hover or sits on the ground within HUNT_RADIUS they run to get within
## rocket range of it. With the loader alive, the gunner gets his next rocket away faster.
##
## Keep moving: every aircraft has a "settle" time that builds while it hovers or flies slower
## than SETTLE_SPEED and drains (twice as fast) while it flies faster. A settled aircraft is an
## easy target: the hunters' aim and range guesses tighten (settle 1 = SETTLE_TIME seconds slow),
## and the RPG teams come after it. A helicopter that keeps up its speed is hard to hit and
## leaves the RPG teams behind.

const SETTLE_SPEED := 12.0           # m/s: slower than this counts as hovering
const SETTLE_TIME := 10.0            # seconds slow until the hunters have it fully zeroed in
const HUNT_RADIUS := 900.0           # an RPG team goes after a settled aircraft this close
const SET_UP := Vector2(150.0, 230.0)   # how far from the aircraft an RPG team sets up
const RETHINK := 3.0                 # seconds between an RPG team's looks at the sky
const KEEP_OUT := 150.0              # metres they stay outside the FOB's safe zone

## Per hunter team: {kind: "sniper"/"rpg", members: [SoldierBrain], cd, hunting (aircraft key or -1)}.
var teams: Array = []
## FOB safe zone (Battlefield.safe_center / safe_radius): RPG teams never run into it.
var safe_center := Vector3.ZERO
var safe_radius := 0.0
var _settle := {}                    # aircraft key -> seconds slow (0..SETTLE_TIME)
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 4242) -> void:
	_rng.seed = seed_value


func add_team(kind: String, members: Array) -> void:
	teams.append({"kind": kind, "members": members, "cd": _rng.randf_range(0.0, RETHINK), "hunting": -1})


## 0 (moving fast, or just slowed) .. 1 (hovering for SETTLE_TIME seconds or more).
func settle(key: int) -> float:
	return clampf(float(_settle.get(key, 0.0)) / SETTLE_TIME, 0.0, 1.0)


## How settled an aircraft looks from the ground after `dt` more seconds at `vel`.
func track(key: int, vel: Vector3, on_ground: bool, dt: float) -> float:
	var t := float(_settle.get(key, 0.0))
	if on_ground or vel.length() < SETTLE_SPEED:
		t = minf(SETTLE_TIME, t + dt)
	else:
		t = maxf(0.0, t - 2.0 * dt)
	_settle[key] = t
	return settle(key)


## One step. `aircraft`: [{key: int, pos: Vector3, vel: Vector3, on_ground: bool}] (call track()
## for each first). `world` gives obstacles, ground_y(p). Returns events:
## [{type: "rpg_moving", key, team (Array of brains), from: Vector3}] when a team sets off after
## an aircraft.
func update(dt: float, aircraft: Array, world) -> Array:
	var events := []
	for t: Dictionary in teams:
		if t["kind"] != "rpg":
			continue
		t["cd"] = float(t["cd"]) - dt
		if float(t["cd"]) > 0.0:
			continue
		t["cd"] = RETHINK
		var members: Array = t["members"]
		var gunner: SoldierBrain = null
		for m: SoldierBrain in members:
			if m.fighting() and not m.fled and m.role == "rpg":
				gunner = m
		if gunner == null:
			continue
		if gunner.state != SoldierBrain.State.GUARD or gunner.walking() or (gunner.target != null and gunner.target.alive()):
			continue            # in a fight on the ground (or already running somewhere)
		var best: Dictionary = {}
		var best_d := INF
		for a: Dictionary in aircraft:
			if settle(int(a["key"])) < 0.35 and not a["on_ground"]:
				continue
			var p: Vector3 = a["pos"]
			var d := Vector2(p.x - gunner.pos.x, p.z - gunner.pos.z).length()
			if d < HUNT_RADIUS and d < best_d:
				best_d = d
				best = a
		if best.is_empty():
			t["hunting"] = -1
			continue
		var ap: Vector3 = best["pos"]
		var eye := gunner.pos + Vector3(0, CombatMath.EYE_STANDING, 0)
		if best_d <= SET_UP.y + 30.0 and CombatMath.has_los(eye, ap, world.obstacles):
			continue            # in range and in sight: EnemyAntiAir does the rest
		var spot := _firing_spot(gunner.pos, ap, world)
		if spot == Vector3.INF:
			continue
		var side := Vector3(spot.x - ap.x, 0, spot.z - ap.z).normalized().cross(Vector3.UP)
		for i in members.size():
			var m: SoldierBrain = members[i]
			if not m.fighting() or m.fled:
				continue
			var at := spot if m == gunner else spot + side * (3.0 + 2.0 * i)
			at = CombatMath.clear_spot(at, world.obstacles, 0.8)
			at.y = world.ground_y(at)
			m.move_to(at, true)
		if int(t["hunting"]) != int(best["key"]):
			events.append({"type": "rpg_moving", "key": int(best["key"]), "team": members, "from": gunner.pos})
		t["hunting"] = int(best["key"])
	return events


## A place on the ground SET_UP metres from the aircraft, on the side the team is coming from,
## outside the FOB's safe zone; INF if there is none.
func _firing_spot(from: Vector3, aircraft: Vector3, world) -> Vector3:
	var away := Vector3(from.x - aircraft.x, 0, from.z - aircraft.z)
	if away.length() < 1.0:
		away = Vector3(1, 0, 0)
	away = away.normalized()
	for k in 6:
		var dir := away.rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5) * (1.0 + k * 0.4))
		var p := Vector3(aircraft.x, 0, aircraft.z) + dir * _rng.randf_range(SET_UP.x, SET_UP.y)
		if safe_radius > 0.0 and Vector2(p.x - safe_center.x, p.z - safe_center.z).length() < safe_radius + KEEP_OUT:
			continue
		p.y = world.ground_y(p)
		return p
	return Vector3.INF


## Remove teams whose men are all out of the fight.
func prune() -> void:
	var keep := []
	for t: Dictionary in teams:
		for m: SoldierBrain in t["members"]:
			if m.fighting():
				keep.append(t)
				break
	teams = keep


func is_hunter(b: SoldierBrain) -> bool:
	return b.heli_hunter != ""


## A good firing position for a sniper or RPG team watching the sky over `c`: the highest ground
## between `r_min` and `r_max` from it that can see 30 m above it. INF if no such place stands
## at least 6 m above `c`, clear of woods and water. `avoid`: spots already taken (60 m apart). Needs CombatMath.ground.
static func ridge_spot(c: Vector3, r_min: float, r_max: float, avoid: Array, rng: RandomNumberGenerator) -> Vector3:
	if CombatMath.ground == null:
		return Vector3.INF
	var best := Vector3.INF
	var best_h := c.y + 6.0
	var sky := c + Vector3(0, 30, 0)
	var turn := rng.randf() * TAU
	for i in 24:
		var a := turn + TAU * i / 24.0
		for j in 4:
			var r := lerpf(r_min, r_max, j / 3.0)
			var p := c + Vector3(cos(a), 0, sin(a)) * r
			p.y = CombatMath.ground_y(p.x, p.z)
			if p.y <= best_h or (CombatMath.ground.germany and CombatMath.ground.germany.cover_at(p.x, p.z) in
					[GermanyData.Cover.CONIFER, GermanyData.Cover.BROAD, GermanyData.Cover.WATER]):
				continue
			var far := true
			for q: Vector3 in avoid:
				if Vector2(q.x - p.x, q.z - p.z).length() < 60.0:
					far = false
					break
			if not far:
				continue
			if not CombatMath.ground.clear_line(p + Vector3(0, CombatMath.EYE_CROUCHED, 0), sky):
				continue
			best_h = p.y
			best = p
	return best
