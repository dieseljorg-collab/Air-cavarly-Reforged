class_name DamageMarks
extends Node3D
## Battle damage you can see on the model: bullet holes where rounds went in, cracked glass where
## they went through a window, and soot where a warhead burst or a fire has been burning.
##
## Each round is traced against the real meshes (a TriangleMesh per mesh, built the first time
## that mesh is hit), so a hole sits on the skin exactly where the round struck, and on the part
## it struck: a hole in a door swings open with the door. Sizes follow the calibre: a 7.62 makes
## a small hole, a 12.7 a bigger, torn one, a 23 mm a ragged gash; warheads leave a scorched
## blast hole. Textures are drawn in code, so any aircraft gets them with no extra assets.
## Child of the model node.

## Oldest marks go first past this many (each is one small quad; phones count draw calls).
const MAX_MARKS := 90
## Meshes never marked: crew and troops, rotor blur, muzzle flashes, gauges.
const SKIP := ["Gunner", "Pilot", "Troop", "Crew", "Soldier", "Blur", "Flash", "Needle", "Gauge",
	"ADI_", "HSI_", "Seat_"]

var model: Node3D
var marks: Array[Node3D] = []
var _meshes: Array[MeshInstance3D] = []
## Shared by every aircraft of a type (they share their meshes), so each mesh is read back from the
## GPU and triangulated once a game, not once per aircraft: on a phone that read-back stalls the frame.
static var _tri := {}          # Mesh -> TriangleMesh
static var _surf_end := {}     # Mesh -> PackedInt32Array, last face index + 1 of each surface
static var _quads := {}        # kind -> QuadMesh 1 m across (marks are scaled, so all share one)
## Marks are only made on aircraft the camera is within this many metres of: a 9 cm hole on a
## Mi-8 a few hundred metres off is less than a pixel, and tracing each round against the meshes
## and adding a node for it is what made close fights with enemy helicopters stutter.
const MARK_RANGE := 150.0
## Meshes still to triangulate ahead of the first hit on them (warm()).
var _cold: Array[MeshInstance3D] = []
var _rng := RandomNumberGenerator.new()

static var _mats := {}         # kind -> StandardMaterial3D


func setup(m: Node3D) -> void:
	model = m
	name = "DamageMarks"
	_rng.seed = 7
	_meshes.clear()
	_collect(model)
	_cold = _meshes.duplicate()


## Whether the camera is near enough for marks to show (no camera, as in tests: yes).
func in_view_range() -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam == null or cam.global_position.distance_squared_to(model.global_position) < MARK_RANGE * MARK_RANGE


## Triangulates one more mesh ahead of time while the aircraft is close to the camera, so the
## first round to strike that mesh doesn't have to (DamageFx calls it every few frames).
func warm() -> void:
	while not _cold.is_empty():
		var mi: MeshInstance3D = _cold.pop_back()
		if is_instance_valid(mi) and mi.mesh != null and not _tri.has(mi.mesh):
			_triangles(mi.mesh)
			return


func _collect(n: Node) -> void:
	if n is MeshInstance3D and not _skipped(n.name):
		_meshes.append(n)
	for c in n.get_children():
		if c != self and not (c is DamageFx):
			_collect(c)


static func _skipped(n: String) -> bool:
	for s: String in SKIP:
		if n.contains(s):
			return true
	return false


## A round struck at `point` travelling along `dir` (both in the model frame).
## `cal`: calibre in mm; `heat`: a warhead that burst there. Returns the mark, or null if the
## ray found no skin near the point (a hit zone sticks out past the mesh there).
func add_hit(point: Vector3, dir: Vector3, cal: float, heat := false) -> Node3D:
	if dir.length_squared() < 1e-6 or not in_view_range():
		return null
	dir = dir.normalized()
	var hit := surface_hit(point - dir * 2.5, dir, 6.0)
	if hit.is_empty():
		return null
	var glass: bool = hit["glass"]
	var kind := "hole"
	var size := 0.09        # a touch bigger than the real thing, so it reads on a phone
	if heat:
		kind = "blast"
		size = _rng.randf_range(0.4, 0.5)       # flat quad: bigger would stand off a thin boom
	elif glass:
		kind = "crack"
		size = clampf(0.28 + cal * 0.012, 0.3, 0.7) * _rng.randf_range(0.85, 1.2)
	elif cal >= 20.0:
		kind = "gash"
		size = _rng.randf_range(0.2, 0.28)
	elif cal >= 12.0:
		size = 0.14
	size *= _rng.randf_range(0.85, 1.15)
	var mark := _place(hit, kind, size)
	if heat:
		# the burst also peppers the skin round it with fragment holes
		for i in 5:
			var off := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), _rng.randf_range(-1, 1)) * 0.9
			var h2 := surface_hit(point + off - dir * 2.5, dir, 6.0)
			if not h2.is_empty() and not h2["glass"]:
				_place(h2, "hole", 0.08)
	return mark


