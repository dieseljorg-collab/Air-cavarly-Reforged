class_name Destructibles
extends Node3D
## Walls, houses and cover that heavy weapons knock down: rockets, missiles, RPGs, 20 mm shells
## and heavy machine-gun rounds.
##
## Every wall, hut, sandbag line, bunker and crate of the enemy's positions (Settlements, the Battlefield's own
## cover) is registered here as a structure: the vertices it was drawn with in its place's
## mesh (one mesh per place, so still one draw call), its obstacle box and its hit points.
##
## - Walls and sandbag lines are split into BAY-long bays with their own hit points. A bay that
##   loses them is breached: the wall's obstacle box splits round the gap (sight, fire and men
##   pass through), and rubble lies in it. Bays that are hurt but standing show holes.
## - Houses and bunkers hold up to a point, showing holes where they were hit, then fall in:
##   a rubble mound with broken wall stubs and beams (low cover, a roof the aircraft can land
##   on at mound height).
## - Crates and market stalls are smashed flat.
## - Everything else (the airfields' buildings, towers, tents) never falls, but rockets still burst
##   on it: `segment_hit` is what HeliRockets flies into.
## - The towns' houses are not registered here (there are too many): `towns` looks after them and is
##   asked along with the rest.
##
## A change is drawn by rebuilding that place's mesh (under half a millisecond for the
## biggest place) at most once a frame. The rest of the game hears about it through signals:
## `obstacles_changed` (Battlefield, ObstacleIndex), `fell` (soldiers caught in it, dust, sound)
## and `state_changed` (the co-op host sends it on).

## Obstacle boxes that went away and the ones that took their place (Arrays of AABB).
signal obstacles_changed(removed: Array, added: Array)
## A bay of wall or a whole building came down. `footprint`: what fell; `big`: a building.
signal fell(footprint: AABB, kind: String, big: bool)

## A structure's hit points changed (co-op host: send them to the clients).
signal state_changed(sid: int)

const BAY := 3.0                    # metres of wall per bay
## Hit points per bay (walls, sandbags) or per structure. A 2.75"/S-5 rocket bursting against a
## wall does up to 160: a direct hit breaches a bay; two or three into a house bring it down.
const KINDS := {
	"wall": 110.0,                  # low stone and earth walls
	"sandbag": 260.0,
	"house": 380.0,
	"bunker": 900.0,
	"crate": 45.0,                  # woodpiles, carts, crates, market stalls
	"solid": INF,                   # hangars, towers, tents
}
## A blast reaches structures only within this share of its radius (overpressure falls off far
## quicker than fragments).
const REACH := 0.55
const DAMAGED := 0.6                # below this share of their hit points they show holes
const MARKS := 4                    # holes drawn per building
const CELL := 32.0
const RUBBLE_H := 1.1               # a fallen house's mound, above its floor
const DARK := Color(0.1, 0.085, 0.075)
const WOOD := Color(0.4, 0.3, 0.2)
const MAX_DUST := 6


class Structure:
	var id := 0
	var kind := ""
	var place := -1                 # index into _places, -1 = not drawn by us
	var v0 := 0                     # vertices [v0, v1) in the place's mesh
	var v1 := 0
	var box: AABB                   # as built
	var floor_y := 0.0              # ground level it stands on
	var col := Color.WHITE
	var axis := 0                   # walls: 0 = runs along x, 2 = along z
	var hp := PackedFloat32Array()  # per bay (walls) or one
	var max_hp := 0.0
	var down := PackedByteArray()   # per bay: 1 once fallen (to tell what is new)
	var boxes: Array[AABB] = []     # obstacle boxes now
	var roofs: Array[AABB] = []     # roof boxes as built (houses)
	var marks := PackedVector3Array()
	var hidden := false             # its original vertices are to go (ruins drawn instead)
	var folded := false             # ... and have gone

	func bays() -> int:
		return hp.size()

	func is_wall() -> bool:
		return kind == "wall" or kind == "sandbag"

	func fallen() -> bool:
		return not is_wall() and hp.size() > 0 and hp[0] <= 0.0

	func damaged() -> bool:
		for h in hp:
			if h < max_hp:
				return true
		return false

	## The bay `i` of a wall as a box.
	func bay_box(i: int) -> AABB:
		var n := hp.size()
		var b := box
		var len := b.size[axis] / n
		b.position[axis] += len * i
		b.size[axis] = len
		return b


