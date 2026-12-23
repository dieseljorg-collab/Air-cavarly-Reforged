class_name TankView
extends VehicleView
## Draws the player's M1A1 (TankBrain): hull on its slope, turret, gun with recoil, the
## commander's .50 on its cupola, road wheels and running tracks.
##
## The turret basket (m1a1_interior.glb: seats, breech, gunner's and commander's stations) is
## loaded the first time the player gets in and drawn only while he is inside, lit by its own dome
## light, so the outside view costs nothing for it.

const INTERIOR := "res://models/vehicles/m1a1_interior.glb"
const RECOIL := 0.33                 # m the gun runs back
const TRACK_V := 0.58                # texture lengths per metre of track
## The commander's screen: middle (from the turret ring) and size.
const SCREEN_AT := Vector3(0.80, 0.605, 0.086)
const SCREEN_SIZE := Vector2(0.27, 0.20)

var tank: TankBrain
var _cupola: Node3D
var _m2: Node3D
var _breech: Node3D
var _inside: Node3D
var _screen: MeshInstance3D
var _tracks: Array[StandardMaterial3D] = []
var _dust: Array[CPUParticles3D] = []
var _gun_at := Vector3.ZERO
var _breech_at := Vector3.ZERO


func _init(p_v: VehicleBrain) -> void:
	super(p_v)
	tank = p_v as TankBrain


func _ready() -> void:
	super()
	_cupola = _model.find_child("Cupola", true, false) as Node3D
	_m2 = _model.find_child("M2", true, false) as Node3D
	if _gun:
		_gun_at = _gun.position
	for n in ["Track_L", "Track_R"]:
		var t := _model.find_child(n, true, false) as MeshInstance3D
		if t == null:
			continue
		var m := (t.get_active_material(0) as StandardMaterial3D).duplicate() as StandardMaterial3D
		t.material_override = m
		_tracks.append(m)
	for side: float in [-1.0, 1.0]:
		var d := CPUParticles3D.new()
		d.amount = 26
		d.lifetime = 1.8
		d.emitting = false
		d.local_coords = false
		d.direction = Vector3(0, 0.6, 1)
		d.spread = 28.0
		d.initial_velocity_min = 0.8
		d.initial_velocity_max = 2.4
		d.gravity = Vector3(0, 0.25, 0)
		d.scale_amount_min = 0.8
		d.scale_amount_max = 1.6
		d.scale_amount_curve = _grow()
		d.color_ramp = _fade()
		d.mesh = _puff_mesh()
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.position = Vector3(1.4 * side, 0.25, 3.2)
		add_child(d)
		_dust.append(d)


static func _grow() -> Curve:
	var c := Curve.new()
	c.add_point(Vector2(0, 0.35))
	c.add_point(Vector2(1, 1.0))
	return c


static func _fade() -> Gradient:
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 0.0), Color(1, 1, 1, 0.34), Color(1, 1, 1, 0.0)])
	return g


