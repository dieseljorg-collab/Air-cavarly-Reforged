class_name CrewGunners
extends RefCounted
## The AI door gunners: while the player flies (or mans the other gun), the crew on every free
## door gun picks out enemies, swings the gun on, and fires bursts. They are worse shots than
## the player: each burst starts off the target (a wandering aim error that grows with range and
## with how hard the aircraft is manoeuvring, and a wrong guess of the range, so of the drop) and
## the tracers walk in during the burst. Most rounds miss, but they crack close, and the battle
## turns rounds cracking close into suppression: the enemy keeps his head down, peeks less and
## fires less (SoldierBrain.suppress, morale). When the target drops behind a wall the gunner
## keeps hosing the spot a few seconds (suppressive fire).
##
## Holds fire near friendlies, never shoots a man who gave up, and leaves part of the belt for
## the player. Engine-free apart from DoorGunner: the world hands it its targets, friendlies and
## line-of-sight test as Callables.

## () -> Array of Dictionary {key, pos (feet, world), height, priority (m, subtracted from the
## distance when choosing), air (bool)}. Asked for a few times a second.
var targets: Callable
## () -> Array of Vector3: friendly troops on the ground.
var friendlies: Callable
## (a, b) -> bool: nothing (wall, hill) between a and b.
var los: Callable

## false = "hold fire": the crew leave the guns alone.
var weapons_free := true
## Share of each gun's belt the crew leave for the player.
var reserve := 0.1
var max_range := 650.0              # 7.62 mm; 12.7 mm and up reach further (see _range)
var friendly_clear := 18.0          # m: no burst lands this close to a friendly
var slew_rate := 1.5                # rad/s, a man swinging a pintle gun
var reaction := Vector2(0.6, 1.4)   # s from spotting a target to the first round
var rest := Vector2(1.2, 2.8)       # s between bursts
var suppress_time := 3.5            # s of fire at the spot where a target went out of sight
## The crew's aim error, one sigma, in metres at the target: base + per metre of range +
## per m/s of the aircraft's speed + per rad/s of its turn rate. A player holding the gun
## on a man does far better.
var err_base := 1.5
var err_per_m := 0.025
var err_per_speed := 0.06
var err_per_turn := 6.0
var range_error := 0.08             # sigma of their guess of the range (holdover for the drop)
var walk_in := 0.7                  # the error left once the burst has walked onto the target

## How good each gunner is, by side: 0 = a rookie .. 1 = an ace (CrewRoster.Member.skill).
var skill := {}
const USUAL_SKILL := 0.35           # where the numbers above hold (an AI wingman's gunners)
## A wounded gunner: his aim error, reaction and rests grow, and he swings the gun slower.
const WOUNDED_ERR := 2.2
const WOUNDED_SLOW := 1.7
## (key) -> bool: the target with this key is dead or down, not just out of sight.
var is_down: Callable
## A gunner's target went down while he was firing at it: side.
signal scored(side: String)

const SCAN := 0.4                   # s between looks for targets
const KEEP := 60.0                  # m: a target this much worse than the current one does not win

var _rng := RandomNumberGenerator.new()
var _scan_cd := 0.0
var _list: Array = []
var _prev := {}                     # key -> [pos, time] for target speed
var _vel := {}                      # key -> Vector3
var _time := 0.0
var _st := {}                       # side -> per-gun state
var _turn := 0.0                    # the aircraft's turn rate, rad/s
var _last_basis := Basis.IDENTITY
var _have_basis := false
## Rounds the crew fired, per side (tests, the HUD).
var rounds := {}


func _init(seed_value := 4242) -> void:
	_rng.seed = seed_value


## Whether the crew is on this gun right now (aiming or firing).
func manning(side: String) -> bool:
	return _st.has(side) and (_st[side] as Dictionary).get("on", false)


## What the crew on `side` is shooting at, or {}.
func target_of(side: String) -> Dictionary:
	return _st.get(side, {}).get("target", {})


