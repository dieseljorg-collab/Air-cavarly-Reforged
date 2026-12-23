class_name TankCamera
extends Camera3D
## The player's view of the tank (TankDirector). Dragging turns the view in the world, and the
## gun follows what is in the middle of it:
##   OUTSIDE  behind and above the turret
##   HATCH    the commander standing in his cupola
##   SIGHT    the gunner's primary sight, stabilised, 3x or 10x
## At the stations inside (commander, gunner, loader, driver) he looks round freely and the gun
## stays on what it was last laid on.

const SENS := 0.0042                 # rad per pixel at the wide view
const OUTSIDE_FOV := 62.0
const SIGHT_FOVS := [20.0, 6.5]
const SIGHT_NAMES := ["3X", "10X"]
const BACK := 10.5
const UP := 4.2
## The sight head in front of the doghouse, from the turret ring.
const SIGHT_AT := Vector3(0.80, 0.89, -0.98)
## The seats: name, which part it is in, the eye (from the turret ring, or in the hull), the way it
## faces at first (yaw, pitch), field of view. The first two lay the gun.
const SEATS := [
	{"name": "OUTSIDE", "inside": TankView.Inside.NONE},
	{"name": "HATCH", "inside": TankView.Inside.NONE, "eye": Vector3(0.62, 1.56, 0.55), "fov": 66.0},
	{"name": "COMMANDER", "inside": TankView.Inside.TURRET, "eye": Vector3(0.50, 0.64, 0.50), "face": Vector2(0.0, -0.20), "fov": 74.0},
	{"name": "GUNNER", "inside": TankView.Inside.TURRET, "eye": Vector3(0.70, 0.35, 0.02), "face": Vector2(-0.05, -0.12), "fov": 74.0},
	{"name": "LOADER", "inside": TankView.Inside.TURRET, "eye": Vector3(-0.72, 0.66, 0.50), "face": Vector2(-0.70, -0.30), "fov": 78.0},
	{"name": "DRIVER", "inside": TankView.Inside.HULL, "eye": Vector3(0.0, 1.415, -1.52), "face": Vector2(0.0, -0.16), "fov": 74.0},
]

var director: TankDirector
var controls: TouchControls
var yaw := 0.0
var pitch := -0.05
var sight := false
var seat := 0
var look := Vector2.ZERO             # yaw, pitch at a station inside, from where it faces
var zoom := 0
var _shake := 0.0


func step(dt: float) -> void:
	var d := controls.take_look_delta() if controls else Vector2.ZERO
	if laying():
		_lay(d, dt)
	else:
		_look_round(d, dt)


## Does the view point the gun?
func laying() -> bool:
	return sight or seat < 2


func _look_round(d: Vector2, dt: float) -> void:
	var s: Dictionary = SEATS[seat]
	fov = float(s["fov"])
	near = 0.02
	look.x = clampf(look.x - d.x * SENS, -2.8, 2.8)
	look.y = clampf(look.y - d.y * SENS, -1.2, 1.0)
	_shake = move_toward(_shake, 0.0, dt * 1.8)
	var t := director.tank
	var face: Vector2 = s["face"]
	var from := t.hull_xf() if s["inside"] == TankView.Inside.HULL else t.turret_xf()
	# the head sways with the hull and is thrown by the gun
	var eye: Vector3 = s["eye"] + Vector3(0, sin(_shake * 47.0) * 0.004, _shake * 0.012)
	global_transform = from * Transform3D(Basis(Vector3.UP, face.x + look.x) * Basis(Vector3.RIGHT, face.y + look.y), eye)


func _lay(d: Vector2, dt: float) -> void:
	var want := float(SIGHT_FOVS[zoom]) if sight else (OUTSIDE_FOV if seat == 0 else float(SEATS[seat]["fov"]))
	fov = want if sight else lerpf(fov, want, 1.0 - exp(-dt * 12.0))
	yaw = wrapf(yaw - d.x * SENS * want / OUTSIDE_FOV, -PI, PI)
	pitch = clampf(pitch - d.y * SENS * want / OUTSIDE_FOV, -0.7, 0.45)
	_shake = move_toward(_shake, 0.0, dt * 1.8)
	var t := director.tank
	var line_of := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	var at := t.turret_xf() * SIGHT_AT
	if not sight and seat == 1:
		at = t.turret_xf() * (SEATS[1]["eye"] as Vector3)
	elif not sight:
		at = t.pos + Vector3.UP * UP - Basis(Vector3.UP, yaw) * Vector3.FORWARD * BACK
		# looking up at something swings the camera down behind the tank
		at.y -= clampf(pitch, 0.0, 0.45) * 5.0
		at.y = maxf(at.y, float(director.ground.call(at)) + 0.8)
	near = 0.3 if sight else 0.1
	var jolt := sin(_shake * 47.0) * _shake * 0.012 * (0.3 if sight else 1.0)
	global_transform = Transform3D(line_of * Basis(Vector3.RIGHT, jolt), at)


func jolt() -> void:
	_shake = 1.0


func toggle_sight() -> void:
	sight = not sight
	_show_inside()


## The next seat (VIEW button).
func next_seat() -> void:
	take_seat((seat + 1) % SEATS.size() if not sight else seat)


func take_seat(i: int) -> void:
	sight = false
	seat = i
	look = Vector2.ZERO
	_show_inside()


func seat_name() -> String:
	return "SIGHT" if sight else SEATS[seat]["name"]


func _show_inside() -> void:
	# the map's floating names don't belong inside the tank or in its optics
	if sight or not laying():
		cull_mask &= ~SightDisplay.MAP_LABEL_LAYER
	else:
		cull_mask |= SightDisplay.MAP_LABEL_LAYER
	director.view().set_inside(TankView.Inside.NONE if sight else SEATS[seat]["inside"])


## The sight's line, free of the shake.
func line() -> Vector3:
	return TankBrain.direction(yaw, pitch)
