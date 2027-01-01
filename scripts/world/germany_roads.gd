class_name GermanyRoads
extends RefCounted
## The Germany map's roads, tracks and railways as strips that lie on the ground. Near the camera each strip is cut along
## the edges of the ground's own triangles, so it follows them exactly instead of hanging over dips or
## sinking into humps; only bridges and the ramps up to them leave the ground (ramps get banks of earth).
##
## All are one see-through surface per section: the edges fray out into the verge, and where roads meet the
## bigger one is painted last. The shader draws asphalt, concrete, gravel, ruts, cracks, repairs and markings.
## Runs on MapStreamer's worker thread: only reads its arguments.

const LIFT := 0.02                   # m over the ground
## A road this far over the ground (from, fully) is on a ramp to a bridge and keeps its own height.
const RAMP_FROM := 0.6
const RAMP_FULL := 1.6
## ... if there is a bridge within this many metres; elsewhere the ground was levelled and the road follows it.
const RAMP_REACH := 170.0
## Painted in this order, so the bigger road lies on top.
const ORDER := {33: 0, 32: 1, 8: 2, 10: 3, 7: 4, 6: 5, 5: 6, 4: 7, 3: 8, 2: 9, 1: 10, 9: 11, 0: 12}
## Metres of verge, kerb or ballast drawn past the road's own edge.
const VERGE := {0: 0.7, 6: 1.3, 7: 0.5, 8: 0.5, 10: 0.9, 32: 0.3, 33: 0.5}

const COLOURS := {0: Color(0.53, 0.52, 0.49), 1: Color(0.41, 0.41, 0.41), 2: Color(0.42, 0.42, 0.415), 3: Color(0.44, 0.435, 0.43),
	4: Color(0.455, 0.45, 0.44), 5: Color(0.48, 0.47, 0.45), 6: Color(0.45, 0.45, 0.44), 7: Color(0.52, 0.505, 0.47),
	8: Color(0.50, 0.44, 0.34), 9: Color(0.44, 0.44, 0.435), 10: Color(0.40, 0.365, 0.33), 32: Color(0.58, 0.57, 0.53), 33: Color(0.50, 0.42, 0.31)}
const POST_EVERY := 50.0
const BANK := Color(0.33, 0.38, 0.20)

var terrain: Terrain
var store: Array                     # the heights (Terrain.snapshot())
var step := 12.0                     # the drawn ground's grid
var _k := 1

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var uvs := PackedVector2Array()
var uv2s := PackedVector2Array()
var cols := PackedColorArray()
var idx := PackedInt32Array()

var _h: PackedFloat32Array           # the section's own heights, read directly: most points are in it
var _at := Vector2.ZERO
var _bridges := PackedVector2Array()       # bridges in and round the section, a point every 14 m or so


func _init(t: Terrain, p_store: Array, s: Vector2i, lod: int) -> void:
	terrain = t
	store = p_store
	_k = int(TerrainView.LOD_STEPS[lod])
	step = t.cell * _k
	_h = store[s.y * t.sections + s.x]
	var w := t.cell * Terrain.SECTION_CELLS
	_at = t.origin + Vector2(s) * w
	var box := Rect2(_at, Vector2(w, w)).grow(RAMP_REACH)
	for z in range(maxi(s.y - 1, 0), mini(s.y + 1, t.sections - 1) + 1):
		for x in range(maxi(s.x - 1, 0), mini(s.x + 1, t.sections - 1) + 1):
			var o := t.origin + Vector2(x, z) * w
			for r: Dictionary in t.germany.section(x, z)["roads"]:
				var on: PackedByteArray = r["bridge"]
				var i := on.find(1)
				while i != -1:
					var p: Vector3 = r["pts"][i]
					if box.has_point(o + Vector2(p.x, p.z)):
						_bridges.append(o + Vector2(p.x, p.z))
					i = on.find(1, i + 1)


func arrays() -> Array:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_TEX_UV] = uvs
	arr[Mesh.ARRAY_TEX_UV2] = uv2s
	arr[Mesh.ARRAY_COLOR] = cols
	arr[Mesh.ARRAY_INDEX] = idx
	return arr


