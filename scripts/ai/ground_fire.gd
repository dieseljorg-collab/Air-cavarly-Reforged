class_name GroundFire
extends Node3D
## The heavy weapons of the ground vehicles that don't shoot straight at what they see:
##
## - Indirect fire (VehicleBrain.KINDS "artillery"): howitzers and the BM-21 rocket launcher. A
##   battery with its crew picks a target its side has seen, inside its reach and clear of its own
##   men, turns and raises the gun, fires its rounds one after the other and loads again. Each round
##   takes its real time on a real arc and lands with a spread that grows with the range.
## - Anti-tank missiles (KINDS "missile"): the Konkurs on the BMP-2. Fired at a vehicle in reach
##   instead of the gun, guided the whole way, so the crew cannot fire anything else meanwhile.
##
## The MotorPool steps the logic; drawing is one mesh of flames and one of smoke puffs for all of them.

const G := 9.81
const SLEW := 0.35                   # rad/s, how fast the crew lays a gun
const LOOK_EVERY := 3.0              # s between looks for a target
const SWING := 0.12                  # rad/s, how fast they swing a gun round by its trails
const SAFE := 180.0                  # no rounds this close to their own men (plus the spread)
const CLUSTER := 70.0                # men this close together are one target
const WARN := 350.0                  # the squad and the pilot hear about rounds coming down this close
const TRAIL := 6.0
const FLAMES := 48
const PUFFS := 320
const SMOKE := Color(0.80, 0.78, 0.74)
const EARTH := Color(0.36, 0.29, 0.21)

var pool: MotorPool
var bf: Battlefield
## Fire missions under way, by vehicle id: {v, target, left, cd, laid, a (the KINDS data), speed}.
var missions := {}
var _ready_at := {}                  # vehicle id -> time its next mission or missile may start
var _missiles_left := {}             # vehicle id -> missiles still aboard
## Shells a gun has beside it, by vehicle id (Defense mode); one that is not in here never runs out.
var shells := {}
var _time := 0.0
var _look := 1.0
var _flying := []                    # {from, vel, t, time, burn, g, puff}: what is drawn in the air
var _flames: MultiMesh
var _smoke: MultiMesh
var _puffs := []                     # [place, drift, age, life, size, colour]
var _drawn := Vector2i(-1, -1)
var _rng := RandomNumberGenerator.new()


func _init(p_pool: MotorPool) -> void:
	name = "GroundFire"
	pool = p_pool
	bf = p_pool.bf
	_rng.seed = 1988


func _ready() -> void:
	var flame := QuadMesh.new()
	flame.size = Vector2(2.6, 2.6)
	_flames = _sheet(flame, FLAMES, true)
	var puff := QuadMesh.new()
	puff.size = Vector2(1, 1)
	_smoke = _sheet(puff, PUFFS, false)


func _sheet(mesh: QuadMesh, n: int, glow: bool) -> MultiMesh:
	var soft := GradientTexture2D.new()
	soft.width = 64
	soft.height = 64
	soft.fill = GradientTexture2D.FILL_RADIAL
	soft.fill_from = Vector2(0.5, 0.5)
	soft.fill_to = Vector2(1.0, 0.5)
	soft.gradient = Gradient.new()
	soft.gradient.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
	soft.gradient.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.7), Color(1, 1, 1, 0)])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.billboard_keep_scale = true
	m.vertex_color_use_as_albedo = true
	m.albedo_texture = soft
	if glow:
		m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mesh.material = m
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = n
	mm.visible_instance_count = 0
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.custom_aabb = AABB(Vector3(-30000, -500, -30000), Vector3(60000, 12000, 60000))
	add_child(mi)
	return mm


# --- logic ----------------------------------------------------------------------------------------
func update(dt: float) -> void:
	_time += dt
	_look -= dt
	if _look <= 0.0:
		_look = LOOK_EVERY
		for v in pool.vehicles:
			if VehicleBrain.KINDS[v.kind].has("artillery") and not v.player:
				_find_target(v)
	for id: int in missions.keys():
		_step_mission(missions[id], dt)


func _crewed(v: VehicleBrain) -> bool:
	return not v.destroyed and v.occupants().any(func(s: SoldierBrain) -> bool: return s.state == SoldierBrain.State.IN_VEHICLE)


