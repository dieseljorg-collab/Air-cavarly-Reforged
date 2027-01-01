class_name GermanyAirfields
extends RefCounted
## Runways, taxiways, aircraft shelters and lights of the Germany map's two air bases
## (GermanyLayout.AIRFIELDS): Sickels for NATO, Oechsen for the Soviets. GermanyScenery puts the
## older buildings of Sickels beside them.
##
## Everything is laid out in the runway's own frame and turned into place at the end: x = u, metres
## along the runway from its middle; z = v, metres to the right of it; y = up from the level ground.
## Pavement is a few large quads whose shader draws the slabs, markings and tyre marks, so it stays
## sharp from the cockpit and costs next to nothing.

const CONCRETE := Color(0.53, 0.525, 0.50)
const SLABS := Color(0.55, 0.545, 0.51)
const ASPHALT := Color(0.30, 0.30, 0.305)
const OLD_ASPHALT := Color(0.36, 0.36, 0.355)
const STEEL := Color(0.45, 0.48, 0.46)
const OLIVE := Color(0.27, 0.30, 0.20)
const DARK := Color(0.06, 0.06, 0.06)
const TURF := Color(0.26, 0.31, 0.15)
const PLASTER := Color(0.62, 0.59, 0.50)
const PANEL := Color(0.55, 0.54, 0.50)
const WHITE := Color(0.72, 0.72, 0.70)
const RED := Color(0.62, 0.13, 0.10)
const GLASS := Color(0.10, 0.15, 0.17)
const BLACK := Color(0.03, 0.03, 0.03)

enum Kind { RUNWAY, TAXIWAY, APRON, OVERRUN, PAINT }
const FEET_1000 := 304.8

## Glide path lights: four lamps beside the runway, white seen from above their angle, red from below.
const PAPI := [3.5, 3.17, 2.83, 2.5]       # degrees, the lamp nearest the runway first
const PAPI_IN := 300.0                     # m past the threshold

static var _lamp_material: ShaderMaterial

var sc: GermanyScenery
var st: Settlements
var side := ""
var f := {}
var half := 0.0                             # half the runway's length
var wide := 0.0                             # half its width
var frame := Transform3D.IDENTITY
var b: MeshBatch
var _pave := {}                             # the pavement's arrays
var _lamps: Array = []                      # [place, colour, custom]


func _init(scenery: GermanyScenery) -> void:
	sc = scenery
	st = scenery.st


func build() -> void:
	_begin("nato")
	_sickels()
	_end("08", "26")
	_begin("soviet")
	_oechsen()
	_end("02", "20")
	_strip_lamps()


static func pavement_material() -> ShaderMaterial:
	var mat := GermanyGround._mat(PAVEMENT_SHADER)
	mat.set_shader_parameter("surface", load(GermanyGround.SURFACE))
	return mat


## How strongly the lamps burn: 0 by day (only the glide path lights show), 1 at night.
static func light_up(dark: float) -> void:
	_lamp_mat().set_shader_parameter("night", clampf(dark, 0.0, 1.0))


# --- frame -------------------------------------------------------------------------------------
func _begin(p_side: String) -> void:
	side = p_side
	f = GermanyLayout.AIRFIELDS[side]
	half = float(f["runway_length"]) * 0.5
	wide = float(f["runway_width"]) * 0.5
	var c: Vector2 = f["runway_centre"]
	frame = Transform3D(Basis(Vector3.UP, f["runway_yaw"]), Vector3(c.x, f["level"], c.y))
	b = MeshBatch.new()
	_pave = {"v": PackedVector3Array(), "n": PackedVector3Array(), "uv": PackedVector2Array(), "uv2": PackedVector2Array(), "c": PackedColorArray(), "i": PackedInt32Array()}
	_lamps.clear()


func _end(number: String, back: String) -> void:
	for i in b.verts.size():
		b.verts[i] = frame * b.verts[i]
		b.norms[i] = frame.basis * b.norms[i]
	sc._mesh(b, "AirBase_" + side, 6000.0)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = _pave["v"]
	arr[Mesh.ARRAY_NORMAL] = _pave["n"]
	arr[Mesh.ARRAY_TEX_UV] = _pave["uv"]
	arr[Mesh.ARRAY_TEX_UV2] = _pave["uv2"]
	arr[Mesh.ARRAY_COLOR] = _pave["c"]
	arr[Mesh.ARRAY_INDEX] = _pave["i"]
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	var mat := pavement_material()
	mat.set_shader_parameter("numbers", Vector4(int(number[0]), int(number[1]), int(back[0]), int(back[1])))
	m.surface_set_material(0, mat)
	var mi := MeshInstance3D.new()
	mi.name = "Pavement_" + side
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visibility_range_end = 9000.0
	st.add_child(mi)
	_put_lamps("Lamps_" + side)


## A paved rectangle, `size` along x and z in the runway's frame; markings follow its longer side.
func _paved(kind: Kind, u: float, v: float, size: Vector2, col: Color, turn := 0.0) -> void:
	var t := Transform2D(turn, Vector2(u, v))
	var base: int = _pave["v"].size()
	for q: Vector2 in [Vector2(-0.5, -0.5), Vector2(0.5, -0.5), Vector2(0.5, 0.5), Vector2(-0.5, 0.5)]:
		var l := q * size
		var p := t * l
		_pave["v"].append(frame * Vector3(p.x, 0.02 + 0.01 * (3 - kind), p.y))
		_pave["n"].append(Vector3.UP)
		_pave["uv"].append(l)
		_pave["uv2"].append(size * 0.5)
		_pave["c"].append(Color(col, kind * 0.1))
	_pave["i"].append_array([base, base + 1, base + 2, base, base + 2, base + 3])