## The ground at (x, z) as its triangles are drawn: flat between three grid points (each square is split
## from +x to +z). Terrain.height() curves between four points and can differ by some centimetres.
func drawn_height(x: float, z: float) -> float:
	var gx := (x - _at.x) / step
	var gz := (z - _at.y) / step
	var ix := int(floor(gx))
	var iz := int(floor(gz))
	var fx := gx - ix
	var fz := gz - iz
	var a: float
	var b: float
	var c: float
	var d: float
	var n := Terrain.SECTION_CELLS / _k
	if ix >= 0 and iz >= 0 and ix < n and iz < n and not _h.is_empty():
		var i := (iz * terrain.row + ix) * _k
		b = _h[i + _k]
		c = _h[i + terrain.row * _k]
		if fx + fz <= 1.0:
			a = _h[i]
			return a + (b - a) * fx + (c - a) * fz
		d = _h[i + (terrain.row + 1) * _k]
		return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)
	var ox := int(round((_at.x - terrain.origin.x) / terrain.cell)) + ix * _k
	var oz := int(round((_at.y - terrain.origin.y) / terrain.cell)) + iz * _k
	b = terrain.grid_height_in(store, ox + _k, oz)
	c = terrain.grid_height_in(store, ox, oz + _k)
	if fx + fz <= 1.0:
		a = terrain.grid_height_in(store, ox, oz)
		return a + (b - a) * fx + (c - a) * fz
	d = terrain.grid_height_in(store, ox + _k, oz + _k)
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)


## Adds road `r` (GermanyData.section) of the section whose corner is `o`. `solid` takes the ramps' banks.
func add(r: Dictionary, o: Vector3, solid: MeshBatch) -> void:
	var pts: PackedVector3Array = r["pts"]
	var bridge: PackedByteArray = r["bridge"]
	var cls: int = r["cls"]
	var half: float = float(r["width"]) * 0.5
	var wide: float = half + float(VERGE.get(cls, 0.8))
	var from: int = r["from"]
	var to: int = r["to"]
	var col: Color = COLOURS.get(cls, Color(0.4, 0.4, 0.4))
	col.a = cls / 100.0
	var along := 0.0
	var pa := Vector2.ZERO
	var pb := Vector2.ZERO
	var py := 0.0
	var praise := 0.0
	var pn := Vector3.UP
	for i in range(from, to + 1):
		var c := pts[i] + o
		var side := GermanyGround._side(pts, i) * wide
		var a := Vector2(c.x - side.x, c.z - side.z)
		var b := Vector2(c.x + side.x, c.z + side.z)
		# 0 on the ground, 1 at the road's own height
		var raise := 1.0 if bridge[i] == 1 else 0.0
		if bridge[i] == 0 and cls != GermanyData.Line.TRACK and cls < GermanyData.Line.PATROL:
			raise = smoothstep(RAMP_FROM, RAMP_FULL, c.y - drawn_height(c.x, c.z))
			if raise > 0.0:
				raise *= _near_bridge(Vector2(c.x, c.z))
		var n := terrain.normal_in(store, c.x, c.z) if raise < 1.0 else Vector3.UP
		if i > from:
			var l := pts[i - 1].distance_to(pts[i])
			var v := Vector2(along, along + l)
			along += l
			var deck := bridge[i - 1] == 1 and bridge[i] == 1
			if _k == 1 and not deck and (praise > 0.0 or raise > 0.0 or not _flat(pa, pb, a, b, half)):
				# on a ramp: as high as the road there, but never under the ground beside it
				var p0 := _on(pa, py, praise)
				var p1 := _on(pb, py, praise)
				var q0 := _on(a, c.y, raise)
				var q1 := _on(b, c.y, raise)
				_drape(pa, pb, a, b, wide, half, v, pn, n, col, [p0.y, p1.y, q0.y, q1.y] if praise > 0.0 or raise > 0.0 else [])
				if praise > 0.0 or raise > 0.0:
					_bank(solid, p0, q0, p0 - p1)
					_bank(solid, q1, p1, p1 - p0)
			elif praise == 0.0 and raise == 0.0:
				_quad(_on(pa, 0.0, 0.0), _on(pb, 0.0, 0.0), _on(a, 0.0, 0.0), _on(b, 0.0, 0.0), wide, half, v, pn, n, col, 0.0)
			else:
				var p0 := _on(pa, py, praise)
				var p1 := _on(pb, py, praise)
				var q0 := _on(a, c.y, raise)
				var q1 := _on(b, c.y, raise)
				_quad(p0, p1, q0, q1, wide, half, v, pn, n, col, 1.0 if deck else 0.0)
				if not deck:
					_bank(solid, p0, q0, p0 - p1)
					_bank(solid, q1, p1, p1 - p0)
			if cls <= GermanyData.Line.SECONDARY and _k == 1:
				var k := int(floor((along - l) / POST_EVERY)) + 1
				while k * POST_EVERY <= along:
					_posts(solid, pts[i - 1].lerp(pts[i], (k * POST_EVERY - along + l) / l) + o, side / wide * (half + (1.2 if cls > 0 else 1.5)),
						bridge[i - 1] == 0 and bridge[i] == 0 and praise == 0.0 and raise == 0.0, cls)
					k += 1
		pa = a
		pb = b
		py = c.y
		praise = raise
		pn = n


