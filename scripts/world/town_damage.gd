class_name TownDamage
extends Node3D
## The towns' houses (GermanyTowns) as things that can be shot to pieces. Tens of thousands of them stand on the
## map, so nothing is kept for a house until something hits it: a blast looks its neighbourhood up in a grid made
## with the section, and only the houses it reaches get hit points.
##
## - Hurt: the house shader draws holes, soot and broken windows (`stage`, packed into the house's colour).
## - Brought down: the house sinks into its dust with a few flying bricks, and broken walls round a heap of
##   rubble are left: low cover, no longer in the way of sight, fire or aircraft.
##
## Made for the phone: a fallen house costs no physics bodies. At most MAX_FALLING sink at once (the others
## just go in their dust), the bricks are one draw call for the whole map, ruins are built on a worker thread and
## share a mesh between RUINS_PER_MESH neighbours, and a section's houses stay the one draw call they were.
##
## Destructibles passes on what hits the world (`blast`, `segment_hit`, `round_hit`), so rockets, bombs, shells and
## heavy guns need not know which kind of building they met.

## A house was hit (co-op host: send its hit points to the others).
signal house_hit(id: int)
## A house's boxes as the infantry sees them (GermanyTowns.fight_boxes) and the rubble in their place, pairwise.
signal house_fell(standing: Array, rubble: Array)

## Hit points of a house of 110 m2 by GermanyData.House; they grow with its size. A rocket does up to 160, a
## tank shell 140, a howitzer shell 420.
const HP := {
	GermanyData.House.HOUSE: 420.0, GermanyData.House.SHED: 120.0, GermanyData.House.BARN: 300.0,
	GermanyData.House.HALL: 650.0, GermanyData.House.CHURCH: 1500.0, GermanyData.House.BLOCK: 850.0,
}
const STAGES := [0.8, 0.45]          # below these shares of its hit points a house looks hurt, then wrecked
const ROUNDS := 0.35                 # a heavy round's work on brick, against the mud and sandbags of Destructibles
const CELL := 32.0
const REACH_OUT := 70.0              # the longest house sticks out this far from its middle
const IDS := 8192                    # house id = section * IDS + its place in the section
const MAX_FALLING := 3
const RUINS_PER_MESH := 10
const RUIN_RANGE := 2600.0
const BRICKS := 40
const SHOW := 1400.0                 # m from the camera: falling and flying bricks are played out

var terrain: Terrain
var towns: GermanyTowns
var index: ObstacleIndex
var world_things: Destructibles      # dust and the `fell` signal
var fallen_count := 0
var _hp := {}                        # id -> hit points left
var _info := {}                      # id -> GermanyTowns.info
var _grids := {}                     # section -> {cell: PackedInt32Array of places in the section}
var _ruins := {}                     # section -> Array[int] ids of fallen houses
var _meshes := {}                    # section -> {mesh number: MeshInstance3D}
var _jobs: Array = []                # [section, mesh number] to build
var _task := -1
var _task_of: Array = []
var _task_out: Array = []
var _falling: Array = []             # {nodes, t, drop, yaws, tilt}
var _repaint := {}                   # section -> true: its houses' buffer goes to the GPU again
var _bricks: MultiMesh
var _brick_buf := PackedFloat32Array()
var _brick: Array = []               # [position, velocity, seconds left, size, spin]
var _next_brick := 0
var _mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()


func setup(t: Terrain, of: GermanyTowns, obstacle_index: ObstacleIndex, things: Destructibles) -> void:
	terrain = t
	towns = of
	index = obstacle_index
	world_things = things
	things.towns = self
	of.damage = self
	GermanyTowns.fallen.clear()
	_mat = MeshBatch.vertex_color_material(0.95, true)
	var mesh := BoxMesh.new()
	var bm := StandardMaterial3D.new()
	bm.vertex_color_use_as_albedo = true
	bm.vertex_color_is_srgb = true
	mesh.material = bm
	_bricks = MultiMesh.new()
	_bricks.transform_format = MultiMesh.TRANSFORM_3D
	_bricks.use_colors = true
	_bricks.mesh = mesh
	_bricks.instance_count = BRICKS
	_bricks.custom_aabb = AABB(Vector3(-30000, -2000, -30000), Vector3(60000, 4000, 60000))
	_brick_buf.resize(BRICKS * 16)
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Bricks"
	mmi.multimesh = _bricks
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.visible = false
	add_child(mmi)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


