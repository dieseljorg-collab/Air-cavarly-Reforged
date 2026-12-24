class_name VehicleView
extends Node3D
## Draws a VehicleBrain with its model (models/vehicles/<kind>.glb, built by
## tools/vehicles/build_vehicles.gd): Humvee, M-ATV, pickup technical, BRDM-2 or BTR-70; or by
## tools/vehicles/import_sketchfab.py: the 1991 Humvee, T-72M1 and Scud launcher; or by
## tools/shilka/build_zsu234.py: the ZSU-23-4.
## The body follows the slope, the wheels turn, the turret follows the gunner and the gun lifts
## toward his target, a muzzle flash shows while he fires, and a destroyed vehicle becomes a
## burnt-out wreck.
##
## Each model is about 3-5k triangles in one body mesh (2 materials) plus the turret, gun and
## wheels, all sharing one small palette texture, so a vehicle costs ~10-20 draw calls.

const WHEEL_RADIUS := {"gun_truck": 0.47, "matv": 0.59, "technical": 0.365, "brdm2": 0.535, "btr70": 0.55, "zu23": 0.36,
	"humvee": 0.45, "t72": 0.38, "scud": 0.8, "m1a1": 0.3175, "zsu234": 0.335}
## How far up a gun points at an aircraft (rad), where it isn't the usual 0.6.
const MAX_ELEVATION := {"zu23": 1.45, "zsu234": 1.45}
## A searching radar dish turns this fast (rad/s).
const SWEEP := 1.3

var v: VehicleBrain
var _model: Node3D
var _turret: Node3D
var _gun: Node3D
var _radar: Node3D                   # the dish's mount on the turret (turns), with the dish in it (tilts)
var _dish: Node3D
var _wheels: Array[Node3D] = []
var _wheel_r := 0.45
var _wheel_angle := 0.0
var _wrecked := false
var _flash: MeshInstance3D

static var _models := {}             # kind -> PackedScene (or null when missing)
static var _mats := {}


static func _mat(key: String, col: Color, emissive := false) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		if emissive:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats[key] = m
	return _mats[key]


static func model_scene(kind: String) -> PackedScene:
	if not _models.has(kind):
		var path := "res://models/vehicles/%s.glb" % kind
		_models[kind] = load(path) if ResourceLoader.exists(path) else null
	return _models[kind]


func _init(p_v: VehicleBrain) -> void:
	v = p_v
	name = "%s_%d" % [v.kind, v.id]


func _ready() -> void:
	_wheel_r = float(WHEEL_RADIUS.get(v.kind, 0.45))
	var scene := model_scene(v.kind)
	if scene:
		_model = scene.instantiate()
	else:
		_model = _placeholder()
	add_child(_model)
	_turret = _model.find_child("Turret", true, false) as Node3D
	_gun = _model.find_child("Gun", true, false) as Node3D
	_radar = _model.find_child("Radar", true, false) as Node3D
	_dish = _model.find_child("Dish", true, false) as Node3D
	for c in _model.get_children():
		if c.name.begins_with("Wheel_"):
			_wheels.append(c)
	_flash = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.15
	fm.height = 0.3
	fm.radial_segments = 8
	fm.rings = 4
	_flash.mesh = fm
	_flash.material_override = _mat("vflash", Color(1.0, 0.8, 0.35), true)
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	if not v.cannon().is_empty():
		_flash.scale = Vector3.ONE * 5.0      # a tank gun
	var muzzle := _model.find_child("Muzzle", true, false) as Node3D
	(muzzle if muzzle else self).add_child(_flash)


