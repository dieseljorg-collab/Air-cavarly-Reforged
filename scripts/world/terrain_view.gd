class_name TerrainView
extends Node3D
## Draws a Terrain, section by section (768 m squares), in three levels of detail: full detail
## near the camera, every other grid point further out, and a coarse 96 m grid for the rest of
## the map. The near levels carry the dirt roads and their bridges. Colours come from height,
## slope, the river banks and the built-up areas, stored per vertex, times a small noise texture
## for grain.
##
## The meshes are made by MapStreamer as the camera moves (on a worker thread: the *_arrays
## functions only read their arguments), and installed here on the main thread.

const CHUNK_CELLS := Terrain.SECTION_CELLS
const LOD_STEPS := [1, 2, 8]
const SKIRT := 10.0                        # metres the chunk edges hang down, hides LOD cracks

var terrain: Terrain
var _mat: StandardMaterial3D
var _road_mat: StandardMaterial3D
var _dry := FastNoiseLite.new()
var _patch := FastNoiseLite.new()
## Villages for the irrigated land round them: (x, z, built-up radius).
var _villages: Array[Vector3] = []
## section index -> PackedInt32Array of road samples that start in it (road << 16 | sample)
var _road_items: Array = []
## section index -> PackedInt32Array of zone indices near it (packed-earth colouring)
var _built_near: Array = []
## Vector3i(sx, sz, lod) -> MeshInstance3D
var meshes := {}


func setup(t: Terrain) -> void:
	terrain = t
	_make_material()
	_road_mat = MeshBatch.vertex_color_material(0.95, true)
	_dry.seed = 77
	_dry.frequency = 1.0 / 350.0
	_dry.fractal_octaves = 3
	_patch.seed = 91
	_patch.frequency = 1.0 / 60.0
	_patch.fractal_octaves = 2
	_villages.clear()
	for v in MapLayout.VILLAGES:
		_villages.append(Vector3(v["center"].x, v["center"].y, float(v["radius"])))
	var count := t.sections * t.sections
	_road_items.clear()
	_built_near.clear()
	for k in count:
		_road_items.append(PackedInt32Array())
		_built_near.append(PackedInt32Array())
	for r in t.roads.size():
		var road: PackedVector2Array = t.roads[r]
		for j in road.size():
			var s := t.section_of(road[j].x, road[j].y)
			var k := s.y * t.sections + s.x
			var items: PackedInt32Array = _road_items[k]
			items.append((r << 16) | j)
			_road_items[k] = items
	for zi in t.zones.size():
		var zn: Dictionary = t.zones[zi]
		for k in t._sections_touching(zn["center"], float(zn["inner"]) + 40.0):
			var zl: PackedInt32Array = _built_near[k]
			zl.append(zi)
			_built_near[k] = zl
	_build_water()


func _make_material() -> void:
	_mat = StandardMaterial3D.new()
	_mat.vertex_color_use_as_albedo = true
	_mat.vertex_color_is_srgb = true
	_mat.roughness = 1.0
	_mat.metallic_specular = 0.15
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	var nz := FastNoiseLite.new()
	nz.frequency = 0.03
	nz.fractal_octaves = 3
	tex.noise = nz
	var ramp := Gradient.new()
	ramp.set_color(0, Color(0.72, 0.72, 0.72))
	ramp.set_color(1, Color(1.08, 1.08, 1.08))
	tex.color_ramp = ramp
	_mat.albedo_texture = tex
	_mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC


# --- installing (main thread) --------------------------------------------------------------
func install(key: Vector3i, data: Dictionary) -> void:
	if meshes.has(key):
		return
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data["terrain"])
	m.surface_set_material(0, _mat)
	if data.has("road"):
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data["road"])
		m.surface_set_material(1, _road_mat)
	var mi := MeshInstance3D.new()
	mi.name = "Chunk_%d_%d_%d" % [key.x, key.y, key.z]
	mi.mesh = m
	# the far levels never get close enough to cast a shadow worth drawing
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if key.z == 0 \
			else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	meshes[key] = mi


func unload(key: Vector3i) -> void:
	if meshes.has(key):
		meshes[key].queue_free()
		meshes.erase(key)