## Something solid in the runway's frame: boxes along the map's axes, small enough to follow the turn.
func _obstacle(at: Vector3, size: Vector3) -> void:
	var cell := 5.0
	var nx := maxi(1, int(ceil(size.x / cell)))
	var nz := maxi(1, int(ceil(size.z / cell)))
	var c := Vector2(size.x / nx, size.z / nz)
	var a := absf(cos(float(f["runway_yaw"])))
	var s := absf(sin(float(f["runway_yaw"])))
	var w := Vector2(c.x * a + c.y * s, c.x * s + c.y * a) * 0.92
	for i in nx:
		for j in nz:
			if i > 0 and i < nx - 1 and j > 0 and j < nz - 1 and (i + j) % 2 == 1 and size.y > 4.0:
				continue                     # its neighbours close it off
			var p := frame * Vector3(at.x + (i + 0.5) * c.x - size.x * 0.5, at.y, at.z + (j + 0.5) * c.y - size.z * 0.5)
			st.obstacles.append(AABB(Vector3(p.x - w.x * 0.5, p.y - 0.4, p.z - w.y * 0.5), Vector3(w.x, size.y + 0.4, w.y)))


func _block(u: float, v: float, size: Vector3, col: Color, top := Color(0, 0, 0, 0)) -> void:
	b.box(Vector3(u, 0, v), size, col, top)
	_obstacle(Vector3(u, 0, v), size)


## A plain building with rows of windows on its long sides (along u) and a flat or pitched roof.
func _house(u: float, v: float, size: Vector3, wall: Color, roof: Color, rise := 0.0) -> void:
	_block(u, v, size, wall, roof)
	if rise > 0.0:
		b.prism(Vector3(u, size.y, v), Vector3(size.x + 0.8, rise, size.z + 0.9), roof, wall.darkened(0.05))
	else:
		b.box(Vector3(u, size.y, v), Vector3(size.x + 0.5, 0.35, size.z + 0.5), roof)
	var n := int(size.x / 3.4)
	for storey in int(size.y / 3.0):
		for k in n:
			for s: float in [-1.0, 1.0]:
				b.box(Vector3(u + (k + 0.5 - n * 0.5) * 3.4, 1.0 + storey * 3.0, v + s * (size.z * 0.5 + 0.02)), Vector3(1.5, 1.4, 0.06), GLASS)
	b.box(Vector3(u, 0, v + size.z * 0.5 + 0.05), Vector3(1.6, 2.2, 0.12), OLIVE.darkened(0.2))


## A hardened aircraft shelter, its doors towards the taxiway (+v). `cover` is what lies on the arch.
func _shelter(u: float, v: float, cover: Color, wall: Color, number: int, open := false) -> void:
	var w := 11.5
	var h := 8.4
	var deep := 34.0
	var n := 12
	var arch := func(i: int, grow: float) -> Vector2:
		var a := PI * i / n
		var c := cos(a)
		return Vector2(-signf(c) * pow(absf(c), 0.75) * (w + grow), pow(sin(a), 0.62) * (h + grow))
	var z0 := v - deep * 0.5
	var z1 := v + deep * 0.5
	for i in n:
		var p: Vector2 = arch.call(i, 1.1)
		var q: Vector2 = arch.call(i + 1, 1.1)
		var shade := cover.darkened(0.16 * absf(i + 0.5 - n * 0.5) / (n * 0.5))
		# the arch in three lengths of slightly different colour
		for k in 3:
			var a0 := lerpf(z0, z1, k / 3.0)
			var a1 := lerpf(z0, z1, (k + 1) / 3.0)
			b.quad(Vector3(u + q.x, q.y, a1), Vector3(u + q.x, q.y, a0), Vector3(u + p.x, p.y, a0), Vector3(u + p.x, p.y, a1), shade.lightened(0.03 * (k % 2)))
		# the thick front edge, the reveal behind it, the back wall
		var pi_: Vector2 = arch.call(i, 0.0)
		var qi: Vector2 = arch.call(i + 1, 0.0)
		b.quad(Vector3(u + p.x, p.y, z1), Vector3(u + pi_.x, pi_.y, z1), Vector3(u + qi.x, qi.y, z1), Vector3(u + q.x, q.y, z1), wall)
		b.quad(Vector3(u + pi_.x, pi_.y, z1), Vector3(u + pi_.x, pi_.y, z1 - 1.6), Vector3(u + qi.x, qi.y, z1 - 1.6), Vector3(u + qi.x, qi.y, z1), wall.darkened(0.45))
		b.tri(Vector3(u + q.x, q.y, z0), Vector3(u + p.x, p.y, z0), Vector3(u, 0, z0), wall.darkened(0.15))
		# the doors: two steel leaves in the arch, or the dark inside
		var leaf := DARK if open else STEEL.darkened(0.25 + 0.06 * (i % 2))
		b.tri(Vector3(u + pi_.x, pi_.y, z1 - 1.6), Vector3(u + qi.x, qi.y, z1 - 1.6), Vector3(u, 0, z1 - 1.6), leaf)
	if open:                                    # the leaves stand rolled aside
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(u + s * 15.6, 0, z1 + 0.6), Vector3(7.6, 6.8, 0.5), STEEL.darkened(0.25))
			_obstacle(Vector3(u + s * 15.6, 0, z1 + 0.6), Vector3(7.6, 6.8, 0.5))
	else:
		b.box(Vector3(u, 0, z1 - 1.55), Vector3(0.25, h - 0.3, 0.2), DARK)
		for y: float in [2.2, 4.6]:
			b.box(Vector3(u, y, z1 - 1.5), Vector3(w * (1.72 if y < 3.0 else 1.5), 0.22, 0.2), STEEL.darkened(0.4))
	# the exhaust opening's blast deflector behind, the shelter's number beside the door
	b.box(Vector3(u, 0, z0 - 2.2), Vector3(9.0, 4.2, 0.8), wall.darkened(0.1))
	_digits(Vector3(u - w - 0.2, 1.5, z1 + 0.06), Vector3.RIGHT, 1.3, str(number), BLACK, Vector3.BACK)
	_obstacle(Vector3(u, 0, v), Vector3(w * 1.86, h * 0.86, deep))
	_obstacle(Vector3(u, 0, z0 - 2.2), Vector3(9.0, 4.2, 0.8))


