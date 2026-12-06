class_name VehicleView
extends Node3D
## Draws a VehicleBrain as a blocky placeholder: a tan gun truck with a roof turret, or a white
## pickup technical with a machine gun on a post in the bed. Wheels turn, the body follows the
## slope, the gun follows the gunner, and a destroyed vehicle turns into a black wreck.

var v: VehicleBrain
var _gun: Node3D                 # turns with the gunner
var _wheels: Array[MeshInstance3D] = []
var _meshes: Array[MeshInstance3D] = []
var _wheel_angle := 0.0
var _wrecked := false
var _flash: MeshInstance3D

static var _mats := {}


static func _mat(key: String, col: Color, emissive := false) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		if emissive:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats[key] = m
	return _mats[key]


func _init(p_v: VehicleBrain) -> void:
	v = p_v
	name = "%s_%d" % [v.kind, v.id]


func _ready() -> void:
	var truck := v.kind == "gun_truck"
	var paint := _mat("tan", Color(0.6, 0.54, 0.4)) if truck else _mat("white", Color(0.82, 0.8, 0.74))
	var dark := _mat("dark", Color(0.12, 0.12, 0.12))
	var glass := _mat("glass", Color(0.2, 0.25, 0.3))
	var L := float(v.stat("length"))
	var W := float(v.stat("width"))
	if truck:
		_box(Vector3(W, 0.9, L), Vector3(0, 0.95, 0), paint)                 # hull
		_box(Vector3(W * 0.96, 0.75, L * 0.5), Vector3(0, 1.75, 0.1), paint)  # cabin
		_box(Vector3(W * 0.9, 0.35, 0.05), Vector3(0, 1.8, -L * 0.15 - 0.01), glass)   # windscreen
		_box(Vector3(W * 0.9, 0.2, L * 0.3), Vector3(0, 1.45, -L * 0.33), paint)       # bonnet
	else:
		_box(Vector3(W, 0.7, L), Vector3(0, 0.85, 0), paint)                 # body
		_box(Vector3(W * 0.95, 0.75, 1.5), Vector3(0, 1.55, -L * 0.15), paint)       # cab
		_box(Vector3(W * 0.9, 0.4, 0.05), Vector3(0, 1.6, -L * 0.15 - 0.76), glass)   # windscreen
		_box(Vector3(0.08, 1.0, 0.08), Vector3(0, 1.3, 1.4), dark)           # gun post
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var w := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.45
			cm.bottom_radius = 0.45
			cm.height = 0.35
			cm.radial_segments = 10
			w.mesh = cm
			w.material_override = dark
			w.position = Vector3(sx * (W * 0.5 - 0.05), 0.45, sz * L * 0.32)
			w.rotation.z = PI * 0.5
			add_child(w)
			_wheels.append(w)
	# the gun: turret ring and shield on the truck, a bare gun on the technical
	_gun = Node3D.new()
	# same spot as VehicleBrain.seat_point(GUNNER), in the vehicle's frame
	_gun.position = Vector3(0, float(v.stat("gun_height")) + 0.05, 0.3 if truck else 1.4)
	add_child(_gun)
	if truck:
		_box(Vector3(1.1, 0.12, 1.1), Vector3(0, 0, 0), paint, _gun)          # ring
		_box(Vector3(1.0, 0.6, 0.06), Vector3(0, 0.45, -0.55), paint, _gun)   # shield
	_box(Vector3(0.12, 0.14, 1.2), Vector3(0, 0.75 if truck else 0.35, -0.6), dark, _gun)
	_flash = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.15
	fm.height = 0.3
	_flash.mesh = fm
	_flash.material_override = _mat("vflash", Color(1.0, 0.8, 0.35), true)
	_flash.position = Vector3(0, 0.75 if truck else 0.35, -1.3)
	_flash.visible = false
	_gun.add_child(_flash)


func _box(size: Vector3, at: Vector3, mat: Material, parent: Node3D = null) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	(parent if parent else self).add_child(mi)
	_meshes.append(mi)
	return mi


func sync(dt: float) -> void:
	# sit on the slope: pitch and roll from the ground under the wheels
	var f := v.forward()
	var r := v.right()
	var L := float(v.stat("length")) * 0.35
	var W := float(v.stat("width")) * 0.45
	var front := CombatMath.ground_y(v.pos.x + f.x * L, v.pos.z + f.z * L)
	var back := CombatMath.ground_y(v.pos.x - f.x * L, v.pos.z - f.z * L)
	var left := CombatMath.ground_y(v.pos.x - r.x * W, v.pos.z - r.z * W)
	var rt := CombatMath.ground_y(v.pos.x + r.x * W, v.pos.z + r.z * W)
	var pitch := atan2(front - back, L * 2.0)
	var roll := atan2(left - rt, W * 2.0)
	global_transform = Transform3D(Basis(Vector3.UP, v.heading) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll), v.pos)
	_wheel_angle += v.speed * dt / 0.45
	for w in _wheels:
		w.rotation.x = _wheel_angle
	var g := v.gunner()
	if g and g.state == SoldierBrain.State.IN_VEHICLE:
		_gun.rotation.y = lerp_angle(_gun.rotation.y, wrapf(g.facing - v.heading, -PI, PI), 1.0 - exp(-dt * 8.0))
		_flash.visible = g.firing
	else:
		_flash.visible = false
	if v.destroyed and not _wrecked:
		_wrecked = true
		var wreck := _mat("wreck", Color(0.08, 0.07, 0.06))
		for m in _meshes:
			m.material_override = wreck
		for w in _wheels:
			w.visible = false
		position.y -= 0.3