## Show the level `want` of section s if it is there, else the nearest level that is.
func show_level(s: Vector2i, want: int) -> int:
	var shown := -1
	for d in [0, -1, 1, -2, 2]:
		var lod: int = want + d
		if lod >= 0 and lod < LOD_STEPS.size() and meshes.has(Vector3i(s.x, s.y, lod)):
			shown = lod
			break
	for lod in LOD_STEPS.size():
		var key := Vector3i(s.x, s.y, lod)
		if meshes.has(key):
			meshes[key].visible = lod == shown
	return shown


# --- making (any thread) -------------------------------------------------------------------
## Mesh arrays for section s at level lod. Levels 0 and 1 read heights from `store` (a
## Terrain.snapshot() that holds the section and its neighbours); level 2 samples the ground
## itself, so the whole map has a horizon long before its heights are made.
func chunk_arrays(store: Array, s: Vector2i, lod: int) -> Dictionary:
	var t := terrain
	var step: int = LOD_STEPS[lod]
	var cells := CHUNK_CELLS / step
	var row := cells + 1
	var gx0 := s.x * CHUNK_CELLS
	var gz0 := s.y * CHUNK_CELLS
	# heights on a grid one step wider all round, for the normals
	var hw := row + 2
	var hs := PackedFloat32Array()
	hs.resize(hw * hw)
	for j in hw:
		for i in hw:
			var ix := gx0 + (i - 1) * step
			var iz := gz0 + (j - 1) * step
			if lod == 2:
				hs[j * hw + i] = t.point_height(t.origin.x + clampi(ix, 0, t.n - 1) * t.cell, t.origin.y + clampi(iz, 0, t.n - 1) * t.cell)
			else:
				hs[j * hw + i] = t.grid_height_in(store, ix, iz)
	var zl: PackedInt32Array = _built_near[s.y * t.sections + s.x]
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in row:
		for i in row:
			var ix := gx0 + i * step
			var iz := gz0 + j * step
			var h := hs[(j + 1) * hw + i + 1]
			var p := Vector3(t.origin.x + ix * t.cell, h, t.origin.y + iz * t.cell)
			verts.append(p)
			var hx := hs[(j + 1) * hw + i + 2] - hs[(j + 1) * hw + i]
			var hz := hs[(j + 2) * hw + i + 1] - hs[j * hw + i + 1]
			var nrm := Vector3(-hx, 2.0 * step * t.cell, -hz).normalized()
			norms.append(nrm)
			cols.append(_color(p.x, p.z, h, nrm.y, zl))
			uvs.append(Vector2(p.x, p.z) / 24.0)
	for j in cells:
		for i in cells:
			var a := j * row + i
			# clockwise seen from above
			idx.append_array([a, a + 1, a + row, a + 1, a + row + 1, a + row])
	# skirts round the edge
	var edge := []
	for i in row: edge.append(i)
	for j in range(1, row): edge.append(j * row + cells)
	for i in range(cells - 1, -1, -1): edge.append(cells * row + i)
	for j in range(cells - 1, -1, -1): edge.append(j * row)
	var base := verts.size()
	for k in edge.size():
		var v: int = edge[k]
		verts.append(verts[v] - Vector3(0, SKIRT, 0))
		norms.append(norms[v])
		cols.append(cols[v])
		uvs.append(uvs[v])
	for k in edge.size() - 1:
		var a: int = edge[k]
		var b: int = edge[k + 1]
		var a2 := base + k
		var b2 := base + k + 1
		idx.append_array([a, a2, b, b, a2, b2, a, b, a2, b, b2, a2])   # both sides, cheap
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var out := {"terrain": arr}
	if lod < 2:
		var road := _road_arrays(store, s)
		if not road.is_empty():
			out["road"] = road
	return out


