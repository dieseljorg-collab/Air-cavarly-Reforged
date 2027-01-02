class_name DamageMarks
extends Node3D
## Battle damage you can see on the skin: bullet holes with the metal bent in round them, gouges from
## rounds that skipped off, torn holes where a round came out again, cracked windows, and the soot and
## stove-in metal of a warhead. A crash adds scraped and buckled skin (AirframeWreck).
##
## Each round is traced against the real meshes (a TriangleMesh per mesh, built the first time
## that mesh is hit), so a hole sits on the skin exactly where the round struck, and on the part
## it struck: a hole in a door swings open with the door. The bigger marks are laid over the surface
## point by point and follow its curves. They are drawn from two sheets made by
## tools/damage/make_marks.py; the paint under a dent comes from the aircraft's own texture.
## All the marks on one part are one mesh, so 160 of them cost a few draw calls.
## On the player's own aircraft the holes become patches when the ground crew has been at them
## (patches(), put_on()), and those stay from flight to flight (AirframeLog).
## Child of the model node.

## Oldest marks go first past this many.
const MAX_MARKS := 160
## Meshes never marked: crew and troops, rotor blur, muzzle flashes, gauges.
const SKIP := ["Gunner", "Pilot", "Troop", "Crew", "Soldier", "Blur", "Flash", "Needle", "Gauge",
	"ADI_", "HSI_", "Seat_"]
## Part of the names in SKIP that are airframe all the same.
const NOT_SKIPPED := ["PilotDoor", "CrewDoor"]
## Aircraft with plexiglass windows: a clean hole and a few long cracks. The others have windscreens
## of laminated glass, which breaks into a dense web that holds together.
const ACRYLIC := ["uh1b", "bo105", "gazelle", "gazelle_dg", "ah6", "mh6", "mi2", "ah1f", "f16", "a10", "su25", "f15", "mig29", "tornado", "su24", "rf4", "su17", "f104", "mig21", "mig23"]
## kind -> the cells it is drawn from (4 x 4 sheet; glass 2 x 2) and the squares its patch is made of
## (each way): more follow a curved surface better.
const CELLS := {
	"hole": [0, 1, 2, 3], "torn": [4, 5], "gash": [6, 7], "graze": [8, 9], "exit": [10], "exit_big": [11],
	"blast": [12, 13], "soot": [14], "scrape": [15],
	"crack": [0, 1], "crack_acrylic": [2], "crazed": [3],
	"plate": [0], "plate_round": [1], "tape": [2], "primer": [3],
}
const SQUARES := {"gash": 3, "blast": 8, "soot": 7, "scrape": 8, "crack": 6, "crack_acrylic": 6, "crazed": 7,
	"plate": 4, "plate_round": 4, "tape": 3, "primer": 3}
## What the ground crew leaves on the skin (patches()): riveted plates, metal tape, dabs of primer.
const PATCHES := ["plate", "plate_round", "tape", "primer"]
## An aircraft carries this many patches (the oldest are painted over), and this many cracked
## windows: with more than that the crew puts in new glass.
const MAX_PATCHES := 60
const MAX_CRACKED := 4

## Marks are only made on aircraft the camera is within this many metres of: a hole on a
## Mi-8 a few hundred metres off is less than a pixel, and tracing each round against the meshes
## is what made close fights with enemy helicopters stutter.
const MARK_RANGE := 150.0
## Laying marks over the skin stops for this frame after so long (microseconds); a burst that strikes
## all at once is spread over the next few frames.
const LAY_TIME := 1200


class Mark extends RefCounted:
	var kind := ""
	var mi: MeshInstance3D
	var at := Vector3.ZERO                 # in the mesh's own space
	var normal := Vector3.UP
	var along := Vector3.RIGHT             # the way its picture runs (mesh space)
	var size := 0.1
	var paint: Texture2D                   # the aircraft's texture under it (null: glass or plain paint)
	var arrays := []                       # its patch, in the mesh's own space

	func glass() -> bool:
		return kind.begins_with("crack") or kind == "crazed"

	func patch() -> bool:
		return kind in PATCHES

	func where() -> Vector3:
		return mi.global_transform * at if is_instance_valid(mi) else Vector3.INF


