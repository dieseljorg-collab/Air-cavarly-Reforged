class_name GulfScenery
extends RefCounted
## What people built (and what the war left) on the Gulf War map: concrete towns laid out in
## blocks, mosques, water towers, the air base, the Iraqi forts, gun pits and dug-in tanks, the oil
## gathering centre, pipelines and power lines, the burnt-out convoy on Highway 80 and the lakes
## of spilled crude. Settlements makes one of these on the desert map; everything is drawn
## with its MeshBatches (a place is one draw call) and registered with its obstacles, roofs and
## Destructibles, so soldiers, aircraft and rockets treat it like the mountain villages.

const PLASTER := [Color(0.70, 0.64, 0.54), Color(0.63, 0.56, 0.45), Color(0.75, 0.71, 0.63), Color(0.58, 0.51, 0.41), Color(0.66, 0.59, 0.49)]
const CONCRETE := Color(0.55, 0.53, 0.48)
const SAND := Color(0.54, 0.45, 0.32)
const STEEL := Color(0.42, 0.42, 0.40)
const BURNT := Color(0.17, 0.14, 0.12)
const RUST := Color(0.33, 0.21, 0.14)
const DARK := Color(0.11, 0.10, 0.09)
const GLASS := Color(0.16, 0.20, 0.23)
const OLIVE := Color(0.42, 0.40, 0.27)
const ASPHALT := Color(0.21, 0.21, 0.205)

const PLOT := 34.0                 # a town block, and the street round it
const STREET := 13.0
const STOREY := 3.3
const DRAW_FAR := 3000.0           # wrecks, pylons and pipes are not drawn further off than this

var s: Settlements
var t: Terrain
var _rng := RandomNumberGenerator.new()


func _init(settlements: Settlements) -> void:
	s = settlements
	t = settlements.terrain
	_rng.seed = 1991


# --- towns ---------------------------------------------------------------------------------------
## A town on a street grid round an open square: walled villas, and in the city blocks of flats.
func town(v: Dictionary) -> void:
	var b := MeshBatch.new()
	var c: Vector2 = v["center"]
	var style: String = v["style"]
	var radius: float = v["radius"]
	var pitch := PLOT + STREET
	var plots := []
	var n := int(ceil(radius / pitch)) + 1
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var p := c + Vector2(i, j) * pitch
			if (i == 0 and j == 0) or p.distance_to(c) > radius + 12.0 or t.distance_to_road(p, 60.0) < PLOT * 0.5 + 10.0:
				continue
			plots.append([p.distance_to(c), p, i, j])
	plots.sort_custom(func(a: Array, e: Array) -> bool: return a[0] < e[0])
	if plots.size() > int(v["compounds"]):
		plots.resize(int(v["compounds"]))
	for k in plots.size():
		var p: Vector2 = plots[k][1]
		if k == 0:
			_mosque(b, p, style == "city")
		elif style == "city" and k % 3 != 1:
			_flats(b, p, _rng.randi_range(4, 7))
		elif style == "farm":
			_farmyard(b, p)
		elif k % 5 == 4:
			_shops(b, p)
		else:
			_villa(b, p, _rng.randi_range(1, 2))
	# the square: a dry fountain and a few abandoned cars
	var g := t.height(c.x + 9.0, c.y + 9.0)
	b.cylinder(Vector3(c.x + 9.0, g - 0.2, c.y + 9.0), 3.0, 0.8, 10, CONCRETE)
	for k in 3:
		wreck(b, c + Vector2.from_angle(_rng.randf() * TAU) * _rng.randf_range(12.0, 24.0), _rng.randf() * TAU, "car")
	s._finish(b, "Village_" + v["name"])
	if style != "farm":
		_water_towers(c + Vector2(-radius - 45.0, radius * 0.35), 5 if style == "city" else 3, v["name"])
	if style == "city":
		_kuwait_towers(Vector2(4480, -735))


## A flat-roofed concrete building with rows of windows, `floors` storeys high.
func _block(b: MeshBatch, at: Vector2, size: Vector2, floors: int, col: Color, kind := "house") -> void:
	var v0 := b.verts.size()
	var w0 := s.windows.size()
	var h := floors * STOREY + 0.4
	var box := s._solid(b, at.x, at.y, Vector3(size.x, h, size.y), col, true, col.darkened(0.14))
	var top := box.end.y
	var foot := top - h
	var hx := size.x * 0.5
	var hz := size.y * 0.5
	var edge := col.lightened(0.08)
	for q in [-1.0, 1.0]:
		b.box(Vector3(at.x, top, at.y + q * (hz - 0.12)), Vector3(size.x, 0.7, 0.24), edge)
		b.box(Vector3(at.x + q * (hx - 0.12), top, at.y), Vector3(0.24, 0.7, size.y), edge)
	b.box(Vector3(at.x + _rng.randf_range(-hx, hx) * 0.4, foot, at.y + hz + 0.01), Vector3(1.4, 2.3, 0.12), DARK)
	for f in floors:
		var y := foot + f * STOREY + 1.1
		if f > 0:
			b.box(Vector3(at.x, y - 1.2, at.y), Vector3(size.x + 0.3, 0.22, size.y + 0.3), edge)      # floor band
		var nx := maxi(2, int(size.x / 3.4))
		for i in nx:
			var x := at.x - hx + size.x * (i + 0.5) / nx
			for q in [-1.0, 1.0]:
				if f == 0 and q > 0.0 and absf(x - at.x) < 2.0:
					continue
				var burnt := _rng.randf() < 0.07
				b.box(Vector3(x, y, at.y + q * (hz + 0.01)), Vector3(1.3, 1.25, 0.1), BURNT if burnt else GLASS)
				if burnt:       # soot up the wall over a burnt-out room
					b.box(Vector3(x, y + 1.25, at.y + q * (hz + 0.02)), Vector3(1.7, 0.9, 0.06), col.lerp(BURNT, 0.75))
				elif i % 2 == 0:
					s.windows.append(Vector3(x, y + 0.9, at.y + q * (hz + 0.08)))
					s.window_facing.append(q)
		var nz := maxi(1, int(size.y / 4.5))
		for i in nz:
			var z := at.y - hz + size.y * (i + 0.5) / nz
			for q in [-1.0, 1.0]:
				b.box(Vector3(at.x + q * (hx + 0.01), y, z), Vector3(0.1, 1.25, 1.3), GLASS)
	# on the roof: the stair head, a water tank, air conditioners
	b.box(Vector3(at.x - hx + 2.2, top, at.y - hz + 2.4), Vector3(3.0, 2.3, 3.2), col.darkened(0.05), col.darkened(0.14))
	b.box(Vector3(at.x + hx * 0.45, top, at.y + hz * 0.2), Vector3(1.6, 1.7, 1.6), Color(0.86, 0.86, 0.84))
	b.box(Vector3(at.x + hx * 0.1, top, at.y - hz * 0.4), Vector3(1.1, 0.8, 0.9), STEEL.lightened(0.3))
	s.destructibles.register(kind, s._place, v0, b.verts.size(), box, col, foot, [box], w0, s.windows.size())