## A battery with nothing to do looks for the best target its side knows about.
func _find_target(v: VehicleBrain) -> void:
	if v.drill or missions.has(v.id) or _time < float(_ready_at.get(v.id, 0.0)) or not _crewed(v):
		return
	var g := v.gunner()
	if g and (g.target != null or g.holds_fire):
		return                       # firing straight at someone close by
	var known: Array = bf.contacts(v.team).values()
	var best := Vector3.INF
	var most := 0
	for p: Vector3 in known:
		if not in_reach(v, p) or _near_own(v, p):
			continue
		var n := 0
		for q: Vector3 in known:
			n += int(p.distance_squared_to(q) < CLUSTER * CLUSTER)
		if n > most:
			most = n
			best = p
	if best != Vector3.INF:
		fire_mission(v, best)


static func in_reach(v: VehicleBrain, p: Vector3) -> bool:
	var reach: Vector2 = VehicleBrain.KINDS[v.kind]["artillery"]["reach"]
	var d := Vector2(p.x - v.pos.x, p.z - v.pos.z).length()
	return d >= reach.x and d <= reach.y


func _near_own(v: VehicleBrain, p: Vector3) -> bool:
	var room := SAFE + 2.0 * float(v.stat("artillery")["spread"]) * p.distance_to(v.pos)
	for s: SoldierBrain in bf.soldiers:
		if s.team == v.team and s.alive() and s.pos.distance_squared_to(p) < room * room:
			return true
	return false


## Start a fire mission of vehicle `v` on `target` (`rounds` 0: as many as it usually fires).
## False when it can't: busy, still loading, wrecked or out of reach.
func fire_mission(v: VehicleBrain, target: Vector3, rounds := 0) -> bool:
	if int(shells.get(v.id, 1)) <= 0:
		return false
	if v.destroyed or missions.has(v.id) or (not v.drill and _time < float(_ready_at.get(v.id, 0.0))) or not in_reach(v, target):
		return false
	var a: Dictionary = v.stat("artillery")
	target.y = bf.ground_y(target)
	var dist := Vector2(target.x - v.pos.x, target.z - v.pos.z).length()
	# the smallest charge that still gets there with something to spare: a high arc, a steep fall
	var speeds: Array = a["speeds"]
	var speed: float = speeds[-1]
	for s: float in speeds:
		if dist < 0.85 * s * s / G:
			speed = s
			break
	var arc := solve(v.pos, target, speed)
	v.lay = Vector2(arc["yaw"], arc["elevation"])
	var from_yaw := v.gunner().facing if v.gunner() else v.heading
	var turn := maxf(absf(angle_difference(from_yaw, v.lay.x)), v.lay.y)
	# a gun on split trails only turns so far on its carriage: further round, the crew swings the trails
	var over := absf(angle_difference(v.heading, v.lay.x)) - float(VehicleBrain.KINDS[v.kind].get("traverse", TAU))
	turn += maxf(over, 0.0) / SWING * SLEW
	missions[v.id] = {"v": v, "target": target, "left": rounds if rounds > 0 else int(a["rounds"]), "cd": turn / SLEW + 1.5, "a": a, "speed": speed}
	_warn(v, target)
	return true


## A round out of `v`'s own ammunition. False when there is none left.
func spend(v: VehicleBrain) -> bool:
	if not shells.has(v.id):
		return true
	if int(shells[v.id]) <= 0:
		return false
	shells[v.id] = int(shells[v.id]) - 1
	return true


func missiles_left(v: VehicleBrain) -> int:
	return int(_missiles_left.get(v.id, (VehicleBrain.KINDS[v.kind].get("missile", {"count": 0}) as Dictionary)["count"]))


## `n` more missiles for `v`, up to twice what it came with.
func add_missiles(v: VehicleBrain, n: int) -> void:
	_missiles_left[v.id] = mini(missiles_left(v) + n, int(v.stat("missile")["count"]) * 2)


## A vehicle back from the depot: as new.
func forget(v: VehicleBrain) -> void:
	_missiles_left.erase(v.id)
	_ready_at.erase(v.id)
	shells.erase(v.id)
	missions.erase(v.id)
	v.lay = Vector2.INF


## The flat arc from `from` to `to` at `speed` m/s (no drag: the speeds in KINDS allow for it):
## {yaw, elevation, time, vel}.
static func solve(from: Vector3, to: Vector3, speed: float) -> Dictionary:
	var flat := Vector3(to.x - from.x, 0, to.z - from.z)
	var r := maxf(flat.length(), 1.0)
	var e := 0.5 * asin(clampf(G * r / (speed * speed), 0.0, 1.0))
	var t := r / (speed * cos(e))
	var up := (to.y - from.y + 0.5 * G * t * t) / t
	return {"yaw": atan2(-flat.x, -flat.z), "elevation": atan2(up, r / t), "time": t, "vel": flat / t + Vector3(0, up, 0)}


