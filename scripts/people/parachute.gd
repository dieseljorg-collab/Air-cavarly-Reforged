class_name Parachute
extends Node3D
## Draws the canopy of a ParachuteFall: streaming out of its pack, filling, full, and sinking on the ground, where it stays
## lying for LIES seconds. Add one to the scene for each man, call show_fall() every frame and touch_down() once he lands.
##
## looks: "t10" the round one of the paratroopers, "mc1" the steerable one, "pilot" orange, white, green and tan.

const MODEL := "res://models/parachute.glb"
const FAR := 90.0                     # m: farther away a canopy of 550 triangles does
const COLLAPSE := 3.2                 # s from landing until the cloth lies still
const LIES := 90.0                    # s it stays
const DYE := {"t10": Color(0.33, 0.38, 0.26), "mc1": Color(0.24, 0.30, 0.17), "pilot": Color.WHITE}

static var _meshes := {}              # name: [blending mesh, {shape: plain mesh}]
static var _mats := {}

var look := "t10"
var lying := -1.0                     # s since touchdown, -1 in the air

var _near: MeshInstance3D
var _far: MeshInstance3D
var _shape := ""
var _ground := Transform3D.IDENTITY
var _from := Transform3D.IDENTITY


func _init(p_look := "t10") -> void:
	look = p_look
	top_level = true
	_near = _part("MC1" if look == "mc1" else "T10")
	_far = _part("T10_Far")
	_near.visibility_range_end = FAR
	_far.visibility_range_begin = FAR
	_far.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func _part(id: String) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = id
	m.rotation.y = PI                     # the model looks along +Z
	m.set_meta(&"id", id)
	m.mesh = _mesh(id)[0]
	for i in 3:
		m.set_surface_override_material(i, _material(look, i, false))
	add_child(m)
	return m


## Put the canopy where the fall has it. Its lines end at the man's shoulders.
func show_fall(f: ParachuteFall) -> void:
	if lying >= 0.0:
		return
	visible = f.stage >= ParachuteFall.STREAM
	if not visible:
		return
	global_transform = Transform3D(f.hang_basis(), f.pos)
	match f.stage:
		ParachuteFall.STREAM:
			# comes out of the pack: a short bundle that grows to its full length
			global_basis = global_basis.scaled_local(Vector3(0.6 + 0.4 * f.stream, maxf(f.stream, 0.06), 0.6 + 0.4 * f.stream))
			_blend({"Stream": 1.0})
		ParachuteFall.FILL:
			# the top fills first, then the skirt opens; a full canopy breathes once before it is steady
			var squid := smoothstep(0.0, 0.42, f.fill)
			var full := smoothstep(0.35, 1.0, f.fill)
			_blend({"Stream": 1.0 - squid, "Squid": squid * (1.0 - full)})
		_:
			var breath := 0.07 * exp(-f.age * 1.3) * sin(f.age * 7.0)
			if f.age < 3.0:
				_blend({"Squid": maxf(-breath, 0.0) * 2.0})
				_near.scale = Vector3(1.0 + maxf(breath, 0.0), 1.0, 1.0 + maxf(breath, 0.0))
				_far.scale = _near.scale
			else:
				_plain("Basis")


## He has landed at `at` (on the ground): the canopy blows over down the wind and sinks together.
func touch_down(at: Vector3, wind := Vector3.ZERO, normal := Vector3.UP) -> void:
	if lying >= 0.0:
		return
	lying = 0.0
	visible = true
	_from = global_transform
	var away := Vector3(wind.x, 0.0, wind.z)
	if away.length() < 0.5:
		away = _from.basis.z                 # straight down: behind him
	away = (away - normal * away.dot(normal)).normalized()
	# the fallen shape lies behind the jumper, along the model's -Z and so along this node's +Z
	_ground = Transform3D(Basis(normal.cross(away).normalized(), normal, away), at)
	_near.scale = Vector3.ONE
	_far.scale = Vector3.ONE


func _process(delta: float) -> void:
	if lying < 0.0:
		return
	lying += delta
	sink_to(lying)
	if lying > LIES:
		queue_free()


## The canopy `t` seconds after the landing.
func sink_to(t: float) -> void:
	if t >= COLLAPSE:
		global_transform = _ground
		_plain("Down")
		if lying > COLLAPSE + 1.0 and lying < LIES - 1.0:
			lying = maxf(lying, COLLAPSE + 1.0)
		return
	var k := t / COLLAPSE
	var fall := k * k * (3.0 - 2.0 * k)
	var at := _from.origin.lerp(_ground.origin, smoothstep(0.0, 0.5, k))
	var q := _from.basis.orthonormalized().get_rotation_quaternion()
	global_transform = Transform3D(Basis(q.slerp(_ground.basis.get_rotation_quaternion(), smoothstep(0.0, 0.7, k))), at)
	_blend({"Down": fall})


func _blend(weights: Dictionary) -> void:
	for m: MeshInstance3D in [_near, _far]:
		if _shape != "blend":
			m.mesh = _mesh(m.get_meta(&"id"))[0]
			for i in 3:
				m.set_surface_override_material(i, _material(look, i, true))
		for i in m.mesh.get_blend_shape_count():
			m.set_blend_shape_value(i, weights.get(String(m.mesh.get_blend_shape_name(i)), 0.0))
	_shape = "blend"


## A canopy that does not change its shape is an ordinary mesh: cheap, also by the dozen.
func _plain(shape: String) -> void:
	if _shape == shape:
		return
	_shape = shape
	for m: MeshInstance3D in [_near, _far]:
		m.scale = Vector3.ONE
		m.mesh = _still(m.get_meta(&"id"), shape)
		for i in 3:
			m.set_surface_override_material(i, _material(look, i, false))


static func _mesh(id: String) -> Array:
	if not _meshes.has(id):
		var scene: Node = (load(MODEL) as PackedScene).instantiate()
		for m: MeshInstance3D in scene.find_children("*", "MeshInstance3D", true, false):
			_meshes[String(m.name)] = [m.mesh, {}]
		scene.free()
	return _meshes[id]


static func _still(id: String, shape: String) -> Mesh:
	if shape == "Down":
		return _mesh(id + "_Down")[0]
	var held: Dictionary = _mesh(id)[1]
	if not held.has(shape):
		var src: ArrayMesh = _mesh(id)[0]
		var out := ArrayMesh.new()
		for s in src.get_surface_count():
			out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, src.surface_get_arrays(s))
		held[shape] = out
	return held[shape]


static func _material(p_look: String, part: int, loose: bool) -> Material:
	var id := "%s %d %s" % [p_look, part, loose]
	if _mats.has(id):
		return _mats[id]
	if part == 0:
		var c := ShaderMaterial.new()
		c.shader = load("res://scripts/people/canopy.gdshader")
		c.set_shader_parameter(&"cloth", load("res://textures/para/cloth.png"))
		c.set_shader_parameter(&"dye", DYE[p_look])
		c.set_shader_parameter(&"quarters", p_look == "pilot")
		c.set_shader_parameter(&"flutter", 0.16 if loose else 0.03)
		_mats[id] = c
	else:
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.45, 0.47, 0.34) if part == 1 else Color(0.13, 0.15, 0.09)
		m.roughness = 0.9
		m.cull_mode = BaseMaterial3D.CULL_DISABLED
		_mats[id] = m
	return _mats[id]