## A villa behind a garden wall, its gate towards the street on the south side.
func _villa(b: MeshBatch, at: Vector2, floors: int) -> void:
	var col: Color = PLASTER[_rng.randi() % PLASTER.size()]
	var h := PLOT * 0.5
	_yard(b, at, h, col, _rng.randf_range(0.3, 0.7))
	var size := Vector2(_rng.randf_range(13.0, 18.0), _rng.randf_range(11.0, 14.0))
	_block(b, at + Vector2(_rng.randf_range(-4.0, 4.0), -h + 3.0 + size.y * 0.5), size, floors, col)
	if _rng.randf() < 0.6:
		_block(b, at + Vector2(h - 6.0, h - 7.0), Vector2(7.0, 6.0), 1, col.darkened(0.05))      # garage
	if _rng.randf() < 0.4:
		wreck(b, at + Vector2(-8.0, 9.0), _rng.randf() * TAU, "car")


## Four walls round a yard of half-width `h`, the south one with a gate.
func _yard(b: MeshBatch, at: Vector2, h: float, col: Color, gate: float) -> void:
	var y := 2.1
	s._wall(b, at + Vector2(-h, -h), at + Vector2(h, -h), y, 0.35, col)
	s._wall(b, at + Vector2(-h, h), at + Vector2(h, h), y, 0.35, col, gate, 5.0)
	s._wall(b, at + Vector2(-h, -h + 0.4), at + Vector2(-h, h - 0.4), y, 0.35, col)
	s._wall(b, at + Vector2(h, -h + 0.4), at + Vector2(h, h - 0.4), y, 0.35, col)


func _flats(b: MeshBatch, at: Vector2, floors: int) -> void:
	var col: Color = PLASTER[_rng.randi() % PLASTER.size()]
	var long := _rng.randf() < 0.5
	_block(b, at, Vector2(28.0, 15.0) if long else Vector2(17.0, 27.0), floors, col, "bunker")
	for k in 2:
		wreck(b, at + Vector2(_rng.randf_range(-14.0, 14.0), 17.5), 0.0, "car")


## A row of shops with a deep awning and a coloured sign board.
func _shops(b: MeshBatch, at: Vector2) -> void:
	var col: Color = PLASTER[_rng.randi() % PLASTER.size()]
	for k in 2:
		var p := at + Vector2(0, -10.0 + k * 20.0)
		_block(b, p, Vector2(30.0, 9.0), 1, col)
		var g := t.height(p.x, p.y)
		b.box(Vector3(p.x, g + 2.75, p.y + 5.6), Vector3(30.0, 0.15, 2.4), Color(0.45, 0.36, 0.28))
		for i in 4:
			b.box(Vector3(p.x - 11.2 + i * 7.5, g + 2.9, p.y + 4.75), Vector3(6.0, 0.8, 0.2),
				[Color(0.65, 0.22, 0.17), Color(0.18, 0.38, 0.5), Color(0.78, 0.62, 0.2), Color(0.2, 0.42, 0.28)][(i + k) % 4])


## A farm: a low house, a long shade-roofed cattle shed and a water tank in a walled yard.
func _farmyard(b: MeshBatch, at: Vector2) -> void:
	var col: Color = PLASTER[_rng.randi() % PLASTER.size()].darkened(0.06)
	var h := PLOT * 0.5
	_yard(b, at, h, col, 0.5)
	_block(b, at + Vector2(-5.0, -h + 6.5), Vector2(16.0, 9.0), 1, col)
	var shed := at + Vector2(6.0, 7.0)
	var g := t.height(shed.x, shed.y)
	for i in 4:
		for q in [-1.0, 1.0]:
			b.box(Vector3(shed.x - 7.5 + i * 5.0, g - 0.2, shed.y + q * 3.0), Vector3(0.2, 3.0, 0.2), STEEL)
	b.box(Vector3(shed.x, g + 2.8, shed.y), Vector3(17.0, 0.15, 7.4), Color(0.62, 0.60, 0.55), Color(0, 0, 0, 0), true)
	s._breakable(b, "crate", at + Vector2(-10.0, 8.0), Vector3(3.0, 1.3, 1.6), Color(0.62, 0.54, 0.28))     # fodder
	b.cylinder(Vector3(at.x + 13.5, t.height(at.x + 13.5, at.y - 12.0), at.y - 12.0), 1.5, 3.4, 10, Color(0.75, 0.75, 0.72))


func _mosque(b: MeshBatch, at: Vector2, big: bool) -> void:
	var col := Color(0.87, 0.83, 0.74)
	var w := 20.0 if big else 15.0
	var hall := s._solid(b, at.x, at.y, Vector3(w, 6.5, w), col, true, col.darkened(0.1))
	var g := hall.end.y - 6.5
	for i in 5:
		for q in [-1.0, 1.0]:
			b.box(Vector3(at.x - w * 0.4 + i * w * 0.2, g + 1.4, at.y + q * (w * 0.5 + 0.01)), Vector3(1.2, 3.0, 0.1), GLASS)
	# the dome, in rings
	var dome := Color(0.25, 0.47, 0.45) if big else Color(0.72, 0.66, 0.50)
	var r := w * 0.32
	var y := hall.end.y
	b.cylinder(Vector3(at.x, y, at.y), r, 1.2, 12, col)
	y += 1.2
	for k in 4:
		var a0 := PI * 0.5 * k / 4.0
		var a1 := PI * 0.5 * (k + 1) / 4.0
		b.cone(Vector3(at.x, y + r * sin(a0), at.y), r * cos(a0), r * (sin(a1) - sin(a0)), 12, dome, maxf(r * cos(a1), 0.0) if k < 3 else 0.0)
	b.box(Vector3(at.x, y + r, at.y), Vector3(0.15, 1.6, 0.15), Color(0.8, 0.66, 0.25))
	# the minaret on the corner, with its gallery
	var m := at + Vector2(w * 0.5 + 2.0, w * 0.5 - 1.0)
	var mh := 30.0 if big else 21.0
	var mg := t.height(m.x, m.y)
	b.cylinder(Vector3(m.x, mg - 0.4, m.y), 1.3, mh * 0.75, 8, col)
	b.cylinder(Vector3(m.x, mg + mh * 0.72, m.y), 2.1, 0.7, 8, col.darkened(0.08))
	b.cylinder(Vector3(m.x, mg + mh * 0.74, m.y), 0.9, mh * 0.16, 8, col)
	b.cone(Vector3(m.x, mg + mh * 0.9, m.y), 1.1, mh * 0.12, 8, dome)
	s.obstacles.append(AABB(Vector3(m.x - 1.4, mg - 0.4, m.y - 1.4), Vector3(2.8, mh, 2.8)))