## Soot on the skin above a zone that has been burning (model frame centre).
func add_scorch(above: Vector3, size: float) -> Node3D:
	if not in_view_range():
		return null
	var hit := surface_hit(above + Vector3(0, 3.0, 0), Vector3.DOWN, 5.0)
	if hit.is_empty():
		return null
	return _place(hit, "soot", size)


## Nearest mesh surface along a ray in the model frame:
## {point, normal (model frame), mesh: MeshInstance3D, glass: bool}, or {} if none within max_dist.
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
		best = {"point": p, "normal": nrm, "mesh": mi, "glass": _is_glass(mi, int(r["face_index"]))}
	return best


func _triangles(mesh: Mesh) -> TriangleMesh:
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


func _is_glass(mi: MeshInstance3D, face: int) -> bool:
	var ends: PackedInt32Array = _surf_end.get(mi.mesh, PackedInt32Array())
	var s := 0
	while s < ends.size() - 1 and face >= ends[s]:
		s += 1
	var mat := mi.get_active_material(s)
	if mat == null:
		return false
	var n := mat.resource_name.to_lower()
	return n.contains("glass") or n.contains("canopy") or n.contains("window")


func _place(hit: Dictionary, kind: String, size: float) -> Node3D:
	var mi: MeshInstance3D = hit["mesh"]
	var nrm: Vector3 = hit["normal"]
	var q := MeshInstance3D.new()
	q.name = "Mark_" + kind
	q.set_meta("damage_mark", kind)
	if not _quads.has(kind):
		var qm := QuadMesh.new()
		qm.size = Vector2.ONE
		_quads[kind] = qm
	q.mesh = _quads[kind]
	q.material_override = material(kind)
	q.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(q, true)
	# the quad faces +Z: turn it to the surface normal, spin it at random so no two look alike
	var up := Vector3.UP if absf(nrm.dot(Vector3.UP)) < 0.95 else Vector3.FORWARD
	var b := Basis.looking_at(-nrm, up).rotated(nrm, _rng.randf() * TAU)
	var lift := 0.006 if kind == "crack" else 0.004 + 0.002 * (marks.size() % 3)
	var at: Vector3 = (hit["point"] as Vector3) + nrm * lift
	q.global_transform = Transform3D((model.global_basis * b).orthonormalized().scaled_local(Vector3(size, size, 1.0)), model.global_transform * at)
	marks.append(q)
	while marks.size() > MAX_MARKS:
		var old: Node3D = marks.pop_front()
		if is_instance_valid(old):
			old.queue_free()
	return q


## All mended (FOB repair, reset).
func clear() -> void:
	for m in marks:
		if is_instance_valid(m):
			m.queue_free()
	marks.clear()


func count(kind := "") -> int:
	var n := 0
	for m in marks:
		if is_instance_valid(m) and not m.is_queued_for_deletion() and (kind == "" or m.get_meta("damage_mark", "") == kind):
			n += 1
	return n


# --- textures, drawn once ---------------------------------------------------------------------
static func material(kind: String) -> StandardMaterial3D:
	if _mats.has(kind):
		return _mats[kind]
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.roughness = 0.9
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	match kind:
		"crack":
			m.albedo_texture = ImageTexture.create_from_image(_crack_image(256, 11))
			m.cull_mode = BaseMaterial3D.CULL_DISABLED      # seen from the cockpit too
			m.roughness = 0.2
			m.render_priority = 2
		"blast":
			m.albedo_texture = ImageTexture.create_from_image(_hole_image(128, 0.22, 0.55, 3))
		"gash":
			m.albedo_texture = ImageTexture.create_from_image(_hole_image(96, 0.3, 0.42, 5))
		"soot":
			m.albedo_texture = ImageTexture.create_from_image(_soot_image(128))
		_:
			m.albedo_texture = ImageTexture.create_from_image(_hole_image(64, 0.2, 0.42, 1))
	m.render_priority = maxi(m.render_priority, 1)
	_mats[kind] = m
	return m