## Seven-bar numbers standing upright, their middle at `at`; `right` is the reader's right.
func _digits(at: Vector3, right: Vector3, h: float, text: String, col: Color, face: Vector3) -> void:
	for i in text.length():
		var mid := at + right * (i - (text.length() - 1) * 0.5) * h * 0.72 + Vector3(0, h * 0.5, 0)
		var bits: int = SEGMENTS[int(text[i])]
		for k in 7:
			if bits & (1 << k):
				var q: Array = BARS[k]
				var c := mid + right * float(q[0]) * h + Vector3(0, float(q[1]) * h, 0) + face * 0.02
				var r := right * float(q[2]) * h * 0.5
				var up := Vector3(0, float(q[3]) * h * 0.5, 0)
				b.quad(c - r - up, c + r - up, c + r + up, c - r + up, col)

## Bars a to g of a seven-bar digit one unit high: x, y (up), width, height. The shader has the same.
const BARS := [[0.0, 0.44, 0.5, 0.12], [0.2, 0.22, 0.12, 0.5], [0.2, -0.22, 0.12, 0.5], [0.0, -0.44, 0.5, 0.12], [-0.2, -0.22, 0.12, 0.5], [-0.2, 0.22, 0.12, 0.5], [0.0, 0.0, 0.5, 0.12]]
const SEGMENTS := [63, 6, 91, 79, 102, 109, 125, 7, 127, 111]


# --- what both have ----------------------------------------------------------------------------
func _runway(col: Color) -> void:
	_paved(Kind.RUNWAY, 0, 0, Vector2(half, wide) * 2.0, col)
	for s: float in [-1.0, 1.0]:
		_paved(Kind.OVERRUN, s * (half + 30.0), 0, Vector2(60.0, wide * 2.0), col.darkened(0.12), 0.0 if s > 0.0 else PI)
		# how much runway is left, in thousands of feet, on the right as you come
		for k in range(1, int(half * 2.0 / FEET_1000) + 1):
			var u := s * (half - k * FEET_1000)
			var v := s * (wide + 12.0)
			b.box(Vector3(u, 0.5, v), Vector3(0.2, 1.7, 1.7), BLACK)
			for x: float in [-0.6, 0.6]:
				b.box(Vector3(u, 0, v + x), Vector3(0.1, 0.5, 0.1), STEEL)
			_digits(Vector3(u - s * 0.11, 0.75, v), Vector3(0, 0, s), 1.2, str(k), WHITE, Vector3(-s, 0, 0))
		_papi(s)
	# edge lights: small posts by day, lamps at night (the last 600 m amber)
	var n := int(half * 2.0 / 60.0)
	for i in n + 1:
		var u := -half + i * 60.0
		for s: float in [-1.0, 1.0]:
			var v := s * (wide + 1.5)
			b.box(Vector3(u, 0, v), Vector3(0.25, 0.4, 0.25), Color(0.80, 0.68, 0.25))
			for way: float in [-1.0, 1.0]:                # seen by those coming from -way
				_lamp(Vector3(u, 0.5, v), Color(1.0, 0.72, 0.3) if way * u > half - 600.0 else Color(1.0, 0.95, 0.82), 1.0, way)
	for s: float in [-1.0, 1.0]:
		for i in 9:                                      # green to the lander, red to the one running out of runway
			var v := (i - 4) * wide * 0.25
			_lamp(Vector3(s * (half + 1.0), 0.25, v), Color(0.25, 1.0, 0.45), 1.0, -s)
			_lamp(Vector3(s * (half + 1.0), 0.25, v), Color(1.0, 0.12, 0.08), 1.0, s)
		for row in 2:
			for i in 5:
				_lamp(Vector3(s * (half + 30.0 + row * 28.0), 0.25, (i - 2) * 3.0), Color(1.0, 0.95, 0.85), 1.0, -s)


