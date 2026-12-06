class_name Vegetation
extends Node3D
## Trees, bushes and rocks as MultiMeshes (one draw call per kind per patch of ground).
## Close by: full low-poly pines, broadleaf trees, bushes and rocks in 256 m patches that are
## hidden past a few hundred metres. Far away: one 8-triangle stand-in per tree in big patches,
## which also fills in under the near trees (it is smaller, so it stays hidden inside them).
## Pines grow on the hills, broadleaf trees along the river and in the lowlands, and nothing
## grows on roads, in the base, villages, positions, landing zones or the squad's field.

const NEAR_PATCH := 384.0
const FAR_PATCH := 768.0
const NEAR_TREE_RANGE := 600.0              # to the patch centre, so trees go out to ~330-600 m
const BUSH_RANGE := 380.0
const ROCK_RANGE := 650.0
const FAR_TREE_RANGE := 3200.0
const MAX_RADIUS := 2850.0

var terrain: Terrain
var tree_count := 0
var bush_count := 0
var rock_count := 0

var _road_mask := PackedByteArray()      # 1 where a road is within 9 m, 8 m cells
var _mask_n := 0
var _mask_cell := 8.0


func build(t: Terrain, clearings: Array, open_rects: Array[Rect2] = []) -> void:
	terrain = t
	_rasterize_roads()
	var forest := FastNoiseLite.new()
	forest.seed = 31
	forest.frequency = 1.0 / 420.0
	forest.fractal_octaves = 3
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	# near patches: kind -> patch key -> Array of [Transform3D, Color]
	var near := {"pine": {}, "broad": {}, "bush": {}, "rock": {}}
	var far := {}
	var step := 13.0
	var half := MAX_RADIUS
	var z := -half
	while z < half:
		var x := -half
		while x < half:
			var px := x + rng.randf_range(0.0, step)
			var pz := z + rng.randf_range(0.0, step)
			x += step
			var r := Vector2(px, pz).length()
			if r > MAX_RADIUS:
				continue
			var f := forest.get_noise_2d(px, pz)
			var roll := rng.randf()
			var h := t.height(px, pz)
			if h < Terrain.WATER_LEVEL + 0.8:
				continue
			# what could grow here
			var river_d := t.distance_to_river(Vector2(px, pz), 400.0)
			var tree_p := smoothstep(0.02, 0.35, f) * 0.85
			tree_p += (1.0 - smoothstep(40.0, 160.0, river_d)) * 0.35      # gallery woods on the river
			tree_p *= 1.0 - smoothstep(330.0, 420.0, h)                   # tree line
			tree_p *= lerpf(0.35, 1.0, smoothstep(250.0, 700.0, r))        # open country round the base
			var bush_p := 0.07 + 0.12 * smoothstep(-0.3, 0.2, f)
			var rock_p := 0.012
			var kind := ""
			if roll < tree_p:
				kind = "tree"
			elif roll < tree_p + bush_p:
				kind = "bush"
			elif roll < tree_p + bush_p + rock_p:
				kind = "rock"
			if kind == "":
				continue
			var nrm := t.normal(px, pz)
			if kind == "tree" and nrm.y < 0.8:
				kind = "rock" if rng.randf() < 0.3 else ""
			elif kind == "bush" and nrm.y < 0.72:
				kind = ""
			if kind == "":
				continue
			if _on_road(px, pz) or _in_clearing(Vector2(px, pz), clearings, kind == "rock" or kind == "bush"):
				continue
			var in_field := false
			for rc in open_rects:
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
					var s := rng.randf_range(0.75, 1.35)
					var tint := Color(rng.randf_range(0.85, 1.1), rng.randf_range(0.88, 1.08), rng.randf_range(0.8, 1.0))
					var xf := Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s * rng.randf_range(0.9, 1.15), s)), Vector3(px, h - 0.3, pz))
					_add(near["pine" if pine else "broad"], nk, xf, tint)
					var fk := Vector2i(int(floor(px / FAR_PATCH)), int(floor(pz / FAR_PATCH)))
					var fs := Vector3(s * (2.3 if pine else 3.4), s * (10.0 if pine else 8.0), s * (2.3 if pine else 3.4))
					var fcol := Color(0.17, 0.27, 0.14) if pine else Color(0.24, 0.33, 0.15)
					_add(far, fk, Transform3D(Basis(Vector3.UP, yaw).scaled(fs), Vector3(px, h - 0.3, pz)), fcol * Color(tint.r, tint.g, tint.b))
					tree_count += 1
				"bush":
					var s := rng.randf_range(0.6, 1.5)
					var tint := Color(rng.randf_range(0.8, 1.15), rng.randf_range(0.85, 1.1), rng.randf_range(0.75, 1.0))
					_add(near["bush"], nk, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3(s, s * 0.8, s)), Vector3(px, h - 0.15, pz)), tint)
					bush_count += 1
				"rock":
					var s := rng.randf_range(0.6, 2.6)
					var tilt := Basis(Vector3(rng.randf() - 0.5, 0, rng.randf() - 0.5).normalized(), rng.randf_range(0.0, 0.35))
					var tint := Color.WHITE * rng.randf_range(0.8, 1.1)
					_add(near["rock"], nk, Transform3D(tilt * Basis(Vector3.UP, yaw).scaled(Vector3(s * rng.randf_range(0.8, 1.6), s * rng.randf_range(0.5, 0.9), s)), Vector3(px, h - 0.4 * s, pz)), tint)
					rock_count += 1
		z += step
	var mat := MeshBatch.vertex_color_material(1.0)
	var meshes := {"pine": _pine_mesh(mat), "broad": _broad_mesh(mat), "bush": _bush_mesh(mat), "rock": _rock_mesh(mat)}
	var ranges := {"pine": NEAR_TREE_RANGE, "broad": NEAR_TREE_RANGE, "bush": BUSH_RANGE, "rock": ROCK_RANGE}
	for kind in near:
		for key in near[kind]:
			var mmi := _multimesh(meshes[kind], near[kind][key])
			mmi.visibility_range_end = ranges[kind]
			mmi.visibility_range_end_margin = 30.0
			mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if kind != "bush" \
					else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mmi)
	var far_mesh := _far_mesh(mat)
	for key in far:
		var mmi := _multimesh(far_mesh, far[key])
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = FAR_TREE_RANGE
		add_child(mmi)


