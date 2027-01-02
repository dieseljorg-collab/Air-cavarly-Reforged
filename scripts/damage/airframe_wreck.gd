class_name AirframeWreck
extends Node
## What a hard crash does to the airframe: the skin is stove in where it struck the ground (or a wall),
## the metal round it buckles, the gear folds outwards, windows near it break out of their frames and the
## others craze, doors tear off their hinges, bits of skin are flung about, and rotor blades that
## strike something snap and fly off.
##
## The meshes are really bent, vertex by vertex, on a worker thread (AircraftJoin has read most of them
## back already), so it works on any model with nothing prepared in Blender. The crew's places give way
## less than the rest, as they are built to. Everything is put back by restore() / mend_blades().
##
## A "blow" is [at, normal, speed, slide, seed]: where on the airframe (model frame), which way the
## surface pushed back, how fast (m/s), the way it was sliding, and the seed for everything random in
## it, so a replay and the other players see the same wreck.

signal struck(blow: Array)

const MAX_BLOWS := 10
## Bent only while the camera is this near (m); further off it waits until somebody comes to look.
const NEAR := 350.0
const TORN := 0.62                    # window glass this badly bent falls out

var model: Node3D
var damage: HeliDamageModel
var marks: DamageMarks
var blows: Array = []
var velocity: Callable
var ground: Callable
## Where the loose pieces live once they have left.
var world_parent: Node
var main_broken := false
var tail_broken := false
var debris: Array = []                # TailDebris

var _crew := PackedVector3Array()
var _waiting: Array = []              # blows not bent into the meshes yet
var _task := -1
var _jobs: Array = []                 # what the worker has: [{mi, mesh, xf, glass, surfaces, out}, ...]
var _working: Array = []              # the blows it is at
var _bent := {}                       # MeshInstance3D -> the bent mesh it shows
var _gone: Array[Node3D] = []         # doors that came off
var _cut := {"main": [], "tail": []}  # MeshInstance3D whose blades were cut short


func setup(m: Node3D, d: HeliDamageModel, mk: DamageMarks) -> void:
	name = "AirframeWreck"
	model = m
	damage = d
	marks = mk
	for z in d.zones:
		if z.system in ["pilot", "copilot", "crew"] or z.id in ["pilot", "copilot"]:
			_crew.append(z.center)
	set_process(false)


func _exit_tree() -> void:
	_finish()


## How far (m) the skin is pushed in by a blow at `speed` m/s.
static func depth_of(speed: float) -> float:
	return HeliFlightModel.crumple_depth(speed)


static func reach_of(speed: float) -> float:
	return clampf(0.9 + speed * 0.1, 1.2, 3.2)


## One more blow. `fresh`: it has just happened (pieces fly); a replay that jumps ahead has none.
func strike(blow: Array, fresh := true) -> void:
	if blows.size() >= MAX_BLOWS:
		return
	blows.append(blow)
	_waiting.append(blow)
	set_process(true)
	if _near():
		_scar(blow)
		if fresh:
			_fling(blow)
	struck.emit(blow)


## Whole again (the blades apart: mend_blades()).
func restore() -> void:
	_finish()
	blows.clear()
	_waiting.clear()
	_working.clear()
	_jobs.clear()
	var join := AircraftJoin.of(model)
	if join and not (_bent.is_empty() and _gone.is_empty()):
		join.drop_joined()
	for mi: Variant in _bent:
		if is_instance_valid(mi):
			whole_again(mi)
		_forget(_bent[mi])
	var changed := not (_bent.is_empty() and _gone.is_empty())
	_bent.clear()
	for n in _gone:
		if is_instance_valid(n):
			n.visible = true
	_gone.clear()
	for p: Variant in debris:
		if is_instance_valid(p):
			(p as Node).queue_free()
	debris.clear()
	if join and changed:
		join.renew()