var model: Node3D
var acrylic := false
var marks: Array[Mark] = []
var _meshes: Array[MeshInstance3D] = []
var _batches := {}             # MeshInstance3D -> the MeshInstance3D with its marks
var _dirty := {}               # MeshInstance3D -> true: its marks changed
var _to_put: Array = []        # patches still to go on (put_on)
var _to_lay: Array[Array] = []         # [mark, u, v, face, tint, mesh] still to be laid over the skin (_patch)
## Shared by every aircraft of a type (they share their meshes), so each mesh is read back from the
## GPU and triangulated once a game, not once per aircraft: on a phone that read-back stalls the frame.
static var _tri := {}          # Mesh -> TriangleMesh
static var _surf_end := {}     # Mesh -> PackedInt32Array, last face index + 1 of each surface
static var _mats := {}         # paint texture (or "glass") -> ShaderMaterial
## Meshes still to triangulate ahead of the first hit on them (warm()).
var _cold: Array[MeshInstance3D] = []
var _rng := RandomNumberGenerator.new()


func setup(m: Node3D, aircraft_id := "") -> void:
	model = m
	name = "DamageMarks"
	acrylic = aircraft_id in ACRYLIC
	_rng.seed = 7
	_meshes.clear()
	_collect(model)
	_cold = _meshes.duplicate()
	set_process(false)


## Whether the camera is near enough for marks to show (no camera, as in tests: yes).
func in_view_range() -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam == null or cam.global_position.distance_squared_to(model.global_position) < MARK_RANGE * MARK_RANGE


## Triangulates one more mesh ahead of time while the aircraft is close to the camera, so the
## first round to strike that mesh doesn't have to (DamageFx calls it every few frames).
func warm() -> void:
	while not _cold.is_empty():
		var mi: MeshInstance3D = _cold.back() if is_instance_valid(_cold.back()) else null
		if mi and mi.mesh != null:
			if not _tri.has(mi.mesh):
				_triangles(mi.mesh)
				return
			for s in mi.mesh.get_surface_count():
				if not AircraftJoin.has_arrays(mi.mesh, s):
					AircraftJoin.arrays_of(mi.mesh, s)
					return
		_cold.pop_back()


func _collect(n: Node) -> void:
	if n is MeshInstance3D and not skipped(n.name) and not n.has_meta("details"):
		_meshes.append(n)
	for c in n.get_children():
		if c != self and not (c is DamageFx):
			_collect(c)


static func skipped(n: String) -> bool:
	for s: String in NOT_SKIPPED:
		if n.contains(s):
			return false
	for s: String in SKIP:
		if n.contains(s):
			return true
	return false


# --- making marks -----------------------------------------------------------------------------
## A round struck at `point` travelling along `dir` (both in the model frame).
## `cal`: calibre in mm; `heat`: a warhead that burst there. Returns the mark, or null if the
## ray found no skin near the point (a hit zone sticks out past the mesh there).
func add_hit(point: Vector3, dir: Vector3, cal: float, heat := false) -> Mark:
	if dir.length_squared() < 1e-6 or not in_view_range():
		return null
	dir = dir.normalized()
	var hit := surface_hit(point - dir * 2.5, dir, 6.0)
	if hit.is_empty():
		return null
	var mark: Mark
	if heat:
		mark = _place(hit, "blast", _rng.randf_range(1.0, 1.25))
		# the burst also peppers the skin round it with fragment holes
		for i in 7:
			var off := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 0.95
			var h2 := surface_hit(point + off - dir * 2.5, dir, 6.0)
			if not h2.is_empty():
				if h2["glass"]:
					_crack(h2, 12.7)
				else:
					_place(h2, "hole", _rng.randf_range(0.09, 0.17))
		return mark
	if hit["glass"]:
		mark = _crack(hit, cal)
	else:
		mark = _punch(hit, dir, cal)
	# a rifle round goes through a cabin and out the other side: the metal there is bent outwards
	if cal < 20.0 and mark and mark.kind != "graze" and _rng.randf() < 0.4:
		var far := surface_hit((hit["point"] as Vector3) + dir * 4.5, -dir, 4.0)
		if not far.is_empty() and not far["glass"]:
			_place(far, "exit_big" if cal >= 12.0 else "exit", _rng.randf_range(0.3, 0.36) if cal >= 12.0 else _rng.randf_range(0.15, 0.2))
	return mark


