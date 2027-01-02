class_name EnemyMissiles
extends Node3D
## Puts the MANPADS teams' missiles (Manpads) into the world: picks out the gunners, tells the
## aircraft when one is fired at it (Helicopter.missile_launched), hands each aircraft's burning
## flare salvos to the missiles, and when one bursts by its target applies the warhead through
## the aircraft's hit zones (Helicopter.take_round with the "manpads" warhead).
##
## Draws each missile (a small body and its motor flame) and the white smoke trail it leaves.
## Lives in world space (top_level). Owned by AirDefense; in co-op the host's does all this and the
## clients have one that only draws the host's missiles (mirror).

const PUFF_EVERY := 0.04
const PUFF_LIFE := 5.0
const MAX_PUFFS := 400
const TRAIL_RATE := 20.0

var battle: Battlefield
var side := SoldierBrain.ENEMY       # whose teams these are
var logic := Manpads.new()
## Who has which aircraft in sight (shared with AirDefense).
var watch := AirWatch.new()
var launches := 0
var hits := 0

var _puffs: Array[Dictionary] = []     # {pos, age}
var _puff_t := 0.0
var _trail: MultiMeshInstance3D
var _bodies: Array[Node3D] = []        # of the missiles in the air
var _body_mesh: CapsuleMesh
var _body_mat: StandardMaterial3D
var _flame_mat: StandardMaterial3D


func _ready() -> void:
	top_level = true
	_body_mesh = CapsuleMesh.new()
	_body_mesh.radius = 0.05
	_body_mesh.height = 1.4
	_body_mesh.radial_segments = 6
	_body_mesh.rings = 1
	_body_mat = StandardMaterial3D.new()
	_body_mat.albedo_color = Color(0.35, 0.37, 0.33)
	_flame_mat = StandardMaterial3D.new()
	_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_mat.albedo_color = Color(1.0, 0.9, 0.6)
	_flame_mat.emission_enabled = true
	_flame_mat.emission = Color(1.0, 0.75, 0.4)
	_flame_mat.emission_energy_multiplier = 10.0
	# the trail is a chain of soft tubes from one smoke point to the next (puffs at missile speed
	# would leave gaps between them)
	var quad := CylinderMesh.new()
	quad.top_radius = 0.5
	quad.bottom_radius = 0.5
	quad.height = 1.0
	quad.radial_segments = 6
	quad.rings = 1
	quad.cap_top = false
	quad.cap_bottom = false
	var smoke := StandardMaterial3D.new()
	smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke.vertex_color_use_as_albedo = true
	smoke.albedo_color = Color(0.92, 0.92, 0.9)
	quad.material = smoke
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = MAX_PUFFS
	mm.visible_instance_count = 0
	_trail = MultiMeshInstance3D.new()
	_trail.multimesh = mm
	_trail.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_trail)


## MANPADS gunners still holding a missile (AirDefense keeps them off the rifle list).
func armed(b: SoldierBrain) -> bool:
	return b.manpads != "" and logic.left(b) > 0


## A fighter fires one at `target`, which hears of it like of any other. `rail`: the node it hung there as, for its looks.
func launch(from: Vector3, vel: Vector3, kind: String, target: Helicopter, guide := Callable(), rail: Node3D = null) -> void:
	logic.launch(from, vel, kind, target.get_instance_id(), guide)
	if rail:
		var n := FlyingMissile.of(rail)
		add_child(n)
		_bodies.append(n)
		logic.missiles[-1]["node"] = n
	launches += 1
	battle.rocket.emit(from, side)
	target.missile_launched(from, bool(Manpads.type_of(kind).get("radar", false)))


## Its smoke still hangs in the air.
func smoking() -> bool:
	return not _puffs.is_empty()


## How many still home on `target`.
func flying_at(target: Helicopter) -> int:
	var key := target.get_instance_id()
	return logic.missiles.filter(func(m: Dictionary) -> bool: return int(m["target"]) == key and not m["decoyed"]).size()