## One step for every gun in `guns` (side -> DoorGunner) whose side is not in `skip`. Turns the
## guns and returns side -> trigger. `heli_basis` / `heli_vel`: the aircraft's attitude and
## velocity (manoeuvring spoils their aim).
func update(dt: float, guns: Dictionary, skip: Array, heli_basis: Basis, heli_vel: Vector3) -> Dictionary:
	_time += dt
	if _have_basis and dt > 0.0:
		var dq := (_last_basis.orthonormalized().inverse() * heli_basis.orthonormalized()).get_rotation_quaternion()
		_turn = lerpf(_turn, dq.get_angle() / dt, clampf(dt * 4.0, 0.0, 1.0))
	_last_basis = heli_basis
	_have_basis = true
	_scan_cd -= dt
	if _scan_cd <= 0.0:
		_scan_cd = SCAN
		_rescan()
	var out := {}
	for side in guns:
		var g: DoorGunner = guns[side]
		var st: Dictionary = _st.get(side, {})
		_st[side] = st
		if skip.has(side) or not weapons_free or g.stowed or not g.is_ready() or not g.manned() \
				or g.ammo <= int(g.rounds_per_gun * reserve):
			st["on"] = false
			st["target"] = {}
			out[side] = false
			continue
		out[side] = _gun(dt, side, g, st, heli_vel)
	return out


func _rescan() -> void:
	_list = targets.call() if targets.is_valid() else []
	var seen := {}
	for t: Dictionary in _list:
		var k = t["key"]
		seen[k] = true
		var p: Vector3 = t["pos"]
		if _prev.has(k):
			var dt := _time - float(_prev[k][1])
			if dt > 0.05:
				_vel[k] = (p - (_prev[k][0] as Vector3)) / dt
				_prev[k] = [p, _time]
		else:
			_prev[k] = [p, _time]
			_vel[k] = Vector3.ZERO
		if t.has("vel"):
			_vel[k] = t["vel"]
	for k in _prev.keys():
		if not seen.has(k):
			_prev.erase(k)
			_vel.erase(k)


func _range(g: DoorGunner) -> float:
	var d := float(Ballistics.terminal(g.round_id).get("cal", 7.62))
	return max_range * (1.4 if d >= 12.0 else 1.0)


func _aim_point(t: Dictionary) -> Vector3:
	return (t["pos"] as Vector3) + Vector3.UP * float(t.get("height", 1.0)) * 0.6


func _friendly_near(p: Vector3, from: Vector3) -> bool:
	if not friendlies.is_valid():
		return false
	var seg := p - from
	var len2 := maxf(seg.length_squared(), 1e-4)
	for f: Vector3 in friendlies.call():
		if Vector2(f.x - p.x, f.z - p.z).length() < friendly_clear:
			return true
		# under the line of fire, short of the target (rounds that fall short)
		var t := clampf((f - from).dot(seg) / len2, 0.0, 1.0)
		if t > 0.5 and (from + seg * t).distance_to(f) < friendly_clear * 0.5:
			return true
	return false


## A target this gun can hit from here: in range, in its arc, in sight, clear of friendlies.
func _can_engage(g: DoorGunner, muzzle: Vector3, t: Dictionary, rng: float) -> bool:
	var p := _aim_point(t)
	var d := muzzle.distance_to(p)
	if d > rng or d < 3.0:
		return false
	var a := g.angles_for((p - muzzle).normalized())
	var m := deg_to_rad(2.0)
	if a.x < g.yaw_limits.x - m or a.x > g.yaw_limits.y + m or a.y < g.pitch_limits.x - m or a.y > g.pitch_limits.y + m:
		return false
	if los.is_valid() and not los.call(muzzle, p):
		return false
	return not _friendly_near(p, muzzle)


func _pick(side: String, g: DoorGunner, muzzle: Vector3, st: Dictionary) -> Dictionary:
	var rng := _range(g)
	var cur: Dictionary = st.get("target", {})
	var best := {}
	var best_s := INF
	# the other gun's target counts for less: spread the fire
	var other := {}
	for s in _st:
		if s != side:
			other[(_st[s] as Dictionary).get("target", {}).get("key", null)] = true
	for t: Dictionary in _list:
		if not _can_engage(g, muzzle, t, rng):
			continue
		var s := muzzle.distance_to(t["pos"]) - float(t.get("priority", 0.0))
		if other.has(t["key"]):
			s += 40.0
		if not cur.is_empty() and t["key"] == cur.get("key"):
			s -= KEEP
		if s < best_s:
			best_s = s
			best = t
	return best


