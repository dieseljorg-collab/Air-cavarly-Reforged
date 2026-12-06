class_name Soldier
extends Node3D
## Draws one SoldierBrain as a blocky placeholder figure: standing, crouched, seated in the
## cabin, running or dead, with a muzzle flash and (for friendlies) a marker over the head so
## they are easy to spot from the air. All decisions live in SoldierBrain.

var brain: SoldierBrain

var _body: Node3D                # everything above the hips; lowered when crouched
var _legs: MeshInstance3D
var _flash: MeshInstance3D
var _marker: MeshInstance3D
var _bob := 0.0
var _crouch := 0.0               # 0 standing .. 1 crouched, smoothed
var _dead_t := 0.0

static var _mats := {}


static func _mat(key: String, col: Color, emissive := false) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		if emissive:
			m.emission_enabled = true
			m.emission = col
			m.emission_energy_multiplier = 3.0
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats[key] = m
	return _mats[key]


func _init(b: SoldierBrain) -> void:
	brain = b
	name = "%s_%d" % ["Friendly" if b.team == SoldierBrain.FRIENDLY else "Enemy", b.id]


func _ready() -> void:
	var friendly := brain.team == SoldierBrain.FRIENDLY
	var uniform := Color(0.44, 0.43, 0.3) if friendly else Color(0.32, 0.27, 0.22)
	var gear := Color(0.3, 0.32, 0.22) if friendly else Color(0.18, 0.16, 0.14)
	var helmet := Color(0.36, 0.36, 0.26) if friendly else Color(0.45, 0.12, 0.1)
	var t := "f" if friendly else "e"

	_legs = _box(self, Vector3(0.34, 0.85, 0.22), Vector3(0, 0.43, 0), _mat(t + "u", uniform))
	_body = Node3D.new()
	_body.position.y = 0.85
	add_child(_body)
	_box(_body, Vector3(0.46, 0.6, 0.26), Vector3(0, 0.3, 0), _mat(t + "u", uniform))          # torso
	_box(_body, Vector3(0.5, 0.36, 0.32), Vector3(0, 0.36, 0), _mat(t + "g", gear))            # vest
	var head := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.12
	sm.height = 0.24
	head.mesh = sm
	head.material_override = _mat("skin", Color(0.72, 0.56, 0.44))
	head.position = Vector3(0, 0.74, 0)
	_body.add_child(head)
	var hel := MeshInstance3D.new()
	var hm := SphereMesh.new()
	hm.radius = 0.15
	hm.height = 0.18
	hm.is_hemisphere = true
	hel.mesh = hm
	hel.material_override = _mat(t + "h", helmet)
	hel.position = Vector3(0, 0.77, 0)
	_body.add_child(hel)
	# the weapon, held at the shoulder pointing forward (-Z), and what marks out each role
	var black := _mat("rifle", Color(0.1, 0.1, 0.1))
	var flash_z := -0.82
	match brain.role:
		"machine_gunner":
			_box(_body, Vector3(0.1, 0.14, 1.05), Vector3(0.14, 0.42, -0.42), black)
			_box(_body, Vector3(0.16, 0.14, 0.18), Vector3(0.14, 0.32, -0.22), _mat("ammo", Color(0.28, 0.3, 0.2)))   # ammo box
			flash_z = -0.98
		"rpg":
			_box(_body, Vector3(0.06, 0.1, 0.7), Vector3(0.14, 0.45, -0.3), black)
			var tube := _box(_body, Vector3(0.11, 0.11, 1.1), Vector3(-0.12, 0.62, -0.05), _mat("tube", Color(0.3, 0.34, 0.22)))
			_box(tube, Vector3(0.2, 0.2, 0.3), Vector3(0, 0, -0.6), _mat("warhead", Color(0.25, 0.27, 0.2)))
			_box(_body, Vector3(0.36, 0.4, 0.2), Vector3(0, 0.35, 0.22), _mat(t + "g", gear))           # rocket pack
		"sniper":
			_box(_body, Vector3(0.05, 0.09, 1.15), Vector3(0.14, 0.45, -0.5), black)
			_box(_body, Vector3(0.06, 0.07, 0.3), Vector3(0.14, 0.53, -0.35), black)                    # scope
			hel.scale = Vector3(1.25, 0.55, 1.25)                                                     # boonie hat
			flash_z = -1.1
		"medic":
			_box(_body, Vector3(0.06, 0.1, 0.75), Vector3(0.14, 0.45, -0.33), black)
			_box(_body, Vector3(0.38, 0.38, 0.2), Vector3(0, 0.36, 0.22), _mat("medpack", Color(0.4, 0.4, 0.33)))
			_box(_body, Vector3(0.18, 0.06, 0.02), Vector3(0, 0.4, 0.33), _mat("cross", Color(0.85, 0.1, 0.1)))
			_box(_body, Vector3(0.06, 0.18, 0.02), Vector3(0, 0.4, 0.33), _mat("cross", Color(0.85, 0.1, 0.1)))
			_box(_body, Vector3(0.12, 0.1, 0.12), Vector3(-0.26, 0.48, 0), _mat("armband", Color(0.92, 0.92, 0.9)))
		_:
			_box(_body, Vector3(0.06, 0.1, 0.8), Vector3(0.14, 0.45, -0.35), black)
	_box(_body, Vector3(0.1, 0.1, 0.4), Vector3(0.2, 0.42, -0.05), _mat(t + "u", uniform))   # arm
	_box(_body, Vector3(0.1, 0.1, 0.4), Vector3(-0.06, 0.42, -0.25), _mat(t + "u", uniform)) # arm

	_flash = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.09
	fm.height = 0.18
	_flash.mesh = fm
	_flash.material_override = _mat("flash", Color(1.0, 0.8, 0.35), true)
	_flash.position = Vector3(0.14, 0.45, flash_z)
	_flash.visible = false
	_body.add_child(_flash)

	if friendly:
		_marker = MeshInstance3D.new()
		var q := PrismMesh.new()
		q.size = Vector3(0.35, 0.3, 0.05)
		_marker.mesh = q
		_marker.material_override = _mat("marker", Color(0.3, 1.0, 0.4), true)
		_marker.rotation_degrees.z = 180.0
		_marker.position.y = 2.4
		add_child(_marker)
	_limit_range(self)


