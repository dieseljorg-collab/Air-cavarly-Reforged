class_name RoadRouter
extends RefCounted
## Finds a way for a ground vehicle from A to B: out of the FOB through one of its gates, along
## the roads where that is quicker, and cross-country for the rest. Plain data and logic, no
## scene nodes, so it ports to Unity as a plain C# class.
##
## The graph is small: a node every ROAD_STEP points along each smoothed road, the inside and
## outside of every gate, plus the start and goal of each query. Roads cost their length, going
## cross-country costs OFF_ROAD times the distance, and no leg may go through the edge of the base
## except at a gate. The vehicle's own obstacle steering (VehicleBrain._plan_detour) handles
## tents, containers and buildings on each leg.

const ROAD_REACH := 8000.0    # only the roads this near to the base: nobody drives further
const ROAD_STEP := 5          # smoothed roads have a point every 12 m: a node every 60 m
const OFF_ROAD := 2.0         # cross-country costs this much more than the road
const JUNCTION := 32.0        # nodes of two roads this close are joined
const GATE_DEPTH := 15.0      # the inside and outside gate points are this far from the wall
const GATE_MARGIN := 2.5      # a leg must pass this far inside the gate posts
const GATE_SQUARE := 0.8      # and go through no more than ~37 degrees off straight out

var wall := Rect2()           # the base perimeter (x, z)
var gates: Array = []         # {"at": Vector2 on the wall, "width": float, "out": Vector2}
var nodes := PackedVector2Array()
var links: Array = []         # per node: Array of [other node, cost]


static func from_layout() -> RoadRouter:
	var roads: Array = []
	for r: Array in MapLayout.ROADS if MapLayout.fighting else []:
		var part := []
		for p: Vector2 in r:
			if p.distance_to(MapLayout.FOB) < ROAD_REACH:
				part.append(p)
			elif part.size() > 1:
				break
			else:
				part.clear()
		if part.size() > 1:
			roads.append(MapLayout.smooth_path(part, 12.0))
	return RoadRouter.new(roads, MapLayout.FOB_WALL, MapLayout.FOB_GATES)


func _init(roads: Array, p_wall: Rect2, p_gates: Array) -> void:
	wall = p_wall
	gates = p_gates
	var road_of: Array[int] = []
	for ri in roads.size():
		var road: PackedVector2Array = roads[ri]
		var prev := -1
		for j in road.size():
			if j % ROAD_STEP != 0 and j != road.size() - 1:
				continue
			var n := _add_node(road[j])
			road_of.append(ri)
			if prev >= 0:
				_link(prev, n, nodes[prev].distance_to(nodes[n]))
			prev = n
	var cells := {}                # Vector2i (JUNCTION m) -> the nodes in it
	for a in nodes.size():
		var c := Vector2i((nodes[a] / JUNCTION).floor())
		for dx in [-1, 0, 1]:
			for dy in [-1, 0, 1]:
				for b: int in cells.get(c + Vector2i(dx, dy), []):
					if road_of[a] != road_of[b] and nodes[a].distance_to(nodes[b]) < JUNCTION:
						_link(a, b, nodes[a].distance_to(nodes[b]))
		if not cells.has(c):
			cells[c] = []
		cells[c].append(a)
	# every gate: a point just inside and one just outside, joined through the opening
	var gate_nodes: Array[int] = []
	for g in gates:
		var at: Vector2 = g["at"]
		var out: Vector2 = g["out"]
		var i := _add_node(at - out * GATE_DEPTH)
		var o := _add_node(at + out * GATE_DEPTH)
		_link(i, o, GATE_DEPTH * 2.0)
		gate_nodes.append(i)
		gate_nodes.append(o)
	for g in gate_nodes:
		for n in gate_nodes[0] if not gate_nodes.is_empty() else 0:
			if not crosses_wall(nodes[g], nodes[n]):
				_link(g, n, nodes[g].distance_to(nodes[n]) * OFF_ROAD)
	# inside the base the ground is open: the gates are joined to each other
	for a in gate_nodes:
		for b in gate_nodes:
			if a < b and wall.has_point(nodes[a]) and wall.has_point(nodes[b]):
				_link(a, b, nodes[a].distance_to(nodes[b]) * OFF_ROAD)