## Every mesh that is cut or bent keeps its whole self here, whoever changes it first.
static func keep_whole(mi: MeshInstance3D) -> void:
	if not mi.has_meta("whole_mesh"):
		var over := []
		for i in mi.get_surface_override_material_count():
			over.append(mi.get_surface_override_material(i))
		mi.set_meta("whole_mesh", [mi.mesh, over])


static func whole_again(mi: MeshInstance3D) -> void:
	if not mi.has_meta("whole_mesh"):
		return
	var was: Array = mi.get_meta("whole_mesh")
	mi.mesh = was[0]
	for i in (was[1] as Array).size():
		mi.set_surface_override_material(i, was[1][i])
	mi.remove_meta("whole_mesh")


func _forget(mesh: Mesh) -> void:
	AircraftJoin.forget(mesh)
	DamageMarks.forget(mesh)


func _near() -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam == null or cam.global_position.distance_squared_to(model.global_position) < NEAR * NEAR


# --- bending the metal ----------------------------------------------------------------------------
func _process(_dt: float) -> void:
	if _task != -1:
		if WorkerThreadPool.is_task_completed(_task):
			_finish()
			_show_bent()
		return
	if _waiting.is_empty():
		set_process(false)
		return
	if _near():
		_begin()


## Whether everything that has struck it so far shows.
func settled() -> bool:
	return _waiting.is_empty() and _task == -1


func _finish() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _begin() -> void:
	_working = _waiting.duplicate()
	_waiting.clear()
	_jobs = []
	var details := model.get_node_or_null("AircraftDetails") as AircraftDetails
	if details:
		details.finish()             # screws and signs bend with the skin, also just after the aircraft appeared
	var to_model := model.global_transform.affine_inverse()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if not (mi.mesh is ArrayMesh) or mi.skin != null or not mi.is_visible_in_tree() or mi.has_meta("damage_mark") \
				or mi.has_meta("joined") or DamageMarks.skipped(mi.name) or (mi.mesh as ArrayMesh).get_blend_shape_count() > 0 \
				or _is_blade(mi) or mi.layers & 1 == 0 and not _joined_part(mi):
			continue
		var xf := to_model * mi.global_transform
		var box := xf * mi.get_aabb()
		var hit := false
		for b: Array in _working:
			if box.grow(reach_of(b[2])).has_point(b[0]):
				hit = true
		if not hit:
			continue
		var surfaces := []
		var glass := []
		for s in mi.mesh.get_surface_count():
			surfaces.append(AircraftJoin.arrays_of(mi.mesh, s))
			glass.append(DamageMarks.is_glass_material(mi.get_active_material(s)))
		_jobs.append({"mi": mi, "mesh": mi.mesh, "xf": xf, "glass": glass, "surfaces": surfaces, "out": []})
	var jobs := _jobs
	var hits := _working
	var crew := _crew
	_task = WorkerThreadPool.add_task(func() -> void: _bend_all(jobs, hits, crew))


## The full cockpit draws its own; everything else on no layer is drawn joined.
func _joined_part(mi: MeshInstance3D) -> bool:
	return mi.layers == 0 and AircraftJoin.of(model) != null


func _is_blade(mi: MeshInstance3D) -> bool:
	var n: Node = mi
	while n != null and n != model:
		if n.has_meta("rotor_blades"):
			return true
		n = n.get_parent()
	return false


static func _bend_all(jobs: Array, hits: Array, crew: PackedVector3Array) -> void:
	for j: Dictionary in jobs:
		var any := false
		var out := []
		for s in (j["surfaces"] as Array).size():
			var a := _bend(j["surfaces"][s], j["xf"], hits, crew, j["glass"][s])
			any = any or not a.is_empty()
			out.append(a if not a.is_empty() else j["surfaces"][s])
		j["out"] = out if any else []


