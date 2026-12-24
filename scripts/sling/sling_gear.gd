class_name SlingGear
extends Node3D
## What a helicopter can carry on its hook, and the sling itself: a cable from the hook down to a steel
## ring, and four webbing legs from there to the load's lifting points. Drawn in two draw calls.

## By vehicle kind. kg: with what belongs to it. cg: centre of gravity. apex: height of the ring when the
## legs are tight. top: height it lies at when they are not. drag: coefficient x area, m2. max_kt: faster
## than this the load swings. half: half width and length. legs: from the ring down, each [bend, ...] end.
## Weights: US Army figures (M102 1.5 t, M198 7.15 t, M167 1.6 t, M998 2.4 t, a full 500 gallon drum 1.6 t).
const LOADS := {
	"stores": {"name": "AMMUNITION", "kg": 1000.0, "cg": Vector3(0, 0.45, 0), "apex": 2.1, "top": 0.95, "drag": 1.4, "max_kt": 80.0,
		"half": Vector2(0.58, 0.62), "legs": [[Vector3(0.42, 0.84, -0.44)], [Vector3(-0.42, 0.84, -0.44)], [Vector3(0.42, 0.84, 0.44)], [Vector3(-0.42, 0.84, 0.44)]]},
	"bladder": {"name": "FUEL DRUM", "kg": 1600.0, "cg": Vector3(0, 0.65, 0), "apex": 2.6, "top": 1.42, "drag": 1.8, "max_kt": 90.0,
		"half": Vector2(0.85, 0.69), "legs": [[Vector3(0.70, 1.10, -0.24)], [Vector3(-0.70, 1.10, -0.24)], [Vector3(0.70, 1.10, 0.24)], [Vector3(-0.70, 1.10, 0.24)]]},
	"m102": {"name": "M102 GUN", "kg": 1500.0, "cg": Vector3(0, 0.75, 0.75), "apex": 3.5, "top": 1.5, "drag": 2.6, "max_kt": 90.0,
		"half": Vector2(1.0, 2.6), "legs": [[Vector3(0.96, 0.90, -0.07)], [Vector3(-0.96, 0.89, -0.08)], [Vector3(0.18, 0.44, 2.35)], [Vector3(-0.18, 0.44, 2.35)]]},
	"m167": {"name": "M167 VULCAN", "kg": 1600.0, "cg": Vector3(0, 0.85, 0.05), "apex": 3.5, "top": 2.0, "drag": 3.0, "max_kt": 85.0,
		"half": Vector2(1.0, 1.8), "legs": [[Vector3(0.80, 1.19, -0.71)], [Vector3(-0.95, 0.91, -0.44)], [Vector3(0.90, 0.80, 0.91)], [Vector3(-0.89, 0.77, 0.91)]]},
	"humvee": {"name": "HUMVEE", "kg": 2400.0, "cg": Vector3(0, 0.8, 0), "apex": 4.4, "top": 1.95, "drag": 4.2, "max_kt": 100.0,
		"half": Vector2(1.1, 2.4), "legs": [[Vector3(0.65, 1.13, -2.12)], [Vector3(-0.65, 1.13, -2.12)], [Vector3(0.70, 1.88, 2.22), Vector3(0.76, 0.79, 2.33)], [Vector3(-0.70, 1.88, 2.22), Vector3(-0.76, 0.79, 2.33)]]},
	"m198": {"name": "M198 GUN", "kg": 7150.0, "cg": Vector3(0, 1.0, 0.9), "apex": 5.6, "top": 2.0, "drag": 8.0, "max_kt": 100.0,
		"half": Vector2(1.4, 5.0), "legs": [[Vector3(0.38, 1.63, -0.41)], [Vector3(-0.38, 1.63, -0.41)], [Vector3(0.56, 0.52, 3.2)], [Vector3(-0.56, 0.52, 3.2)]]},
}
const WEBBING := Color(0.20, 0.21, 0.13)
const STEEL := Color(0.16, 0.16, 0.16)
const PENDANT_PARTS := 8
const LEG_R := 0.022
const CABLE_R := 0.026
## The M198's trails, spread 22.5 degrees each for firing, swing shut round these hinges for the flight.
const TRAIL_HINGE := Vector2(0.56, 0.34)     # x, z
const TRAIL_SPREAD := deg_to_rad(22.5)

var _lines: MultiMesh
var _rings: MultiMesh
static var _shut: ArrayMesh          # the M198's body with its trails closed


static func can(kind: String) -> bool:
	return LOADS.has(kind)


static func label(kind: String) -> String:
	return "%s %.1f T" % [LOADS[kind]["name"], float(LOADS[kind]["kg"]) / 1000.0]


func _ready() -> void:
	var rod := CylinderMesh.new()
	rod.top_radius = 1.0
	rod.bottom_radius = 1.0
	rod.height = 1.0
	rod.radial_segments = 8
	rod.rings = 0
	rod.cap_top = false
	rod.cap_bottom = false
	rod.material = _mat(WEBBING, 0.9, 0.0)
	_lines = _multi(rod, PENDANT_PARTS + 8)
	var ring := TorusMesh.new()
	ring.inner_radius = 0.65
	ring.outer_radius = 1.0
	ring.rings = 16
	ring.ring_segments = 8
	ring.material = _mat(STEEL, 0.45, 0.7)
	_rings = _multi(ring, 6)
	visible = false


