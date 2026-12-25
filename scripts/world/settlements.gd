class_name Settlements
extends Node3D
## Everything built by people: the forward operating base round the helipad, the mud-brick
## villages (walled compounds, flat-roofed houses, market stalls, wrecks), and the landing zone
## markers. Each place is one mesh (one draw call).
##
## Every wall, house and wreck is also an axis-aligned box in `obstacles`, which the infantry
## AI uses for line of sight, cover and walking round things, and the door-gun rounds stop on.
## `roof_height()` lets the helicopter land on flat roofs instead of sinking through them.
##
## Walls, houses, sandbags and crates in the villages and outposts can be knocked down: each is
## registered with `destructibles` (Destructibles) along with the vertices it was drawn with.

const ADOBE := [Color(0.66, 0.56, 0.42), Color(0.62, 0.52, 0.39), Color(0.70, 0.61, 0.47), Color(0.58, 0.50, 0.40)]
const HESCO := Color(0.62, 0.56, 0.42)
const DARK := Color(0.12, 0.1, 0.09)
const WOOD := Color(0.4, 0.3, 0.2)

var terrain: Terrain
var obstacles: Array[AABB] = []
var fields: Array[Rect2] = []        # farmland plots (kept clear of trees)
## Every house window, for the lamps lit in them at night: centre and which way it faces (+1 = +Z).
var windows := PackedVector3Array()
var window_facing := PackedFloat32Array()
var _roofs := {}                     # Vector2i (32 m cell) -> Array of AABB
var _rng := RandomNumberGenerator.new()
## What heavy weapons can knock down (and what rockets burst on).
var destructibles: Destructibles
## Landing zone smoke is drawn this far out. Beyond it the particles are switched off: a particle
## system goes on simulating every frame even where its visibility range hides it.
const SMOKE_RANGE := 2500.0
var _smokes: Array[CPUParticles3D] = []
var _smoke_t := 0.0
var _place := -1                     # the Destructibles place the batch being built goes to


func build(t: Terrain) -> void:
	terrain = t
	_rng.seed = 2026
	destructibles = Destructibles.new()
	destructibles.name = "Destructibles"
	destructibles.settlements = self
	destructibles.obstacle_list = obstacles
	add_child(destructibles)
	_place = destructibles.begin_place()
	if t.germany:                               # its towns are streamed (GermanyTowns)
		GermanyScenery.new(self).build()
		for lz in MapLayout.LANDING_ZONES:
			_build_lz(lz)
		destructibles.register_rest(obstacles)
		return
	_build_fob()
	var gulf: GulfScenery = GulfScenery.new(self) if t.desert else null
	for v in MapLayout.VILLAGES:
		if gulf:
			gulf.town(v)
		else:
			_build_village(v)
	for s in MapLayout.SITES:
		if gulf and s["kind"] == "outpost":
			gulf.outpost(s)
		elif s["kind"] == "outpost":
			_build_outpost(s["center"])
	for lz in MapLayout.LANDING_ZONES:
		_build_lz(lz)
	if gulf:
		gulf.countryside()
	_build_fields()
	destructibles.register_rest(obstacles)      # the base and wrecks: never fall, stop rockets


## A roof that fell in (Destructibles): nothing to land on there any more.
func remove_roof(box: AABB) -> void:
	for cz in range(int(floor(box.position.z / 32.0)), int(floor(box.end.z / 32.0)) + 1):
		for cx in range(int(floor(box.position.x / 32.0)), int(floor(box.end.x / 32.0)) + 1):
			var key := Vector2i(cx, cz)
			if _roofs.has(key):
				(_roofs[key] as Array).erase(box)


func add_roof(box: AABB) -> void:
	_add_roof(box)


## Highest flat roof under (x, z), or -INF.
func roof_height(x: float, z: float) -> float:
	var key := Vector2i(int(floor(x / 32.0)), int(floor(z / 32.0)))
	if not _roofs.has(key):
		return -INF
	var best := -INF
	for box: AABB in _roofs[key]:
		if x >= box.position.x and x <= box.end.x and z >= box.position.z and z <= box.end.z:
			best = maxf(best, box.end.y)
	return best