## A surface with the blows bent into it, or [] if none of it moved.
static func _bend(arr: Array, xf: Transform3D, hits: Array, crew: PackedVector3Array, glass: bool) -> Array:
	var src: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var v := src.duplicate()
	var inv := xf.affine_inverse()
	var hurt := PackedFloat32Array()
	hurt.resize(v.size())
	var any := false
	for b: Array in hits:
		var at: Vector3 = b[0]
		var far: float = reach_of(b[2]) + 1.3
		var far2 := far * far
		for i in v.size():
			var m := xf * v[i]
			if m.distance_squared_to(at) > far2:
				continue
			var p := push(m, b, crew)
			if p.w <= 0.0:
				continue
			v[i] = inv * Vector3(p.x, p.y, p.z)
			hurt[i] = maxf(hurt[i], p.w)
			any = true
	if not any:
		return []
	var out := arr.duplicate()
	out[Mesh.ARRAY_VERTEX] = v
	var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
	if glass:
		# what is left in the frames is a jagged edge
		var left := PackedInt32Array()
		for t in range(0, idx.size() - 2, 3):
			var bad := (hurt[idx[t]] + hurt[idx[t + 1]] + hurt[idx[t + 2]]) / 3.0
			if bad + 0.3 * (_hash(src[idx[t]] * 7.3) - 0.5) < TORN:
				left.append_array([idx[t], idx[t + 1], idx[t + 2]])
		if left.is_empty():
			left.append_array([idx[0], idx[0], idx[0]])      # a surface can't be empty
		idx = left
		out[Mesh.ARRAY_INDEX] = idx
	if arr[Mesh.ARRAY_NORMAL] != null:
		# creased metal: the moved corners take the normals of the bent faces round them
		var nrm: PackedVector3Array = (arr[Mesh.ARRAY_NORMAL] as PackedVector3Array).duplicate()
		var sum := PackedVector3Array()
		sum.resize(v.size())
		for t in range(0, idx.size() - 2, 3):
			var a := idx[t]
			var c := idx[t + 1]
			var d := idx[t + 2]
			if hurt[a] + hurt[c] + hurt[d] <= 0.0:
				continue
			var n := (v[d] - v[a]).cross(v[c] - v[a])
			sum[a] += n
			sum[c] += n
			sum[d] += n
		for i in v.size():
			if hurt[i] > 0.0 and sum[i].length_squared() > 1e-16:
				var n := sum[i].normalized()
				nrm[i] = nrm[i].lerp(n if n.dot(nrm[i]) > -0.3 else -n, minf(hurt[i] * 3.0, 0.9)).normalized()
		out[Mesh.ARRAY_NORMAL] = nrm
	return out


static func _hash(p: Vector3) -> float:
	return fposmod(sin(p.dot(Vector3(12.9898, 78.233, 37.719))) * 43758.5453, 1.0)


## Where a blow moves the point `m` (model frame) to; w: how badly it is hurt there, 0..1.
static func push(m: Vector3, b: Array, crew: PackedVector3Array) -> Vector4:
	var n: Vector3 = b[1]
	var depth := depth_of(b[2])
	var reach := reach_of(b[2])
	var rel := m - (b[0] as Vector3)
	var h := rel.dot(n)
	var lat := rel - n * h
	var out := lat.length()
	if out > reach or h > depth + 1.2 or h < -1.6:
		return Vector4(m.x, m.y, m.z, 0.0)
	var fall := 1.0 - smoothstep(reach * 0.45, reach, out)
	# folds run across the sheet: big ones and small ones
	var s := float(int(b[4]) % 97)
	var fold := sin(rel.x * 5.1 + s) * sin(rel.z * 4.3 + s * 1.7 + rel.y * 3.1) * 0.6 + sin(rel.dot(Vector3(11.0, 9.0, 13.0)) + s) * 0.4
	var level := depth * fall * (1.0 + 0.3 * fold)
	var to := h
	var spread := 0.0
	var hurt := 0.0
	if h < level:
		if h < 0.0:
			# what stood out below (gear, skids) folds flat and outwards
			to = lerpf(h, level + h * 0.12, fall)
			spread = -h * 0.55 * fall
		else:
			to = level - (level - h) * 0.12
		hurt = fall * clampf(0.35 + (level - h) / 0.35, 0.0, 1.0)
	else:
		# the metal above it bulges and buckles
		var near := fall * clampf(1.0 - (h - level) / 1.2, 0.0, 1.0)
		to = h + depth * 0.28 * fold * near
		spread = depth * 0.25 * near * (1.0 + fold)
		hurt = near * clampf(depth * 2.2, 0.0, 0.7)
	var p := m + n * (to - h)
	if out > 0.05:
		p += lat / out * spread
	# the cabin round the crew is the strongest part
	for c in crew:
		var k := smoothstep(0.8, 1.7, m.distance_to(c))
		p = m.lerp(p, 0.25 + 0.75 * k)
	return Vector4(p.x, p.y, p.z, hurt)