## The glide path lights left of the runway for those landing over the end at s * half.
func _papi(s: float) -> void:
	for i in 4:
		var at := Vector3(s * (half - PAPI_IN), 0, s * (wide + 9.0 + i * 5.0))
		b.box(at, Vector3(1.0, 0.8, 1.3), Color(0.75, 0.32, 0.08))
		_lamp(at + Vector3(s * 0.55, 0.55, 0), Color.WHITE, 0.0, -s, PAPI[i])


## Yellow-lined taxiway with blue lamps along both edges.
func _taxiway(u0: float, u1: float, v: float, w: float, col: Color) -> void:
	_paved(Kind.TAXIWAY, (u0 + u1) * 0.5, v, Vector2(absf(u1 - u0), w), col)
	for i in int(absf(u1 - u0) / 45.0) + 1:
		for s: float in [-1.0, 1.0]:
			_lamp(Vector3(minf(u0, u1) + i * 45.0, 0.35, v + s * (w * 0.5 + 1.0)), Color(0.25, 0.4, 1.0), 1.0)


## A taxiway across: from v0 to v1 at u.
func _link(u: float, v0: float, v1: float, w: float, col: Color) -> void:
	_paved(Kind.TAXIWAY, u, (v0 + v1) * 0.5, Vector2(absf(v1 - v0), w), col, PI * 0.5)


func _floodlights(u: float, v: float) -> void:
	b.cylinder(Vector3(u, 0, v), 0.22, 16.0, 6, STEEL)
	b.box(Vector3(u, 16.0, v), Vector3(3.4, 0.9, 0.5), STEEL.darkened(0.3))
	for k in 3:
		_lamp(Vector3(u - 1.1 + k * 1.1, 16.45, v), Color(1.0, 0.86, 0.62), 1.0)
	_obstacle(Vector3(u, 0, v), Vector3(0.6, 16.5, 0.6))


# --- Sickels -----------------------------------------------------------------------------------
func _sickels() -> void:
	_runway(ASPHALT)
	var v := -58.0
	_taxiway(-half - 8.0, 156.0, v, 15.0, OLD_ASPHALT)
	for u: float in [-half + 14.0, -430.0, 152.0]:
		_link(u, v + 7.5, -wide, 23.0, OLD_ASPHALT)
	_link(530.0, -36.0, -wide, 16.0, OLD_ASPHALT)
	# six shelters for the jets, each with its own stub to the taxiway
	for i in 6:
		var u := -830.0 + i * 72.0
		_shelter(u, -118.0, CONCRETE.darkened(0.2), CONCRETE.darkened(0.08), i + 1, i == 3)
		_paved(Kind.APRON, u, -83.2, Vector2(23.0, 35.4), CONCRETE)
	# the jets' open parking
	_paved(Kind.APRON, -255.0, -105.5, Vector2(210.0, 80.0), CONCRETE)
	for u: float in [-352.0, -158.0]:
		_floodlights(u, -148.0)
	# blast walls between the parking places, a workshop and a store for the crews behind them
	for u: float in [-310.0, -200.0]:
		_block(u, -126.0, Vector3(1.2, 3.4, 30.0), CONCRETE.lightened(0.05))
	_house(-285.0, -164.0, Vector3(38.0, 4.2, 12.0), PLASTER, Color(0.36, 0.22, 0.18), 2.6)
	_house(-225.0, -164.0, Vector3(30.0, 4.2, 12.0), PLASTER.darkened(0.05), Color(0.36, 0.22, 0.18), 2.6)
	# fuel for them: two tanks in an earth bank
	for k in 2:
		b.cylinder(Vector3(-400.0 - k * 15.0, 0, -160.0), 5.0, 5.0, 14, WHITE)
		_obstacle(Vector3(-400.0 - k * 15.0, 0, -160.0), Vector3(9.0, 5.0, 9.0))
	for q: Array in [[-407.5, -169.0, 36.0, 2.5], [-407.5, -151.0, 36.0, 2.5], [-425.0, -160.0, 2.5, 18.0], [-390.0, -160.0, 2.5, 18.0]]:
		b.box(Vector3(q[0], 0, q[1]), Vector3(q[2], 1.6, q[3]), TURF)


