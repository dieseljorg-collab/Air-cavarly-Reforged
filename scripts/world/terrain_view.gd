class_name TerrainView
extends Node3D
## Draws a Terrain: square chunks in three levels of detail (switched by distance with
## visibility ranges, so far hills cost a few triangles each), the river, the dirt roads and
## their bridges. Colours come from height, slope, the river banks and the built-up areas,
## stored per vertex, times a small noise texture for grain.

const CHUNK_CELLS := 64                    # grid cells along a chunk edge (768 m)
## [step, begin, end]: ranges are to the chunk's centre, so they include half a chunk diagonal.
const LODS := [[1, 0.0, 1150.0], [2, 1150.0, 2300.0], [8, 2300.0, 0.0]]
const SKIRT := 10.0                        # metres the chunk edges hang down, hides LOD cracks

var terrain: Terrain
var _colors := PackedColorArray()
var _mat: StandardMaterial3D


func build(t: Terrain) -> void:
	terrain = t
	_make_material()
	_compute_colors()
	var chunks := (t.n - 1) / CHUNK_CELLS
	for cz in chunks:
		for cx in chunks:
			for lod in LODS:
				var mi := MeshInstance3D.new()
				mi.mesh = _chunk_mesh(cx * CHUNK_CELLS, cz * CHUNK_CELLS, int(lod[0]))
				mi.visibility_range_begin = lod[1]
				mi.visibility_range_end = lod[2]
				# the far levels never get close enough to cast a shadow worth drawing
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if int(lod[0]) == 1 \
						else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
				add_child(mi)
	_build_water()
	_build_roads()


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


## One colour per grid point.
func _compute_colors() -> void:
	var t := terrain
	var n := t.n
	_colors.resize(n * n)
	var dry := FastNoiseLite.new()
	dry.seed = 77
	dry.frequency = 1.0 / 350.0
	dry.fractal_octaves = 3
	var grass := Color(0.29, 0.38, 0.17)
	var grass_dry := Color(0.50, 0.46, 0.28)
	var dirt := Color(0.50, 0.42, 0.30)
	var rock := Color(0.44, 0.41, 0.37)
	var high_rock := Color(0.56, 0.54, 0.52)
	var snow := Color(0.92, 0.93, 0.96)
	var sand := Color(0.56, 0.51, 0.40)
	var mud := Color(0.32, 0.29, 0.22)
	var built := []
	for zn in t.zones:
		built.append([zn["center"], float(zn["inner"])])
	for iz in n:
		var z := t.origin.y + iz * t.cell
		for ix in n:
			var x := t.origin.x + ix * t.cell
			var h := t.heights[iz * n + ix]
			var hx := t.grid_height(ix + 1, iz) - t.grid_height(ix - 1, iz)
			var hz := t.grid_height(ix, iz + 1) - t.grid_height(ix, iz - 1)
			var up := 2.0 * t.cell / sqrt(hx * hx + hz * hz + 4.0 * t.cell * t.cell)   # normal.y
			var d := dry.get_noise_2d(x, z) * 0.5 + 0.5
			var c := grass.lerp(grass_dry, clampf(d * 1.3 - 0.15 + h / 400.0, 0.0, 1.0))
			# packed earth in the base, villages and landing zones
			for b in built:
				var dist := Vector2(x, z).distance_to(b[0])
				if dist < float(b[1]) + 30.0:
					c = c.lerp(dirt, (1.0 - smoothstep(float(b[1]) * 0.6, float(b[1]) + 30.0, dist)) * 0.75)
			# river banks: sand, mud at the water line
			if h < Terrain.WATER_LEVEL + 3.5:
				c = c.lerp(sand, 1.0 - smoothstep(Terrain.WATER_LEVEL + 1.0, Terrain.WATER_LEVEL + 3.5, h))
			if h < Terrain.WATER_LEVEL + 0.5:
				c = mud
			# bare rock on steep ground and high up, snow on the peaks
			c = c.lerp(rock, 1.0 - smoothstep(0.72, 0.86, up))
			c = c.lerp(high_rock, smoothstep(220.0, 340.0, h) * 0.8)
			if h > 380.0:
				c = c.lerp(snow, smoothstep(380.0, 430.0, h + d * 30.0) * smoothstep(0.6, 0.8, up))
			_colors[iz * n + ix] = c


func _chunk_mesh(gx0: int, gz0: int, step: int) -> ArrayMesh:
	var t := terrain
	var cells := CHUNK_CELLS / step
	var row := cells + 1
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	var uvs := PackedVector2Array()
	var idx := PackedInt32Array()
	for j in row:
		for i in row:
			var ix := gx0 + i * step
			var iz := gz0 + j * step
			var p := Vector3(t.origin.x + ix * t.cell, t.heights[iz * t.n + ix], t.origin.y + iz * t.cell)
			verts.append(p)
			var e := step
			var hx := t.grid_height(ix + e, iz) - t.grid_height(ix - e, iz)
			var hz := t.grid_height(ix, iz + e) - t.grid_height(ix, iz - e)
			norms.append(Vector3(-hx, 2.0 * e * t.cell, -hz).normalized())
			cols.append(_colors[iz * t.n + ix])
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
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, _mat)
	return m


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
func _build_roads() -> void:
	var batch := MeshBatch.new()
	var road_col := Color(0.47, 0.40, 0.30)
	var rut_col := Color(0.40, 0.34, 0.25)
	var deck_y := Terrain.WATER_LEVEL + 3.2
	for road: PackedVector2Array in terrain.roads:
		var prev_l := Vector3.INF
		var prev_r := Vector3.INF
		for j in road.size():
			var p := road[j]
			var dir := (road[mini(j + 1, road.size() - 1)] - road[maxi(j - 1, 0)]).normalized()
			var side := Vector2(-dir.y, dir.x) * 2.9
			var on_bridge := terrain.distance_to_river(p) < 45.0
			var l2 := p + side
			var r2 := p - side
			var yl := terrain.height(l2.x, l2.y) + 0.3
			var yr := terrain.height(r2.x, r2.y) + 0.3
			if on_bridge:
				yl = maxf(yl, deck_y)
				yr = maxf(yr, deck_y)
			var l := Vector3(l2.x, yl, l2.y)
			var r := Vector3(r2.x, yr, r2.y)
			if prev_l != Vector3.INF:
				batch.quad(prev_r, prev_l, l, r, road_col if j % 2 == 0 else rut_col.lerp(road_col, 0.6))
			prev_l = l
			prev_r = r
			if on_bridge and j % 2 == 0:
				var c := Vector3(p.x, deck_y, p.y)
				var yaw := atan2(-dir.x, -dir.y)
				batch.box_rotated(c - Vector3(0, 0.5, 0), Vector3(7.0, 0.5, 8.5), yaw, Color(0.36, 0.33, 0.3))
				var off := Basis(Vector3.UP, yaw) * Vector3(3.4, 0, 0)
				batch.box_rotated(c + off, Vector3(0.25, 1.0, 8.5), yaw, Color(0.3, 0.27, 0.24))
				batch.box_rotated(c - off, Vector3(0.25, 1.0, 8.5), yaw, Color(0.3, 0.27, 0.24))
				if terrain.height(p.x, p.y) < deck_y - 2.0:
					var g := terrain.height(p.x, p.y) - 2.0
					batch.box(Vector3(p.x, g, p.y), Vector3(1.2, deck_y - g - 0.5, 1.2), Color(0.38, 0.36, 0.33))
	var mi := MeshInstance3D.new()
	mi.name = "Roads"
	mi.mesh = batch.commit(MeshBatch.vertex_color_material(0.95, true))
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
