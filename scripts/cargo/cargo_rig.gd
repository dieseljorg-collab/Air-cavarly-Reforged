class_name CargoRig
extends Node3D
## What you see of one pallet of cargo besides the vehicle on it: the pallet, its lashings, the main
## parachutes and the small ribbon parachute that pulls it out of the aircraft.

const OLIVE := Color(0.36, 0.38, 0.25)
const OLIVE_DARK := Color(0.29, 0.31, 0.20)
const LINE := Color(0.50, 0.50, 0.42)
const METAL := Color(0.48, 0.49, 0.48)
const WOOD := Color(0.52, 0.41, 0.26)
const GORES := 24
const LINES := 2.0                   # length of the lines, in canopy radii
const TUG_LINE := 15.0               # m from the load to the extraction parachute
const TUG_R := 1.9

static var _canopy: ArrayMesh
static var _tug_mesh: ArrayMesh
static var _bases := {}
static var _straps := {}
static var _cloth: StandardMaterial3D

var kind := ""
var _base: MeshInstance3D
var _strap: MeshInstance3D
var _mains: Array[MeshInstance3D] = []
var _pilot: MeshInstance3D
var _rope: MeshInstance3D
var _radius := 6.4
var _apex := 2.0
var _cg_z := 0.0


func _init(p_kind: String) -> void:
	kind = p_kind
	top_level = true
	var spec: Dictionary = SlingGear.LOADS[kind]
	_apex = float(spec["apex"])
	_cg_z = (spec["cg"] as Vector3).z
	_base = _part(_base_mesh(kind, spec))
	_strap = _part(_strap_mesh(kind, spec))
	var n := canopies(spec)
	# one 64 ft canopy for a bundle; the big loads come down under several larger ones
	_radius = 6.4 if n == 1 else 8.5
	for i in n:
		_mains.append(_part(_canopy_mesh()))
	_pilot = _part(_tug_canopy())
	var rod := CylinderMesh.new()
	rod.top_radius = 0.025
	rod.bottom_radius = 0.025
	rod.height = 1.0
	rod.radial_segments = 5
	rod.rings = 0
	rod.material = _fabric()
	_rope = _part(rod)
	show_chutes(Vector3.UP, 0.0, 0.0, 0.0)


func _part(m: Mesh) -> MeshInstance3D:
	var i := MeshInstance3D.new()
	i.mesh = m
	i.visibility_range_end = 4000.0
	add_child(i)
	return i


## A bundle hangs on one, a vehicle on two to four.
static func canopies(spec: Dictionary) -> int:
	return clampi(ceili(float(spec["kg"]) / 2000.0), 2, 4) if (spec["half"] as Vector2).y > 1.0 else 1


## The pallet under the load, wherever it is; `strapped` once the parachutes hang on it.
func place(xf: Transform3D, strapped: bool) -> void:
	global_transform = xf
	_strap.visible = strapped


## `pull`: world direction from the load to its canopy. fill, tug: 0..1. fallen: s since touchdown.
func show_chutes(pull: Vector3, fill: float, tug: float, fallen: float) -> void:
	var world := global_transform if is_inside_tree() else Transform3D.IDENTITY
	var ring := world * Vector3(0, _apex, _cg_z)
	var gone := fallen > CargoLoad.LIE
	var flat := smoothstep(0.0, CargoLoad.COLLAPSE, fallen)
	var n := _mains.size()
	for i in n:
		var m := _mains[i]
		m.visible = fill > 0.0 and not gone
		if not m.visible:
			continue
		var axis := pull
		if n > 1:
			var out := Vector3(cos(TAU * i / n), 0, sin(TAU * i / n))
			out = (out - pull * out.dot(pull)).normalized() if absf(out.dot(pull)) < 0.95 else Vector3.RIGHT
			axis = (pull + out * 0.36 * lerpf(1.0, 0.5, flat)).normalized()
			if fallen > 0.0:
				axis.y = lerpf(axis.y, 0.03, flat)
				axis = axis.normalized()
		# opening: a long narrow bag of cloth first, then round; empty it lies flat on the ground
		var r := _radius * lerpf(0.08, 1.0, fill * fill * (3.0 - 2.0 * fill))
		var b := _along(axis)
		b.x *= r * lerpf(1.0, 1.15, flat)
		b.y *= _radius
		b.z *= r
		if flat > 0.0:
			# along the ground: `axis` lies, squash what still stands up
			b = Basis.from_scale(Vector3(1.0, lerpf(1.0, 0.05, flat), 1.0)) * b
		m.global_transform = Transform3D(b, ring.lerp(Vector3(ring.x, world.origin.y + 0.25, ring.z), flat))
	_pilot.visible = tug > 0.02 and not gone
	_rope.visible = _pilot.visible
	if tug > 0.02:
		var end := world * Vector3(0, 0.7, 0)
		var d := pull * TUG_LINE * lerpf(0.35, 1.0, tug)
		var r := TUG_R * lerpf(0.15, 1.0, tug)
		var b := _along(pull)
		_pilot.global_transform = Transform3D(Basis(b.x * r, b.y * TUG_R, b.z * r), end + d + pull * TUG_R * LINES)
		_rope.global_transform = Transform3D(Basis(b.x, b.y * d.length(), b.z), end + d * 0.5)


static func _along(axis: Vector3) -> Basis:
	var x := axis.cross(Vector3.BACK if absf(axis.z) < 0.9 else Vector3.RIGHT).normalized()
	return Basis(x, axis, x.cross(axis).normalized())


