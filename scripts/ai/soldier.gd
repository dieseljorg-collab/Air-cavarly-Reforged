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
var _weapon: Node3D              # WeaponModels node, held at the shoulder
var _round: Node3D               # the RPG-7's PG-7V, hidden while reloading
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
	# what marks out each role (besides the weapon)
	match brain.role:
		"rpg":
			_box(_body, Vector3(0.36, 0.4, 0.2), Vector3(0, 0.35, 0.22), _mat(t + "g", gear))           # rocket pack
			for i in 2:                                                                               # spare rounds
				var spare := _box(_body, Vector3(0.09, 0.09, 0.45), Vector3(-0.1 + 0.2 * i, 0.6, 0.26),
						_mat("tube", Color(0.3, 0.32, 0.22)) if friendly else _mat("warhead", Color(0.3, 0.34, 0.2)))
				spare.rotation_degrees.x = 75.0
		"sniper":
			hel.scale = Vector3(1.25, 0.55, 1.25)                                                     # boonie hat
		"medic":
			_box(_body, Vector3(0.38, 0.38, 0.2), Vector3(0, 0.36, 0.22), _mat("medpack", Color(0.4, 0.4, 0.33)))
			_box(_body, Vector3(0.18, 0.06, 0.02), Vector3(0, 0.4, 0.33), _mat("cross", Color(0.85, 0.1, 0.1)))
			_box(_body, Vector3(0.06, 0.18, 0.02), Vector3(0, 0.4, 0.33), _mat("cross", Color(0.85, 0.1, 0.1)))
			_box(_body, Vector3(0.12, 0.1, 0.12), Vector3(-0.26, 0.48, 0), _mat("armband", Color(0.92, 0.92, 0.9)))
	# the weapon (WeaponModels), its stock in the right shoulder (launchers on top of it), and the
	# arms reaching from the shoulders to the grip and the support hand
	_flash = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.09
	fm.height = 0.18
	_flash.mesh = fm
	_flash.material_override = _mat("flash", Color(1.0, 0.8, 0.35), true)
	_flash.visible = false
	var arm := _mat(t + "u", uniform)
	var shoulder_r := Vector3(0.15, 0.52, -0.1)
	var shoulder_l := Vector3(-0.17, 0.52, -0.06)
	_weapon = WeaponModels.make(brain.role, brain.team)
	if _weapon:
		var launcher := brain.role == "rpg"
		var rest := Vector3(0.17, 0.62, 0.0) if launcher else Vector3(0.12, 0.5, -0.14)
		_weapon.position = rest - WeaponModels.marker_position(WeaponModels.weapon_for(brain.role, brain.team), "Stock")
		_body.add_child(_weapon)
		_weapon.get_node("Muzzle").add_child(_flash)
		_round = _weapon.get_node_or_null("Mesh/Round")
		_limb(_body, shoulder_r, _weapon.position + Vector3(0, -0.03, 0.03), arm)
		_limb(_body, shoulder_l, _weapon.position + (_weapon.get_node("SupportHand") as Node3D).position, arm)
	else:
		_box(_body, Vector3(0.06, 0.1, 0.8), Vector3(0.14, 0.45, -0.35), _mat("rifle", Color(0.1, 0.1, 0.1)))
		_box(_body, Vector3(0.1, 0.1, 0.4), Vector3(0.2, 0.42, -0.05), arm)
		_box(_body, Vector3(0.1, 0.1, 0.4), Vector3(-0.06, 0.42, -0.25), arm)
		_flash.position = Vector3(0.14, 0.45, -0.82)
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
	if _weapon:
		# a rifle is a few pixels past this; skip it before the soldier himself
		for g in _weapon.find_children("*", "GeometryInstance3D", true, false):
			if g != _flash:
				(g as GeometryInstance3D).visibility_range_end = WEAPON_DRAW_RANGE


## Too small to see past this, so skip drawing it (saves draw calls with many soldiers out).
const DRAW_RANGE := 650.0
const WEAPON_DRAW_RANGE := 300.0


func _limit_range(n: Node) -> void:
	for c in n.get_children():
		if c is GeometryInstance3D:
			(c as GeometryInstance3D).visibility_range_end = DRAW_RANGE
			if c != _marker:
				(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
		_limit_range(c)


## A box from `a` to `b` (an arm), in `parent`'s frame.
func _limb(parent: Node3D, a: Vector3, b: Vector3, mat: Material) -> MeshInstance3D:
	var mi := _box(parent, Vector3(0.09, 0.09, a.distance_to(b)), (a + b) * 0.5, mat)
	mi.basis = Basis.looking_at(b - a, Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.FORWARD)
	return mi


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
	if _round:
		_round.visible = brain.mag > 0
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
