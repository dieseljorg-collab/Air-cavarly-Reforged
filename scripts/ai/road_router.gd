class_name RoadRouter
extends RefCounted
## Finds a way for a ground vehicle from A to B: out of the FOB through one of its gates, along
## the dirt roads where that is quicker, and cross-country for the rest. Plain data and logic, no
## scene nodes, so it ports to Unity as a plain C# class.
##
## The graph is small: a node every ROAD_STEP points along each smoothed road, the inside and
## outside of every gate, plus the start and goal of each query. Roads cost their length, going
## cross-country costs OFF_ROAD times the distance, and no leg may go through the HESCO wall
## except at a gate. The vehicle's own obstacle steering (VehicleBrain._plan_detour) handles
## tents, containers and buildings on each leg.

const ROAD_STEP := 5          # smoothed roads have a point every 8 m: a node every 40 m
const OFF_ROAD := 1.6         # cross-country costs this much more than the road
const JUNCTION := 25.0        # nodes of two roads this close are joined
const GATE_DEPTH := 15.0      # the inside and outside gate points are this far from the wall
const GATE_LINK := 150.0      # gate points join road nodes this close
const GATE_MARGIN := 2.5      # a leg must pass this far inside the gate posts
const GATE_SQUARE := 0.8      # and go through no more than ~37 degrees off straight out

var wall := Rect2()           # the base perimeter (x, z)
var gates: Array = []         # {"at": Vector2 on the wall, "width": float, "out": Vector2}
var nodes := PackedVector2Array()
var links: Array = []         # per node: Array of [other node, cost]


static func from_layout() -> RoadRouter:
	var roads: Array = []
	for r in MapLayout.ROADS if not MapLayout.peaceful() else []:
		roads.append(MapLayout.smooth_path(r, 8.0))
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
	var road_nodes := nodes.size()
	for a in road_nodes:
		for b in range(a + 1, road_nodes):
			if road_of[a] != road_of[b] and nodes[a].distance_to(nodes[b]) < JUNCTION:
				_link(a, b, nodes[a].distance_to(nodes[b]))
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
		for n in nodes.size():
			if n != g and nodes[n].distance_to(nodes[g]) < GATE_LINK and not crosses_wall(nodes[g], nodes[n]):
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
	var goal_links: Array = []
	for n in m:
		if not crosses_wall(nodes[n], to):
			goal_links.append([n, nodes[n].distance_to(to) * OFF_ROAD])
	while true:
		var u := -1
		var best := INF
		for k in m + 2:
			if done[k] == 0 and dist[k] < best:
				best = dist[k]
				u = k
		if u < 0 or u == g:
			break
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
			var v: int = e[0]
			var c: float = dist[u] + float(e[1])
			if c < dist[v]:
				dist[v] = c
				prev[v] = u
		if u < m:
			for e in goal_links:
				if e[0] == u and dist[u] + float(e[1]) < dist[g]:
					dist[g] = dist[u] + float(e[1])
					prev[g] = u
	var path := PackedVector2Array()
	if prev[g] < 0:
		path.append(to)               # no way found: straight there, and steer round what is hit
		return path
	var k := g
	while k != s and k >= 0:
		path.insert(0, pos[k])
		k = prev[k]
	return path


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
