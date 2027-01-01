extends SceneTree
## Works out the Defense mode's ground (data/germany/defense.json): the three roads the Soviets come down,
## found on the map's own road network, and the eight NATO positions beside them, each on open and even
## ground with a view of the road to the east.
## Run it again after rebuilding the map: godot --headless --path . --script res://tools/germany/defense_routes.gd

const OUT := "res://data/germany/defense.json"
const SNAP := 4.0
const FACTOR := {1: 1.0, 2: 1.0, 3: 1.0, 4: 1.1, 5: 1.25, 6: 1.7, 7: 3.0, 9: 1.3}
## Places each road goes by, from the border to Fulda.
const ROADS := {
	"north": [Vector2(20946, -22977), Vector2(17658, -19435), Vector2(9420, -12771), Vector2(4730, -5237), Vector2(2900, -1500)],
	"centre": [Vector2(21666, -19335), Vector2(16088, -5845), Vector2(6669, -4006), Vector2(2900, -1100)],
	"south": [Vector2(25491, -10712), Vector2(23476, -1641), Vector2(12323, 1007), Vector2(6182, 906), Vector2(2700, -600)],
}
## Position: road, about where, how far round that to look.
const POSITIONS := [
	["RASDORF", "north", Vector2(17100, -19100)],
	["HUNFELD", "north", Vector2(10600, -13900)],
	["MARBACH", "north", Vector2(6300, -8300)],
	["HOFBIEBER", "centre", Vector2(15100, -5700)],
	["WIESEN", "centre", Vector2(10600, -5000)],
	["PETERSBERG", "centre", Vector2(7100, -4300)],
	["DIPPERZ", "south", Vector2(13100, 900)],
	["KUNZELL", "south", Vector2(8300, 700)],
]
## Towns with a garrison: every place this near one of the roads, but for those that belong to a position or to a town
## already taken (the bigger one first). Fulda is one more on each road, before the point where the battle is lost.
const TOWN_OFF := 260.0
const TOWN_GAP := 1500.0
const POSITION_GAP := 900.0
const FULDA_AT := 740.0               # m before the end of the road
const WALLS := 3
const LOOK_BACK := 900.0              # m up the road from the middle of a town its first houses are looked for
const LOOK := 1500.0
const SEEN := [300.0, 450.0, 600.0, 800.0, 1000.0, 1300.0, 1600.0]

var data: GermanyData
var ground: Terrain
var points := PackedVector2Array()
var links: Array = []                # per point: {other: cost}
var joined := PackedByteArray()       # per point: 1 on the network
var _known := {}


func _initialize() -> void:
	MapLayout.use("germany")
	ground = Terrain.new()
	MapLayout.apply(ground)
	ground.prepare()
	CombatMath.ground = ground
	data = ground.germany
	_read_roads()
	_keep_joined()
	print("%d road points" % points.size())
	var out := {"roads": {}, "positions": []}
	for id: String in ROADS:
		var way := PackedVector2Array()
		var via: Array = ROADS[id]
		for i in via.size() - 1:
			var leg := _route(_near(via[i]), _near(via[i + 1]))
			if leg.is_empty():
				push_error("no road for %s leg %d" % [id, i])
			way.append_array(leg if way.is_empty() else leg.slice(1))
		way = _tidy(way)
		out["roads"][id] = Array(way).map(func(p: Vector2) -> Array: return [snappedf(p.x, 0.1), snappedf(p.y, 0.1)])
		print("%s: %.1f km, %d points" % [id, _length(way) / 1000.0, way.size()])
	for p: Array in POSITIONS:
		var way := PackedVector2Array(out["roads"][p[1]].map(func(q: Array) -> Vector2: return Vector2(q[0], q[1])))
		var best := _place(p[2], way)
		out["positions"].append({"name": p[0], "road": p[1], "x": best[0].x, "z": best[0].y, "along": snappedf(best[1], 1.0)})
		print("%-11s %s  %.0f m from the road, %.1f km along, %d of %d seen, score %.1f" % [p[0], best[0], best[2], best[1] / 1000.0, best[3], SEEN.size(), best[4]])
	out["towns"] = _towns(out)
	var f := FileAccess.open(OUT, FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	quit()


# --- towns ----------------------------------------------------------------------------------------------------
func _towns(plan: Dictionary) -> Array:
	var places: Array = JSON.parse_string(FileAccess.get_file_as_string(GermanyLayout.PLACES))["places"]
	places.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return float(a["pop"]) > float(b["pop"]))
	var out := []
	for id: String in ROADS:
		var way := PackedVector2Array(plan["roads"][id].map(func(q: Array) -> Vector2: return Vector2(q[0], q[1])))
		var last := _length(way) - FULDA_AT
		last = _edge(way, last - 800.0, last)
		var on: Array = [["FULDA", last]]
		var taken: Array = plan["positions"].filter(func(p: Dictionary) -> bool: return p["road"] == id).map(func(p: Dictionary) -> Array: return [p["along"], POSITION_GAP])
		taken.append([last, TOWN_GAP])
		for p: Dictionary in places:
			var at := Vector2(p["x"], p["z"])
			var s := _along(way, at)
			if p["kind"] not in ["town", "village", "hamlet", "suburb"] or _at(way, s).distance_to(at) > TOWN_OFF or s > last:
				continue
			var first := _edge(way, maxf(s - LOOK_BACK, 120.0), s + 150.0)
			if first < 0.0 or taken.any(func(t: Array) -> bool: return absf(float(t[0]) - first) < float(t[1])):
				continue
			taken.append([first, TOWN_GAP])
			var title := _plain(p["name"])
			on.append([title + " TOWN" if plan["positions"].any(func(q: Dictionary) -> bool: return q["name"] == title) else title, first])
		on.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
		for t: Array in on:
			var c := _at(way, t[1])
			var walls := _walls(way, t[1], 4 if t[0] == "FULDA" else WALLS)
			print("%-18s %-7s %5.1f km, %d houses, %d walls" % [t[0], id, t[1] / 1000.0, GermanyTowns.boxes(ground, c, 70.0).size(), walls.size()], "  ", _in_the_way(way, t[1]), " in the way")
			if walls.size() < 2:
				push_error("no room for the sandbags of " + String(t[0]))
				continue
			out.append({"name": t[0], "road": id, "x": snappedf(c.x, 0.1), "z": snappedf(c.y, 0.1), "along": snappedf(t[1], 1.0),
				"walls": walls.map(func(w: Vector2) -> Array: return [snappedf(w.x, 0.1), snappedf(w.y, 0.1)])})
	return out


