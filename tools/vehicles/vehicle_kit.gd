class_name VehicleKit
extends RefCounted
## A tiny low-poly modelling kit for the ground vehicles (tools/vehicles/build_vehicles.gd).
## Everything is flat-shaded triangles coloured from one small palette texture, so a whole
## vehicle body is ONE mesh with two surfaces (matte paint and glossy glass/metal): two draw calls
## on the phone, plus one per moving part (turret, gun, each wheel).
##
## Frame: metres, +Y up, the vehicle faces -Z (Godot's forward), the origin is on the ground
## under the middle of the vehicle. Shapes are added in the current transform `xf`.

## The palette: name -> cell. The texture is PALETTE_COLS x PALETTE_ROWS cells of CELL px.
const CELL := 8
const PALETTE_COLS := 8
const PALETTE_ROWS := 4
const COLOURS := {
	# US Army CARC tan 686A and the darker / dustier shades of it
	"tan": Color8(186, 162, 120), "tan_dark": Color8(150, 128, 92), "tan_dust": Color8(196, 178, 142),
	# Soviet 4BO protective green, as faded and dusty as it gets in the valley
	"olive": Color8(92, 98, 64), "olive_dark": Color8(66, 72, 48), "olive_dust": Color8(128, 124, 92),
	# a white pickup that has seen a few years of dirt roads
	"white": Color8(214, 210, 198), "white_dirty": Color8(170, 158, 136), "rust": Color8(128, 74, 44),
	"rubber": Color8(30, 30, 30), "black": Color8(18, 18, 18), "gun": Color8(46, 46, 46),
	"steel": Color8(92, 94, 96), "hub_tan": Color8(150, 128, 92), "chrome": Color8(170, 172, 170),
	"glass": Color8(38, 52, 64), "glass_green": Color8(44, 64, 58), "light": Color8(236, 232, 210),
	"red": Color8(170, 30, 24), "amber": Color8(220, 140, 30), "canvas": Color8(156, 140, 104),
	"canvas_olive": Color8(104, 100, 70), "wood": Color8(110, 82, 52), "brass": Color8(170, 140, 70),
	"seat": Color8(60, 56, 48), "interior": Color8(70, 68, 60), "rubber_mat": Color8(40, 40, 38),
	"green_dash": Color8(60, 66, 50), "mud": Color8(120, 100, 74), "blue": Color8(40, 60, 120),
}
## Colours drawn with the glossy material (windows, chrome, lights, gun metal).
const GLOSSY := ["glass", "glass_green", "light", "chrome", "red", "amber", "gun", "brass"]

var xf := Transform3D.IDENTITY
var _verts := [PackedVector3Array(), PackedVector3Array()]   # matte, glossy
var _norms := [PackedVector3Array(), PackedVector3Array()]
var _uvs := [PackedVector2Array(), PackedVector2Array()]
var _stack: Array[Transform3D] = []


static func colour_names() -> Array:
	return COLOURS.keys()


static func uv_of(colour: String) -> Vector2:
	var i: int = COLOURS.keys().find(colour)
	assert(i >= 0, "unknown colour " + colour)
	var cx := i % PALETTE_COLS
	var cy := i / PALETTE_COLS
	return Vector2((cx + 0.5) / PALETTE_COLS, (cy + 0.5) / PALETTE_ROWS)


static func palette_image() -> Image:
	var img := Image.create(PALETTE_COLS * CELL, PALETTE_ROWS * CELL, false, Image.FORMAT_RGB8)
	var keys := COLOURS.keys()
	for i in keys.size():
		var cx := i % PALETTE_COLS
		var cy := i / PALETTE_COLS
		img.fill_rect(Rect2i(cx * CELL, cy * CELL, CELL, CELL), COLOURS[keys[i]])
	return img


func push(t: Transform3D) -> void:
	_stack.append(xf)
	xf = xf * t


func pop() -> void:
	xf = _stack.pop_back()


func tri_count() -> int:
	return (_verts[0].size() + _verts[1].size()) / 3