var towns: TownDamage                # the houses of the towns (null in tests of the Battlefield alone)
var settlements: Settlements        # roofs (may be null in tests of the Battlefield alone)
## The obstacle list our structures' boxes live in (Settlements.obstacles); kept in step.
var obstacle_list: Array[AABB] = []
var _st: Array[Structure] = []
var _grid := {}                     # Vector2i -> Array[int] structure ids by every cell they cover
var _places: Array = []             # {mi, batch, mat, dirty}
var _dirty := {}                    # place index -> true
var _dust: Array = []               # [CPUParticles3D, seconds left]
var _box_owner := {}                # AABB -> structure id (registered boxes, to skip on register_rest)


# --- building up ---------------------------------------------------------------------------
## A new place (one mesh): structures drawn into it name the index this returns.
func begin_place() -> int:
	_places.append({"mi": null, "batch": null, "mat": null, "hurt": {}})
	return _places.size() - 1


## The place's mesh is made. `batch` is kept (its arrays are what gets redrawn), but only if
## something in it can fall.
func finish_place(i: int, mi: MeshInstance3D, batch: MeshBatch) -> void:
	var p: Dictionary = _places[i]
	p["mi"] = mi
	var any := false
	for st in _st:
		if st.place == i and not is_inf(st.max_hp):
			any = true
			break
	if any and mi:
		p["batch"] = batch
		p["mat"] = mi.mesh.surface_get_material(0) if mi.mesh and mi.mesh.get_surface_count() > 0 else null


## A structure: `kind` from KINDS, drawn as vertices [v0, v1) of place `place`'s batch.
## Returns its id. `floor_y`: the ground it stands on.
func register(kind: String, place: int, v0: int, v1: int, box: AABB, col: Color, floor_y: float,
		roofs: Array = []) -> int:
	var st := Structure.new()
	st.id = _st.size()
	st.kind = kind
	st.place = place
	st.v0 = v0
	st.v1 = v1
	st.box = box
	st.floor_y = floor_y
	st.col = col
	st.max_hp = KINDS[kind]
	st.axis = 0 if box.size.x >= box.size.z else 2
	var n := maxi(1, roundi(box.size[st.axis] / BAY)) if st.is_wall() else 1
	st.hp.resize(n)
	st.hp.fill(st.max_hp)
	st.down.resize(n)
	st.down.fill(0)
	st.boxes = [box]
	for r in roofs:
		st.roofs.append(r)
	_st.append(st)
	_box_owner[box] = st.id
	_add_to_grid(st.id, box)
	return st.id


## Every box in `boxes` not registered yet stands for something that never falls (hangars, tents...).
func register_rest(boxes: Array[AABB]) -> void:
	for b in boxes:
		if not _box_owner.has(b):
			register("solid", -1, 0, 0, b, Color.WHITE, b.position.y)


func count() -> int:
	return _st.size()


func structure(sid: int) -> Structure:
	return _st[sid]


## The structure whose box (as built) is `box`, or -1.
func id_of(box: AABB) -> int:
	return int(_box_owner.get(box, -1))


func _add_to_grid(sid: int, box: AABB) -> void:
	for cz in range(floori(box.position.z / CELL), floori(box.end.z / CELL) + 1):
		for cx in range(floori(box.position.x / CELL), floori(box.end.x / CELL) + 1):
			var k := Vector2i(cx, cz)
			if not _grid.has(k):
				_grid[k] = []
			(_grid[k] as Array).append(sid)