## 1 beside a bridge, 0 from RAMP_REACH on.
func _near_bridge(p: Vector2) -> float:
	var d := RAMP_REACH
	for q in _bridges:
		d = minf(d, p.distance_to(q))
	return 1.0 - smoothstep(RAMP_REACH * 0.7, RAMP_REACH, d)


## Is the ground under this stretch so even that one flat piece lies on it (to 1.2 cm)?
func _flat(a0: Vector2, b0: Vector2, a1: Vector2, b1: Vector2, half: float) -> bool:
	var ha0 := drawn_height(a0.x, a0.y)
	var hb0 := drawn_height(b0.x, b0.y)
	var ha1 := drawn_height(a1.x, a1.y)
	var hb1 := drawn_height(b1.x, b1.y)
	for q: Vector2 in ([Vector2(0.5, 0.5), Vector2(0.25, 0.5), Vector2(0.75, 0.5)] if half < 2.0 else
			[Vector2(0.5, 0.5), Vector2(0.25, 0.25), Vector2(0.25, 0.75), Vector2(0.75, 0.25), Vector2(0.75, 0.75), Vector2(0.5, 0.0), Vector2(0.5, 1.0)]):
		var p := a0.lerp(a1, q.x).lerp(b0.lerp(b1, q.x), q.y)
		if absf(lerpf(lerpf(ha0, ha1, q.x), lerpf(hb0, hb1, q.x), q.y) - drawn_height(p.x, p.y)) > 0.012:
			return false
	return true


func _on(p: Vector2, y: float, raise: float) -> Vector3:
	var g := drawn_height(p.x, p.y) if raise < 1.0 else 0.0
	return Vector3(p.x, (maxf(g, lerpf(g, y, raise)) if raise < 1.0 else y) + LIFT * (1.0 if _k == 1 else 8.0), p.y)


## The white marker posts with a black band that line every German main road, 50 m apart (none in towns).
func _posts(solid: MeshBatch, at: Vector3, side: Vector3, here: bool, cls: int) -> void:
	if not here or built_up(terrain.germany, at) > 0.1:
		return
	if GermanyLayout.near_strip(Vector2(at.x, at.z), -GermanyLayout.APPROACH):
		return                                  # taken down along the highway strip
	var yaw := atan2(-side.z, side.x)
	for sgn: float in ([-1.0, 1.0] if cls > 0 else [1.0]):
		var p := at + side * sgn
		p.y = drawn_height(p.x, p.z) - 0.05
		solid.box_rotated(p, Vector3(0.12, 0.80, 0.10), yaw, Color(0.80, 0.80, 0.78))
		solid.box_rotated(p + Vector3(0, 0.80, 0), Vector3(0.125, 0.16, 0.105), yaw, Color(0.07, 0.07, 0.07))
		solid.box_rotated(p + Vector3(0, 0.96, 0), Vector3(0.12, 0.10, 0.10), yaw, Color(0.80, 0.80, 0.78))


