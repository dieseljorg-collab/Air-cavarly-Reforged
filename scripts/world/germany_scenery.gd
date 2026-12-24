class_name GermanyScenery
extends RefCounted
## What the Germany map has besides its towns and roads: Sickels Army Airfield (the base), the
## highway strip on the A7, Observation Post Alpha, the border's watchtowers and the radar domes on
## the Wasserkuppe. Built by Settlements with its helpers, like GulfScenery.
##
## Known and used: the airfield's place, its 600 m runway and where the tower stands (it is still
## there), the strip's layout (West German rules for one: concreted median, aircraft parking at both
## ends), the outpost's place. The rest of the airfield's buildings are placed by reasoning.

const CONCRETE := Color(0.37, 0.365, 0.345)
const ASPHALT := Color(0.21, 0.21, 0.215)
const WHITE := Color(0.72, 0.72, 0.70)
const PLASTER := Color(0.62, 0.59, 0.50)
const ROOF := Color(0.40, 0.23, 0.18)
const STEEL := Color(0.45, 0.48, 0.46)
const OLIVE := Color(0.27, 0.30, 0.20)
const GLASS := Color(0.10, 0.15, 0.17)
const DARK := Color(0.10, 0.10, 0.10)
const TOWER_RANGE := 5000.0

var st: Settlements
var terrain: Terrain


func _init(settlements: Settlements) -> void:
	st = settlements
	terrain = settlements.terrain


func build() -> void:
	_airfield()
	_strip()
	_outpost_alpha()
	_watchtowers()
	_radomes()


# --- helpers ---------------------------------------------------------------------------------
## A flat rectangle at height y, `size` (across x, along z), turned by yaw about its middle.
static func _slab(b: MeshBatch, at: Vector2, y: float, size: Vector2, yaw: float, col: Color) -> void:
	var u := Vector2(cos(yaw), -sin(yaw)) * size.x * 0.5
	var v := Vector2(sin(yaw), cos(yaw)) * size.y * 0.5
	var p := [at - u + v, at + u + v, at + u - v, at - u - v].map(func(q: Vector2) -> Vector3: return Vector3(q.x, y, q.y))
	b.quad(p[0], p[1], p[2], p[3], col)


## A house with a pitched roof, its ridge along x (or z with `turned`).
func _gabled(b: MeshBatch, at: Vector2, size: Vector3, rise: float, wall: Color, roof: Color, turned := false) -> void:
	var s := Vector3(size.z, size.y, size.x) if turned else size
	var box := st._solid(b, at.x, at.y, s, wall)
	var v0 := b.verts.size()
	b.prism(Vector3.ZERO, Vector3(size.x + 0.8, rise, size.z + 0.9), roof, wall.darkened(0.05))
	var t := Basis(Vector3.UP, PI * 0.5 if turned else 0.0)
	for i in range(v0, b.verts.size()):
		b.verts[i] = t * b.verts[i] + Vector3(at.x, box.end.y, at.y)
		b.norms[i] = t * b.norms[i]
	# rows of windows down the long sides
	var y0 := box.end.y - size.y
	for f in int(size.y / 2.9):
		for k in int(size.x / 3.2):
			var a := (k + 0.5) * 3.2 - int(size.x / 3.2) * 1.6
			for sgn: float in [-1.0, 1.0]:
				var o := t * Vector3(a, 0, sgn * (size.z * 0.5 + 0.03))
				b.box_rotated(Vector3(at.x, y0 + 1.0 + f * 2.9, at.y) + o, Vector3(1.2, 1.25, 0.06), PI * 0.5 if turned else 0.0, GLASS)


func _mesh(b: MeshBatch, node_name: String, reach := 6000.0) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = b.commit(MeshBatch.vertex_color_material(0.95, true))
	mi.visibility_range_end = reach
	st.add_child(mi)
	return mi


## Runway numbers from seven bars each, 9 m tall, read when flying along `yaw`'s -z.
static func _number(b: MeshBatch, at: Vector2, y: float, yaw: float, text: String) -> void:
	var bars := {"0": "abcdef", "2": "abged", "6": "afgedc", "8": "abcdefg"}
	var place := {"a": [0.0, -4.5, 3.0, 0.8], "g": [0.0, 0.0, 3.0, 0.8], "d": [0.0, 4.5, 3.0, 0.8],
		"f": [-1.5, -2.25, 0.8, 4.5], "b": [1.5, -2.25, 0.8, 4.5], "e": [-1.5, 2.25, 0.8, 4.5], "c": [1.5, 2.25, 0.8, 4.5]}
	for i in text.length():
		for ch in String(bars[text[i]]):
			var q: Array = place[ch]
			var o := Vector2(float(q[0]) + (i - (text.length() - 1) * 0.5) * 5.0, q[1])
			_slab(b, at + o.rotated(-yaw), y, Vector2(q[2], q[3]), yaw, WHITE)