# --- primitives -----------------------------------------------------------------------------
## One triangle, counter-clockwise seen from the outside.
func tri(a: Vector3, b: Vector3, c: Vector3, colour: String) -> void:
	a = xf * a
	b = xf * b
	c = xf * c
	var n := (b - a).cross(c - a)
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	var s := 1 if GLOSSY.has(colour) else 0
	var uv := uv_of(colour)
	# Godot's front faces are clockwise: store c, b, a
	for p in [a, c, b]:
		_verts[s].append(p)
		_norms[s].append(n)
		_uvs[s].append(uv)


## A quad a-b-c-d, counter-clockwise seen from the outside.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, colour: String) -> void:
	tri(a, b, c, colour)
	tri(a, c, d, colour)


## A box centred at `c`, size `s`, optionally turned by `basis`. `colours`: one colour, or a
## dictionary with keys among top/bottom/front/back/left/right (front = -Z) and "all".
func box(c: Vector3, s: Vector3, colours: Variant, basis := Basis.IDENTITY) -> void:
	var col := _faces(colours)
	var h := s * 0.5
	var p := func(x: float, y: float, z: float) -> Vector3: return c + basis * Vector3(x * h.x, y * h.y, z * h.z)
	quad(p.call(-1, 1, -1), p.call(-1, 1, 1), p.call(1, 1, 1), p.call(1, 1, -1), col["top"])
	quad(p.call(-1, -1, 1), p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), col["bottom"])
	quad(p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, -1, -1), col["front"])
	quad(p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), p.call(-1, -1, 1), col["back"])
	quad(p.call(-1, -1, 1), p.call(-1, 1, 1), p.call(-1, 1, -1), p.call(-1, -1, -1), col["left"])
	quad(p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(1, -1, 1), col["right"])


func _faces(colours: Variant) -> Dictionary:
	var out := {}
	var base: String = colours if colours is String else colours.get("all", "black")
	for k in ["top", "bottom", "front", "back", "left", "right"]:
		out[k] = base if colours is String else colours.get(k, base)
	return out


## A side profile (points (z, y), any winding) pushed out across x from x0 to x1: the usual way to
## make a vehicle body panel, fender, cab or wheel arch. `side`: colour of the profile faces,
## `edge`: colour of the faces round the rim (defaults to `side`).
func extrude_x(profile: PackedVector2Array, x0: float, x1: float, side: String, edge := "", caps := true) -> void:
	if edge == "":
		edge = side
	var pts := profile
	if _area(pts) > 0.0:
		pts = pts.duplicate()
		pts.reverse()
	# pts now clockwise in (z, y), which is counter-clockwise seen from +x
	var n := pts.size()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		quad(Vector3(x0, a.y, a.x), Vector3(x0, b.y, b.x), Vector3(x1, b.y, b.x), Vector3(x1, a.y, a.x), edge)
	if not caps:
		return
	var idx := Geometry2D.triangulate_polygon(pts)
	for k in range(0, idx.size(), 3):
		var a := pts[idx[k]]
		var b := pts[idx[k + 1]]
		var c := pts[idx[k + 2]]
		tri(Vector3(x1, c.y, c.x), Vector3(x1, b.y, b.x), Vector3(x1, a.y, a.x), side)
		tri(Vector3(x0, a.y, a.x), Vector3(x0, b.y, b.x), Vector3(x0, c.y, c.x), side)


## A top-view outline (points (x, z)) pushed up from y0 to y1.
func extrude_y(outline: PackedVector2Array, y0: float, y1: float, side: String, top := "", bottom := "") -> void:
	if top == "":
		top = side
	if bottom == "":
		bottom = side
	var pts := outline
	if _area(pts) > 0.0:
		pts = pts.duplicate()
		pts.reverse()
	var n := pts.size()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		quad(Vector3(b.x, y0, b.y), Vector3(b.x, y1, b.y), Vector3(a.x, y1, a.y), Vector3(a.x, y0, a.y), side)
	var idx := Geometry2D.triangulate_polygon(pts)
	for k in range(0, idx.size(), 3):
		var a := pts[idx[k]]
		var b := pts[idx[k + 1]]
		var c := pts[idx[k + 2]]
		tri(Vector3(a.x, y1, a.y), Vector3(c.x, y1, c.y), Vector3(b.x, y1, b.y), top)
		tri(Vector3(a.x, y0, a.y), Vector3(b.x, y0, b.y), Vector3(c.x, y0, c.y), bottom)