# --- finding houses --------------------------------------------------------------------------
## Which houses touch which cell of a section. Any thread (MapStreamer's makes them with the section).
static func make_grid(src: PackedFloat32Array) -> Dictionary:
	var grid := {}
	for i in src.size() / 7:
		var r := Vector2(src[i * 7 + 2], src[i * 7 + 3]).length() * 0.5
		if int(src[i * 7 + 6]) == GermanyData.House.CHURCH:
			r += 9.0                 # its tower
		for cz in range(floori((src[i * 7 + 1] - r) / CELL), floori((src[i * 7 + 1] + r) / CELL) + 1):
			for cx in range(floori((src[i * 7] - r) / CELL), floori((src[i * 7] + r) / CELL) + 1):
				var key := Vector2i(cx, cz)
				var a: PackedInt32Array = grid.get(key, PackedInt32Array())
				a.append(i)
				grid[key] = a
	return grid


func add_grid(s: Vector2i, grid: Dictionary) -> void:
	_grids[s] = grid


## Ids of the houses in the cells round lo..hi.
func _ids_in(lo: Vector2, hi: Vector2) -> Array[int]:
	var out: Array[int] = []
	var w := terrain.cell * GermanyData.CELLS
	var n := terrain.germany.sections
	var s0 := Vector2i(((lo - terrain.origin - Vector2.ONE * REACH_OUT) / w).floor())
	var s1 := Vector2i(((hi - terrain.origin + Vector2.ONE * REACH_OUT) / w).floor())
	for sz in range(maxi(s0.y, 0), mini(s1.y, n - 1) + 1):
		for sx in range(maxi(s0.x, 0), mini(s1.x, n - 1) + 1):
			var s := Vector2i(sx, sz)
			if not _grids.has(s):
				_grids[s] = make_grid(terrain.germany.section(sx, sz)["houses"])
			var grid: Dictionary = _grids[s]
			if grid.is_empty():
				continue
			var corner := terrain.origin + Vector2(s) * w
			var c0 := Vector2i(((lo - corner) / CELL).floor())
			var c1 := Vector2i(((hi - corner) / CELL).floor())
			for cz in range(c0.y, c1.y + 1):
				for cx in range(c0.x, c1.x + 1):
					var here = grid.get(Vector2i(cx, cz))
					if here == null:
						continue
					for i: int in here:
						var id := (sz * n + sx) * IDS + i
						if id not in out:
							out.append(id)
	return out


func section_of(id: int) -> Vector2i:
	var k := id / IDS
	return Vector2i(k % terrain.germany.sections, k / terrain.germany.sections)


## What GermanyTowns.info says of a house, kept for the ones something came near.
func info(id: int) -> Dictionary:
	var d: Dictionary = _info.get(id, {})
	if d.is_empty():
		var s := section_of(id)
		var sec: Dictionary = terrain.germany.section(s.x, s.y)
		var corner := terrain.origin + Vector2(s) * terrain.cell * GermanyData.CELLS
		d = GermanyTowns.info(sec["houses"], (id % IDS) * 7, sec["heights"], corner)
		_info[id] = d
	return d


func is_down(id: int) -> bool:
	return GermanyTowns.fallen.has(id)


func max_hp(d: Dictionary) -> float:
	return HP[d["kind"]] * clampf(sqrt(float(d["l"]) * float(d["b"]) / 110.0), 0.7, 2.5)


## Hit points left, as a share.
func health(id: int) -> float:
	var full := max_hp(info(id))
	return maxf(float(_hp.get(id, full)) / full, 0.0)


func stage(id: int) -> int:
	if not _hp.has(id):
		return 0
	var k := health(id)
	return 2 if k < STAGES[1] else (1 if k < STAGES[0] else 0)


## A point of the world in the house's own axes: along it, up from its floor, across it.
static func _local(d: Dictionary, p: Vector3) -> Vector3:
	var x := p.x - float(d["x"])
	var z := p.z - float(d["z"])
	return Vector3(x * d["c"] - z * d["sn"], p.y - float(d["y"]), x * d["sn"] + z * d["c"])


static func _world(d: Dictionary, p: Vector3) -> Vector3:
	return Vector3(d["x"] + p.x * d["c"] + p.z * d["sn"], d["y"] + p.y, d["z"] - p.x * d["sn"] + p.z * d["c"])