## The hole in the metal: round when hit square on, stretched when hit at a slant, a gouge when the
## round only skipped off.
func _punch(hit: Dictionary, dir: Vector3, cal: float) -> Mark:
	var kind := "hole"
	var size := _rng.randf_range(0.15, 0.2)       # the dent and all; the hole itself is an eighth of it
	if cal >= 20.0:
		kind = "gash"
		size = _rng.randf_range(0.42, 0.55)
	elif cal >= 12.0:
		kind = "torn"
		size = _rng.randf_range(0.27, 0.34)
	var n: Vector3 = hit["normal"]
	var square := absf(dir.dot(n))
	var along := dir - n * dir.dot(n)
	if along.length() < 0.1:
		return _place(hit, kind, size)
	if square < 0.28 and cal < 20.0:
		return _place(hit, "graze", size * _rng.randf_range(1.9, 2.8), along.normalized(), 1.0, 0.45)
	if _rng.randf() < 0.5:
		along = -along                            # twice as many different holes
	return _place(hit, kind, size, along.normalized(), clampf(1.0 / square, 1.0, 1.8))


## A window: a crack for each round; one hit again close to the last goes milky all over.
func _crack(hit: Dictionary, cal: float) -> Mark:
	var kind := "crack_acrylic" if acrylic else "crack"
	var size := clampf(0.42 + cal * 0.016, 0.5, 0.95) * (1.35 if acrylic else 1.0) * _rng.randf_range(0.85, 1.2)
	var mi: MeshInstance3D = hit["mesh"]
	var at := _to_mesh(mi) * (hit["point"] as Vector3)
	for m in marks:
		if m.mi == mi and m.glass() and m.at.distance_to(at) < 0.3:
			if m.kind == "crazed":
				size *= 0.6                       # it can't get much worse: one more hole in it
			else:
				marks.erase(m)
				kind = "crazed"
				size = maxf(size, m.size) * 1.25
			break
	return _place(hit, kind, size)


## A window broken all over at `hit` by the shock of a crash.
func add_shatter(hit: Dictionary, size: float) -> Mark:
	return _place(hit, "crack_acrylic" if acrylic and _rng.randf() < 0.5 else "crazed", size)


## Skin dragged and buckled along the ground. `along`: the way it slid (model frame).
func add_scrape(hit: Dictionary, along: Vector3, size: float) -> Mark:
	var n: Vector3 = hit["normal"]
	along -= n * along.dot(n)
	return _place(hit, "scrape", size, along.normalized() if along.length() > 0.05 else Vector3.ZERO)


## Soot on the skin above a zone that has been burning (model frame centre).
func add_scorch(above: Vector3, size: float) -> Mark:
	if not in_view_range():
		return null
	var hit := surface_hit(above + Vector3(0, 3.0, 0), Vector3.DOWN, 5.0)
	if hit.is_empty():
		return null
	return _place(hit, "soot", size)


## Nearest mesh surface along a ray in the model frame:
## {point, normal (model frame), mesh: MeshInstance3D, glass: bool, face}, or {} if none within max_dist.
func surface_hit(from: Vector3, dir: Vector3, max_dist: float) -> Dictionary:
	var best := {}
	var best_d := max_dist
	var to_model := model.global_transform.affine_inverse()
	var seg_aabb := AABB(from, Vector3.ZERO).expand(from + dir * max_dist).grow(0.05)
	for mi in _meshes:
		if not is_instance_valid(mi) or not mi.is_visible_in_tree() or mi.mesh == null:
			continue
		var xf := to_model * mi.global_transform          # mesh -> model frame
		if not seg_aabb.intersects(xf * mi.get_aabb()):
			continue
		var inv := xf.affine_inverse()
		var lf := inv * from
		var ld := inv.basis * dir
		var tm := _triangles(mi.mesh)
		if tm == null:
			continue
		var r := tm.intersect_ray(lf, ld.normalized())
		if r.is_empty():
			continue
		var p: Vector3 = xf * (r["position"] as Vector3)
		var d := (p - from).dot(dir)
		if d < 0.0 or d >= best_d:
			continue
		best_d = d
		var nrm := (xf.basis.inverse().transposed() * (r["normal"] as Vector3)).normalized()
		if nrm.dot(dir) > 0.0:
			nrm = -nrm                     # face the side the round came from
		best = {"point": p, "normal": nrm, "mesh": mi, "face": int(r["face_index"]), "glass": _is_glass(mi, int(r["face_index"]))}
	return best