## Kuwait's striped mushroom water towers, in a cluster.
func _water_towers(c: Vector2, n: int, place: String) -> void:
	var b := MeshBatch.new()
	for k in n:
		var p := c + (Vector2.ZERO if k == 0 else Vector2.from_angle(TAU * k / (n - 1)) * 26.0)
		if t.distance_to_road(p, 30.0) < 12.0:
			continue
		var g := t.height(p.x, p.y)
		var h := 21.0
		b.cone(Vector3(p.x, g - 0.4, p.y), 2.2, h, 10, Color(0.80, 0.78, 0.72), 1.7)
		for q in 5:        # the cup, striped blue and white
			var r0 := lerpf(1.7, 9.5, pow(q / 5.0, 0.75))
			var r1 := lerpf(1.7, 9.5, pow((q + 1) / 5.0, 0.75))
			b.cone(Vector3(p.x, g + h - 0.5 + q * 1.5, p.y), r0, 1.5, 12, Color(0.88, 0.88, 0.86) if q % 2 == 0 else Color(0.28, 0.48, 0.66), r1)
		b.cone(Vector3(p.x, g + h + 7.0, p.y), 9.5, 1.6, 12, Color(0.86, 0.86, 0.84))
		s.obstacles.append(AABB(Vector3(p.x - 2.0, g - 0.4, p.y - 2.0), Vector3(4.0, h, 4.0)))
		s.obstacles.append(AABB(Vector3(p.x - 7.5, g + h, p.y - 7.5), Vector3(15.0, 8.0, 15.0)))
	s._finish(b, "WaterTowers_" + place)


## The three Kuwait Towers on the shore of the bay (two thirds of their real height).
func _kuwait_towers(at: Vector2) -> void:
	var b := MeshBatch.new()
	var white := Color(0.85, 0.84, 0.80)
	var teal := Color(0.22, 0.50, 0.54)
	var g := maxf(t.height(at.x, at.y), Terrain.WATER_LEVEL + 1.0)
	b.cylinder(Vector3(at.x, g - 3.0, at.y), 48.0, 4.0, 20, CONCRETE)
	g += 1.0
	for e in [[Vector2(0, 0), 122.0, [[50.0, 10.5], [82.0, 7.0]]], [Vector2(-24, 14), 96.0, [[50.0, 10.0]]], [Vector2(20, 20), 74.0, []]]:
		var p: Vector2 = at + e[0]
		var h: float = e[1]
		b.cone(Vector3(p.x, g, p.y), 4.2, h, 10, white, 0.25)
		s.obstacles.append(AABB(Vector3(p.x - 2.4, g, p.y - 2.4), Vector3(4.8, h * 0.85, 4.8)))
		for ball: Array in e[2]:
			var r: float = ball[1]
			for k in 6:
				var a0 := -PI * 0.5 + PI * k / 6.0
				var a1 := -PI * 0.5 + PI * (k + 1) / 6.0
				b.cone(Vector3(p.x, g + ball[0] + r * sin(a0), p.y), maxf(r * cos(a0), 0.05), r * (sin(a1) - sin(a0)), 14,
					teal if k % 2 == 0 else teal.lightened(0.22), maxf(r * cos(a1), 0.05))
			s.obstacles.append(AABB(Vector3(p.x - r * 0.8, g + ball[0] - r * 0.8, p.y - r * 0.8), Vector3.ONE * r * 1.6))
	s._finish(b, "KuwaitTowers")


# --- wrecks and weapons ------------------------------------------------------------------------------
## A burnt-out or abandoned vehicle: "car", "truck", "bus" or "tank".
func wreck(b: MeshBatch, at: Vector2, yaw: float, kind: String) -> void:
	var g := t.height(at.x, at.y) - 0.1
	var o := Vector3(at.x, g, at.y)
	var burnt := _rng.randf() < 0.6
	var paint: Color = [Color(0.72, 0.70, 0.66), Color(0.50, 0.20, 0.16), Color(0.24, 0.32, 0.42), Color(0.66, 0.58, 0.40)][_rng.randi() % 4]
	var col: Color = [BURNT, RUST][_rng.randi() % 2] if burnt else paint
	var part := func(p: Vector3, size: Vector3, c: Color) -> void:
		b.box_rotated(o + Basis(Vector3.UP, yaw) * p, size, yaw, c)
	var size := Vector3(1.8, 1.4, 4.4)
	match kind:
		"car":
			part.call(Vector3(0, 0.3, 0), Vector3(1.8, 0.65, 4.4), col)
			part.call(Vector3(0, 0.95, 0.3), Vector3(1.55, 0.55, 2.2), DARK if burnt else GLASS)
			part.call(Vector3(0, 1.45, 0.3), Vector3(1.5, 0.08, 1.9), col)
		"truck":
			size = Vector3(2.4, 2.4, 7.6)
			var body := col if burnt else OLIVE
			part.call(Vector3(0, 0.75, 0), Vector3(1.2, 0.35, 7.6), DARK)
			part.call(Vector3(0, 0.8, -2.7), Vector3(2.3, 1.7, 2.0), body)
			part.call(Vector3(0, 1.7, -2.75), Vector3(2.1, 0.55, 2.0), DARK)
			part.call(Vector3(0, 1.1, 1.3), Vector3(2.4, 0.15, 5.0), body.darkened(0.1))
			for q in [-1.0, 1.0]:
				part.call(Vector3(q * 1.15, 1.2, 1.3), Vector3(0.1, 0.7, 5.0), body)
				for w in [-2.7, 1.2, 2.6]:
					part.call(Vector3(q * 1.0, 0.0, w), Vector3(0.35, 1.0, 1.0), DARK)
		"bus":
			size = Vector3(2.5, 3.0, 10.5)
			part.call(Vector3(0, 0.5, 0), Vector3(2.5, 1.2, 10.5), col)
			part.call(Vector3(0, 1.7, 0), Vector3(2.4, 0.85, 10.3), DARK)
			part.call(Vector3(0, 2.55, 0), Vector3(2.5, 0.25, 10.5), col)
		"tank":
			size = Vector3(3.3, 2.2, 6.4)
			var hull: Color = BURNT.lerp(RUST, 0.4) if burnt else SAND.darkened(0.12)
			for q in [-1.0, 1.0]:
				part.call(Vector3(q * 1.4, 0.0, 0), Vector3(0.6, 1.0, 6.0), DARK.lightened(0.05))
			part.call(Vector3(0, 0.45, 0), Vector3(3.3, 0.85, 6.4), hull)
			var turn := _rng.randf_range(-0.7, 0.7)
			var tb := Basis(Vector3.UP, yaw + turn)
			var tc := o + Basis(Vector3.UP, yaw) * Vector3(0, 1.3, -0.4)
			b.cone(tc, 1.45, 0.75, 8, hull.lightened(0.04), 0.9)
			b.box_rotated(tc + tb * Vector3(0, 0.25, -3.2), Vector3(0.16, 0.16, 4.4), yaw + turn, hull.darkened(0.2))
	var hx := (absf(cos(yaw)) * size.x + absf(sin(yaw)) * size.z) * 0.45
	var hz := (absf(sin(yaw)) * size.x + absf(cos(yaw)) * size.z) * 0.45
	s.obstacles.append(AABB(Vector3(at.x - hx, g, at.y - hz), Vector3(hx * 2.0, size.y, hz * 2.0)))