## The house (and a church's tower) in its own axes, what is left of it included.
func _shape(id: int, d: Dictionary) -> Array[AABB]:
	var l: float = d["l"]
	var b: float = d["b"]
	if is_down(id):
		return [AABB(Vector3(-l * 0.5, -2.0, -b * 0.5), Vector3(l, 2.0 + Destructibles.RUBBLE_H, b))]
	var out: Array[AABB] = [AABB(Vector3(-l * 0.5, -2.0, -b * 0.5), Vector3(l, 2.0 + d["wall"] + d["rise"] * 0.6, b))]
	if d["tower_w"] > 0.0:
		var w: float = d["tower_w"]
		out.append(AABB(Vector3(-l * 0.5 - w * 0.8, -2.0, -w * 0.5), Vector3(w, 2.0 + d["tower_h"] * 1.4, w)))
	return out


# --- what hits them ----------------------------------------------------------------------------
## The first point of a -> b on a house or its rubble, or Vector3.INF.
func segment_hit(a: Vector3, b: Vector3) -> Vector3:
	var best := INF
	var out := Vector3.INF
	# a long look is cut into steps, so that it does not search the whole square round it
	var n := maxi(1, int(ceil(Vector2(b.x - a.x, b.z - a.z).length() / 96.0)))
	for k in n:
		var p := a.lerp(b, float(k) / n)
		var q := a.lerp(b, float(k + 1) / n)
		for id in _ids_in(Vector2(minf(p.x, q.x), minf(p.z, q.z)), Vector2(maxf(p.x, q.x), maxf(p.z, q.z))):
			var d := info(id)
			if minf(p.y, q.y) > float(d["top"]):
				continue
			var la := _local(d, p)
			var lb := _local(d, q)
			for box in _shape(id, d):
				var hit = box.intersects_segment(la, lb)
				if hit != null:
					var far := la.distance_squared_to(hit)
					if far < best:
						best = far
						out = _world(d, hit)
		if best < INF:
			break
	return out


## An explosion, the same as Destructibles.blast.
func blast(at: Vector3, radius: float, damage: float, scale := 1.0) -> void:
	var reach := radius * Destructibles.REACH
	if reach <= 0.05 or damage <= 0.0:
		return
	for id in _ids_in(Vector2(at.x - reach, at.z - reach), Vector2(at.x + reach, at.z + reach)):
		if is_down(id):
			continue
		var d := info(id)
		var p := _local(d, at)
		var far := INF
		for box in _shape(id, d):
			far = minf(far, Destructibles._dist(box, p))
		if far < reach:
			var k := 1.0 - far / reach
			_hurt(id, damage * scale * k * k, at)


## A heavy round that stopped at `at` on a house.
func round_hit(at: Vector3, damage: float) -> void:
	for id in _ids_in(Vector2(at.x, at.z), Vector2(at.x, at.z)):
		if is_down(id):
			continue
		var d := info(id)
		if _shape(id, d)[0].grow(1.0).has_point(_local(d, at)):
			_hurt(id, damage * ROUNDS, at)
			return


func _hurt(id: int, damage: float, at: Vector3) -> void:
	_set_hp(id, float(_hp.get(id, max_hp(info(id)))) - damage, at)
	house_hit.emit(id)


func hp(id: int) -> float:
	return float(_hp.get(id, max_hp(info(id))))


## Co-op client: hit points as the host has them.
func apply_hp(id: int, left: float) -> void:
	var s := section_of(id)
	if id < 0 or s.y >= terrain.germany.sections or is_nan(left):
		return
	if (id % IDS) * 7 >= (terrain.germany.section(s.x, s.y)["houses"] as PackedFloat32Array).size():
		return
	var d := info(id)
	_set_hp(id, left, Vector3(d["x"], d["y"], d["z"]))


func _set_hp(id: int, left: float, at: Vector3) -> void:
	if is_down(id):
		return
	var was := stage(id)
	_hp[id] = left
	if left <= 0.0:
		_fall(id, at)
	elif stage(id) != was:
		_paint(id)
		_throw_bricks(info(id), at, 5)


