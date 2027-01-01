class_name GermanyTowns
extends Node3D
## The houses of the Germany map, streamed a section at a time by MapStreamer: every building of
## the real towns (GermanyData) as a box with a pitched roof, all of one kind in a section in one
## draw call. One shader draws walls, windows, timber frames and roof tiles from each house's size.

const RANGE := 4600.0                # houses to this distance (section middle)
const DROP := 5200.0
const SHED_RANGE := 1300.0
const SOLID_RANGE := 1500.0          # aircraft can hit the houses of sections this close

const WALLS := [Color(0.86, 0.83, 0.76), Color(0.90, 0.88, 0.84), Color(0.82, 0.76, 0.62), Color(0.78, 0.77, 0.74),
	Color(0.84, 0.80, 0.66), Color(0.72, 0.62, 0.52), Color(0.88, 0.86, 0.80)]

var terrain: Terrain
var index: ObstacleIndex
var house_count := 0
var _house: ArrayMesh
var _spire: ArrayMesh
var _mat: ShaderMaterial
var _loaded := {}                    # section -> [nodes, count]


func setup(t: Terrain, obstacle_index: ObstacleIndex) -> void:
	terrain = t
	index = obstacle_index
	var sh := Shader.new()
	sh.code = SHADER
	_mat = ShaderMaterial.new()
	_mat.shader = sh
	_house = _house_mesh()
	_spire = _spire_mesh()


## How dark it is, 0..1: lamps come on behind some of the windows.
func set_dark(dark: float) -> void:
	_mat.set_shader_parameter("dark", dark)


func is_loaded(s: Vector2i) -> bool:
	return _loaded.has(s)