static func _triangles(mesh: Mesh) -> TriangleMesh:
	if not _tri.has(mesh):
		_tri[mesh] = mesh.generate_triangle_mesh()
		var ends := PackedInt32Array()
		var n := 0
		var am := mesh as ArrayMesh
		for s in mesh.get_surface_count():
			var count := 0
			if am:
				# the lengths alone: no second read-back of the whole surface
				count = am.surface_get_array_index_len(s)
				if count <= 0:
					count = am.surface_get_array_len(s)
			else:
				var arr := mesh.surface_get_arrays(s)
				var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
				count = idx.size() if idx.size() > 0 else (arr[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			n += count / 3
			ends.append(n)
		_surf_end[mesh] = ends
	return _tri[mesh]


## The meshes made for one wreck are gone: so is what was worked out from them.
static func forget(mesh: Mesh) -> void:
	_tri.erase(mesh)
	_surf_end.erase(mesh)


static func _surface_of(mesh: Mesh, face: int) -> int:
	var ends: PackedInt32Array = _surf_end.get(mesh, PackedInt32Array())
	var s := 0
	while s < ends.size() - 1 and face >= ends[s]:
		s += 1
	return s


static func _is_glass(mi: MeshInstance3D, face: int) -> bool:
	return is_glass_material(mi.get_active_material(_surface_of(mi.mesh, face)))


static func is_glass_material(mat: Material) -> bool:
	if mat == null:
		return false
	var n := mat.resource_name.to_lower()
	return n.contains("glass") or n.contains("canopy") or n.contains("window")


func _to_mesh(mi: MeshInstance3D) -> Transform3D:
	return mi.global_transform.affine_inverse() * model.global_transform


# --- the patch of a mark ------------------------------------------------------------------------
## The triangle `face` of a mesh as [p0, p1, p2, n0, n1, n2, uv0, uv1, uv2].
static func _corners(mesh: Mesh, face: int) -> Array:
	var s := _surface_of(mesh, face)
	var a := AircraftJoin.arrays_of(mesh, s)
	var first: int = (_surf_end[mesh] as PackedInt32Array)[s - 1] if s > 0 else 0
	var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var i := (face - first) * 3
	var c := [i, i + 1, i + 2]
	if a[Mesh.ARRAY_INDEX] != null and not (a[Mesh.ARRAY_INDEX] as PackedInt32Array).is_empty():
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
		c = [ix[i], ix[i + 1], ix[i + 2]]
	var out := [v[c[0]], v[c[1]], v[c[2]]]
	if a[Mesh.ARRAY_NORMAL] != null:
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL]
		out.append_array([n[c[0]], n[c[1]], n[c[2]]])
	else:
		var n := (out[2] - out[0] as Vector3).cross(out[1] - out[0]).normalized()
		out.append_array([n, n, n])
	if a[Mesh.ARRAY_TEX_UV] != null:
		var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV]
		out.append_array([u[c[0]], u[c[1]], u[c[2]]])
	else:
		out.append_array([Vector2.ZERO, Vector2.ZERO, Vector2.ZERO])
	return out