func _step_mission(m: Dictionary, dt: float) -> void:
	var v: VehicleBrain = m["v"]
	if v.destroyed or not (v.drill or _crewed(v)):
		_end(m)
		return
	m["cd"] = float(m["cd"]) - dt
	if v.gunner():
		v.gunner().facing = v.lay.x
	if absf(angle_difference(v.heading, v.lay.x)) > float(VehicleBrain.KINDS[v.kind].get("traverse", TAU)):
		v.heading = rotate_toward(v.heading, v.lay.x, SWING * dt)
	if float(m["cd"]) > 0.0:
		return
	if int(m["left"]) <= 0 or not spend(v):
		_end(m)
		return
	m["left"] = int(m["left"]) - 1
	m["cd"] = float(m["a"]["gap"]) * _rng.randf_range(0.92, 1.08) if int(m["left"]) > 0 else 2.0
	_fire_one(m)


func _end(m: Dictionary) -> void:
	var v: VehicleBrain = m["v"]
	v.lay = Vector2.INF
	missions.erase(v.id)
	_ready_at[v.id] = _time + float(m["a"]["rest"]) * _rng.randf_range(0.9, 1.2)


func _fire_one(m: Dictionary) -> void:
	var v: VehicleBrain = m["v"]
	var a: Dictionary = m["a"]
	var target: Vector3 = m["target"]
	var dir := Vector3(target.x - v.pos.x, 0, target.z - v.pos.z)
	var dist := dir.length()
	dir /= dist
	var sigma := maxf(float(a["spread"]) * dist, 8.0)
	var at := target + dir * _rng.randfn(0.0, sigma) + Vector3(dir.z, 0, -dir.x) * _rng.randfn(0.0, sigma * 0.6)
	at.y = bf.ground_y(at)
	var rocket := bool(a.get("rocket", false))
	var tube := Vector3.ZERO
	if rocket:                       # the next of the forty tubes
		var n := int(m["left"])
		tube = Vector3((n % 10 - 4.5) * 0.1465, (n / 10 - 1.5) * 0.15, 0)
	var from := _spot(v, "Muzzle", tube)
	var arc := solve(from, at, m["speed"])
	v.last_shot = Time.get_ticks_msec()
	bf.shot.emit(from, "grad" if rocket else "cannon", v.team)
	bf._count(Battlefield._tk(v.team) + (" rockets fired" if rocket else " shells fired"))
	var who := Battlefield._tk(v.team) + " artillery"
	var origin := v.pos
	bf._in_flight.append([float(arc["time"]), func() -> void:
		bf.blast_at(at, float(a["blast"]), float(a["damage"]), origin, who)
		if a.has("burst"):               # called by an observer far away: big enough to correct by
			bf._spawn_blast(at, a["burst"])
		for k in 5:                  # the earth it throws up
			_puff(at + _loose(2.0), _loose(3.0) + Vector3(0, 3.0 + k * 4.0, 0), 3.5, 7.0, EARTH)])
	var back := -(arc["vel"] as Vector3).normalized()
	if rocket:
		_flying.append({"from": from, "vel": arc["vel"], "t": 0.0, "time": minf(1.8, arc["time"]), "g": G, "puff": 0.0, "size": 1.0})
		var tail := _spot(v, "Breech", tube)
		for k in 3:
			_puff(tail + back * (1.0 + k * 2.0), back * _rng.randf_range(5.0, 12.0) + _loose(1.2), 4.0, 3.2)
	else:
		for k in 5:
			_puff(from - back * (0.6 + k * 0.9), -back * _rng.randf_range(2.0, 6.0) + _loose(1.5), 1.6, 1.7)
		for k in 4:                  # and the dust it shakes off the ground
			_puff(v.pos + _loose(3.0) + Vector3(0, 0.4, 0), _loose(1.5), 2.2, 2.2)


## "INCOMING" on the radio when the rounds will land near the squad or the player's aircraft.
func _warn(v: VehicleBrain, target: Vector3) -> void:
	if v.team != SoldierBrain.ENEMY:
		return
	var near := bf.heli != null and Vector2(bf.heli.global_position.x - target.x, bf.heli.global_position.z - target.z).length() < WARN
	for s: SoldierBrain in bf.soldiers:
		near = near or (s.team == SoldierBrain.FRIENDLY and s.alive() and s.pos.distance_squared_to(target) < WARN * WARN)
	if near:
		bf._say("INCOMING %s" % ("ROCKETS" if v.stat("artillery").get("rocket", false) else "ARTILLERY"), 3.0)