func _show_bent() -> void:
	if marks:
		marks.lay()
	var changed := false
	for j: Dictionary in _jobs:
		var mi: MeshInstance3D = j["mi"] if is_instance_valid(j["mi"]) else null
		if mi == null or (j["out"] as Array).is_empty():
			continue
		if mi.mesh != j["mesh"]:
			# the tail came off it meanwhile: bend what is left
			if mi.has_meta("whole_mesh"):
				var again := []
				for s in mi.mesh.get_surface_count():
					again.append(mi.mesh.surface_get_arrays(s))
				var part := {"xf": j["xf"], "surfaces": again, "glass": [], "out": []}
				for s in again.size():
					part["glass"].append(DamageMarks.is_glass_material(mi.get_active_material(s)))
				_bend_all([part], _working, _crew)
				if not (part["out"] as Array).is_empty():
					_swap(mi, part["out"])
					changed = true
			continue
		_swap(mi, j["out"])
		changed = true
	if marks:
		marks.bend(_working, _crew)
	_jobs = []
	_working = []
	if changed:
		var join := AircraftJoin.of(model)
		if join:
			join.renew()


func _swap(mi: MeshInstance3D, surfaces: Array) -> void:
	keep_whole(mi)
	var old := mi.mesh
	var m := ArrayMesh.new()
	var over := []
	for s in surfaces.size():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, surfaces[s])
		m.surface_set_material(s, old.surface_get_material(s))
		over.append(mi.get_surface_override_material(s))
	mi.mesh = m
	for s in over.size():
		mi.set_surface_override_material(s, over[s])
	AircraftJoin.know(m, surfaces)
	if _bent.has(mi):
		_forget(_bent[mi])
	_bent[mi] = m


# --- marks and pieces -------------------------------------------------------------------------------
## Scraped skin where it struck, and windows broken by the shock.
func _scar(b: Array) -> void:
	if marks == null:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = b[4]
	var at: Vector3 = b[0]
	var n: Vector3 = b[1]
	var speed: float = b[2]
	var side := (Vector3.RIGHT if absf(n.x) < 0.8 else Vector3.UP).cross(n).normalized()
	for i in 2 + int(speed / 6.0):
		var off := (side * rng.randf_range(-1, 1) + n.cross(side) * rng.randf_range(-1, 1)) * reach_of(speed) * 0.5
		var hit := marks.surface_hit(at + off - n * 1.2, n, 2.6)
		if not hit.is_empty() and not hit["glass"]:
			marks.add_scrape(hit, b[3], rng.randf_range(0.9, 1.6))
	if speed < 6.5:
		return
	for i in int(clampf(speed * 0.5, 3.0, 9.0)):
		if _crew.is_empty():
			break
		var from := _crew[rng.randi() % _crew.size()] + Vector3(0, 0.35, 0)
		var dir := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.25, 0.5), rng.randf_range(-1.2, 0.3)).normalized()
		# from outside in: the skin's outer face
		var hit := marks.surface_hit(from + dir * 3.0, -dir, 3.0)
		if not hit.is_empty() and hit["glass"]:
			marks.add_shatter(hit, rng.randf_range(0.7, 1.1))


