class_name TailDebris
extends Node3D
## The tail once it has broken off: keeps the aircraft's speed, tumbles end over end and falls,
## smoking from the torn end, then lies where it lands. A simple point body: no physics server
## needed, and it costs nothing once it has come to rest.

const GRAVITY := 9.81
const LIFETIME := 120.0

var vel := Vector3.ZERO
var spin := Vector3.ZERO
var ground: Callable
var resting := false
var smoking := true
var corners := PackedVector3Array()   # points on it, in its own frame
var _flat := Vector3.UP               # its thinnest way through: what lies down does so on its flat side
var _t := 0.0
var _radius := 1.0
var _smoke: CPUParticles3D


## `pieces`: [mesh, materials, transform in the model frame, (box in the model frame)]; `model_xf`: where the model is;
## `cut`: z of the break (model frame).
func build(pieces: Array, model_xf: Transform3D, cut: float, v: Vector3, g: Callable) -> void:
	ground = g
	var box := AABB()
	var first := true
	for p: Array in pieces:
		var m: Mesh = p[0]
		# a split mesh keeps all its vertices: its own box covers only what it draws
		var b: AABB = p[3] if p.size() > 3 else (p[2] as Transform3D) * m.get_aabb()
		box = b if first else box.merge(b)
		first = false
	var centre := box.get_center()
	_radius = maxf(box.size.length() * 0.25, 0.6) if smoking else maxf(box.size[box.size.min_axis_index()], 0.08)
	_flat = Vector3.ZERO
	_flat[box.size.min_axis_index()] = 1.0
	global_transform = model_xf * Transform3D(Basis(), centre)
	for p: Array in pieces:
		var mi := MeshInstance3D.new()
		mi.mesh = p[0]
		var mats: Array = p[1]
		for i in mini(mats.size(), mi.mesh.get_surface_count()):
			mi.set_surface_override_material(i, mats[i])
		mi.transform = Transform3D(Basis(), -centre) * (p[2] as Transform3D)
		add_child(mi)
	vel = v + model_xf.basis * Vector3(randf_range(-2.0, 2.0), 1.5, 3.0)
	# torque from the main rotor and the shock of the break set it spinning
	spin = model_xf.basis * Vector3(randf_range(-1.5, -0.6), randf_range(-2.5, 2.5), randf_range(-1.0, 1.0))
	if smoking:
		_smoke = _smoke_at(Vector3(0, 0, cut - centre.z))


func _smoke_at(at: Vector3) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var m := QuadMesh.new()
	m.size = Vector2(1.2, 1.2)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = DamageFx._soft_dot()
	m.material = mat
	p.mesh = m
	p.amount = 24
	p.lifetime = 3.0
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 40.0
	p.gravity = Vector3(0, 1.2, 0)
	p.initial_velocity_min = 0.3
	p.initial_velocity_max = 1.2
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.8
	var g := Gradient.new()
	g.set_color(0, Color(0.25, 0.25, 0.25, 0.35))
	g.set_color(1, Color(0.4, 0.4, 0.4, 0.0))
	p.color_ramp = g
	p.position = at
	add_child(p)
	return p


func _physics_process(dt: float) -> void:
	_t += dt
	if _smoke and _t > 25.0:
		_smoke.emitting = false
	if _t > LIFETIME:
		queue_free()
		return
	if resting:
		return
	vel.y -= GRAVITY * dt
	vel *= 1.0 - 0.15 * dt                   # a tumbling boom has a lot of drag
	global_position += vel * dt
	global_basis = (Basis.from_euler(spin * dt) * global_basis).orthonormalized()
	var g := 0.0
	if ground.is_valid():
		g = float(ground.call(global_position))
	if global_position.y - _radius * 0.4 < g:
		global_position.y = g + _radius * 0.4
		if vel.length() < 2.5:
			resting = true
			if not smoking:
				_lie_down(g)
			return
		vel = Vector3(vel.x * 0.45, absf(vel.y) * 0.25, vel.z * 0.45)
		spin *= 0.4


## A door, a blade or a bit of skin comes to rest on its flat side.
func _lie_down(g: float) -> void:
	var up := Vector3.UP
	if ground.is_valid():
		var d := 0.7
		var p := global_position
		up = Vector3(float(ground.call(p - Vector3(d, 0, 0))) - float(ground.call(p + Vector3(d, 0, 0))), 2.0 * d,
			float(ground.call(p - Vector3(0, 0, d))) - float(ground.call(p + Vector3(0, 0, d)))).normalized()
	var f := (global_basis * _flat).normalized()
	if f.dot(up) < 0.0:
		f = -f
	if f.dot(up) < 0.9999:
		global_basis = Basis(Quaternion(f, up)) * global_basis
	var low := INF
	for c in corners:
		low = minf(low, (global_basis * c).y)
	global_position.y = g + (_radius * 0.5 if low == INF else -low)