## A box with a turret, for a kind without a model.
func _placeholder() -> Node3D:
	var root := Node3D.new()
	var L := float(v.stat("length"))
	var W := float(v.stat("width"))
	var H := float(v.stat("height"))
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(W, H * 0.6, L)
	body.mesh = bm
	body.position.y = H * 0.5
	body.material_override = _mat("placeholder", Color(0.5, 0.48, 0.4))
	root.add_child(body)
	var t := Node3D.new()
	t.name = "Turret"
	t.position = Vector3(0, H * 0.85, float(v.stat("gun_z")))
	root.add_child(t)
	var g := Node3D.new()
	g.name = "Gun"
	t.add_child(g)
	var m := Node3D.new()
	m.name = "Muzzle"
	m.position = Vector3(0, 0, -1.2)
	g.add_child(m)
	return root


## A vehicle standing still keeps its place on the slope; beyond this from the camera its gun
## is too small to see it turn.
const IDLE_RANGE := 1200.0
var _placed := Vector4(INF, INF, INF, INF)      # position and heading as last laid on the ground


func sync(dt: float) -> void:
	var here := Vector4(v.pos.x, v.pos.y, v.pos.z, v.heading)
	if here == _placed:
		if _wrecked:
			return
		if not v.destroyed:
			var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
			if cam and cam.global_position.distance_squared_to(v.pos) > IDLE_RANGE * IDLE_RANGE:
				_flash.visible = false
				return
	else:
		_placed = here
		_lay_on_slope()
	_sync_parts(dt)


func _lay_on_slope() -> void:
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


func _sync_parts(dt: float) -> void:
	if _wrecked:
		return
	_wheel_angle = wrapf(_wheel_angle - v.speed * dt / _wheel_r, -TAU, TAU)
	if v.speed != 0.0:
		for w in _wheels:
			w.rotation.x = _wheel_angle
	var g := v.gunner()
	if g and g.state == SoldierBrain.State.IN_VEHICLE:
		var k := 1.0 - exp(-dt * (4.0 if v.enclosed() else 8.0))     # a hand-cranked turret is slower
		if _turret:
			_turret.rotation.y = lerp_angle(_turret.rotation.y, wrapf(g.facing - v.heading, -PI, PI), k)
		if _gun:
			var elev := 0.0
			var max_elev := float(MAX_ELEVATION.get(v.kind, 0.6))
			if g.target and g.target.alive():
				var to := g.target.pos - g.pos
				elev = clampf(atan2(to.y + 0.8, Vector2(to.x, to.z).length()), -0.1, max_elev)
			elif g.air_aim != Vector3.INF:
				var to := g.air_aim - g.pos
				elev = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.1, max_elev)
			_gun.rotation.x = lerpf(_gun.rotation.x, elev, k)
		if _radar:
			_turn_radar(dt, g, k)
		_flash.visible = g.firing and not _flash.visible     # flicker while the gun runs
	else:
		_flash.visible = false
	if v.destroyed and not _wrecked:
		_wreck()


## The dish goes round until the radar has an aircraft, then looks at it with the guns.
func _turn_radar(dt: float, g: SoldierBrain, k: float) -> void:
	if g.air_aim == Vector3.INF:
		_radar.rotation.y = wrapf(_radar.rotation.y + SWEEP * dt, -PI, PI)
		_dish.rotation.x = lerpf(_dish.rotation.x, 0.1, k)
		return
	var to := g.air_aim - _dish.global_position
	_radar.rotation.y = lerp_angle(_radar.rotation.y, wrapf(atan2(-to.x, -to.z) - v.heading - _turret.rotation.y, -PI, PI), k)
	_dish.rotation.x = lerpf(_dish.rotation.x, clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.1, 1.3), k)


## Burnt out: everything black and rust, tyres gone, turret knocked askew.
func _wreck() -> void:
	_wrecked = true
	_flash.visible = false
	var burnt := _mat("wreck", Color(0.09, 0.08, 0.07))
	for n in _model.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = burnt
	for w in _wheels:
		w.scale = Vector3(1.0, 0.8, 0.8)       # tyres burnt down to the rims
	if _turret:
		_turret.rotation.y += 0.6
		_turret.position.y -= 0.05
	if _gun:
		_gun.rotation.x = -0.12
	_model.position.y = -_wheel_r * 0.2