## Where between `from` and `to` the houses begin: some round the place, as few as can be in the fields before it,
## where the Soviets leave the road. -1: no houses there.
func _edge(way: PackedVector2Array, from: float, to: float) -> float:
	var best := -1.0
	var least := INF
	var q := from
	while q <= to:
		var near := GermanyTowns.boxes(ground, _at(way, q), 60.0).size()
		if near >= 4:
			var cost := _in_the_way(way, q) - minf(near, 10.0) * 0.5
			if cost < least:
				least = cost
				best = q
		q += 20.0
	return best


func _in_the_way(way: PackedVector2Array, s: float) -> int:
	var c := _at(way, s)
	var f := (_at(way, s - 520.0) - c).normalized()
	return DefensePost.field(ground, c, f).size()


static func _plain(name: String) -> String:
	return name.to_upper().replace("Ä", "A").replace("Ö", "O").replace("Ü", "U").replace("ß", "SS").replace("-", " ")


## Sandbags beside the road, clear of houses, road and wood, with a view of the way the enemy comes.
func _walls(way: PackedVector2Array, s: float, n: int) -> Array:
	var c := _at(way, s)
	var f := (_at(way, s - 520.0) - c).normalized()
	var r := Vector2(-f.y, f.x)
	var houses := GermanyTowns.boxes(ground, c, 130.0)
	var road: Array = []
	for g: Vector2 in _road_points(c, 130.0):
		road.append(g)
	var spots := []
	for a in range(-56, 57, 4):
		for b in range(-24, 41, 4):
			var p := c + r * a + f * b
			if houses.any(func(h: AABB) -> bool: return h.grow(3.0).has_point(Vector3(p.x, h.get_center().y, p.y))) \
					or road.any(func(g: Vector2) -> bool: return g.distance_to(p) < 6.5) \
					or data.cover_at(p.x, p.y) in [GermanyData.Cover.CONIFER, GermanyData.Cover.BROAD, GermanyData.Cover.WATER]:
				continue
			var eye := Vector3(p.x, ground.height(p.x, p.y) + 1.5, p.y)
			var seen := 0
			for far: float in [60.0, 100.0, 140.0, 180.0, 240.0, 300.0]:
				var q := _at(way, s - far)
				var to := Vector3(q.x, ground.height(q.x, q.y) + 1.4, q.y)
				seen += int(_clear(eye, to) and not houses.any(func(h: AABB) -> bool: return CombatMath.segment_hits_box(eye, to, h)))
			spots.append([seen * 9.0 - Vector2(a, b).length() * 0.5 - _rough(p, 4.0) * 6.0, p])
	spots.sort_custom(func(a: Array, b: Array) -> bool: return a[0] > b[0])
	var out := []
	for e: Array in spots:
		if out.size() < n and out.all(func(w: Vector2) -> bool: return w.distance_to(e[1]) > 10.0):
			out.append(e[1])
	return out


