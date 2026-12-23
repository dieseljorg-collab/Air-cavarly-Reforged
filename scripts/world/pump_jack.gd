class_name PumpJack
extends Node3D
## A nodding-donkey oil pump. The model's moving parts (tools/oilfield/build_oilfield.py) are turned
## by the real linkage: the crank goes round at a steady rate, the pitman arms join its pin to the
## tail of the walking beam, and the horse head on the other end lifts and drops the polished rod
## on its bridle. Only moves while someone is near enough to see it.

const MODEL := "res://models/oilfield/pump_jack.glb"
const SCALE := 1.7
const CRANK := 0.29 * SCALE               # shaft to crank pin
const TAIL := Vector2(0.83, -0.63) * SCALE        # bearing to the beam's tail, as modelled (head up)
const PITMAN := 1.62 * SCALE              # crank pin to the beam's tail
const PITMAN_MODELLED := 1.23 * SCALE     # ... in the model, whose arms are drawn out to fit
const HEAD := 2.19 * SCALE                # bearing to the bridle
const MID_TURN := 0.33                    # how far the beam is turned from the modelled pose in mid-stroke
const SEEN := 700.0                       # metres: beyond this it stands still
const DRAWN := 1800.0

static var _scene: PackedScene

var rate := 0.9                           # radians a second (about nine strokes a minute)
var phase := 0.0
var running := true

var _beam: Node3D
var _crank: Node3D
var _pitman: Node3D
var _rod: Node3D
var _cable: MeshInstance3D
var _rod_y := 0.0
var _beam_rest := TAIL.angle()


func _ready() -> void:
	if _scene == null:
		_scene = load(MODEL)
	var m := _scene.instantiate()
	add_child(m)
	_beam = m.get_node("Beam")
	_crank = m.get_node("Crank")
	_pitman = m.get_node("Pitman")
	_rod = m.get_node("Rod")
	_rod_y = _rod.position.y
	var cable := BoxMesh.new()
	cable.size = Vector3(0.05, 1.0, 0.16)
	var mat := StandardMaterial3D.new()
	mat.albedo_color = Color(0.13, 0.12, 0.11)
	mat.roughness = 0.6
	cable.material = mat
	_cable = MeshInstance3D.new()
	_cable.mesh = cable
	add_child(_cable)
	for mi: MeshInstance3D in find_children("*", "MeshInstance3D", true, false):
		mi.visibility_range_end = DRAWN
		mi.visibility_range_end_margin = 60.0
	pose(phase)


func _process(dt: float) -> void:
	if not running:
		return
	var cam := get_viewport().get_camera_3d()
	if cam and cam.global_position.distance_squared_to(global_position) > SEEN * SEEN:
		return
	phase = fmod(phase + rate * dt, TAU)
	pose(phase)


## Put every part where it is with the crank at `a` radians (0: pin straight out from the beam).
func pose(a: float) -> void:
	var bearing := Vector2(_beam.position.x, _beam.position.y)
	var shaft := Vector2(_crank.position.x, _crank.position.y)
	var pin := shaft + Vector2.from_angle(a) * CRANK
	# the tail is where the circle round the bearing meets the circle round the pin
	var d := pin - bearing
	var len := d.length()
	var r := TAIL.length()
	var along := (r * r - PITMAN * PITMAN + len * len) / (2.0 * len)
	var off := sqrt(maxf(0.0, r * r - along * along))
	var u := d / len
	var tail := bearing + u * along + Vector2(-u.y, u.x) * off
	var beam_turn := (tail - bearing).angle() - _beam_rest
	_beam.rotation.z = beam_turn
	_crank.rotation.z = a - PI
	_pitman.position.x = pin.x
	_pitman.position.y = pin.y
	# the arms as modelled lean from the pin (3.95, 1.72) to the tail (3.24, 2.73)
	var rest := Vector2(-0.71, 1.01).angle()
	var stretch := Basis(Vector3.BACK, (tail - pin).angle()) * Basis.from_scale(Vector3(PITMAN / PITMAN_MODELLED, 1, 1))
	_pitman.basis = stretch * Basis(Vector3.BACK, -rest)
	# the head's rim is an arc round the bearing, so the rod goes up by the arc it winds in
	_rod.position.y = _rod_y - 0.13 * SCALE - HEAD * (beam_turn - MID_TURN)
	var top := bearing.y
	var clamp_y := _rod.position.y + (2.88 - 0.99) * SCALE
	_cable.position = Vector3(_rod.position.x, (top + clamp_y) * 0.5, _rod.position.z)
	_cable.scale.y = maxf(0.05, top - clamp_y)