## Doors off their hinges and bits of skin.
func _fling(b: Array) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(b[4]) + 1
	var at: Vector3 = b[0]
	var n: Vector3 = b[1]
	var speed: float = b[2]
	var parent := _parent()
	if parent == null:
		return
	var to_model := model.global_transform.affine_inverse()
	var lost := false
	if speed > 8.0:
		for mi: MeshInstance3D in model.find_children("*Door*", "MeshInstance3D", true, false):
			var nm := String(mi.name)
			if nm.contains("DoorGun") or nm.contains("DoorFrame") or nm.contains("Glass") or mi.has_meta("joined") \
					or mi.has_meta("damage_mark") or not mi.is_visible_in_tree() or mi.mesh == null:
				continue
			var xf := to_model * mi.global_transform
			var centre := (xf * mi.get_aabb()).get_center()
			var chance := clampf((speed - 7.0) / 13.0, 0.1, 0.85) * (1.0 if centre.distance_to(at) < 4.0 else 0.5)
			if rng.randf() > chance or debris.size() > 16:
				continue
			var pieces := []
			for part: MeshInstance3D in [mi] + mi.find_children("*", "MeshInstance3D", true, false):
				if part.mesh == null or not part.visible or part.has_meta("joined") or part.has_meta("damage_mark"):
					continue
				pieces.append([part.mesh, TailBreak._materials(part), to_model * part.global_transform])
				if marks:
					var on := marks.cut_off(part, to_model * part.global_transform, -INF)
					if not on.is_empty():
						pieces.append([on[0], on[1], to_model * part.global_transform])
			var away := Vector3(signf(centre.x) * rng.randf_range(2.0, 5.0), rng.randf_range(1.5, 4.5), rng.randf_range(-1.5, 1.5))
			_throw(pieces, away, Vector3(rng.randf_range(-4, 4), rng.randf_range(-4, 4), rng.randf_range(-6, 6)), 0.6, parent)
			mi.visible = false
			_gone.append(mi)
			lost = true
	if marks and marks.in_view_range():
		var side := (Vector3.RIGHT if absf(n.x) < 0.8 else Vector3.UP).cross(n).normalized()
		for i in int(clampf(speed * 0.45, 2.0, 8.0)):
			var off := (side * rng.randf_range(-1, 1) + n.cross(side) * rng.randf_range(-1, 1)) * reach_of(speed) * 0.6
			var hit := marks.surface_hit(at + off - n * 1.2, n, 2.6)
			if hit.is_empty() or hit["glass"]:
				continue
			var away := (off.normalized() * rng.randf_range(2.0, 6.0) + n * rng.randf_range(2.0, 6.0)) * clampf(speed / 14.0, 0.5, 1.4)
			_throw([_scrap(hit, rng)], away, Vector3(rng.randf_range(-9, 9), rng.randf_range(-9, 9), rng.randf_range(-9, 9)), 0.75, parent)
	if lost:
		var join := AircraftJoin.of(model)
		if join:
			join.renew()


func _parent() -> Node:
	if world_parent and is_instance_valid(world_parent):
		return world_parent
	return get_tree().current_scene if is_inside_tree() else null


## `away`: how fast it leaves (model frame, m/s); `keeps`: its share of the aircraft's own speed.
func _throw(pieces: Array, away: Vector3, spin: Vector3, keeps: float, parent: Node) -> TailDebris:
	var d := TailDebris.new()
	d.name = "Debris"
	d.smoking = false
	parent.add_child(d)
	d.build(pieces, model.global_transform, 0.0, Vector3.ZERO, ground)
	# some of its corners, to lay it on the ground by
	var back := d.global_transform.affine_inverse() * model.global_transform
	for p: Array in pieces:
		var mesh: Mesh = p[0]
		var pts: PackedVector3Array = mesh.get_meta("points") if mesh.has_meta("points") else PackedVector3Array()
		if pts.is_empty():
			for s in mesh.get_surface_count():
				if AircraftJoin.has_arrays(mesh, s):
					pts.append_array(AircraftJoin.arrays_of(mesh, s)[Mesh.ARRAY_VERTEX])
		for i in range(0, pts.size(), maxi(pts.size() / 60, 1)):
			d.corners.append(back * (p[2] as Transform3D) * pts[i])
	var v: Vector3 = velocity.call() if velocity.is_valid() else Vector3.ZERO
	d.vel = v * keeps + model.global_basis * away
	d.spin = model.global_basis * spin
	debris.append(d)
	return d