# --- coming down ---------------------------------------------------------------------------------
func _fall(id: int, at: Vector3) -> void:
	var d := info(id)
	var s := section_of(id)
	var standing := _fight_boxes(id)
	_swap_index(id, s)
	GermanyTowns.fallen[id] = true
	fallen_count += 1
	if not _ruins.has(s):
		_ruins[s] = []
	(_ruins[s] as Array).append(id)
	house_fell.emit(standing, _fight_boxes(id))
	# who was in it or beside it; a turned house's box would catch men well clear of it
	var turned := absf(sin(atan2(d["sn"], d["c"]) * 2.0))
	var l: float = d["l"]
	var b: float = d["b"]
	var half := Vector2(absf(d["c"]) * l + absf(d["sn"]) * b, absf(d["sn"]) * l + absf(d["c"]) * b) * 0.5 * (1.0 - 0.28 * turned)
	var f := AABB(Vector3(d["x"] - half.x, d["y"], d["z"] - half.y), Vector3(half.x * 2.0, d["wall"] + d["rise"], half.y * 2.0))
	if d["kind"] == GermanyData.House.SHED:
		world_things.fell.emit(f, "crate", false)
	else:
		world_things.fell.emit(f, "house", true)
	if not towns.is_loaded(s):
		return
	_paint(id)
	_want_mesh(s, ((_ruins[s] as Array).size() - 1) / RUINS_PER_MESH)
	if not _seen(d):
		return
	var cloud := f.grow(1.5 if d["kind"] == GermanyData.House.SHED else 3.0)     # round the walls, not hidden in them
	cloud.position.y = f.position.y
	world_things._spawn_dust(cloud, d["kind"] != GermanyData.House.SHED, maxf(float(d["wall"]) * 0.5, 1.0))
	_throw_bricks(d, at, 14)
	if _falling.size() < MAX_FALLING:
		_falling.append(_falling_house(d, at))


func _seen(d: Dictionary) -> bool:
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	return cam != null and DisplayServer.get_name() != "headless" and cam.global_position.distance_to(Vector3(d["x"], d["y"], d["z"])) < SHOW


## The house on its own for the second or two it takes to come down.
func _falling_house(d: Dictionary, at: Vector3) -> Dictionary:
	var nodes := []
	var col: Color = d["col"]
	var parts := [[towns._house, Transform3D(Basis(Vector3.UP, atan2(d["sn"], d["c"])), Vector3(d["x"], d["y"], d["z"])),
		Color(col.r + 4.0, col.g, col.b, d["pitch"]), Color(d["l"], d["b"], d["wall"], d["kind"] + d["seed"] * 0.98)]]
	if d["tower_w"] > 0.0:
		var at_tower := _world(d, Vector3(-d["l"] * 0.5 - d["tower_w"] * 0.3, 0, 0))
		parts.append([towns._spire, Transform3D(Basis(Vector3.UP, atan2(d["sn"], d["c"])).scaled_local(Vector3(d["tower_w"], d["tower_h"], d["tower_w"])), at_tower),
			Color(col.r * 0.78, col.g * 0.78, col.b * 0.78), Color()])
	for p: Array in parts:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.use_custom_data = p[0] == towns._house
		mm.mesh = p[0]
		mm.instance_count = 1
		mm.set_instance_transform(0, Transform3D((p[1] as Transform3D).basis, Vector3.ZERO))
		mm.set_instance_color(0, p[2])
		if mm.use_custom_data:
			mm.set_instance_custom_data(0, p[3])
		mm.custom_aabb = AABB(Vector3(-70, -40, -70), Vector3(140, 110, 140))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.position = (p[1] as Transform3D).origin
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		nodes.append([mmi, mmi.position, 0.9 if p[0] == towns._spire else 0.13])
	# it leans over the side that was shot away
	var to := Vector3(at.x - d["x"], 0.0, at.z - d["z"])
	to = to.normalized() if to.length() > 0.5 else Vector3.RIGHT.rotated(Vector3.UP, _rng.randf() * TAU)
	return {"nodes": nodes, "t": 0.0, "drop": maxf(d["wall"] + d["rise"], d["tower_h"] * 1.75) + 0.5, "axis": Vector3.UP.cross(to).normalized()}


func _move_falling(dt: float) -> void:
	for i in range(_falling.size() - 1, -1, -1):
		var f: Dictionary = _falling[i]
		f["t"] += dt
		# its own weight against floors giving way one after the other: about half of free fall
		var down := 0.5 * 5.0 * float(f["t"]) * float(f["t"])
		var k := clampf(down / float(f["drop"]), 0.0, 1.0)
		for e: Array in f["nodes"]:
			var n: MultiMeshInstance3D = e[0]
			n.position = e[1] - Vector3(0, down, 0)
			n.basis = Basis(f["axis"], k * float(e[2]))
			if k >= 1.0:
				n.queue_free()
		if k >= 1.0:
			_falling.remove_at(i)