## The colour of the ground at one point. Afghan-style: dry ochre hills and stony steppe;
## a green, field-patched belt along the river and round the villages (irrigated); scree and
## banded rock on the steep slopes, grey rock high up, snow on the peaks.
func _color(x: float, z: float, h: float, up: float, zl: PackedInt32Array) -> Color:
	var grass := Color(0.30, 0.40, 0.17)
	var lush := Color(0.22, 0.36, 0.12)
	var grass_dry := Color(0.55, 0.49, 0.30)
	var steppe := Color(0.63, 0.55, 0.38)
	var dirt := Color(0.50, 0.42, 0.30)
	var scree := Color(0.58, 0.52, 0.43)
	var rock := Color(0.45, 0.41, 0.36)
	var rock_red := Color(0.52, 0.40, 0.31)
	var high_rock := Color(0.55, 0.54, 0.53)
	var snow := Color(0.92, 0.93, 0.96)
	var sand := Color(0.60, 0.55, 0.43)
	var mud := Color(0.32, 0.29, 0.22)
	var d := _dry.get_noise_2d(x, z) * 0.5 + 0.5
	var fine := _patch.get_noise_2d(x, z)
	# how much water the ground gets: the river's floodplain, the villages' irrigated fields,
	# the valley floors
	var wet := 0.0
	if terrain.has_river:
		wet = 1.0 - smoothstep(70.0, 420.0, absf(z - Terrain.river_z(x)))
	var near_village := 0.0
	for v: Vector3 in _villages:
		var dv := Vector2(x - v.x, z - v.y).length()
		near_village = maxf(near_village, 1.0 - smoothstep(v.z + 30.0, v.z + 300.0 + 80.0 * d, dv))
	wet = maxf(wet, near_village * 0.95)
	wet *= smoothstep(0.86, 0.95, up)                       # not on the slopes
	var floor_green := (1.0 - smoothstep(20.0, 110.0, h)) * 0.5   # valley floors: greener grass
	# dry land: steppe low down, browner grass on the hills, patchy
	var c := grass.lerp(grass_dry, clampf(d * 1.2 - 0.05 + h / 380.0 - floor_green, 0.0, 1.0))
	c = c.lerp(steppe, clampf((d - 0.45) * 1.6 + fine * 0.25 - floor_green, 0.0, 0.7))
	# irrigated fields: a patchwork of greens, ripe wheat and ploughed earth
	if wet > 0.05:
		var fx := floori((x + z * 0.35) / 46.0)
		var fz := floori((z - x * 0.35) / 30.0)
		var hsh := absi((fx * 73856093) ^ (fz * 19349663)) % 7
		var field: Color = [lush, grass, lush.lerp(grass, 0.5), Color(0.62, 0.55, 0.26), Color(0.45, 0.36, 0.24),
			Color(0.33, 0.44, 0.16), lush][hsh]
		c = c.lerp(field, smoothstep(0.05, 0.6, wet))
	# packed earth in the base, villages and landing zones
	for k in zl:
		var zn: Dictionary = terrain.zones[k]
		var inner: float = zn["inner"]
		var dist := Vector2(x, z).distance_to(zn["center"])
		if dist < inner + 30.0:
			c = c.lerp(dirt, (1.0 - smoothstep(inner * 0.6, inner + 30.0, dist)) * 0.75)
	# river banks: sand and gravel, mud at the water line
	if h < Terrain.WATER_LEVEL + 3.5:
		c = c.lerp(sand, 1.0 - smoothstep(Terrain.WATER_LEVEL + 1.0, Terrain.WATER_LEVEL + 3.5, h))
	if h < Terrain.WATER_LEVEL + 0.5:
		c = mud
	# scree under the steep slopes, banded rock on them, grey rock high up, snow on the peaks
	c = c.lerp(scree, (1.0 - smoothstep(0.8, 0.9, up)) * 0.6)
	var band := 0.5 + 0.5 * sin(h * 0.11 + fine * 2.5)
	var cliff := rock.lerp(rock_red, band * 0.7 * (1.0 - smoothstep(200.0, 330.0, h)))
	c = c.lerp(cliff, 1.0 - smoothstep(0.70, 0.84, up))
	c = c.lerp(high_rock, smoothstep(230.0, 350.0, h) * 0.75)
	if h > 370.0:
		c = c.lerp(snow, smoothstep(370.0, 430.0, h + d * 40.0) * smoothstep(0.55, 0.78, up))
	return c


# --- water --------------------------------------------------------------------------------
func _build_water() -> void:
	if not terrain.has_river:
		return
	var verts := PackedVector3Array()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	var half := terrain.size * 0.5
	var x := -half
	var y := Terrain.WATER_LEVEL
	while x <= half:
		var zc := Terrain.river_z(x)
		verts.append(Vector3(x, y, zc - 60.0))
		verts.append(Vector3(x, y, zc + 60.0))
		uvs.append(Vector2(x, zc - 60.0))
		uvs.append(Vector2(x, zc + 60.0))
		x += 24.0
	for k in verts.size() / 2 - 1:
		var a := k * 2
		idx.append_array([a, a + 2, a + 1, a + 2, a + 3, a + 1])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var sh := Shader.new()
	sh.code = WATER_SHADER
	var mat := ShaderMaterial.new()
	mat.shader = sh
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "River"
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)