## Structure ids in the cells round x/z (lo..hi).
func _ids_in(lo: Vector2, hi: Vector2) -> Array:
	var out := []
	var c0 := Vector2i(floori(lo.x / CELL), floori(lo.y / CELL))
	var c1 := Vector2i(floori(hi.x / CELL), floori(hi.y / CELL))
	if (c1.x - c0.x + 1) * (c1.y - c0.y + 1) > 64:
		return range(_st.size())        # a very long reach: everything
	var seen := {}
	for cx in range(c0.x, c1.x + 1):
		for cz in range(c0.y, c1.y + 1):
			var ids = _grid.get(Vector2i(cx, cz))
			if ids == null:
				continue
			for sid: int in ids:
				if not seen.has(sid):
					seen[sid] = true
					out.append(sid)
	return out


# --- what flies into them -------------------------------------------------------------------
## The first point on the segment a -> b that touches any structure standing (walls, houses,
## rubble...), or Vector3.INF.
func segment_hit(a: Vector3, b: Vector3) -> Vector3:
	var best := INF
	var out := Vector3.INF
	var lo := Vector2(minf(a.x, b.x), minf(a.z, b.z))
	var hi := Vector2(maxf(a.x, b.x), maxf(a.z, b.z))
	for sid: int in _ids_in(lo, hi):
		var st := _st[sid]
		if st.box.position.y > maxf(a.y, b.y) or st.box.end.y + RUBBLE_H < minf(a.y, b.y):
			continue
		for box in st.boxes:
			var hit = box.intersects_segment(a, b)
			if hit != null:
				var d := a.distance_squared_to(hit)
				if d < best:
					best = d
					out = hit
	if towns:
		var house := towns.segment_hit(a, b)
		if house != Vector3.INF and a.distance_squared_to(house) < best:
			out = house
	return out


## An explosion at `at`: structures within `radius` * REACH take `damage`, less further off.
## `scale` softens it for warheads that make holes rather than knock walls down (RPG HEAT).
func blast(at: Vector3, radius: float, damage: float, scale := 1.0) -> void:
	var reach := radius * REACH
	if reach <= 0.05 or damage <= 0.0:
		return
	if towns:
		towns.blast(at, radius, damage, scale)
	var changed: Array[Structure] = []
	for sid: int in _ids_in(Vector2(at.x - reach, at.z - reach), Vector2(at.x + reach, at.z + reach)):
		var st := _st[sid]
		if is_inf(st.max_hp) or st.fallen():
			continue
		if _dist(st.box, at) >= reach:
			continue
		var hurt := false
		for i in st.bays():
			if st.hp[i] <= 0.0:
				continue
			var d := _dist(st.bay_box(i) if st.is_wall() else st.box, at)
			if d >= reach:
				continue
			var k := 1.0 - d / reach
			st.hp[i] -= damage * scale * k * k      # a direct hit breaches a bay, the next ones are holed
			hurt = true
		if hurt:
			_mark(st, at)
			changed.append(st)
	for st in changed:
		_refresh(st)


## A heavy round (12.7 mm and up) stopped by the box `box` between a and b: chips at it. Rifle
## rounds do nothing to a mud wall.
func round_hit(box: AABB, a: Vector3, b: Vector3, round_id: String) -> void:
	var cal := float(Ballistics.TERMINAL.get(round_id, {}).get("cal", 0.0))
	if cal < 12.0 or cal > 40.0:
		return
	var hit = box.intersects_segment(a, b)
	var at: Vector3 = hit if hit != null else b
	var dmg := (cal - 10.0) * 2.6        # 12.7 mm: 7, 14.5 mm: 12, 20 mm: 26 (plus its HE burst)
	var sid := _owner_of(box)
	if sid < 0:
		if towns:
			towns.round_hit(at, dmg)
		return
	var st := _st[sid]
	if is_inf(st.max_hp) or st.fallen():
		return
	var i := 0
	if st.is_wall():
		var t := (at[st.axis] - st.box.position[st.axis]) / maxf(st.box.size[st.axis], 0.01)
		i = clampi(int(t * st.bays()), 0, st.bays() - 1)
	if st.hp[i] <= 0.0:
		return
	st.hp[i] -= dmg
	if st.hp[i] < st.max_hp * DAMAGED or st.hp[i] <= 0.0:
		_mark(st, at)
	_refresh(st)