# --- Sickels Army Airfield ---------------------------------------------------------------------
func _airfield() -> void:
	var b := MeshBatch.new()
	# the ramp in 20 m concrete plates, a little uneven in colour
	for i in 21:
		for j in 7:
			var shade := 0.94 + 0.10 * float(hash(Vector2i(i, j)) % 100) / 100.0
			_slab(b, Vector2(-210.0 + i * 20.0, -58.0 + j * 20.0), 0.03, Vector2(19.7, 19.7), 0.0, CONCRETE * shade)
	b.box(Vector3(-10, -0.1, 2), Vector3(420.5, 0.115, 140.5), CONCRETE.darkened(0.35))
	# the runway and the two taxiways to it
	var yaw := GermanyLayout.RUNWAY_YAW
	var c := GermanyLayout.RUNWAY_CENTRE
	var along := Vector2(cos(yaw), -sin(yaw))
	var len := GermanyLayout.RUNWAY_LENGTH
	var wide := GermanyLayout.RUNWAY_WIDTH
	for k in 12:
		_slab(b, c + along * (k - 5.5) * len / 12.0, 0.05, Vector2(len / 12.0, wide), yaw, ASPHALT * (0.95 + 0.1 * float(hash(k) % 10) / 10.0))
	for k in 15:
		_slab(b, c + along * (k - 7) * 32.0, 0.075, Vector2(16.0, 0.5), yaw, WHITE)
	for sgn: float in [-1.0, 1.0]:
		var side := Vector2(along.y, -along.x)
		_slab(b, c + side * sgn * (wide * 0.5 - 0.8), 0.075, Vector2(len - 4.0, 0.4), yaw, WHITE)
		for k in 8:
			_slab(b, c + along * sgn * (len * 0.5 - 14.0) + side * (k - 3.5) * 2.6, 0.075, Vector2(18.0, 1.3), yaw, WHITE)
		# "08" is read flying east, from the west end
		_number(b, c + along * sgn * (len * 0.5 - 34.0), 0.075, yaw + (PI * 0.5 if sgn > 0.0 else -PI * 0.5), "26" if sgn > 0.0 else "08")
	for x: float in [-190.0, 180.0]:
		var rz := c.y - (x - c.x) * tan(yaw) - wide * 0.5 + 0.3
		_slab(b, Vector2(x, (72.0 + rz) * 0.5), 0.04, Vector2(16.0, rz - 72.0), 0.0, ASPHALT)
		_slab(b, Vector2(x, (72.0 + rz) * 0.5), 0.07, Vector2(0.25, rz - 72.0), 0.0, Color(0.75, 0.62, 0.15))
	# helicopter parking: two rows of circles with a T, and the two pads beside the main one
	for px: float in [-62.0, 62.0]:
		_pad(b, Vector2(px, 30.0), 11.0)
	for k in 5:
		_pad(b, Vector2(-190.0 + k * 24.0, -44.0), 8.0)
		_pad(b, Vector2(94.0 + k * 24.0, -44.0), 8.0)
	# hangars along the north side of the ramp
	for x: float in [-80.0, -28.0, 24.0]:
		var at := Vector2(x, -92.0)
		var box := st._solid(b, at.x, at.y, Vector3(42, 8.5, 32), STEEL.lightened(0.12))
		b.prism(Vector3(at.x, box.end.y, at.y), Vector3(43, 3.4, 33), STEEL, STEEL.lightened(0.08))
		b.box(Vector3(at.x, 0.0, at.y + 16.05), Vector3(30, 7.2, 0.25), DARK)
		for d: float in [-17.6, 17.6]:
			b.box(Vector3(at.x + d, 0.0, at.y + 16.3), Vector3(5.4, 7.4, 0.3), OLIVE.lightened(0.15))
	# the control tower where the real one still stands, and the fire station beside it
	var tw := GermanyLayout.TOWER
	_gabled(b, tw + Vector2(12, 2), Vector3(20, 6.0, 11), 2.4, PLASTER, ROOF)
	st._solid(b, tw.x, tw.y, Vector3(6.4, 13.0, 6.4), PLASTER.darkened(0.04))
	b.box(Vector3(tw.x, 13.0, tw.y), Vector3(9.0, 0.35, 9.0), CONCRETE)
	b.box(Vector3(tw.x, 13.35, tw.y), Vector3(7.2, 1.0, 7.2), PLASTER)
	b.box(Vector3(tw.x, 14.35, tw.y), Vector3(7.5, 1.9, 7.5), GLASS)
	b.box(Vector3(tw.x, 16.25, tw.y), Vector3(8.8, 0.4, 8.8), Color(0.35, 0.36, 0.36))
	b.cylinder(Vector3(tw.x + 2, 16.6, tw.y), 0.06, 6.0, 4, Color(0.7, 0.2, 0.15))
	st._solid(b, tw.x - 26.0, tw.y - 2.0, Vector3(18, 5.0, 14), PLASTER, true, Color(0.40, 0.40, 0.39))
	for k in 3:
		b.box(Vector3(tw.x - 31.6 + k * 5.6, 0.0, tw.y + 5.05), Vector3(4.2, 4.0, 0.2), Color(0.62, 0.13, 0.10))
	# barracks, the mess and offices east of the hangars
	for k in 3:
		_gabled(b, Vector2(86.0 + k * 42.0, -128.0), Vector3(50, 9.0, 13), 4.6, PLASTER.darkened(0.03 * k), ROOF, true)
	_gabled(b, Vector2(86, -84), Vector3(30, 4.0, 12), 2.8, PLASTER, ROOF)
	# fuel: two tanks behind a wall, and a pump house
	for k in 2:
		var ft := Vector2(226.0, -86.0 - k * 15.0)
		b.cylinder(Vector3(ft.x, 0, ft.y), 5.5, 6.0, 14, Color(0.72, 0.73, 0.70))
		st.obstacles.append(AABB(Vector3(ft.x - 5, 0, ft.y - 5), Vector3(10, 6, 10)))
	st._solid(b, 212.0, -74.0, Vector3(5, 3, 4), PLASTER)
	# ground controlled approach: the radar's red and white hut south of the runway
	for k in 4:
		b.box(Vector3(18.0 + (k % 2) * 2.0, 0.6 + (k / 2) * 1.3, 152.0), Vector3(2.0, 1.3, 2.6), Color(0.78, 0.16, 0.10) if (k + k / 2) % 2 == 0 else WHITE)
	st.obstacles.append(AABB(Vector3(16, 0, 150.7), Vector3(4, 3.3, 2.6)))
	b.box(Vector3(19, 3.2, 152), Vector3(3.6, 1.3, 0.25), STEEL)
	# maintenance tents and containers (the regiment's workshops)
	for k in 3:
		st._tent(b, Vector2(-128.0, -88.0 - k * 14.0))
	for k in 5:
		st._solid(b, -112.0 + k * 3.0, -132.0, Vector3(2.5, 2.6, 6.1), [OLIVE, Color(0.45, 0.33, 0.24), Color(0.38, 0.42, 0.44)][k % 3])
	st._finish(b, "Airfield")