## Too small to see past this, so skip drawing it (saves draw calls with many soldiers out).
const DRAW_RANGE := 650.0


func _limit_range(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).visibility_range_end = DRAW_RANGE
			if c != _marker:
				(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_limit_range(c)


func _box(parent: Node3D, size: Vector3, at: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	parent.add_child(mi)
	return mi


## Called every frame by the battlefield. `seat` is the cabin seat transform while riding.
func sync(dt: float, seat: Transform3D, riding: bool) -> void:
	if riding:
		_dead_t = 0.0
		global_transform = seat
		_crouch = 1.0
		_pose(1.0, true)
		_flash.visible = false
		if _marker:
			_marker.visible = false
		return
	if brain.state == SoldierBrain.State.WOUNDED:
		_flash.visible = false
		if _marker:
			_marker.visible = true
			_marker.material_override = _mat("marker_hurt", Color(1.0, 0.25, 0.2), true)
			_marker.rotate_y(dt * 4.0)
		if brain.carried_by:
			# over the carrier's shoulder
			_dead_t = 1.0
			var b := Basis(Vector3.UP, brain.facing) * Basis(Vector3.FORWARD, PI * 0.5)
			global_transform = Transform3D(b, brain.pos + Vector3(0, 1.45, 0) + Basis(Vector3.UP, brain.facing) * Vector3(0.5, 0, 0))
		else:
			_dead_t = minf(1.0, _dead_t + dt * 2.5)
			global_transform = Transform3D(Basis(Vector3.UP, brain.facing) * Basis(Vector3.FORWARD, -PI * 0.5 * _dead_t), brain.pos + Vector3(0, 0.15 * _dead_t, 0))
		_pose(0.0, false)
		return
	if _marker and brain.alive():
		_marker.material_override = _mat("marker", Color(0.3, 1.0, 0.4), true)
	if not brain.alive():
		_dead_t = minf(1.0, _dead_t + dt * 2.5)
		global_transform = Transform3D(Basis(Vector3.UP, brain.facing) * Basis(Vector3.RIGHT, -PI * 0.5 * _dead_t), brain.pos + Vector3(0, 0.15 * _dead_t, 0))
		_flash.visible = false
		if _marker:
			_marker.visible = false
		return
	_crouch = move_toward(_crouch, 1.0 if brain.crouched else 0.0, dt * 5.0)
	if brain.moving:
		_bob += dt * 11.0
	var y := absf(sin(_bob)) * 0.06 if brain.moving else 0.0
	global_transform = Transform3D(Basis(Vector3.UP, brain.facing), brain.pos + Vector3(0, y, 0))
	_pose(_crouch, false)
	_flash.visible = brain.firing
	if _marker:
		_marker.visible = true
		_marker.rotate_y(dt * 2.0)


func _pose(c: float, seated: bool) -> void:
	if seated:
		_legs.scale = Vector3(1, 0.5, 1)
		_legs.position = Vector3(0, 0.2, -0.15)
		_body.position.y = 0.42
		return
	_legs.scale = Vector3(1, 1.0 - 0.45 * c, 1)
	_legs.position = Vector3(0, 0.43 * (1.0 - 0.45 * c), 0)
	_body.position.y = 0.85 - 0.45 * c
