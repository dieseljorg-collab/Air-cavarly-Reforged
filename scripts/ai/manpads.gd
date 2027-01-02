class_name Manpads
extends RefCounted
## Shoulder-launched homing missiles fired by enemy MANPADS teams at aircraft. Plain logic with
## no scene nodes (ports to Unity); EnemyMissiles draws them and does the world queries.
##
## Game rules, kept simple on purpose (arcade numbers, not a simulation of any real weapon):
## - A gunner who can see an aircraft inside LOCK_RANGE (scaled by the aircraft's heat, see
##   AircraftDef.ir_signature) and above MIN_HEIGHT tracks it for `lock_time`, then fires.
## - The missile flies at a fixed speed after a short boost and turns towards its target at up
##   to `turn_rate`. It gives up after `life` seconds.
## - Flares: salvos burning while a missile closes within DECOY_RANGE may draw it off, and the
##   aircraft has to turn hard at the same time (decoy_chance). `decoy` is the best there is: a full
##   break with several salvos. Flying straight on leaves only STRAIGHT of it, however many are
##   thrown. Turning without flares does nothing. A decoyed missile flies on and misses. Flares
##   thrown while it is still far out burn out for nothing.
## - Chaff against the radar led ones: one chance (`decoy`) per bundle, turning or not.
## - An aircraft with its infrared jammer running gives each missile one more chance (`ir_jam`) to
##   miss, at IR_JAM_RANGE.
## - It bursts when it passes within FUZE of the aircraft; the warhead damages the zones round
##   where it strikes (Ballistics "manpads").

const TYPES := {
	# the common older missile: the easiest to shake
	"strela": {"name": "MANPADS", "lock_range": 2200.0, "lock_time": 2.4, "speed": 380.0, "turn_rate": 1.1,
		"life": 11.0, "decoy": 0.85, "ir_jam": 0.4, "damage": 190.0},
	# the newer one the capitals have: reaches further, flares work less often
	"igla": {"name": "MANPADS", "lock_range": 3000.0, "lock_time": 1.9, "speed": 480.0, "turn_rate": 1.4,
		"life": 12.0, "decoy": 0.75, "ir_jam": 0.25, "damage": 220.0},
	# FIM-92 of the NATO teams: sees two colours of heat, so flares fool it least
	"stinger": {"name": "STINGER", "lock_range": 3800.0, "lock_time": 1.8, "speed": 600.0, "turn_rate": 1.5,
		"life": 11.0, "decoy": 0.65, "ir_jam": 0.1, "damage": 230.0},
	# carried by the fighters (FighterJet). reach: m it is fired from, cone: how far off the nose. The infrared ones
	# (motor s, push and drag m/s^2: they fly as fast as their motor has brought them and slow down after it; g: what the
	# fins pull at full speed, less when it is slow; lag: how late they follow. Rough figures, no real missile's.)
	# look for heat, the radar ones follow what the fighter's radar shows them (`guide`), and only chaff fools those.
	"aim9": {"name": "SIDEWINDER", "reach": Vector2(500.0, 3600.0), "cone": 0.45, "lock_time": 1.2, "motor": 4.5, "push": 165.0, "drag": 1.55e-4, "g": 32.0, "lag": 0.22, "fuze": 7.0,
		"life": 8.0, "decoy": 0.6, "ir_jam": 0.1, "damage": 420.0},
	"r60": {"name": "R-60", "reach": Vector2(400.0, 2800.0), "cone": 0.45, "lock_time": 1.4, "motor": 3.0, "push": 215.0, "drag": 2.2e-4, "g": 30.0, "lag": 0.25, "fuze": 7.0,
		"life": 6.5, "decoy": 0.7, "ir_jam": 0.25, "damage": 190.0},
	"aim7": {"name": "SPARROW", "radar": true, "reach": Vector2(1800.0, 7500.0), "cone": 0.5, "lock_time": 2.5, "motor": 4.5, "push": 170.0, "sustain": 11.0, "sustain_push": 45.0, "drag": 0.9e-4, "g": 25.0, "lag": 0.4, "fuze": 10.0,
		"life": 13.0, "decoy": 0.55, "ir_jam": 0.0, "damage": 620.0},
	"r27": {"name": "R-27", "radar": true, "reach": Vector2(1800.0, 7500.0), "cone": 0.5, "lock_time": 3.0, "motor": 7.0, "push": 130.0, "drag": 0.9e-4, "g": 24.0, "lag": 0.38, "fuze": 10.0,
		"life": 13.0, "decoy": 0.6, "ir_jam": 0.0, "damage": 620.0},
	"r23": {"name": "R-23", "radar": true, "reach": Vector2(1800.0, 6500.0), "cone": 0.45, "lock_time": 3.2, "motor": 5.5, "push": 140.0, "drag": 1.0e-4, "g": 18.0, "lag": 0.55, "fuze": 10.0,
		"life": 12.0, "decoy": 0.65, "ir_jam": 0.0, "damage": 560.0},
	# off the SA-8's launcher: its radar leads it (AirDefense), chaff fools it
	"osa": {"name": "SA-8", "radar": true, "lock_time": 2.5, "speed": 520.0, "turn_rate": 1.3,
		"life": 9.0, "decoy": 0.55, "ir_jam": 0.0, "damage": 300.0},
}
const MIN_RANGE := 250.0
const MIN_HEIGHT := 12.0          # m above the ground: lower than this the aircraft hides in the clutter
const EJECT_SPEED := 30.0
const BOOST_TIME := 1.2           # s to reach full speed
const FUZE := 3.0                 # m
const IR_JAM_RANGE := 900.0       # m
const DECOY_RANGE := 600.0        # m: flares only work on a missile this close
const STRAIGHT := 0.18            # of `decoy`: what flares do for an aircraft that flies straight on
const SALVO_MISS := 0.5           # each further salvo halves what is missing to the full chance
# m/s^2 of turning, climbing or braking: below x it is flying straight on, from y on a full break
const BREAK_HELI := Vector2(1.5, 6.5)
const BREAK_PLANE := Vector2(4.0, 24.0)
const BREAK_SMOOTH := 0.35        # s: a bump in the air is no manoeuvre
const AI_BREAKS_AT := 1500.0      # m: an AI crew starts to turn when it is this close
const RELOAD := 25.0              # s for the loader to hand over the spare
const MISSILES_PER_TEAM := 2