## A single shell of `v`'s own cannon straight at the vehicle `prey` (VehicleDrill; in a fight the
## gunner does it through Battlefield.fire).
func fire_cannon(v: VehicleBrain, prey: VehicleBrain) -> void:
	var c := v.cannon()
	var rid := String(v.stat("gun_round"))
	var from := _spot(v, "Muzzle")
	var to := prey.pos + Vector3(0, 1.1, 0)
	v.last_shot = Time.get_ticks_msec()
	bf.shot.emit(from, "cannon", v.team)
	bf._spawn_tracer(from, to, rid)
	bf._in_flight.append([Ballistics.flight_time(rid, from.distance_to(to)), func() -> void:
		pool.round_hit(prey, rid, Ballistics.velocity(rid), to - from, 60.0)
		bf.blast_at(to, float(c["blast"]), float(c["damage"]), from, "tank gun")])
	var dir := (to - from).normalized()
	for k in 5:
		_puff(from + dir * (0.6 + k * 0.9), dir * _rng.randf_range(2.0, 6.0) + _loose(1.5), 1.6, 1.7)


## A burst of `n` rounds of `v`'s autocannon at the vehicle `prey` (VehicleDrill, like fire_cannon).
func fire_burst(v: VehicleBrain, prey: VehicleBrain, n: int, gap: float) -> void:
	var rid := String(v.stat("gun_round"))
	for k in n:
		bf._in_flight.append([k * gap, func() -> void:
			var from := _spot(v, "Muzzle")
			var to := prey.pos + Vector3(0, 1.1, 0) + _loose(1.2)
			v.last_shot = Time.get_ticks_msec()
			bf.shot.emit(from, "machine_gunner", v.team)
			if k % 3 == 0:
				bf._spawn_tracer(from, to, rid)
			bf._in_flight.append([Ballistics.flight_time(rid, from.distance_to(to)), func() -> void:
				if not prey.destroyed:
					pool.round_hit(prey, rid, Ballistics.velocity(rid) * 0.7, to - from, 6.0)])])


# --- anti-tank missiles -----------------------------------------------------------------------------
## The gunner of `shooter`'s vehicle fires a missile at the vehicle `target` sits in. False when it
## has none, or needs none: too close, a soft target, still loading.
func launch(shooter: SoldierBrain, target: SoldierBrain, dist: float) -> bool:
	if not shooter.is_vehicle_gunner() or target.vehicle == null:
		return false
	var v := shooter.vehicle
	var d: Dictionary = VehicleBrain.KINDS[v.kind].get("missile", {})
	if d.is_empty() or _time < float(_ready_at.get(v.id, 0.0)):
		return false
	var left := int(_missiles_left.get(v.id, d["count"]))
	var prey := target.vehicle
	var reach: Vector2 = d["reach"]
	if left <= 0 or dist < reach.x or dist > reach.y or absf(v.speed) > 1.0 or not _worth_it(prey):
		return false
	_missiles_left[v.id] = left - 1
	fire_missile(v, prey, 0.88 - 0.4 * shooter.suppression - (0.12 if absf(prey.speed) > 3.0 else 0.0))
	bf.report_contact(target.team, shooter)
	return true


func _worth_it(prey: VehicleBrain) -> bool:
	return float(prey.stat("armour")["side"]) >= 7.0


## A missile from `v` to `prey`; `chance` that it strikes.
func fire_missile(v: VehicleBrain, prey: VehicleBrain, chance: float) -> void:
	var d: Dictionary = v.stat("missile")
	var from := _spot(v, "Launcher")
	var to := prey.pos + Vector3(0, 1.2, 0)
	var time := from.distance_to(to) / float(d["speed"])
	var rest: Vector2 = d["rest"]
	_ready_at[v.id] = _time + time + _rng.randf_range(rest.x, rest.y)
	bf.rocket.emit(from, v.team)
	bf._count(Battlefield._tk(v.team) + " missiles")
	var hit := _rng.randf() < chance
	if not hit:
		to += Vector3(_rng.randf_range(-6, 6), 0, _rng.randf_range(-6, 6))
	_flying.append({"from": from, "vel": (to - from) / time, "t": 0.0, "time": time, "g": 0.0, "puff": 0.0, "size": 0.55, "prey": prey if hit else null})
	var dir := to - from
	bf._in_flight.append([time, func() -> void:
		if hit:
			pool.round_hit(prey, d.get("round", "atgm"), float(d["speed"]), dir, _rng.randf_range(12.0, 18.0))
			bf.blast.emit(prey.pos)
			bf._spawn_blast(prey.pos + Vector3(0, 1, 0), 0.6)
		else:
			to.y = bf.ground_y(to)
			bf.blast_at(to, 4.0, 120.0, v.pos, Battlefield._tk(v.team) + " missile")])
	for k in 3:
		_puff(from - dir.normalized() * (1.0 + k), -dir.normalized() * 4.0 + _loose(0.8), 1.4, 1.2)