## Share of built-up land in the 84 m round a place (the land right along the roads doesn't count as such).
static func built_up(data: GermanyData, p: Vector3) -> float:
	var n := 0
	for j in range(-2, 3):
		for i in range(-2, 3):
			if data.cover_at(p.x + i * 21.0, p.z + j * 21.0) == GermanyData.Cover.TOWN:
				n += 1
	return n / 25.0


## Earth from a raised road's edge a-b down to the ground, outwards along `out`.
func _bank(solid: MeshBatch, a: Vector3, b: Vector3, out: Vector3) -> void:
	out.y = 0.0
	out = out.normalized()
	var foot: Array[Vector3] = []
	for p: Vector3 in [a, b]:
		var drop := p.y - drawn_height(p.x, p.z)
		var q := p + out * maxf(drop, 0.0) * 1.5
		q.y = minf(drawn_height(q.x, q.z), p.y) - 0.3
		foot.append(q)
	var dn := Vector3(0, -0.05, 0)
	if a.y - foot[0].y + b.y - foot[1].y > 0.8:
		solid.quad(a + dn, b + dn, foot[1], foot[0], BANK)
		# the road is see-through at its edges: earth under it too
		var w := -out * 1.5
		solid.quad(a + dn + w, b + dn + w, b + dn, a + dn, BANK)


func _quad(p0: Vector3, p1: Vector3, q0: Vector3, q1: Vector3, wide: float, half: float, v: Vector2, n0: Vector3, n1: Vector3, col: Color, deck: float) -> void:
	var k := verts.size()
	verts.append_array([p0, p1, q0, q1])
	norms.append_array([n0, n0, n1, n1])
	uvs.append_array([Vector2(-wide, v.x), Vector2(wide, v.x), Vector2(-wide, v.y), Vector2(wide, v.y)])
	var w := Vector2(half, deck)
	uv2s.append_array([w, w, w, w])
	cols.append_array([col, col, col, col])
	idx.append_array([k, k + 2, k + 1, k + 1, k + 2, k + 3])


## One stretch of road on the ground, cut where it crosses the edges of the ground's triangles. `tops`: on a ramp,
## the road's own height at the corners a0, b0, a1, b1.
func _drape(a0: Vector2, b0: Vector2, a1: Vector2, b1: Vector2, wide: float, half: float, v: Vector2, n0: Vector3, n1: Vector3, col: Color, tops: Array) -> void:
	# corners in grid squares, and for each (t along, s across)
	var g := [(a0 - _at) / step, (b0 - _at) / step, (b1 - _at) / step, (a1 - _at) / step]
	var polys: Array = [PackedVector2Array(g)]
	var marks: Array = [PackedVector2Array([Vector2(0, -1), Vector2(0, 1), Vector2(1, 1), Vector2(1, -1)])]
	for axis: Vector2 in [Vector2(1, 0), Vector2(0, 1), Vector2(1, 1)]:
		var lo := INF
		var hi := -INF
		for p: Vector2 in g:
			var d := p.dot(axis)
			lo = minf(lo, d)
			hi = maxf(hi, d)
		for line in range(int(floor(lo + 0.001)) + 1, int(ceil(hi - 0.001))):
			for j in polys.size():
				_cut(polys, marks, j, axis, float(line))
	var w := Vector2(half, 0.0)
	for j in polys.size():
		var poly: PackedVector2Array = polys[j]
		var mark: PackedVector2Array = marks[j]
		var base := verts.size()
		for i in poly.size():
			var x := _at.x + poly[i].x * step
			var z := _at.y + poly[i].y * step
			var t := mark[i].x
			var y := drawn_height(x, z) + LIFT
			if not tops.is_empty():
				var across := mark[i].y * 0.5 + 0.5
				y = maxf(y, lerpf(lerpf(tops[0], tops[1], across), lerpf(tops[2], tops[3], across), t))
			verts.append(Vector3(x, y, z))
			norms.append(n0.lerp(n1, t))
			uvs.append(Vector2(mark[i].y * wide, lerpf(v.x, v.y, t)))
			uv2s.append(w)
			cols.append(col)
			if i > 1:
				idx.append_array([base, base + i, base + i - 1])