func _pad(b: MeshBatch, at: Vector2, r: float) -> void:
	b.cylinder(Vector3(at.x, 0.0, at.y), r, 0.06, 14, Color(0.26, 0.26, 0.27))
	var k := r / 11.0
	for x: float in [-2.5, 2.5]:
		b.box(Vector3(at.x + x * k, 0.06, at.y), Vector3(1.0 * k, 0.02, 8.0 * k), WHITE)
	b.box(Vector3(at.x, 0.06, at.y), Vector3(4.0 * k, 0.02, 1.0 * k), WHITE)


# --- the highway strip -----------------------------------------------------------------------
func _strip() -> void:
	var s := GermanyLayout.strip
	var a: Vector2 = s["a"]
	var e: Vector2 = s["b"]
	var len := a.distance_to(e)
	var d := (e - a) / len
	var side := Vector2(-d.y, d.x)
	var b := MeshBatch.new()
	var at := func(t: float, x: float, up: float) -> Vector3:
		var p := a + d * t + side * x
		return Vector3(p.x, GermanyLayout.strip_height(t) + up, p.y)
	var sheet := func(t0: float, t1: float, x0: float, x1: float, up: float, col: Color) -> void:
		b.quad(at.call(t0, x1, up), at.call(t1, x1, up), at.call(t1, x0, up), at.call(t0, x0, up), col)
	# the median, concreted over
	var t := 0.0
	while t < len:
		var t1 := minf(t + 25.0, len)
		sheet.call(t, t1, -8.6, 8.6, 0.20, CONCRETE * (0.96 + 0.08 * float(hash(int(t)) % 10) / 10.0))
		t = t1
	# aircraft parking at both ends, both sides, with two taxiways each
	for end: float in [0.0, 1.0]:
		var m := lerpf(110.0, len - 110.0, end)
		for x: float in [-1.0, 1.0]:
			for i in 6:
				for j in 2:
					var t0 := m - 90.0 + i * 30.0
					var x0 := 34.0 + j * 22.0
					sheet.call(t0 + 0.2, t0 + 29.8, x * x0 if x > 0.0 else x * (x0 + 21.8), x * (x0 + 21.8) if x > 0.0 else x * x0, 0.02,
						CONCRETE * (0.92 + 0.12 * float(hash(Vector3i(i, j, int(x))) % 10) / 10.0))
			for k: float in [-75.0, 75.0]:
				sheet.call(m + k - 9.0, m + k + 9.0, 19.0 if x > 0.0 else -34.2, 34.2 if x > 0.0 else -19.0, 0.02, CONCRETE)
	# edge lights and threshold bars put out when the strip is made ready
	for k in int(len / 50.0) + 1:
		for x: float in [-21.5, 21.5]:
			b.box(at.call(k * 50.0, x, 0.0), Vector3(0.35, 0.45, 0.35), Color(0.95, 0.80, 0.30))
	for end: float in [0.0, 1.0]:
		for k in 10:
			var x := -13.5 + k * 3.0
			var t0 := lerpf(6.0, len - 24.0, end)
			sheet.call(t0, t0 + 18.0, x, x + 1.4, 0.42, WHITE)
	# the mobile gear: tents, containers, fuel bladders and a tower on a lorry's bed, at the south end
	var m2 := len - 110.0
	for k in 3:
		_box_at(b, at.call(m2 - 60.0 + k * 20.0, 88.0, 0.0), Vector3(6.0, 2.6, 2.5), OLIVE.lightened(0.04 * k))
	_box_at(b, at.call(m2 + 30.0, 86.0, 0.0), Vector3(5.0, 3.4, 5.0), OLIVE)
	_box_at(b, at.call(m2 + 30.0, 86.0, 3.4), Vector3(4.2, 1.7, 4.2), GLASS)
	_box_at(b, at.call(m2 + 30.0, 86.0, 5.1), Vector3(4.8, 0.25, 4.8), OLIVE)
	for k in 3:
		_box_at(b, at.call(m2 - 55.0 + k * 12.0, -90.0, 0.0), Vector3(8.0, 1.3, 5.0), Color(0.16, 0.17, 0.15))
	_mesh(b, "HighwayStrip", 7000.0)