# --- flying bricks --------------------------------------------------------------------------------
func _throw_bricks(d: Dictionary, at: Vector3, n: int) -> void:
	if not _seen(d):
		return
	var p := _local(d, at)
	var l: float = d["l"]
	var b: float = d["b"]
	var col: Color = (d["col"] as Color).darkened(0.15)
	var wall: float = d["wall"]
	for k in n:
		var from := Vector3(clampf(p.x + _rng.randf_range(-3, 3), -l * 0.5, l * 0.5), clampf(p.y, 1.0, wall) * _rng.randf_range(0.5, 1.1), clampf(p.z + _rng.randf_range(-3, 3), -b * 0.5, b * 0.5))
		var out := Vector3(from.x / l, 0, from.z / b).normalized() * _rng.randf_range(2.0, 8.0)
		var vel := Vector3(out.x * d["c"] + out.z * d["sn"], _rng.randf_range(2.0, 8.0), -out.x * d["sn"] + out.z * d["c"])
		var size := Vector3(_rng.randf_range(0.25, 0.9), _rng.randf_range(0.15, 0.4), _rng.randf_range(0.2, 0.6))
		var c := col if _rng.randf() < 0.5 else Color(0.52, 0.32, 0.25).darkened(_rng.randf() * 0.3)
		var one := [_world(d, from), vel, _rng.randf_range(2.5, 4.0), size, Vector3(_rng.randf_range(-7, 7), _rng.randf_range(-7, 7), _rng.randf_range(-7, 7)), c, Vector3.ZERO]
		if _brick.size() < BRICKS:
			_brick.append(one)
		else:
			_brick[_next_brick] = one
			_next_brick = (_next_brick + 1) % BRICKS


func _move_bricks(dt: float) -> void:
	_brick_buf.fill(0.0)
	var i := 0
	var at := 0
	while i < _brick.size():
		var q: Array = _brick[i]
		q[2] -= dt
		if q[2] <= 0.0:
			_brick.remove_at(i)
			continue
		i += 1
		var v: Vector3 = q[1]
		v.y -= 9.81 * dt
		var p: Vector3 = q[0] + v * dt
		var g := terrain.height(p.x, p.z) + 0.1
		if p.y < g:
			p.y = g
			v = Vector3(v.x * 0.45, absf(v.y) * 0.25, v.z * 0.45)      # bounces, slides and lies still
			if v.y < 1.0:
				v = Vector3.ZERO
			q[4] = (q[4] as Vector3) * (0.4 if v != Vector3.ZERO else 0.0)
		q[0] = p
		q[1] = v
		q[6] = (q[6] as Vector3) + (q[4] as Vector3) * dt
		var s: Vector3 = (q[3] as Vector3) * minf(float(q[2]) * 2.0, 1.0)      # shrinks away at the end
		var m := Basis.from_euler(q[6]).scaled_local(s)
		var c: Color = q[5]
		var row := [m.x.x, m.y.x, m.z.x, p.x, m.x.y, m.y.y, m.z.y, p.y, m.x.z, m.y.z, m.z.z, p.z, c.r, c.g, c.b, 1.0]
		for k in 16:
			_brick_buf[at + k] = row[k]
		at += 16
	_bricks.buffer = _brick_buf
	(get_node("Bricks") as Node3D).visible = not _brick.is_empty()


func _process(dt: float) -> void:
	if not _repaint.is_empty():
		for s: Vector2i in _repaint:
			towns.upload(s)
		_repaint.clear()
	if not _falling.is_empty():
		_move_falling(dt)
	if not _brick.is_empty():
		_move_bricks(dt)
	if _task >= 0:
		if WorkerThreadPool.is_task_completed(_task):
			_take_mesh()
	elif not _jobs.is_empty():
		_start_mesh()


# --- what the map draws and hits --------------------------------------------------------------------
## The look of a house in its section's buffer, sent to the GPU once a frame.
func _paint(id: int) -> void:
	var s := section_of(id)
	if towns.is_loaded(s):
		towns.paint(s, id % IDS, 3 if is_down(id) else stage(id))
		_repaint[s] = true


## GermanyTowns put up section `s`: the houses hurt before look it, before anything is drawn.
func section_up(s: Vector2i) -> void:
	var k := s.y * terrain.germany.sections + s.x
	var any := false
	for id: int in _hp:
		if id / IDS == k:
			any = true
			towns.paint(s, id % IDS, 3 if is_down(id) else stage(id))
	if any:
		towns.upload(s)
	if _ruins.has(s):
		for id: int in _ruins[s]:
			_swap_index(id, s)
		for m in range(0, ((_ruins[s] as Array).size() - 1) / RUINS_PER_MESH + 1):
			_want_mesh(s, m)


