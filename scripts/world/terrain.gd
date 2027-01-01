class_name Terrain
extends RefCounted
## The height of the ground anywhere on the map, as a grid of heights with bilinear lookup.
## Plain data with no scene nodes: the flight model, the infantry AI, the bullets and the
## camera all ask `height(x, z)`. A Unity port can bake the sections into TerrainData tiles.
##
## The 37 x 37 km map is cut into 48 x 48 sections of 768 m, read from the map's file (GermanyData). A section is
## unpacked the first time something needs it (or ahead of time by MapStreamer on a background thread).

## The surface of the water. The map's rivers run downhill, so they have no one level: they are drawn on
## their own (GermanyGround), and this lies far below all ground.
const WATER_LEVEL := -500.0
const SECTION_CELLS := 64        # grid cells along a section edge (768 m)

var size := 36864.0              # metres, edge of the square map
var cell := 12.0                 # metres between grid points
var n := 0                       # grid points along an edge
var origin := Vector2.ZERO       # world x, z of grid point (0, 0)
var sections := 0                # sections along an edge
var row := SECTION_CELLS + 1     # grid points along a section edge (shared with the neighbour)

## The real heights and everything on them (set by MapLayout.apply()).
var germany: GermanyData

## Section heights: index sz * sections + sx -> PackedFloat32Array (row * row), empty until made.
var _sec: Array = []
var _prepared := false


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
## safe on a worker thread. Where the snapshot has no section yet it falls back to the coarse ground.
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


## Forget the heights of sections further than `r` from c (height() makes them again).
func drop_far(c: Vector2, r: float) -> void:
	for sz in sections:
		for sx in sections:
			var k := sz * sections + sx
			if not (_sec[k] as PackedFloat32Array).is_empty() and section_center(Vector2i(sx, sz)).distance_to(c) > r:
				_sec[k] = PackedFloat32Array()


# --- building ----------------------------------------------------------------------------
## Set up the grid. Cheap; nothing is made yet. Call after MapLayout.apply().
func prepare() -> void:
	n = int(size / cell) + 1
	origin = germany.origin
	sections = (n - 1) / SECTION_CELLS
	row = SECTION_CELLS + 1
	_sec.clear()
	_sec.resize(sections * sections)
	for k in _sec.size():
		_sec[k] = PackedFloat32Array()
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


## The heights of one section (row x row points). Thread-safe.
func make_section(sx: int, sz: int) -> PackedFloat32Array:
	return germany.section(sx, sz)["heights"]


## The ground at one point from the coarse grid (far terrain, fallbacks). Thread-safe.
func point_height(x: float, z: float) -> float:
	return germany.far_height(x, z)