func _add(group: Dictionary, key: Vector2i, xf: Transform3D, col: Color) -> void:
	if not group.has(key):
		group[key] = []
	group[key].append([xf, col])


func _multimesh(mesh: Mesh, items: Array) -> MultiMeshInstance3D:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = mesh
	mm.instance_count = items.size()
	for i in items.size():
		mm.set_instance_transform(i, items[i][0])
		mm.set_instance_color(i, items[i][1])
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


func _bush_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	var green := Color(0.30, 0.37, 0.18)
	b.blob(Vector3(0, -0.1, 0), 1.0, 1.3, 6, green, 0.4)
	b.blob(Vector3(0.7, -0.1, 0.3), 0.7, 0.9, 5, green.lightened(0.08), 0.4, 0.5)
	return b.commit(mat)


func _rock_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	var grey := Color(0.5, 0.48, 0.44)
	b.blob(Vector3(0, -0.2, 0), 1.0, 1.4, 5, grey, 0.35, 0.3)
	return b.commit(mat)


## Distant tree: a unit-sized diamond, scaled per instance; colour comes from the instance.
func _far_mesh(mat: Material) -> ArrayMesh:
	var b := MeshBatch.new()
	b.cone(Vector3.ZERO, 0.08, 0.3, 3, Color(0.35, 0.27, 0.19), 0.05)
	b.blob(Vector3(0, 0.22, 0), 0.5, 0.78, 4, Color.WHITE, 0.3)
	return b.commit(mat)