func section_gone(s: Vector2i) -> void:
	_grids.erase(s)
	_repaint.erase(s)
	if _meshes.has(s):
		for m: Node in (_meshes[s] as Dictionary).values():
			m.queue_free()
		_meshes.erase(s)
	_jobs = _jobs.filter(func(j: Array) -> bool: return j[0] != s)


## Aircraft hit the rubble now, not the house.
func _swap_index(id: int, s: Vector2i) -> void:
	if index == null or not towns.is_loaded(s):
		return
	var d := info(id)
	for box in GermanyTowns.solids_of(d):
		index.remove_box(box)
	for box in GermanyTowns.solids_of(d):
		index.add(AABB(box.position, Vector3(box.size.x, 2.0 + Destructibles.RUBBLE_H, box.size.z)), "solid", GermanyTowns.group(s))


func _fight_boxes(id: int) -> Array[AABB]:
	var s := section_of(id)
	var corner := terrain.origin + Vector2(s) * terrain.cell * GermanyData.CELLS
	return GermanyTowns.fight_boxes(terrain, terrain.germany.section(s.x, s.y)["houses"], (id % IDS) * 7, corner, is_down(id))


# --- ruins -------------------------------------------------------------------------------------------
func _want_mesh(s: Vector2i, m: int) -> void:
	if not _jobs.has([s, m]):
		_jobs.append([s, m])


func _start_mesh() -> void:
	_task_of = _jobs.pop_front()
	var s: Vector2i = _task_of[0]
	var all: Array = _ruins[s]
	var ruins := []
	for i in range(int(_task_of[1]) * RUINS_PER_MESH, mini((int(_task_of[1]) + 1) * RUINS_PER_MESH, all.size())):
		ruins.append(info(all[i]).duplicate())
	var heights: PackedFloat32Array = terrain.germany.section(s.x, s.y)["heights"]
	var corner := terrain.origin + Vector2(s) * terrain.cell * GermanyData.CELLS
	_task_out = []
	_task = WorkerThreadPool.add_task(_build.bind(ruins, heights, corner, _task_out), false, "ruins")


static func _build(ruins: Array, heights: PackedFloat32Array, corner: Vector2, out: Array) -> void:
	var b := MeshBatch.new()
	b.snow = false                           # freshly broken
	for d: Dictionary in ruins:
		draw_ruin(b, d, heights, corner)
	out.append(b)


func _take_mesh() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	var s: Vector2i = _task_of[0]
	if _task_out.is_empty() or not towns.is_loaded(s):
		return
	if not _meshes.has(s):
		_meshes[s] = {}
	var of: Dictionary = _meshes[s]
	var mi: MeshInstance3D = of.get(_task_of[1])
	if mi == null:
		mi = MeshInstance3D.new()
		var corner := terrain.origin + Vector2(s) * terrain.cell * GermanyData.CELLS
		mi.position = Vector3(corner.x, 0.0, corner.y)
		mi.visibility_range_end = RUIN_RANGE
		mi.visibility_range_end_margin = 100.0
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mi)
		of[_task_of[1]] = mi
	mi.mesh = (_task_out[0] as MeshBatch).commit(_mat)


## Everything that is waiting, now (tests and pictures).
func finish_now() -> void:
	while _task >= 0 or not _jobs.is_empty():
		if _task < 0:
			_start_mesh()
		_take_mesh()
	for s: Vector2i in _repaint:
		towns.upload(s)
	_repaint.clear()


const BRICK := Color(0.55, 0.36, 0.29)
const TILE := Color(0.50, 0.31, 0.25)
const BEAM := Color(0.30, 0.23, 0.17)
const SOOT := Color(0.17, 0.155, 0.145)