# --- Oechsen -----------------------------------------------------------------------------------
## Laid out like the Soviet Air Force's fields in East Germany: a slab runway, a taxiway with
## earth-covered shelters on one side only, the apron, tower and barracks behind it. The concrete
## round the pad (`base`) stays free: vehicles and loads are parked there.
func _oechsen() -> void:
	_runway(SLABS)
	var v := -70.0
	_taxiway(-half - 8.0, 40.0, v, 18.0, SLABS)
	for u: float in [-half + 14.0, -450.0, 31.0]:
		_link(u, v + 9.0, -wide, 24.0, SLABS)
	for i in 8:
		var u := -950.0 + i * 68.0 if i < 5 else -260.0 + (i - 5) * 72.0
		_shelter(u, -134.0, TURF, PANEL, i + 1, i == 2 or i == 6)
		_paved(Kind.APRON, u, -98.0, Vector2(23.0, 38.0), SLABS)
	# the apron round the pad, and the way to it
	var o := Vector2(-450.0, -290.0)
	_link(o.x, -220.0, v - 9.0, 18.0, SLABS)
	_paved(Kind.APRON, o.x, o.y, Vector2(260.0, 140.0), SLABS)
	b.snow = false                                # the pad is swept
	b.cylinder(Vector3(o.x, 0, o.y), 11.0, 0.07, 20, Color(0.30, 0.30, 0.30))
	for x: float in [-2.5, 2.5]:
		b.box(Vector3(o.x + x, 0.07, o.y), Vector3(1.0, 0.02, 8.0), WHITE)
	b.box(Vector3(o.x, 0.07, o.y), Vector3(4.0, 0.02, 1.0), WHITE)
	b.snow = Winter.on
	for x: float in [-122.0, 122.0]:
		_floodlights(o.x + x, -364.0)
	# two hangars with their doors to the apron
	for k in 2:
		var u := o.x - 62.0 + k * 54.0
		_block(u, -385.0, Vector3(44.0, 9.0, 32.0), PANEL)
		b.prism(Vector3(u, 9.0, -385.0), Vector3(45.0, 3.4, 33.0), STEEL.darkened(0.1), PANEL.darkened(0.05))
		b.box(Vector3(u, 0, -368.9), Vector3(30.0, 7.4, 0.25), DARK if k else STEEL.darkened(0.3))
		for s: float in [-1.0, 1.0]:
			b.box(Vector3(u + s * 18.0, 0, -368.7), Vector3(6.4, 7.6, 0.3), STEEL.darkened(0.2))
	# the tower: a white block with a glazed cabin on its roof
	var t := Vector2(o.x + 52.0, -384.0)
	_house(t.x, t.y, Vector3(20.0, 9.4, 11.0), Color(0.66, 0.65, 0.60), Color(0.34, 0.34, 0.33))
	_block(t.x + 4.0, t.y, Vector3(7.0, 13.4, 7.0), Color(0.66, 0.65, 0.60))
	b.box(Vector3(t.x + 4.0, 13.4, t.y), Vector3(8.6, 0.3, 8.6), PANEL)
	b.box(Vector3(t.x + 4.0, 13.7, t.y), Vector3(7.4, 0.9, 7.4), RED)
	b.box(Vector3(t.x + 4.0, 14.6, t.y), Vector3(7.6, 2.0, 7.6), GLASS)
	for x: float in [-3.75, 0.0, 3.75]:
		for z: float in [-3.75, 3.75]:
			b.box(Vector3(t.x + 4.0 + x, 14.6, t.y + z), Vector3(0.2, 2.0, 0.2), WHITE)
	b.box(Vector3(t.x + 4.0, 16.6, t.y), Vector3(8.8, 0.35, 8.8), Color(0.34, 0.34, 0.33))
	b.cylinder(Vector3(t.x + 6.0, 16.9, t.y), 0.06, 7.0, 4, RED)
	_lamp(Vector3(t.x + 6.0, 24.0, t.y), Color(1.0, 0.1, 0.05), 1.0)
	# barracks and the mess, in the corner by the gate
	for k in 3:
		_house(o.x + 105.0 + k * 52.0, -414.0, Vector3(44.0, 9.2, 12.0), PANEL.lightened(0.03 * k), Color(0.36, 0.35, 0.34))
	_house(o.x + 190.0, -376.0, Vector3(34.0, 4.0, 14.0), PLASTER, Color(0.38, 0.24, 0.20), 2.4)
	# the surveillance radar on its lorry's bed: rows of dipoles on a mast
	var r := Vector2(-820.0, -190.0)
	b.box(Vector3(r.x, 0, r.y), Vector3(18.0, 1.5, 18.0), TURF)
	_obstacle(Vector3(r.x, 0, r.y), Vector3(16.0, 3.8, 16.0))
	b.box(Vector3(r.x, 1.5, r.y), Vector3(7.5, 2.4, 2.6), OLIVE)
	b.cylinder(Vector3(r.x + 1.0, 3.9, r.y), 0.18, 4.4, 6, OLIVE)
	for y: float in [6.4, 8.2]:
		b.box(Vector3(r.x + 1.0, y, r.y), Vector3(8.4, 0.14, 0.14), OLIVE)
		for k in 8:
			b.box(Vector3(r.x - 2.85 + k * 1.1, y, r.y + 0.6), Vector3(0.06, 0.06, 1.6), OLIVE.lightened(0.1))
			b.box(Vector3(r.x - 2.85 + k * 1.1, y - 0.6, r.y + 0.5), Vector3(0.06, 1.2, 0.06), OLIVE.lightened(0.1))
	# fuel: four tanks lying in an earth bank, and the ammunition bunkers apart from everything
	for k in 4:
		b.box(Vector3(-690.0 + k * 9.0, 0.2, -200.0), Vector3(3.0, 2.8, 11.0), Color(0.60, 0.61, 0.58))
		_obstacle(Vector3(-690.0 + k * 9.0, 0.2, -200.0), Vector3(3.0, 2.8, 11.0))
	for z: float in [-210.0, -190.0]:
		b.box(Vector3(-676.5, 0, z), Vector3(44.0, 1.8, 2.5), TURF)
	for k in 3:
		var u := -800.0 + k * 34.0
		b.prism(Vector3(u, 0, -300.0), Vector3(24.0, 5.0, 20.0), TURF, TURF.darkened(0.1))
		b.box(Vector3(u, 0, -290.8), Vector3(5.0, 3.0, 2.0), PANEL)
		b.box(Vector3(u, 0, -289.7), Vector3(3.0, 2.4, 0.2), DARK)
		_obstacle(Vector3(u, 0, -300.0), Vector3(22.0, 3.4, 16.0))


