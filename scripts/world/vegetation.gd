class_name Vegetation
extends Node3D
## Trees, bushes and rocks as MultiMeshes (one draw call per kind per patch of ground).
## Close by: full low-poly pines, broadleaf trees, bushes and rocks in 384 m patches that are
## hidden past a few hundred metres. Far away: one 6-triangle stand-in per tree, one patch per
## map section, which also fills in under the near trees (it is smaller, so it stays hidden
## inside them). What grows where is the map's real land cover (GermanyData): woods, orchards, scrub and single trees.
##
## Made a map section at a time by MapStreamer (section_buffers() runs on a worker thread and
## only reads its arguments), installed here, and dropped again when the camera is far away.

const NEAR_PATCH := 384.0
const NEAR_TREE_RANGE := 600.0              # to the patch centre, so trees go out to ~330-600 m
const BUSH_RANGE := 380.0
const ROCK_RANGE := 650.0
const FAR_TREE_RANGE := 2700.0          # past it the far ground itself is raised over the woods
const KINDS := ["pine", "broad", "bush", "rock"]

var terrain: Terrain
## Where the loaded trees' trunks and crowns are, for the aircraft to hit (optional).
var index: ObstacleIndex
var tree_count := 0
var bush_count := 0
var rock_count := 0

var _clearings: Array = []
var _meshes := {}
var _far_mesh: ArrayMesh
var _loaded := {}                        # Vector2i section -> [nodes], counts


func setup(t: Terrain, clearings: Array) -> void:
	terrain = t
	_clearings = clearings
	var mat := MeshBatch.vertex_color_material(1.0)
	_meshes = {"pine": _pine_mesh(mat), "broad": _bare_mesh() if Winter.on else _beech_mesh(mat), "bush": _bush_mesh(mat), "rock": _rock_mesh(mat)}
	_far_mesh = _far_mesh_make(_far_winter_material() if Winter.on else mat)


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
			mmi.visibility_range_end = _bare_range() if Winter.on and kind == "broad" else ranges[kind] * GraphicsQuality.veg_range()
			mmi.visibility_range_end_margin = 30.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind != "bush" \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
			nodes.append(mmi)
	var far: PackedFloat32Array = data["far"]
	if not far.is_empty():
		var mmi := _multimesh(_far_mesh, far)
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = FAR_TREE_RANGE * (0.5 + 0.5 * GraphicsQuality.veg_range())
		add_child(mmi)
		nodes.append(mmi)
	var filler: PackedFloat32Array = data["filler"]
	if not filler.is_empty():
		var half := _multimesh(_far_mesh, filler)
		half.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		half.visibility_range_end = FAR_TREE_RANGE * 0.55
		half.visibility_range_end_margin = 60.0
		add_child(half)
		nodes.append(half)
	if index:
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


