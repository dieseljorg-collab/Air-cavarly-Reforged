class_name Terrain
extends RefCounted
## The height of the ground anywhere on the map, as a grid of heights with bilinear lookup.
## Plain data with no scene nodes: the flight model, the infantry AI, the bullets and the
## camera all ask `height(x, z)`. A Unity port can bake the sections into TerrainData tiles.
##
## The 12 x 12 km map is cut into 16 x 16 sections of 768 m. A section's heights are made the
## first time something needs them (or ahead of time by MapStreamer on a background thread),
## so the game never has to build the whole map at once on a phone. Every grid point depends only
## on its own position, so sections made in any order, on any thread, join up exactly.
##
## Built from the map layout (MapLayout): rolling noise hills round the base, mountain ranges
## further out with valleys cut along the roads and the river, a ring of high mountains at the
## edge, and flat ground under the base, villages, firing positions, landing zones and roads.

## The surface of the river and the sea. One level for a whole map; the Germany map's rivers run
## downhill, so it has none (far below the ground) and draws its own.
const RIVER_LEVEL := -6.0
const NO_WATER := -500.0
static var WATER_LEVEL := RIVER_LEVEL
const SECTION_CELLS := 64        # grid cells along a section edge (768 m)
const VALLEY_CELL := 128.0       # metres between points of the coarse valley map

var size := 12288.0              # metres, edge of the square map
var cell := 12.0                 # metres between grid points
var n := 0                       # grid points along an edge
var origin := Vector2.ZERO       # world x, z of grid point (0, 0)
var sections := 0                # sections along an edge
var row := SECTION_CELLS + 1     # grid points along a section edge (shared with the neighbour)

## Map features in world x/z (see MapLayout). Zones: {center: Vector2, inner, outer, height}
var zones: Array = []
var roads: Array = []            # Array of PackedVector2Array (smoothed centre lines)
## Lines the big valleys follow through the mountains (usually the roads).
var valley_lines: Array = []
var has_river := true            # the river runs west to east along river_z(x)
## The Gulf War map: a flat gravel desert with a ridge, a wadi, dunes and the sea (see _desert)
## in place of the mountains.
var desert := false
## The Germany map: real heights and everything on them, read from a file.
var germany: GermanyData
## Sand banks and ditches: {points: PackedVector2Array, height (negative = ditch), width}. Roads cut
## through them.
var berms: Array = []

## Section heights: index sz * sections + sx -> PackedFloat32Array (row * row), empty until made.
var _sec: Array = []
var _prepared := false
var _zone_target := PackedFloat32Array()
var _road_pts := PackedVector2Array()       # every road sample that flattens the ground, in order
var _road_h := PackedFloat32Array()         # the road's smoothed height there
var _road_reach := PackedFloat32Array()     # how far out from each sample the ground is levelled
var _road_of_section: Array = []            # section -> PackedInt32Array of _road_pts indices
var _zones_of_section: Array = []           # section -> PackedInt32Array of zone indices
var _berms_of_section: Array = []           # section -> Array of [a, b, height, width] pieces
var _valley := PackedFloat32Array()         # 0..1, how much a valley floor is here
var _vn := 0

var _relief := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()
var _ranges := FastNoiseLite.new()


func _init() -> void:
	_relief.seed = 11
	_relief.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	_relief.frequency = 1.0 / 900.0
	_relief.fractal_octaves = 4
	_detail.seed = 23
	_detail.frequency = 1.0 / 140.0
	_detail.fractal_octaves = 2
	_ridge.seed = 5
	_ridge.frequency = 1.0 / 1400.0
	_ridge.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	_ridge.fractal_octaves = 4
	_ranges.seed = 61
	_ranges.frequency = 1.0 / 2600.0
	_ranges.fractal_octaves = 2