## Splits polygon j at axis . p == line: one side stays in its place, the other is added at the end.
static func _cut(polys: Array, marks: Array, j: int, axis: Vector2, line: float) -> void:
	var poly: PackedVector2Array = polys[j]
	var mark: PackedVector2Array = marks[j]
	var n := poly.size()
	var d := PackedFloat32Array()
	var under := false
	var over := false
	for p in poly:
		var q := p.dot(axis) - line
		if absf(q) < 0.0005:
			q = 0.0
		under = under or q < 0.0
		over = over or q > 0.0
		d.append(q)
	if not (under and over):
		return
	var pu := PackedVector2Array()
	var mu := PackedVector2Array()
	var po := PackedVector2Array()
	var mo := PackedVector2Array()
	for i in n:
		var i2 := (i + 1) % n
		var di := d[i]
		if di <= 0.0:
			pu.append(poly[i])
			mu.append(mark[i])
		if di >= 0.0:
			po.append(poly[i])
			mo.append(mark[i])
		if di * d[i2] < 0.0:
			var f := di / (di - d[i2])
			var p := poly[i].lerp(poly[i2], f)
			var m := mark[i].lerp(mark[i2], f)
			pu.append(p)
			mu.append(m)
			po.append(p)
			mo.append(m)
	polys[j] = pu
	marks[j] = mu
	polys.append(po)
	marks.append(mo)


