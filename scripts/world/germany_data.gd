class_name GermanyData
extends RefCounted
## The Fulda Gap map's data (data/germany/fulda.bin, made by tools/germany/build_map.py from real
## heights and OpenStreetMap): one compressed blob per 768 m section with its ground heights,
## land cover, roads, rivers, border fences, buildings and single trees, plus a coarse grid of the
## whole land and 6 km past its edge for the far view.
##
## The file stays compressed in memory; section() unpacks one when it is needed and keeps the last
## few. Safe from any thread.

const PATH := "res://data/germany/fulda.bin"
const HEAD := 40                     # bytes before the section table
const KEEP := 40                     # unpacked sections kept
const CELLS := 64
const ROW := CELLS + 1

## Land cover, one byte per 12 m cell.
enum Cover { OPEN, CONIFER, BROAD, SCRUB, TOWN, WATER, ORCHARD, BARE }
## Road classes (`cls` of a road): 0 Autobahn, 1 to 3 main roads, 4 to 7 smaller, 8 field track,
## 9 slip road, 10 railway, 20 river, 30 border fence, 31 signal fence, 32 patrol road, 33 raked strip.
enum Line { AUTOBAHN, TRUNK, PRIMARY, SECONDARY, TERTIARY, LANE, STREET, SERVICE, TRACK, SLIP, RAIL,
	RIVER = 20, FENCE = 30, SIGNAL = 31, PATROL = 32, RAKED = 33 }
enum House { HOUSE, SHED, BARN, HALL, CHURCH, BLOCK }

var sections := 0
var origin := Vector2.ZERO           # world x, z of the map's north-west corner
var size := 0.0
var margin := 0.0                    # how far the far grid runs on past the edge
var far_n := 0                       # far grid points along an edge

const FAR_CELL := 96.0

var _file := PackedByteArray()
var _body := 0
var _far := PackedFloat32Array()
var _woods := PackedByteArray()      # 0..255, how wooded the land is round each far point
var _cache := {}                     # section index -> Dictionary
var _order: Array[int] = []
var _mutex := Mutex.new()


## Read the file. False if it is missing or not one of ours.
func open(path := PATH) -> bool:
	_file = FileAccess.get_file_as_bytes(path)
	if _file.size() < HEAD or _file.slice(0, 4).get_string_from_ascii() != "FGM1":
		push_error("Germany map data missing: %s" % path)
		return false
	sections = _file.decode_u32(4)
	origin = Vector2(_file.decode_float(8), _file.decode_float(12))
	size = _file.decode_float(16)
	margin = _file.decode_float(20)
	far_n = _file.decode_u32(24)
	var raw := _file.decode_u32(28)
	var packed := _file.decode_u32(32)
	var at := HEAD + sections * sections * 12
	var far := _file.slice(at, at + packed).decompress(raw, FileAccess.COMPRESSION_ZSTD)
	_body = at + packed
	_far.resize(far_n * far_n)
	for i in _far.size():
		_far[i] = far.decode_s16(i * 2) / 16.0
	_woods = far.slice(far_n * far_n * 2)
	return true


## Section (sx, sz) unpacked: {heights: PackedFloat32Array (65 x 65), cover: PackedByteArray
## (64 x 64), roads: Array, houses, trees}. See _unpack for the last three.
func section(sx: int, sz: int) -> Dictionary:
	var k := sz * sections + sx
	_mutex.lock()
	var hit: Variant = _cache.get(k)
	_mutex.unlock()
	if hit != null:
		return hit
	var d := _unpack(k)
	_mutex.lock()
	if not _cache.has(k):
		_cache[k] = d
		_order.append(k)
		if _order.size() > KEEP:
			_cache.erase(_order.pop_front())
	_mutex.unlock()
	return d


