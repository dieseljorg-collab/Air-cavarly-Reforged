class_name Vegetation
extends Node3D
## Trees, bushes and rocks as MultiMeshes (one draw call per kind per patch of ground).
## Close by: full low-poly pines, broadleaf trees, bushes and rocks in 384 m patches that are
## hidden past a few hundred metres. Far away: one 6-triangle stand-in per tree, one patch per
## map section, which also fills in under the near trees (it is smaller, so it stays hidden
## inside them). Pines grow on the hills, broadleaf trees along the river and in the lowlands,
## nothing above the tree line, and nothing on roads, in the base, villages, positions, landing
## zones or the squad's field.
##
## Made a map section at a time by MapStreamer (section_buffers() runs on a worker thread and
## only reads its arguments), installed here, and dropped again when the camera is far away.

const NEAR_PATCH := 384.0
const NEAR_TREE_RANGE := 600.0              # to the patch centre, so trees go out to ~330-600 m
const BUSH_RANGE := 380.0
const ROCK_RANGE := 650.0
const FAR_TREE_RANGE := 3200.0
const GERMAN_TREE_RANGE := 2700.0          # past it the far ground itself is raised over the woods
const STEP := 13.0                          # metres between candidate spots
const KINDS := ["pine", "broad", "bush", "rock"]

var terrain: Terrain
## Where the loaded trees' trunks and crowns are, for the aircraft to hit (optional).
var index: ObstacleIndex
var tree_count := 0
var bush_count := 0
var rock_count := 0

var _clearings: Array = []
var _open_rects: Array[Rect2] = []
var _forest := FastNoiseLite.new()
var _road_mask := PackedByteArray()      # 1 where a road is within 9 m, 8 m cells
var _mask_n := 0
var _mask_cell := 8.0
var _meshes := {}
var _far_mesh: ArrayMesh
var _loaded := {}                        # Vector2i section -> [nodes], counts


func setup(t: Terrain, clearings: Array, open_rects: Array[Rect2] = []) -> void:
	terrain = t
	_clearings = clearings
	_open_rects = open_rects
	if t.germany == null:
		_rasterize_roads()
	_forest.seed = 31
	_forest.frequency = 1.0 / 420.0
	_forest.fractal_octaves = 3
	var mat := MeshBatch.vertex_color_material(1.0)
	_meshes = {"pine": _pine_mesh(mat), "broad": _broad_mesh(mat), "bush": _bush_mesh(mat), "rock": _rock_mesh(mat)}
	_far_mesh = _far_mesh_make(mat)
	if t.germany:
		_meshes["broad"] = _beech_mesh(mat)
	if t.desert:
		# date palms on the farms, thorn scrub elsewhere
		_meshes["broad"] = _palm_mesh(MeshBatch.vertex_color_material(1.0, true))
		_meshes["bush"] = _scrub_mesh(mat)
		_meshes["rock"] = _rock_mesh(mat, Color(0.62, 0.53, 0.40))
		_far_mesh = _far_palm_mesh(mat)


## Keep trees off a spot from now on (a crash site or a medevac pickup, so there is room to
## land): loaded sections it touches are dropped and the streamer plants them again without it.
func add_clearing(center: Vector2, radius: float) -> void:
	_clearings = _clearings + [{"center": center, "radius": radius}]    # a new array: the worker may be reading the old one
	var w := terrain.cell * Terrain.SECTION_CELLS
	for s: Vector2i in _loaded.keys():
		var r := Rect2(terrain.origin.x + s.x * w, terrain.origin.y + s.y * w, w, w).grow(radius + 10.0)
		if r.has_point(center):
			unload(s)


## The world's Vegetation, from any node in it (null in tests without one).
static func clear_spot(from: Node, at: Vector3, radius: float) -> void:
	var v: Vegetation = null
	var n := from
	while n and v == null:
		v = n.get_node_or_null("Vegetation") as Vegetation
		n = n.get_parent()
	if v:
		v.add_clearing(Vector2(at.x, at.z), radius)


func is_loaded(s: Vector2i) -> bool:
	return _loaded.has(s)