## Flat roofs (their boxes) with any part within `r` metres of (x, z) on the ground plan:
## where enemy snipers climb up to watch the sky over a village.
func roofs_near(c: Vector3, r: float) -> Array:
	var out: Array = []
	var seen := {}
	for cz in range(int(floor((c.z - r) / 32.0)), int(floor((c.z + r) / 32.0)) + 1):
		for cx in range(int(floor((c.x - r) / 32.0)), int(floor((c.x + r) / 32.0)) + 1):
			for box: AABB in _roofs.get(Vector2i(cx, cz), []):
				if seen.has(box):
					continue
				seen[box] = true
				var nx := clampf(c.x, box.position.x, box.end.x)
				var nz := clampf(c.z, box.position.z, box.end.z)
				if Vector2(nx - c.x, nz - c.z).length() <= r:
					out.append(box)
	return out


# --- helpers ------------------------------------------------------------------------------
func _ground(x: float, z: float, sx: float, sz: float) -> float:
	var h := terrain.height(x, z)
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		h = minf(h, terrain.height(x + c.x * sx * 0.5, z + c.y * sz * 0.5))
	return h


## A solid box standing on the ground at (x, z): drawn, an obstacle, and a roof if asked.
func _solid(b: MeshBatch, x: float, z: float, size: Vector3, col: Color, roof := false, top_col := Color(0, 0, 0, 0)) -> AABB:
	var g := _ground(x, z, size.x, size.z) - 0.4
	var top := terrain.height(x, z) + size.y
	var s := Vector3(size.x, top - g, size.z)
	b.box(Vector3(x, g, z), s, col, top_col)
	var box := AABB(Vector3(x - size.x * 0.5, g, z - size.z * 0.5), s)
	obstacles.append(box)
	if roof:
		_add_roof(box)
	return box


func _add_roof(box: AABB) -> void:
	for cz in range(int(floor(box.position.z / 32.0)), int(floor(box.end.z / 32.0)) + 1):
		for cx in range(int(floor(box.position.x / 32.0)), int(floor(box.end.x / 32.0)) + 1):
			var key := Vector2i(cx, cz)
			if not _roofs.has(key):
				_roofs[key] = []
			_roofs[key].append(box)