## Broken walls round a heap of brick, plaster and roof tiles, in the section's own axes. Any thread.
static func draw_ruin(b: MeshBatch, d: Dictionary, heights: PackedFloat32Array, corner: Vector2) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = int(d["x"] * 73.0) * 7919 + int(d["z"] * 91.0)
	var from := b.verts.size()
	var l: float = d["l"]
	var w: float = d["b"]
	var wall: float = d["wall"]
	var col: Color = d["col"]
	var shed: bool = d["kind"] == GermanyData.House.SHED
	var wooden: bool = shed or (d["kind"] == GermanyData.House.BARN and d["seed"] < 0.5)
	var heap := BEAM.lightened(0.15) if wooden else BRICK.lerp(col, 0.25).lerp(Color(0.42, 0.39, 0.35), 0.45)
	var ground := func(x: float, z: float) -> float:       # over the floor, at a point in the house's axes
		var p := _world(d, Vector3(x, 0, z))
		return GermanyTowns._ground(heights, p.x - corner.x, p.z - corner.y) - float(d["y"])
	# the heap: a lumpy sheet, highest inside, running out over the ground round the house
	var high := Destructibles.RUBBLE_H * (0.45 if shed else 1.0)
	var nx := clampi(int((l + 3.0) / 1.9), 4, 14)
	var nz := clampi(int((w + 3.0) / 1.9), 4, 10)
	var spill := 0.7 if shed else 1.9
	var pts := []
	for j in nz + 1:
		for i in nx + 1:
			var x := lerpf(-l * 0.5 - spill, l * 0.5 + spill, float(i) / nx)
			var z := lerpf(-w * 0.5 - spill, w * 0.5 + spill, float(j) / nz)
			if i == 0 or j == 0 or i == nx or j == nz:
				x += rng.randf_range(-0.5, 0.5)
				z += rng.randf_range(-0.5, 0.5)
				pts.append(Vector3(x, ground.call(x, z) - 0.05, z))
			else:
				x += rng.randf_range(-0.6, 0.6)
				z += rng.randf_range(-0.6, 0.6)
				pts.append(Vector3(x, maxf(ground.call(x, z), 0.0) * 0.5 + high * rng.randf_range(0.35, 1.3), z))
	for j in nz:
		for i in nx:
			var p: Vector3 = pts[j * (nx + 1) + i]
			var q: Vector3 = pts[j * (nx + 1) + i + 1]
			var r: Vector3 = pts[(j + 1) * (nx + 1) + i + 1]
			var s: Vector3 = pts[(j + 1) * (nx + 1) + i]
			for tri: Array in [[p, s, r], [p, r, q]]:
				var kind := rng.randf()
				var c := heap
				if not wooden:
					c = TILE if kind < 0.22 else (BRICK if kind < 0.45 else (col.darkened(0.25) if kind < 0.55 else heap))
				b.tri(tri[0], tri[1], tri[2], c.darkened(rng.randf_range(0.1, 0.45)))
	# the walls, broken off at any height; windows leave gaps down to the sill
	if not shed:
		var inside := col.lerp(Color(0.80, 0.77, 0.70), 0.5).darkened(0.12)
		for side in 4:
			var long := side < 2
			var run := l if long else w
			var n := clampi(int(run / 1.5), 3, 16)
			var off := (w if long else l) * 0.5 - 0.18
			if side % 2 == 1:
				off = -off
			var h := rng.randf_range(0.25, 0.8) * wall
			for i in n:
				var h0 := h
				h = clampf(h + rng.randf_range(-1.0, 1.0) * wall * 0.2, 0.5, wall * 0.92)
				if i == n - 1:
					h = wall * rng.randf_range(0.3, 0.85)      # corners stand longest
				var a := -run * 0.5 + run * i / n
				var e := -run * 0.5 + run * (i + 1) / n
				var top0 := h0
				var top1 := h
				if rng.randf() < 0.12:
					continue                                 # knocked right out
				if not wooden and i % 3 == 1 and i < n - 1 and minf(h0, h) > 1.0:
					top0 = 0.95                              # a window: only its sill is left
					top1 = 0.95
				_wall(b, a, e, off, top0, top1, 0.34, long, col.darkened(rng.randf_range(0.0, 0.12)), inside.darkened(rng.randf_range(0.0, 0.2)), SOOT.lerp(heap, 0.6))
	# a piece of the roof, its tiles still on, and what held it up
	for k in (1 if shed else 2):
		var c := Vector3(rng.randf_range(-0.3, 0.3) * l, high * 0.9, rng.randf_range(-0.25, 0.25) * w)
		var u := Vector3(1, rng.randf_range(-0.25, 0.25), 0).rotated(Vector3.UP, rng.randf() * TAU) * minf(w, l) * rng.randf_range(0.16, 0.24)
		var v := (Vector3.UP.cross(u).normalized() + Vector3(0, rng.randf_range(0.2, 0.5), 0)) * minf(w, l) * rng.randf_range(0.14, 0.22)
		b.quad(c - u - v, c + u - v, c + u + v, c - u + v, heap.darkened(0.3) if wooden else TILE.darkened(rng.randf_range(0.05, 0.25)))
	for k in (3 if shed else 7):
		var p := Vector3(rng.randf_range(-0.42, 0.42) * l, high * rng.randf_range(0.5, 1.0), rng.randf_range(-0.4, 0.4) * w)
		_beam(b, p, Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.1, 0.75), rng.randf_range(-1, 1)).normalized() * rng.randf_range(2.0, 4.2), 0.17, BEAM.darkened(rng.randf_range(0.0, 0.4)))
	# bricks and lumps of wall thrown out round it
	for k in (4 if shed else 12):
		var along := rng.randf() < l / (l + w)
		var x := rng.randf_range(-0.5, 0.5) * l if along else signf(rng.randf() - 0.5) * (l * 0.5 + rng.randf_range(0.5, 3.5))
		var z := signf(rng.randf() - 0.5) * (w * 0.5 + rng.randf_range(0.5, 3.5)) if along else rng.randf_range(-0.5, 0.5) * w
		b.box_rotated(Vector3(x, ground.call(x, z) - 0.08, z), Vector3(rng.randf_range(0.35, 1.1), rng.randf_range(0.2, 0.55), rng.randf_range(0.3, 0.8)),
			rng.randf() * PI, (heap if rng.randf() < 0.6 else col).darkened(rng.randf_range(0.0, 0.25)))
	# a church's tower: a stump
	if d["tower_w"] > 0.0:
		var t: float = d["tower_w"]
		b.box(Vector3(-l * 0.5 - t * 0.3, -1.0, 0), Vector3(t, 1.0 + d["tower_h"] * 0.28, t), col.darkened(0.22), heap.darkened(0.2))
		for k in 6:
			b.box_rotated(Vector3(-l * 0.5 - t * rng.randf_range(0.3, 1.9), ground.call(-l * 0.5 - t, 0) - 0.1, rng.randf_range(-1, 1) * t), Vector3(rng.randf_range(0.8, 1.8), rng.randf_range(0.5, 1.1), rng.randf_range(0.7, 1.4)), rng.randf() * PI, col.darkened(rng.randf_range(0.2, 0.4)))
	# from the house's axes into the section's
	var turn := Basis(Vector3.UP, atan2(d["sn"], d["c"]))
	var at := Vector3(d["x"] - corner.x, d["y"], d["z"] - corner.y)
	for i in range(from, b.verts.size()):
		b.verts[i] = turn * b.verts[i] + at
		b.norms[i] = turn * b.norms[i]


