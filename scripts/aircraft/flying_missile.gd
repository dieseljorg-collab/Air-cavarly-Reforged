class_name FlyingMissile
## A missile in the air, drawn with the very one that hung on the rail: same paint, same fins, its motor's flame behind.

const FLAME := Color(1.0, 0.8, 0.45)

static var _hot: StandardMaterial3D


## A copy of `rail` (nose along its own -Z) in a node whose nose is +Y, as HeliMissiles and EnemyMissiles turn theirs.
## The flame is the node "Flame".
static func of(rail: Node3D) -> Node3D:
	var out := Node3D.new()
	var body := rail.duplicate(0) as Node3D
	body.visible = true
	body.transform = Transform3D(Basis(Vector3.RIGHT, PI * 0.5).scaled_local(rail.global_basis.get_scale()), Vector3.ZERO)
	out.add_child(body)
	var box := AABB()
	for mi: MeshInstance3D in _meshes(body):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var b := _in(body, mi) * mi.get_aabb()
		box = b if box.size == Vector3.ZERO else box.merge(b)
	out.add_child(flame(0.075, 1.5, -box.end.z + 0.05))
	return out


static func _meshes(n: Node) -> Array:
	return ([n] if n is MeshInstance3D else []) + n.find_children("*", "MeshInstance3D", true, false)


static func _in(top: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	while n != top:
		t = n.transform * t
		n = n.get_parent() as Node3D
	return t


## A tongue of fire, wide at `y` and drawn out below it.
static func flame(r: float, length: float, y: float) -> MeshInstance3D:
	if _hot == null:
		_hot = StandardMaterial3D.new()
		_hot.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_hot.albedo_color = FLAME
		_hot.emission_enabled = true
		_hot.emission = Color(1.0, 0.68, 0.32)
		_hot.emission_energy_multiplier = 10.0
	var m := CylinderMesh.new()
	m.top_radius = r
	m.bottom_radius = 0.01
	m.height = length
	m.radial_segments = 8
	m.rings = 1
	m.cap_bottom = false
	m.material = _hot
	var mi := MeshInstance3D.new()
	mi.name = "Flame"
	mi.mesh = m
	mi.position.y = y - length * 0.5
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var light := Fx.light_node(r * 34.0, Color(1.0, 0.78, 0.5), 1.2)
	light.position.y = length * 0.4
	mi.add_child(light)
	return mi