## Where `p` is on the triangle, as shares of its corners (also a little outside it).
static func _shares(t: Array, p: Vector3) -> Vector3:
	var e0: Vector3 = t[1] - t[0]
	var e1: Vector3 = t[2] - t[0]
	var e2: Vector3 = p - t[0]
	var a := e0.dot(e0)
	var b := e0.dot(e1)
	var c := e1.dot(e1)
	var d := e2.dot(e0)
	var e := e2.dot(e1)
	var k := a * c - b * b
	if absf(k) < 1e-14:
		return Vector3(1, 0, 0)
	var v := (c * d - b * e) / k
	var w := (a * e - b * d) / k
	return Vector3(1.0 - v - w, v, w)


static func _normal_in(t: Array, s: Vector3) -> Vector3:
	s = s.clamp(Vector3.ZERO, Vector3.ONE)
	return (t[3] * s.x + t[4] * s.y + t[5] * s.z as Vector3).normalized()


static func _uv_in(t: Array, s: Vector3) -> Vector2:
	return t[6] * s.x + t[7] * s.y + t[8] * s.z


## `along`: the direction (model frame) the mark's picture runs in (zero: any), `stretch` / `narrow`:
## how much longer that way and how much shorter across it is than `size`.
func _place(hit: Dictionary, kind: String, size: float, along := Vector3.ZERO, stretch := 1.0, narrow := 1.0) -> Mark:
	var mi: MeshInstance3D = hit["mesh"]
	var to_mesh := _to_mesh(mi)
	var m := Mark.new()
	m.kind = kind
	m.mi = mi
	m.size = size
	m.at = to_mesh * (hit["point"] as Vector3)
	var nrm: Vector3 = hit["normal"]
	if along == Vector3.ZERO:
		var any := Vector3.UP if absf(nrm.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
		along = any.cross(nrm).normalized().rotated(nrm, _rng.randf() * TAU)
	m.normal = (to_mesh.basis.inverse().transposed() * nrm).normalized()
	m.along = (to_mesh.basis * along).normalized()
	var u := to_mesh.basis * (along * size * stretch)
	var v := to_mesh.basis * (nrm.cross(along).normalized() * size * narrow)
	var mat := mi.get_active_material(_surface_of(mi.mesh, hit["face"]))
	var tint := Color.WHITE
	if not m.glass() and mat is BaseMaterial3D:
		m.paint = (mat as BaseMaterial3D).albedo_texture
		tint = (mat as BaseMaterial3D).albedo_color
		tint.a = 1.0
	_to_lay.append([m, u, v, int(hit["face"]), tint, mi.mesh])
	set_process(true)
	marks.append(m)
	while marks.size() > MAX_MARKS:
		var old: Mark = marks.pop_front()
		if is_instance_valid(old.mi):
			_changed(old.mi)
	return m


## Lays the mark's picture over the surface. `u`, `v`: its width and height, in the mesh's space.
func _patch(m: Mark, u: Vector3, v: Vector3, face: int, tint: Color) -> void:
	var glass := m.glass()
	var cells: Array = CELLS[m.kind]
	var cell: int = cells[_rng.randi() % cells.size()]
	var per_row := 2 if glass or m.patch() else 4
	var cell_at := Vector2(cell % per_row, cell / per_row) / per_row
	var n: int = SQUARES.get(m.kind, 2)
	var mesh := m.mi.mesh
	var tm := _triangles(mesh)
	var reach := maxf(u.length(), v.length()) * 0.5
	var seen := {}                       # face -> its corners
	var tri_at := func(f: int) -> Array:
		if not seen.has(f):
			seen[f] = _corners(mesh, f)
		return seen[f]
	# a whole surface may be modelled with its normals the other way round to the side hit
	var pts := []                        # [position, normal, face] or null where there is no surface
	var tangent := u.normalized()
	var flat := _normal_in(tri_at.call(face), Vector3.ONE / 3.0)
	var side := 1.0 if flat.dot(m.normal) >= 0.0 else -1.0
	for j in n + 1:
		for i in n + 1:
			var p := m.at + u * (float(i) / n - 0.5) + v * (0.5 - float(j) / n)
			var r := tm.intersect_ray(p + m.normal * reach, -m.normal)
			if r.is_empty() or (r["position"] as Vector3 - p).dot(m.normal) < -reach:
				pts.append(null)
				continue
			var f := int(r["face_index"])
			var rn: Vector3 = r["normal"]
			if absf(rn.dot(m.normal)) < 0.2 or _is_glass(m.mi, f) != glass:
				pts.append(null)
				continue
			pts.append([r["position"], side * _normal_in(tri_at.call(f), _shares(tri_at.call(f), r["position"])), f])
	var pos := PackedVector3Array()
	var nor := PackedVector3Array()
	var tan := PackedFloat32Array()
	var uv := PackedVector2Array()
	var uv2 := PackedVector2Array()
	var col := PackedColorArray()        # a: whether the paint under it is known
	var idx := PackedInt32Array()
	for j in n:
		for i in n:
			var q := [pts[j * (n + 1) + i], pts[j * (n + 1) + i + 1], pts[(j + 1) * (n + 1) + i + 1], pts[(j + 1) * (n + 1) + i]]
			if q[0] == null or q[1] == null or q[2] == null or q[3] == null:
				continue
			# the paint under it, where all four corners lie in the same piece of the texture; across a
			# seam there is no telling what is between them, so only the mark itself is drawn there
			var t: Array = tri_at.call(q[0][2])
			var uvs := []
			var spread := 0.0
			var off := 0.0
			for k in 4:
				var tk: Array = tri_at.call(q[k][2])
				uvs.append(_uv_in(tk, _shares(tk, q[k][0])))
				var guess := _uv_in(t, _shares(t, q[k][0]))
				spread = maxf(spread, guess.distance_to(uvs[0]))
				off = maxf(off, guess.distance_to(uvs[k]))
			var known := m.paint == null or off < spread * 0.35
			var first := pos.size()
			for k in 4:
				var p: Vector3 = q[k][0]
				var nk: Vector3 = q[k][1]
				pos.append(p + m.normal * 0.002)
				nor.append(nk)
				var tk := (tangent - nk * tangent.dot(nk)).normalized()
				tan.append_array([tk.x, tk.y, tk.z, 1.0])
				uv.append(uvs[k])
				col.append(Color(tint, 1.0 if known else 0.0))
				var c := Vector2(i + (1 if k == 1 or k == 2 else 0), j + (1 if k >= 2 else 0)) / n
				# (kept off the very edge, where the next cell would bleed in)
				uv2.append(cell_at + (c * 0.98 + Vector2(0.01, 0.01)) / per_row)
			idx.append_array([first, first + 1, first + 2, first, first + 2, first + 3])
	m.arrays = [pos, nor, tan, col, uv, uv2, idx]


# --- drawing ------------------------------------------------------------------------------------
func _changed(mi: MeshInstance3D) -> void:
	_dirty[mi] = true
	set_process(true)


func _process(_dt: float) -> void:
	if not _to_put.is_empty():
		_put(_to_put.pop_front())
	lay(LAY_TIME)
	for mi in _dirty:
		if is_instance_valid(mi):
			_redraw(mi)
	_dirty.clear()
	set_process(not _to_lay.is_empty() or not _to_put.is_empty())


## Lays waiting marks over the skin, at least one, for `time` microseconds (0: all of them, to be
## called before the meshes they are on change).
func lay(time := 0) -> void:
	var start := Time.get_ticks_usec()
	var done := 0
	while done < _to_lay.size():
		var w: Array = _to_lay[done]
		done += 1
		var m: Mark = w[0]
		if not m in marks:
			continue
		if is_instance_valid(m.mi) and m.mi.mesh == w[5]:
			_patch(m, w[1], w[2], w[3], w[4])
			_changed(m.mi)
		else:
			marks.erase(m)                # the part broke in the meantime
		if time > 0 and Time.get_ticks_usec() - start > time:
			break
	_to_lay = _to_lay.slice(done)


func _redraw(mi: MeshInstance3D) -> void:
	var here: Array[Mark] = []
	for m in marks:
		if m.mi == mi and not m.arrays.is_empty():
			here.append(m)
	var b: MeshInstance3D = _batches.get(mi)
	if here.is_empty():
		if b and is_instance_valid(b):
			b.queue_free()
		_batches.erase(mi)
		return
	if b == null or not is_instance_valid(b):
		b = MeshInstance3D.new()
		b.name = "Marks"
		b.set_meta("damage_mark", true)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.add_child(b, true)
		_batches[mi] = b
	b.mesh = _mesh_of(here)


## One mesh of many marks: a surface per texture under them, and one for the glass.
static func _mesh_of(list: Array[Mark]) -> ArrayMesh:
	var by := {}
	for m in list:
		var k: Variant = "glass" if m.glass() else m.paint
		if m.patch():
			k = ["patch", m.paint]
		if not by.has(k):
			by[k] = []
		(by[k] as Array).append(m)
	var out := ArrayMesh.new()
	for k: Variant in by:
		var pos := PackedVector3Array()
		var nor := PackedVector3Array()
		var tan := PackedFloat32Array()
		var col := PackedColorArray()
		var uv := PackedVector2Array()
		var uv2 := PackedVector2Array()
		var idx := PackedInt32Array()
		for m: Mark in by[k]:
			var a := m.arrays
			var first := pos.size()
			pos.append_array(a[0])
			nor.append_array(a[1])
			tan.append_array(a[2])
			col.append_array(a[3])
			uv.append_array(a[4])
			uv2.append_array(a[5])
			for i: int in a[6]:
				idx.append(i + first)
		if idx.is_empty():
			continue
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = pos
		arr[Mesh.ARRAY_NORMAL] = nor
		arr[Mesh.ARRAY_TANGENT] = tan
		arr[Mesh.ARRAY_COLOR] = col
		arr[Mesh.ARRAY_TEX_UV] = uv
		arr[Mesh.ARRAY_TEX_UV2] = uv2
		arr[Mesh.ARRAY_INDEX] = idx
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, _material(k))
	return out


