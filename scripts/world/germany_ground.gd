class_name GermanyGround
extends RefCounted
## Draws the Germany map's ground for TerrainView: every level of detail wears one picture of the
## whole land from above (textures/germany/ground.webp: fields, woods, towns, roads), so the
## patchwork reaches the horizon; near the camera a grain and plough lines are added. Roads,
## rivers, bridges, the border's fences and patrol road are strips over it.
##
## The *_arrays functions run on MapStreamer's worker thread and only read their arguments.

const PICTURE := "res://textures/germany/ground.webp"
## Close-up detail, repeating (tools/germany/surfaces.py): stones, cracks, gravel; and grass, soil, stubble.
const SURFACE := "res://textures/germany/surface.png"
const TURF := "res://textures/germany/turf.png"
## Far ground: blocks of 4 x 4 sections, 96 m apart, on past the edge of the map.
const BLOCK := 4
const BLOCK_SIZE := 3072.0
const CANOPY := 15.0                 # far woods are drawn this much above the ground
const SKIRT := 14.0

var terrain: Terrain
var data: GermanyData
var ground_mat: ShaderMaterial
var road_mat: ShaderMaterial
var river_mat: ShaderMaterial
var fence_mat: ShaderMaterial
var solid_mat: StandardMaterial3D


func _init(t: Terrain) -> void:
	terrain = t
	data = t.germany
	# LOW leaves out the close-up detail: two picture look-ups less for every pixel of ground
	ground_mat = _mat(GROUND_SHADER if GraphicsQuality.current == "low" else GROUND_SHADER.replace("//FINE", "#define FINE"))
	ground_mat.set_shader_parameter("picture", load(PICTURE))
	ground_mat.set_shader_parameter("map_origin", data.origin)
	ground_mat.set_shader_parameter("map_size", data.size)
	var tex := NoiseTexture2D.new()
	tex.width = 256
	tex.height = 256
	tex.seamless = true
	tex.generate_mipmaps = true
	var nz := FastNoiseLite.new()
	nz.frequency = 0.03
	nz.fractal_octaves = 4
	tex.noise = nz
	ground_mat.set_shader_parameter("grain", tex)
	var turf: Texture2D = load(TURF)
	ground_mat.set_shader_parameter("turf", turf)
	road_mat = _mat(GermanyRoads.SHADER)
	road_mat.set_shader_parameter("surface", load(SURFACE))
	road_mat.render_priority = -20           # under everything else that is see-through
	river_mat = _mat(RIVER_SHADER)
	fence_mat = _mat(FENCE_SHADER)
	solid_mat = MeshBatch.vertex_color_material(0.95, true)


static func _mat(code: String) -> ShaderMaterial:
	var sh := Shader.new()
	sh.code = Winter.shader(code)
	var m := ShaderMaterial.new()
	m.shader = sh
	return m


## Roughly the ground's colour at (x, z), for grass tufts and dust (the picture itself is only on the GPU).
func colour_at(x: float, z: float) -> Color:
	match data.cover_at(x, z):
		GermanyData.Cover.CONIFER: return Color(0.20, 0.26, 0.14)
		GermanyData.Cover.BROAD: return Color(0.30, 0.31, 0.15)
		GermanyData.Cover.BARE, GermanyData.Cover.TOWN: return Color(0.42, 0.46, 0.27)
	return Color(0.36, 0.45, 0.20)


# --- ground --------------------------------------------------------------------------------
## Section `s` at level `lod` (0: 12 m, 1: 24 m, 2: 96 m from the coarse grid).
func section_arrays(store: Array, s: Vector2i, lod: int) -> Dictionary:
	var t := terrain
	var cells: int = GermanyData.CELLS / int(TerrainView.LOD_STEPS[lod])
	var w := t.cell * GermanyData.CELLS
	var at := t.origin + Vector2(s) * w
	var out := {}
	if lod == 2:
		out["terrain"] = _patch(at, cells, w / cells, [])
		return out
	out["terrain"] = _patch(at, cells, w / cells, store)
	_lines(out, store, s, lod)
	return out


## A far block: `b` counts 3 km squares from the map's corner (-2 .. past the end: the land beyond).
func block_arrays(b: Vector2i) -> Array:
	return _patch(terrain.origin + Vector2(b) * BLOCK_SIZE, 32, 96.0, [])


