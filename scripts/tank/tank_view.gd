class_name TankView
extends VehicleView
## Draws the player's M1A1 (TankBrain): hull on its slope, turret, gun with recoil, the
## commander's .50 on its cupola, road wheels and running tracks.
##
## The crew stations (m1a1_interior.glb: the turret basket and the driver's compartment) are
## loaded the first time the player looks inside and drawn only then, so the outside view costs
## nothing for them. The light of the dome lamps is baked into their pictures.

const INTERIOR := "res://models/vehicles/m1a1_interior.glb"
const RECOIL := 0.33                 # m the gun runs back
const TRACK_X := 1.4225
const LAMPS := 0.5                   # brightness inside
## The loader at work, in shares of LOAD_TIME: ready-rack door open, round carried, rammed home.
const DOOR_OPEN := Vector2(0.04, 0.46)
const DOOR_RUN := 1.04               # m the blast door slides
const CARRY := Vector2(0.24, 0.62)
const RAM := Vector2(0.72, 0.90)
## Where the round is (from the turret ring): in the rack, behind the breech, in the chamber.
const RACK_AT := Vector3(-0.30, 0.41, 0.72)
const TRAY_AT := Vector3(0.0, 0.40, 0.22)
const CHAMBER_AT := Vector3(0.0, 0.37, -0.80)

enum Inside { NONE, TURRET, HULL }

var tank: TankBrain
var _cupola: Node3D
var _m2: Node3D
var _body: Node3D
var _hatch: Node3D
var _breech: Node3D
var _block: Node3D
var _door: Node3D
var _round: Node3D
var _basket: Node3D                  # turret crew stations
var _driver: Node3D                  # driver's compartment
var _tracks: Array[TankTrack] = []
var _dust: Array[CPUParticles3D] = []
var _gun_at := Vector3.ZERO
var _breech_at := Vector3.ZERO
var _block_at := Vector3.ZERO
var _door_at := Vector3.ZERO
var _inside := Inside.NONE


func _init(p_v: VehicleBrain) -> void:
	super(p_v)
	tank = p_v as TankBrain


func _ready() -> void:
	super()
	_cupola = _model.find_child("Cupola", true, false) as Node3D
	_m2 = _model.find_child("M2", true, false) as Node3D
	if _gun:
		_gun_at = _gun.position
	_body = _model.find_child("Body", true, false) as Node3D
	_hatch = _model.find_child("DriverHatch", true, false) as Node3D
	var link := _model.find_child("TrackLink", true, false) as MeshInstance3D
	if link:
		link.visible = false
		for side: float in [-1.0, 1.0]:
			var t := TankTrack.new(link.mesh, TRACK_X * side)
			_model.add_child(t)
			_tracks.append(t)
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
		set_inside(Inside.NONE)
		for t in _tracks:
			t.material_override = _mat("wreck", Color(0.09, 0.08, 0.07))
		_wreck()
		return
	for w in _wheels:
		var run := tank.track_l if w.position.x < 0.0 else tank.track_r
		w.rotation.x = wrapf(-run / _wheel_r, -PI, PI)
	for i in _tracks.size():
		_tracks[i].run(tank.track_l if i == 0 else tank.track_r)
	var back := Vector3(0, 0, RECOIL * smoothstep(0.0, 1.0, clampf(tank.recoil * 1.3 - 0.15, 0.0, 1.0)))
	if _turret:
		_turret.rotation.y = tank.turret
	if _gun:
		_gun.basis = Basis(Vector3.RIGHT, tank.gun)
		_gun.position = _gun_at + _gun.basis * back
	if _inside == Inside.TURRET and _breech:
		_breech.basis = Basis(Vector3.RIGHT, tank.gun)
		_breech.position = _breech_at + _breech.basis * back
		_work_the_gun()
	if _cupola:
		_cupola.rotation.y = tank.cupola
	if _m2:
		_m2.rotation.x = tank.m2