## A horseshoe of bulldozed sand open to `back` (radians, x/z plane), for a vehicle or a gun.
func _revetment(b: MeshBatch, at: Vector2, r: float, back: float) -> void:
	var n := 9
	for k in n:
		var a := back + PI + lerpf(-2.2, 2.2, float(k) / (n - 1))
		var p := at + Vector2.from_angle(a) * r
		var g := t.height(p.x, p.y)
		b.cone(Vector3(p.x, g - 0.3, p.y), 3.4, 2.1, 6, SAND.darkened(_rng.randf_range(0.02, 0.12)), 0.9, a)
		s.obstacles.append(AABB(Vector3(p.x - 1.7, g - 0.3, p.y - 1.7), Vector3(3.4, 1.8, 3.4)))


## A towed howitzer, pointing along `yaw`.
func _gun(b: MeshBatch, at: Vector2, yaw: float) -> void:
	var o := Vector3(at.x, t.height(at.x, at.y), at.y)
	var bs := Basis(Vector3.UP, yaw)
	for q in [-1.0, 1.0]:
		b.box_rotated(o + bs * Vector3(q * 1.0, 0.0, 0.2), Vector3(0.25, 1.1, 1.1), yaw, DARK)
		b.box_rotated(o + bs * Vector3(q * 0.8, 0.25, 2.2), Vector3(0.2, 0.2, 3.6), yaw + q * 0.25, OLIVE)
	b.box_rotated(o + bs * Vector3(0, 0.7, -0.3), Vector3(1.8, 1.1, 0.1), yaw, OLIVE)
	var start := b.verts.size()
	b.box(Vector3.ZERO, Vector3(0.22, 0.22, 5.2), OLIVE.darkened(0.15))
	var tilt := bs * Basis(Vector3.RIGHT, 0.45)
	for i in range(start, b.verts.size()):
		b.verts[i] = tilt * (b.verts[i] + Vector3(0, 0, -1.8)) + o + Vector3(0, 1.2, 0)
		b.norms[i] = tilt * b.norms[i]
	s.obstacles.append(AABB(o - Vector3(0.9, 0, 0.9), Vector3(1.8, 1.7, 1.8)))


## A zigzag trench from a to c: dark strip between low banks of spoil (drawn on the ground).
func _trench(b: MeshBatch, a: Vector2, c: Vector2) -> void:
	var dir := (c - a).normalized()
	var side := Vector2(-dir.y, dir.x)
	var n := maxi(2, int(a.distance_to(c) / 7.0))
	var last := a
	for k in range(1, n + 1):
		var p := a.lerp(c, float(k) / n) + side * (2.2 if k % 2 == 0 else -2.2)
		for e in [[0.75, 0.08, DARK.lightened(0.06)], [2.0, 0.04, SAND.darkened(0.16)]]:
			var u := (p - last).normalized()
			var w: Vector2 = Vector2(-u.y, u.x) * float(e[0])
			var q := [last - w, last + w, p + w, p - w]
			var v := []
			for m: Vector2 in q:
				v.append(Vector3(m.x, t.height(m.x, m.y) + float(e[1]), m.y))
			b.quad(v[0], v[3], v[2], v[1], e[2])
		last = p


# --- enemy positions ----------------------------------------------------------------------------------
func outpost(site: Dictionary) -> void:
	var c: Vector2 = site["center"]
	s._build_outpost(c)                 # the sandbagged heart of every position
	var b := MeshBatch.new()
	match site.get("look", ""):
		"fort": _fort(b, c)
		"battery": _battery(b, c)
		"airfield": _airfield(b, c)
		"oil": _gathering_centre(b, c)
		"ridge": _police_post(b, c)
	s._finish(b, "Site_" + String(site["name"]).replace(" ", ""))


## Inside a triangular fort: trenches behind the walls, dug-in tanks at the corners, tents.
func _fort(b: MeshBatch, c: Vector2) -> void:
	var corners := GulfLayout.fort_corners(c)
	for k in 3:
		var a: Vector2 = c + (corners[k] - c) * 0.72
		var e: Vector2 = c + (corners[(k + 1) % 3] - c) * 0.72
		var m := (a + e) * 0.5
		if t.distance_to_road(m, 40.0) > 25.0:
			_trench(b, a.lerp(e, 0.12), e.lerp(a, 0.12))
		var p: Vector2 = c + (corners[k] - c) * 0.62
		var out := (corners[k] - c as Vector2).angle()
		_revetment(b, p, 6.5, out + PI)
		wreck(b, p, atan2(-cos(out), -sin(out)), "tank")
	for k in 3:
		s._tent(b, c + Vector2(-34.0 + k * 3.0, -24.0 + k * 12.0))


## A battery of six guns in sand pits, their ammunition and a command post.
func _battery(b: MeshBatch, c: Vector2) -> void:
	for k in 6:
		var p := c + Vector2(-125.0 + k * 50.0, 48.0 + absf(k - 2.5) * -7.0)
		if t.distance_to_road(p, 40.0) < 14.0:
			continue
		_revetment(b, p, 8.0, -PI * 0.5)
		_gun(b, p, PI)
		s._breakable(b, "crate", p + Vector2(4.5, -3.0), Vector3(1.6, 0.9, 0.9), Settlements.WOOD)
	for k in 3:
		wreck(b, c + Vector2(-42.0 + k * 9.0, -36.0), 0.1 * k, "truck")
	s._tent(b, c + Vector2(32.0, -30.0))
	s._tent(b, c + Vector2(32.0, -42.0))
	_trench(b, c + Vector2(-60, 26), c + Vector2(-22, 24))
	_trench(b, c + Vector2(22, 24), c + Vector2(60, 26))