func _mat(c: Color, rough: float, metal: float) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	m.metallic = metal
	return m


func _multi(mesh: Mesh, n: int) -> MultiMesh:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = mesh
	mm.instance_count = n
	var i := MultiMeshInstance3D.new()
	i.multimesh = mm
	i.top_level = true
	i.custom_aabb = AABB(Vector3(-60, -60, -60), Vector3(120, 120, 120))
	i.visibility_range_end = 600.0
	add_child(i)
	return mm


## The sling between `hook` (INF: not on a hook, it lies on the load) and the load at `xf`.
func lay(kind: String, xf: Transform3D, hook: Vector3, pendant: float) -> void:
	visible = true
	var spec: Dictionary = LOADS[kind]
	var cg: Vector3 = spec["cg"]
	var apex := float(spec["apex"])
	var top := float(spec["top"])
	var h := top                                       # the ring's height over the load now
	if hook != Vector3.INF:
		var room := (hook - xf * Vector3(0, cg.y, cg.z)).length() + cg.y - pendant
		h = clampf(room, top, apex)
	var ring := xf * Vector3(0, h, cg.z)
	if hook != Vector3.INF:
		# the legs lean with the cable while they are half tight
		ring += (hook - ring).slide(xf.basis.y).limit_length((apex - h) * 0.5)
	var origin := xf.origin
	for c: Node3D in get_children():
		c.global_transform = Transform3D(Basis.IDENTITY, origin)
	var k := 0
	if hook != Vector3.INF:
		var span := ring.distance_to(hook)
		var slack := maxf(pendant - span, 0.0)
		var sag := sqrt(0.375 * slack * maxf(span, 0.3))
		var side := xf.basis.x
		var a := ring - origin
		for i in PENDANT_PARTS:
			var t := float(i + 1) / PENDANT_PARTS
			var b := ring.lerp(hook, t) + side * sag * 4.0 * t * (1.0 - t) - origin
			_rod(k, a, b, CABLE_R)
			a = b
			k += 1
	else:
		for i in PENDANT_PARTS:
			_hide(_lines, k)
			k += 1
	var limp := clampf((apex - h) / maxf(apex - top, 0.1), 0.0, 1.0)
	var r := ring - origin
	var n := 0
	for leg: Array in spec["legs"]:
		var end: Vector3 = xf * (leg[-1] as Vector3) - origin
		var mid: Vector3
		if leg.size() > 1:
			mid = xf * (leg[0] as Vector3) - origin
		else:
			var out := (xf.basis * (leg[0] as Vector3)).slide(xf.basis.y).normalized()
			mid = r.lerp(end, 0.55) + (out * 0.22 + xf.basis.y * 0.10) * limp
		_rod(k, r, mid, LEG_R)
		_rod(k + 1, mid, end, LEG_R)
		k += 2
		_ring(2 + n, end, (r - end).normalized(), 0.045)
		n += 1
	_ring(0, r, xf.basis.x, 0.11)
	if hook != Vector3.INF:
		_ring(1, hook - origin, xf.basis.x, 0.075)
	else:
		_hide(_rings, 1)


func _rod(i: int, a: Vector3, b: Vector3, r: float) -> void:
	var d := b - a
	var l := d.length()
	if l < 0.001:
		_hide(_lines, i)
		return
	var y := d / l
	var x := y.cross(Vector3.RIGHT if absf(y.x) < 0.8 else Vector3.BACK).normalized()
	_lines.set_instance_transform(i, Transform3D(Basis(x * r, d * 1.01, x.cross(y) * r), (a + b) * 0.5))


## A ring standing in the plane of `up` round the axis `across`.
func _ring(i: int, at: Vector3, across: Vector3, r: float) -> void:
	var x := across.cross(Vector3.UP if absf(across.y) < 0.9 else Vector3.RIGHT).normalized()
	_rings.set_instance_transform(i, Transform3D(Basis(x * r, across.normalized() * r, x.cross(across).normalized() * r), at))


func _hide(mm: MultiMesh, i: int) -> void:
	mm.set_instance_transform(i, Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), Vector3.ZERO))


## The crew closes the M198's trails before the lift and spreads them again where it stands.
static func fold(view: Node3D, kind: String, shut: bool) -> void:
	if kind != "m198":
		return
	var body := view.find_child("Body", true, false) as MeshInstance3D
	if body == null:
		return
	if not body.has_meta("spread"):
		body.set_meta("spread", body.mesh)
	var spread := body.get_meta("spread") as Mesh
	if shut and _shut == null:
		_shut = _trails_shut(spread)
	body.mesh = _shut if shut else spread


static func _trails_shut(mesh: Mesh) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var at: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		for i in at.size():
			var side := signf(at[i].x)
			var hinge := Vector3(TRAIL_HINGE.x * side, 0, TRAIL_HINGE.y)
			var turn := Basis(Vector3.UP, -TRAIL_SPREAD * side)
			var q := turn * (at[i] - hinge)
			if q.z > 0.04 and absf(q.x) < 0.45:        # it belongs to a trail
				at[i] = q + hinge
				nrm[i] = turn * nrm[i]
		arr[Mesh.ARRAY_VERTEX] = at
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(s, mesh.surface_get_material(s))
	return out