# --- the highway strip's lamps ----------------------------------------------------------------------
func _strip_lamps() -> void:
	var s := GermanyLayout.strip
	var a: Vector2 = s["a"]
	var e: Vector2 = s["b"]
	var len := a.distance_to(e)
	var d := (e - a) / len
	var n := Vector2(-d.y, d.x)
	var grade := float(s["grade"])
	b = MeshBatch.new()
	_lamps.clear()
	frame = Transform3D.IDENTITY
	for end: float in [-1.0, 1.0]:
		var way := Vector3(-end * d.x, 0, -end * d.y)
		for i in 4:
			var t := 300.0 if end < 0.0 else len - 300.0
			var q := a + d * t + n * end * (27.0 + i * 5.0)
			var p := Vector3(q.x, GermanyLayout.strip_height(t), q.y)
			b.box_rotated(p - Vector3(0, 0.5, 0), Vector3(1.0, 1.3, 1.0), atan2(-d.y, d.x), Color(0.75, 0.32, 0.08))
			# the glide path is measured from the strip's own slope
			_lamps.append([p + Vector3(0, 0.6, 0) - way * 0.6, Color.WHITE, Color(way.x, way.z, PAPI[i] + rad_to_deg(grade) * end, 0.0)])
	for k in int(len / 50.0) + 1:
		for x: float in [-21.5, 21.5]:
			var q := a + d * k * 50.0 + n * x
			_lamps.append([Vector3(q.x, GermanyLayout.strip_height(k * 50.0) + 0.6, q.y), Color(1.0, 0.86, 0.5), Color(0, 0, -100.0, 1.0)])
	sc._mesh(b, "StripLights", 3000.0)
	_put_lamps("Lamps_strip")


# --- lamps -------------------------------------------------------------------------------------
## `way` (-1, 1, or 0 for all round): seen by those moving along +u or -u. `slope`: a glide path lamp's angle.
func _lamp(at: Vector3, col: Color, night: float, way := 0.0, slope := -100.0) -> void:
	var w := frame.basis * Vector3(way, 0, 0)
	_lamps.append([frame * at, col, Color(w.x, w.z, slope, night)])


func _put_lamps(node_name: String) -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.use_custom_data = true
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	mm.mesh = quad
	mm.instance_count = _lamps.size()
	for i in _lamps.size():
		mm.set_instance_transform(i, Transform3D(Basis.IDENTITY, _lamps[i][0]))
		mm.set_instance_color(i, _lamps[i][1])
		mm.set_instance_custom_data(i, _lamps[i][2])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = node_name
	mmi.multimesh = mm
	mmi.material_override = _lamp_mat()
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mmi.extra_cull_margin = 20.0
	mmi.visibility_range_end = 9000.0
	st.add_child(mmi)
	_lamps.clear()


static func _lamp_mat() -> ShaderMaterial:
	if _lamp_material == null:
		_lamp_material = GermanyGround._mat(LAMP_SHADER)
		_lamp_material.set_shader_parameter("night", 0.0)
	return _lamp_material


## Lamps are discs facing the eye, never smaller than a pixel or two, so a runway shows from far off.
const LAMP_SHADER := """
shader_type spatial;
render_mode unshaded, blend_mix, depth_draw_never, cull_disabled, fog_disabled, shadows_disabled;

uniform float night = 0.0;
varying vec3 glow;
varying float fade;

void vertex() {
	vec3 at = MODEL_MATRIX[3].xyz;
	vec3 to_eye = CAMERA_POSITION_WORLD - at;
	float flat_d = length(to_eye.xz);
	vec2 way = INSTANCE_CUSTOM.xy;
	glow = COLOR.rgb;
	float power = mix(1.0, night, INSTANCE_CUSTOM.w);
	if (dot(way, way) > 0.1) {             // it shines back at those who come along `way`
		power *= smoothstep(0.05, 0.25, dot(-to_eye.xz, way) / max(flat_d, 0.1));
	}
	if (INSTANCE_CUSTOM.z > -50.0) {
		float up = degrees(atan(to_eye.y, flat_d));
		glow = mix(vec3(1.0, 0.06, 0.03), vec3(1.0, 1.0, 0.95), smoothstep(-0.04, 0.04, up - INSTANCE_CUSTOM.z));
	}
	vec4 eye = VIEW_MATRIX * vec4(at, 1.0);
	float pixel = 2.0 * max(-eye.z, 0.1) / (abs(PROJECTION_MATRIX[1][1]) * VIEWPORT_SIZE.y);
	float big = INSTANCE_CUSTOM.z > -50.0 ? 2.6 : 1.7;
	float r = max(0.22, pixel * big);
	// far lamps dim, but stay in sight for some kilometres
	power *= mix(1.0, 0.35, smoothstep(600.0, 6000.0, length(to_eye)));
	glow *= mix(1.15, 2.2, night);
	fade = clamp(power * 1.4, 0.0, 1.0);
	eye.xy += VERTEX.xy * r * step(0.01, power);
	// the disc stands clear of the ground and of its own post
	vec4 nearer = PROJECTION_MATRIX * vec4(eye.xyz * 0.985, 1.0);
	POSITION = PROJECTION_MATRIX * eye;
	POSITION.z = nearer.z / nearer.w * POSITION.w;
	UV = VERTEX.xy;
}

void fragment() {
	float d = dot(UV, UV);
	ALBEDO = glow;
	ALPHA = (1.0 - smoothstep(0.35, 1.0, d)) * fade;
}
"""