func _unpack(k: int) -> Dictionary:
	var e := HEAD + k * 12
	var at := _body + _file.decode_u32(e)
	var b := _file.slice(at, at + _file.decode_u32(e + 4)).decompress(_file.decode_u32(e + 8), FileAccess.COMPRESSION_ZSTD)
	# heights: 1/16 m, each as the step from the one before (rows from the row above)
	var h := PackedFloat32Array()
	h.resize(ROW * ROW)
	var left := 0
	var p := 0
	for j in ROW:
		left += b.decode_s16(p)
		var v := left
		h[j * ROW] = v / 16.0
		p += 2
		for i in range(1, ROW):
			v += b.decode_s16(p)
			h[j * ROW + i] = v / 16.0
			p += 2
	var cover := b.slice(p, p + CELLS * CELLS)
	p += CELLS * CELLS
	# lines: {cls, width, from, to, pts (x, y, z in the section), bridge}
	var roads := []
	var n := b.decode_u16(p)
	p += 2
	for r in n:
		var m := b.decode_u16(p + 4)
		var road := {"cls": b[p], "width": b[p + 1] / 10.0, "from": b[p + 2], "to": m - 1 - b[p + 3]}
		p += 6
		var pts := PackedVector3Array()
		pts.resize(m)
		for i in m:
			pts[i] = Vector3(b.decode_s16(p) / 16.0, b.decode_s16(p + 4) / 16.0, b.decode_s16(p + 2) / 16.0)
			p += 6
		road["pts"] = pts
		road["bridge"] = b.slice(p, p + m)
		p += m
		roads.append(road)
	# buildings: x, z, length, width, yaw, wall height, House kind
	n = b.decode_u16(p)
	p += 2
	var houses := PackedFloat32Array()
	houses.resize(n * 7)
	var q := p + n * 4
	for i in n:
		houses[i * 7] = b.decode_u16(p + i * 4) / 32.0
		houses[i * 7 + 1] = b.decode_u16(p + i * 4 + 2) / 32.0
		houses[i * 7 + 2] = b[q] * 0.5
		houses[i * 7 + 3] = b[q + 1] * 0.5
		houses[i * 7 + 4] = b[q + 2] / 256.0 * PI
		houses[i * 7 + 5] = b[q + 3] * 0.25
		houses[i * 7 + 6] = b[q + 4]
		q += 5
	p = q
	n = b.decode_u16(p)
	var trees := b.slice(p + 2, p + 2 + n * 3)
	var w := size / sections
	var corner := origin + Vector2(k % sections, k / sections) * w
	if GermanyLayout.near_strip(corner + Vector2.ONE * w * 0.5, w * 0.71):
		trees = _fell(cover, trees, corner)
	return {"heights": h, "cover": cover, "roads": roads, "houses": houses, "trees": trees}


## The approaches to the highway strip are kept free of trees: meadow in the woods' place.
func _fell(cover: PackedByteArray, trees: PackedByteArray, corner: Vector2) -> PackedByteArray:
	var cell := size / sections / CELLS
	for i in cover.size():
		if cover[i] in [Cover.CONIFER, Cover.BROAD, Cover.SCRUB, Cover.ORCHARD] \
				and GermanyLayout.on_approach(corner + (Vector2(i % CELLS, i / CELLS) + Vector2(0.5, 0.5)) * cell):
			cover[i] = Cover.OPEN
	var kept := PackedByteArray()
	for i in trees.size() / 3:
		if not GermanyLayout.on_approach(corner + Vector2(trees[i * 3], trees[i * 3 + 1]) * 3.0):
			kept.append_array(trees.slice(i * 3, i * 3 + 3))
	return kept


## Land cover at world (x, z); OPEN off the map.
func cover_at(x: float, z: float) -> int:
	var w := size / sections
	var gx := (x - origin.x) / w
	var gz := (z - origin.y) / w
	if gx < 0.0 or gz < 0.0 or gx >= sections or gz >= sections:
		return Cover.OPEN
	var c: PackedByteArray = section(int(gx), int(gz))["cover"]
	return c[int((gz - int(gz)) * CELLS) * CELLS + int((gx - int(gx)) * CELLS)]


## The ground from the coarse grid. `canopy` metres are added where the land is all forest.
func far_height(x: float, z: float, canopy := 0.0) -> float:
	var gx := clampf((x - origin.x + margin) / FAR_CELL, 0.0, far_n - 1.001)
	var gz := clampf((z - origin.y + margin) / FAR_CELL, 0.0, far_n - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var i := iz * far_n + ix
	var fx := gx - ix
	var fz := gz - iz
	var h := lerpf(lerpf(_far[i], _far[i + 1], fx), lerpf(_far[i + far_n], _far[i + far_n + 1], fx), fz)
	if canopy > 0.0:
		h += canopy * smoothstep(0.35, 0.75, _woods[int(round(gz)) * far_n + int(round(gx))] / 255.0)
	return h