## Plant section s: buffers from section_buffers(). Main thread.
func install(s: Vector2i, data: Dictionary) -> void:
	if _loaded.has(s):
		return
	var nodes := []
	var ranges := {"pine": NEAR_TREE_RANGE, "broad": NEAR_TREE_RANGE, "bush": BUSH_RANGE, "rock": ROCK_RANGE}
	for kind in KINDS:
		var patches: Dictionary = data["near"][kind]
		for key in patches:
			var mmi := _multimesh(_meshes[kind], patches[key])
			mmi.visibility_range_end = ranges[kind] * GraphicsQuality.veg_range()
			mmi.visibility_range_end_margin = 30.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind != "bush" \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			nodes.append(mmi)
	var far: PackedFloat32Array = data["far"]
	if not far.is_empty():
		var mmi := _multimesh(_far_mesh, far)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = (FAR_TREE_RANGE if terrain.germany == null else GERMAN_TREE_RANGE) * (0.5 + 0.5 * GraphicsQuality.veg_range())
		add_child(mmi)
		nodes.append(mmi)
	if data.has("filler") and not (data["filler"] as PackedFloat32Array).is_empty():
		var half := _multimesh(_far_mesh, data["filler"])
		half.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		half.visibility_range_end = GERMAN_TREE_RANGE * 0.55
		half.visibility_range_end_margin = 60.0
		add_child(half)
		nodes.append(half)
	if index:
		var trees: PackedFloat32Array = data.get("trees", PackedFloat32Array())
		for i in range(0, trees.size(), 7):
			for tb: Array in ObstacleIndex.tree_boxes(Vector3(trees[i], trees[i + 1], trees[i + 2]), trees[i + 3], trees[i + 4], trees[i + 5], trees[i + 6]):
				index.add(tb[0], tb[1], s)
		if data.has("solids"):
			index.add_lazy(data["solids"]["trunk"], "trunk", s)
			index.add_lazy(data["solids"]["foliage"], "foliage", s)
	var c: Vector3i = data["counts"]
	tree_count += c.x
	bush_count += c.y
	rock_count += c.z
	_loaded[s] = [nodes, c]


func unload(s: Vector2i) -> void:
	if not _loaded.has(s):
		return
	for nd in _loaded[s][0]:
		nd.queue_free()
	if index:
		index.remove_group(s)
	var c: Vector3i = _loaded[s][1]
	tree_count -= c.x
	bush_count -= c.y
	rock_count -= c.z
	_loaded.erase(s)