## A square of ground with skirts. `store` empty: heights from the coarse grid, woods raised.
func _patch(at: Vector2, cells: int, step: float, store: Array) -> Array:
	var row := cells + 1
	var hw := row + 2
	var hs := PackedFloat32Array()
	hs.resize(hw * hw)
	var far := store.is_empty()
	var gx0 := int(round((at.x - terrain.origin.x) / terrain.cell))
	var gz0 := int(round((at.y - terrain.origin.y) / terrain.cell))
	var gs := int(step / terrain.cell)
	for j in hw:
		for i in hw:
			if far:
				hs[j * hw + i] = data.far_height(at.x + (i - 1) * step, at.y + (j - 1) * step, CANOPY)
			else:
				hs[j * hw + i] = terrain.grid_height_in(store, gx0 + (i - 1) * gs, gz0 + (j - 1) * gs)
	var n := row * row
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	verts.resize(n + cells * 4 + 1)
	norms.resize(n + cells * 4 + 1)
	for j in row:
		for i in row:
			var k := (j + 1) * hw + i + 1
			verts[j * row + i] = Vector3(at.x + i * step, hs[k], at.y + j * step)
			norms[j * row + i] = Vector3(hs[k - 1] - hs[k + 1], 2.0 * step, hs[k - hw] - hs[k + hw]).normalized()
	var idx := PackedInt32Array()
	idx.resize(cells * cells * 6 + cells * 4 * 6)
	var q := 0
	for j in cells:
		for i in cells:
			var a := j * row + i
			idx[q] = a
			idx[q + 1] = a + 1
			idx[q + 2] = a + row
			idx[q + 3] = a + 1
			idx[q + 4] = a + row + 1
			idx[q + 5] = a + row
			q += 6
	# skirts hang from the edge and hide the cracks between levels
	for k in cells * 4 + 1:
		var e := k % (cells * 4)
		var v := 0
		if e < cells: v = e
		elif e < cells * 2: v = (e - cells) * row + cells
		elif e < cells * 3: v = cells * row + cells - (e - cells * 2)
		else: v = (cells - (e - cells * 3)) * row
		verts[n + k] = verts[v] - Vector3(0, SKIRT if not far else SKIRT * 3.0, 0)
		norms[n + k] = norms[v]
		if k < cells * 4:
			var e2 := (e + 1) % (cells * 4)
			var v2 := 0
			if e2 < cells: v2 = e2
			elif e2 < cells * 2: v2 = (e2 - cells) * row + cells
			elif e2 < cells * 3: v2 = cells * row + cells - (e2 - cells * 2)
			else: v2 = (cells - (e2 - cells * 3)) * row
			idx[q] = v
			idx[q + 1] = n + k
			idx[q + 2] = v2
			idx[q + 3] = v2
			idx[q + 4] = n + k
			idx[q + 5] = n + k + 1
			q += 6
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


# --- roads, rivers, fences -------------------------------------------------------------------
class Strip:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()

	func arrays() -> Array:
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = verts
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		arr[Mesh.ARRAY_COLOR] = cols
		arr[Mesh.ARRAY_INDEX] = idx
		return arr


func _lines(out: Dictionary, store: Array, s: Vector2i, lod: int) -> void:
	var road := GermanyRoads.new(terrain, store, s, lod)
	var river := Strip.new()
	var fence := Strip.new()
	var solid := MeshBatch.new()
	var w := terrain.cell * GermanyData.CELLS
	var o := Vector3(terrain.origin.x + s.x * w, 0, terrain.origin.y + s.y * w)
	var paved: Array = []
	for r: Dictionary in data.section(s.x, s.y)["roads"]:
		var cls: int = r["cls"]
		if lod == 1 and (cls == GermanyData.Line.TRACK or cls == GermanyData.Line.SERVICE):
			continue                      # the ground picture shows them from there
		if cls == GermanyData.Line.RIVER:
			_strip(river, store, r, o, 0.0)
		elif cls == GermanyData.Line.FENCE or cls == GermanyData.Line.SIGNAL:
			_fence(fence, r, o, 3.2 if cls == GermanyData.Line.FENCE else 2.2)
		else:
			paved.append(r)
			if (r["bridge"] as PackedByteArray).has(1):
				_bridge(solid, store, r, o)
			if cls == GermanyData.Line.AUTOBAHN and lod == 0:
				_guard_rail(solid, r, o)
	paved.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return GermanyRoads.ORDER.get(a["cls"], 0) < GermanyRoads.ORDER.get(b["cls"], 0))
	for r: Dictionary in paved:
		road.add(r, o, solid)
	if not road.idx.is_empty():
		out["road"] = road.arrays()
	if lod == 0:
		var signs := _town_signs(solid, paved, road, o)
		if not signs.is_empty():
			out["signs"] = signs
	if not river.idx.is_empty():
		out["river"] = river.arrays()
	if not fence.idx.is_empty():
		out["fence"] = fence.arrays()
	if not solid.is_empty():
		var arr := []
		arr.resize(Mesh.ARRAY_MAX)
		arr[Mesh.ARRAY_VERTEX] = solid.verts
		arr[Mesh.ARRAY_NORMAL] = solid.norms
		arr[Mesh.ARRAY_COLOR] = solid.cols
		out["solid"] = arr