## Points along every road within `reach` of `c`, 3 m apart.
func _road_points(c: Vector2, reach: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var w := data.size / data.sections
	var g := Vector2i(((c - data.origin) / w).floor())
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			if g.x + dx < 0 or g.y + dz < 0 or g.x + dx >= data.sections or g.y + dz >= data.sections:
				continue
			var corner := data.origin + Vector2(g + Vector2i(dx, dz)) * w
			for r: Dictionary in data.section(g.x + dx, g.y + dz)["roads"]:
				if r["cls"] == 0 or r["cls"] > 9:
					continue
				var pts: PackedVector3Array = r["pts"]
				for i in pts.size() - 1:
					var a := corner + Vector2(pts[i].x, pts[i].z)
					var b := corner + Vector2(pts[i + 1].x, pts[i + 1].z)
					if minf(a.distance_to(c), b.distance_to(c)) > reach + 60.0:
						continue
					for k in int(a.distance_to(b) / 3.0) + 1:
						out.append(a.move_toward(b, k * 3.0))
	return out


func _read_roads() -> void:
	var w := data.size / data.sections
	for sz in data.sections:
		for sx in data.sections:
			var corner := data.origin + Vector2(sx, sz) * w
			for r: Dictionary in data.section(sx, sz)["roads"]:
				if not FACTOR.has(r["cls"]):
					continue
				var last := -1
				for q: Vector3 in r["pts"]:
					var k := _point(corner + Vector2(q.x, q.z))
					if last >= 0 and last != k:
						var c: float = points[last].distance_to(points[k]) * FACTOR[r["cls"]]
						links[last][k] = c
						links[k][last] = c
					last = k


## Only the roads that hang together: a field track in a wood leads nowhere.
func _keep_joined() -> void:
	var seen := PackedByteArray()
	seen.resize(points.size())
	var most: Array[int] = []
	for i in points.size():
		if seen[i]:
			continue
		var part: Array[int] = [i]
		seen[i] = 1
		var k := 0
		while k < part.size():
			for v: int in links[part[k]]:
				if not seen[v]:
					seen[v] = 1
					part.append(v)
			k += 1
		if part.size() > most.size():
			most = part
	joined.resize(points.size())
	for i in most:
		joined[i] = 1


func _point(p: Vector2) -> int:
	var key := Vector2i((p / SNAP).round())
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var hit: int = _known.get(key + Vector2i(dx, dz), -1)
			if hit >= 0 and points[hit].distance_to(p) < SNAP:
				return hit
	points.append(p)
	links.append({})
	_known[key] = points.size() - 1
	return points.size() - 1


func _near(p: Vector2) -> int:
	var best := -1
	var bd := INF
	for i in points.size():
		var d := points[i].distance_squared_to(p)
		if d < bd and joined[i]:
			bd = d
			best = i
	return best


## A* with a heap.
func _route(a: int, b: int) -> PackedVector2Array:
	var cost := {a: 0.0}
	var prev := {}
	var heap: Array = [[0.0, a]]
	var done := {}
	while not heap.is_empty():
		var top: Array = _pop(heap)
		var u: int = top[1]
		if done.has(u):
			continue
		done[u] = true
		if u == b:
			break
		for v: int in links[u]:
			var c: float = cost[u] + links[u][v]
			if c < float(cost.get(v, INF)):
				cost[v] = c
				prev[v] = u
				_push(heap, [c + points[v].distance_to(points[b]), v])
	var out := PackedVector2Array()
	if not done.has(b):
		return out
	var k := b
	while true:
		out.append(points[k])
		if k == a:
			break
		k = prev[k]
	out.reverse()
	return out


func _push(h: Array, e: Array) -> void:
	h.append(e)
	var i := h.size() - 1
	while i > 0 and h[(i - 1) / 2][0] > h[i][0]:
		var p := (i - 1) / 2
		var t: Array = h[p]
		h[p] = h[i]
		h[i] = t
		i = p


func _pop(h: Array) -> Array:
	var top: Array = h[0]
	var last: Array = h.pop_back()
	if h.is_empty():
		return top
	h[0] = last
	var i := 0
	while true:
		var c := i * 2 + 1
		if c >= h.size():
			break
		if c + 1 < h.size() and h[c + 1][0] < h[c][0]:
			c += 1
		if h[i][0] <= h[c][0]:
			break
		var t: Array = h[c]
		h[c] = h[i]
		h[i] = t
		i = c
	return top


## No more points than a driver needs: within 0.6 m of the road, 15 to 60 m apart.
func _tidy(way: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([way[0]])
	var i := 0
	while i < way.size() - 1:
		var j := i + 1
		while j + 1 < way.size() and way[i].distance_to(way[j + 1]) < 60.0 and _straight(way, i, j + 1):
			j += 1
		if way[j].distance_to(out[-1]) > 8.0 or j == way.size() - 1:
			out.append(way[j])
		i = j
	return out


func _straight(way: PackedVector2Array, a: int, b: int) -> bool:
	for k in range(a + 1, b):
		if Geometry2D.get_closest_point_to_segment(way[k], way[a], way[b]).distance_to(way[k]) > 0.6:
			return false
	return true


## [place, metres along the road, metres from it, road points seen, score]
func _place(about: Vector2, way: PackedVector2Array) -> Array:
	var best := [about, 0.0, 0.0, 0, -INF]
	var x := -LOOK
	while x <= LOOK:
		var z := -LOOK
		while z <= LOOK:
			var p := about + Vector2(x, z)
			z += 40.0
			var on := _along(way, p)
			var off := _at(way, on).distance_to(p)
			if off < 90.0 or off > 260.0 or not _open(p, 70.0):
				continue
			var rough := _rough(p, 60.0)
			if rough > 7.0:
				continue
			var seen := 0
			var eye := Vector3(p.x, ground.height(p.x, p.y) + 2.2, p.y)
			for s: float in SEEN:
				var q := _at(way, on - s)
				seen += int(_clear(eye, Vector3(q.x, ground.height(q.x, q.y) + 1.8, q.y)))
			var score := seen * 3.0 - rough * 0.8 - about.distance_to(p) * 0.002
			if score > best[4]:
				best = [p, on, off, seen, score]
		x += 40.0
	return best


func _open(p: Vector2, r: float) -> bool:
	for k in 25:
		var q := p + Vector2(k % 5 - 2, k / 5 - 2) * r * 0.5
		if data.cover_at(q.x, q.y) != GermanyData.Cover.OPEN:
			return false
	var w := data.size / data.sections
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var g := (p + Vector2(dx, dz) * r - data.origin) / w
			var corner := data.origin + Vector2(int(g.x), int(g.y)) * w
			var h: PackedFloat32Array = data.section(int(g.x), int(g.y))["houses"]
			for i in h.size() / 7:
				if (corner + Vector2(h[i * 7], h[i * 7 + 1])).distance_to(p) < r:
					return false
			for road: Dictionary in data.section(int(g.x), int(g.y))["roads"]:
				for q: Vector3 in road["pts"]:
					if (corner + Vector2(q.x, q.z)).distance_to(p) < 32.0:
						return false
	return true


func _rough(p: Vector2, r: float) -> float:
	var lo := INF
	var hi := -INF
	for k in 9:
		var h := ground.height(p.x + (k % 3 - 1) * r, p.y + (k / 3 - 1) * r)
		lo = minf(lo, h)
		hi = maxf(hi, h)
	return hi - lo


func _clear(a: Vector3, b: Vector3) -> bool:
	var n := int(a.distance_to(b) / 20.0)
	for i in range(1, n):
		var p := a.lerp(b, float(i) / n)
		var h := ground.height(p.x, p.z)
		if data.cover_at(p.x, p.z) in [GermanyData.Cover.CONIFER, GermanyData.Cover.BROAD]:
			h += 12.0
		if p.y < h:
			return false
	return true


# --- along a road -------------------------------------------------------------------------------------------
static func _length(way: PackedVector2Array) -> float:
	var s := 0.0
	for i in way.size() - 1:
		s += way[i].distance_to(way[i + 1])
	return s


## Metres down `way` of its point nearest to `p`.
static func _along(way: PackedVector2Array, p: Vector2) -> float:
	var best := INF
	var out := 0.0
	var s := 0.0
	for i in way.size() - 1:
		var q := Geometry2D.get_closest_point_to_segment(p, way[i], way[i + 1])
		var d := q.distance_squared_to(p)
		if d < best:
			best = d
			out = s + way[i].distance_to(q)
		s += way[i].distance_to(way[i + 1])
	return out


static func _at(way: PackedVector2Array, s: float) -> Vector2:
	s = maxf(s, 0.0)
	for i in way.size() - 1:
		var d := way[i].distance_to(way[i + 1])
		if s <= d and d > 0.0:
			return way[i].lerp(way[i + 1], s / d)
		s -= d
	return way[-1]