func step(dt: float, aircraft: Array) -> void:
	watch.now += dt
	if battle == null:
		return
	var gunners := []
	for s in battle.soldiers:
		if s.manpads != "" and s.team == side and not s.lies_in_wait and not s.holds_fire:
			gunners.append(s)
	var states := []
	var by_key := {}
	for h: Helicopter in aircraft:
		var key := h.get_instance_id()
		var p := h.global_position
		var height := p.y - CombatMath.ground_y(p.x, p.z)
		var heat := (h.def.ir_signature if h.def else 1.0) * (1.0 if h.fm.engine_on else 0.3)
		states.append({"key": key, "pos": p, "vel": h.fm.vel, "height": height, "heat": heat})
		by_key[key] = {"pos": p, "vel": h.fm.vel, "flares": h.flares.active_salvos() if h.flares else [], "chaff": h.radar.chaff_near(), "ir_jam": h.radar.ir_jamming() and h.fm.engine_on,
			"plane": h.def != null and h.def.plane, "heli": h}
	if not gunners.is_empty() and not states.is_empty():
		var see := func(eye: Vector3, at: Vector3) -> bool: return CombatMath.has_los(eye, at, battle.obstacles)
		var noticed := func(b: SoldierBrain, key: int) -> bool: return watch.sees(b, by_key[key]["heli"], battle.obstacles)
		for l: Dictionary in logic.update_gunners(dt, gunners, states, see, 1.0, noticed):
			launches += 1
			var b: SoldierBrain = l["shooter"]
			b.firing = true
			battle.rocket.emit(l["from"], b.team)
			if by_key.has(l["target"]):
				var h: Helicopter = by_key[l["target"]]["heli"]
				h.missile_launched(l["from"])      # co-op: goes on to the player flying it
	for k in by_key:
		var h: Helicopter = by_key[k]["heli"]
		h.hear_missile(get_instance_id(), logic.incoming(k, h.global_position), logic.incoming_at(k, h.global_position))
	if logic.missiles.is_empty() and _puffs.is_empty():
		return
	var ground := func(p: Vector3) -> float: return CombatMath.ground_y(p.x, p.z)
	for e: Dictionary in logic.update_missiles(dt, by_key, ground):
		var at: Vector3 = e["pos"]
		if e["type"] == "hit" and by_key.has(e["key"]):
			var h: Helicopter = by_key[e["key"]]["heli"]
			# the warhead goes off against the hot end of the airframe (engines and exhaust)
			var hot := h.global_transform * (h.def.engine_sound_at if h.def else Vector3.ZERO)
			var dir := (hot - at).normalized()
			var r := h.take_round(at - dir * 2.0, dir, float(e["damage"]), 12.0, "manpads", 0.0)
			if not r["hit"]:
				dir = (h.aim_point() - at).normalized()
				h.take_round(at - dir * 2.0, dir, float(e["damage"]), 12.0, "manpads", 0.0)
			hits += 1
		battle.blast.emit(at)
		battle._spawn_blast(at, 0.6)
	_draw(dt)


## Co-op client: the host's missiles in the air right now (`pts`: position, velocity of each).
func mirror(ids: PackedInt32Array, pts: PackedVector3Array) -> void:
	var seen := {}
	for i in mini(ids.size(), pts.size() / 2):
		seen[ids[i]] = true
		var known := false
		for m in logic.missiles:
			if int(m["id"]) == ids[i]:
				# ease onto the host's track: packets don't arrive evenly
				m["pos"] = (m["pos"] as Vector3).lerp(pts[i * 2], 0.4)
				m["vel"] = pts[i * 2 + 1]
				m["heard"] = 0.0
				known = true
		if not known and logic.missiles.size() < 32:
			logic.missiles.append({"id": ids[i], "pos": pts[i * 2], "vel": pts[i * 2 + 1], "age": 0.0, "heard": 0.0})
	logic.missiles.assign(logic.missiles.filter(func(m: Dictionary) -> bool: return seen.has(int(m["id"]))))