## Ali Al Salem: runway and taxiway, hardened aircraft shelters (some holed by bombs), hangars, the
## control tower and wrecked jets.
func _airfield(b: MeshBatch, c: Vector2) -> void:
	var a: Vector2 = GulfLayout.RUNWAY[0]
	var e: Vector2 = GulfLayout.RUNWAY[1]
	var mid := (a + e) * 0.5
	var len := a.distance_to(e)
	var g := t.height(mid.x, mid.y)
	var slab := func(x: float, z: float, w: float, d: float, lift: float, col: Color) -> void:
		b.box(Vector3(x, g, z), Vector3(w, lift, d), col)
	slab.call(mid.x, mid.y, len, GulfLayout.RUNWAY_WIDTH, 0.25, ASPHALT)
	for k in int(len / 60.0):
		slab.call(a.x + 30.0 + k * 60.0, mid.y, 30.0, 0.9, 0.45, Color(0.82, 0.81, 0.76))
	for x in [a.x + 8.0, e.x - 8.0]:
		for k in 8:
			slab.call(x + (18.0 if x < mid.x else -18.0), mid.y - 17.5 + k * 5.0, 30.0, 2.0, 0.45, Color(0.82, 0.81, 0.76))
	var tz := mid.y + 90.0
	slab.call(mid.x, tz, len, 18.0, 0.16, ASPHALT.lightened(0.05))
	for x in [a.x + 12.0, mid.x, e.x - 12.0]:
		slab.call(x, mid.y + 50.0, 20.0, 70.0, 0.12, ASPHALT.lightened(0.05))
	# bomb craters across the runway
	for k in 5:
		var p := Vector2(mid.x + _rng.randf_range(-len, len) * 0.42, mid.y + _rng.randf_range(-14.0, 14.0))
		b.cone(Vector3(p.x, g + 0.25, p.y), 6.0, 0.5, 9, SAND.darkened(0.15), 4.6, k)
		b.cylinder(Vector3(p.x, g + 0.3, p.y), 4.4, 0.25, 9, BURNT)
	for k in 7:
		var p := Vector2(a.x + 90.0 + k * 135.0, tz + 55.0)
		if p.distance_to(c) < 90.0:
			continue
		slab.call(p.x, p.y - 32.0, 16.0, 30.0, 0.12, ASPHALT.lightened(0.05))
		_shelter(b, p, g, k % 3 == 1)
		if k % 2 == 0:
			_jet(b, p + Vector2(24.0, -20.0), g, _rng.randf_range(-0.6, 0.6))
	# hangar, control tower
	s._solid(b, c.x - 75.0, c.y + 20.0, Vector3(44, 11, 30), Color(0.60, 0.58, 0.50), true, Color(0.50, 0.49, 0.44))
	b.box(Vector3(c.x - 75.0, t.height(c.x - 75.0, c.y + 20.0), c.y + 4.9), Vector3(30, 8.5, 0.3), DARK)
	var tw := c + Vector2(62.0, -52.0)
	var top := s._solid(b, tw.x, tw.y, Vector3(6, 17, 6), CONCRETE, false).end.y
	b.box(Vector3(tw.x, top, tw.y), Vector3(8.5, 0.5, 8.5), CONCRETE.darkened(0.1), Color(0, 0, 0, 0), true)
	b.box(Vector3(tw.x, top + 0.5, tw.y), Vector3(7.6, 2.4, 7.6), GLASS)
	b.box(Vector3(tw.x, top + 2.9, tw.y), Vector3(8.8, 0.5, 8.8), CONCRETE)


## A hardened aircraft shelter: a concrete arch open to the taxiway (north).
func _shelter(b: MeshBatch, at: Vector2, g: float, holed: bool) -> void:
	var r := 11.0
	var d := 32.0
	var n := 8
	var col := Color(0.64, 0.59, 0.48)
	for k in n:
		var a0 := PI * k / n
		var a1 := PI * (k + 1) / n
		var p0 := Vector3(cos(a0) * r, sin(a0) * r * 0.8, 0)
		var p1 := Vector3(cos(a1) * r, sin(a1) * r * 0.8, 0)
		var o := Vector3(at.x, g - 0.2, at.y)
		var z0 := Vector3(0, 0, -d * 0.5)
		var z1 := Vector3(0, 0, d * 0.5)
		if holed and k == 3:
			b.quad(o + p0 + z1, o + p0 + z0, o + p1 + z0, o + p1 + z1, BURNT)
			continue
		b.quad(o + p0 + z1, o + p0 + z0, o + p1 + z0, o + p1 + z1, col.darkened(0.06 * (k % 2)))
		# the black mouth, set back a little, and the closed rear end
		var c0 := o + Vector3(0, 0, -d * 0.5 + 1.2)
		b.tri(c0, c0 + p1, c0 + p0, DARK)
		var c1 := o + z1
		b.tri(c1, c1 + p0, c1 + p1, col.darkened(0.1))
	var box := AABB(Vector3(at.x - r * 0.92, g - 0.2, at.y - d * 0.5), Vector3(r * 1.84, r * 0.72, d))
	s.obstacles.append(box)
	s._add_roof(box)


## A wrecked jet fighter, broken-backed on the apron.
func _jet(b: MeshBatch, at: Vector2, g: float, yaw: float) -> void:
	var o := Vector3(at.x, g, at.y)
	var bs := Basis(Vector3.UP, yaw)
	var col := Color(0.44, 0.45, 0.38).lerp(BURNT, _rng.randf_range(0.1, 0.8))
	b.box_rotated(o + bs * Vector3(0, 0.7, 0), Vector3(1.4, 1.4, 11.0), yaw, col)
	b.box_rotated(o + bs * Vector3(0, 0.9, -6.6), Vector3(0.8, 0.8, 2.4), yaw, col.darkened(0.2))
	b.box_rotated(o + bs * Vector3(0, 2.0, -3.0), Vector3(0.8, 0.6, 1.8), yaw, GLASS)
	b.box_rotated(o + bs * Vector3(0, 1.1, 1.2), Vector3(8.0, 0.15, 3.0), yaw, col.darkened(0.08))
	b.box_rotated(o + bs * Vector3(0, 1.3, 4.7), Vector3(4.0, 0.12, 1.4), yaw, col.darkened(0.08))
	b.box_rotated(o + bs * Vector3(0, 2.0, 4.6), Vector3(0.15, 2.2, 1.8), yaw, col)
	s.obstacles.append(AABB(o + Vector3(-3.0, 0, -3.0), Vector3(6.0, 2.0, 6.0)))


