class_name Terrain
extends RefCounted
## The height of the ground anywhere on the map, as a grid of heights with bilinear lookup.
## Plain data with no scene nodes: the flight model, the infantry AI, the bullets and the
## camera all ask `height(x, z)`. A Unity port can bake `heights` into a TerrainData as-is.
##
## Built from the map layout (MapLayout): rolling noise hills that grow into a ring of
## mountains at the edge, a river valley, and flat ground under the base, villages, firing
## positions, landing zones and roads.

const WATER_LEVEL := -6.0

var size := 6144.0               # metres, edge of the square map
var cell := 12.0                 # metres between grid points
var n := 0                       # grid points along an edge
var origin := Vector2.ZERO       # world x, z of grid point (0, 0)
var heights := PackedFloat32Array()

## Map features in world x/z (see MapLayout). Zones: {center: Vector2, inner, outer, height}
var zones: Array = []
var roads: Array = []            # Array of PackedVector2Array (smoothed centre lines)
var has_river := true            # the river runs west to east along river_z(x)

var _relief := FastNoiseLite.new()
var _detail := FastNoiseLite.new()
var _ridge := FastNoiseLite.new()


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


# --- lookup ------------------------------------------------------------------------------
func height(x: float, z: float) -> float:
	var gx := clampf((x - origin.x) / cell, 0.0, n - 1.001)
	var gz := clampf((z - origin.y) / cell, 0.0, n - 1.001)
	var ix := int(gx)
	var iz := int(gz)
	var fx := gx - ix
	var fz := gz - iz
	var i := iz * n + ix
	var a := lerpf(heights[i], heights[i + 1], fx)
	var b := lerpf(heights[i + n], heights[i + n + 1], fx)
	return lerpf(a, b, fz)


func height_at(p: Vector3) -> float:
	return height(p.x, p.z)


func normal(x: float, z: float) -> Vector3:
	var e := cell
	return Vector3(height(x - e, z) - height(x + e, z), 2.0 * e, height(x, z - e) - height(x, z + e)).normalized()


func grid_height(ix: int, iz: int) -> float:
	return heights[clampi(iz, 0, n - 1) * n + clampi(ix, 0, n - 1)]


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


# --- building ----------------------------------------------------------------------------
## Fill the grid. Takes about a second on a phone (GDScript loop over 263k points).
func build() -> void:
	n = int(size / cell) + 1
	origin = Vector2(-size * 0.5, -size * 0.5)
	heights.resize(n * n)
	var zone_targets := []
	for zn in zones:
		var c: Vector2 = zn["center"]
		zone_targets.append(zn["height"] if zn.has("height") else _natural(c.x, c.y))
	for iz in n:
		var z := origin.y + iz * cell
		for ix in n:
			var x := origin.x + ix * cell
			heights[iz * n + ix] = _natural(x, z)
	_carve_river()
	_flatten_zones(zone_targets)
	_flatten_roads()


## The ground before any flattening: gentle in the middle of the map, hilly further out and
## mountains around the edge.
func _natural(x: float, z: float) -> float:
	var r := Vector2(x, z).length()
	var hill_amount := lerpf(0.12, 1.0, smoothstep(300.0, 1100.0, r))
	var base := pow(_relief.get_noise_2d(x, z) * 0.5 + 0.5, 1.5) * 95.0 * hill_amount
	base += _detail.get_noise_2d(x, z) * 4.0 * lerpf(0.4, 1.0, hill_amount)
	var ridge := _ridge.get_noise_2d(x, z) * 0.5 + 0.5
	base += ridge * ridge * 140.0 * smoothstep(900.0, 2200.0, r)
	base += smoothstep(2100.0, 2900.0, r) * (260.0 + 160.0 * _relief.get_noise_2d(z * 1.7, x * 1.7))
	return base


## Centre line of the river: z for a given x (it winds west to east, south of the base).
static func river_z(x: float) -> float:
	return 700.0 + 180.0 * sin(x / 520.0) + 90.0 * sin(x / 233.0 + 1.3)


func _carve_river() -> void:
	if not has_river:
		return
	for ix in n:
		var x := origin.x + ix * cell
		var zc := river_z(x)
		var slope := (river_z(x + 1.0) - river_z(x - 1.0)) * 0.5
		var k := 1.0 / sqrt(1.0 + slope * slope)
		var z0 := int(floor((zc - 280.0 - origin.y) / cell))
		var z1 := int(ceil((zc + 280.0 - origin.y) / cell))
		for iz in range(maxi(z0, 0), mini(z1, n - 1) + 1):
			var z := origin.y + iz * cell
			var d := absf(z - zc) * k
			if d >= 260.0:
				continue
			var i := iz * n + ix
			var h := heights[i]
			var bank := WATER_LEVEL + 2.0
			# a wide flat valley floor, then the channel
			var valley := lerpf(bank, h, smoothstep(40.0, 260.0, d))
			h = minf(h, valley)
			var bed := WATER_LEVEL - 3.5 + 2.5 * smoothstep(0.0, 22.0, d)
			if d < 30.0:
				h = lerpf(bed, h, smoothstep(18.0, 30.0, d))
			heights[i] = h


func _flatten_zones(targets: Array) -> void:
	for k in zones.size():
		var zn: Dictionary = zones[k]
		var c: Vector2 = zn["center"]
		var inner: float = zn["inner"]
		var outer: float = zn["outer"]
		var target: float = targets[k]
		var x0 := int(floor((c.x - outer - origin.x) / cell))
		var x1 := int(ceil((c.x + outer - origin.x) / cell))
		var z0 := int(floor((c.y - outer - origin.y) / cell))
		var z1 := int(ceil((c.y + outer - origin.y) / cell))
		for iz in range(maxi(z0, 0), mini(z1, n - 1) + 1):
			for ix in range(maxi(x0, 0), mini(x1, n - 1) + 1):
				var p := Vector2(origin.x + ix * cell, origin.y + iz * cell)
				var d := p.distance_to(c)
				if d >= outer:
					continue
				var w := 1.0 - smoothstep(inner, outer, d)
				var i := iz * n + ix
				heights[i] = lerpf(heights[i], target, w)


## Roads follow a smoothed version of the ground, cut into hillsides and filled over dips.
func _flatten_roads() -> void:
	for road: PackedVector2Array in roads:
		# the road's own height profile, smoothed along its length
		var prof := PackedFloat32Array()
		for p in road:
			prof.append(height(p.x, p.y))
		for pass_i in 6:
			var sm := prof.duplicate()
			for j in range(1, prof.size() - 1):
				sm[j] = (prof[j - 1] + prof[j] * 2.0 + prof[j + 1]) * 0.25
			prof = sm
		for j in road.size():
			var p := road[j]
			if distance_to_river(p) < 45.0:
				continue          # the bridge carries it here; leave the river alone
			var ph := maxf(prof[j], WATER_LEVEL + 1.5)
			var r := 14.0
			var ix0 := int(floor((p.x - r - origin.x) / cell))
			var iz0 := int(floor((p.y - r - origin.y) / cell))
			for iz in range(maxi(iz0, 0), mini(iz0 + 4, n - 1) + 1):
				for ix in range(maxi(ix0, 0), mini(ix0 + 4, n - 1) + 1):
					var q := Vector2(origin.x + ix * cell, origin.y + iz * cell)
					var d := q.distance_to(p)
					if d >= r:
						continue
					var w := 1.0 - smoothstep(5.0, r, d)
					var i := iz * n + ix
					heights[i] = lerpf(heights[i], ph, w)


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