## A profile (points (x, y)) pushed back along z from z0 to z1 (front plates, shields).
func extrude_z(profile: PackedVector2Array, z0: float, z1: float, side: String, edge := "") -> void:
	if edge == "":
		edge = side
	var pts := profile
	if _area(pts) > 0.0:
		pts = pts.duplicate()
		pts.reverse()
	var n := pts.size()
	for i in n:
		var a := pts[i]
		var b := pts[(i + 1) % n]
		quad(Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(b.x, b.y, z0), Vector3(a.x, a.y, z0), edge)
	var idx := Geometry2D.triangulate_polygon(pts)
	for k in range(0, idx.size(), 3):
		var a := pts[idx[k]]
		var b := pts[idx[k + 1]]
		var c := pts[idx[k + 2]]
		tri(Vector3(c.x, c.y, z0), Vector3(b.x, b.y, z0), Vector3(a.x, a.y, z0), side)
		tri(Vector3(a.x, a.y, z1), Vector3(b.x, b.y, z1), Vector3(c.x, c.y, z1), side)


static func _area(p: PackedVector2Array) -> float:
	var a := 0.0
	for i in p.size():
		var q := p[(i + 1) % p.size()]
		a += p[i].x * q.y - q.x * p[i].y
	return a * 0.5


## A hull lofted through cross-sections along z. Each station is [z, PackedVector2Array of the
## RIGHT half of the section, (x, y), from the bottom centre round to the top centre]; the left
## half is mirrored. All stations need the same number of points. `colours`: one colour, or an
## Array with one colour per band (band k joins point k to k+1, mirrored on the left).
## The first and last stations are capped.
func loft(stations: Array, colours: Variant, cap_front := "", cap_back := "") -> void:
	var m: int = (stations[0][1] as PackedVector2Array).size()
	for s in range(stations.size() - 1):
		var z0: float = stations[s][0]
		var z1: float = stations[s + 1][0]
		var p0: PackedVector2Array = stations[s][1]
		var p1: PackedVector2Array = stations[s + 1][1]
		for k in m - 1:
			var col: String = colours if colours is String else colours[k]
			# right side (x > 0), outward normal points +x for a section going bottom -> top
			quad(Vector3(p0[k].x, p0[k].y, z0), Vector3(p0[k + 1].x, p0[k + 1].y, z0),
				Vector3(p1[k + 1].x, p1[k + 1].y, z1), Vector3(p1[k].x, p1[k].y, z1), col)
			# left side, mirrored
			quad(Vector3(-p0[k].x, p0[k].y, z0), Vector3(-p1[k].x, p1[k].y, z1),
				Vector3(-p1[k + 1].x, p1[k + 1].y, z1), Vector3(-p0[k + 1].x, p0[k + 1].y, z0), col)
	for end in [0, stations.size() - 1]:
		var col: String = cap_front if end == 0 else cap_back
		if col == "":
			col = colours if colours is String else colours[0]
		var z: float = stations[end][0]
		var p: PackedVector2Array = stations[end][1]
		var full := PackedVector2Array()
		for k in m:
			full.append(p[k])
		for k in range(m - 2, 0, -1):
			full.append(Vector2(-p[k].x, p[k].y))
		var idx := Geometry2D.triangulate_polygon(full)
		if idx.is_empty():
			continue
		for t in range(0, idx.size(), 3):
			var a := full[idx[t]]
			var b := full[idx[t + 1]]
			var c := full[idx[t + 2]]
			var va := Vector3(a.x, a.y, z)
			var vb := Vector3(b.x, b.y, z)
			var vc := Vector3(c.x, c.y, z)
			# the front cap faces -z, the back cap +z
			var n := (vb - va).cross(vc - va)
			if (n.z > 0.0) == (end == 0):
				tri(va, vc, vb, col)
			else:
				tri(va, vb, vc, col)


