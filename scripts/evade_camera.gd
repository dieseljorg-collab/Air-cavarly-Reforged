class_name EvadeCamera
extends Camera3D
## The view on foot (EvadeDirector). First person by default: through the pilot's eyes, at his
## eye height (lower crouched, near the ground when he is down), with a little head bob as he
## walks and his carbine held in front of you. His own body is hidden from this camera (it still
## casts its shadow). VIEW switches to over the shoulder and back.
## Drag on any empty part of the screen to look around; the move stick walks the way you look.
## After the rescue it watches the rescue aircraft fly home instead.

var controls: TouchControls
var ground: Callable
var brain: SoldierBrain
var aircraft: Helicopter
## Trees and buildings the third-person camera keeps out of.
var obstacle_index: ObstacleIndex
## Where the view looks (radians, 0 = -Z), and up/down.
var yaw := 0.0
var pitch := -0.05
var first_person := true
const SENS := 0.005
const DISTANCE := 3.4
const SHOULDER := 0.55
const EYE_STANDING := 1.62
const EYE_CROUCHED := 1.05
const EYE_DOWN := 0.35
## Where the carbine sits in view (camera frame): low right, pointing ahead.
const GUN_AT := Vector3(0.11, -0.16, -0.42)

var _eye_h := EYE_STANDING
var _bob := 0.0
var _kick := 0.0
var _was_firing := false
var _gun: Node3D
var _flash: MeshInstance3D
var _body: Node3D          # the pilot's Soldier node, hidden from this camera in first person


func _ready() -> void:
	fov = 70.0
	near = 0.05
	far = 7000.0
	cull_mask &= ~DoorGunner.BODY_HIDDEN_LAYER
	_build_gun()


func follow(b: SoldierBrain, body: Node3D = null) -> void:
	brain = b
	aircraft = null
	_body = body
	yaw = b.facing
	_apply_view()
	_place(0.0)


func follow_aircraft(h: Helicopter) -> void:
	if h and is_instance_valid(h):
		aircraft = h
		if _gun:
			_gun.visible = false
		_hide_body(false)


## VIEW: first person <-> over the shoulder.
func toggle_view() -> void:
	first_person = not first_person
	_apply_view()


func _apply_view() -> void:
	near = 0.05 if first_person else 0.1
	fov = 70.0 if first_person else 62.0
	if _gun:
		_gun.visible = first_person and aircraft == null
	_hide_body(first_person and aircraft == null)


func _hide_body(hide: bool) -> void:
	if _body == null or not is_instance_valid(_body):
		return
	for g: GeometryInstance3D in _body.find_children("*", "GeometryInstance3D", true, false):
		g.layers = DoorGunner.BODY_HIDDEN_LAYER if hide else 1


func _build_gun() -> void:
	_gun = Node3D.new()
	_gun.name = "ViewGun"
	var model := WeaponModels.make("rifleman", SoldierBrain.FRIENDLY)
	if model:
		model.rotation.y = PI          # the models' barrels point +Z; ours looks down -Z
		_gun.add_child(model)
	else:
		var mi := MeshInstance3D.new()
		var bm := BoxMesh.new()
		bm.size = Vector3(0.05, 0.08, 0.7)
		mi.mesh = bm
		_gun.add_child(mi)
	for g: GeometryInstance3D in _gun.find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash = MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.05
	sm.height = 0.1
	_flash.mesh = sm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.8, 0.35)
	_flash.material_override = m
	_flash.visible = false
	var muzzle := _gun.find_child("Muzzle", true, false) as Node3D
	if muzzle:
		muzzle.add_child(_flash)
	else:
		_flash.position = Vector3(0, 0.03, -0.75)
		_gun.add_child(_flash)
	_gun.position = GUN_AT
	add_child(_gun)


func _inside(p: Vector3, boxes: Array) -> bool:
	for e: Array in boxes:
		if (e[0] as AABB).grow(1.4).has_point(p):
			return true
	return false


func _process(dt: float) -> void:
	_place(dt)


func _place(dt: float) -> void:
	var d := controls.take_look_delta() if controls else Vector2.ZERO
	yaw -= d.x * SENS
	pitch = clampf(pitch - d.y * SENS, -1.2, 1.1 if first_person else 0.7)
	if aircraft and is_instance_valid(aircraft):
		var t := aircraft.global_transform
		var dir := Vector3(sin(yaw), 0.0, cos(yaw)) * cos(pitch) + Vector3(0, -sin(pitch), 0)
		var focus := t.origin + Vector3(0, 2.0, 0)
		var pos := focus + dir * 24.0 + Vector3(0, 3.0, 0)
		if ground.is_valid():
			pos.y = maxf(pos.y, float(ground.call(pos)) + 1.0)
		global_position = pos
		look_at(focus, Vector3.UP)
		return
	if brain == null:
		return
	var down := brain.state == SoldierBrain.State.WOUNDED
	var want_h := EYE_DOWN if down else (EYE_CROUCHED if brain.crouched else EYE_STANDING)
	_eye_h = lerpf(_eye_h, want_h, 1.0 - exp(-dt * 8.0)) if dt > 0.0 else want_h
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	if first_person:
		# head bob while moving, a little more running
		var bob_y := 0.0
		var bob_x := 0.0
		if brain.moving and dt > 0.0:
			var running := brain is PilotBrain and (brain as PilotBrain).running and not brain.crouched
			_bob += dt * (11.0 if running else 7.5)
			var amp := 0.045 if running else 0.025
			bob_y = absf(sin(_bob)) * amp
			bob_x = cos(_bob) * amp * 0.6
		var eye := brain.pos + Vector3(0, _eye_h + bob_y, 0) + Basis(Vector3.UP, yaw) * Vector3(bob_x, 0, -0.08)
		global_position = eye
		# a shot kicks the view up a touch; it settles back
		if brain.firing and not _was_firing:
			_kick = minf(_kick + 0.025, 0.08)
		_was_firing = brain.firing
		_kick = move_toward(_kick, 0.0, dt * 0.25)
		global_basis = b * Basis(Vector3.RIGHT, _kick)
		if _gun:
			_gun.visible = not down
			_gun.position = GUN_AT + Vector3(bob_x * 0.4, -bob_y * 0.5, _kick * 1.5)
			_flash.visible = brain.firing
		return
	var back := b * Vector3(SHOULDER, 0.45, DISTANCE)
	var eye3 := brain.pos + Vector3(0, _eye_h - 0.05, 0)
	var pos := eye3 + back
	if obstacle_index:
		var boxes := obstacle_index.near(pos, DISTANCE + 1.0)
		var k := 1.0
		while k > 0.15 and _inside(eye3 + back * k, boxes):
			k -= 0.12
		pos = eye3 + back * k
	if ground.is_valid():
		# the drawn ground is coarser than the height map: keep well clear of it
		pos.y = maxf(pos.y, float(ground.call(pos)) + 1.3)
	global_position = global_position.lerp(pos, 1.0 - exp(-dt * 14.0)) if dt > 0.0 else pos
	global_basis = b