## The houses of section s as MultiMesh buffers, and the boxes an aircraft can hit. Any thread.
func section_buffers(s: Vector2i) -> Dictionary:
	var d: Dictionary = terrain.germany.section(s.x, s.y)
	var src: PackedFloat32Array = d["houses"]
	var h: PackedFloat32Array = d["heights"]
	var w := terrain.cell * GermanyData.CELLS
	var ox := terrain.origin.x + s.x * w
	var oz := terrain.origin.y + s.y * w
	var houses := PackedFloat32Array()
	var sheds := PackedFloat32Array()
	var spires := PackedFloat32Array()
	var solids := {}                 # ObstacleIndex cell -> PackedFloat32Array (6 floats a box)
	var lo := 1e9
	var hi := -1e9
	for i in range(0, src.size(), 7):
		var x := src[i]
		var z := src[i + 1]
		var l := src[i + 2]
		var b := src[i + 3]
		var yaw := src[i + 4]
		var wall := src[i + 5]
		var kind := int(src[i + 6])
		var c := cos(yaw)
		var sn := sin(yaw)
		# stands on the lowest corner, its floor at the ground in the middle
		var g := INF
		var top := -INF
		for k: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
			var gh := _ground(h, x + k.x * l * c + k.y * b * sn, z - k.x * l * sn + k.y * b * c)
			g = minf(g, gh)
			top = maxf(top, gh)
		var y := (g + top) * 0.5
		var rng := absi(int(x * 73.0) * 7919 + int(z * 91.0) * 104729)
		var seed := (rng % 997) / 997.0
		var col: Color = WALLS[rng % WALLS.size()]
		var pitch := 0.5             # roof rise per metre of half width
		match kind:
			GermanyData.House.HOUSE: pitch = 0.75 + 0.35 * seed
			GermanyData.House.SHED: pitch = 0.30 * seed
			GermanyData.House.BARN:
				pitch = 0.55
				col = Color(0.50, 0.40, 0.30) if seed < 0.5 else Color(0.66, 0.60, 0.52)
			GermanyData.House.HALL:
				pitch = 0.06
				col = Color(0.62, 0.64, 0.64).lerp(Color(0.70, 0.66, 0.58), seed)
			GermanyData.House.CHURCH:
				pitch = 1.25
				col = Color(0.74, 0.70, 0.62)
			GermanyData.House.BLOCK: pitch = 0.45 if seed < 0.6 else 0.05
		var row := [c, 0.0, sn, x + ox, 0.0, 1.0, 0.0, y, -sn, 0.0, c, z + oz, col.r, col.g, col.b, pitch, l, b, wall, kind + seed * 0.98]
		if kind == GermanyData.House.SHED:
			sheds.append_array(row)
		else:
			houses.append_array(row)
		var peak := wall + minf(b, 30.0) * 0.5 * pitch
		lo = minf(lo, y - 3.0)
		hi = maxf(hi, y + peak)
		if kind == GermanyData.House.CHURCH and l > 11.0:
			# the tower at one end, as high as a church its size has
			var tw := clampf(b * 0.5, 3.5, 9.0)
			var th := clampf(l * 0.85, 13.0, 34.0)
			var tx := x - (l * 0.5 + tw * 0.3) * c
			var tz := z + (l * 0.5 + tw * 0.3) * sn
			spires.append_array([c * tw, 0.0, sn * tw, tx + ox, 0.0, th, 0.0, y, -sn * tw, 0.0, c * tw, tz + oz, col.r * 0.78, col.g * 0.78, col.b * 0.78, 1.0])
			hi = maxf(hi, y + th * 1.75)
			_solid(solids, tx + ox, tz + oz, y - 2.0, y + th * 1.4, tw * 0.45, tw * 0.45)
		# boxes to hit: slices along the house, so a turned one is not a big square
		var n := clampi(int(ceil(l / maxf(b, 4.0) * 1.4)), 1, 8) if absf(sin(yaw * 2.0)) > 0.25 else 1
		var piece := l / n
		var hx := (absf(c) * piece + absf(sn) * b) * 0.5 * (0.88 if n > 1 else 1.0)
		var hz := (absf(sn) * piece + absf(c) * b) * 0.5 * (0.88 if n > 1 else 1.0)
		for k in n:
			var a := (k + 0.5) * piece - l * 0.5
			_solid(solids, x + a * c + ox, z - a * sn + oz, y - 2.0, y + wall + (peak - wall) * 0.6, hx, hz)
	return {"houses": houses, "sheds": sheds, "spires": spires, "solids": solids, "count": src.size() / 7,
		"box": AABB(Vector3(ox - 40.0, lo, oz - 40.0), Vector3(w + 80.0, maxf(hi - lo, 1.0), w + 80.0))}


## The houses within `radius` of `at` as boxes, sheds left out, for a battle on foot (TownPost). One turned to the
## axes of the map becomes several, like the ones aircraft can hit.
static func boxes(t: Terrain, at: Vector2, radius: float) -> Array[AABB]:
	var out: Array[AABB] = []
	var w := t.cell * GermanyData.CELLS
	var lo := Vector2i(((at - t.origin - Vector2.ONE * radius) / w).floor())
	var hi := Vector2i(((at - t.origin + Vector2.ONE * radius) / w).floor())
	for sz in range(maxi(lo.y, 0), mini(hi.y, t.germany.sections - 1) + 1):
		for sx in range(maxi(lo.x, 0), mini(hi.x, t.germany.sections - 1) + 1):
			var src: PackedFloat32Array = t.germany.section(sx, sz)["houses"]
			var corner := t.origin + Vector2(sx, sz) * w
			for i in range(0, src.size(), 7):
				var p := corner + Vector2(src[i], src[i + 1])
				if int(src[i + 6]) == GermanyData.House.SHED or p.distance_to(at) > radius:
					continue
				var l := src[i + 2]
				var b := src[i + 3]
				var c := cos(src[i + 4])
				var sn := sin(src[i + 4])
				var n := clampi(int(ceil(l / maxf(b, 4.0) * 1.4)), 1, 8) if absf(sin(src[i + 4] * 2.0)) > 0.25 else 1
				var piece := l / n
				var half := Vector2(absf(c) * piece + absf(sn) * b, absf(sn) * piece + absf(c) * b) * 0.5 * (0.88 if n > 1 else 1.0)
				for k in n:
					var a := (k + 0.5) * piece - l * 0.5
					var q := p + Vector2(a * c, -a * sn)
					out.append(AABB(Vector3(q.x - half.x, t.height(q.x, q.y) - 2.0, q.y - half.y), Vector3(half.x * 2.0, src[i + 5] + 3.0, half.y * 2.0)))
	return out