## The yellow signs at a town's edge on the bigger roads into it: [[where, yaw, name], ...]; their boards go into `solid`.
func _town_signs(solid: MeshBatch, roads: Array, ground: GermanyRoads, o: Vector3) -> Array:
	var out := []
	for r: Dictionary in roads:
		var cls: int = r["cls"]
		if cls < GermanyData.Line.TRUNK or cls > GermanyData.Line.LANE:
			continue
		var pts: PackedVector3Array = r["pts"]
		var was := -1.0
		for i in range(r["from"], int(r["to"]) + 1):
			var c := pts[i] + o
			var built := GermanyRoads.built_up(data, c)
			if was >= 0.0 and (was < 0.3) != (built < 0.3) and r["bridge"][i] == 0:
				var into := (pts[i] - pts[i - 1]) * (1.0 if built > was else -1.0)      # the way into the town
				into.y = 0.0
				into = into.normalized()
				var deep := GermanyRoads.built_up(data, c + into * 90.0)
				var town := _town_at(Vector2(c.x + into.x * 150.0, c.z + into.z * 150.0))
				if deep > 0.45 and GermanyRoads.built_up(data, c - into * 90.0) < 0.2 and town != "" and not out.any(func(q: Array) -> bool: return q[0].distance_to(c) < 120.0):
					var at := c + Vector3(-into.z, 0, into.x) * (float(r["width"]) * 0.5 + 1.7)      # on the right as you come
					at.y = ground.drawn_height(at.x, at.z)
					var yaw := atan2(-into.x, -into.z)
					for x: float in [-0.55, 0.55]:
						solid.box_rotated(at + Vector3(cos(yaw) * x, -0.1, -sin(yaw) * x), Vector3(0.07, 2.2, 0.07), yaw, Color(0.55, 0.56, 0.56))
					solid.box_rotated(at + Vector3(0, 1.5, 0), Vector3(1.6, 1.05, 0.05), yaw, Color(0.09, 0.09, 0.08))
					solid.box_rotated(at + Vector3(0, 1.53, 0), Vector3(1.54, 0.99, 0.07), yaw, Color(0.86, 0.68, 0.07))
					out.append([at + Vector3(0, 2.03, 0) - into * 0.045, yaw, town])
			was = built
	return out


## The town whose houses stand at p ("" if none is near).
static func _town_at(p: Vector2) -> String:
	var best := 1.6
	var out := ""
	for v: Dictionary in GermanyLayout.villages:
		var d: float = p.distance_to(v["center"]) / (float(v["radius"]) + 250.0)
		if d < 0.35 and float(v["radius"]) > 500.0:
			return ""                          # well inside a big town
		if d < best:
			best = d
			out = v["name"]
	return out


static func _side(pts: PackedVector3Array, i: int) -> Vector3:
	var d := pts[mini(i + 1, pts.size() - 1)] - pts[maxi(i - 1, 0)]
	d.y = 0.0
	d = d.normalized()
	return Vector3(-d.z, 0, d.x)


## A river: a flat strip along a line, its UV the place on the map.
func _strip(st: Strip, _store: Array, r: Dictionary, o: Vector3, up: float) -> void:
	var pts: PackedVector3Array = r["pts"]
	var half: float = float(r["width"]) * 0.5
	var base := st.verts.size()
	var from: int = r["from"]
	for i in range(from, int(r["to"]) + 1):
		var side := _side(pts, i) * half
		for p: Vector3 in [pts[i] - side + o, pts[i] + side + o]:
			st.verts.append(p + Vector3(0, up, 0))
			st.norms.append(Vector3.UP)
			st.uvs.append(Vector2(p.x, p.z))
			st.cols.append(Color(0.4, 0.4, 0.4, 0.2))
		if i > from:
			var k := base + (i - from) * 2
			st.idx.append_array([k - 2, k, k - 1, k - 1, k, k + 1])