## The structure one of whose boxes now is `box`, or -1.
func _owner_of(box: AABB) -> int:
	var sid := id_of(box)
	if sid >= 0 and _st[sid].boxes.has(box):
		return sid
	var c := box.get_center()
	for s: int in _ids_in(Vector2(c.x, c.z), Vector2(c.x, c.z)):
		if _st[s].boxes.has(box):
			return s
	return -1


static func _dist(box: AABB, p: Vector3) -> float:
	var q := Vector3(clampf(p.x, box.position.x, box.end.x), clampf(p.y, box.position.y, box.end.y), clampf(p.z, box.position.z, box.end.z))
	return q.distance_to(p)


func _mark(st: Structure, at: Vector3) -> void:
	if st.marks.size() < MARKS:
		st.marks.append(at)


# --- co-op --------------------------------------------------------------------------------
## Hit points as the host has them (co-op client): draws and reports the change like a hit here.
func apply_hp(sid: int, hp: PackedFloat32Array) -> void:
	if sid < 0 or sid >= _st.size():
		return
	var st := _st[sid]
	if hp.size() != st.hp.size():
		return
	st.hp = hp.duplicate()
	if st.damaged() and st.marks.is_empty():
		st.marks.append(st.box.get_center())
	_refresh(st)


# --- after a hit -----------------------------------------------------------------------------
func _refresh(st: Structure) -> void:
	var old := st.boxes.duplicate()
	var fell_now: Array[AABB] = []
	for i in st.bays():
		if st.hp[i] <= 0.0 and st.down[i] == 0:
			st.down[i] = 1
			fell_now.append(st.bay_box(i) if st.is_wall() else st.box)
	if not fell_now.is_empty():
		st.boxes = _boxes_now(st)
		st.hidden = true
		if not st.is_wall():
			if settlements:
				for r in st.roofs:
					settlements.remove_roof(r)
				if not st.boxes.is_empty():
					settlements.add_roof(st.boxes[0])
		var removed := []
		var added := []
		for b in old:
			if not st.boxes.has(b):
				removed.append(b)
				obstacle_list.erase(b)
		for b in st.boxes:
			if not old.has(b):
				added.append(b)
				obstacle_list.append(b)
		if not removed.is_empty() or not added.is_empty():
			obstacles_changed.emit(removed, added)
		var big := st.kind == "house" or st.kind == "bunker"
		for f in fell_now:
			fell.emit(f, st.kind, big)
			_spawn_dust(f, big)
	if st.place >= 0 and _places[st.place]["batch"] != null:
		_dirty[st.place] = true
		_places[st.place]["hurt"][st.id] = true      # drawn as a ruin from now on
	state_changed.emit(st.id)


## Obstacle boxes of a structure with what has fallen taken out.
func _boxes_now(st: Structure) -> Array[AABB]:
	var out: Array[AABB] = []
	if st.is_wall():
		var i := 0
		while i < st.bays():
			if st.hp[i] <= 0.0:
				i += 1
				continue
			var j := i
			while j + 1 < st.bays() and st.hp[j + 1] > 0.0:
				j += 1
			var a := st.bay_box(i)
			out.append(a.merge(st.bay_box(j)))
			i = j + 1
		return out
	if st.fallen():
		if st.kind == "house" or st.kind == "bunker":
			var b := st.box
			b.size.y = st.floor_y + RUBBLE_H - b.position.y
			out.append(b)
		return out
	return [st.box]


func _process(dt: float) -> void:
	if not _dirty.is_empty():
		for i: int in _dirty:
			_redraw(i)
		_dirty.clear()
	var k := 0
	while k < _dust.size():
		_dust[k][1] -= dt
		if _dust[k][1] <= 0.0:
			(_dust[k][0] as Node).queue_free()
			_dust.remove_at(k)
			continue
		k += 1


## Redraw a place now (normally once a frame from _process; tests and screenshots call it).
func redraw_now() -> void:
	for i: int in _dirty:
		_redraw(i)
	_dirty.clear()


