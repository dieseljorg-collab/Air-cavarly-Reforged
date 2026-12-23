class_name Horizon
extends MeshInstance3D
## The land beyond the edge of the map, out to about 10 km from the middle: the same mountains
## (Terrain._natural carries on past the edge), in one coarse mesh with no collision, so the
## world doesn't stop at a cliff over the sky's grey ground colour. The map's own terrain
## covers the strip where the two overlap (this one sits a few metres lower there).

const CELL := 160.0
const REACH := 10500.0          # metres from the middle of the map
const OVERLAP := 320.0          # reaches this far in over the map's edge


## `view` colours the desert map's land (its salt flats and dunes run on past the edge).
func build(t: Terrain, view: TerrainView) -> void:
	name = "Horizon"
	var half := t.size * 0.5
	var mid := t.origin + Vector2(half, half)
	var n := int(ceilf(REACH * 2.0 / CELL)) + 1
	var x0 := mid.x - REACH
	var z0 := mid.y - REACH
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	var norms := PackedVector3Array()
	verts.resize(n * n)
	cols.resize(n * n)
	norms.resize(n * n)
	var inside := half - OVERLAP
	var keep := PackedByteArray()
	keep.resize(n * n)
	for j in n:
		for i in n:
			var x := x0 + i * CELL
			var z := z0 + j * CELL
			var out := maxf(absf(x - mid.x), absf(z - mid.y)) - half   # > 0 beyond the edge
			var h := t._river(x, z, t._natural(x, z))
			if out < 0.0:
				h -= 4.0                                   # under the map's own ground
			verts[j * n + i] = Vector3(x, h, z)
			keep[j * n + i] = 1 if maxf(absf(x - mid.x), absf(z - mid.y)) > inside else 0
	for j in n:
		for i in n:
			var a := verts[j * n + clampi(i - 1, 0, n - 1)]
			var b := verts[j * n + clampi(i + 1, 0, n - 1)]
			var c := verts[clampi(j - 1, 0, n - 1) * n + i]
			var d := verts[clampi(j + 1, 0, n - 1) * n + i]
			var nrm := (d - c).cross(b - a).normalized()
			if nrm.y < 0.0:
				nrm = -nrm
			norms[j * n + i] = nrm
			var v := verts[j * n + i]
			cols[j * n + i] = view._desert_color(v.x, v.z, v.y, nrm.y, PackedInt32Array()) if t.desert else _color(v.y, nrm.y)
	var idx := PackedInt32Array()
	for j in n - 1:
		for i in n - 1:
			var a := j * n + i
			if keep[a] == 0 and keep[a + 1] == 0 and keep[a + n] == 0 and keep[a + n + 1] == 0:
				continue
			idx.append_array([a, a + 1, a + n, a + 1, a + n + 1, a + n])
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.metallic_specular = 0.1
	m.surface_set_material(0, mat)
	mesh = m
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF


static func _color(h: float, up: float) -> Color:
	var c := Color(0.55, 0.49, 0.32).lerp(Color(0.52, 0.47, 0.38), smoothstep(60.0, 220.0, h))
	c = c.lerp(Color(0.46, 0.42, 0.37), 1.0 - smoothstep(0.7, 0.85, up))
	c = c.lerp(Color(0.56, 0.55, 0.54), smoothstep(230.0, 350.0, h) * 0.75)
	if h > 370.0:
		c = c.lerp(Color(0.92, 0.93, 0.96), smoothstep(370.0, 440.0, h) * smoothstep(0.5, 0.75, up))
	return c