static func _ground(h: PackedFloat32Array, x: float, z: float) -> float:
	var gx := clampf(x / 12.0, 0.0, 63.999)
	var gz := clampf(z / 12.0, 0.0, 63.999)
	var i := int(gz) * GermanyData.ROW + int(gx)
	var fx := gx - int(gx)
	return lerpf(lerpf(h[i], h[i + 1], fx), lerpf(h[i + GermanyData.ROW], h[i + GermanyData.ROW + 1], fx), gz - int(gz))


static func _solid(cells: Dictionary, x: float, z: float, y0: float, y1: float, hx: float, hz: float) -> void:
	ObstacleIndex.put_lazy(cells, AABB(Vector3(x - hx, y0, z - hz), Vector3(hx * 2.0, y1 - y0, hz * 2.0)))


## Main thread.
func install(s: Vector2i, data: Dictionary) -> void:
	if _loaded.has(s):
		return
	var nodes := []
	for e: Array in [["houses", _house, RANGE], ["sheds", _house, SHED_RANGE], ["spires", _spire, RANGE]]:
		var buf: PackedFloat32Array = data[e[0]]
		if buf.is_empty():
			continue
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = e[1] == _house
		mm.mesh = e[1]
		mm.instance_count = buf.size() / (20 if mm.use_custom_data else 16)
		mm.buffer = buf
		mm.custom_aabb = data["box"]       # the shader makes the houses their real size
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if e[0] == "houses" else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if e[0] == "sheds":
			mmi.visibility_range_end = SHED_RANGE
			mmi.visibility_range_end_margin = 60.0
		add_child(mmi)
		nodes.append(mmi)
	if index and not (data["solids"] as Dictionary).is_empty():
		index.add_lazy(data["solids"], "solid", "town%d_%d" % [s.x, s.y])
	house_count += int(data["count"])
	_loaded[s] = [nodes, int(data["count"])]


func unload(s: Vector2i) -> void:
	if not _loaded.has(s):
		return
	for nd: Node in _loaded[s][0]:
		nd.queue_free()
	if index:
		index.remove_group("town%d_%d" % [s.x, s.y])
	house_count -= int(_loaded[s][1])
	_loaded.erase(s)