func _box_at(b: MeshBatch, foot: Vector3, size: Vector3, col: Color) -> void:
	b.box(foot - Vector3(0, 0.4, 0), size + Vector3(0, 0.4, 0), col)
	st.obstacles.append(AABB(foot - Vector3(size.x * 0.5, 0.4, size.z * 0.5), size + Vector3(0, 0.4, 0)))


# --- the border --------------------------------------------------------------------------------
## The American outpost facing the East: a tower, huts, a flag and a sandbag wall.
func _outpost_alpha() -> void:
	var p := GermanyLayout.alpha
	var b := MeshBatch.new()
	var g := terrain.height(p.x, p.y)
	st._solid(b, p.x, p.y, Vector3(4.0, 9.5, 4.0), Color(0.62, 0.62, 0.58))
	b.box(Vector3(p.x, g + 9.5, p.y), Vector3(6.0, 0.3, 6.0), CONCRETE)
	b.box(Vector3(p.x, g + 9.8, p.y), Vector3(5.0, 0.9, 5.0), Color(0.55, 0.56, 0.50))
	b.box(Vector3(p.x, g + 10.7, p.y), Vector3(4.8, 1.4, 4.8), GLASS)
	b.box(Vector3(p.x, g + 12.1, p.y), Vector3(6.0, 0.3, 6.0), Color(0.33, 0.35, 0.32))
	var home := (Vector2(-0.9, 0.44)).normalized()       # away from the border
	for k in 3:
		var q := p + home * (34.0 + k * 17.0) + Vector2(-home.y, home.x) * 12.0
		_gabled(b, q, Vector3(22, 2.9, 8), 1.8, Color(0.52, 0.55, 0.45), Color(0.30, 0.32, 0.29), true)
	var f := p + home * 18.0
	b.cylinder(Vector3(f.x, terrain.height(f.x, f.y), f.y), 0.08, 11.0, 5, WHITE)
	b.box(Vector3(f.x - 1.3, terrain.height(f.x, f.y) + 9.2, f.y), Vector3(2.5, 1.5, 0.05), Color(0.62, 0.15, 0.17))
	b.box(Vector3(f.x - 0.55, terrain.height(f.x, f.y) + 9.95, f.y), Vector3(1.0, 0.75, 0.08), Color(0.13, 0.17, 0.38))
	for k in 6:
		var q := p - home * 14.0 + Vector2(-home.y, home.x) * (k - 2.5) * 7.0
		st._solid(b, q.x, q.y, Vector3(3.2, 1.2, 6.4), Color(0.50, 0.46, 0.34))
	st._finish(b, "PointAlpha")