## Everything that grows in section s, as MultiMesh buffers: the real woods (one tall tree per 12 m cell, its edge thick
## with bushes), orchards, scrub, and the mapped single trees, avenues and river banks. Any thread.
func section_buffers(_store: Array, s: Vector2i) -> Dictionary:
	var d: Dictionary = terrain.germany.section(s.x, s.y)
	var cover: PackedByteArray = d["cover"]
	var h: PackedFloat32Array = d["heights"]
	var w := terrain.cell * GermanyData.CELLS
	var x0 := terrain.origin.x + s.x * w
	var z0 := terrain.origin.y + s.y * w
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242 + s.x * 7919 + s.y * 104729
	var winter := Winter.on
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
		if winter:
			tint = Color(tint.r, tint.r, tint.r)
		if not pine and not winter and rng.randf() < 0.22:           # autumn: some have turned
			tint = Color(1.75, 1.05, 0.7) if rng.randf() < 0.5 else Color(1.5, 1.15, 0.7)
		var ys := sc * rng.randf_range(0.92, 1.12)
		var foot := Vector3(px, y - 0.3, pz)
		_add(near[kind], nk, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(sc, ys, sc)), foot), tint)
		var fs := Vector3(sc * (3.6 if pine else 5.4), sc * (10.0 if pine else 8.0), sc * (3.6 if pine else 5.4))
		var fcol := Color(0.15, 0.25, 0.13) if pine else Color(0.24, 0.33, 0.15)
		if winter:               # snow in the crown; alpha 0 marks a bare tree (_far_winter_material)
			fcol = Color(0.34, 0.40, 0.38) if pine else Color(0.50, 0.47, 0.45, 0.0)
		(far if counts.x % 2 == 0 else filler).append_array(_floats(Transform3D(Basis(Vector3.UP, yaw).scaled(fs), foot), fcol * Color(tint.r, tint.g, tint.b, 1.0)))
		var boxes := ObstacleIndex.tree_boxes(foot, (1.7 if pine else 2.3) * sc, (2.2 if pine else 2.6) * ys, (10.0 if pine else 8.0) * ys, 0.25 * sc)
		ObstacleIndex.put_lazy(solids["trunk"], boxes[0][0])
		ObstacleIndex.put_lazy(solids["foliage"], boxes[1][0])
		counts.x += 1
	for kind: String in near:
		for key: Vector2i in near[kind]:
			near[kind][key] = PackedFloat32Array(near[kind][key])
	return {"near": near, "far": far, "filler": filler, "counts": counts, "solids": solids}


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


## Roads, yards, concrete and water.
func _on_road(x: float, z: float) -> bool:
	return terrain.germany.cover_at(x, z) in [GermanyData.Cover.BARE, GermanyData.Cover.WATER]


# --- meshes (about 20-40 triangles each) ---------------------------------------------------
func _pine_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	b.snow = false
	b.cone(Vector3.ZERO, 0.28, 3.0, 4, Color(0.33, 0.24, 0.17), 0.18)
	var green := Color(0.16, 0.29, 0.15)
	b.cone(Vector3(0, 2.0, 0), 2.6, 4.6, 6, green, 0.0, 0.0)
	b.cone(Vector3(0, 4.4, 0), 2.0, 4.0, 6, green.lightened(0.05), 0.0, 0.5)
	b.cone(Vector3(0, 6.8, 0), 1.3, 3.8, 5, green.lightened(0.1), 0.0, 0.2)
	if Winter.on:                # snow on every tier, thinning out to dark tips of the branches
		_snow_on(b, [[2.0, 6.6], [4.4, 8.4], [6.8, 10.6]], Color(0.13, 0.20, 0.14))
	return b.commit(mat)


## Winter: recolours the corners of a crown, white at the top of each tier ([its foot, its tip]) and `dark` at its foot. The
## trunk (brown) is left alone.
static func _snow_on(b: MeshBatch, tiers: Array, dark: Color) -> void:
	for t in range(0, b.verts.size(), 3):
		if b.cols[t].r > b.cols[t].g:
			continue
		var low := minf(b.verts[t].y, minf(b.verts[t + 1].y, b.verts[t + 2].y))
		for k in range(t, t + 3):
			for e: Array in tiers:
				if absf(low - float(e[0])) < 0.05:
					# uneven from branch to branch
					var a := 0.20 + 0.14 * sin(b.verts[k].x * 5.1 + b.verts[k].z * 3.7)
					b.cols[k] = dark.lerp(Winter.COLOUR, 0.95 if b.verts[k].y > low + 0.5 else a)


## A bare broadleaf tree: three crossed cards with its branches on them (tools/germany/bare_tree.py).
static func _bare_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 3:
		var side := Vector3.RIGHT.rotated(Vector3.UP, PI * k / 3.0) * 3.7
		var c := [[-side, Vector2(0, 1)], [side, Vector2(1, 1)], [side + Vector3(0, 8.9, 0), Vector2(1, 0)], [-side + Vector3(0, 8.9, 0), Vector2(0, 0)]]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(Vector3.UP)
			st.set_uv(c[i][1] if k != 1 else Vector2(1.0 - c[i][1].x, c[i][1].y))
			st.add_vertex(c[i][0])
	var m := st.commit()
	var mat := GermanyGround._mat(BARE_SHADER)
	mat.set_shader_parameter("tree", load(BARE_TREE))
	m.surface_set_material(0, mat)
	return m