var _gunners := {}                # brain id -> {lock (s), target key, left, cd}
var missiles: Array[Dictionary] = []
var _rng := RandomNumberGenerator.new()
var _next_id := 1
var _moves := {}                  # aircraft key -> {vel, acc}: how hard it is turning


func _init(seed_value: int = 321) -> void:
	_rng.seed = seed_value


static func type_of(kind: String) -> Dictionary:
	return TYPES.get(kind, TYPES["strela"])


## Missiles a gunner still has (MISSILES_PER_TEAM before the first shot).
func left(b: SoldierBrain) -> int:
	return int((_gunners.get(b.id, {"left": MISSILES_PER_TEAM}) as Dictionary)["left"])


## A full set of missiles again (an ammunition load, or a new team).
func rearm(b: SoldierBrain) -> void:
	_gunners.erase(b.id)


## One step of the gunners. `aircraft`: [{key, pos, vel, height (above ground), heat}] for every
## aircraft they may shoot at. `can_see`: (eye, point) -> bool. Returns new launches as
## `noticed`: (gunner, aircraft's key) -> bool, whether he has it in sight (AirWatch).
## {shooter, from, target key, kind}; the missile itself is added to `missiles`.
func update_gunners(dt: float, gunners: Array, aircraft: Array, can_see: Callable, range_k := 1.0, noticed := Callable()) -> Array:
	var out := []
	for b: SoldierBrain in gunners:
		if b.manpads == "" or not b.fighting() or not b.on_ground():
			_gunners.erase(b.id)
			continue
		var g: Dictionary = _gunners.get(b.id, {"lock": 0.0, "key": -1, "left": MISSILES_PER_TEAM, "cd": 0.0})
		_gunners[b.id] = g
		g["cd"] = maxf(0.0, float(g["cd"]) - dt)
		if int(g["left"]) <= 0 or float(g["cd"]) > 0.0:
			g["lock"] = 0.0
			continue
		var t := type_of(b.manpads)
		var eye := b.pos + Vector3(0, CombatMath.EYE_STANDING, 0)
		var best: Dictionary = {}
		var best_d := INF
		for a: Dictionary in aircraft:
			var d := eye.distance_to(a["pos"])
			var reach := float(t["lock_range"]) * float(a.get("heat", 1.0)) * range_k
			if d < MIN_RANGE or d > reach or float(a["height"]) < MIN_HEIGHT:
				continue
			if d < best_d and can_see.call(eye, a["pos"]) and (not noticed.is_valid() or noticed.call(b, a["key"])):
				best_d = d
				best = a
		if best.is_empty() or b.suppression > float(b.team_trait("pinned")):
			g["lock"] = maxf(0.0, float(g["lock"]) - dt * 2.0)
			continue
		if int(best["key"]) != int(g["key"]):
			g["key"] = best["key"]
			g["lock"] = 0.0
		g["lock"] = float(g["lock"]) + dt
		var flat: Vector3 = best["pos"] - b.pos
		b.facing = atan2(-flat.x, -flat.z)
		b.air_aim = best["pos"]
		if float(g["lock"]) < float(t["lock_time"]):
			continue
		# fire: the tube is pointed a little above the aircraft
		var dir := ((best["pos"] as Vector3) + Vector3(0, 6, 0) - eye).normalized()
		missiles.append({"pos": eye + dir * 1.0, "vel": dir * EJECT_SPEED, "age": 0.0, "kind": b.manpads,
			"target": best["key"], "decoyed": false, "tried": {}, "from": eye, "shooter": b.id, "id": _next_id})
		_next_id = _next_id % 60000 + 1
		out.append({"shooter": b, "from": eye, "target": best["key"], "kind": b.manpads})
		g["left"] = int(g["left"]) - 1
		g["lock"] = 0.0
		var spare := b.buddy != null and b.buddy.alive() and b.buddy.pos.distance_to(b.pos) < 20.0
		if int(g["left"]) > 0 and not spare:
			g["left"] = 0
		g["cd"] = RELOAD
	return out