func _finish(b: MeshBatch, node_name: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = b.commit(MeshBatch.vertex_color_material())
	mi.visibility_range_end = 4500.0       # the map is 12 km across: far villages are not drawn
	mi.visibility_range_end_margin = 200.0
	add_child(mi)
	destructibles.finish_place(_place, mi, b)
	_place = destructibles.begin_place()


## A wall from a to b (axis-aligned), with an opening of `gap` metres centred at `gap_at`
## (0..1 along it, or < 0 for none).
func _wall(b: MeshBatch, a: Vector2, c: Vector2, height: float, thick: float, col: Color, gap_at := -1.0, gap := 3.6) -> void:
	var length := a.distance_to(c)
	if gap_at < 0.0:
		_wall_piece(b, a, c, height, thick, col)
		return
	var g0 := a.lerp(c, clampf(gap_at - gap * 0.5 / length, 0.0, 1.0))
	var g1 := a.lerp(c, clampf(gap_at + gap * 0.5 / length, 0.0, 1.0))
	if a.distance_to(g0) > 0.5:
		_wall_piece(b, a, g0, height, thick, col)
	if g1.distance_to(c) > 0.5:
		_wall_piece(b, g1, c, height, thick, col)


func _wall_piece(b: MeshBatch, a: Vector2, c: Vector2, height: float, thick: float, col: Color) -> void:
	var mid := (a + c) * 0.5
	var size := Vector3(absf(c.x - a.x) + thick, height, absf(c.y - a.y) + thick)
	_breakable(b, "wall", mid, size, col, col.lightened(0.08))


## A plain box that can be knocked down (`kind`: Destructibles.KINDS).
func _breakable(b: MeshBatch, kind: String, at: Vector2, size: Vector3, col: Color, top_col := Color(0, 0, 0, 0)) -> AABB:
	var v0 := b.verts.size()
	var box := _solid(b, at.x, at.y, size, col, false, top_col)
	destructibles.register(kind, _place, v0, b.verts.size(), box, col, box.end.y - size.y)
	return box


# --- the base -----------------------------------------------------------------------------
func _build_fob() -> void:
	var b := MeshBatch.new()
	var w := MapLayout.FOB_WALL
	var x0 := w.position.x
	var x1 := w.end.x
	var z0 := w.position.y
	var z1 := w.end.y
	# HESCO perimeter, gates where the roads leave and a wide one north towards the objective
	var gate := {}
	for g in MapLayout.FOB_GATES:
		gate[g["name"]] = g
	_hesco(b, Vector2(x0, z0), Vector2(x1, z0), (gate.north.at.x - x0) / (x1 - x0), gate.north.width)
	_hesco(b, Vector2(x0, z1), Vector2(x1, z1), (gate.south.at.x - x0) / (x1 - x0), gate.south.width)
	_hesco(b, Vector2(x1, z0), Vector2(x1, z1), (gate.east.at.y - z0) / (z1 - z0), gate.east.width)
	_hesco(b, Vector2(x0, z0), Vector2(x0, z1), (gate.west.at.y - z0) / (z1 - z0), gate.west.width)
	# guard towers on the corners
	for c in [Vector2(x0, z0), Vector2(x1, z0), Vector2(x0, z1), Vector2(x1, z1)]:
		_tower(b, c + (Vector2.ZERO - c).normalized() * 4.0)
	# hangar and maintenance tents
	_solid(b, -75.0, 112.0, Vector3(34, 9, 26), Color(0.48, 0.47, 0.42), true, Color(0.42, 0.41, 0.37))
	b.box(Vector3(-75.0, 0.0, 98.9), Vector3(22, 7, 0.3), DARK)          # door opening
	for i in 4:
		var tx := 50.0 + i * 16.0
		_tent(b, Vector2(tx, 95.0))
		_tent(b, Vector2(tx, 120.0))
	# containers, fuel bladders, the operations building and a radio mast
	var box_cols := [Color(0.42, 0.44, 0.33), Color(0.55, 0.42, 0.3), Color(0.4, 0.42, 0.45)]
	for i in 6:
		_solid(b, -110.0 + i * 3.2, 40.0, Vector3(2.5, 2.6, 6.1), box_cols[i % 3])
	_solid(b, -102.0, 60.0, Vector3(6.1, 2.6, 2.5), box_cols[1])
	for i in 3:
		b.box(Vector3(95.0 + i * 11.0 - 11.0, 0.0, -45.0), Vector3(8.0, 1.4, 5.0), Color(0.16, 0.17, 0.15))
	_solid(b, 0.0, 70.0, Vector3(24, 3.4, 10), Color(0.6, 0.57, 0.5), true, Color(0.5, 0.48, 0.44))
	b.box(Vector3(0.0, 0.0, 64.9), Vector3(2.0, 2.3, 0.3), DARK)
	b.cylinder(Vector3(14.0, 3.4, 72.0), 0.15, 18.0, 4, Color(0.3, 0.3, 0.3))
	# two more helipads beside the main one
	for px in [-62.0, 62.0]:
		b.cylinder(Vector3(px, 0.0, 30.0), 11.0, 0.06, 12, Color(0.22, 0.22, 0.23))
		b.box(Vector3(px - 2.5, 0.06, 30.0), Vector3(1.0, 0.02, 8.0), Color(0.9, 0.9, 0.9))
		b.box(Vector3(px + 2.5, 0.06, 30.0), Vector3(1.0, 0.02, 8.0), Color(0.9, 0.9, 0.9))
		b.box(Vector3(px, 0.06, 30.0), Vector3(4.0, 0.02, 1.0), Color(0.9, 0.9, 0.9))
	# gravel apron round the pads
	b.box(Vector3(0.0, -0.05, 22.0), Vector3(150.0, 0.07, 36.0), Color(0.52, 0.47, 0.38))
	_finish(b, "FOB")


## A HESCO bastion line: 1.4 m baskets, one obstacle per straight run.
func _hesco(b: MeshBatch, a: Vector2, c: Vector2, gap_at: float, gap: float) -> void:
	var length := a.distance_to(c)
	var dir := (c - a) / length
	var g0 := gap_at * length - gap * 0.5
	var g1 := gap_at * length + gap * 0.5
	var runs := [[0.0, g0], [g1, length]]
	for run in runs:
		var s0: float = run[0]
		var s1: float = run[1]
		if s1 - s0 < 1.0:
			continue
		var d := s0
		while d < s1:
			var p := a + dir * (d + 0.7)
			var h := terrain.height(p.x, p.y)
			b.box(Vector3(p.x, h - 0.3, p.y), Vector3(1.38, 2.5, 1.38), HESCO.darkened(_rng.randf_range(0.0, 0.08)), HESCO.darkened(0.25))
			d += 1.4
		var pa := a + dir * s0
		var pc := a + dir * s1
		var lo := Vector3(minf(pa.x, pc.x) - 0.7, terrain.height(pa.x, pa.y) - 0.3, minf(pa.y, pc.y) - 0.7)
		var hi := Vector3(maxf(pa.x, pc.x) + 0.7, lo.y + 2.5, maxf(pa.y, pc.y) + 0.7)
		obstacles.append(AABB(lo, hi - lo))


func _tower(b: MeshBatch, at: Vector2) -> void:
	var g := terrain.height(at.x, at.y)
	for c in [Vector2(-1.5, -1.5), Vector2(1.5, -1.5), Vector2(1.5, 1.5), Vector2(-1.5, 1.5)]:
		b.box(Vector3(at.x + c.x, g - 0.3, at.y + c.y), Vector3(0.3, 6.3, 0.3), WOOD)
	b.box(Vector3(at.x, g + 6.0, at.y), Vector3(4.0, 1.2, 4.0), HESCO)
	b.box(Vector3(at.x, g + 8.3, at.y), Vector3(4.4, 0.2, 4.4), WOOD.darkened(0.2))
	for c in [Vector2(-1.9, -1.9), Vector2(1.9, -1.9), Vector2(1.9, 1.9), Vector2(-1.9, 1.9)]:
		b.box(Vector3(at.x + c.x, g + 7.2, at.y + c.y), Vector3(0.15, 1.1, 0.15), WOOD)


func _tent(b: MeshBatch, at: Vector2) -> void:
	var g := terrain.height(at.x, at.y)
	b.box(Vector3(at.x, g - 0.2, at.y), Vector3(12.0, 1.6, 6.0), Color(0.45, 0.44, 0.33))
	b.prism(Vector3(at.x, g + 1.4, at.y), Vector3(12.2, 1.8, 6.3), Color(0.47, 0.46, 0.35), Color(0.42, 0.41, 0.31))
	obstacles.append(AABB(Vector3(at.x - 6.0, g - 0.2, at.y - 3.0), Vector3(12.0, 3.4, 6.0)))


# --- villages -----------------------------------------------------------------------------
func _build_village(v: Dictionary) -> void:
	var b := MeshBatch.new()
	var c: Vector2 = v["center"]
	var radius: float = v["radius"]
	var placed: Array[Rect2] = []
	var tries := 0
	while placed.size() < int(v["compounds"]) and tries < 200:
		tries += 1
		var w := snappedf(_rng.randf_range(16.0, 28.0), 0.5)
		var d := snappedf(_rng.randf_range(16.0, 26.0), 0.5)
		var ang := _rng.randf() * TAU
		var dist := sqrt(_rng.randf()) * radius
		var p := c + Vector2(cos(ang), sin(ang)) * dist
		var rect := Rect2(p - Vector2(w, d) * 0.5, Vector2(w, d))
		var ok := true
		for r in placed:
			if r.grow(6.0).intersects(rect):
				ok = false
				break
		if ok and terrain.distance_to_road(p, 60.0) < maxf(w, d) * 0.5 + 4.0:
			ok = false
		if not ok:
			continue
		placed.append(rect)
		_compound(b, rect, c)
	# loose houses, market stalls, wells, wrecks and low walls in between
	for i in int(v["compounds"]) + 3:
		var p := c + Vector2.from_angle(_rng.randf() * TAU) * sqrt(_rng.randf()) * (radius + 15.0)
		var free := true
		for r in placed:
			if r.grow(4.0).has_point(p):
				free = false
				break
		if not free or terrain.distance_to_road(p, 20.0) < 5.0:
			continue
		match i % 5:
			0, 1:
				var size := Vector3(_rng.randf_range(6.0, 9.0), _rng.randf_range(3.0, 3.6), _rng.randf_range(5.0, 7.0))
				_house(b, p, size)
				placed.append(Rect2(p - Vector2(size.x, size.z) * 0.5, Vector2(size.x, size.z)))
			2:
				_stall(b, p)
			3:
				_wreck(b, p)
			4:
				var along := _rng.randf() < 0.5
				var size := Vector3(_rng.randf_range(4.0, 8.0), 1.1, 0.6) if along else Vector3(0.6, 1.1, _rng.randf_range(4.0, 8.0))
				_breakable(b, "wall", p, size, ADOBE[i % 4].darkened(0.1))
	var wg := terrain.height(c.x + 6.0, c.y + 6.0)
	b.cylinder(Vector3(c.x + 6.0, wg - 0.2, c.y + 6.0), 0.9, 1.0, 8, Color(0.5, 0.48, 0.44))
	_finish(b, "Village_" + v["name"])


## A walled compound: mud walls with a gate facing the village centre, one or two houses
## along the back wall, sometimes a tower room on the roof.
func _compound(b: MeshBatch, rect: Rect2, village_c: Vector2) -> void:
	var col: Color = ADOBE[_rng.randi() % ADOBE.size()]
	var h := _rng.randf_range(2.4, 2.9)
	var x0 := rect.position.x
	var x1 := rect.end.x
	var z0 := rect.position.y
	var z1 := rect.end.y
	var to_c := village_c - rect.get_center()
	var gate_side := 0           # 0 north, 1 south, 2 west, 3 east
	if absf(to_c.x) > absf(to_c.y):
		gate_side = 3 if to_c.x > 0.0 else 2
	else:
		gate_side = 1 if to_c.y > 0.0 else 0
	var g := _rng.randf_range(0.3, 0.7)
	_wall(b, Vector2(x0, z0), Vector2(x1, z0), h, 0.6, col, g if gate_side == 0 else -1.0)
	_wall(b, Vector2(x0, z1), Vector2(x1, z1), h, 0.6, col, g if gate_side == 1 else -1.0)
	_wall(b, Vector2(x0, z0 + 0.6), Vector2(x0, z1 - 0.6), h, 0.6, col, g if gate_side == 2 else -1.0)
	_wall(b, Vector2(x1, z0 + 0.6), Vector2(x1, z1 - 0.6), h, 0.6, col, g if gate_side == 3 else -1.0)
	# houses along the wall opposite the gate
	var depth := _rng.randf_range(5.0, 7.0)
	var hh := _rng.randf_range(3.1, 3.6)
	var house_rects := []
	match gate_side:
		0: house_rects.append(Rect2(x0 + 0.6, z1 - 0.6 - depth, rect.size.x * _rng.randf_range(0.5, 0.8), depth))
		1: house_rects.append(Rect2(x0 + 0.6, z0 + 0.6, rect.size.x * _rng.randf_range(0.5, 0.8), depth))
		2: house_rects.append(Rect2(x1 - 0.6 - depth, z0 + 0.6, depth, rect.size.y * _rng.randf_range(0.5, 0.8)))
		3: house_rects.append(Rect2(x0 + 0.6, z0 + 0.6, depth, rect.size.y * _rng.randf_range(0.5, 0.8)))
	if _rng.randf() < 0.5:
		# a second wing along a side wall
		var r0: Rect2 = house_rects[0]
		if gate_side < 2:
			house_rects.append(Rect2(x1 - 0.6 - depth, minf(z0 + 0.6, r0.position.y), depth, rect.size.y * 0.45))
		else:
			house_rects.append(Rect2(minf(x0 + 0.6, r0.position.x), z1 - 0.6 - depth, rect.size.x * 0.45, depth))
	for r: Rect2 in house_rects:
		var ctr := r.get_center()
		_house(b, ctr, Vector3(r.size.x, hh, r.size.y), col.lightened(0.04))
	# odds and ends in the yard: a woodpile or a cart (cover)
	if _rng.randf() < 0.6:
		var p := rect.get_center() + Vector2(_rng.randf_range(-2.0, 2.0), _rng.randf_range(-2.0, 2.0))
		_breakable(b, "crate", p, Vector3(2.2, 1.1, 1.2), WOOD)


## A flat-roofed mud-brick house with a parapet, a door, windows, roof beams and sometimes
## a small room on the roof.
func _house(b: MeshBatch, at: Vector2, size: Vector3, col: Color = Color(0, 0, 0, 0)) -> void:
	if col.a == 0.0:
		col = ADOBE[_rng.randi() % ADOBE.size()]
	var v0 := b.verts.size()
	var w0 := windows.size()
	var roofs: Array[AABB] = []
	var box := _solid(b, at.x, at.y, size, col, true, col.darkened(0.08))
	roofs.append(box)
	var top := box.end.y
	# parapet
	var hx := size.x * 0.5
	var hz := size.z * 0.5
	b.box(Vector3(at.x, top, at.y - hz + 0.15), Vector3(size.x, 0.4, 0.3), col.lightened(0.05))
	b.box(Vector3(at.x, top, at.y + hz - 0.15), Vector3(size.x, 0.4, 0.3), col.lightened(0.05))
	b.box(Vector3(at.x - hx + 0.15, top, at.y), Vector3(0.3, 0.4, size.z), col.lightened(0.05))
	b.box(Vector3(at.x + hx - 0.15, top, at.y), Vector3(0.3, 0.4, size.z), col.lightened(0.05))
	# beam ends poking out under the roof
	var n := int(size.x / 1.2)
	for i in n:
		var bx := at.x - hx + 0.6 + i * 1.2
		b.box(Vector3(bx, top - 0.45, at.y + hz), Vector3(0.14, 0.14, 0.5), WOOD)
	# door and windows on the long sides
	var gy := box.position.y + 0.4
	b.box(Vector3(at.x + _rng.randf_range(-hx * 0.5, hx * 0.5), gy, at.y + hz + 0.01), Vector3(1.0, 2.0, 0.1), DARK)
	for s in [-1.0, 1.0]:
		var wx: float = at.x + s * hx * 0.55
		b.box(Vector3(wx, gy + 1.3, at.y - hz - 0.01), Vector3(0.7, 0.6, 0.1), DARK)
		b.box(Vector3(wx, gy + 1.3, at.y + hz + 0.01), Vector3(0.7, 0.6, 0.1), DARK)
		for f in [-1.0, 1.0]:
			# night lamps sit high, so they show over the compound walls
			windows.append(Vector3(wx, top - 0.45, at.y + f * (hz + 0.08)))
			window_facing.append(f)
	if _rng.randf() < 0.3 and size.x > 6.0 and size.z > 5.0:
		var room := Vector3(3.4, 2.6, 3.4)
		var rp := Vector2(at.x + hx - 2.2, at.y - hz + 2.2)
		b.box(Vector3(rp.x, top, rp.y), room, col, col.darkened(0.1))
		b.box(Vector3(rp.x, top + 1.2, rp.y + 1.71), Vector3(0.6, 0.6, 0.1), DARK)
		var rb := AABB(Vector3(rp.x - 1.7, top, rp.y - 1.7), room)
		_add_roof(rb)
		roofs.append(rb)
	destructibles.register("house", _place, v0, b.verts.size(), box, col, box.end.y - size.y, roofs, w0, windows.size())


func _stall(b: MeshBatch, at: Vector2) -> void:
	var v0 := b.verts.size()
	var g := terrain.height(at.x, at.y)
	var cloth: Color = [Color(0.6, 0.25, 0.2), Color(0.25, 0.35, 0.55), Color(0.7, 0.6, 0.35)][_rng.randi() % 3]
	for c in [Vector2(-1.4, -1.0), Vector2(1.4, -1.0), Vector2(1.4, 1.0), Vector2(-1.4, 1.0)]:
		b.box(Vector3(at.x + c.x, g - 0.2, at.y + c.y), Vector3(0.12, 2.4, 0.12), WOOD)
	b.box(Vector3(at.x, g + 2.15, at.y), Vector3(3.2, 0.06, 2.4), cloth)
	var box := _solid(b, at.x, at.y, Vector3(2.6, 0.9, 1.2), WOOD.lightened(0.1))
	destructibles.register("crate", _place, v0, b.verts.size(), box, WOOD.lightened(0.1), g)


## A burnt-out car: cover for the infantry.
func _wreck(b: MeshBatch, at: Vector2) -> void:
	var rust := Color(0.3, 0.2, 0.15)
	var along := _rng.randf() < 0.5
	var size := Vector3(4.2, 1.0, 1.8) if along else Vector3(1.8, 1.0, 4.2)
	var box := _solid(b, at.x, at.y, size, rust)
	var cab := Vector3(2.2, 0.6, 1.6) if along else Vector3(1.6, 0.6, 2.2)
	b.box(Vector3(at.x, box.end.y, at.y), cab, rust.darkened(0.3))


# --- farmland ------------------------------------------------------------------------------
## Irrigated plots round the villages and on the river flats: a patchwork of green, yellow and
## ploughed strips draped over the ground, with earth banks between them. One mesh.
func _build_fields() -> void:
	var crops := [Color(0.33, 0.45, 0.16), Color(0.42, 0.50, 0.18), Color(0.62, 0.56, 0.28), Color(0.45, 0.36, 0.25), Color(0.28, 0.40, 0.17)]
	var centres := []
	for v in MapLayout.VILLAGES:
		if terrain.desert and v["style"] != "farm":
			continue
		centres.append([v["center"], float(v["radius"]) + 40.0, float(v["radius"]) + 220.0, 26])
	# along the river flats near the bridges
	for x in [] if terrain.desert else [-900.0, -560.0, -250.0, 300.0, 700.0]:
		centres.append([Vector2(x, Terrain.river_z(x)), 70.0, 230.0, 10])
	var keep_out := MapLayout.clearings()
	for c in centres:
		var b := MeshBatch.new()           # one mesh per village, so far ones can be culled
		var ctr: Vector2 = c[0]
		var placed: Array[Rect2] = []
		var tries := 0
		while placed.size() < int(c[3]) and tries < 160:
			tries += 1
			var a := _rng.randf() * TAU
			var p := ctr + Vector2(cos(a), sin(a)) * _rng.randf_range(c[1], c[2])
			var size := Vector2(_rng.randf_range(30.0, 70.0), _rng.randf_range(25.0, 55.0))
			var rect := Rect2(p - size * 0.5, size)
			var ok := true
			for r in placed:
				if r.grow(3.0).intersects(rect):
					ok = false
					break
			for k in keep_out:
				if (k["center"] as Vector2).distance_to(p) < float(k["radius"]) + size.length() * 0.5:
					ok = false
			if not ok or terrain.distance_to_road(p, 80.0) < size.length() * 0.5 + 4.0 \
					or terrain.distance_to_river(p, 200.0) < size.length() * 0.5 + 25.0:
				continue
			if terrain.normal(p.x, p.y).y < 0.94 or terrain.height(p.x, p.y) > 120.0:
				continue
			placed.append(rect)
			fields.append(rect)
			var crop: Color = crops[_rng.randi() % crops.size()]
			_field(b, rect, crop.darkened(0.3) if terrain.desert else crop)
		if b.is_empty():
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Fields"
		mi.mesh = b.commit(MeshBatch.vertex_color_material(1.0, true))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.visibility_range_end = 3500.0
		add_child(mi)


func _field(b: MeshBatch, rect: Rect2, col: Color) -> void:
	var nx := maxi(2, int(rect.size.x / 10.0))
	var nz := maxi(2, int(rect.size.y / 10.0))
	var striped := _rng.randf() < 0.5
	for j in nz:
		for i in nx:
			var x0 := rect.position.x + rect.size.x * i / nx
			var x1 := rect.position.x + rect.size.x * (i + 1) / nx
			var z0 := rect.position.y + rect.size.y * j / nz
			var z1 := rect.position.y + rect.size.y * (j + 1) / nz
			var c := col.darkened(0.08) if striped and i % 2 == 0 else col
			b.quad(Vector3(x0, terrain.height(x0, z1) + 0.2, z1), Vector3(x1, terrain.height(x1, z1) + 0.2, z1),
				Vector3(x1, terrain.height(x1, z0) + 0.2, z0), Vector3(x0, terrain.height(x0, z0) + 0.2, z0), c)
	# low earth banks (bunds) round the plot
	var bank := Color(0.46, 0.39, 0.28)
	var y := terrain.height(rect.get_center().x, rect.get_center().y)
	b.box(Vector3(rect.get_center().x, y - 0.2, rect.position.y), Vector3(rect.size.x, 0.65, 0.8), bank)
	b.box(Vector3(rect.get_center().x, y - 0.2, rect.end.y), Vector3(rect.size.x, 0.65, 0.8), bank)
	b.box(Vector3(rect.position.x, y - 0.2, rect.get_center().y), Vector3(0.8, 0.65, rect.size.y), bank)
	b.box(Vector3(rect.end.x, y - 0.2, rect.get_center().y), Vector3(0.8, 0.65, rect.size.y), bank)


# --- enemy hilltop outpost and landing zones ----------------------------------------------
func _build_outpost(c: Vector2) -> void:
	var b := MeshBatch.new()
	var sand := Color(0.55, 0.48, 0.34)
	# a ring of sandbag walls with gaps, a bunker and a lookout
	for i in 8:
		var a := TAU * i / 8.0
		var p: Vector2 = c + Vector2(cos(a), sin(a)) * 16.0
		var along := absf(cos(a)) < 0.5
		var size := Vector3(6.0, 1.1, 0.9) if along else Vector3(0.9, 1.1, 6.0)
		_breakable(b, "sandbag", p, size, sand.darkened(_rng.randf_range(0.0, 0.1)))
	var v0 := b.verts.size()
	var bunker := _solid(b, c.x - 4.0, c.y + 3.0, Vector3(6.0, 2.2, 5.0), Color(0.45, 0.42, 0.36), true)
	b.box(Vector3(c.x - 4.0, bunker.end.y, c.y + 3.0), Vector3(6.6, 0.6, 5.6), sand)
	destructibles.register("bunker", _place, v0, b.verts.size(), bunker, Color(0.45, 0.42, 0.36), bunker.end.y - 2.2, [bunker])
	_breakable(b, "crate", Vector2(c.x + 6.0, c.y - 5.0), Vector3(1.4, 1.2, 1.4), WOOD)
	_breakable(b, "crate", Vector2(c.x + 3.0, c.y + 7.0), Vector3(2.4, 1.2, 1.2), WOOD)
	_finish(b, "Outpost")


func _build_lz(lz: Dictionary) -> void:
	var b := MeshBatch.new()
	var c: Vector2 = lz["center"]
	var orange := Color(1.0, 0.45, 0.1)
	for k in [Vector2(-14, -14), Vector2(14, -14), Vector2(14, 14), Vector2(-14, 14)]:
		var p: Vector2 = c + k
		var g := terrain.height(p.x, p.y)
		b.box(Vector3(p.x, g + 0.02, p.y), Vector3(2.0, 0.05, 1.0), orange)
	var mi := MeshInstance3D.new()
	mi.name = lz["name"]
	var mat := MeshBatch.vertex_color_material()
	mat.emission_enabled = true
	mat.emission = orange
	mat.emission_energy_multiplier = 0.6
	mi.mesh = b.commit(mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# green smoke to find it from the air, and its name when it is far off
	var g := terrain.height(c.x, c.y)
	var smoke := CPUParticles3D.new()
	smoke.amount = 28
	smoke.lifetime = 7.0
	smoke.direction = Vector3(0.3, 1, 0)
	smoke.spread = 12.0
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 3.5
	smoke.gravity = Vector3(0.6, 0.25, 0.2)
	smoke.damping_min = 0.3
	smoke.damping_max = 0.6
	smoke.scale_amount_min = 2.5
	smoke.scale_amount_max = 5.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(1, 1.6))
	smoke.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.45, 0.85, 0.45, 0.65))
	grad.set_color(1, Color(0.6, 0.75, 0.6, 0.0))
	smoke.color_ramp = grad
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.billboard_keep_scale = true             # or puffs still waiting to rise show as a black ball
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = DamageFx._soft_dot()
	qm.material = sm
	smoke.mesh = qm
	smoke.position = Vector3(c.x + 14.0, g + 0.5, c.y + 14.0)
	smoke.visibility_range_end = SMOKE_RANGE
	add_child(smoke)
	_smokes.append(smoke)
	var label := Label3D.new()
	label.text = lz["name"]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0009
	label.font_size = 26
	label.outline_size = 8
	label.modulate = Color(0.75, 1.0, 0.75)
	label.no_depth_test = true
	label.position = Vector3(c.x, g + 25.0, c.y)
	label.visibility_range_begin = 250.0
	label.visibility_range_end = 4000.0
	label.layers = SightDisplay.MAP_LABEL_LAYER     # not on the gunner's sight screen
	add_child(label)


func _process(dt: float) -> void:
	_smoke_t -= dt
	if _smoke_t > 0.0:
		return
	_smoke_t = 0.5
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for s in _smokes:
		s.visible = cam.global_position.distance_to(s.global_position) < SMOKE_RANGE