## A cylinder from `a` to `b`. `r1` at b (a cone when it differs from `r0`).
func cylinder(a: Vector3, b: Vector3, r0: float, segs: int, colour: String, r1 := -1.0, cap_colour := "", caps := true) -> void:
	if r1 < 0.0:
		r1 = r0
	if cap_colour == "":
		cap_colour = colour
	var axis := (b - a).normalized()
	var u := axis.cross(Vector3.UP if absf(axis.y) < 0.9 else Vector3.RIGHT).normalized()
	var v := axis.cross(u).normalized()
	for i in segs:
		var t0 := TAU * i / segs
		var t1 := TAU * (i + 1) / segs
		var d0 := u * cos(t0) + v * sin(t0)
		var d1 := u * cos(t1) + v * sin(t1)
		quad(a + d0 * r0, a + d1 * r0, b + d1 * r1, b + d0 * r1, colour)
		if caps:
			tri(b, b + d0 * r1, b + d1 * r1, cap_colour)
			if r0 > 0.0:
				tri(a, a + d1 * r0, a + d0 * r0, cap_colour)


## A road wheel centred at `c`, axle along x: tyre with chunky tread, sidewall, rim and hub.
## `outer`: +1 if the outside face looks to +x, -1 for -x.
func wheel(c: Vector3, radius: float, width: float, rim: float, hub_colour: String, segs := 16, tread := true, outer := 1.0) -> void:
	var hw := width * 0.5
	var n := segs * 2 if tread else segs
	var ring := func(r_out: float, i: int) -> Vector2:
		var t := TAU * i / n
		var r := r_out - (0.025 if tread and i % 2 == 1 else 0.0)
		return Vector2(cos(t) * r, sin(t) * r)
	for i in n:
		var p0: Vector2 = ring.call(radius, i)
		var p1: Vector2 = ring.call(radius, i + 1)
		# tread face
		quad(c + Vector3(hw, p0.y, p0.x), c + Vector3(hw, p1.y, p1.x), c + Vector3(-hw, p1.y, p1.x), c + Vector3(-hw, p0.y, p0.x), "rubber")
		# sidewalls, rounded in a little toward the rim
		for sx in [-1.0, 1.0]:
			var q0 := p0.normalized() * (rim + 0.02)
			var q1 := p1.normalized() * (rim + 0.02)
			var xo: float = sx * hw
			var xi: float = sx * (hw - 0.03)
			var a := c + Vector3(xo, p0.y * 0.96, p0.x * 0.96)
			var b := c + Vector3(xo, p1.y * 0.96, p1.x * 0.96)
			var e := c + Vector3(xi, q1.y, q1.x)
			var f := c + Vector3(xi, q0.y, q0.x)
			if sx > 0:
				quad(a, f, e, b, "rubber")
			else:
				quad(a, b, e, f, "rubber")
			# bevel from tread to sidewall
			var g := c + Vector3(sx * (hw - 0.0), p0.y, p0.x)
			var h := c + Vector3(sx * (hw - 0.0), p1.y, p1.x)
			if sx > 0:
				quad(g, a, b, h, "rubber")
			else:
				quad(g, h, b, a, "rubber")
	# rim disc and hub on both faces, the outer one dished out
	for sx in [-1.0, 1.0]:
		var face: float = sx * (hw - 0.03)
		var dish: float = sx * (hw + 0.01) if sx == outer else face
		cylinder(c + Vector3(face, 0, 0), c + Vector3(dish * 0.97, 0, 0), rim, 10, hub_colour, rim * 0.92)
		if sx == outer:
			cylinder(c + Vector3(dish * 0.97, 0, 0), c + Vector3(dish + sx * 0.05, 0, 0), rim * 0.42, 8, "steel", rim * 0.3)
			# wheel nuts
			for k in 6:
				var t := TAU * k / 6.0
				box(c + Vector3(dish + sx * 0.012, sin(t) * rim * 0.62, cos(t) * rim * 0.62), Vector3(0.03, 0.03, 0.03), "steel")


# --- output ---------------------------------------------------------------------------------
func is_empty() -> bool:
	return _verts[0].is_empty() and _verts[1].is_empty()


func to_mesh(matte: Material, glossy: Material) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	for s in 2:
		if _verts[s].is_empty():
			continue
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = _verts[s]
		arrays[Mesh.ARRAY_NORMAL] = _norms[s]
		arrays[Mesh.ARRAY_TEX_UV] = _uvs[s]
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		mesh.surface_set_material(mesh.get_surface_count() - 1, matte if s == 0 else glossy)
	return mesh