func _redraw(i: int) -> void:
	var p: Dictionary = _places[i]
	var base: MeshBatch = p["batch"]
	var mi: MeshInstance3D = p["mi"]
	if base == null or mi == null:
		return
	var ruins := MeshBatch.new()
	ruins.snow = false                       # freshly broken
	for sid: int in p["hurt"]:
		var st := _st[sid]
		if st.hidden and not st.folded and st.v1 > st.v0:
			# fold its original triangles away for good (degenerate: nothing drawn)
			st.folded = true
			var p0 := base.verts[st.v0]
			for v in range(st.v0, st.v1):
				base.verts[v] = p0
		_draw_ruin(ruins, st)
	var mesh := mi.mesh as ArrayMesh
	mesh.clear_surfaces()
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = base.verts + ruins.verts
	arr[Mesh.ARRAY_NORMAL] = base.norms + ruins.norms
	arr[Mesh.ARRAY_COLOR] = base.cols + ruins.cols
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	if p["mat"]:
		mesh.surface_set_material(0, p["mat"])


# --- what is left standing ---------------------------------------------------------------
func _draw_ruin(b: MeshBatch, st: Structure) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = st.id * 7919 + 17
	if st.is_wall():
		_draw_wall(b, st, rng)
	elif st.fallen():
		if st.kind == "crate":
			_draw_splinters(b, st, rng)
		else:
			_draw_rubble(b, st, rng)
	else:
		_draw_holes(b, st)


func _draw_wall(b: MeshBatch, st: Structure, rng: RandomNumberGenerator) -> void:
	var across := 2 if st.axis == 0 else 0
	var thick := st.box.size[across]
	var h := st.box.end.y - st.floor_y
	var rubble := st.col.darkened(0.18) if st.kind == "wall" else st.col.darkened(0.1)
	for i in st.bays():
		var bb := st.bay_box(i)
		var c := bb.get_center()
		var len := bb.size[st.axis]
		if st.hp[i] <= 0.0:
			# the gap: broken bricks spilled both sides of where it stood
			for k in 5:
				var off := Vector3.ZERO
				off[st.axis] = rng.randf_range(-0.45, 0.45) * len
				off[across] = rng.randf_range(-1.0, 1.0) * (thick + 0.9)
				var size := Vector3(rng.randf_range(0.5, 1.1), rng.randf_range(0.2, 0.55), rng.randf_range(0.4, 0.9))
				b.box_rotated(Vector3(c.x + off.x, st.floor_y - 0.1, c.z + off.z), size, rng.randf() * PI, rubble.darkened(rng.randf_range(0.0, 0.12)))
			continue
		if not st.hidden:
			if st.hp[i] < st.max_hp * DAMAGED:
				_hole(b, Vector3(c.x, st.floor_y + h * 0.5, c.z), st.axis, len * 0.35, h * 0.35, thick + 0.08)
			continue
		# standing bay of a breached wall: drawn again, with its broken edge lower
		var left := i > 0 and st.hp[i - 1] <= 0.0
		var right := i < st.bays() - 1 and st.hp[i + 1] <= 0.0
		var lo := bb.position[st.axis]
		var hi := bb.end[st.axis]
		var cut := minf(0.8, len * 0.3)
		if left:
			_wall_block(b, st, lo, lo + cut, h * rng.randf_range(0.45, 0.65))
			lo += cut
		if right:
			_wall_block(b, st, hi - cut, hi, h * rng.randf_range(0.45, 0.65))
			hi -= cut
		_wall_block(b, st, lo, hi, h)
		if st.hp[i] < st.max_hp * DAMAGED:
			_hole(b, Vector3(c.x, st.floor_y + h * 0.5, c.z), st.axis, len * 0.35, h * 0.35, thick + 0.08)


## A piece of wall from `lo` to `hi` along its axis, `h` high above its floor.
func _wall_block(b: MeshBatch, st: Structure, lo: float, hi: float, h: float) -> void:
	var c := st.box.get_center()
	c[st.axis] = (lo + hi) * 0.5
	var size := st.box.size
	size[st.axis] = hi - lo
	size.y = st.floor_y + h - st.box.position.y
	b.box(Vector3(c.x, st.box.position.y, c.z), size, st.col, st.col.lightened(0.08))