static func _material(k: Variant) -> ShaderMaterial:
	if _mats.has(k):
		return _mats[k]
	var m := ShaderMaterial.new()
	if k is String:
		m.shader = load("res://scripts/damage/glass_mark.gdshader")
		m.set_shader_parameter("cracks", load("res://textures/damage/glass.png"))
		m.render_priority = 2
	else:
		var sheet := "patch" if k is Array else "skin"
		var under: Texture2D = k[1] if k is Array else k
		m.shader = load("res://scripts/damage/skin_mark.gdshader")
		m.set_shader_parameter("mark_color", load("res://textures/damage/%s_color.png" % sheet))
		m.set_shader_parameter("mark_shape", load("res://textures/damage/%s_shape.png" % sheet))
		if under != null:
			m.set_shader_parameter("paint", under)
		m.render_priority = 1
	_mats[k] = m
	return m


## The metal under them was bent by a crash (AirframeWreck.push): they go with it, and cracks in
## glass that fell out go altogether.
func bend(blows: Array, crew: PackedVector3Array) -> void:
	lay()
	var to_model := model.global_transform.affine_inverse()
	for m: Mark in marks.duplicate():
		if not is_instance_valid(m.mi) or m.arrays.is_empty():
			continue
		var xf := to_model * m.mi.global_transform
		var inv := xf.affine_inverse()
		var pos: PackedVector3Array = m.arrays[0]
		var worst := 0.0
		for b: Array in blows:
			var c := AirframeWreck.push(xf * m.at, b, crew)
			worst = maxf(worst, c.w)
			m.at = inv * Vector3(c.x, c.y, c.z)
			for i in pos.size():
				var p := AirframeWreck.push(xf * pos[i], b, crew)
				if p.w > 0.0:
					pos[i] = inv * Vector3(p.x, p.y, p.z)
		m.arrays[0] = pos
		if m.glass() and worst > AirframeWreck.TORN * 0.8:
			marks.erase(m)
		_changed(m.mi)