## An oil gathering centre: storage tanks (two burnt out), gas spheres, separators and pipe racks.
func _gathering_centre(b: MeshBatch, c: Vector2) -> void:
	var whole := []
	for k in 6:
		var p := c + Vector2(-75.0 + (k % 3) * 28.0, 47.0 + (k / 3) * 28.0)
		if t.distance_to_road(p, 40.0) < 17.0:
			continue
		if k == 1 or k == 5:
			var g := t.height(p.x, p.y)
			b.cylinder(Vector3(p.x, g - 0.3, p.y), 7.6, 6.5, 16, BURNT.lerp(RUST, 0.3))
			_tank_box(p, 7.6, 6.5)
		else:
			whole.append(p)
	_tanks(whole)
	_props("Separator", [c + Vector2(30.0, 24.0), c + Vector2(30.0, 31.0), c + Vector2(30.0, 38.0), c + Vector2(30.0, 45.0)], Vector3(8.4, 3.6, 2.8))
	_props("Spheres", [c + Vector2(62.0, 40.0)], Vector3(17.0, 9.0, 8.0))
	for k in 4:
		var g := t.height(c.x + 10.0, c.y + 34.0)
		b.box(Vector3(c.x + 7.0, g + 0.6, c.y + 32.0 + k * 0.9), Vector3(34.0, 0.45, 0.45), [Color(0.55, 0.5, 0.42), RUST][k % 2])
	s._solid(b, c.x - 52.0, c.y - 30.0, Vector3(18, 4, 10), CONCRETE, true)


## The export tank farm on the rise behind Al Ahmadi: rows of tanks, each inside an earth bund.
func _tank_farm() -> void:
	var b := MeshBatch.new()
	var at := []
	for k in 8:
		var p := GulfLayout.TANK_FARM + Vector2((k % 4) * 40.0 - 60.0, (k / 4) * 40.0 - 20.0)
		at.append(p)
		for q in 4:
			var out := Vector2.from_angle(q * PI * 0.5) * 17.0
			var size := Vector3(35.0, 1.3, 1.6) if q % 2 else Vector3(1.6, 1.3, 35.0)
			b.box(Vector3(p.x + out.x, t.height(p.x, p.y) - 0.3, p.y + out.y), size, SAND)
	_far_mesh(b, "TankBunds")
	_tanks(at)


## Whole storage tanks (tools/oilfield/build_oilfield.py) at `at`, drawn together.
func _tanks(at: Array) -> void:
	_props("BigTank", at, Vector3.ZERO, 3500.0)
	for p: Vector2 in at:
		_tank_box(p, 7.6, 12.6)


func _tank_box(p: Vector2, r: float, h: float) -> void:
	var box := AABB(Vector3(p.x - r * 0.88, t.height(p.x, p.y) - 0.3, p.y - r * 0.88), Vector3(r * 1.76, h, r * 1.76))
	s.obstacles.append(box)
	s._add_roof(box)


## Copies of one storage_tanks.glb model as a MultiMesh; `solid` is what an aircraft or a round hits.
func _props(model: String, at: Array, solid: Vector3, range_end := 1500.0) -> void:
	if at.is_empty():
		return
	var set_scene: Node = (load("res://models/oilfield/storage_tanks.glb") as PackedScene).instantiate()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = (set_scene.get_node(model) as MeshInstance3D).mesh
	set_scene.free()
	mm.instance_count = at.size()
	var mid := Vector2.ZERO
	for p: Vector2 in at:
		mid += p / at.size()
	var origin := Vector3(mid.x, t.height(mid.x, mid.y), mid.y)
	for k in at.size():
		var p: Vector2 = at[k]
		var g := t.height(p.x, p.y)
		var turn := Basis(Vector3.UP, k * 2.1) if solid == Vector3.ZERO else Basis.IDENTITY      # the round ones
		mm.set_instance_transform(k, Transform3D(turn, Vector3(p.x, g - 0.05, p.y) - origin))
		if solid != Vector3.ZERO:
			s.obstacles.append(AABB(Vector3(p.x - solid.x * 0.5, g, p.y - solid.z * 0.5), solid))
	var mi := MultiMeshInstance3D.new()
	mi.name = "%s_%d" % [model, int(mid.x)]
	mi.multimesh = mm
	mi.position = origin
	mi.visibility_range_end = range_end
	mi.visibility_range_end_margin = 100.0
	s.add_child(mi)


## Oil pumps still nodding among the fires.
func _pump_jacks() -> void:
	for k in GulfLayout.PUMP_JACKS.size():
		var p: Vector2 = GulfLayout.PUMP_JACKS[k]
		var g := t.height(p.x, p.y)
		var j := PumpJack.new()
		j.name = "PumpJack_%d" % k
		j.phase = k * 2.4
		j.rate = 0.8 + 0.07 * (k % 4)
		j.running = k % 5 != 3               # some have been knocked out
		j.position = Vector3(p.x, g, p.y)
		j.rotation.y = (k % 4) * PI * 0.5 + 0.3 * (k % 3)
		s.add_child(j)
		s.obstacles.append(AABB(Vector3(p.x - 2.2, g, p.y - 2.2), Vector3(4.4, 7.0, 4.4)))


## The police post on the Mutla Ridge: a low white building with a mast, over trenches facing the
## road.
func _police_post(b: MeshBatch, c: Vector2) -> void:
	_block(b, c + Vector2(-34.0, -14.0), Vector2(22.0, 12.0), 2, Color(0.84, 0.82, 0.76), "bunker")
	_block(b, c + Vector2(-34.0, 8.0), Vector2(14.0, 9.0), 1, Color(0.80, 0.77, 0.70))
	var m := c + Vector2(-18.0, -24.0)
	var g := t.height(m.x, m.y)
	b.box(Vector3(m.x, g, m.y), Vector3(0.4, 32.0, 0.4), Color(0.7, 0.3, 0.25))
	s.obstacles.append(AABB(Vector3(m.x - 0.4, g, m.y - 0.4), Vector3(0.8, 32.0, 0.8)))
	_trench(b, c + Vector2(-70, 40), c + Vector2(-10, 46))
	_trench(b, c + Vector2(24, 40), c + Vector2(70, 22))
	for k in 3:
		var p := c + Vector2(-90.0 + k * 85.0, 62.0 - k * 6.0)
		if t.distance_to_road(p, 40.0) < 14.0:
			continue
		_revetment(b, p, 6.5, -PI * 0.5)
		wreck(b, p, PI, "tank")