## The loader's drill while a round is on its way: the blast door slides open, the round comes out of
## the ready rack, goes into the breech, and the block closes behind it.
func _work_the_gun() -> void:
	var t := 1.0 - tank.load_left / TankBrain.LOAD_TIME if tank.load_left > 0.0 else 1.0
	var open := smoothstep(DOOR_OPEN.x, DOOR_OPEN.x + 0.1, t) * (1.0 - smoothstep(DOOR_OPEN.y - 0.1, DOOR_OPEN.y, t))
	_door.position = _door_at + Vector3(DOOR_RUN * open, 0, 0)
	var shut := smoothstep(RAM.y, RAM.y + 0.06, t) if tank.load_left > 0.0 else (1.0 if tank.loaded != "" else 0.0)
	_block.position = _block_at + Vector3(0, -0.21 * (1.0 - shut), 0)
	_round.visible = tank.load_left > 0.0 and t > CARRY.x and t < RAM.y + 0.03
	if _round.visible:
		var a := smoothstep(CARRY.x, CARRY.y, t)
		var b := smoothstep(RAM.x, RAM.y, t)
		var at := RACK_AT.lerp(TRAY_AT, a) + Vector3(-0.22, 0.03, 0.0) * sin(a * PI)
		var gun := Transform3D(Basis(Vector3.RIGHT, tank.gun), _breech_at)
		# in the tray it lines up with the bore; it comes out of the rack base first and is turned round
		var held := Basis(Vector3.UP, PI * (1.0 - a))
		_round.transform = Transform3D(held.slerp(gun.basis, a), at.lerp(gun * (CHAMBER_AT - _breech_at), b))


## Which crew station the player looks from: its inside is shown and what would be in the way of
## it outside is not.
func set_inside(where: Inside) -> void:
	if where == _inside:
		return
	if where != Inside.NONE and _basket == null and _turret and ResourceLoader.exists(INTERIOR):
		_load_inside()
	_inside = where
	if _basket:
		_basket.visible = where == Inside.TURRET
		_driver.visible = where == Inside.HULL
	# only the picture goes; the shadow and whatever sits on it stay
	for n: Node3D in [_body, _hatch]:
		_picture(n, where == Inside.NONE)
	for n: Node3D in [_turret, _cupola]:
		_picture(n, where != Inside.TURRET)


static func _picture(n: Node3D, on: bool) -> void:
	if n is MeshInstance3D:
		(n as MeshInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if on else GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY


func _load_inside() -> void:
	var all: Node3D = (load(INTERIOR) as PackedScene).instantiate()
	_basket = all.find_child("TurretInside", true, false) as Node3D
	_driver = all.find_child("DriverInside", true, false) as Node3D
	_round = all.find_child("Round", true, false) as Node3D
	for mi: MeshInstance3D in all.find_children("*", "MeshInstance3D", true, false):
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for i in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(i) as StandardMaterial3D
			if m == null:
				continue
			if m.resource_name == "M1A1_Window":
				mi.set_surface_override_material(i, _glass())
				continue
			# the sky doesn't light the inside: the lamps are in the picture
			m.emission_energy_multiplier = LAMPS
			m.disable_ambient_light = true
			m.disable_fog = true
	for n: Node3D in [_basket, _driver, _round]:
		n.owner = null
		n.get_parent().remove_child(n)
	_turret.add_child(_basket)
	_basket.transform = Transform3D.IDENTITY
	_basket.add_child(_round)
	_model.add_child(_driver)
	all.free()
	_breech = _basket.find_child("Breech", true, false) as Node3D
	_block = _basket.find_child("BreechBlock", true, false) as Node3D
	_door = _basket.find_child("ReadyDoor", true, false) as Node3D
	_breech_at = _breech.position
	_block_at = _block.position
	_door_at = _door.position


## Vision blocks: thick, slightly green glass one can see out of.
static func _glass() -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.35, 0.55, 0.5, 0.12)
	m.roughness = 0.05
	return m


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