## A mesh fence: one upright sheet, see-through in the shader. UV: metres along, metres up.
func _fence(st: Strip, r: Dictionary, o: Vector3, height: float) -> void:
	var pts: PackedVector3Array = r["pts"]
	var from: int = r["from"]
	var along := 0.0
	var base := st.verts.size()
	for i in range(from, int(r["to"]) + 1):
		if i > from:
			along += pts[i - 1].distance_to(pts[i])
		var p := pts[i] + o
		for y: float in [-0.3, height]:
			st.verts.append(p + Vector3(0, y, 0))
			st.norms.append(_side(pts, i))
			st.uvs.append(Vector2(along, y))
			st.cols.append(Color(0.62, 0.64, 0.64, height / 10.0))
		if i > from:
			var k := base + (i - from) * 2
			st.idx.append_array([k - 2, k - 1, k, k - 1, k + 1, k])


## The deck's edge beams, underside, railings and piers under the bridge pieces of a road.
func _bridge(b: MeshBatch, store: Array, r: Dictionary, o: Vector3) -> void:
	var pts: PackedVector3Array = r["pts"]
	var on: PackedByteArray = r["bridge"]
	var half: float = float(r["width"]) * 0.5 + 0.8
	var grey := Color(0.52, 0.51, 0.48)
	var rail := Color(0.45, 0.47, 0.47)
	var deck := 1.0
	for i in range(int(r["from"]), int(r["to"])):
		if on[i] == 0 or on[i + 1] == 0:
			continue
		var p := pts[i] + o
		var q := pts[i + 1] + o
		var sp := _side(pts, i) * half
		var sq := _side(pts, i + 1) * half
		var dn := Vector3(0, -deck, 0)
		b.quad(p - sp + dn, q - sq + dn, q + sq + dn, p + sp + dn, grey.darkened(0.35))
		var top := Vector3(0, -0.06, 0)          # under the road, which is see-through at its edges
		b.quad(p + sp + top, q + sq + top, q - sq + top, p - sp + top, grey)
		for sgn: float in [-1.0, 1.0]:
			var a0 := p + sp * sgn
			var a1 := q + sq * sgn
			b.quad(a0 + dn, a1 + dn, a1 + Vector3(0, 0.25, 0), a0 + Vector3(0, 0.25, 0), grey)
			b.quad(a0 + Vector3(0, 0.95, 0), a1 + Vector3(0, 0.95, 0), a1 + Vector3(0, 1.1, 0), a0 + Vector3(0, 1.1, 0), rail)
		var g := terrain.height_in(store, p.x, p.z)
		if i > int(r["from"]) and i % 2 == 0 and p.y - g > 3.0:
			b.box_rotated(Vector3(p.x, g - 1.0, p.z), Vector3(half * 1.5, p.y - g - deck + 1.0, 1.1), atan2(-sp.z, sp.x), grey.darkened(0.08))


## The steel rail down the Autobahn's median (traffic keeps right, so it is on a carriageway's left).
func _guard_rail(b: MeshBatch, r: Dictionary, o: Vector3) -> void:
	var pts: PackedVector3Array = r["pts"]
	var half: float = float(r["width"]) * 0.5
	var a: Vector2 = GermanyLayout.strip["a"]
	var e: Vector2 = GermanyLayout.strip["b"]
	for i in range(int(r["from"]), int(r["to"])):
		var p := pts[i] + o - _side(pts, i) * (half + 0.5)
		var q := pts[i + 1] + o - _side(pts, i + 1) * (half + 0.5)
		if Geometry2D.get_closest_point_to_segment(Vector2(p.x, p.z), a, e).distance_to(Vector2(p.x, p.z)) < 150.0:
			continue                      # taken down along the highway strip
		b.quad(p + Vector3(0, 0.45, 0), q + Vector3(0, 0.45, 0), q + Vector3(0, 0.78, 0), p + Vector3(0, 0.78, 0), Color(0.62, 0.64, 0.65))