## Everything that grows in section s, as MultiMesh buffers. Reads heights from `store` (a
## Terrain.snapshot() holding the section and its neighbours). Any thread.
func section_buffers(store: Array, s: Vector2i) -> Dictionary:
	if terrain.germany:
		return _germany_buffers(s)
	var t := terrain
	var w := t.cell * Terrain.SECTION_CELLS
	var x0 := t.origin.x + s.x * w
	var z0 := t.origin.y + s.y * w
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + s.x * 7919 + s.y * 104729
	var near := {"pine": {}, "broad": {}, "bush": {}, "rock": {}}
	var far := PackedFloat32Array()
	var trees := PackedFloat32Array()       # per tree: base x, y, z, crown radius, crown bottom, top, trunk radius
	var counts := Vector3i.ZERO
	# only the clearings and fields that reach into this section
	var box := Rect2(x0, z0, w, w).grow(60.0)
	var clear := []
	for c in _clearings:
		var r: float = c["radius"]
		if box.grow(r).has_point(c["center"]):
			clear.append(c)
	var rects: Array[Rect2] = []
	for rc in _open_rects:
		if box.intersects(rc):
			rects.append(rc)
	var z := z0
	while z < z0 + w:
		var x := x0
		while x < x0 + w:
			var px := x + rng.randf_range(0.0, STEP)
			var pz := z + rng.randf_range(0.0, STEP)
			x += STEP
			var r := Vector2(px, pz).length()
			var f := _forest.get_noise_2d(px, pz)
			var roll := rng.randf()
			var h := t.height_in(store, px, pz)
			if h < Terrain.WATER_LEVEL + 0.8:
				continue
			# what could grow here
			var river_d := t.distance_to_river(Vector2(px, pz), 400.0)
			var tree_p := smoothstep(0.02, 0.35, f) * 0.85
			tree_p += (1.0 - smoothstep(40.0, 160.0, river_d)) * 0.35      # gallery woods on the river
			tree_p *= 1.0 - smoothstep(330.0, 420.0, h)                   # tree line
			tree_p *= lerpf(0.35, 1.0, smoothstep(250.0, 700.0, r))        # open country round the base
			var bush_p := (0.07 + 0.12 * smoothstep(-0.3, 0.2, f)) * (1.0 - smoothstep(380.0, 470.0, h))
			var rock_p := 0.012 + 0.03 * smoothstep(250.0, 420.0, h)
			if t.desert:
				tree_p = _palms_at(px, pz)
				bush_p = 0.035 + 0.07 * smoothstep(0.0, 0.4, f) + 0.10 * (1.0 - smoothstep(60.0, 220.0, absf(px - GulfLayout.wadi_x(pz))))
				bush_p *= 1.0 - GulfLayout.dunes_at(px, pz) * 0.8
				rock_p = 0.006 * (1.0 - GulfLayout.dunes_at(px, pz))
			var kind := ""
			if roll < tree_p:
				kind = "tree"
			elif roll < tree_p + bush_p:
				kind = "bush"
			elif roll < tree_p + bush_p + rock_p:
				kind = "rock"
			if kind == "":
				continue
			var nrm := t.normal_in(store, px, pz)
			if t.desert and nrm.y < 0.9 and rng.randf() < 0.35:
				kind = "rock"                    # fallen stones on the ridge's face
			elif kind == "tree" and nrm.y < 0.8:
				kind = "rock" if rng.randf() < 0.3 else ""
			elif kind == "bush" and nrm.y < 0.72:
				kind = ""
			if kind == "":
				continue
			if _on_road(px, pz) or _in_clearing(Vector2(px, pz), clear, kind == "rock" or kind == "bush"):
				continue
			var in_field := false
			for rc in rects:
				if rc.grow(2.0).has_point(Vector2(px, pz)):
					in_field = true
					break
			if in_field:
				continue
			var yaw := rng.randf() * TAU
			var nk := Vector2i(int(floor(px / NEAR_PATCH)), int(floor(pz / NEAR_PATCH)))
			match kind:
				"tree":
					var pine := h > 60.0 or f > 0.25 and river_d > 200.0
					if rng.randf() < 0.25:
						pine = not pine
					pine = pine and not t.desert
					var sc := rng.randf_range(0.75, 1.35)
					var tint := Color(rng.randf_range(0.85, 1.1), rng.randf_range(0.88, 1.08), rng.randf_range(0.8, 1.0))
					var ys := sc * rng.randf_range(0.9, 1.15)
					var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, ys, sc)), Vector3(px, h - 0.3, pz))
					# what the aircraft can hit (see _pine_mesh / _broad_mesh): a pine's cones
					# from 2 m to 10.6 m, 2.6 m round at the bottom; a broadleaf's blobs 2.4-8.4 m
					if t.desert:             # a palm: the crown sits on a bare trunk
						trees.append_array([px, h - 0.3, pz, 2.2 * sc, 7.0 * ys, 9.6 * ys, 0.35 * sc])
					elif pine:
						trees.append_array([px, h - 0.3, pz, 1.9 * sc, 2.2 * ys, 10.0 * ys, 0.3 * sc])
					else:
						trees.append_array([px, h - 0.3, pz, 2.5 * sc, 2.6 * ys, 8.0 * ys, 0.35 * sc])
					_add(near["pine" if pine else "broad"], nk, xf, tint)
					var fs := Vector3(sc * 5.6, sc * 9.6, sc * 5.6) if t.desert else Vector3(sc * (2.3 if pine else 3.4), sc * (10.0 if pine else 8.0), sc * (2.3 if pine else 3.4))
					var fcol := Color(0.17, 0.27, 0.14) if pine else Color(0.24, 0.33, 0.15)
					far.append_array(_floats(Transform3D(Basis(Vector3.UP, yaw).scaled(fs), Vector3(px, h - 0.3, pz)), fcol * Color(tint.r, tint.g, tint.b)))
					counts.x += 1
				"bush":
					var sc := rng.randf_range(0.6, 1.5)
					var tint := Color(rng.randf_range(0.8, 1.15), rng.randf_range(0.85, 1.1), rng.randf_range(0.75, 1.0))
					_add(near["bush"], nk, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * 0.8, sc)), Vector3(px, h - 0.15, pz)), tint)
					counts.y += 1
				"rock":
					var sc := rng.randf_range(0.6, 2.6)
					var tilt := Basis(Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5).normalized(), rng.randf_range(0.0, 0.35))
					var tint := Color.WHITE * rng.randf_range(0.8, 1.1)
					_add(near["rock"], nk, Transform3D(tilt * Basis(Vector3.UP, yaw).scaled(Vector3(sc * rng.randf_range(0.8, 1.6), sc * rng.randf_range(0.5, 0.9), sc)), Vector3(px, h - 0.4 * sc, pz)), tint)
					counts.z += 1
		z += STEP
	for kind in near:
		for key in near[kind]:
			near[kind][key] = PackedFloat32Array(near[kind][key])
	return {"near": near, "far": far, "counts": counts, "trees": trees}