const PAVEMENT_SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_schlick_ggx;

uniform sampler2D surface : filter_linear_mipmap_anisotropic, repeat_enable;
uniform float pull_all = 1.0;              // 0: the pavement is not drawn towards the eye
uniform vec4 numbers;                      // the two digits at the -u end, the two at the other
varying flat float kind;
varying flat vec2 half_size;
varying vec2 wpos;

void vertex() {
	wpos = VERTEX.xz;
	kind = floor(COLOR.a * 10.0 + 0.5);
	half_size = UV2;
	// drawn a little towards the eye, so it never sinks into the ground; the runway over the rest
	float pull = kind < 0.5 ? 0.9945 : (kind < 1.5 ? 0.9955 : (kind > 3.5 ? 0.9935 : 0.9965));
	pull = mix(1.0, pull, pull_all);
	vec4 eye = MODELVIEW_MATRIX * vec4(VERTEX, 1.0);
	vec4 nearer = PROJECTION_MATRIX * vec4(eye.xyz * pull, 1.0);
	POSITION = PROJECTION_MATRIX * eye;
	POSITION.z = nearer.z / nearer.w * POSITION.w;
}

float hash(vec2 p) {
	return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453);
}

float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 q = fract(p);
	q = q * q * (3.0 - 2.0 * q);
	return mix(mix(hash(i), hash(i + vec2(1, 0)), q.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), q.x), q.y);
}

// how much of the pixel lies between a and b
float band(float x, float a, float b, float w) {
	return clamp((min(x + w * 0.5, b) - max(x - w * 0.5, a)) / w, 0.0, 1.0);
}

float bar(vec2 p, vec2 at, vec2 size, vec2 w) {
	return band(p.x, at.x - size.x * 0.5, at.x + size.x * 0.5, w.x) * band(p.y, at.y - size.y * 0.5, at.y + size.y * 0.5, w.y);
}

float digit(vec2 p, float n, vec2 w) {
	int bits = n < 0.5 ? 63 : (n < 1.5 ? 6 : (n < 2.5 ? 91 : (n < 3.5 ? 79 : (n < 4.5 ? 102 : (n < 5.5 ? 109 : (n < 6.5 ? 125 : (n < 7.5 ? 7 : (n < 8.5 ? 127 : 111))))))));
	float m = 0.0;
	if ((bits & 1) != 0) m = max(m, bar(p, vec2(0.0, 0.44), vec2(0.5, 0.12), w));
	if ((bits & 2) != 0) m = max(m, bar(p, vec2(0.2, 0.22), vec2(0.12, 0.5), w));
	if ((bits & 4) != 0) m = max(m, bar(p, vec2(0.2, -0.22), vec2(0.12, 0.5), w));
	if ((bits & 8) != 0) m = max(m, bar(p, vec2(0.0, -0.44), vec2(0.5, 0.12), w));
	if ((bits & 16) != 0) m = max(m, bar(p, vec2(-0.2, -0.22), vec2(0.12, 0.5), w));
	if ((bits & 32) != 0) m = max(m, bar(p, vec2(-0.2, 0.22), vec2(0.12, 0.5), w));
	if ((bits & 64) != 0) m = max(m, bar(p, vec2(0.0), vec2(0.5, 0.12), w));
	return m;
}