const BARE_TREE := "res://textures/germany/bare_tree.png"
const BARE_SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D tree : source_color, filter_linear_mipmap, repeat_disable;

void fragment() {
	vec4 t = texture(tree, UV);
	// twigs are thinner than a pixel far off: take in more of them there, or the crown would vanish
	vec2 texel = fwidth(UV) * 256.0;
	float mip = max(0.0, log2(max(texel.x, texel.y)));
	ALBEDO = t.rgb * COLOR.rgb * 0.75;
	ALPHA = t.a;
	ALPHA_SCISSOR_THRESHOLD = mix(0.50, 0.30, clamp(mip * 0.35, 0.0, 1.0));
	ROUGHNESS = 1.0;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
}
"""


## How far bare trees are drawn: a card tree has 6 triangles, so LOW need not save on them.
static func _bare_range() -> float:
	return NEAR_TREE_RANGE * maxf(0.9, GraphicsQuality.veg_range())


## The far stand-ins in winter. Bare trees can be seen through, so close by, where the trees themselves are drawn, theirs
## shrink to nothing.
static func _far_winter_material() -> ShaderMaterial:
	var mat := GermanyGround._mat(FAR_WINTER_SHADER)
	mat.set_shader_parameter("near_range", _bare_range() - NEAR_PATCH * 0.72)
	return mat


const FAR_WINTER_SHADER := """
shader_type spatial;
render_mode specular_disabled;

uniform float near_range = 300.0;
varying vec3 colour;

void vertex() {
	colour = pow(COLOR.rgb, vec3(2.2));
	if (COLOR.a < 0.5) {                     // light falls through a bare crown: no dark side
		if (distance(MODEL_MATRIX[3].xyz, CAMERA_POSITION_WORLD) < near_range) VERTEX = vec3(0.0);
		NORMAL = normalize(vec3(NORMAL.x * 0.25, 1.0, NORMAL.z * 0.25));
	}
}

void fragment() {
	ALBEDO = colour;
	ROUGHNESS = 1.0;
}
"""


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
	b.snow = false
	var green := Color(0.30, 0.37, 0.18)
	b.blob(Vector3(0, -0.1, 0), 1.0, 1.3, 6, green, 0.4)
	b.blob(Vector3(0.7, -0.1, 0.3), 0.7, 0.9, 5, green.lightened(0.08), 0.4, 0.5)
	if Winter.on:
		for k in b.verts.size():
			b.cols[k] = Color(0.33, 0.28, 0.24).lerp(Winter.COLOUR, smoothstep(0.35, 0.85, b.verts[k].y) * 0.85)
	return b.commit(mat)


func _rock_mesh(mat: Material, grey := Color(0.5, 0.48, 0.44)) -> ArrayMesh:
	var b := MeshBatch.new()
	b.blob(Vector3(0, -0.2, 0), 1.0, 1.4, 5, grey, 0.35, 0.3)
	return b.commit(mat)


## Distant tree: a unit-sized three-sided diamond, scaled per instance; colour comes from the instance.
func _far_mesh_make(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	# six triangles: there are thousands of these in view, and past 330 m nobody sees a trunk
	b.snow = false
	b.blob(Vector3(0, 0.18, 0), 0.5, 0.82, 3, Color.WHITE, 0.3)
	if Winter.on:                # darker below, white at the top
		for k in b.verts.size():
			b.cols[k] = Color.WHITE if b.verts[k].y > 0.9 else Color(0.62, 0.62, 0.62)
	return b.commit(mat)