## The Germany map: the real woods (one tall tree per 12 m cell, its edge thick with bushes),
## orchards, scrub, and the mapped single trees, avenues and river banks.
func _germany_buffers(s: Vector2i) -> Dictionary:
	var d: Dictionary = terrain.germany.section(s.x, s.y)
	var cover: PackedByteArray = d["cover"]
	var h: PackedFloat32Array = d["heights"]
	var w := terrain.cell * GermanyData.CELLS
	var x0 := terrain.origin.x + s.x * w
	var z0 := terrain.origin.y + s.y * w
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + s.x * 7919 + s.y * 104729
	var near := {"pine": {}, "broad": {}, "bush": {}, "rock": {}}
	var far := PackedFloat32Array()
	var filler := PackedFloat32Array()       # every other tree's stand-in is only drawn half as far
	var solids := {"trunk": {}, "foliage": {}}
	var counts := Vector3i.ZERO
	var box := Rect2(x0, z0, w, w)
	var clear := _clearings.filter(func(c: Dictionary) -> bool: return box.grow(float(c["radius"])).has_point(c["center"]))
	var spots := []                 # x, z in the section, what, scale
	var n := GermanyData.CELLS
	for j in n:
		for i in n:
			var c := cover[j * n + i]
			if c == GermanyData.Cover.OPEN or c == GermanyData.Cover.BARE or c == GermanyData.Cover.WATER:
				continue
			var x := (i + rng.randf_range(0.1, 0.9)) * 12.0
			var z := (j + rng.randf_range(0.1, 0.9)) * 12.0
			var roll := rng.randf()
			match c:
				GermanyData.Cover.CONIFER, GermanyData.Cover.BROAD:
					var pine := (c == GermanyData.Cover.CONIFER) != (roll < 0.06)
					spots.append([x, z, "pine" if pine else "broad", rng.randf_range(1.75, 2.3) if pine else rng.randf_range(1.9, 2.5)])
					if (i > 0 and cover[j * n + i - 1] == 0) or (j > 0 and cover[j * n + i - n] == 0) \
							or (i < n - 1 and cover[j * n + i + 1] == 0) or (j < n - 1 and cover[j * n + i + n] == 0):
						spots.append([x + rng.randf_range(-6, 6), z + rng.randf_range(-6, 6), "bush", rng.randf_range(1.2, 2.4)])
				GermanyData.Cover.SCRUB:
					if roll < 0.62:
						spots.append([x, z, "bush", rng.randf_range(1.0, 2.2)])
					elif roll < 0.78:
						spots.append([x, z, "broad", rng.randf_range(0.7, 1.2)])
				GermanyData.Cover.ORCHARD:
					if roll < 0.45:
						spots.append([(i + 0.5) * 12.0, (j + 0.5) * 12.0, "broad", rng.randf_range(0.55, 0.75)])
				GermanyData.Cover.TOWN:
					if roll < 0.05:
						spots.append([x, z, "broad", rng.randf_range(0.7, 1.3)])
					elif roll < 0.12:
						spots.append([x, z, "bush", rng.randf_range(0.7, 1.3)])
	var single: PackedByteArray = d["trees"]
	for i in range(0, single.size(), 3):
		spots.append([(single[i] + 0.5) * 3.0, (single[i + 1] + 0.5) * 3.0, "broad", rng.randf_range(1.1, 1.8) if single[i + 2] == 0 else rng.randf_range(0.9, 1.6)])
	var houses := {}                # 8 m cells with a house: gardens grow round them
	var hs: PackedFloat32Array = d["houses"]
	for i in range(0, hs.size(), 7):
		var r := maxf(hs[i + 2], hs[i + 3]) * 0.5 + 2.0
		for cz in range(int((hs[i + 1] - r) / 8.0), int((hs[i + 1] + r) / 8.0) + 1):
			for cx in range(int((hs[i] - r) / 8.0), int((hs[i] + r) / 8.0) + 1):
				houses[Vector2i(cx, cz)] = true
	for sp: Array in spots:
		var lx := clampf(sp[0], 0.0, w - 0.1)
		var lz := clampf(sp[1], 0.0, w - 0.1)
		if houses.has(Vector2i(int(lx / 8.0), int(lz / 8.0))):
			continue
		var px := x0 + lx
		var pz := z0 + lz
		var kind: String = sp[2]
		if not clear.is_empty() and _in_clearing(Vector2(px, pz), clear, kind == "bush"):
			continue
		var y := GermanyTowns._ground(h, lx, lz)
		var sc: float = sp[3]
		var yaw := rng.randf() * TAU
		var nk := Vector2i(int(floor(px / NEAR_PATCH)), int(floor(pz / NEAR_PATCH)))
		var tint := Color(rng.randf_range(0.85, 1.1), rng.randf_range(0.88, 1.08), rng.randf_range(0.8, 1.0))
		if kind == "bush":
			_add(near["bush"], nk, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, sc * 0.9, sc)), Vector3(px, y - 0.15, pz)), tint)
			counts.y += 1
			continue
		var pine := kind == "pine"
		if not pine and rng.randf() < 0.22:           # autumn: some have turned
			tint = Color(1.75, 1.05, 0.7) if rng.randf() < 0.5 else Color(1.5, 1.15, 0.7)
		var ys := sc * rng.randf_range(0.92, 1.12)
		var foot := Vector3(px, y - 0.3, pz)
		_add(near[kind], nk, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, ys, sc)), foot), tint)
		var fs := Vector3(sc * (3.6 if pine else 5.4), sc * (10.0 if pine else 8.0), sc * (3.6 if pine else 5.4))
		var fcol := Color(0.15, 0.25, 0.13) if pine else Color(0.24, 0.33, 0.15)
		(far if counts.x % 2 == 0 else filler).append_array(_floats(Transform3D(Basis(Vector3.UP, yaw).scaled(fs), foot), fcol * Color(tint.r, tint.g, tint.b)))
		var boxes := ObstacleIndex.tree_boxes(foot, (1.7 if pine else 2.3) * sc, (2.2 if pine else 2.6) * ys, (10.0 if pine else 8.0) * ys, 0.25 * sc)
		ObstacleIndex.put_lazy(solids["trunk"], boxes[0][0])
		ObstacleIndex.put_lazy(solids["foliage"], boxes[1][0])
		counts.x += 1
	for kind: String in near:
		for key: Vector2i in near[kind]:
			near[kind][key] = PackedFloat32Array(near[kind][key])
	return {"near": near, "far": far, "filler": filler, "counts": counts, "solids": solids}