## The way from `from` to `to`, as points to drive through (the last one is `to`).
func route(from: Vector2, to: Vector2) -> PackedVector2Array:
	var m := nodes.size()
	var s := m
	var g := m + 1
	var pos := nodes.duplicate()
	pos.append(from)
	pos.append(to)
	# Dijkstra; the start and goal join every node they can reach without going through the wall
	var dist := PackedFloat32Array()
	dist.resize(m + 2)
	dist.fill(INF)
	var prev := PackedInt32Array()
	prev.resize(m + 2)
	prev.fill(-1)
	var done := PackedByteArray()
	done.resize(m + 2)
	dist[s] = 0.0
	# the nodes still to look at, nearest first (a heap of [cost, node])
	var heap: Array = [[0.0, s]]
	while not heap.is_empty():
		var u: int = _pop(heap)[1]
		if u == g:
			break
		if done[u] == 1:
			continue
		done[u] = 1
		var out: Array = []
		if u == s:
			for n in m:
				if not crosses_wall(from, nodes[n]):
					out.append([n, from.distance_to(nodes[n]) * OFF_ROAD])
			if not crosses_wall(from, to):
				out.append([g, from.distance_to(to) * OFF_ROAD])
		else:
			out = links[u]
		for e in out:
			_try(u, e[0], dist[u] + float(e[1]), dist, prev, heap)
		if u < m and dist[u] + nodes[u].distance_to(to) * OFF_ROAD < dist[g] and not crosses_wall(nodes[u], to):
			_try(u, g, dist[u] + nodes[u].distance_to(to) * OFF_ROAD, dist, prev, heap)
	var path := PackedVector2Array()
	if prev[g] < 0:
		path.append(to)               # no way found: straight there, and steer round what is hit
		return path
	var k := g
	while k != s and k >= 0:
		path.insert(0, pos[k])
		k = prev[k]
	return path


static func _try(u: int, v: int, c: float, dist: PackedFloat32Array, prev: PackedInt32Array, heap: Array) -> void:
	if c >= dist[v]:
		return
	dist[v] = c
	prev[v] = u
	var k := heap.size()
	heap.append([c, v])
	while k > 0 and heap[(k - 1) / 2][0] > c:
		heap[k] = heap[(k - 1) / 2]
		k = (k - 1) / 2
	heap[k] = [c, v]


static func _pop(heap: Array) -> Array:
	var top: Array = heap[0]
	var last: Array = heap.pop_back()
	var n := heap.size()
	if n == 0:
		return top
	var k := 0
	while true:
		var c := k * 2 + 1
		if c >= n:
			break
		if c + 1 < n and heap[c + 1][0] < heap[c][0]:
			c += 1
		if heap[c][0] >= last[0]:
			break
		heap[k] = heap[c]
		k = c
	heap[k] = last
	return top


## True if the leg a -> b goes through the base perimeter anywhere but well inside a gate and
## more or less square to it.
func crosses_wall(a: Vector2, b: Vector2) -> bool:
	var x0 := wall.position.x
	var x1 := wall.end.x
	var z0 := wall.position.y
	var z1 := wall.end.y
	# north and south walls (constant z), then west and east (constant x)
	for z in [z0, z1]:
		var hit := _cross(a.y, b.y, z)
		if hit >= 0.0:
			var x := lerpf(a.x, b.x, hit)
			if x >= x0 - 1.0 and x <= x1 + 1.0 and not _in_gate(Vector2(x, z), true, a, b):
				return true
	for x in [x0, x1]:
		var hit := _cross(a.x, b.x, x)
		if hit >= 0.0:
			var z := lerpf(a.y, b.y, hit)
			if z >= z0 - 1.0 and z <= z1 + 1.0 and not _in_gate(Vector2(x, z), false, a, b):
				return true
	return false


## Where along a leg from value u to v the line at `w` is crossed (0..1), or -1.
static func _cross(u: float, v: float, w: float) -> float:
	if (u - w) * (v - w) > 0.0 or u == v:
		return -1.0
	return (w - u) / (v - u)


func _in_gate(p: Vector2, along_x: bool, a: Vector2, b: Vector2) -> bool:
	var dir := (b - a).normalized()
	if absf(dir.y if along_x else dir.x) < GATE_SQUARE:
		return false
	for g in gates:
		var at: Vector2 = g["at"]
		var half := float(g["width"]) * 0.5 - GATE_MARGIN
		if along_x and absf(at.y - p.y) < 0.5 and absf(at.x - p.x) <= half:
			return true
		if not along_x and absf(at.x - p.x) < 0.5 and absf(at.y - p.y) <= half:
			return true
	return false


func _add_node(p: Vector2) -> int:
	nodes.append(p)
	links.append([])
	return nodes.size() - 1


func _link(a: int, b: int, cost: float) -> void:
	links[a].append([b, cost])
	links[b].append([a, cost])
