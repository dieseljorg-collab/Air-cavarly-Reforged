class_name EnemyRounds
extends Node3D
## Enemy rounds fired at the aircraft, flown for real (Ballistics): they take time to get there,
## drop, slow down, and hit whatever aircraft is in their path when they arrive, not where it
## was when they were fired. Each step of a round is traced through the hit zones of every
## aircraft close to it, in the aircraft's own moving frame, so a fast helicopter can fly out
## of a burst. RPG rockets burn their motor, fall, and self-destruct at about 920 m.
##
## Tracer rounds are drawn (green for Warsaw Pact ammunition). On a co-op client (`mirror`) the
## host's tracer rounds fly here only to be seen: they stop on aircraft but do no damage.
##
## Lives in world space (top_level) so rounds keep flying after the shooter is gone.

## A tracer round left a shooter (co-op sends it to the clients): from, launch velocity, round.
signal fired(from: Vector3, vel: Vector3, round_id: String)
## A round struck an aircraft at `at` (world).
signal struck(at: Vector3, aircraft: Node3D)

const MAX_ROUNDS := 400
const NEAR := 16.0                  # m: only aircraft this close to a step are traced

var ground_height: Callable = func(_p: Vector3) -> float: return 0.0
## () -> Array of Helicopter that rounds can hit.
var aircraft: Callable = func() -> Array: return []
## (at, radius, damage, from) -> void: where a rocket bursts.
var blast: Callable

var _r: Array[Dictionary] = []
var _mesh: QuadMesh
var _mats := {}                     # colour -> material
var _pool := {}                     # colour -> Array[MeshInstance3D]
var hits := 0


func _ready() -> void:
	top_level = true
	_mesh = Fx.streak_mesh()


## One round. `damage` 0 or `mirror` = only seen. `from_shooter` is where it came from (blasts).
func fire(from: Vector3, vel: Vector3, round_id: String, damage := 0.0, tracer := true, mirror := false, rocket := false) -> void:
	if _r.size() >= MAX_ROUNDS:
		return
	if tracer and not mirror:
		fired.emit(from, vel, round_id)
	var rd := Ballistics.round_data(round_id)
	var node: MeshInstance3D = null
	if tracer and _mesh:
		node = _take(rd["colour"])
	_r.append({"pos": from, "vel": vel, "id": round_id, "k": float(rd["k"]), "age": 0.0,
		"life": float(rd.get("life", 6.0)), "burnout": Ballistics.time_to(float(rd["tracer"]), vel.length(), float(rd["k"])),
		"dmg": damage, "mirror": mirror, "rocket": rocket or rd.has("burn"), "node": node, "origin": from,
		"trail": FxTrail.new("atgm") if rocket or rd.has("burn") else null})


func count() -> int:
	return _r.size()


func _physics_process(dt: float) -> void:
	step(dt)


func step(dt: float) -> void:
	var planes: Array = aircraft.call()
	var i := 0
	while i < _r.size():
		var r := _r[i]
		var p: Vector3 = r["pos"]
		var v: Vector3 = r["vel"]
		var nv := Ballistics.step_velocity(v, r["k"], dt, Ballistics.thrust_at(r["id"], r["age"]))
		var np := p + (v + nv) * 0.5 * dt
		r["age"] = float(r["age"]) + dt
		var end := ""
		var at := np
		# aircraft in the way (traced in each one's frame: it moved too during this step)
		for h: Helicopter in planes:
			if not is_instance_valid(h) or not h.visible or h.fm.crashed:
				continue
			var c := h.global_position
			if _seg_dist(p, np, c) > NEAR:
				continue
			var a := p - h.fm.vel * dt
			var seg := np - a
			var len := seg.length()
			if len < 1e-4:
				continue
			var res := h.take_round(a, seg / len, 0.0 if r["mirror"] else float(r["dmg"]), len, r["id"], v.length())
			if res["hit"]:
				end = "aircraft"
				at = res["point"]
				hits += 1
				struck.emit(at, h)
				if h.fx:
					h.fx.spark(at)
				break
		if end == "":
			var g: float = ground_height.call(np)
			if np.y <= g:
				end = "ground"
				var f := (p.y - g) / maxf(p.y - np.y, 0.0001)
				at = p.lerp(np, clampf(f, 0.0, 1.0))
				at.y = g
				if r["node"] and not r["rocket"]:
					_lands(at, r["id"])
			elif float(r["age"]) > float(r["life"]):
				end = "expired"
		if end != "":
			if r["rocket"] and not r["mirror"] and blast.is_valid():
				blast.call(at, 4.0, 120.0, r["origin"])
			_end(i)
			continue
		r["pos"] = np
		r["vel"] = nv
		if r["trail"]:
			(r["trail"] as FxTrail).step(np)
		var t: MeshInstance3D = r["node"]
		if t and float(r["age"]) > float(r["burnout"]) and not r["rocket"]:
			_release(t)
			r["node"] = null
			t = null
		if t:
			var len := clampf(nv.length() * dt * 1.5, 1.0, 14.0)
			var fwd := nv.normalized()
			var up := Vector3.UP if absf(fwd.y) < 0.99 else Vector3.RIGHT
			var w := 2.0 if r["rocket"] else 1.0
			t.global_transform = Transform3D(Ballistics.stretch(Basis.looking_at(fwd, up), w, len), np - fwd * len * 0.5)
		i += 1


## A tracer round comes down: dirt, or the burst of a cannon shell.
func _lands(at: Vector3, id: String) -> void:
	var cal := Fx.calibre(id)
	if cal < 18.0:
		Fx.hit_ground(at, cal)
	else:
		Fx.burst(at, 0.01 * cal)


static func _seg_dist(a: Vector3, b: Vector3, c: Vector3) -> float:
	var ab := b - a
	var l2 := ab.length_squared()
	var t := 0.0 if l2 < 1e-6 else clampf((c - a).dot(ab) / l2, 0.0, 1.0)
	return (a + ab * t).distance_to(c)


func _end(i: int) -> void:
	var t: MeshInstance3D = _r[i]["node"]
	if t:
		_release(t)
	_r[i] = _r[_r.size() - 1]
	_r.pop_back()


func _take(c: Color) -> MeshInstance3D:
	var pool: Array = _pool.get(c, [])
	_pool[c] = pool
	var t: MeshInstance3D
	if not pool.is_empty():
		t = pool.pop_back()
	else:
		if not _mats.has(c):
			_mats[c] = Fx.streak_material(c, 0.3 * maxf(Bullets.night_glow, 1.0))
		t = MeshInstance3D.new()
		t.mesh = _mesh
		t.material_override = _mats[c]
		t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		t.set_meta("colour", c)
		add_child(t)
	t.visible = true
	return t


func _release(t: MeshInstance3D) -> void:
	t.visible = false
	(_pool[t.get_meta("colour")] as Array).append(t)