const WATER_SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;

varying vec2 wpos;

void vertex() {
	wpos = UV;
}

void fragment() {
	float t = TIME * 0.6;
	vec2 p = wpos * 0.35;
	float w1 = sin(p.x * 1.3 + t * 1.7) * cos(p.y * 0.9 - t);
	float w2 = sin(p.x * 0.4 - p.y * 1.7 + t * 2.3);
	vec3 n = normalize(vec3(w1 * 0.08 + w2 * 0.05, 1.0, w2 * 0.06 - w1 * 0.04));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	vec3 deep = vec3(0.035, 0.075, 0.07);
	vec3 sky = vec3(0.32, 0.42, 0.48);
	ALBEDO = mix(deep, sky, fres * 0.6);
	ROUGHNESS = 0.08;
	METALLIC = 0.0;
	SPECULAR = 0.6;
}
"""


# --- roads and bridges -------------------------------------------------------------------
## The road strips (and bridges) for the samples that start in section s, as mesh arrays.
func _road_arrays(store: Array, s: Vector2i) -> Array:
	var items: PackedInt32Array = _road_items[s.y * terrain.sections + s.x]
	if items.is_empty():
		return []
	var batch := MeshBatch.new()
	var road_col := Color(0.47, 0.40, 0.30)
	var rut_col := Color(0.40, 0.34, 0.25)
	var deck_y := Terrain.WATER_LEVEL + 3.2
	for it in items:
		var road: PackedVector2Array = terrain.roads[it >> 16]
		var j := it & 0xFFFF
		var p := road[j]
		var dir := (road[mini(j + 1, road.size() - 1)] - road[maxi(j - 1, 0)]).normalized()
		var on_bridge := terrain.distance_to_river(p) < 45.0
		if j > 0:
			var lr := _road_edge(store, road, j, deck_y)
			var plr := _road_edge(store, road, j - 1, deck_y)
			batch.quad(plr[1], plr[0], lr[0], lr[1], road_col if j % 2 == 0 else rut_col.lerp(road_col, 0.6))
		if on_bridge and j % 2 == 0:
			var c := Vector3(p.x, deck_y, p.y)
			var yaw := atan2(-dir.x, -dir.y)
			batch.box_rotated(c - Vector3(0, 0.5, 0), Vector3(7.0, 0.5, 8.5), yaw, Color(0.36, 0.33, 0.3))
			var off := Basis(Vector3.UP, yaw) * Vector3(3.4, 0, 0)
			batch.box_rotated(c + off, Vector3(0.25, 1.0, 8.5), yaw, Color(0.3, 0.27, 0.24))
			batch.box_rotated(c - off, Vector3(0.25, 1.0, 8.5), yaw, Color(0.3, 0.27, 0.24))
			var gh := terrain.height_in(store, p.x, p.y)
			if gh < deck_y - 2.0:
				var g := gh - 2.0
				batch.box(Vector3(p.x, g, p.y), Vector3(1.2, deck_y - g - 0.5, 1.2), Color(0.38, 0.36, 0.33))
	if batch.is_empty():
		return []
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = batch.verts
	arr[Mesh.ARRAY_NORMAL] = batch.norms
	arr[Mesh.ARRAY_COLOR] = batch.cols
	return arr


## Left and right edge of the road at sample j.
func _road_edge(store: Array, road: PackedVector2Array, j: int, deck_y: float) -> Array:
	var p := road[j]
	var dir := (road[mini(j + 1, road.size() - 1)] - road[maxi(j - 1, 0)]).normalized()
	var side := Vector2(-dir.y, dir.x) * 2.9
	var l2 := p + side
	var r2 := p - side
	var yl := terrain.height_in(store, l2.x, l2.y) + 0.3
	var yr := terrain.height_in(store, r2.x, r2.y) + 0.3
	if terrain.distance_to_river(p) < 45.0:
		yl = maxf(yl, deck_y)
		yr = maxf(yr, deck_y)
	return [Vector3(l2.x, yl, l2.y), Vector3(r2.x, yr, r2.y)]