## A torn, bent bit of the skin at `hit`, in its own paint: a piece for TailDebris.
func _scrap(hit: Dictionary, rng: RandomNumberGenerator) -> Array:
	var mi: MeshInstance3D = hit["mesh"]
	var t := DamageMarks._corners(mi.mesh, hit["face"])
	var n: Vector3 = hit["normal"]
	var u := (Vector3.UP if absf(n.y) < 0.9 else Vector3.RIGHT).cross(n).normalized()
	var w := n.cross(u)
	var to_mesh := model.global_transform.affine_inverse() * mi.global_transform
	var inv := to_mesh.affine_inverse()
	var size := rng.randf_range(0.14, 0.42)
	var bend := rng.randf_range(-1.8, 1.8)
	var pts := PackedVector3Array([hit["point"]])
	var k := 7
	for i in k:
		var a := TAU * i / k
		var r := size * rng.randf_range(0.45, 1.0)
		var x := cos(a) * r * 1.4
		pts.append((hit["point"] as Vector3) + u * x + w * sin(a) * r + n * (x * x * bend + rng.randf_range(-0.03, 0.03)))
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var uv := PackedVector2Array()
	for i in k:
		var tri := [pts[0], pts[1 + i], pts[1 + (i + 1) % k]]
		var fn := (tri[2] - tri[0] as Vector3).cross(tri[1] - tri[0]).normalized()
		for back in 2:
			for c: int in ([0, 1, 2] if back == 0 else [0, 2, 1]):
				pos.append(tri[c])
				nor.append(fn if back == 0 else -fn)
				uv.append(DamageMarks._uv_in(t, DamageMarks._shares(t, inv * (tri[c] as Vector3))))
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = pos
	arr[Mesh.ARRAY_NORMAL] = nor
	arr[Mesh.ARRAY_TEX_UV] = uv
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.set_meta("points", pts)
	return [m, [mi.get_active_material(DamageMarks._surface_of(mi.mesh, hit["face"]))], Transform3D.IDENTITY]