const GROUND_SHADER := """
shader_type spatial;
//FINE
render_mode diffuse_burley, specular_schlick_ggx;

uniform sampler2D picture : source_color, filter_linear_mipmap_anisotropic, repeat_disable;
uniform sampler2D turf : filter_linear_mipmap, repeat_enable;
uniform sampler2D grain : filter_linear_mipmap, repeat_enable;
uniform vec2 map_origin;
uniform float map_size;
varying vec2 wpos;
#ifdef SNOW
varying float level;
#endif

void vertex() {
	wpos = VERTEX.xz;
#ifdef SNOW
	level = NORMAL.y;
#endif
}

void fragment() {
	float g1 = texture(grain, wpos / 23.0).r;
	float g2 = texture(grain, wpos / 137.0 + 0.37).r;
	// nudge the lookup a few metres so field edges are not soft squares close up
	vec2 uv = (wpos - map_origin + (vec2(g1, g2) - 0.5) * 7.0) / map_size;
	uv = 1.0 - abs(1.0 - abs(uv));       // past the edge the land carries on, mirrored
	vec3 c = texture(picture, uv).rgb;
	float dist = length(VERTEX);
	float near = 1.0 - smoothstep(150.0, 900.0, dist);
#ifdef SNOW
	vec3 land = c;                       // what the picture shows here, before any close-up detail
#endif
	float water = smoothstep(1.02, 1.16, c.b / max(c.g, 0.001)) * smoothstep(1.3, 1.7, c.b / max(c.r, 0.001));
	// the picture has the towns' red roofs for the far view: close by, where the houses stand, yards instead
	c = mix(c, vec3(0.140, 0.162, 0.075), smoothstep(1.7, 2.3, c.r / max(c.g, 0.001)) * near);
	c = mix(c, min(c, vec3(1.0, 1.0, 0.72 * max(c.r, c.g))), near * (1.0 - water));
	// ploughed and stubble fields (redder than grass) show their rows; grass, soil and straw show close up
	// (the detail's mean is 0.5: it fades out by itself with distance)
	float dry = smoothstep(0.92, 1.12, c.r / max(c.g, 0.001)) * smoothstep(1.25, 1.5, c.r / max(c.b, 0.001));
	float field = dot(wpos, vec2(0.83, 0.55));
	float rows = 0.5 + 0.5 * sin(field * 2.6);
	c *= 1.0 - dry * near * (1.0 - smoothstep(60.0, 260.0, dist)) * 0.14 * rows;
#ifdef FINE
	vec4 d1 = texture(turf, wpos / 2.7);
	vec4 d2 = texture(turf, mat2(vec2(0.80, 0.60), vec2(-0.60, 0.80)) * wpos / 19.0);
	float straw = smoothstep(0.45, 0.60, g2);
	float grass = mix(d1.r, d2.r, 0.35) * 2.0;
	float soil = mix(mix(d1.g, d1.b, straw), d2.g, 0.3) * 2.0;
	c *= mix(grass, soil, dry);
	// lusher and yellower patches in the grass, bare earth showing through here and there
	float patchy = (d2.a - 0.5) * near;
	c *= mix(vec3(1.0), vec3(1.0 + 0.34 * patchy, 1.0 + 0.08 * patchy, 1.0 + 0.05 * patchy), 1.0 - dry);
	float bare = smoothstep(0.56, 0.80, d2.a * 0.7 + d1.g * 0.3) * near * (1.0 - dry) * 0.35;
	c = mix(c, vec3(0.42, 0.35, 0.24) * (0.4 + 1.2 * d1.g), bare);
#endif
	c *= mix(1.0, 0.72 + 0.56 * g1, 0.35 + 0.25 * near) * (0.86 + 0.28 * g2);
	c *= 0.62;                           // the sun and sky here are strong: the picture's own colours would wash out
#ifdef SNOW
	float wood = (1.0 - smoothstep(0.050, 0.085, land.g)) * (1.0 - water);
	float grey = smoothstep(0.55, 0.75, land.b / max(land.g, 0.001)) * (1.0 - water);      // roads and yards
	float red = smoothstep(1.5, 2.0, land.r / max(land.g, 0.001));                         // far towns' roofs
	// fields keep a little of their own shade, drifts and wind-blown patches over all of it
	float drift = mix(g1 * 0.5 + g2 * 0.5, 0.5, 0.65 * smoothstep(500.0, 2500.0, dist));
	float cover = 0.95 - 0.10 * smoothstep(0.55, 0.75, g2);
	float shade = 0.83 + 0.27 * drift + 0.7 * (land.g - 0.15);
	// furrows and stubble come through on ploughed land, a few stalks and clods on grass
	cover -= dry * (0.10 + 0.34 * rows * near * (1.0 - smoothstep(90.0, 420.0, dist)));
#ifdef FINE
	cover -= (1.0 - smoothstep(20.0, 90.0, dist)) * smoothstep(0.60, 0.80, d1.g * 0.55 + d2.a * 0.45) * 0.55;
	shade *= 0.84 + 0.32 * d2.a;
#endif
	cover -= smoothstep(0.80, 0.55, level) * 0.45;        // steep banks
	// woods: a thin cover on the floor, dark crowns with snow in them from far off
	float far_wood = smoothstep(700.0, 2300.0, dist);
	cover = mix(cover, mix(0.62 - 0.25 * g1, 0.20 + 0.16 * g1, far_wood), wood);
	c = mix(c, mix(vec3(0.13, 0.115, 0.095), vec3(0.055, 0.065, 0.055) + land * 0.5, far_wood), wood);
	c = mix(c, vec3(0.16, 0.165, 0.17), grey * 0.8);
	cover = mix(cover, 0.45 + 0.25 * g1, grey);
	cover = mix(cover, 0.78, red);
	// lakes are frozen over, with snow blown across the ice
	c = mix(c, vec3(0.27, 0.34, 0.39) * (0.85 + 0.3 * g1), water);
	cover = mix(cover, smoothstep(0.42, 0.62, drift) * 0.75, water);
	shade *= 1.0 - 0.08 * smoothstep(300.0, 2500.0, dist);
	c = mix(c, SNOW_COLOUR * shade, clamp(cover, 0.0, 1.0));
	water *= 0.75 * (1.0 - cover);
#endif
	ALBEDO = c;
	ROUGHNESS = mix(1.0, 0.12, water);
	SPECULAR = mix(0.12, 0.6, water);
}
"""