## East German watchtowers along the patrol road: the square BT-9, the thin round BT-11 and the
## big command tower, one multimesh each.
func _watchtowers() -> void:
	var white := Color(0.72, 0.72, 0.68)
	var kinds: Array[MeshBatch] = [MeshBatch.new(), MeshBatch.new(), MeshBatch.new()]
	kinds[0].box(Vector3(0, -2, 0), Vector3(2.0, 10.0, 2.0), white)
	kinds[0].box(Vector3(0, 8.0, 0), Vector3(2.6, 0.9, 2.6), white)
	kinds[0].box(Vector3(0, 8.9, 0), Vector3(2.5, 1.0, 2.5), GLASS)
	kinds[0].box(Vector3(0, 9.9, 0), Vector3(2.8, 0.25, 2.8), Color(0.40, 0.41, 0.40))
	kinds[1].cylinder(Vector3(0, -2, 0), 0.55, 12.2, 8, white)
	kinds[1].cylinder(Vector3(0, 10.2, 0), 1.35, 0.9, 8, white)
	kinds[1].cylinder(Vector3(0, 11.1, 0), 1.30, 0.9, 8, GLASS)
	kinds[1].cylinder(Vector3(0, 12.0, 0), 1.5, 0.25, 8, Color(0.40, 0.41, 0.40))
	kinds[2].box(Vector3(0, -2, 0), Vector3(4.2, 8.6, 4.2), white)
	kinds[2].box(Vector3(0, 6.6, 0), Vector3(4.3, 1.0, 4.3), GLASS)
	kinds[2].box(Vector3(0, 7.6, 0), Vector3(4.6, 0.3, 4.6), Color(0.40, 0.41, 0.40))
	kinds[2].cylinder(Vector3(1, 7.9, 1), 0.15, 1.6, 5, STEEL)
	for kind in 3:
		var spots := GermanyLayout.watchtowers.filter(func(w: Array) -> bool: return int(w[2]) == kind)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = kinds[kind].commit(MeshBatch.vertex_color_material())
		mm.instance_count = spots.size()
		for i in spots.size():
			var at := Vector3(spots[i][0], spots[i][3], spots[i][1])
			mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, at))
			st.obstacles.append(AABB(at - Vector3(1.0, 2, 1.0), Vector3(2.0, 12.5, 2.0)))
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Watchtowers%d" % kind
		mmi.multimesh = mm
		st.add_child(mmi)


## The Allied radar station on the Wasserkuppe.
func _radomes() -> void:
	var b := MeshBatch.new()
	for i in GermanyLayout.RADOMES.size():
		var p: Vector2 = GermanyLayout.RADOMES[i]
		var g := terrain.height(p.x, p.y)
		var r := 11.0 - i * 1.2
		st._solid(b, p.x, p.y, Vector3(r * 1.7, 9.0, r * 1.7), Color(0.66, 0.65, 0.60))
		var c := Vector3(p.x, g + 9.0 + r * 0.72, p.y)
		for j in 8:
			var a0 := -0.8 + j * (PI * 0.5 + 0.8) / 8.0
			var a1 := -0.8 + (j + 1) * (PI * 0.5 + 0.8) / 8.0
			for k in 14:
				var t0 := TAU * k / 14.0
				var t1 := TAU * (k + 1) / 14.0
				var q := func(a: float, t: float) -> Vector3: return c + Vector3(cos(a) * cos(t), sin(a), cos(a) * sin(t)) * r
				b.quad(q.call(a0, t1), q.call(a0, t0), q.call(a1, t0), q.call(a1, t1), Color(0.88, 0.89, 0.88) if (j + k) % 2 else Color(0.84, 0.85, 0.85))
		st.obstacles.append(AABB(c - Vector3(r, r, r) * 0.8, Vector3(r, r, r) * 1.6))
	_gabled(b, GermanyLayout.RADOMES[0] + Vector2(45, 40), Vector3(40, 6, 12), 3.0, PLASTER, ROOF)
	_mesh(b, "Radomes", 9000.0)