# --- rotor blades -----------------------------------------------------------------------------------
## The blades of the main or the tail rotor snap: stubs stay on the hub, the rest flies off the way it was
## turning. `nodes`: the blade nodes; `hubs`: where the rotor(s) turn (model frame), `axis` the shaft,
## `radius` of the disc, `spin`: how fast it turned (0..1 of normal, + anticlockwise about the axis).
func snap_blades(which: String, nodes: Array, hubs: Array, axis: Vector3, radius: float, spin: float, fresh := true) -> void:
	if (main_broken if which == "main" else tail_broken):
		return
	if marks:
		marks.lay()
	if which == "main":
		main_broken = true
	else:
		tail_broken = true
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var to_model := model.global_transform.affine_inverse()
	var x := (Vector3.RIGHT if absf(axis.x) < 0.8 else Vector3.UP)
	x = (x - axis * x.dot(axis)).normalized()
	var y := axis.cross(x)
	for hub: Vector3 in hubs:
		var parts: Array[MeshInstance3D] = []
		for nd: Node3D in nodes:
			for mi: MeshInstance3D in ([nd] if nd is MeshInstance3D else []) + nd.find_children("*", "MeshInstance3D", true, false):
				if mi.mesh is ArrayMesh and not mi.has_meta("joined") and not mi.has_meta("damage_mark") and not parts.has(mi):
					var c := ((to_model * mi.global_transform) * mi.get_aabb()).get_center()
					var mine := true
					for other: Vector3 in hubs:
						if other != hub and c.distance_to(other) < c.distance_to(hub):
							mine = false
					if mine:
						parts.append(mi)
		# which way each blade points: the runs of angles that have something far out on the disc
		const BINS := 72
		var full := PackedByteArray()
		full.resize(BINS)
		var tris := []                     # per part: per surface: [centre angle bin, radius] of each triangle
		for mi in parts:
			var xf := to_model * mi.global_transform
			var per := []
			for s in mi.mesh.get_surface_count():
				var a := AircraftJoin.arrays_of(mi.mesh, s)
				var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
				var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
				var where := PackedVector2Array()
				for t in range(0, ix.size() - 2, 3):
					var c := xf * ((v[ix[t]] + v[ix[t + 1]] + v[ix[t + 2]]) / 3.0) - hub
					var p := Vector2(c.dot(x), c.dot(y))
					var bin := int(fposmod(p.angle(), TAU) / TAU * BINS) % BINS
					var r := p.length() / radius
					where.append(Vector2(bin, r))
					if r > 0.55:
						full[bin] = 1
				per.append([ix, where])
			tris.append(per)
		var blade_of := PackedInt32Array()
		blade_of.resize(BINS)
		var start := full.find(0)
		var count := 0
		if start < 0:
			start = 0
		for i in BINS:
			var bin := (start + i) % BINS
			if full[bin] and not full[(bin + BINS - 1) % BINS]:
				count += 1
			blade_of[bin] = count - 1 if full[bin] else -1
		if count == 0:
			continue
		# (each blade is a little wider than its bins near the root)
		for grow in 2:
			var was := blade_of.duplicate()
			for bin in BINS:
				if was[bin] < 0:
					blade_of[bin] = maxi(was[(bin + 1) % BINS], was[(bin + BINS - 1) % BINS])
		# where each one breaks: a slanting line across it, [along the blade, across it, how far out, slant]
		var cut := []
		for i in count:
			var way := Vector2.ZERO
			for bin in BINS:
				if blade_of[bin] == i and full[bin]:
					way += Vector2.from_angle((bin + 0.5) / BINS * TAU)
			way = way.normalized()
			cut.append([x * way.x + y * way.y, y * way.x - x * way.y, rng.randf_range(0.24, 0.62) * radius, rng.randf_range(-0.9, 0.9)])
		var flying := []
		for i in count:
			flying.append([])
		for k in parts.size():
			_cut_blades(which, parts[k], tris[k], blade_of, cut, flying, to_model, hub)
		var parent := _parent()
		if not fresh or parent == null or not _near():
			continue
		for i in count:
			if (flying[i] as Array).is_empty():
				continue
			var d := _throw(flying[i], Vector3.ZERO, Vector3.ZERO, 0.6, parent)
			var arm := to_model * d.global_position - hub
			var way := axis.cross(arm).normalized() * signf(spin if spin != 0.0 else 1.0)
			d.vel += model.global_basis * (way * clampf(absf(spin) * radius * 6.5, 3.0, 38.0) * rng.randf_range(0.7, 1.1)
				+ arm.normalized() * rng.randf_range(2.0, 9.0) + Vector3.UP * rng.randf_range(2.0, 7.0))
			d.spin = model.global_basis * (axis * spin * rng.randf_range(5.0, 11.0) + Vector3(rng.randf_range(-2, 2), 0, rng.randf_range(-2, 2)))
	var join := AircraftJoin.of(model)
	if join:
		join.renew()