# --- meshes ----------------------------------------------------------------------------------
## A unit house, sized in the shader. UV2.x: 0 wall foot, 1 wall top, 2 ridge; UV2.y: 1 on the roof.
func _house_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(p: Array, n: Vector3, lv: Array, roof: float, u: Array) -> void:
		for k: int in [0, 2, 1, 0, 3, 2]:
			st.set_normal(n)
			st.set_uv(u[k])
			st.set_uv2(Vector2(lv[k], roof))
			st.add_vertex(p[k])
	# long walls; UV.x is the place along the wall (-0.5 .. 0.5), UV.y 0 on long walls, 1 on gables
	quad.call([Vector3(-0.5, 0, 0.5), Vector3(0.5, 0, 0.5), Vector3(0.5, 0, 0.5), Vector3(-0.5, 0, 0.5)], Vector3(0, 0, 1), [0, 0, 1, 1], 0.0,
		[Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(0.5, 0), Vector2(-0.5, 0)])
	quad.call([Vector3(0.5, 0, -0.5), Vector3(-0.5, 0, -0.5), Vector3(-0.5, 0, -0.5), Vector3(0.5, 0, -0.5)], Vector3(0, 0, -1), [0, 0, 1, 1], 0.0,
		[Vector2(0.5, 0), Vector2(-0.5, 0), Vector2(-0.5, 0), Vector2(0.5, 0)])
	for sgn: float in [1.0, -1.0]:
		var a := Vector3(0.5 * sgn, 0, 0.5 * sgn)
		var b := Vector3(0.5 * sgn, 0, -0.5 * sgn)
		quad.call([a, b, b, a], Vector3(sgn, 0, 0), [0, 0, 1, 1], 0.0, [Vector2(0.5, 1), Vector2(-0.5, 1), Vector2(-0.5, 1), Vector2(0.5, 1)])
		for v: Array in [[a, 1.0, 0.5], [Vector3(0.5 * sgn, 0, 0), 2.0, 0.0], [b, 1.0, -0.5]]:
			st.set_normal(Vector3(sgn, 0, 0))
			st.set_uv(Vector2(v[2], 1))
			st.set_uv2(Vector2(v[1], 0))
			st.add_vertex(v[0])
		# the roof half on this side
		quad.call([Vector3(-0.5 * sgn, 0, 0.5 * sgn), Vector3(0.5 * sgn, 0, 0.5 * sgn), Vector3(0.5 * sgn, 0, 0), Vector3(-0.5 * sgn, 0, 0)],
			Vector3(0, 1, sgn), [1, 1, 2, 2], 1.0, [Vector2(-0.5, 0), Vector2(0.5, 0), Vector2(0.5, 1), Vector2(-0.5, 1)])
	st.index()
	var m := st.commit()
	m.surface_set_material(0, _mat)
	return m


## A church tower: a square shaft 1 high and a slate spire on it.
func _spire_mesh() -> ArrayMesh:
	var b := MeshBatch.new()
	b.box(Vector3(0, -0.15, 0), Vector3(1, 1.15, 1), Color.WHITE)
	for k in 4:
		var a := Vector3(0.56, 1.0, 0.56).rotated(Vector3.UP, k * PI * 0.5)
		var c := Vector3(0.56, 1.0, -0.56).rotated(Vector3.UP, k * PI * 0.5)
		b.tri(a, c, Vector3(0, 1.75, 0), Color(0.34, 0.35, 0.38))
		b.quad(a.lerp(c, 0.4) * Vector3(0.9, 0.78, 0.9), a.lerp(c, 0.6) * Vector3(0.9, 0.78, 0.9), a.lerp(c, 0.6) * Vector3(0.9, 0.9, 0.9), a.lerp(c, 0.4) * Vector3(0.9, 0.9, 0.9), Color(0.16, 0.15, 0.14))
	return b.commit(MeshBatch.vertex_color_material(0.95, true))