func _gun(dt: float, side: String, g: DoorGunner, st: Dictionary, heli_vel: Vector3) -> bool:
	var muzzle := g.muzzle_point()
	var s: float = skill.get(side, USUAL_SKILL)
	var hurt := g.crew_state == 1
	var slow := lerpf(1.21, 0.61, s) * (WOUNDED_SLOW if hurt else 1.0)
	var err := lerpf(1.21, 0.61, s) * (WOUNDED_ERR if hurt else 1.0)
	st["look_cd"] = float(st.get("look_cd", 0.0)) - dt
	var cur: Dictionary = st.get("target", {})
	# fresh data for the current target (it moves), or it is gone from the list
	if not cur.is_empty():
		var fresh := {}
		for t: Dictionary in _list:
			if t["key"] == cur["key"]:
				fresh = t
				break
		if fresh.is_empty() and _time - float(st.get("shot_t", -99.0)) < 2.0 and is_down.is_valid() and is_down.call(cur["key"]):
			scored.emit(side)
		cur = fresh
	if float(st["look_cd"]) <= 0.0:
		st["look_cd"] = SCAN
		var pick := _pick(side, g, muzzle, st)
		if not pick.is_empty():
			if cur.is_empty() or pick["key"] != cur["key"]:
				st["react"] = _rng.randf_range(reaction.x, reaction.y) * slow
				st["left"] = 0
			cur = pick
			st["seen"] = _time
			st["last"] = _aim_point(pick)
		elif not cur.is_empty() and _can_engage(g, muzzle, cur, _range(g)):
			st["seen"] = _time
			st["last"] = _aim_point(cur)
		else:
			cur = {}
	st["target"] = cur
	var aim := Vector3.INF
	var suppressing := false
	if not cur.is_empty():
		aim = _aim_point(cur)
		var v: Vector3 = _vel.get(cur["key"], Vector3.ZERO)
		var tof := Ballistics.flight_time(g.round_id, muzzle.distance_to(aim), g.muzzle_velocity)
		aim += v * tof * float(st.get("lead", 0.8))
	elif st.has("last") and _time - float(st.get("seen", -99.0)) < suppress_time \
			and not _friendly_near(st["last"], muzzle):
		aim = st["last"]     # it went behind cover: keep hosing the spot
		suppressing = true
	if aim == Vector3.INF:
		st["on"] = false
		st.erase("last")
		return false
	st["on"] = true
	st["react"] = float(st.get("react", 0.0)) - dt
	st["cd"] = float(st.get("cd", 0.0)) - dt
	var dist := muzzle.distance_to(aim)
	# the error drifts about (a man swinging a heavy gun from a moving aircraft)
	st["wander_cd"] = float(st.get("wander_cd", 0.0)) - dt
	var sigma := err_base + err_per_m * dist + err_per_speed * heli_vel.length() + err_per_turn * _turn
	sigma *= err
	if float(st["wander_cd"]) <= 0.0:
		st["wander_cd"] = _rng.randf_range(0.25, 0.5)
		st["wander_to"] = Vector3(_rng.randfn(0.0, sigma), _rng.randfn(0.0, sigma * 0.6), _rng.randfn(0.0, sigma))
	var w: Vector3 = st.get("wander", Vector3.ZERO)
	w = w.lerp(st.get("wander_to", Vector3.ZERO), clampf(dt * 3.0, 0.0, 1.0))
	st["wander"] = w
	var firing_for := float(st.get("burst_t", 0.0))
	var walk := lerpf(1.0, walk_in, clampf(firing_for / 1.2, 0.0, 1.0))
	var guess := 1.0 + float(st.get("guess", 0.0)) * walk
	var held := muzzle + (aim + w * walk - muzzle) * guess
	var dir := Ballistics.aim_dir(muzzle, held, g.round_id, heli_vel, 1, g.muzzle_velocity)
	var in_arc := g.slew_to(dir, dt, slew_rate / (WOUNDED_SLOW if hurt else 1.0))
	var on := in_arc and g.barrel_dir().dot(dir) > cos(deg_to_rad(2.5))
	# bursts: so many rounds, then a breather
	var left := int(st.get("left", 0))
	if left <= 0:
		st["burst_t"] = 0.0
		if float(st["react"]) > 0.0 or float(st["cd"]) > 0.0 or not on:
			return false
		var n := g.fire_rate * _rng.randf_range(0.5, 1.3) * (1.4 if suppressing else 1.0)
		left = clampi(int(n), 5, 110)
		st["left"] = left
		st["shots0"] = g.shots_fired
		st["guess"] = _rng.randfn(0.0, range_error)
		st["lead"] = _rng.randf_range(0.5, 1.1)
		# each burst starts somewhere new
		st["wander"] = Vector3(_rng.randfn(0.0, sigma), _rng.randfn(0.0, sigma * 0.6), _rng.randfn(0.0, sigma))
	if not in_arc:
		st["left"] = 0
		return false
	st["burst_t"] = firing_for + dt
	st["shot_t"] = _time
	var fired := g.shots_fired - int(st.get("shots0", g.shots_fired))
	if fired >= left or g.ammo <= int(g.rounds_per_gun * reserve):
		rounds[side] = int(rounds.get(side, 0)) + fired
		st["left"] = 0
		st["cd"] = _rng.randf_range(rest.x, rest.y) * slow
		return false
	return true