## A soft round puff that faces the camera (dust, gun smoke).
static func _puff_mesh() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2(1.8, 1.8)
	var m := StandardMaterial3D.new()
	m.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.vertex_color_use_as_albedo = true
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0.63, 0.55, 0.43, 1), Color(0.63, 0.55, 0.43, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(0.98, 0.5)
	t.width = 64
	t.height = 64
	m.albedo_texture = t
	q.material = m
	return q


func sync(_dt: float) -> void:
	global_transform = tank.hull_xf()
	var rolling := absf(tank.speed) > 2.5 and not tank.destroyed
	for d in _dust:
		d.emitting = rolling
	if _wrecked:
		return
	if tank.destroyed:
		set_inside(false)
		_wreck()
		return
	for w in _wheels:
		var run := tank.track_l if w.position.x < 0.0 else tank.track_r
		w.rotation.x = wrapf(-run / _wheel_r, -PI, PI)
	for i in _tracks.size():
		# along the bottom run the links stay still on the ground while the hull passes over them
		_tracks[i].uv1_offset.y = fposmod((tank.track_l if i == 0 else tank.track_r) * TRACK_V, 1.0)
	var back := Vector3(0, 0, RECOIL * smoothstep(0.0, 1.0, clampf(tank.recoil * 1.3 - 0.15, 0.0, 1.0)))
	if _turret:
		_turret.rotation.y = tank.turret
	if _gun:
		_gun.basis = Basis(Vector3.RIGHT, tank.gun)
		_gun.position = _gun_at + _gun.basis * back
	if _breech:
		_breech.basis = Basis(Vector3.RIGHT, tank.gun)
		_breech.position = _breech_at + _breech.basis * back
	if _cupola:
		_cupola.rotation.y = tank.cupola
	if _m2:
		_m2.rotation.x = tank.m2


## The player is inside (or has got out): the basket and its light.
func set_inside(on: bool) -> void:
	if on and _inside == null and _turret and ResourceLoader.exists(INTERIOR):
		_inside = (load(INTERIOR) as PackedScene).instantiate()
		_turret.add_child(_inside)
		_breech = _inside.find_child("Breech", true, false) as Node3D
		if _breech:
			_breech_at = _breech.position
		for mi: MeshInstance3D in _inside.find_children("*", "MeshInstance3D", true, false):
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			for i in mi.mesh.get_surface_count():
				var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
				if m == null:
					continue
				m = m.duplicate()
				# the dome light: the sun hardly gets in here
				m.emission_enabled = true
				m.emission_texture = m.albedo_texture
				m.emission_operator = BaseMaterial3D.EMISSION_OP_MULTIPLY
				m.emission = Color(1.0, 0.95, 0.85)
				m.emission_energy_multiplier = 0.42
				mi.set_surface_override_material(i, m)
	if _inside:
		_inside.visible = on


## The main gun fires: a flash and a cloud of smoke and dust at the muzzle.
func muzzle_blast(at: Vector3, dir: Vector3) -> void:
	var smoke := CPUParticles3D.new()
	smoke.top_level = true
	smoke.one_shot = true
	smoke.amount = 22
	smoke.lifetime = 1.6
	smoke.explosiveness = 0.95
	smoke.direction = dir
	smoke.spread = 24.0
	smoke.initial_velocity_min = 3.0
	smoke.initial_velocity_max = 14.0
	smoke.damping_min = 6.0
	smoke.damping_max = 9.0
	smoke.gravity = Vector3(0, 0.6, 0)
	smoke.scale_amount_min = 1.0
	smoke.scale_amount_max = 2.2
	smoke.scale_amount_curve = _grow()
	smoke.color_ramp = _fade()
	smoke.mesh = _puff_mesh()
	smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(smoke)
	smoke.global_position = at
	smoke.finished.connect(smoke.queue_free)
	smoke.emitting = true
	var flash := MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.9
	m.height = 1.8
	m.radial_segments = 10
	m.rings = 5
	m.material = _mat("tflash", Color(1.0, 0.82, 0.45), true)
	flash.mesh = m
	flash.top_level = true
	flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(flash)
	flash.global_position = at + dir * 0.8
	var tw := flash.create_tween()
	tw.tween_property(flash, "scale", Vector3.ONE * 0.1, 0.09)
	tw.tween_callback(flash.queue_free)


## The sight's picture on the commander's screen (null: the screen as modelled).
func show_picture(tex: Texture2D) -> void:
	if _inside == null:
		return
	if _screen == null:
		_screen = MeshInstance3D.new()
		var q := QuadMesh.new()
		q.size = SCREEN_SIZE
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		q.material = m
		_screen.mesh = q
		_screen.position = SCREEN_AT
		_screen.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_inside.add_child(_screen)
	_screen.visible = tex != null
	((_screen.mesh as QuadMesh).material as StandardMaterial3D).albedo_texture = tex
