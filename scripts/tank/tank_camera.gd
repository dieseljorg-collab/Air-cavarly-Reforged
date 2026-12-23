class_name TankCamera
extends Camera3D
## The player's view of the tank (TankDirector). Dragging turns the view in the world, and the
## gun follows what is in the middle of it:
##   OUTSIDE  behind and above the turret
##   SIGHT    the gunner's primary sight, stabilised, 3x or 10x

const SENS := 0.0042                 # rad per pixel at the wide view
const OUTSIDE_FOV := 62.0
const SIGHT_FOVS := [20.0, 6.5]
const SIGHT_NAMES := ["3X", "10X"]
const BACK := 10.5
const UP := 4.2
## The sight head in front of the doghouse, from the turret ring.
const SIGHT_AT := Vector3(0.75, 0.93, -0.95)

var director: TankDirector
var controls: TouchControls
var yaw := 0.0
var pitch := -0.05
var sight := false
var zoom := 0
var _shake := 0.0


func step(dt: float) -> void:
	var d := controls.take_look_delta() if controls else Vector2.ZERO
	var want := float(SIGHT_FOVS[zoom]) if sight else OUTSIDE_FOV
	fov = want if sight else lerpf(fov, want, 1.0 - exp(-dt * 12.0))
	yaw = wrapf(yaw - d.x * SENS * want / OUTSIDE_FOV, -PI, PI)
	pitch = clampf(pitch - d.y * SENS * want / OUTSIDE_FOV, -0.7, 0.45)
	_shake = move_toward(_shake, 0.0, dt * 1.8)
	var t := director.tank
	var look := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var at := t.turret_xf() * SIGHT_AT
	if not sight:
		at = t.pos + Vector3.UP * UP - Basis(Vector3.UP, yaw) * Vector3.FORWARD * BACK
		# looking up at something swings the camera down behind the tank
		at.y -= clampf(pitch, 0.0, 0.45) * 5.0
		at.y = maxf(at.y, float(director.ground.call(at)) + 0.8)
	near = 0.3 if sight else 0.1
	var jolt := sin(_shake * 47.0) * _shake * 0.012 * (0.3 if sight else 1.0)
	global_transform = Transform3D(look * Basis(Vector3.RIGHT, jolt), at)


func jolt() -> void:
	_shake = 1.0


func toggle_sight() -> void:
	sight = not sight


## The sight's line, free of the shake.
func line() -> Vector3:
	return TankBrain.direction(yaw, pitch)