const SHADER := """
shader_type spatial;
render_mode blend_mix, depth_draw_never, cull_disabled, specular_schlick_ggx;

uniform sampler2D surface : filter_linear_mipmap_anisotropic, repeat_enable;
varying vec2 wpos;
varying flat float cls;
varying flat float half_w;
varying flat float deck;

void vertex() {
	wpos = VERTEX.xz;
	cls = floor(COLOR.a * 100.0 + 0.5);
	half_w = UV2.x;
	deck = UV2.y;
	// pulled a little towards the eye, so it never sinks into the ground under it
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 nearer = PROJECTION_MATRIX * vec4(eye.xyz * 0.9975, 1.0);
	POSITION = PROJECTION_MATRIX * eye;
	POSITION.z = nearer.z / nearer.w * POSITION.w;
}

float hash(vec2 p) {
	return fract(sin(dot(mod(p, 531.0), vec2(12.9898, 78.233))) * 43758.5453);
}

// a painted line of half width w at `at`, never thinner than a pixel but paler then
float line_at(float x, float at, float w, float aa) {
	return (1.0 - smoothstep(w, w + aa, abs(x - at))) * min(1.0, w * 2.0 / aa);
}

void fragment() {
	float x = UV.x;
	float y = UV.y;
	float ax = abs(x);
	float px = max(fwidth(x), 0.004);        // metres in a pixel, across and along
	float py = max(fwidth(y), 0.004);
	vec4 s = texture(surface, wpos / 2.3);
	vec4 l = texture(surface, wpos / 21.0 + 0.31);
	float close = 1.0 - smoothstep(0.05, 0.5, py);
	float e = half_w - ax;                   // metres inside the road's edge
	float a = 1.0;
	vec3 c = COLOR.rgb;
	vec3 gravel = vec3(0.50, 0.465, 0.40) * (0.60 + 0.8 * s.b);
	float rough = 0.95;
	if (cls < 7.5 || cls == 9.0) {
		float ragged = cls == 6.0 ? 0.0 : (l.a - 0.5) * 0.5 + (s.b - 0.5) * 0.25;
		float paint = 0.0;
		float worn = 0.92 - 0.55 * smoothstep(0.55, 0.85, s.a * 0.5 + s.r * 0.6) * close;
		if (cls < 0.5) {                     // Autobahn carriageway: old concrete plates, two lanes and a hard shoulder
			float lane = x < -1.1 ? 0.0 : (x < 2.9 ? 1.0 : 2.0);
			float plate = hash(vec2(floor(y / 5.0), lane + 3.0));
			c *= 0.92 + 0.12 * plate * (1.0 - smoothstep(1.0, 5.0, py)) + 0.10 * (l.a - 0.5);
			c *= 0.86 + 0.28 * mix(0.5, s.r, 0.7);
			float je = min(fract(y / 5.0), 1.0 - fract(y / 5.0)) * 5.0;
			float joint = line_at(je, 0.0, 0.02, py) * (1.0 - smoothstep(0.1, 1.0, py));
			joint = max(joint, line_at(x, -1.1 + 0.16, 0.012, px));
			joint = max(joint, line_at(x, 2.9 + 0.2, 0.012, px));
			joint = max(joint, s.g * step(0.72, plate) * 0.8);
			c = mix(c, vec3(0.17), joint * 0.7);
			// where the wheels and the oil go
			float wheel = exp(-pow((abs(x + 3.0) - 0.9) * 2.2, 2.0)) + exp(-pow((abs(x - 0.9) - 0.9) * 2.2, 2.0));
			c *= 1.0 - 0.10 * wheel - 0.10 * (exp(-pow((x + 3.0) * 2.0, 2.0)) + exp(-pow((x - 0.9) * 2.0, 2.0)));
			paint = max(line_at(x, -5.0, 0.12, px), line_at(x, 2.9, 0.12, px));
			paint = max(paint, line_at(x, -1.1, 0.08, px) * step(fract(y / 18.0), 0.334));
		} else {
			// asphalt: stones, patches, wheel tracks, cracks and repairs
			float mid = cls < 5.5 || cls == 9.0 ? half_w * 0.5 : half_w * 0.45;
			float wheel = exp(-pow((abs(ax - mid) - 0.75) * 2.4, 2.0));
			c *= (0.74 + 0.52 * s.r) * (0.90 + 0.20 * l.a);
			c *= 1.0 + 0.10 * wheel - 0.09 * exp(-pow((ax - mid) * 2.2, 2.0));
			vec2 cell = vec2(floor(y / 17.0 + 0.5 * step(0.0, x)), step(0.0, x));
			float r = hash(cell + floor(half_w * 10.0));
			vec2 q = vec2(fract(y / 17.0 + 0.5 * step(0.0, x)) * 17.0, ax);
			vec2 size = vec2(2.0 + 9.0 * fract(r * 37.0), half_w * (0.35 + 0.5 * fract(r * 91.0)));
			float in_patch = min(min(q.x - 1.0, 1.0 + size.x - q.x), min(q.y - 0.25, 0.25 + size.y - q.y));
			float has = step(cls < 3.5 ? 0.80 : 0.62, r) * (1.0 - smoothstep(0.6, 3.0, py));
			c *= 1.0 - has * smoothstep(0.0, 0.03 + px, in_patch) * 0.13;
			c *= 1.0 - has * (1.0 - smoothstep(0.03, 0.05 + px, abs(in_patch))) * 0.22;
			c *= 1.0 - 0.60 * s.g * smoothstep(0.42, 0.62, l.a);
			if (cls < 4.5 || cls == 9.0) {
				paint = line_at(ax, half_w - 0.28, 0.06, px);
				if (cls != 9.0) paint = max(paint, line_at(x, 0.0, 0.06, px) * step(fract(y / 12.0), 0.34));
			} else if (cls == 7.0) {         // yards and drives: thin asphalt, half gone back to gravel
				c = mix(c, gravel, smoothstep(0.48, 0.66, l.a) * 0.8);
			} else if (cls == 5.0) {         // lanes crumble from the sides
				ragged *= 1.7;
			}
		}
		c = mix(c, vec3(0.80), paint * worn);
		if (cls == 6.0) {                    // a street: kerb stones and a paved footway
			vec2 f = vec2(y, ax - half_w) / vec2(0.5, 0.5);
			vec2 g = abs(fract(f) - 0.5);
			float gap = smoothstep(0.46, 0.49, max(g.x, g.y)) * (1.0 - smoothstep(0.03, 0.2, py));
			vec3 slabs = vec3(0.50, 0.49, 0.46) * (0.80 + 0.25 * hash(floor(f)) * close + 0.3 * (s.r - 0.5)) * (1.0 - 0.4 * gap);
			float kerb = 1.0 - smoothstep(0.06, 0.06 + px, abs(e + 0.06));
			c = mix(c, slabs, 1.0 - smoothstep(-px, 0.0, e));
			c = mix(c, vec3(0.60, 0.59, 0.56), kerb * 0.9);
			c *= 1.0 - 0.35 * smoothstep(0.0, 0.05, e) * (1.0 - smoothstep(0.1, 0.35, e));    // dirt in the gutter
			a = smoothstep(-1.3, -1.2, e);
		} else {
			// sand and gravel at the edge, fraying out into the grass
			float in_road = smoothstep(-0.04 - px, 0.08, e + ragged * 0.4);
			float dust = (1.0 - smoothstep(0.0, 0.7, e + ragged)) * 0.35;
			c = mix(gravel, mix(c, gravel, dust), in_road);
			a = max(in_road, smoothstep(-0.75, -0.1, e + ragged) * 0.85);
			if (deck > 0.5) {                // concrete kerb on a bridge
				c = mix(vec3(0.50, 0.49, 0.46) * (0.85 + 0.3 * s.r), c, smoothstep(-px, 0.0, e));
				a = 1.0;
			}
		}
	} else if (cls == 8.0) {                 // a field track: two ruts of earth and stones, grass between
		float wob = (l.a - 0.5) * 0.55;
		float rut = abs(abs(x + wob * 0.5) - 0.78);
		float bare = 1.0 - smoothstep(0.24, 0.50, rut + (s.b - 0.5) * 0.35 - wob * 0.25);
		float trod = (1.0 - smoothstep(half_w - 0.3, half_w + 0.4, ax - wob * 0.5)) * (0.30 + 0.5 * smoothstep(0.45, 0.7, l.a));
		vec3 earth = mix(vec3(0.46, 0.41, 0.33), vec3(0.56, 0.52, 0.44), smoothstep(0.35, 0.65, l.a));
		c = earth * (0.64 + 0.72 * s.b);
		c *= 1.0 - 0.15 * bare * (1.0 - smoothstep(0.0, 0.2, rut));          // the ruts are sunk
		a = max(bare * 0.95, trod * 0.8);
		float wet = smoothstep(0.66, 0.74, 1.0 - l.a) * smoothstep(0.5, 0.9, bare) * (1.0 - smoothstep(0.05, 0.2, rut));
		c = mix(c, vec3(0.16, 0.15, 0.13), wet * 0.85);                      // puddles
		rough = mix(rough, 0.08, wet);
		a *= 1.0 - smoothstep(850.0, 1150.0, length(VERTEX));                // further off the ground's picture shows it
	} else if (cls == 10.0) {                // railway: ballast, sleepers and two rails
		c *= 0.40 + 1.2 * s.b;
		c *= 1.0 - 0.25 * (1.0 - smoothstep(0.3, 1.2, ax));
		float aa = 1.0 - smoothstep(0.10, 0.45, py);
		float sleeper = smoothstep(0.0, 0.03, 0.13 - abs(fract(y / 0.65) - 0.5) * 0.65) * step(ax, 1.3);
		c = mix(c, vec3(0.25, 0.21, 0.18) * (0.8 + 0.4 * s.r), mix(0.35 * step(ax, 1.3), sleeper, aa) * 0.9);
		float rail = line_at(ax, 0.755, 0.045, px);
		c = mix(c, vec3(0.20, 0.13, 0.09), line_at(ax, 0.755, 0.12, px) * 0.8);
		c = mix(c, vec3(0.62, 0.62, 0.63), rail);
		rough = mix(rough, 0.45, rail);
		a = smoothstep(-0.9, -0.2, e + (s.b - 0.5) * 0.5);
		if (deck > 0.5) a = 1.0;
	} else if (cls == 32.0) {                // patrol road: two rows of concrete slabs with holes
		float t = ax - 0.75;
		vec2 p = vec2(y, t);
		c *= (0.80 + 0.35 * s.r) * (0.92 + 0.12 * hash(vec2(floor(y), step(0.0, x))) * close);
		vec2 hole = abs(fract(p / vec2(0.25, 0.22)) - 0.5);
		float holes = step(max(hole.x * 0.9, hole.y), 0.20) * step(abs(t), 0.44);
		c = mix(c, vec3(0.24, 0.27, 0.14), holes * mix(0.16, 0.9, 1.0 - smoothstep(0.02, 0.12, py)));
		float gap = 1.0 - smoothstep(0.015, 0.03 + py, min(fract(y), 1.0 - fract(y)));
		c *= 1.0 - 0.4 * gap * close;
		a = 1.0 - smoothstep(0.48, 0.52 + px, abs(t) + (s.a - 0.5) * 0.1);
	} else {                                 // raked strip
		float aa = clamp(1.0 - px * 3.0, 0.0, 1.0);
		c *= (0.55 + 0.9 * s.b) * (1.0 - 0.30 * aa * (0.5 + 0.5 * sin(x * 22.0 + l.a * 3.0)));
		a = smoothstep(-0.4, 0.1, e + (l.a - 0.5) * 0.6);
	}
	c = pow(max(c, vec3(0.0)), vec3(2.2)) * 1.3;
#ifdef SNOW
	float white;                             // how much of it the snow hides
	float patchy = (l.a - 0.5) * 0.9 + (s.b - 0.5) * 0.5;
	if (cls < 7.5 || cls == 9.0) {
		// the big roads are cleared and salted: wet and dark, a bank of slush along the sides and some between the lanes.
		// Lanes, streets and yards are packed white but for the wheel tracks
		float salted = cls < 3.5 ? 1.0 : (cls < 4.5 ? 0.75 : (cls == 6.0 ? 0.35 : (cls == 7.0 ? 0.0 : 0.2)));
		float lane = cls < 0.5 ? min(abs(x + 3.0), abs(x - 0.9)) : abs(ax - half_w * 0.5);
		float track = 1.0 - smoothstep(0.35, 0.65, abs(lane - 0.78) + patchy * 0.4);
		float side = 1.0 - smoothstep(0.1, mix(1.1, 0.7, salted), e + patchy * 0.8);
		white = mix(0.92 - 0.62 * track, 0.10 + 0.30 * (1.0 - track) * smoothstep(-0.15, 0.35, patchy), salted);
		white = max(white, side * 0.95);
		c *= mix(0.85, 0.62, salted);
		rough = mix(rough, 0.45, salted * (1.0 - side));
		if (cls == 6.0) white = mix(white, 0.72 + patchy * 0.4, 1.0 - smoothstep(-0.05, 0.0, e));       // the footway
	} else if (cls == 8.0) {                 // field track: two trodden ruts in the snow
		float rut2 = abs(abs(x + (l.a - 0.5) * 0.27) - 0.78);
		c = mix(c, vec3(dot(c, vec3(0.33))), 0.6) * 0.8;
		white = 0.93 - 0.48 * (1.0 - smoothstep(0.16, 0.38, rut2 + patchy * 0.2));
	} else if (cls == 10.0) {                // railway: the rails are bare, sleepers show here and there
		white = (0.80 + patchy * 0.5) * (1.0 - line_at(ax, 0.755, 0.09, px));
	} else if (cls == 32.0) {
		white = 0.70 + patchy * 0.6;
	} else {
		white = 0.93;
	}
	c = mix(c, SNOW_COLOUR * (0.84 + 0.30 * l.a) * (cls == 8.0 ? 0.95 : 1.0), clamp(white, 0.0, 1.0));
#endif
	ALBEDO = c;
	ALPHA = a;
	ROUGHNESS = rough;
	SPECULAR = rough < 0.3 ? 0.5 : 0.15;
}
"""