## A piece of wall from `a` to `e`, broken off at h0 on one end and h1 on the other.
static func _wall(b: MeshBatch, a: float, e: float, off: float, h0: float, h1: float, thick: float, long: bool, out_col: Color, in_col: Color, top_col: Color) -> void:
	var at := func(s: float, y: float, t: float) -> Vector3:
		return Vector3(s, y, off + t) if long else Vector3(off + t, y, -s)
	var t := thick * 0.5
	var front := out_col if off > 0.0 else in_col
	var back := in_col if off > 0.0 else out_col
	b.quad(at.call(a, -2.3, t), at.call(e, -2.3, t), at.call(e, h1, t), at.call(a, h0, t), front)
	b.quad(at.call(e, -2.3, -t), at.call(a, -2.3, -t), at.call(a, h0, -t), at.call(e, h1, -t), back)
	b.quad(at.call(a, h0, t), at.call(e, h1, t), at.call(e, h1, -t), at.call(a, h0, -t), top_col)
	b.quad(at.call(a, -0.3, -t), at.call(a, -0.3, t), at.call(a, h0, t), at.call(a, h0, -t), top_col)
	b.quad(at.call(e, -0.3, t), at.call(e, -0.3, -t), at.call(e, h1, -t), at.call(e, h1, t), top_col)


static func _beam(b: MeshBatch, foot: Vector3, along: Vector3, thick: float, col: Color) -> void:
	var x := along.cross(Vector3.UP if absf(along.normalized().y) < 0.9 else Vector3.RIGHT).normalized() * thick * 0.5
	var y := x.cross(along).normalized() * thick * 0.5
	for f: Array in [[x, y], [y, -x], [-x, -y], [-y, x]]:
		var p: Vector3 = f[0] + f[1]
		var q: Vector3 = f[0] - f[1]
		b.quad(foot + q, foot + q + along, foot + p + along, foot + p, col)
	b.quad(foot + along - x - y, foot + along + x - y, foot + along + x + y, foot + along - x + y, col)