## Takes the marks on `mi` that lie behind z = `cut` (model frame) off the aircraft, as a piece for the
## wreckage that carries them away: [mesh, materials], or [] if there are none.
func cut_off(mi: MeshInstance3D, xf: Transform3D, cut: float) -> Array:
	lay()
	var gone: Array[Mark] = []
	for m in marks:
		if m.mi == mi and (xf * m.at).z > cut:
			gone.append(m)
	if gone.is_empty():
		return []
	for m in gone:
		marks.erase(m)
	_changed(mi)
	var mesh := _mesh_of(gone)
	if mesh.get_surface_count() == 0:
		return []
	var mats := []
	for s in mesh.get_surface_count():
		mats.append(mesh.surface_get_material(s))
	return [mesh, mats]


# --- patches ------------------------------------------------------------------------------------
## What is on the skin once the ground crew has been over it: a patch for every hole, the soot washed
## off, the odd cracked window still in. [[path of the mesh, kind, at, normal, along, size], ...], all
## in the mesh's own space and plain numbers, for put_on() and the save file.
func patches() -> Array:
	var out := []
	var cracked := 0
	for m in marks:
		if not is_instance_valid(m.mi):
			continue
		var kind := m.kind
		var size := m.size
		# the same mark always gets the same patch
		var odd := absi(hash(m.at)) % 10
		match m.kind:
			"hole", "exit":
				kind = "tape" if odd < 3 else ("plate_round" if odd < 6 else "plate")
				size = 0.13 + 0.004 * odd
			"torn", "exit_big":
				kind = "plate"
				size = 0.24 + 0.006 * odd
			"gash":
				kind = "plate"
				size = 0.44
			"blast":
				kind = "plate"
				size = 0.85
			"graze":
				kind = "primer"
				size *= 0.7
			"soot", "scrape":
				continue
			"crack", "crack_acrylic", "crazed":
				cracked += 1
				if m.kind == "crazed":
					continue                 # no seeing through that: new glass
		var path := String(model.get_path_to(m.mi))
		if path.contains("@"):
			continue                         # a mesh without a name of its own can't be found again
		out.append([path, kind, _list(m.at), _list(m.normal), _list(m.along), snappedf(size, 0.001)])
	if cracked > MAX_CRACKED:
		out = out.filter(func(p: Array) -> bool: return not String(p[1]).begins_with("crack"))
	for p in _to_put:
		out.push_front(p)
	return out.slice(-MAX_PATCHES)