## The smoke a missile leaves behind its launcher.
func backblast(from: Vector3, back: Vector3) -> void:
	for k in 5:
		_puff(from + back * (1.0 + k * 1.2), back * 7.0 + _loose(1.5), 2.4, 2.0)


# --- drawing ------------------------------------------------------------------------------------------
## Where a named empty of the vehicle's model is now, moved by `off` in its frame.
func _spot(v: VehicleBrain, spot: String, off := Vector3.ZERO) -> Vector3:
	var view: Node3D = pool.views.get(v.id)
	var n := view.find_child(spot, true, false) as Node3D if view else null
	if n == null or not n.is_inside_tree():
		return v.pos + Vector3(0, float(v.stat("height")), 0) + v.forward() * 2.0
	return n.global_transform * off


func _loose(k: float) -> Vector3:
	return Vector3(_rng.randf_range(-k, k), _rng.randf_range(0, k * 0.5), _rng.randf_range(-k, k))


func _puff(at: Vector3, drift: Vector3, life: float, size: float, colour := SMOKE) -> void:
	if _puffs.size() >= PUFFS:
		_puffs.pop_front()
	_puffs.append([at, drift, 0.0, life * _rng.randf_range(0.8, 1.3), size, colour])


func _process(dt: float) -> void:
	if _flying.is_empty() and _puffs.is_empty():
		if _drawn != Vector2i.ZERO and _flames:
			_drawn = Vector2i.ZERO
			_flames.visible_instance_count = 0
			_smoke.visible_instance_count = 0
		return
	var n := 0
	var i := 0
	while i < _flying.size():
		var f: Dictionary = _flying[i]
		f["t"] = float(f["t"]) + dt
		var t: float = f["t"]
		if t >= float(f["time"]):
			_flying.remove_at(i)
			continue
		if f.get("prey") != null:        # guided: bend toward where the vehicle is now
			var p: VehicleBrain = f["prey"]
			f["vel"] = (p.pos + Vector3(0, 1.2, 0) - (f["from"] as Vector3)) / float(f["time"])
		var at: Vector3 = f["from"] + f["vel"] * t - Vector3(0, 0.5 * float(f["g"]) * t * t, 0)
		var gone := (f["vel"] as Vector3).length() * dt        # a puff every few metres of its way
		f["puff"] = float(f["puff"]) + gone
		while float(f["puff"]) > TRAIL:
			f["puff"] = float(f["puff"]) - TRAIL
			_puff(at - (f["vel"] as Vector3).normalized() * float(f["puff"]), _loose(0.6), 1.3, 2.4 * float(f["size"]))
		if n < FLAMES:
			var s := float(f["size"]) * _rng.randf_range(0.8, 1.2)
			_flames.set_instance_transform(n, Transform3D(Basis.from_scale(Vector3(s, s, s)), at))
			_flames.set_instance_color(n, Color(1.0, 0.72, 0.35, 1.0))
			n += 1
		i += 1
	_flames.visible_instance_count = n
	i = 0
	while i < _puffs.size():
		var q: Array = _puffs[i]
		q[2] = float(q[2]) + dt
		if float(q[2]) >= float(q[3]):
			_puffs.remove_at(i)
			continue
		q[1] = (q[1] as Vector3) * exp(-dt * 1.4)
		q[0] = (q[0] as Vector3) + (q[1] as Vector3) * dt
		var k := float(q[2]) / float(q[3])
		var s := float(q[4]) * (0.6 + 1.8 * sqrt(k))
		_smoke.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3(s, s, s)), q[0]))
		_smoke.set_instance_color(i, Color(q[5], 0.75 * (1.0 - k) * minf(k * 12.0, 1.0)))
		i += 1
	_smoke.visible_instance_count = _puffs.size()
	_drawn = Vector2i(n, _puffs.size())
