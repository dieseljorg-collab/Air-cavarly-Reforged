class_name MeshBatch
extends RefCounted
## Collects flat-shaded, vertex-coloured boxes, prisms and quads into one ArrayMesh, so a whole
## village or base is one draw call on the phone.

var verts := PackedVector3Array()
var norms := PackedVector3Array()
var cols := PackedColorArray()
## Winter: what faces up is covered in snow. Turn it off for what is swept, painted or fresh.
var snow := Winter.on


func is_empty() -> bool:
	return verts.is_empty()


func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var nrm := (b - a).cross(c - a).normalized()
	if snow and nrm.y > 0.42:
		col = Color(col.lerp(Winter.COLOUR, smoothstep(0.42, 0.62, nrm.y)), col.a)
	# Godot front faces are clockwise seen from the front: emit a, c, b for counter-clockwise input
	verts.append_array([a, c, b])
	norms.append_array([nrm, nrm, nrm])
	cols.append_array([col, col, col])


## Quad with corners in counter-clockwise order seen from its front.
func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	tri(a, b, c, col)
	tri(a, c, d, col)


## Axis-aligned box standing on `foot` (centre of its base). `bottom` = false skips the base.
func box(foot: Vector3, size: Vector3, col: Color, top_col: Color = Color(0, 0, 0, 0), bottom := false) -> void:
	var h := size * 0.5
	var c := foot + Vector3(0, h.y, 0)
	var tc := col if top_col.a == 0.0 else top_col
	var p := [
		c + Vector3(-h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, -h.z), c + Vector3(h.x, -h.y, h.z), c + Vector3(-h.x, -h.y, h.z),
		c + Vector3(-h.x, h.y, -h.z), c + Vector3(h.x, h.y, -h.z), c + Vector3(h.x, h.y, h.z), c + Vector3(-h.x, h.y, h.z),
	]
	quad(p[4], p[7], p[6], p[5], tc)               # top
	quad(p[3], p[2], p[6], p[7], col.darkened(0.04))   # +z
	quad(p[1], p[0], p[4], p[5], col.darkened(0.12))   # -z
	quad(p[2], p[1], p[5], p[6], col.darkened(0.02))   # +x
	quad(p[0], p[3], p[7], p[4], col.darkened(0.16))   # -x
	if bottom:
		quad(p[0], p[1], p[2], p[3], col.darkened(0.3))


## Box turned by `yaw` radians about its foot.
func box_rotated(foot: Vector3, size: Vector3, yaw: float, col: Color) -> void:
	var start := verts.size()
	box(Vector3.ZERO, size, col)
	var b := Basis(Vector3.UP, yaw)
	for i in range(start, verts.size()):
		verts[i] = b * verts[i] + foot
		norms[i] = b * norms[i]


## A ridge tent or pitched roof: triangular prism along x, `size` is the bounding box.
func prism(foot: Vector3, size: Vector3, col: Color, end_col: Color) -> void:
	var h := size * 0.5
	var a := foot + Vector3(-h.x, 0, -h.z)
	var b := foot + Vector3(h.x, 0, -h.z)
	var c := foot + Vector3(h.x, 0, h.z)
	var d := foot + Vector3(-h.x, 0, h.z)
	var r0 := foot + Vector3(-h.x, size.y, 0)
	var r1 := foot + Vector3(h.x, size.y, 0)
	quad(d, c, r1, r0, col)                 # south slope
	quad(b, a, r0, r1, col.darkened(0.15))  # north slope
	tri(a, d, r0, end_col)
	tri(c, b, r1, end_col.darkened(0.1))


## A cylinder approximated with `sides` faces (tanks, towers, pillars).
func cylinder(foot: Vector3, radius: float, height: float, sides: int, col: Color) -> void:
	for i in sides:
		var a0 := TAU * i / sides
		var a1 := TAU * (i + 1) / sides
		var p0 := foot + Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 := foot + Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		quad(p1, p0, p0 + Vector3(0, height, 0), p1 + Vector3(0, height, 0), col.darkened(0.12 * (0.5 + 0.5 * sin(a0))))
		tri(foot + Vector3(0, height, 0), p1 + Vector3(0, height, 0), p0 + Vector3(0, height, 0), col.lightened(0.05))


## A cone (or a frustum with `top_radius` > 0) with `sides` faces, no base.
func cone(foot: Vector3, radius: float, height: float, sides: int, col: Color, top_radius := 0.0, phase := 0.0) -> void:
	var top := foot + Vector3(0, height, 0)
	for i in sides:
		var a0 := TAU * i / sides + phase
		var a1 := TAU * (i + 1) / sides + phase
		var p0 := foot + Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 := foot + Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		var shade := col.darkened(0.18 * (0.5 - 0.5 * cos(a0 + 0.8)))
		if top_radius <= 0.0:
			tri(p1, p0, top, shade)
		else:
			var q0 := top + Vector3(cos(a0) * top_radius, 0, sin(a0) * top_radius)
			var q1 := top + Vector3(cos(a1) * top_radius, 0, sin(a1) * top_radius)
			quad(p1, p0, q0, q1, shade)


## A rough ball: two cones base to base, with the middle ring at `mid` of the height.
func blob(foot: Vector3, radius: float, height: float, sides: int, col: Color, mid := 0.45, phase := 0.0) -> void:
	var ring := foot + Vector3(0, height * mid, 0)
	var top := foot + Vector3(0, height, 0)
	for i in sides:
		var a0 := TAU * i / sides + phase
		var a1 := TAU * (i + 1) / sides + phase
		var p0 := ring + Vector3(cos(a0) * radius, 0, sin(a0) * radius)
		var p1 := ring + Vector3(cos(a1) * radius, 0, sin(a1) * radius)
		var shade := col.darkened(0.15 * (0.5 - 0.5 * cos(a0 + 0.8)))
		tri(p1, p0, top, shade.lightened(0.06))
		tri(p0, p1, foot, shade.darkened(0.12))


func commit(mat: Material) -> ArrayMesh:
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	if not verts.is_empty():
		m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		m.surface_set_material(0, mat)
	return m


static func vertex_color_material(rough := 0.95, two_sided := false) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = rough
	if two_sided:
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m
