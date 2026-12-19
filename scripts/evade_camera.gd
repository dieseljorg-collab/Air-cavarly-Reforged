class_name EvadeCamera
extends Camera3D
## The view on foot (EvadeDirector): over the pilot's right shoulder, lower when he crouches.
## Drag on any empty part of the screen to look around; the move stick walks the way the camera
## looks. After the rescue it watches the rescue aircraft fly home instead.

var controls: TouchControls
var ground: Callable
var brain: SoldierBrain
var aircraft: Helicopter
## Trees and buildings the camera keeps out of (it closes in on his shoulder instead).
var obstacle_index: ObstacleIndex
## Where the view looks (radians, 0 = -Z), and up/down.
var yaw := 0.0
var pitch := -0.18
const SENS := 0.005
const DISTANCE := 3.4
const SHOULDER := 0.55


func _ready() -> void:
	fov = 62.0
	near = 0.1
	far = 7000.0
	cull_mask &= ~DoorGunner.BODY_HIDDEN_LAYER


func _inside(p: Vector3, boxes: Array) -> bool:
	for e: Array in boxes:
		if (e[0] as AABB).grow(1.4).has_point(p):
			return true
	return false


func follow(b: SoldierBrain) -> void:
	brain = b
	aircraft = null
	yaw = b.facing
	_place(0.0)


func follow_aircraft(h: Helicopter) -> void:
	if h and is_instance_valid(h):
		aircraft = h


func _process(dt: float) -> void:
	_place(dt)


func _place(dt: float) -> void:
	var d := controls.take_look_delta() if controls else Vector2.ZERO
	yaw -= d.x * SENS
	pitch = clampf(pitch - d.y * SENS, -1.1, 0.7)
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
	var low := brain.crouched or brain.state == SoldierBrain.State.WOUNDED
	var eye := brain.pos + Vector3(0, 1.0 if low else 1.55, 0)
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var back := b * Vector3(SHOULDER, 0.45, DISTANCE)
	var pos := eye + back
	if obstacle_index:
		var boxes := obstacle_index.near(pos, DISTANCE + 1.0)
		var k := 1.0
		while k > 0.15 and _inside(eye + back * k, boxes):
			k -= 0.12
		pos = eye + back * k
	if ground.is_valid():
		# the drawn ground is coarser than the height map: keep well clear of it
		pos.y = maxf(pos.y, float(ground.call(pos)) + 1.3)
	global_position = global_position.lerp(pos, 1.0 - exp(-dt * 14.0)) if dt > 0.0 else pos
	global_basis = b