static func _list(v: Vector3) -> Array:
	return [snappedf(v.x, 0.001), snappedf(v.y, 0.001), snappedf(v.z, 0.001)]


## Puts patches on the skin, one a frame.
func put_on(list: Array) -> void:
	_to_put.append_array(list)
	set_process(not _to_put.is_empty())


func _put(p: Array) -> void:
	if p.size() < 6 or not CELLS.has(p[1]):
		return
	var mi := model.get_node_or_null(NodePath(String(p[0]))) as MeshInstance3D
	if mi == null or mi.mesh == null or not mi in _meshes:
		return                               # the model has changed since
	var at := HeliDamageModel._vec(p[2])
	var n := HeliDamageModel._vec(p[3]).normalized()
	var tm := _triangles(mi.mesh)
	var r := tm.intersect_ray(at + n * 0.2, -n) if tm else {}
	if r.is_empty() or (r["position"] as Vector3).distance_to(at) > 0.3:
		return
	var xf := model.global_transform.affine_inverse() * mi.global_transform
	var face := int(r["face_index"])
	if _is_glass(mi, face) != String(p[1]).begins_with("crack"):
		return
	_place({"point": xf * (r["position"] as Vector3), "normal": (xf.basis.inverse().transposed() * n).normalized(),
		"mesh": mi, "face": face}, p[1], float(p[5]), (xf.basis * HeliDamageModel._vec(p[4])).normalized())


## All mended (FOB repair, reset).
func clear() -> void:
	_to_put.clear()
	marks.clear()
	_to_lay.clear()
	_dirty.clear()
	for b: Variant in _batches.values():
		if is_instance_valid(b):
			(b as Node).queue_free()
	_batches.clear()


## How many marks there are; `kind`: of one kind ("crack": any broken glass, "patch": any patch).
func count(kind := "") -> int:
	var n := 0
	for m in marks:
		if kind == "" or m.kind == kind or (kind == "crack" and m.glass()) or (kind == "patch" and m.patch()):
			n += 1
	return n