## A punched hole: black middle with a ragged edge, a ring of bare metal where the paint
## flaked off, and a faint soot halo. `hole` / `halo`: radii as a fraction of the image.
static func _hole_image(n: int, hole: float, halo: float, seed_value: int) -> Image:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var petals := rng.randi_range(5, 8)
	var phase := rng.randf() * TAU
	var rough := []
	for i in 32:
		rough.append(rng.randf_range(0.8, 1.2))
	for y in n:
		for x in n:
			var dx := (x + 0.5) / n * 2.0 - 1.0
			var dy := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(dx * dx + dy * dy)
			var a := atan2(dy, dx)
			var k := int((a + PI) / TAU * 32.0) % 32
			var edge := hole * (1.0 + 0.25 * sin(a * petals + phase)) * float(rough[k])
			var c := Color(0, 0, 0, 0)
			if r < edge * 0.8:
				c = Color(0.02, 0.02, 0.02, 1.0)
			elif r < edge:
				c = Color(0.08, 0.07, 0.06, 1.0)            # torn lip
			elif r < edge + 0.12:
				var t := (r - edge) / 0.12
				c = Color(0.62, 0.62, 0.6, 1.0 - t * 0.6)   # bare metal
			elif r < halo + edge * 0.6:
				var t := (r - edge - 0.12) / maxf(halo + edge * 0.6 - edge - 0.12, 0.01)
				c = Color(0.05, 0.05, 0.04, 0.55 * (1.0 - t))
			img.set_pixel(x, y, c)
	img.generate_mipmaps()
	return img


## A round through laminated glass: a small pale hole, radial cracks running out of it and
## rings of short cracks between them, like a spider's web.
static func _crack_image(n: int, seed_value: int) -> Image:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	img.fill(Color(1, 1, 1, 0))
	var rng := RandomNumberGenerator.new()
	rng.seed = seed_value
	var c := Vector2(n, n) * 0.5
	var spokes := rng.randi_range(11, 15)
	var angles := []
	var lengths := []
	for i in spokes:
		var a := TAU * i / spokes + rng.randf_range(-0.2, 0.2)
		angles.append(a)
		var l := n * rng.randf_range(0.32, 0.49)
		lengths.append(l)
		# each spoke wanders a little as it runs out
		var p := c
		var dir := Vector2.from_angle(a)
		var steps := 6
		for s in steps:
			dir = dir.rotated(rng.randf_range(-0.25, 0.25))
			var q := p + dir * l / steps
			_line(img, p, q, 0.95 - 0.08 * s)
			p = q
	for ring in [0.12, 0.22, 0.33]:
		for i in spokes:
			if rng.randf() < 0.25:
				continue
			var a0: float = angles[i]
			var a1: float = angles[(i + 1) % spokes]
			if a1 < a0:
				a1 += TAU
			var rr: float = n * ring * rng.randf_range(0.85, 1.15)
			if rr > minf(lengths[i], lengths[(i + 1) % spokes]):
				continue
			var mid := (a0 + a1) * 0.5
			var p0 := c + Vector2.from_angle(a0) * rr
			var pm := c + Vector2.from_angle(mid) * rr * rng.randf_range(0.92, 1.0)
			var p1 := c + Vector2.from_angle(a1) * rr
			_line(img, p0, pm, 0.7)
			_line(img, pm, p1, 0.7)
	# crushed glass round the hole
	for y in n:
		for x in n:
			var r := Vector2(x, y).distance_to(c) / n
			if r < 0.05:
				img.set_pixel(x, y, Color(0.05, 0.05, 0.05, 0.95) if r < 0.02 else Color(0.92, 0.94, 0.95, 0.85))
			elif r < 0.09:
				var old := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(0.9, 0.92, 0.94, maxf(old.a, 0.55 * (1.0 - (r - 0.05) / 0.04))))
	img.generate_mipmaps()
	return img


static func _line(img: Image, a: Vector2, b: Vector2, alpha: float) -> void:
	var n := img.get_width()
	var steps := int(ceil(a.distance_to(b))) + 1
	for i in steps + 1:
		var p := a.lerp(b, float(i) / steps)
		for o: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1)]:
			var x: int = int(p.x) + o.x
			var y: int = int(p.y) + o.y
			if x < 0 or y < 0 or x >= n or y >= n:
				continue
			var al := alpha * (1.0 if o == Vector2i.ZERO else 0.45)
			var old := img.get_pixel(x, y)
			img.set_pixel(x, y, Color(0.93, 0.95, 0.97, maxf(old.a, al)))


## Soot: a blotchy dark stain fading out at the edge.
static func _soot_image(n: int) -> Image:
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var noise := FastNoiseLite.new()
	noise.seed = 3
	noise.frequency = 0.06
	for y in n:
		for x in n:
			var dx := (x + 0.5) / n * 2.0 - 1.0
			var dy := (y + 0.5) / n * 2.0 - 1.0
			var r := sqrt(dx * dx + dy * dy)
			var v := noise.get_noise_2d(x, y) * 0.5 + 0.5
			var a := clampf((1.0 - r) * 1.6, 0.0, 1.0) * (0.45 + 0.55 * v)
			img.set_pixel(x, y, Color(0.03, 0.03, 0.03, a * 0.9))
	img.generate_mipmaps()
	return img
