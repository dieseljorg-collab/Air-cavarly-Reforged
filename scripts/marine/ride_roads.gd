class_name RideRoads
extends RefCounted
## The way by road for the driver of the player's vehicle on the Germany map (VehicleRide): the map's
## own roads between here and there, joined up, and the cheapest way along them. Only the roads in a
## strip round the straight line are read, so a drive of 10 km takes a fraction of a second to plan.
## Plain data, engine-free.

const SNAP := 4.0                     # m: road ends this close meet
## What a metre costs by class of road (as tools/germany/defense_routes.gd): tracks only when they save a lot.
const FACTOR := {1: 1.0, 2: 1.0, 3: 1.0, 4: 1.1, 5: 1.25, 6: 1.7, 7: 3.0, 9: 1.3}
const MAX_LENGTH := 12000.0           # further than this he is sent in stages (VehicleRide)
const SPREAD := 2200.0                # m either side of the straight line that roads are looked for
const SHORT := 250.0                  # closer than this he just drives there
const REACH := 0.35                   # no road that ends nearer than this share of the way: across country


## Road points from `a` to `b` (the last one is `b`), or only [b] when there is no way by road.
static func route(data: GermanyData, a: Vector2, b: Vector2) -> PackedVector2Array:
	var straight := PackedVector2Array([b])
	var length := a.distance_to(b)
	if length < SHORT or length > MAX_LENGTH:
		return straight
	var net := AStar2D.new()
	var cells := {}
	var w := data.size / data.sections
	var strip := SPREAD + length * 0.15
	for sz in data.sections:
		for sx in data.sections:
			var corner := data.origin + Vector2(sx, sz) * w
			var mid := corner + Vector2(w, w) * 0.5
			if mid.distance_to(Geometry2D.get_closest_point_to_segment(mid, a, b)) > strip + w * 0.7:
				continue
			for r: Dictionary in data.section(sx, sz)["roads"]:
				if not FACTOR.has(r["cls"]):
					continue
				var last := -1
				for q: Vector3 in r["pts"]:
					var k := _point(net, cells, corner + Vector2(q.x, q.z), float(FACTOR[r["cls"]]))
					if last >= 0 and last != k:
						net.connect_points(last, k)
					last = k
	if net.get_point_count() < 2:
		return straight
	_keep_joined(net, a, b)
	var from := net.get_closest_point(a)
	var to := net.get_closest_point(b)
	if from < 0 or to < 0 or net.get_point_position(from).distance_to(a) > length * REACH or net.get_point_position(to).distance_to(b) > length * REACH:
		return straight
	var way := net.get_point_path(from, to)
	if way.is_empty():
		return straight
	# joins the road where he meets it, not back at its nearest point
	while way.size() > 1 and way[1].distance_to(a) < way[0].distance_to(way[1]):
		way.remove_at(0)
	way = _thin(way)
	way.append(b)
	return way


static func _point(net: AStar2D, cells: Dictionary, p: Vector2, cost: float) -> int:
	var key := Vector2i((p / SNAP).round())
	for dz in range(-1, 2):
		for dx in range(-1, 2):
			var hit: int = cells.get(key + Vector2i(dx, dz), -1)
			if hit >= 0 and net.get_point_position(hit).distance_to(p) < SNAP:
				if cost < net.get_point_weight_scale(hit):
					net.set_point_weight_scale(hit, cost)
				return hit
	var id := net.get_available_point_id()
	net.add_point(id, p, cost)
	cells[key] = id
	return id


## Only the roads that hang together, and of those the net that comes nearest to both ends: a track in a
## wood leads nowhere, and the Autobahn has no junction with the lanes it crosses.
static func _keep_joined(net: AStar2D, a: Vector2, b: Vector2) -> void:
	var seen := {}
	var best := {}
	var least := INF
	for i in net.get_point_ids():
		if seen.has(i):
			continue
		var part := {i: true}
		var todo := [i]
		var from := INF
		var to := INF
		seen[i] = true
		while not todo.is_empty():
			var at: int = todo.pop_back()
			var p := net.get_point_position(at)
			from = minf(from, p.distance_to(a))
			to = minf(to, p.distance_to(b))
			for k in net.get_point_connections(at):
				if not seen.has(k):
					seen[k] = true
					part[k] = true
					todo.append(k)
		if from + to < least:
			least = from + to
			best = part
	for i in net.get_point_ids():
		if not best.has(i):
			net.remove_point(i)


## Fewer points on the straights: a truck steers from one to the next.
static func _thin(way: PackedVector2Array) -> PackedVector2Array:
	var out := PackedVector2Array([way[0]])
	for i in range(1, way.size() - 1):
		var last := out[out.size() - 1]
		if way[i].distance_to(last) < 8.0:
			continue
		var on := Geometry2D.get_closest_point_to_segment(way[i], last, way[i + 1])
		if on.distance_to(way[i]) < 0.8 and last.distance_to(way[i + 1]) < 120.0:
			continue
		out.append(way[i])
	if way.size() > 1:
		out.append(way[way.size() - 1])
	return out