## A fighter's missile leaves its rail with the fighter's speed. `guide` (radar missiles): () -> bool, false once the
## fighter no longer holds its radar on the target; the missile flies on blind then.
func launch(from: Vector3, vel: Vector3, kind: String, key: int, guide := Callable()) -> void:
	var m := {"pos": from, "vel": vel, "v0": vel.length(), "age": 0.0, "kind": kind, "target": key, "decoyed": false, "tried": {}, "from": from,
		"shooter": -1, "id": _next_id}
	if guide.is_valid():
		m["guide"] = guide
		m["guided"] = true
	missiles.append(m)
	_next_id = _next_id % 60000 + 1


## One step of every missile in flight. `aircraft`: key -> {pos, vel, flares: [salvo ids in the
## air near it], chaff: [the same], plane: bool}. Returns events: {type: "hit", key, pos, dir, kind} when one bursts by its
## target, {type: "gone", pos} when one runs out of time or hits the ground (`ground`: (p) -> y).
func update_missiles(dt: float, aircraft: Dictionary, ground: Callable) -> Array:
	var events := []
	_watch_moves(dt, aircraft)
	var i := 0
	while i < missiles.size():
		var m := missiles[i]
		var t := type_of(m["kind"])
		m["age"] = float(m["age"]) + dt
		var v: Vector3 = m["vel"]
		var p: Vector3 = m["pos"]
		var flies: bool = t.has("motor")
		var speed := maxf(v.length() + _gain(t, float(m["age"]), v.length(), p.y) * dt, 60.0) if flies \
				else lerpf(float(m.get("v0", EJECT_SPEED)), float(t["speed"]), clampf(float(m["age"]) / BOOST_TIME, 0.0, 1.0))
		var tgt: Dictionary = aircraft.get(m["target"], {})
		var dir := v.normalized()
		var radar: bool = t.get("radar", false)
		if m.get("guided", false):
			var guide: Callable = m["guide"]
			if not guide.is_valid() or not guide.call():
				m["guided"] = false
				m["decoyed"] = true
		if not radar and not tgt.is_empty() and tgt.get("ir_jam", false) and not m.get("jam_tried", false) and p.distance_to(tgt["pos"]) < IR_JAM_RANGE:
			m["jam_tried"] = true
			if not m["decoyed"] and _rng.randf() < float(t["ir_jam"]):
				_lead_astray(m, tgt)
		if not tgt.is_empty() and p.distance_to(tgt["pos"]) < DECOY_RANGE:
			var tried: Dictionary = m["tried"]
			var burning := false
			for salvo in tgt.get("chaff" if radar else "flares", []):
				burning = true
				if tried.has(salvo):
					continue
				tried[salvo] = true
				if radar and not m["decoyed"] and _rng.randf() < float(t["decoy"]):
					_lead_astray(m, tgt)
			if burning and not radar and not m["decoyed"]:
				# one throw of the dice for each missile, so neither more flares nor more time beats the best chance
				if not m.has("luck"):
					m["luck"] = _rng.randf()
				if float(m["luck"]) < decoy_chance(t, tried.size(), break_of(m["target"], tgt.get("plane", false))):
					_lead_astray(m, tgt)
		if flies:
			# proportional navigation: it turns as the line to the target turns, as hard as its fins can at this speed
			if float(m["age"]) > 0.3:
				var goal: Vector3 = tgt["pos"] if not m["decoyed"] and not tgt.is_empty() else m.get("decoy_point", Vector3.INF)
				if goal != Vector3.INF:
					var gv: Vector3 = tgt["vel"] if not m["decoyed"] and not tgt.is_empty() else Vector3.ZERO
					var turned := _navigate(m, dir, speed, p, goal, gv, fins(t, speed, p.y), float(t["lag"]), dt)
					speed = maxf(speed - dir.angle_to(turned) * speed * 0.10, 60.0)      # turning costs speed
					# it has flown past: nothing brings it back
					if not m["decoyed"] and (goal - p).dot(dir) < 0.0 and p.distance_to(goal) > 30.0:
						m["decoyed"] = true
					dir = turned
		elif not m["decoyed"] and not tgt.is_empty() and float(m["age"]) > 0.3:
			# lead the target a little and turn towards it, no faster than the fins allow
			var tp: Vector3 = tgt["pos"]
			var tv: Vector3 = tgt["vel"]
			var tf := p.distance_to(tp) / maxf(speed, 1.0)
			dir = _turn(dir, (tp + tv * tf * 0.6 - p).normalized(), float(t["turn_rate"]) * dt)
		elif m["decoyed"] and m.has("decoy_point"):
			dir = _turn(dir, ((m["decoy_point"] as Vector3) - p).normalized(), float(t["turn_rate"]) * dt)
		var nv := dir * speed
		if float(m["age"]) < 0.3 and not flies:
			nv = v + Vector3(0, -9.8 * dt, 0)     # out of the tube; the motor lights a moment later
		var np := p + nv * dt
		m["vel"] = nv
		m["pos"] = np
		var end := ""
		if not tgt.is_empty() and not m["decoyed"]:
			var rel_a := p - ((tgt["pos"] as Vector3) - (tgt["vel"] as Vector3) * dt)
			var rel_b := np - (tgt["pos"] as Vector3)
			if _seg_point_dist(rel_a, rel_b) < float(t.get("fuze", FUZE)):
				# a fast one is a good way past in one step: it bursts where it came closest
				var ab := rel_b - rel_a
				var near := rel_a + ab * clampf(-rel_a.dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
				events.append({"type": "hit", "key": m["target"], "pos": (tgt["pos"] as Vector3) + near if flies else np, "dir": nv.normalized(), "kind": m["kind"],
					"damage": float(t["damage"])})
				end = "hit"
		if end == "" and (float(m["age"]) > float(t["life"]) or np.y <= float(ground.call(np))):
			events.append({"type": "gone", "pos": np})
			end = "gone"
		if end != "":
			missiles[i] = missiles[missiles.size() - 1]
			missiles.pop_back()
			continue
		i += 1
	return events


## How much faster such a missile gets each second: its motor against the air (`high` m up).
static func _gain(t: Dictionary, age: float, speed: float, high: float) -> float:
	var push := float(t["push"]) if age < float(t["motor"]) else (float(t["sustain_push"]) if age < float(t.get("sustain", 0.0)) else 0.0)
	return push - float(t["drag"]) * exp(-maxf(high, 0.0) / 9200.0) * speed * speed


## What its fins pull now, m/s^2.
static func fins(t: Dictionary, speed: float, high: float) -> float:
	var grip := exp(-maxf(high, 0.0) / 9200.0) * speed * speed / (520.0 * 520.0)
	return float(t["g"]) * 9.81 * minf(grip, 1.0)


## `lag`: s from what the seeker sees to what the fins have done about it. A hard turn in the last second beats it.
static func _navigate(m: Dictionary, dir: Vector3, speed: float, p: Vector3, goal: Vector3, gv: Vector3, most: float, lag: float, dt: float) -> Vector3:
	var r := goal - p
	var d := maxf(r.length(), 1.0)
	var rv := gv - dir * speed
	var closing := maxf(-rv.dot(r) / d, speed * 0.3)
	var spin := r.cross(rv) / (d * d)
	var a := spin.cross(r / d) * 4.0 * closing
	if r.normalized().dot(dir) < 0.5:
		a = (r / d - dir * dir.dot(r / d)).normalized() * most      # far off to the side: round as hard as it goes
	var now: Vector3 = m.get("acc", Vector3.ZERO)
	now = now.lerp(a.limit_length(most), 1.0 - exp(-dt / lag))
	m["acc"] = now
	now -= dir * now.dot(dir)
	return (dir * speed + now * dt).normalized()


## From where to where (m) a fighter's missile gets to a target that turns away when it sees it.
static func launch_zone(kind: String, pos: Vector3, vel: Vector3, tpos: Vector3, tvel: Vector3) -> Vector2:
	var t := type_of(kind)
	if not t.has("motor"):
		return t.get("reach", Vector2(MIN_RANGE, float(t.get("lock_range", 3000.0))))
	var los := (tpos - pos).normalized()
	var flee := tvel.length()
	var away := tvel.dot(los)
	var v := vel.length()
	var far := 0.0
	var age := 0.0
	while age < float(t["life"]):
		v += _gain(t, age, v, pos.y) * 0.2
		age += 0.2
		if age > float(t["motor"]) and v < flee + 130.0:
			break
		away = move_toward(away, flee, 75.0 * 0.2)            # it needs some seconds to turn its tail
		far += (v - away) * 0.2
	var reach: Vector2 = t["reach"]
	return Vector2(reach.x, clampf(far * 0.9, reach.x + 200.0, reach.y))


## The chance that `salvos` flare salvos draw off a missile of type `t`; `turn` 0 (straight on) .. 1 (a full break).
static func decoy_chance(t: Dictionary, salvos: int, turn: float) -> float:
	return float(t["decoy"]) * lerpf(STRAIGHT, 1.0, clampf(turn, 0.0, 1.0)) * (1.0 - pow(SALVO_MISS, salvos))


## How hard aircraft `key` is manoeuvring right now: 0 straight on .. 1 a full break.
func break_of(key: int, plane := false) -> float:
	var k := BREAK_PLANE if plane else BREAK_HELI
	return smoothstep(k.x, k.y, ((_moves[key] as Dictionary)["acc"] as Vector3).length()) if _moves.has(key) else 0.0


func _watch_moves(dt: float, aircraft: Dictionary) -> void:
	for key in _moves.keys():
		if not aircraft.has(key):
			_moves.erase(key)
	if missiles.is_empty():
		_moves.clear()
		return
	for key in aircraft:
		var v: Vector3 = aircraft[key]["vel"]
		var s: Dictionary = _moves.get_or_add(key, {"vel": v, "acc": Vector3.ZERO})
		s["acc"] = (s["acc"] as Vector3).lerp((v - (s["vel"] as Vector3)) / maxf(dt, 1e-4), 1.0 - exp(-dt / BREAK_SMOOTH))
		s["vel"] = v


## The way an AI crew turns from a missile: round and round as hard as it can, so it is still turning when
## the missile comes. `side`: 1 or -1, kept for the whole turn. Flat, `speed` long.
static func break_way(vel: Vector3, side: float, speed: float) -> Vector3:
	var flat := Vector3(vel.x, 0.0, vel.z)
	return flat.normalized().rotated(Vector3.UP, side * 1.2) * speed


## Which way round: first across the missile's path.
static func break_side(pos: Vector3, vel: Vector3, missile: Vector3) -> float:
	var to := missile - pos
	var across := Vector3(to.x, 0.0, to.z).cross(Vector3.UP)
	if across.dot(vel) < 0.0:
		across = -across
	return 1.0 if Vector3(vel.x, 0.0, vel.z).cross(across).y >= 0.0 else -1.0


func _lead_astray(m: Dictionary, tgt: Dictionary) -> void:
	m["decoyed"] = true
	m["decoy_point"] = (tgt["pos"] as Vector3) - (tgt["vel"] as Vector3) * 0.5 + Vector3(0, -8, 0)


## Where the nearest missile still homing on aircraft `key` at `pos` is (INF = none).
func incoming_at(key: int, pos: Vector3) -> Vector3:
	var best := Vector3.INF
	for m in missiles:
		if int(m["target"]) == key and not m["decoyed"] and (m["pos"] as Vector3).distance_to(pos) < best.distance_to(pos):
			best = m["pos"]
	return best


## How far the nearest missile still homing on aircraft `key` at `pos` is (INF = none).
func incoming(key: int, pos: Vector3) -> float:
	var best := INF
	for m in missiles:
		if int(m["target"]) == key and not m["decoyed"]:
			best = minf(best, (m["pos"] as Vector3).distance_to(pos))
	return best


static func _turn(from: Vector3, to: Vector3, max_angle: float) -> Vector3:
	var a := from.angle_to(to)
	if a <= max_angle or a < 1e-4:
		return to
	var axis := from.cross(to)
	if axis.length() < 1e-6:
		return from
	return from.rotated(axis.normalized(), max_angle)


## Closest distance to the origin along the segment a-b (both relative to the target).
static func _seg_point_dist(a: Vector3, b: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	var t := 0.0 if l2 < 1e-6 else clampf(-a.dot(ab) / l2, 0.0, 1.0)
	return (a + ab * t).length()