# --- between the towns ----------------------------------------------------------------------------------
func countryside() -> void:
	_highway_of_death()
	_pylons(MapLayout.smooth_path(GulfLayout.ROADS[3], 10.0), 44.0)
	_pylons(MapLayout.smooth_path(GulfLayout.ROADS[6], 10.0), -44.0)
	_pipeline()
	_berm_defences()
	_oil()
	_pump_jacks()
	_tank_farm()
	for at in [Vector2(-2850, 350), Vector2(-4350, -1500), Vector2(-700, 2500)]:
		_bedouin_camp(at)


func _far_mesh(b: MeshBatch, node_name: String, mat: Material = null, range_end := DRAW_FAR) -> void:
	if b.is_empty():
		return
	var mi := MeshInstance3D.new()
	mi.name = node_name
	# its own origin in the middle of what it holds: the draw range is measured from there
	var box := AABB(b.verts[0], Vector3.ZERO)
	for v in b.verts:
		box = box.expand(v)
	var mid := box.get_center()
	for i in b.verts.size():
		b.verts[i] -= mid
	mi.mesh = b.commit(mat if mat else MeshBatch.vertex_color_material())
	mi.position = mid
	mi.visibility_range_end = range_end
	mi.visibility_range_end_margin = 100.0
	s.add_child(mi)


## The Iraqi column caught on Highway 80, from the edge of Al Jahra up over the ridge: cars, buses,
## army trucks and tanks, burnt and abandoned on both sides. A lane down the middle stays clear.
func _highway_of_death() -> void:
	var road := MapLayout.smooth_path(GulfLayout.ROADS[3], 8.0)
	var b := MeshBatch.new()
	var k := 0
	for j in range(1, road.size() - 1):
		var p := road[j]
		if p.y > -2330.0 or p.y < -4350.0:
			continue
		# thickest where it jammed at the foot of the ridge
		var jam := 1.0 - smoothstep(150.0, 1000.0, absf(p.y + 2950.0))
		if _rng.randf() > 0.16 + 0.5 * jam:
			continue
		var dir := (road[j + 1] - road[j - 1]).normalized()
		var side := Vector2(-dir.y, dir.x) * (1.0 if _rng.randf() < 0.5 else -1.0)
		var off := _rng.randf_range(4.8, 8.0) if _rng.randf() < 0.65 else _rng.randf_range(10.0, 26.0)
		var roll := _rng.randf()
		var kind := "car" if roll < 0.5 else ("truck" if roll < 0.8 else ("bus" if roll < 0.9 else "tank"))
		wreck(b, p + side * off, atan2(-dir.x, -dir.y) + _rng.randf_range(-0.35, 0.35) + (_rng.randf_range(0.5, 2.5) if off > 9.0 else 0.0), kind)
		k += 1
		if k % 25 == 0:
			_far_mesh(b, "Convoy")
			b = MeshBatch.new()
	_far_mesh(b, "Convoy")


## High-voltage pylons beside a highway, with their wires.
func _pylons(road: PackedVector2Array, offset: float) -> void:
	var b := MeshBatch.new()
	var last := Vector3.INF
	var last_side := Vector3.ZERO
	var n := 0
	for j in range(4, road.size() - 1, 15):
		var dir := (road[j + 1] - road[j - 1]).normalized()
		var sd := Vector2(-dir.y, dir.x)
		var p := road[j] + sd * offset
		if not _open_ground(p, 45.0) or t.distance_to_road(p, 40.0) < 14.0:
			last = Vector3.INF
			continue
		var g := t.height(p.x, p.y)
		var yaw := atan2(-dir.x, -dir.y)
		var side := Vector3(sd.x, 0, sd.y)
		var o := Vector3(p.x, g, p.y)
		for q in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			_strut(b, o + Basis(Vector3.UP, yaw) * Vector3(q.x * 2.4, -0.3, q.y * 2.4), o + Vector3(0, 21.0, 0), 0.22)
		b.box(o + Vector3(0, 20.0, 0), Vector3(0.4, 9.0, 0.4), STEEL)
		for h in [19.0, 24.0]:
			b.box_rotated(o + Vector3(0, h, 0), Vector3(11.0, 0.3, 0.3), yaw, STEEL)
		s.obstacles.append(AABB(o - Vector3(1.2, 0.3, 1.2), Vector3(2.4, 29.0, 2.4)))
		if last != Vector3.INF:
			for h in [18.6, 23.6]:
				for q in [-5.2, 5.2]:
					_wire(b, last + last_side * q + Vector3(0, h, 0), o + side * q + Vector3(0, h, 0))
		last = o
		last_side = side
		n += 1
		if n % 8 == 0:
			_far_mesh(b, "Pylons", MeshBatch.vertex_color_material(0.7, true), 2200.0)
			b = MeshBatch.new()
	_far_mesh(b, "Pylons", MeshBatch.vertex_color_material(0.7, true), 2200.0)


## Nothing built within `r` metres and well above the water.
func _open_ground(p: Vector2, r: float) -> bool:
	if absf(p.x) > 6000.0 or absf(p.y) > 6000.0 or t.height(p.x, p.y) < Terrain.WATER_LEVEL + 2.0:
		return false
	for v in GulfLayout.VILLAGES:
		if p.distance_to(v["center"]) < float(v["radius"]) + r:
			return false
	for e in GulfLayout.SITES:
		if p.distance_to(e["center"]) < 90.0 + r:
			return false
	for e in GulfLayout.LANDING_ZONES:
		if p.distance_to(e["center"]) < 60.0 + r:
			return false
	for e in GulfLayout.CAPITALS:
		if p.distance_to(e["heliport"]) < 100.0 + r:
			return false
	return p.length() > 260.0 and p.distance_to(MapLayout.OBJECTIVE) > 150.0


func _strut(b: MeshBatch, a: Vector3, c: Vector3, w: float) -> void:
	var u := (c - a).normalized().cross(Vector3(0.3, 0, 1)).normalized() * w * 0.5
	var v := (c - a).normalized().cross(u).normalized() * w * 0.5
	b.quad(a - u, a + u, c + u, c - u, STEEL)
	b.quad(a - v, a + v, c + v, c - v, STEEL.darkened(0.1))