## A dark ragged hole through a wall (both faces): `axis` is the way the wall runs.
func _hole(b: MeshBatch, c: Vector3, axis: int, w: float, h: float, through: float) -> void:
	var size := Vector3(through, h, through)
	size[axis] = w
	b.box(c - Vector3(0, h * 0.5, 0), size, DARK)
	var ring := size * Vector3(1, 1.5, 1)
	ring[axis] = w * 1.6
	var across := 2 if axis == 0 else 0
	ring[across] = through - 0.04
	b.box(c - Vector3(0, ring.y * 0.5, 0), ring, Color(0.25, 0.22, 0.19))


## Holes where a building was hit, on the face nearest each hit.
func _draw_holes(b: MeshBatch, st: Structure) -> void:
	if st.hp[0] >= st.max_hp * DAMAGED and st.kind != "crate":
		# hurt a little: a scorch where it was hit
		for m in st.marks:
			_face_patch(b, st, m, 1.6, 1.3, Color(0.2, 0.18, 0.16), 0.03)
		return
	if st.kind == "crate":
		return
	for m in st.marks:
		_face_patch(b, st, m, 2.4, 1.9, Color(0.22, 0.2, 0.18), 0.03)
		_face_patch(b, st, m, 1.3, 1.0, DARK, 0.06)


func _face_patch(b: MeshBatch, st: Structure, at: Vector3, w: float, h: float, col: Color, out: float) -> void:
	var box := st.box
	var c := box.get_center()
	var d := at - c
	var y := clampf(at.y, st.floor_y + h * 0.5 + 0.3, box.end.y - h * 0.5 - 0.2)
	var foot: Vector3
	var size: Vector3
	# the face the hit was nearest to (by the box's shape)
	if absf(d.x) / maxf(box.size.x, 0.1) > absf(d.z) / maxf(box.size.z, 0.1):
		var x := box.end.x if d.x > 0.0 else box.position.x
		foot = Vector3(x, y - h * 0.5, clampf(at.z, box.position.z + w * 0.5, box.end.z - w * 0.5))
		size = Vector3(out * 2.0, h, w)
	else:
		var z := box.end.z if d.z > 0.0 else box.position.z
		foot = Vector3(clampf(at.x, box.position.x + w * 0.5, box.end.x - w * 0.5), y - h * 0.5, z)
		size = Vector3(w, h, out * 2.0)
	b.box(foot, size, col)


## A fallen house: a mound of mud brick, broken wall stubs at some corners, roof beams on top.
func _draw_rubble(b: MeshBatch, st: Structure, rng: RandomNumberGenerator) -> void:
	var box := st.box
	var c := box.get_center()
	var sx := box.size.x
	var sz := box.size.z
	var rub := st.col.darkened(0.22)
	var base_y := box.position.y
	var mound := st.floor_y + RUBBLE_H - base_y
	# a heap of broken mud brick: two lumpy frusta along the long side
	var long_x := sx >= sz
	var r := minf(sx, sz) * 0.62
	for k in [-1.0, 1.0]:
		var off: float = (maxf(sx, sz) * 0.5 - r * 0.8) * k
		var foot := Vector3(c.x + (off if long_x else 0.0), base_y, c.z + (0.0 if long_x else off))
		b.cone(foot, r, mound + rng.randf_range(0.1, 0.5), 7, rub.darkened(rng.randf_range(0.0, 0.08)), r * 0.35, rng.randf() * TAU)
	b.box(Vector3(c.x, base_y, c.z), Vector3(sx * 0.7, mound * 0.8, sz * 0.7), rub, rub.lightened(0.05))
	var corners := [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]
	var h := box.end.y - st.floor_y
	for k in 4:
		if rng.randf() < 0.35:
			continue
		var cn: Vector2 = corners[k]
		var along_x := rng.randf() < 0.5
		var len := rng.randf_range(1.2, 2.6)
		var size := Vector3(len, 0, 0.55) if along_x else Vector3(0.55, 0, len)
		size.y = st.floor_y + h * rng.randf_range(0.35, 0.7) - box.position.y
		var p := Vector3(c.x + cn.x * (sx * 0.5 - size.x * 0.5), box.position.y, c.z + cn.y * (sz * 0.5 - size.z * 0.5))
		b.box(p, size, st.col, st.col.darkened(0.1))
	for k in 4:
		var p := Vector3(c.x + rng.randf_range(-0.35, 0.35) * sx, st.floor_y + RUBBLE_H - 0.15, c.z + rng.randf_range(-0.35, 0.35) * sz)
		b.box_rotated(p, Vector3(rng.randf_range(2.0, 3.6), 0.16, 0.16), rng.randf() * PI, WOOD.darkened(rng.randf_range(0.1, 0.45)))
	for k in 10:
		var p := Vector3(c.x + rng.randf_range(-0.6, 0.6) * sx, st.floor_y + rng.randf_range(-0.1, RUBBLE_H * 0.7), c.z + rng.randf_range(-0.6, 0.6) * sz)
		b.box_rotated(p, Vector3(rng.randf_range(0.5, 1.3), rng.randf_range(0.3, 0.7), rng.randf_range(0.4, 1.1)), rng.randf() * PI, st.col.darkened(rng.randf_range(0.05, 0.3)))
	for m in st.marks:
		# scorched where it was hit
		b.cone(Vector3(m.x, st.floor_y + RUBBLE_H - 0.1, m.z), 1.4, 0.35, 6, Color(0.16, 0.14, 0.12), 0.5)