# --- lookup ------------------------------------------------------------------------------
func height(x: float, z: float) -> float:
	var gx := clampf((x - origin.x) / cell, 0.0, n - 1.001)
	var gz := clampf((z - origin.y) / cell, 0.0, n - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var sx := mini(ix / SECTION_CELLS, sections - 1)
	var sz := mini(iz / SECTION_CELLS, sections - 1)
	var h: PackedFloat32Array = _sec[sz * sections + sx]
	if h.is_empty():
		h = ensure_section(sx, sz)
	var i := (iz - sz * SECTION_CELLS) * row + ix - sx * SECTION_CELLS
	var fx := gx - ix
	var a := lerpf(h[i], h[i + 1], fx)
	var b := lerpf(h[i + row], h[i + row + 1], fx)
	return lerpf(a, b, gz - iz)


## Like height(), but reads a snapshot of the sections (see snapshot()) and never builds one:
## safe on a worker thread. Where the snapshot has no section yet it falls back to the ground
## without the road cuttings.
func height_in(store: Array, x: float, z: float) -> float:
	var gx := clampf((x - origin.x) / cell, 0.0, n - 1.001)
	var gz := clampf((z - origin.y) / cell, 0.0, n - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var sx := mini(ix / SECTION_CELLS, sections - 1)
	var sz := mini(iz / SECTION_CELLS, sections - 1)
	var h: PackedFloat32Array = store[sz * sections + sx]
	if h.is_empty():
		return point_height(x, z)
	var i := (iz - sz * SECTION_CELLS) * row + ix - sx * SECTION_CELLS
	var fx := gx - ix
	var a := lerpf(h[i], h[i + 1], fx)
	var b := lerpf(h[i + row], h[i + row + 1], fx)
	return lerpf(a, b, gz - iz)


func height_at(p: Vector3) -> float:
	return height(p.x, p.z)


func normal(x: float, z: float) -> Vector3:
	var e := cell
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()


func normal_in(store: Array, x: float, z: float) -> Vector3:
	var e := cell
	return Vector3(height_in(store, x - e, z) - height_in(store, x + e, z), 2.0 * e,
		height_in(store, x, z - e) - height_in(store, x, z + e)).normalized()


func grid_height(ix: int, iz: int) -> float:
	ix = clampi(ix, 0, n - 1)
	iz = clampi(iz, 0, n - 1)
	var sx := mini(ix / SECTION_CELLS, sections - 1)
	var sz := mini(iz / SECTION_CELLS, sections - 1)
	var h: PackedFloat32Array = _sec[sz * sections + sx]
	if h.is_empty():
		h = ensure_section(sx, sz)
	return h[(iz - sz * SECTION_CELLS) * row + ix - sx * SECTION_CELLS]


func grid_height_in(store: Array, ix: int, iz: int) -> float:
	ix = clampi(ix, 0, n - 1)
	iz = clampi(iz, 0, n - 1)
	var sx := mini(ix / SECTION_CELLS, sections - 1)
	var sz := mini(iz / SECTION_CELLS, sections - 1)
	var h: PackedFloat32Array = store[sz * sections + sx]
	if h.is_empty():
		return point_height(origin.x + ix * cell, origin.y + iz * cell)
	return h[(iz - sz * SECTION_CELLS) * row + ix - sx * SECTION_CELLS]


## True if the straight line a -> b stays above the ground (hills block sight and fire).
func clear_line(a: Vector3, b: Vector3) -> bool:
	var d := b - a
	var len := Vector2(d.x, d.z).length()
	if len < 6.0:
		return true
	var steps := int(clampf(len / 6.0, 2.0, 48.0))
	for i in range(1, steps):
		var p := a + d * (float(i) / steps)
		if p.y < height(p.x, p.z) - 0.2:
			return false
	return true


func is_water(x: float, z: float) -> bool:
	return height(x, z) < WATER_LEVEL


# --- sections ----------------------------------------------------------------------------
## Section (sx, sz) that holds world point (x, z).
func section_of(x: float, z: float) -> Vector2i:
	return Vector2i(clampi(int((x - origin.x) / (cell * SECTION_CELLS)), 0, sections - 1),
		clampi(int((z - origin.y) / (cell * SECTION_CELLS)), 0, sections - 1))


func section_center(s: Vector2i) -> Vector2:
	var w := cell * SECTION_CELLS
	return origin + Vector2((s.x + 0.5) * w, (s.y + 0.5) * w)


func has_section(s: Vector2i) -> bool:
	return not (_sec[s.y * sections + s.x] as PackedFloat32Array).is_empty()


func ready_count() -> int:
	var k := 0
	for h: PackedFloat32Array in _sec:
		if not h.is_empty():
			k += 1
	return k


## Shallow copy of the section table for a worker thread (sections are never changed once made).
func snapshot() -> Array:
	return _sec.duplicate()


## Make the section now if nobody has (main thread only).
func ensure_section(sx: int, sz: int) -> PackedFloat32Array:
	var k := sz * sections + sx
	var h: PackedFloat32Array = _sec[k]
	if h.is_empty():
		h = make_section(sx, sz)
		_sec[k] = h
	return h


## Store a section made on another thread (main thread only). Keeps the first one made.
func store_section(sx: int, sz: int, h: PackedFloat32Array) -> void:
	var k := sz * sections + sx
	if (_sec[k] as PackedFloat32Array).is_empty():
		_sec[k] = h


## Germany: forget the heights of sections further than `r` from c (height() makes them again).
func drop_far(c: Vector2, r: float) -> void:
	for sz in sections:
		for sx in sections:
			var k := sz * sections + sx
			if not (_sec[k] as PackedFloat32Array).is_empty() and section_center(Vector2i(sx, sz)).distance_to(c) > r:
				_sec[k] = PackedFloat32Array()


# --- building ----------------------------------------------------------------------------
## Set up the grid and everything the sections are made from (roads, zones, valleys). Cheap;
## nothing is made yet. Call after MapLayout.apply().
func prepare() -> void:
	n = int(size / cell) + 1
	origin = Vector2(-size * 0.5, -size * 0.5) if germany == null else germany.origin
	sections = (n - 1) / SECTION_CELLS
	row = SECTION_CELLS + 1
	_sec.clear()
	_sec.resize(sections * sections)
	for k in _sec.size():
		_sec[k] = PackedFloat32Array()
	if germany == null:
		_build_valleys()
	_zone_target.resize(zones.size())
	for k in zones.size():
		var zn: Dictionary = zones[k]
		var c: Vector2 = zn["center"]
		_zone_target[k] = zn["height"] if zn.has("height") else _natural(c.x, c.y)
	_zones_of_section.clear()
	_road_of_section.clear()
	for k in sections * sections:
		_zones_of_section.append(PackedInt32Array())
		_road_of_section.append(PackedInt32Array())
	for k in zones.size():
		var zn: Dictionary = zones[k]
		for s in _sections_touching(zn["center"], float(zn["outer"])):
			var zl: PackedInt32Array = _zones_of_section[s]
			zl.append(k)
			_zones_of_section[s] = zl          # packed arrays are values: put it back
	_prepare_berms()
	_prepare_roads()
	_prepared = true


## Make every section now (tests, tools). The game streams them instead (MapStreamer).
func build() -> void:
	if not _prepared:
		prepare()
	for sz in sections:
		for sx in sections:
			ensure_section(sx, sz)


## Make the sections within `radius` of `center` now.
func build_near(center: Vector2, radius: float) -> void:
	if not _prepared:
		prepare()
	for s in _sections_touching(center, radius):
		ensure_section(s % sections, s / sections)


func _sections_touching(c: Vector2, r: float) -> PackedInt32Array:
	var out := PackedInt32Array()
	var w := cell * SECTION_CELLS
	var x0 := clampi(int(floor((c.x - r - origin.x) / w)), 0, sections - 1)
	var x1 := clampi(int(floor((c.x + r - origin.x) / w)), 0, sections - 1)
	var z0 := clampi(int(floor((c.y - r - origin.y) / w)), 0, sections - 1)
	var z1 := clampi(int(floor((c.y + r - origin.y) / w)), 0, sections - 1)
	for sz in range(z0, z1 + 1):
		for sx in range(x0, x1 + 1):
			out.append(sz * sections + sx)
	return out


## The heights of one section (row x row points). Thread-safe: reads only what prepare() set.
func make_section(sx: int, sz: int) -> PackedFloat32Array:
	if germany:
		return germany.section(sx, sz)["heights"]
	var out := PackedFloat32Array()
	out.resize(row * row)
	var gx0 := sx * SECTION_CELLS
	var gz0 := sz * SECTION_CELLS
	var zl: PackedInt32Array = _zones_of_section[sz * sections + sx]
	var bl: Array = _berms_of_section[sz * sections + sx]
	for j in row:
		var z := origin.y + (gz0 + j) * cell
		for i in row:
			var x := origin.x + (gx0 + i) * cell
			var h := _river(x, z, _natural(x, z))
			for k in zl:
				h = _zone(k, x, z, h)
			out[j * row + i] = h
	if not bl.is_empty():
		_add_berms(bl, gx0, gz0, out)
	# roads: each sample pulls the ground near it towards the road's height, in road order
	for k in _road_of_section[sz * sections + sx]:
		var p := _road_pts[k]
		var ph := _road_h[k]
		var r := _road_reach[k]
		var ix0 := maxi(int(floor((p.x - r - origin.x) / cell)), gx0)
		var ix1 := mini(int(ceil((p.x + r - origin.x) / cell)), gx0 + SECTION_CELLS)
		var iz0 := maxi(int(floor((p.y - r - origin.y) / cell)), gz0)
		var iz1 := mini(int(ceil((p.y + r - origin.y) / cell)), gz0 + SECTION_CELLS)
		for iz in range(iz0, iz1 + 1):
			for ix in range(ix0, ix1 + 1):
				var q := Vector2(origin.x + ix * cell, origin.y + iz * cell)
				var d := q.distance_to(p)
				if d >= r:
					continue
				var w := 1.0 - smoothstep(5.0 if r < 15.0 else 11.0, r, d)
				var i := (iz - gz0) * row + ix - gx0
				out[i] = lerpf(out[i], ph, w)
	return out


## The ground at one point without the road cuttings (far terrain, fallbacks). Thread-safe.
func point_height(x: float, z: float) -> float:
	if germany:
		return germany.far_height(x, z)
	var s := section_of(x, z)
	var h := _unbermed(x, z, s)
	var bl: Array = _berms_of_section[s.y * sections + s.x]
	return h if bl.is_empty() else h + _berm(bl, x, z)


func _unbermed(x: float, z: float, s: Vector2i) -> float:
	var h := _river(x, z, _natural(x, z))
	for k in _zones_of_section[s.y * sections + s.x]:
		h = _zone(k, x, z, h)
	return h


## Sort the berms' pieces into the sections they touch.
func _prepare_berms() -> void:
	_berms_of_section.clear()
	for k in sections * sections:
		_berms_of_section.append([])
	for b: Dictionary in berms:
		var pts: PackedVector2Array = b["points"]
		var w: float = b["width"]
		for i in pts.size() - 1:
			var mid := (pts[i] + pts[i + 1]) * 0.5
			for s in _sections_touching(mid, pts[i].distance_to(pts[i + 1]) * 0.5 + w + cell):
				(_berms_of_section[s] as Array).append([pts[i], pts[i + 1], float(b["height"]), w])


## How much the sand banks (or ditches) raise the ground at (x, z). The highest bank and the deepest
## ditch win where pieces meet.
func _berm(pieces: Array, x: float, z: float) -> float:
	var p := Vector2(x, z)
	var up := 0.0
	var down := 0.0
	for e: Array in pieces:
		var a: Vector2 = e[0]
		var ab: Vector2 = e[1] - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		var d := p.distance_to(a + ab * t)
		var w: float = e[3]
		if d >= w:
			continue
		var k := float(e[2]) * (1.0 - smoothstep(w * 0.15, w, d))
		up = maxf(up, k)
		down = minf(down, k)
	return up + down


## _berm() for a whole section, piece by piece: only the samples near a piece are looked at.
func _add_berms(pieces: Array, gx0: int, gz0: int, out: PackedFloat32Array) -> void:
	var up := PackedFloat32Array()
	var down := PackedFloat32Array()
	up.resize(row * row)
	down.resize(row * row)
	for e: Array in pieces:
		var a: Vector2 = e[0]
		var b: Vector2 = e[1]
		var ab := b - a
		var w: float = e[3]
		var height: float = e[2]
		var inv := 1.0 / maxf(ab.length_squared(), 1e-6)
		var i0 := maxi(int(floor((minf(a.x, b.x) - w - origin.x) / cell)) - gx0, 0)
		var i1 := mini(int(ceil((maxf(a.x, b.x) + w - origin.x) / cell)) - gx0, SECTION_CELLS)
		var j0 := maxi(int(floor((minf(a.y, b.y) - w - origin.y) / cell)) - gz0, 0)
		var j1 := mini(int(ceil((maxf(a.y, b.y) + w - origin.y) / cell)) - gz0, SECTION_CELLS)
		for j in range(j0, j1 + 1):
			for i in range(i0, i1 + 1):
				var p := Vector2(origin.x + (gx0 + i) * cell, origin.y + (gz0 + j) * cell)
				var d := p.distance_to(a + ab * clampf((p - a).dot(ab) * inv, 0.0, 1.0))
				if d >= w:
					continue
				var k := height * (1.0 - smoothstep(w * 0.15, w, d))
				var n := j * row + i
				up[n] = maxf(up[n], k)
				down[n] = minf(down[n], k)
	for n in row * row:
		out[n] += up[n] + down[n]


func _zone(k: int, x: float, z: float, h: float) -> float:
	var zn: Dictionary = zones[k]
	var d := Vector2(x, z).distance_to(zn["center"])
	var outer: float = zn["outer"]
	if d >= outer:
		return h
	return lerpf(h, _zone_target[k], 1.0 - smoothstep(float(zn["inner"]), outer, d))


## The ground before any flattening: gentle in the middle of the map, hilly further out,
## mountain ranges beyond the old valley with valleys along the roads and the river, and high
## mountains round the edge. Inside 1.7 km it is exactly the old 6 km map.
func _natural(x: float, z: float) -> float:
	if germany:
		return germany.far_height(x, z)
	if desert:
		return _desert(x, z)
	var r := Vector2(x, z).length()
	var hill_amount := lerpf(0.12, 1.0, smoothstep(300.0, 1100.0, r))
	var base := pow(_relief.get_noise_2d(x, z) * 0.5 + 0.5, 1.5) * 95.0 * hill_amount
	base += _detail.get_noise_2d(x, z) * 4.0 * lerpf(0.4, 1.0, hill_amount)
	var v := 0.0
	if r > 1700.0:
		v = valley(x, z) * smoothstep(1700.0, 2300.0, r)
	var ridge := _ridge.get_noise_2d(x, z) * 0.5 + 0.5
	base += ridge * ridge * 140.0 * smoothstep(900.0, 2200.0, r) * (1.0 - 0.75 * v)
	var m := smoothstep(2100.0, 2900.0, r)
	if r > 3000.0:
		var ranges := smoothstep(-0.2, 0.3, _ranges.get_noise_2d(x, z))
		m *= lerpf(1.0, 0.2 + 0.8 * ranges, smoothstep(3000.0, 4200.0, r))
	m *= 1.0 - v
	m = maxf(m, smoothstep(5000.0, 5900.0, maxf(absf(x), absf(z))))
	base += m * (260.0 + 160.0 * _relief.get_noise_2d(z * 1.7, x * 1.7))
	return base


## The Gulf War map's ground: a gravel plain that climbs slowly to the west, the Mutla Ridge
## with its steep face to the south across the north, the wide shallow Wadi al-Batin in the
## west, dunes in the south-west, and the beaches of Kuwait Bay and the Gulf in the east.
func _desert(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var out := smoothstep(200.0, 1200.0, r)
	var h := 3.0 + 34.0 * smoothstep(-200.0, -6500.0, x)
	h += _relief.get_noise_2d(x * 0.7, z * 0.7) * 9.0 * out
	h += _detail.get_noise_2d(x, z) * lerpf(0.4, 1.1, out)
	# dunes: long crests across the north-west wind, gentle upwind and steep on the lee side
	var sand := GulfLayout.dunes_at(x, z)
	if sand > 0.0:
		var along := (x + z) * 0.7071 + _relief.get_noise_2d(z, x) * 260.0
		var crest := fposmod(along, 210.0) / 210.0
		var shape := smoothstep(0.0, 0.72, crest) * (1.0 - smoothstep(0.72, 1.0, crest))
		h += sand * shape * (14.0 + 9.0 * _detail.get_noise_2d(x * 0.4, z * 0.4))
	# the ridge: a cliff-like face looking south, a long back slope to the north
	var d := GulfLayout.ridge_z(x) - z                     # metres north of the foot of the face
	if d > -60.0 and d < 2600.0:
		var gullies := _ridge.get_noise_2d(x * 1.6, z * 1.6) * 45.0
		var face := smoothstep(-40.0, 210.0, d + gullies * (1.0 - smoothstep(200.0, 400.0, d)))
		var back := 1.0 - smoothstep(500.0, 2600.0, d)
		h += 78.0 * face * back * GulfLayout.ridge_at(x)
	# the wadi: a broad dry valley with a flat gravel bed
	var wd := absf(x - GulfLayout.wadi_x(z))
	if wd < 700.0:
		h -= 17.0 * (1.0 - smoothstep(130.0, 700.0, wd))
	h = maxf(h, WATER_LEVEL + 3.0)                          # no puddles inland
	# down the beach and out to sea
	var sea := GulfLayout.sea(x, z)
	if sea > -420.0:
		h = lerpf(h, WATER_LEVEL + 1.6, smoothstep(-420.0, -40.0, sea))
		h = lerpf(h, WATER_LEVEL - 14.0, smoothstep(-40.0, 420.0, sea))
	return h


## 0..1: how far into a valley floor (x, z) is (1 on a valley road or the river).
func valley(x: float, z: float) -> float:
	var v := 1.0 - smoothstep(260.0, 900.0, distance_to_river(Vector2(x, z), 900.0))
	if _vn == 0:
		return v
	var gx := clampf((x - origin.x) / VALLEY_CELL, 0.0, _vn - 1.001)
	var gz := clampf((z - origin.y) / VALLEY_CELL, 0.0, _vn - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var i := iz * _vn + ix
	var a := lerpf(_valley[i], _valley[i + 1], gx - ix)
	var b := lerpf(_valley[i + _vn], _valley[i + _vn + 1], gx - ix)
	return maxf(v, lerpf(a, b, gz - iz))


## A coarse map of how close the valley lines are, stamped from points along them.
func _build_valleys() -> void:
	_vn = int(size / VALLEY_CELL) + 1
	var dist := PackedFloat32Array()
	dist.resize(_vn * _vn)
	dist.fill(1e9)
	var reach := 750.0
	var cr := int(ceil(reach / VALLEY_CELL))
	for line: PackedVector2Array in valley_lines:
		var last := Vector2.INF
		for p in line:
			if p.length() < 1300.0 or (last != Vector2.INF and p.distance_to(last) < 80.0):
				continue
			last = p
			var cx := int(round((p.x - origin.x) / VALLEY_CELL))
			var cz := int(round((p.y - origin.y) / VALLEY_CELL))
			for iz in range(maxi(cz - cr, 0), mini(cz + cr, _vn - 1) + 1):
				for ix in range(maxi(cx - cr, 0), mini(cx + cr, _vn - 1) + 1):
					var q := origin + Vector2(ix, iz) * VALLEY_CELL
					var d := q.distance_to(p)
					var i := iz * _vn + ix
					if d < dist[i]:
						dist[i] = d
	_valley.resize(_vn * _vn)
	for i in dist.size():
		_valley[i] = 1.0 - smoothstep(220.0, reach, dist[i])


## Centre line of the river: z for a given x (it winds west to east, south of the base).
static func river_z(x: float) -> float:
	return 700.0 + 180.0 * sin(x / 520.0) + 90.0 * sin(x / 233.0 + 1.3)


## The river's flat valley floor and channel, cut into height h at (x, z).
func _river(x: float, z: float, h: float) -> float:
	if not has_river:
		return h
	var zc := river_z(x)
	if absf(z - zc) >= 280.0:
		return h
	var slope := (river_z(x + 1.0) - river_z(x - 1.0)) * 0.5
	var d := absf(z - zc) / sqrt(1.0 + slope * slope)
	if d >= 260.0:
		return h
	var bank := WATER_LEVEL + 2.0
	var vfloor := lerpf(bank, h, smoothstep(40.0, 260.0, d))
	h = minf(h, vfloor)
	var bed := WATER_LEVEL - 3.5 + 2.5 * smoothstep(0.0, 22.0, d)
	if d < 30.0:
		h = lerpf(bed, h, smoothstep(18.0, 30.0, d))
	return h


## Roads follow a smoothed version of the ground, cut into hillsides and filled over dips.
func _prepare_roads() -> void:
	_road_pts = PackedVector2Array()
	_road_h = PackedFloat32Array()
	_road_reach = PackedFloat32Array()
	var order := range(roads.size())
	if desert:                       # highways last, so a track joining one leaves no step across it
		order = order.filter(func(i: int) -> bool: return not GulfLayout.PAVED.has(i)) + GulfLayout.PAVED
	for ri: int in order:
		var road: PackedVector2Array = roads[ri]
		var reach := 26.0 if desert and GulfLayout.PAVED.has(ri) else 14.0       # the highways are wider
		# the road's own height profile, smoothed along its length
		var prof := PackedFloat32Array()
		for p in road:
			prof.append(_unbermed(p.x, p.y, section_of(p.x, p.y)))
		for pass_i in 6:
			var sm := prof.duplicate()
			for j in range(1, prof.size() - 1):
				sm[j] = (prof[j - 1] + prof[j] * 2.0 + prof[j + 1]) * 0.25
			prof = sm
		if reach > 20.0:                 # a highway climbs the ridge on an even grade, through a cutting
			for pass_i in 14:
				var sm := prof.duplicate()
				for j in range(4, prof.size() - 4):
					sm[j] = (prof[j - 4] + prof[j] * 2.0 + prof[j + 4]) * 0.25
				prof = sm
		for j in road.size():
			var p := road[j]
			if distance_to_river(p) < 45.0:
				continue          # the bridge carries it here; leave the river alone
			var k := _road_pts.size()
			_road_pts.append(p)
			_road_reach.append(reach)
			_road_h.append(maxf(prof[j], WATER_LEVEL + 1.5))
			for s in _sections_touching(p, reach + cell):
				var rl: PackedInt32Array = _road_of_section[s]
				rl.append(k)
				_road_of_section[s] = rl


## Shortest distance from p to a polyline (gives up early beyond `cap`).
static func _dist_to_line(p: Vector2, pts: PackedVector2Array, cap: float) -> float:
	var best := cap
	for j in pts.size() - 1:
		var a := pts[j]
		var b := pts[j + 1]
		# quick reject on the segment's box
		if p.x < minf(a.x, b.x) - best or p.x > maxf(a.x, b.x) + best \
				or p.y < minf(a.y, b.y) - best or p.y > maxf(a.y, b.y) + best:
			continue
		var ab := b - a
		var t := clampf((p - a).dot(ab) / maxf(ab.length_squared(), 1e-6), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


func distance_to_road(p: Vector2, cap: float = 50.0) -> float:
	var best := cap
	for road: PackedVector2Array in roads:
		best = minf(best, _dist_to_line(p, road, best))
	return best


func distance_to_river(p: Vector2, cap: float = 300.0) -> float:
	if not has_river:
		return cap
	var slope := (river_z(p.x + 1.0) - river_z(p.x - 1.0)) * 0.5
	return minf(cap, absf(p.y - river_z(p.x)) / sqrt(1.0 + slope * slope))