func _cut_blades(which: String, mi: MeshInstance3D, per: Array, blade_of: PackedInt32Array, cut: Array, flying: Array, to_model: Transform3D, hub: Vector3) -> void:
	var stub := ArrayMesh.new()
	var stub_arrays := []
	var mats := TailBreak._materials(mi)
	var keep_mats := []
	var xf := to_model * mi.global_transform
	for s in per.size():
		var a := AircraftJoin.arrays_of(mi.mesh, s)
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = per[s][0]
		var where: PackedVector2Array = per[s][1]
		var stay := Sheet.new(a)
		var off := []
		for i in cut.size():
			off.append(Sheet.new(a))
		for t in where.size():
			var b := blade_of[int(where[t].x)]
			var tri := [ix[t * 3], ix[t * 3 + 1], ix[t * 3 + 2]]
			if b < 0:
				stay.face(tri)
				continue
			var c: Array = cut[b]
			var d := []
			for k in 3:
				var p := xf * v[tri[k]] - hub
				d.append(p.dot(c[0]) - float(c[2]) - p.dot(c[1]) * float(c[3]))
			stay.clip(tri, d, -1.0)
			(off[b] as Sheet).clip(tri, d, 1.0)
		if not stay.idx.is_empty():
			var arr := stay.arrays()
			stub.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
			stub_arrays.append(arr)
			keep_mats.append(mats[s])
		for i in off.size():
			var o: Sheet = off[i]
			if o.idx.is_empty():
				continue
			var m := ArrayMesh.new()
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, o.arrays())
			m.set_meta("points", o.pos)
			(flying[i] as Array).append([m, [mats[s]], xf])
	keep_whole(mi)
	(_cut[which] as Array).append(mi)
	mi.mesh = stub
	for i in keep_mats.size():
		mi.set_surface_override_material(i, keep_mats[i])
	AircraftJoin.know(stub, stub_arrays)


## Some of the triangles of a surface, whole or cut along a line, with only the vertices they use.
class Sheet extends RefCounted:
	var from: Array
	var at := {}
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var uv := PackedVector2Array()
	var idx := PackedInt32Array()

	func _init(arrays: Array) -> void:
		from = arrays

	func _n(i: int) -> Vector3:
		return from[Mesh.ARRAY_NORMAL][i] if from[Mesh.ARRAY_NORMAL] != null else Vector3.UP

	func _uv(i: int) -> Vector2:
		return from[Mesh.ARRAY_TEX_UV][i] if from[Mesh.ARRAY_TEX_UV] != null else Vector2.ZERO

	func corner(i: int) -> int:
		if not at.has(i):
			at[i] = pos.size()
			pos.append(from[Mesh.ARRAY_VERTEX][i])
			nor.append(_n(i))
			uv.append(_uv(i))
		return at[i]

	## The point `t` of the way from corner i to corner j.
	func between(i: int, j: int, t: float) -> int:
		pos.append((from[Mesh.ARRAY_VERTEX][i] as Vector3).lerp(from[Mesh.ARRAY_VERTEX][j], t))
		nor.append(_n(i).lerp(_n(j), t).normalized())
		uv.append(_uv(i).lerp(_uv(j), t))
		return pos.size() - 1

	func face(tri: Array) -> void:
		for i: int in tri:
			idx.append(corner(i))

	## The part of a triangle on one side (`side` +1 / -1) of a line; `d`: how far past it each corner is.
	func clip(tri: Array, d: Array, side: float) -> void:
		var poly := PackedInt32Array()
		for k in 3:
			var n := (k + 1) % 3
			var dk := float(d[k]) * side
			var dn := float(d[n]) * side
			if dk >= 0.0:
				poly.append(corner(tri[k]))
			if (dk > 0.0 and dn < 0.0) or (dk < 0.0 and dn > 0.0):
				poly.append(between(tri[k], tri[n], dk / (dk - dn)))
		for k in range(1, poly.size() - 1):
			idx.append_array([poly[0], poly[k], poly[k + 1]])

	func arrays() -> Array:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nor
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_INDEX] = idx
		return arr


## New blades fitted.
func mend_blades(which: String) -> void:
	if which == "main":
		main_broken = false
	else:
		tail_broken = false
	if (_cut[which] as Array).is_empty():
		return
	var join := AircraftJoin.of(model)
	if join:
		join.drop_joined()
	for mi: Variant in _cut[which]:
		if is_instance_valid(mi):
			var stub: Mesh = (mi as MeshInstance3D).mesh
			whole_again(mi)
			_forget(stub)
	(_cut[which] as Array).clear()
	if join:
		join.renew()