## A crate, cart or stall smashed flat.
func _draw_splinters(b: MeshBatch, st: Structure, rng: RandomNumberGenerator) -> void:
	var c := st.box.get_center()
	for k in 4:
		var p := Vector3(c.x + rng.randf_range(-0.7, 0.7) * st.box.size.x, st.floor_y - 0.05, c.z + rng.randf_range(-0.7, 0.7) * st.box.size.z)
		b.box_rotated(p, Vector3(rng.randf_range(0.6, 1.4), 0.18, rng.randf_range(0.2, 0.5)), rng.randf() * PI, st.col.darkened(rng.randf_range(0.2, 0.5)))


# --- dust -------------------------------------------------------------------------------------
## `up`: half the height of the cloud when it starts (a house still sinking in it: TownDamage).
func _spawn_dust(f: AABB, big: bool, up := 0.5) -> void:
	if _dust.size() >= MAX_DUST or not is_inside_tree() or DisplayServer.get_name() == "headless":
		return
	# looked at once, here: a visibility range measures to the middle of the cloud's box, and until every puff is
	# out that box reaches back to the middle of the map, so far from there the dust would never be drawn
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_to(f.get_center()) > 2500.0:
		return
	var p := CPUParticles3D.new()
	p.one_shot = true
	p.explosiveness = 0.85
	p.amount = (32 if big else 16) if up < 1.0 else 24
	p.lifetime = (7.0 if big else 4.5) if up < 1.0 else 5.5
	p.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	p.emission_box_extents = Vector3(f.size.x * 0.5, up, f.size.z * 0.5)
	p.direction = Vector3.UP
	p.spread = 70.0
	p.initial_velocity_min = 1.0
	p.initial_velocity_max = 4.0 if big else 2.5
	p.gravity = Vector3(0, -0.6, 0)
	p.damping_min = 0.8
	p.damping_max = 1.4
	p.scale_amount_min = 4.0 if big else 2.4
	p.scale_amount_max = 8.0 if big else 4.5
	var curve := Curve.new()
	curve.max_value = 2.0
	curve.add_point(Vector2(0, 0.6))
	curve.add_point(Vector2(1, 2.0))
	p.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.5, 0.44, 0.36, 0.95))
	grad.add_point(0.35, Color(0.58, 0.52, 0.43, 0.75))
	grad.set_color(2, Color(0.66, 0.6, 0.52, 0.0))
	p.color_ramp = grad
	var q := QuadMesh.new()
	q.size = Vector2(2.0, 2.0)
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.billboard_keep_scale = true          # or every puff is drawn at the quad's own 2 m
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.albedo_texture = DamageFx._soft_dot()
	q.material = m
	p.mesh = q
	p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(p)
	p.global_position = Vector3(f.get_center().x, f.position.y + 0.3 + up, f.get_center().z)
	p.emitting = true
	_dust.append([p, p.lifetime + 0.5])