void fragment() {
	vec2 p = UV;
	vec2 w = max(fwidth(p), vec2(0.004));
	float far = max(w.x, w.y);
	vec3 c = COLOR.rgb;
	c *= 0.90 + 0.12 * noise(p / 19.0) + 0.10 * noise(p / 3.1) * (1.0 - smoothstep(0.5, 3.0, far));
	bool slabs = kind > 1.5 && kind < 2.5 || COLOR.r > 0.42;
	// close up: the stones in it, cracks here and there, dirt and grass in the joints
	vec4 s1 = texture(surface, wpos / 2.3);
	vec4 s2 = texture(surface, wpos / 23.0 + 0.17);
	c *= slabs ? 0.84 + 0.32 * s1.r : 0.74 + 0.52 * s1.r;
	c *= 0.90 + 0.20 * s2.a;
	c *= 1.0 - s1.g * smoothstep(0.55, 0.68, s2.a) * (slabs ? 0.5 : 0.6);
	if (slabs) {                           // concrete plates, each a little different, with tarred joints
		vec2 plate = kind < 0.5 ? vec2(7.5) : vec2(6.0);
		c *= 0.95 + 0.09 * hash(floor(p / plate)) * (1.0 - smoothstep(2.0, 8.0, far));
		vec2 e = plate * 0.5 - abs(mod(p, plate) - plate * 0.5);
		vec2 j = (1.0 - smoothstep(vec2(0.025), vec2(0.025) + w, e)) * min(vec2(1.0), 0.09 / w);
		float joint = max(j.x, j.y) * (1.0 - smoothstep(0.1, 1.2, far));
		c *= 1.0 - 0.42 * joint;
		c = mix(c, vec3(0.25, 0.30, 0.13), joint * smoothstep(0.52, 0.62, s1.a * 0.6 + s2.a * 0.4) * 0.8);
	} else {                               // asphalt in paved lanes with a few repairs
		c *= 0.97 + 0.06 * step(0.5, fract(p.y / 9.0)) * (1.0 - smoothstep(1.0, 4.0, far));
		vec2 cell = floor(p / vec2(34.0, 5.0));
		c *= 1.0 - 0.16 * step(0.93, hash(cell)) * (1.0 - smoothstep(1.0, 5.0, far));
	}
	vec3 paint = vec3(0.74);
	float m = 0.0;
	float a = abs(p.y);
	float worn = 0.84 + 0.16 * noise(p * 2.3) * (1.0 - smoothstep(0.1, 0.8, far)) + 0.08 * smoothstep(0.1, 0.8, far);
	if (kind < 0.5) {
		float s = half_size.x - abs(p.x);  // metres from the nearer end
		// that end's own view: y grows down the runway, x to the right
		vec2 q = vec2(p.x < 0.0 ? p.y : -p.y, s);
		// tyre marks where the wheels touch down
		float rubber = smoothstep(90.0, 260.0, s) * (1.0 - smoothstep(420.0, 760.0, s));
		rubber *= (1.0 - smoothstep(1.5, 8.5, a)) * (0.45 + 0.55 * noise(vec2(p.x / 60.0, p.y * 2.2)));
		c *= 1.0 - 0.45 * rubber;
		m = band(a, half_size.y - 1.7, half_size.y - 0.8, w.y);
		if (s > 78.0) {
			float dash = fract((s - 78.0) / 50.0) * 50.0;
			m = max(m, band(a, 0.0, 0.45, w.y) * band(dash, 0.0, 30.0, w.x));
		}
		m = max(m, band(s, 0.0, 1.6, w.x));
		// threshold bars
		float bars = fract((a - 1.8) / 3.6) * 3.6;
		m = max(m, step(1.7, a) * step(a, half_size.y - 3.0) * band(s, 6.0, 36.0, w.x) * band(bars, 0.0, 1.8, w.y));
		// the number, 16 m high
		vec2 dw = vec2(w.y, w.x) / 16.0;
		vec2 n = p.x < 0.0 ? numbers.xy : numbers.zw;
		vec2 dp = vec2(q.x, q.y - 54.0) / 16.0;
		m = max(m, digit(dp + vec2(0.36, 0.0), n.x, dw));
		m = max(m, digit(dp - vec2(0.36, 0.0), n.y, dw));
		// aiming point at 300 m, touchdown bars either side of it
		m = max(m, band(a, 5.5, 12.0, w.y) * band(s, 300.0, 345.0, w.x));
		m = max(m, (band(a, 5.5, 7.3, w.y) + band(a, 8.2, 10.0, w.y) + band(a, 10.9, 12.7, w.y)) * band(s, 150.0, 172.5, w.x));
		m = max(m, (band(a, 5.5, 7.3, w.y) + band(a, 8.2, 10.0, w.y)) * band(s, 450.0, 472.5, w.x));
		m = max(m, band(a, 5.5, 7.3, w.y) * band(s, 600.0, 622.5, w.x));
		m *= 1.0 - 0.45 * rubber;
	} else if (kind < 1.5) {
		paint = vec3(0.74, 0.56, 0.10);
		m = band(a, 0.0, 0.12, w.y);
		m = max(m, band(a, half_size.y - 1.0, half_size.y - 0.8, w.y));
	} else if (kind < 2.5) {               // oil where aircraft stand, a yellow lead-in line on the narrow stubs
		c *= 1.0 - 0.12 * smoothstep(0.74, 0.95, noise(p / 3.3 + 7.0));
		if (half_size.x < 15.0) {
			paint = vec3(0.74, 0.56, 0.10);
			m = band(abs(p.x), 0.0, 0.12, w.x);
		}
	} else if (kind < 3.5) {               // overrun: yellow chevrons, not for rolling on
		paint = vec3(0.74, 0.56, 0.10);
		float k = fract((p.x - a) / 20.0) * 20.0;
		m = band(k, 0.0, 1.4, w.x + w.y);
	}
	if (kind > 3.5) m = 1.0;               // nothing but paint
	c = mix(c, paint, clamp(m, 0.0, 1.0) * worn * (1.0 - 0.5 * smoothstep(0.55, 0.8, s1.r * 0.6 + s1.a * 0.4) * (1.0 - smoothstep(0.02, 0.2, far))));
	c = pow(c, vec3(2.2)) * 1.25;
#ifdef SNOW
	// swept: bare down the middle with snow blown across in streaks, more of it at the sides, in the joints and on aprons
	float streak = s2.a * 0.55 + noise(p * vec2(0.05, 0.33) + 3.0) * 0.45;
	float rim = kind > 3.5 ? 0.0 : smoothstep(2.5, 0.3, half_size.y - abs(p.y) + (s2.a - 0.5) * 3.0);
	float lying = smoothstep(kind < 1.5 ? 0.60 : 0.50, kind < 1.5 ? 0.80 : 0.72, streak + (s1.b - 0.5) * 0.12) * (kind < 1.5 ? 0.45 : 0.62);
	if (kind > 2.5 && kind < 3.5) lying = 0.7 + 0.3 * lying;
	c = mix(c * 0.85, SNOW_COLOUR * (0.9 + 0.16 * s2.a), max(lying, rim * 0.9));
#endif
	ALBEDO = c;
	ROUGHNESS = 0.93;
	SPECULAR = 0.2;
}
"""