## Pulls a strip a little towards the eye so it never sinks into the ground under it.
const BIAS := """
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 nearer = PROJECTION_MATRIX * vec4(eye.xyz * 0.996, 1.0);
	POSITION = PROJECTION_MATRIX * eye;
	POSITION.z = nearer.z / nearer.w * POSITION.w;
"""

const FENCE_SHADER := """
shader_type spatial;
render_mode cull_disabled, depth_draw_never;

void fragment() {
	// posts every 3 m, a rail along the top, wire mesh between: solid lines close by, a haze far off
	float px = fwidth(UV.x);
	float post = step(fract(UV.x / 3.0), 0.05);
	float height = COLOR.a * 10.0;
	float top = step(height - 0.12, UV.y);
	float mesh = max(step(fract(UV.x / 0.2), 0.12), step(fract(UV.y / 0.2), 0.12));
	float a = mix(max(max(post, top), mesh * 0.7), 0.4, smoothstep(0.03, 0.2, px));
	ALBEDO = pow(COLOR.rgb, vec3(2.2)) * (1.0 - 0.35 * post);
	ALPHA = a * (1.0 - smoothstep(1200.0, 2200.0, length(VERTEX)));
	ROUGHNESS = 0.7;
}
"""

const RIVER_SHADER := """
shader_type spatial;
render_mode specular_schlick_ggx, cull_disabled;

varying vec2 wpos;

void vertex() {
	wpos = UV;
""" + BIAS + """
}

void fragment() {
	float t = TIME * 0.6;
	vec2 p = wpos * 0.9;
	float w1 = sin(p.x * 1.3 + t * 1.7) * cos(p.y * 0.9 - t);
	float w2 = sin(p.x * 0.4 - p.y * 1.7 + t * 2.3);
	float near = 1.0 / (1.0 + length(VERTEX) * 0.01);
	vec3 n = normalize(vec3((w1 * 0.06 + w2 * 0.04) * near, 1.0, (w2 * 0.05 - w1 * 0.04) * near));
	NORMAL = normalize((VIEW_MATRIX * vec4(n, 0.0)).xyz);
	float fres = pow(1.0 - clamp(dot(NORMAL, VIEW), 0.0, 1.0), 3.0);
	ALBEDO = mix(vec3(0.030, 0.050, 0.045), vec3(0.30, 0.38, 0.42), fres * 0.55);
	ROUGHNESS = 0.12;
	SPECULAR = 0.6;
}
"""