## Desert map: how likely a date palm is here. Groves round the farms, a few in the towns' outskirts.
func _palms_at(x: float, z: float) -> float:
	var best := 0.0
	for v in GulfLayout.VILLAGES:
		var d := Vector2(x, z).distance_to(v["center"]) - float(v["radius"])
		if d > 270.0:
			continue
		var grove := smoothstep(-0.1, 0.35, _forest.get_noise_2d(x * 5.0, z * 5.0))
		best = maxf(best, (0.55 if v["style"] == "farm" else 0.12) * grove * (1.0 - smoothstep(130.0, 270.0, d)))
	return best


func _add(group: Dictionary, key: Vector2i, xf: Transform3D, col: Color) -> void:
	if not group.has(key):
		group[key] = []
	(group[key] as Array).append_array(_floats(xf, col))


## One instance in MultiMesh buffer layout (3x4 transform by rows, then the colour).
static func _floats(xf: Transform3D, col: Color) -> Array:
	var b := xf.basis
	var o := xf.origin
	return [b.x.x, b.y.x, b.z.x, o.x, b.x.y, b.y.y, b.z.y, o.y, b.x.z, b.y.z, b.z.z, o.z,
		col.r, col.g, col.b, col.a]


func _multimesh(mesh: Mesh, buf: PackedFloat32Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = buf.size() / 16
	mm.buffer = buf
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	return mmi


func _in_clearing(p: Vector2, clearings: Array, small: bool) -> bool:
	for c in clearings:
		var r: float = c["radius"] * (0.75 if small else 1.0)
		if p.distance_squared_to(c["center"]) < r * r:
			return true
	return false


func _rasterize_roads() -> void:
	_mask_n = int(terrain.size / _mask_cell) + 1
	_road_mask.resize(_mask_n * _mask_n)
	_road_mask.fill(0)
	var o := terrain.origin
	for road: PackedVector2Array in terrain.roads:
		for p in road:
			var cx := int((p.x - o.x) / _mask_cell)
			var cz := int((p.y - o.y) / _mask_cell)
			for dz in range(-1, 2):
				for dx in range(-1, 2):
					var ix := cx + dx
					var iz := cz + dz
					if ix >= 0 and iz >= 0 and ix < _mask_n and iz < _mask_n:
						_road_mask[iz * _mask_n + ix] = 1


func _on_road(x: float, z: float) -> bool:
	if terrain.germany:                  # roads, yards and concrete in one
		return terrain.germany.cover_at(x, z) in [GermanyData.Cover.BARE, GermanyData.Cover.WATER]
	var ix := int((x - terrain.origin.x) / _mask_cell)
	var iz := int((z - terrain.origin.y) / _mask_cell)
	if ix < 0 or iz < 0 or ix >= _mask_n or iz >= _mask_n:
		return false
	return _road_mask[iz * _mask_n + ix] == 1


# --- meshes (about 20-40 triangles each) ---------------------------------------------------
func _pine_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	b.cone(Vector3.ZERO, 0.28, 3.0, 4, Color(0.33, 0.24, 0.17), 0.18)
	var green := Color(0.16, 0.29, 0.15)
	b.cone(Vector3(0, 2.0, 0), 2.6, 4.6, 6, green, 0.0, 0.0)
	b.cone(Vector3(0, 4.4, 0), 2.0, 4.0, 6, green.lightened(0.05), 0.0, 0.5)
	b.cone(Vector3(0, 6.8, 0), 1.3, 3.8, 5, green.lightened(0.1), 0.0, 0.2)
	return b.commit(mat)


func _broad_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	b.cone(Vector3.ZERO, 0.35, 3.6, 5, Color(0.35, 0.27, 0.19), 0.22)
	var green := Color(0.25, 0.36, 0.15)
	b.blob(Vector3(0, 2.4, 0), 3.2, 6.0, 7, green, 0.4)
	b.blob(Vector3(1.3, 3.6, 0.7), 2.2, 4.0, 6, green.lightened(0.07), 0.45, 0.4)
	b.blob(Vector3(-1.2, 3.2, -0.9), 2.0, 3.8, 6, green.darkened(0.05), 0.45, 0.9)
	return b.commit(mat)


## A full round crown (beech, oak, lime), for the tall German woods.
func _beech_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	b.cone(Vector3.ZERO, 0.34, 3.4, 4, Color(0.34, 0.29, 0.23), 0.22)
	var green := Color(0.25, 0.35, 0.15)
	var rings := [[2.2, 0.0], [3.3, 2.4], [5.4, 2.95], [7.5, 1.95], [8.5, 0.0]]        # height, radius
	for r in rings.size() - 1:
		for k in 6:
			var p := []
			for q: Array in [[r, k], [r, k + 1], [r + 1, k + 1], [r + 1, k]]:
				var a := TAU * (float(q[1]) + 0.5 * (int(q[0]) % 2)) / 6.0
				var rad: float = float(rings[q[0]][1]) * (1.0 + 0.10 * sin(float(int(q[1]) % 6) * 2.4 + float(q[0])))
				p.append(Vector3(cos(a) * rad, rings[q[0]][0], sin(a) * rad))
			var c := green.darkened(0.16 - 0.08 * r).lightened(0.05 * ((k + r) % 2))
			if r > 0:
				b.tri(p[0], p[2], p[1], c)
			if r < rings.size() - 2:
				b.tri(p[0], p[3], p[2], c)
	return b.commit(mat)


func _bush_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	var green := Color(0.30, 0.37, 0.18)
	b.blob(Vector3(0, -0.1, 0), 1.0, 1.3, 6, green, 0.4)
	b.blob(Vector3(0.7, -0.1, 0.3), 0.7, 0.9, 5, green.lightened(0.08), 0.4, 0.5)
	return b.commit(mat)


func _rock_mesh(mat: Material, grey := Color(0.5, 0.48, 0.44)) -> ArrayMesh:
	var b := MeshBatch.new()
	b.blob(Vector3(0, -0.2, 0), 1.0, 1.4, 5, grey, 0.35, 0.3)
	return b.commit(mat)


## A date palm: a bare trunk 8 m tall and a crown of eleven drooping fronds (two-sided material).
func _palm_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	b.cone(Vector3.ZERO, 0.34, 8.0, 5, Color(0.42, 0.34, 0.24), 0.24)
	var top := Vector3(0, 7.9, 0)
	for k in 11:
		var a := TAU * k / 11.0
		var out := Vector3(cos(a), 0, sin(a))
		var side := Vector3(-out.z, 0, out.x) * 0.42
		var lift := 1.5 if k % 2 == 0 else 0.5
		var mid := top + out * 1.7 + Vector3(0, lift, 0)
		var tip := top + out * 3.3 + Vector3(0, lift - 1.9, 0)
		var green := Color(0.27, 0.36, 0.16).lightened(0.06 * (k % 3))
		b.tri(top, mid + side, mid - side, green)
		b.tri(mid - side, mid + side, tip, green.darkened(0.08))
	b.blob(top - Vector3(0, 0.7, 0), 0.5, 0.9, 5, Color(0.52, 0.36, 0.16))      # dates
	return b.commit(mat)


func _far_palm_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	b.cone(Vector3.ZERO, 0.05, 0.8, 3, Color(0.42, 0.34, 0.24) * 1.6, 0.04)
	b.blob(Vector3(0, 0.72, 0), 0.5, 0.26, 4, Color.WHITE, 0.55)
	return b.commit(mat)


## A low thorn bush (arfaj): grey-green and mostly twigs.
func _scrub_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	b.blob(Vector3(0, -0.1, 0), 0.75, 0.7, 5, Color(0.47, 0.45, 0.28), 0.5)
	b.blob(Vector3(0.6, -0.1, 0.35), 0.5, 0.5, 5, Color(0.52, 0.48, 0.32), 0.5, 0.5)
	return b.commit(mat)


## Distant tree: a unit-sized three-sided diamond, scaled per instance; colour comes from the instance.
func _far_mesh_make(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	# six triangles: there are thousands of these in view, and past 330 m nobody sees a trunk
	b.blob(Vector3(0, 0.18, 0), 0.5, 0.82, 3, Color.WHITE, 0.3)
	return b.commit(mat)