const SHADER := """
shader_type spatial;
render_mode cull_disabled, diffuse_burley;

uniform float dark = 0.0;
varying flat vec4 size;        // length, width, wall height, kind + seed
varying flat vec3 wall;
varying vec3 at;               // metres: along the wall, up from the floor, 0 wall / 1 roof
varying flat float gable;

void vertex() {
	size = INSTANCE_CUSTOM;
	wall = COLOR.rgb;
	float pitch = COLOR.a;
	float l = size.x;
	float w = min(size.y, 400.0);
	float rise = min(w, 30.0) * 0.5 * pitch;
	float roof = UV2.y;
	float over = roof * 0.45;
	float y = UV2.x < 0.5 ? -2.5 : (UV2.x < 1.5 ? size.z : size.z + rise);
	vec3 v = vec3(VERTEX.x * (l + over * 2.0), y, VERTEX.z * (w + over * 2.0));
	if (roof > 0.5 && UV2.x < 1.5) v.y -= over * pitch;
	if (roof > 0.5) NORMAL = normalize(vec3(0.0, 1.0, sign(NORMAL.z) * pitch));
	VERTEX = v;
	gable = UV.y;
	at = vec3(roof > 0.5 ? UV.x * l : UV.x * (UV.y > 0.5 ? w : l), roof > 0.5 ? UV.y * length(vec2(w * 0.5, rise)) : y, roof);
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

void fragment() {
	float kind = floor(size.w);
	float seed = fract(size.w);
	vec3 c = wall;
	float glow = 0.0;
	float px = max(fwidth(at.x), fwidth(at.y));
	if (at.z > 0.5) {
		vec3 tile = seed < 0.34 ? vec3(0.58, 0.36, 0.28) : (seed < 0.6 ? vec3(0.52, 0.33, 0.26) : (seed < 0.78 ? vec3(0.62, 0.42, 0.32)
			: (seed < 0.9 ? vec3(0.44, 0.33, 0.28) : vec3(0.40, 0.40, 0.42))));
		if (kind == 3.0) tile = vec3(0.47, 0.47, 0.46);
		if (kind == 4.0) tile = vec3(0.34, 0.33, 0.35);
		if (kind == 5.0 && seed >= 0.6) tile = vec3(0.42, 0.42, 0.41);
		float rows = 1.0 - 0.16 * step(fract(at.y / 0.34), 0.25) * (1.0 - smoothstep(0.05, 0.2, px));
		c = tile * rows * (0.92 + 0.16 * hash(floor(at.xy * vec2(0.7, 0.9))) * (1.0 - smoothstep(0.3, 1.5, px)));
	} else if (at.y < 0.5) {
		c = wall * 0.62;                                  // the plinth
	} else if (kind != 1.0 && kind != 2.0) {
		float floor_h = kind == 3.0 ? 3.6 : 2.75;
		float bay = kind == 3.0 ? 4.2 : (kind == 4.0 ? 5.0 : 2.7);
		vec2 g = vec2(at.x / bay + 0.5, (at.y - 0.3) / floor_h);
		vec2 cell = floor(g);
		vec2 f = fract(g);
		float full = kind == 4.0 ? 0.0 : 1.0;
		float hw = kind == 3.0 ? 0.36 : 0.21;
		float half_len = (gable > 0.5 ? size.y : size.x) * 0.5;
		float has = step(abs((cell.x) * bay), half_len - 1.1) * step(0.12, hash(cell + seed * 71.0));
		float slope_top = gable > 0.5 ? size.z + 0.4 : size.z;
		has *= step((cell.y + 0.95) * floor_h, slope_top + 1.2);
		float aa = 1.0 - smoothstep(0.5, 1.6, px);
		float win = step(abs(f.x - 0.5), hw) * step(0.32, f.y) * step(f.y, 0.78) * full;
		float frame = step(abs(f.x - 0.5), hw + 0.035) * step(0.29, f.y) * step(f.y, 0.81) * full;
		if (kind == 4.0) { win = step(abs(f.x - 0.5), 0.13) * step(2.0, at.y) * step(at.y, size.z - 1.5); frame = win; }
		// timber framing on the oldest houses
		if (kind == 0.0 && seed > 0.86) {
			vec2 t = vec2(fract(at.x / 1.35), fract(at.y / 1.4));
			float beam = max(step(t.x, 0.13), step(t.y, 0.12));
			c = mix(c, vec3(0.24, 0.16, 0.11), beam * aa);
		}
		c = mix(c, vec3(0.88), frame * has * aa * 0.8);
		c = mix(c, vec3(0.10, 0.12, 0.14), win * has * aa);
		c *= 1.0 - 0.12 * (1.0 - aa) * full;
		glow = win * has * step(0.72, hash(cell * 3.1 + seed * 13.0 + gable)) * dark;
	} else if (kind == 2.0) {
		c *= 0.9 + 0.1 * step(0.12, fract(at.x / 0.5)) ;
		c = mix(c, vec3(0.16, 0.12, 0.10), step(abs(at.x), 1.9) * step(at.y, 3.7) * (1.0 - gable));
	}
	ALBEDO = pow(c, vec3(2.2)) * 0.85;
	EMISSION = vec3(1.0, 0.68, 0.30) * glow * 1.6;
	ROUGHNESS = 0.95;
	SPECULAR = 0.15;
}
"""