# --- meshes -----------------------------------------------------------------------------------------
static func _fabric() -> StandardMaterial3D:
	if _cloth == null:
		_cloth = StandardMaterial3D.new()
		_cloth.vertex_color_use_as_albedo = true
		_cloth.vertex_color_is_srgb = true
		_cloth.cull_mode = BaseMaterial3D.CULL_DISABLED
		_cloth.roughness = 0.95
	return _cloth


## A round canopy of radius 1 whose lines meet at the origin, LINES below its skirt; +Y is up.
static func _canopy_mesh() -> ArrayMesh:
	if _canopy == null:
		_canopy = _dome(GORES, 7, 0.60, 0.09, 0.0)
	return _canopy


## The extraction parachute: flatter, of ribbons with gaps between them. Its skirt end is at -LINES.
static func _tug_canopy() -> ArrayMesh:
	if _tug_mesh == null:
		_tug_mesh = _dome(16, 6, 0.42, 0.10, 0.28, -LINES)
	return _tug_mesh


## gores x rings, `high` in radii, `vent` hole at the top, `gap` share of each ring left open.
static func _dome(gores: int, rings: int, high: float, vent: float, gap: float, base := 0.0) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var at := func(k: int, t: float) -> Vector3:
		# t: 0 at the skirt .. 1 at the vent. The cloth bulges between the seams (even k)
		var a := TAU * k / (gores * 2)
		var q := t * (PI * 0.5 - asin(vent))
		var r := cos(q) * (1.0 + (0.055 * (1.0 - t * 0.6) if k % 2 else 0.0))
		var y := sin(q) * high + (0.045 * (1.0 - t) if k % 2 else 0.0)
		# the skirt draws in a little
		r *= 1.0 - 0.07 * pow(1.0 - t, 3.0)
		return Vector3(cos(a) * r, base + LINES + y, sin(a) * r)
	for k in gores * 2:
		var c := OLIVE if (k / 2) % 2 else OLIVE_DARK
		for j in rings:
			var t0 := float(j) / rings
			var t1 := (j + 1.0 - gap) / rings
			var quad := [at.call(k, t0), at.call(k + 1, t0), at.call(k + 1, t1), at.call(k, t1)]
			for i: int in [0, 1, 2, 0, 2, 3]:
				var p: Vector3 = quad[i]
				st.set_color(c)
				st.set_normal(Vector3(p.x, maxf(p.y - base - LINES, 0.0) / high * 0.9 + 0.12, p.z).normalized())
				st.add_vertex(p)
	# lines, each a thin three-sided rod's worth of two crossed ribbons
	for k in gores:
		var top: Vector3 = at.call(k * 2, 0.0)
		var low := Vector3(0, base, 0)
		var side := Vector3(-top.z, 0, top.x).normalized() * 0.0045
		var outw := side.cross((top - low).normalized())
		for w: Vector3 in [side, outw]:
			for p: Vector3 in [low - w, low + w, top + w, low - w, top + w, top - w]:
				st.set_color(LINE)
				st.set_normal(Vector3.UP)
				st.add_vertex(p)
	st.set_material(_fabric())
	return st.commit()


## Plywood skid with honeycomb for a bundle, aluminium platform for a vehicle; its top is at y 0.
static func _base_mesh(k: String, spec: Dictionary) -> ArrayMesh:
	if _bases.has(k):
		return _bases[k]
	var half: Vector2 = spec["half"]
	var metal := half.y > 1.0
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var hw := minf(half.x + 0.10, 1.36)
	var hl := half.y + 0.10
	var c := METAL if metal else WOOD
	var h := CargoLoad.PALLET
	_box(st, Vector3(0, -h * 0.25, 0), Vector3(hw, h * 0.25, hl), c)
	# runners under it
	for x: float in [-0.8, -0.28, 0.28, 0.8]:
		if x * signf(x) < hw - 0.05:
			_box(st, Vector3(x, -h * 0.75, 0), Vector3(0.06, h * 0.25, hl), c.darkened(0.25))
	if metal:
		for s: float in [-1.0, 1.0]:
			_box(st, Vector3(s * hw, -h * 0.4, 0), Vector3(0.03, h * 0.4, hl), c.darkened(0.15))
	st.set_material(_fabric())
	_bases[k] = st.commit()
	return _bases[k]


## Four webbing legs from the load's lifting points up to the ring the parachutes hang on.
static func _strap_mesh(k: String, spec: Dictionary) -> ArrayMesh:
	if _straps.has(k):
		return _straps[k]
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var ring := Vector3(0, float(spec["apex"]), (spec["cg"] as Vector3).z)
	for leg: Array in spec["legs"]:
		var a := ring
		for b: Vector3 in leg:
			var d := (b - a).normalized()
			var x := d.cross(Vector3.UP if absf(d.y) < 0.95 else Vector3.RIGHT).normalized() * 0.03
			var y := d.cross(x)
			for w: Vector3 in [x, y]:
				for p: Vector3 in [a - w, a + w, b + w, a - w, b + w, b - w]:
					st.set_color(SlingGear.WEBBING)
					st.set_normal(Vector3.UP)
					st.add_vertex(p)
			a = b
	st.set_material(_fabric())
	_straps[k] = st.commit()
	return _straps[k]


static func _box(st: SurfaceTool, at: Vector3, half: Vector3, c: Color) -> void:
	for n: Vector3 in [Vector3.RIGHT, Vector3.LEFT, Vector3.UP, Vector3.DOWN, Vector3.BACK, Vector3.FORWARD]:
		var u := Vector3(n.y, n.z, n.x)
		var w := n.cross(u)
		var q := [n - u - w, n + u - w, n + u + w, n - u + w]
		for i: int in [0, 2, 1, 0, 3, 2]:
			st.set_color(c)
			st.set_normal(n)
			st.add_vertex(at + (q[i] as Vector3) * half)