## Co-op client: fly them on between the host's messages, only to be seen.
func mirror_step(dt: float) -> void:
	if logic.missiles.is_empty() and _puffs.is_empty():
		return
	for m in logic.missiles:
		m["age"] = float(m["age"]) + dt
		m["heard"] = float(m["heard"]) + dt
		m["pos"] = (m["pos"] as Vector3) + (m["vel"] as Vector3) * dt
	# nothing more from the host about it: gone (a late packet can't leave one flying for ever)
	logic.missiles.assign(logic.missiles.filter(func(m: Dictionary) -> bool: return float(m["heard"]) < 1.0))
	_draw(dt)


var _trail_owed := 0.0

func _draw(dt: float) -> void:
	if not is_inside_tree():
		return
	# missiles: one body + flame each, made as they appear and freed when they end
	var live := {}
	for m: Dictionary in logic.missiles:
		if not m.has("node"):
			m["node"] = _make_missile()
		var n: Node3D = m["node"]
		var v: Vector3 = m["vel"]
		if v.length() > 0.1:
			var up := Vector3.UP if absf(v.normalized().y) < 0.99 else Vector3.RIGHT
			n.global_transform = Transform3D(Basis.looking_at(v.normalized(), up) * Basis(Vector3.RIGHT, -PI * 0.5), m["pos"])
		live[n] = true
		if float(m["age"]) > 0.3:
			_puff_t += dt
	for i in range(_bodies.size() - 1, -1, -1):
		if not live.has(_bodies[i]):
			_bodies[i].queue_free()
			_bodies.remove_at(i)
	# smoke: a puff behind each missile every PUFF_EVERY, fading out over PUFF_LIFE
	while _puff_t >= PUFF_EVERY:
		_puff_t -= PUFF_EVERY
		for m: Dictionary in logic.missiles:
			if float(m["age"]) > 0.3 and _puffs.size() < MAX_PUFFS:
				var from: Vector3 = m.get("last_puff", m["pos"])
				_puffs.append({"pos": m["pos"], "from": from, "age": 0.0})
				m["last_puff"] = m["pos"]
	# up to MAX_PUFFS of them, changing slowly: laid out again TRAIL_RATE times a second
	_trail_owed += dt
	if _trail_owed < 1.0 / TRAIL_RATE:
		return
	dt = _trail_owed
	_trail_owed = 0.0
	var i := 0
	while i < _puffs.size():
		_puffs[i]["age"] = float(_puffs[i]["age"]) + dt
		if float(_puffs[i]["age"]) > PUFF_LIFE:
			_puffs[i] = _puffs[_puffs.size() - 1]
			_puffs.pop_back()
			continue
		i += 1
	var mm := _trail.multimesh
	mm.visible_instance_count = _puffs.size()
	for k in _puffs.size():
		var a := float(_puffs[k]["age"]) / PUFF_LIFE
		var w := lerpf(1.2, 5.0, sqrt(a))
		var p1: Vector3 = _puffs[k]["pos"]
		var p0: Vector3 = _puffs[k]["from"]
		var seg := p1 - p0
		var len := maxf(seg.length(), 0.5)
		var y := seg / len if seg.length() > 0.01 else Vector3.UP
		var x := y.cross(Vector3.UP if absf(y.y) < 0.95 else Vector3.RIGHT).normalized()
		var z := x.cross(y)
		mm.set_instance_transform(k, Transform3D(Basis(x * w, y * (len + w * 0.5), z * w), (p0 + p1) * 0.5))
		mm.set_instance_color(k, Color(0.95, 0.95, 0.93, 0.9 * (1.0 - a)))


func _make_missile() -> MeshInstance3D:
	var n := MeshInstance3D.new()
	n.mesh = _body_mesh
	n.material_override = _body_mat
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var flame := MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.15
	fm.height = 0.4
	fm.radial_segments = 6
	fm.rings = 3
	fm.material = _flame_mat
	flame.mesh = fm
	flame.position = Vector3(0, -0.8, 0)
	n.add_child(flame)
	add_child(n)
	_bodies.append(n)
	return n
