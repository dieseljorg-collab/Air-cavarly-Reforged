class_name HeliCamera
extends Camera3D
## Chase camera and cockpit camera. Drag on any empty part of the screen to look around;
## in the chase view the camera drifts back behind the tail once you let go.

enum Mode { CHASE, COCKPIT }

var target: Helicopter
var controls: TouchControls
var mode := Mode.CHASE
var distance := 18.0
var height := 5.0
## Pilot's eye, in the model's frame (pilot sits on the right, as in the UH-60): about 0.85 m
## above the seat cushion, which clears the glare shield (top 1.57 m) and stays under the roof.
var cockpit_eye := Vector3(0.53, 1.82, -2.70)

var _yaw := 0.0          # look offsets, radians
var _pitch := -0.12
var _smooth_yaw := 0.0


func setup(h: Helicopter, c: TouchControls) -> void:
	target = h
	controls = c
	controls.action.connect(func(id: String) -> void:
		if id == "view":
			mode = Mode.COCKPIT if mode == Mode.CHASE else Mode.CHASE
			_yaw = 0.0
			_pitch = -0.12 if mode == Mode.CHASE else -0.10
			fov = 60.0 if mode == Mode.CHASE else 85.0
			near = 0.25 if mode == Mode.CHASE else 0.05)
	_smooth_yaw = _heading_angle()
	current = true


func _heading_angle() -> float:
	var f := -target.global_transform.basis.z
	return atan2(-f.x, -f.z)


func _process(dt: float) -> void:
	if target == null:
		return
	var d := controls.take_look_delta() if controls else Vector2.ZERO
	if target.guns and target.guns.station != "":
		# at a door gun: swipes aim the gun and the view looks down its barrels
		target.guns.aim(d)
		global_transform = target.guns.eye_transform()
		fov = 70.0
		near = 0.05
		return
	fov = 60.0 if mode == Mode.CHASE else 85.0
	near = 0.25 if mode == Mode.CHASE else 0.05
	var sens := 0.005
	_yaw -= d.x * sens
	_pitch = clampf(_pitch - d.y * sens, -1.2, 0.9)
	var t := target.global_transform

	if mode == Mode.COCKPIT:
		_yaw = clampf(_yaw, -2.6, 2.6)
		global_position = t * cockpit_eye
		var b := t.basis.orthonormalized() * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
		global_basis = b
		return

	if not controls or not controls.is_looking():
		_yaw = lerp_angle(_yaw, 0.0, 1.0 - exp(-dt * 0.8))
		_pitch = lerpf(_pitch, -0.12, 1.0 - exp(-dt * 0.8))
	_smooth_yaw = lerp_angle(_smooth_yaw, _heading_angle(), 1.0 - exp(-dt * 2.5))
	var yaw := _smooth_yaw + _yaw
	var dir := Vector3(sin(yaw), 0.0, cos(yaw)) * cos(_pitch) + Vector3(0, -sin(_pitch), 0)
	var focus := t.origin + Vector3(0, 2.2, 0)
	var pos := focus + dir * distance + Vector3(0, height * 0.3, 0)
	pos.y = maxf(pos.y, 1.0)
	global_position = pos
	look_at(focus, Vector3.UP)