## A crew that fights the Battlefield's enemies: insurgents and vehicle gunners on the ground,
## hostile aircraft in battle.air_targets when there are any. Those shooting at us come first.
static func for_battle(battle: Battlefield) -> CrewGunners:
	var c := CrewGunners.new()
	c.targets = func() -> Array:
		var out := []
		for b: SoldierBrain in battle.enemies_of(SoldierBrain.FRIENDLY):
			if b.lies_in_wait:
				continue          # hidden: nobody has seen him yet
			var pri := 0.0
			var h := 1.1 if b.crouched else 1.7
			if b.is_vehicle_gunner():
				if bool(VehicleBrain.KINDS[b.vehicle.kind].get("enclosed", false)):
					continue      # in a turret: 7.62 mm only rattles the armour
				pri = 100.0
				h = 2.2
			match b.role:
				"rpg": pri = maxf(pri, 140.0)
				"machine_gunner": pri = maxf(pri, 90.0)
			if b.firing:
				pri += 50.0
			# a sniper after the pilot, and the enemy shooting up a hot LZ we are sitting on
			if b.heli_hunter == "sniper":
				pri = maxf(pri, 120.0)
			if b.has_meta("lz_threat"):
				pri += HotLz.CREW_PRIORITY
			if b.state == SoldierBrain.State.FLEE:
				pri -= 120.0
			# keys are all Strings: soldiers and aircraft side by side compare without a type error
			out.append({"key": "s%d" % b.id, "pos": b.pos, "height": h, "priority": pri, "air": false})
		if "air_targets" in battle:
			for a in battle.get("air_targets"):
				if is_instance_valid(a) and a is Helicopter and not (a as Helicopter).fm.crashed:
					var hh := a as Helicopter
					out.append({"key": "air%d" % hh.get_instance_id(), "pos": hh.aim_point(), "height": 0.0,
						"vel": hh.fm.vel, "priority": 200.0, "air": true})
		return out
	c.is_down = func(key: String) -> bool:
		if not key.begins_with("s"):
			return false
		var id := int(key.substr(1))
		return id >= 0 and id < battle.soldiers.size() and battle.soldiers[id].id == id and not battle.soldiers[id].alive()
	c.friendlies = func() -> Array:
		var out := []
		for b: SoldierBrain in battle.soldiers:
			if b.team == SoldierBrain.FRIENDLY and not b.is_dead() and b.state != SoldierBrain.State.RIDING:
				out.append(b.pos)
		return out
	c.los = func(a: Vector3, b: Vector3) -> bool:
		return CombatMath.has_los(a, b, battle.obstacles)
	return c