## A sagging wire, as three flat ribbons end to end.
func _wire(b: MeshBatch, a: Vector3, c: Vector3) -> void:
	var last := a
	for k in range(1, 5):
		var f := k / 4.0
		var p := a.lerp(c, f) - Vector3(0, 3.6 * 4.0 * f * (1.0 - f), 0)
		var up := Vector3(0, 0.05, 0)
		b.quad(last - up, p - up, p + up, last + up, DARK)
		last = p


## The crude line from the oil field to the terminal at Al Ahmadi, on low supports.
func _pipeline() -> void:
	var road := MapLayout.smooth_path(GulfLayout.ROADS[7].slice(0, 5), 16.0)
	var b := MeshBatch.new()
	var last := Vector3.INF
	for j in range(1, road.size() - 1):
		var dir := (road[j + 1] - road[j - 1]).normalized()
		var p := road[j] + Vector2(-dir.y, dir.x) * 24.0
		if not _open_ground(p, 5.0) or t.distance_to_road(p, 40.0) < 12.0:
			last = Vector3.INF
			continue
		var o := Vector3(p.x, t.height(p.x, p.y) + 1.0, p.y)
		b.box(o - Vector3(0, 1.3, 0), Vector3(1.6, 1.2, 0.5), CONCRETE)
		if last != Vector3.INF:
			for q in [-0.45, 0.45]:
				var sd: Vector3 = Vector3(-dir.y, 0, dir.x) * float(q)
				var up := Vector3(0, 0.36, 0)
				var w := Vector3(-dir.y, 0, dir.x) * 0.36
				b.quad(last + sd - w, o + sd - w, o + sd + up, last + sd + up, Color(0.62, 0.58, 0.50))
				b.quad(o + sd + w, last + sd + w, last + sd + up, o + sd + up, Color(0.52, 0.48, 0.42))
		last = o
	_far_mesh(b, "Pipeline", MeshBatch.vertex_color_material(0.8, true))


## Along the defence line: tanks dug in behind the berm, wire posts in front, and the fire trench
## (crude in the ditch).
func _berm_defences() -> void:
	var line := MapLayout.smooth_path(GulfLayout.BERM_LINE, 24.0)
	var oil := MeshBatch.new()
	var b := MeshBatch.new()
	var n := 0
	for j in range(1, line.size() - 1):
		var p := line[j]
		if t.distance_to_road(p, 60.0) > 45.0:
			var a := line[j - 1] + Vector2(-8, 42)
			var c := p + Vector2(-8, 42)
			var w := Vector2(-(c - a).normalized().y, (c - a).normalized().x) * 2.6
			var q := [a - w, a + w, c + w, c - w]
			var v := []
			for m: Vector2 in q:
				v.append(Vector3(m.x, t.height(m.x, m.y) + 0.25, m.y))
			if (j / 9) % 3 != 2:          # only stretches of the ditch were filled
				oil.quad(v[0], v[3], v[2], v[1], Color(0.03, 0.028, 0.025))
			b.box(Vector3(p.x, t.height(p.x, p.y + 75.0), p.y + 75.0), Vector3(0.12, 1.4, 0.12), RUST)
			if j % 11 == 5:
				_revetment(b, p + Vector2(4, -34), 6.5, -PI * 0.5)
				wreck(b, p + Vector2(4, -34), PI, "tank")
		n += 1
		if n % 50 == 0:
			_far_mesh(b, "Line")
			_far_mesh(oil, "FireTrench", _oil_material())
			b = MeshBatch.new()
			oil = MeshBatch.new()
	_far_mesh(b, "Line")
	_far_mesh(oil, "FireTrench", _oil_material())


static func _oil_material() -> StandardMaterial3D:
	var m := MeshBatch.vertex_color_material(0.5, true)
	m.metallic_specular = 0.25
	return m


## The lakes of crude round the blown wells, and the wellheads themselves.
func _oil() -> void:
	var b := MeshBatch.new()
	for l in GulfLayout.OIL_LAKES:
		var c: Vector2 = l[0]
		var g := t.height(c.x, c.y) + 0.15
		var n := 28
		var phase := _rng.randf() * TAU
		var rim := []
		for k in n:
			var a := TAU * k / n
			var r: float = float(l[1]) * (0.78 + 0.14 * sin(a * 3.0 + phase) + 0.08 * sin(a * 7.0 - phase))
			rim.append(Vector3(c.x + cos(a) * r, g, c.y + sin(a) * r))
		for k in n:
			b.tri(Vector3(c.x, g, c.y), rim[(k + 1) % n], rim[k], Color(0.03, 0.028, 0.025))
	_far_mesh(b, "OilLakes", _oil_material(), 4000.0)
	b = MeshBatch.new()
	for w: Vector2 in GulfLayout.WELLS:
		var g := t.height(w.x, w.y)
		b.cone(Vector3(w.x, g - 0.3, w.y), 7.0, 0.8, 9, Color(0.10, 0.09, 0.08), 4.0)
		b.box(Vector3(w.x, g, w.y), Vector3(0.9, 2.6, 0.9), BURNT)
		b.box(Vector3(w.x, g + 1.2, w.y), Vector3(2.6, 0.5, 0.5), RUST)
		b.box(Vector3(w.x + 6.0, g, w.y + 2.0), Vector3(5.0, 0.8, 0.5), RUST)
		s.obstacles.append(AABB(Vector3(w.x - 0.8, g, w.y - 0.8), Vector3(1.6, 2.6, 1.6)))
	_far_mesh(b, "Wellheads", null, 3500.0)


## Black goat-hair tents, a water tanker and a pen.
func _bedouin_camp(at: Vector2) -> void:
	var b := MeshBatch.new()
	for k in 4:
		var p := at + Vector2(k * 19.0 - 28.0, (k % 2) * 13.0)
		if t.distance_to_road(p, 30.0) < 15.0:
			continue
		var g := t.height(p.x, p.y)
		var cloth := Color(0.17, 0.14, 0.12).lightened(0.05 * k)
		b.box(Vector3(p.x, g - 0.2, p.y - 2.6), Vector3(12.0, 1.7, 0.2), cloth.lightened(0.08))
		b.prism(Vector3(p.x, g + 1.4, p.y), Vector3(12.6, 1.1, 5.6), cloth, cloth.lightened(0.1))
		for q in 4:
			b.box(Vector3(p.x - 5.6 + q * 3.7, g, p.y + 2.6), Vector3(0.12, 1.5, 0.12), Settlements.WOOD)
		s.obstacles.append(AABB(Vector3(p.x - 6.0, g - 0.2, p.y - 2.8), Vector3(12.0, 2.4, 0.5)))
	wreck(b, at + Vector2(6.0, 28.0), 1.2, "truck")
	_far_mesh(b, "Camp")
