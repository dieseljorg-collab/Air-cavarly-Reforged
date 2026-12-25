class_name FieldFinder
extends RefCounted
## Finds open, fairly level ground on the Germany map for things a mission puts there: a battery in a field, a
## landing zone behind the border. Reads the map's data (GermanyData), so it works before the sections are loaded.

const STEP := 12.0                   # m between looks, one cell of the land cover


## `n` places within `radius` of `at`, at least `apart` from each other and from those in `taken`, each with `room`
## metres of open ground round it. Fewer if the land does not have them. `ok`: one more test, (Vector2) -> bool.
static func find(t: Terrain, at: Vector2, radius: float, n: int, room: float, apart: float, rng: RandomNumberGenerator,
		taken: Array = [], ok := Callable()) -> Array[Vector2]:
	var out: Array[Vector2] = []
	for try in 1200:
		if out.size() >= n:
			break
		var p := at + Vector2.from_angle(rng.randf() * TAU) * radius * sqrt(rng.randf())
		if (out + taken).any(func(q: Vector2) -> bool: return q.distance_to(p) < apart):
			continue
		if open(t, p, room) and (not ok.is_valid() or ok.call(p)):
			out.append(p)
	return out


## Nothing but fields and meadows within `room` of `p`, no house, no road, and no steeper than about 1 in 8.
static func open(t: Terrain, p: Vector2, room: float) -> bool:
	var d := t.germany
	if d == null:
		return true
	var n := int(ceil(room / STEP))
	for i in range(-n, n + 1):
		for j in range(-n, n + 1):
			var q := p + Vector2(i, j) * STEP
			if q.distance_to(p) <= room and not d.cover_at(q.x, q.y) in [GermanyData.Cover.OPEN, GermanyData.Cover.BARE]:
				return false
	var h := t.height(p.x, p.y)
	for k in 8:
		var q := p + Vector2.from_angle(k * TAU / 8.0) * room
		if absf(t.height(q.x, q.y) - h) > room * 0.12:
			return false
	return _clear_of_lines(d, p, room)


## No house or road of the sections it touches comes nearer than `room` (roads: half of it).
static func _clear_of_lines(d: GermanyData, p: Vector2, room: float) -> bool:
	var w := d.size / d.sections
	var a := ((p - Vector2.ONE * room - d.origin) / w).floor()
	var b := ((p + Vector2.ONE * room - d.origin) / w).floor()
	for sx in range(int(a.x), int(b.x) + 1):
		for sz in range(int(a.y), int(b.y) + 1):
			if sx < 0 or sz < 0 or sx >= d.sections or sz >= d.sections:
				return false
			var corner := d.origin + Vector2(sx, sz) * w
			var s := d.section(sx, sz)
			var houses: PackedFloat32Array = s["houses"]
			for i in houses.size() / 7:
				if (corner + Vector2(houses[i * 7], houses[i * 7 + 1])).distance_to(p) < room + 12.0:
					return false
			for r: Dictionary in s["roads"]:
				var pts: PackedVector3Array = r["pts"]
				for i in pts.size() - 1:
					var q := Geometry2D.get_closest_point_to_segment(p - corner, Vector2(pts[i].x, pts[i].z), Vector2(pts[i + 1].x, pts[i + 1].z))
					if q.distance_to(p - corner) < room * 0.5 + 5.0:
						return false
	return true


## How many of twelve directions a crew hovering `up` metres over the ground, `far` metres away, sees `p` from.
static func seen_from(t: Terrain, p: Vector2, far: float, up: float) -> int:
	var n := 0
	var at := Vector3(p.x, t.height(p.x, p.y) + 2.0, p.y)
	for k in 12:
		var q := p + Vector2.from_angle(k * TAU / 12.0) * far
		n += int(t.clear_line(at, Vector3(q.x, t.height(q.x, q.y) + up, q.y)))
	return n
