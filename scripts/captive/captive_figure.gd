class_name CaptiveFigure
extends Node3D
## One of the people in the dugout (models/captive/people.glb): the officer at his table or the guard by the door.
## Rigid pieces on their joints: the body leans from the hips, the head turns and nods, the arms reach for a point
## with two bones. He breathes, blinks, and his mouth follows the voice. Looks to +z; the left is +x.

const PEOPLE := "res://models/captive/people.glb"
const HIPS := Vector3(0, 0.56, 0)
const NECK := Vector3(0, 1.155, -0.005)
const SHOULDER := Vector3(0.185, 1.035, -0.015)
const EYE := Vector3(0.0315, 0.1475, 0.0915)     # from the neck joint
const UPPER := 0.285
const FORE := 0.255

var kind := "Officer"
## Where he wants to be: forward lean, head turn and nod (radians), the wrists [point, fingers' way, palm's way] in his own frame.
var lean := 0.0
var turn := 0.0
var nod := 0.0
var reach := {"L": [], "R": []}
var quick := 4.0                     # how fast he gets there
var mouth := 0.0                     # 0..1

var body := Node3D.new()
var head := Node3D.new()
var hands := {}
var _arms := {}
var _head_mesh: MeshInstance3D
var _jaw := -1
var _lids: Array[Node3D] = []
var _now := {}
var _lean := 0.0
var _turn := 0.0
var _nod := 0.0
var _t := 0.0
var _blink := 2.0
var _mouth := 0.0
static var _mat: StandardMaterial3D
static var _eye_mat: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.78
		_mat.metallic_specular = 0.35
		_eye_mat = _mat.duplicate()
		_eye_mat.roughness = 0.12
		_eye_mat.metallic_specular = 0.6
		_eye_mat.albedo_color = Color(0.62, 0.60, 0.58)          # in the shade of the lids
	return _mat


## A piece of the model file as a new node.
static func piece(of: Node, part: String, mirrored := false) -> MeshInstance3D:
	var from := of.find_child(part, true, false) as MeshInstance3D
	var mi := MeshInstance3D.new()
	mi.name = part
	mi.mesh = from.mesh
	mi.material_override = material()
	mi.lod_bias = 64.0                # always near: the buttons and the belt must not melt
	if mirrored:
		mi.scale.x = -1.0
	return mi


func setup(p_kind: String, people: Node) -> void:
	kind = p_kind
	_t = randf() * 10.0
	body.position = HIPS
	add_child(body)
	var b := piece(people, kind + "_Body")
	b.position = -HIPS
	body.add_child(b)
	head.position = NECK - HIPS
	body.add_child(head)
	_head_mesh = piece(people, kind + "_Head")
	head.add_child(_head_mesh)
	_jaw = _head_mesh.find_blend_shape_by_name("Jaw")
	for s: float in [-1.0, 1.0]:
		var e := piece(people, "Eye")
		e.material_override = _eye_mat
		e.position = EYE * Vector3(s, 1, 1)
		head.add_child(e)
		var lid := MeshInstance3D.new()
		var ball := SphereMesh.new()
		ball.radius = 0.0149
		ball.height = 0.0298
		ball.radial_segments = 16
		ball.rings = 8
		lid.mesh = ball
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.60, 0.43, 0.34)
		m.roughness = 0.8
		lid.material_override = m
		lid.position = e.position
		lid.visible = false
		head.add_child(lid)
		_lids.append(lid)
	for side: String in ["L", "R"]:
		var mirrored := side == "R"
		var up := Node3D.new()
		up.add_child(piece(people, kind + "_Up", mirrored))
		var lo := Node3D.new()
		lo.add_child(piece(people, kind + "_Lo", mirrored))
		var hand := Node3D.new()
		hand.add_child(piece(people, "Guard_Hand" if kind == "Guard" else "Officer_Hand" + side, mirrored))
		for n in [up, lo, hand]:
			body.add_child(n)
		_arms[side] = [up, lo]
		hands[side] = hand


## At once where he wants to be.
func settle() -> void:
	_lean = lean
	_turn = turn
	_nod = nod
	for s: String in reach:
		_now[s] = (reach[s] as Array).duplicate()
	step(0.0)


func step(dt: float) -> void:
	_t += dt
	var k := 1.0 - exp(-dt * quick)
	_lean = lerpf(_lean, lean, k)
	_turn = lerpf(_turn, turn, k)
	_nod = lerpf(_nod, nod, k)
	var breath := sin(_t * 1.5)
	body.rotation = Vector3(_lean + breath * 0.004, 0, sin(_t * 0.43) * 0.006)
	head.rotation = Vector3(_nod - _lean * 0.55 + sin(_t * 0.9) * 0.012, _turn + sin(_t * 0.31) * 0.03, sin(_t * 0.53) * 0.014)
	_mouth = lerpf(_mouth, mouth, 1.0 - exp(-dt * 26.0))
	if _jaw >= 0:
		_head_mesh.set_blend_shape_value(_jaw, _mouth)
	_blink -= dt
	if _blink < -0.12:
		_blink = randf_range(1.6, 4.5)
	for l in _lids:
		l.visible = _blink < 0.0
	for side: String in ["L", "R"]:
		var want: Array = reach[side]
		if want.is_empty():
			continue
		if not _now.has(side) or (_now[side] as Array).is_empty():
			_now[side] = want.duplicate()
		var now: Array = _now[side]
		now[0] = (now[0] as Vector3).lerp(want[0], k)
		now[1] = _toward(now[1], want[1], k)
		now[2] = _toward(now[2], want[2], k)
		_pose(side, now)


static func _toward(a: Vector3, b: Vector3, k: float) -> Vector3:
	var v := a.lerp(b, k)
	return v.normalized() if v.length() > 0.05 else b


## Shoulder, elbow, wrist: the elbow hangs down and out.
func _pose(side: String, now: Array) -> void:
	var s := 1.0 if side == "L" else -1.0
	var to_body := body.transform.affine_inverse()
	var a := SHOULDER * Vector3(s, 1, 1) - HIPS
	var wrist: Vector3 = to_body * (now[0] as Vector3)
	var way := wrist - a
	var d := clampf(way.length(), 0.08, UPPER + FORE - 0.003)
	var dir := way.normalized()
	wrist = a + dir * d
	var x := (UPPER * UPPER - FORE * FORE + d * d) / (2.0 * d)
	var out := Vector3(s * 0.75, -0.55, -0.25)
	out = (out - dir * out.dot(dir)).normalized()
	var elbow := a + dir * x + out * sqrt(maxf(UPPER * UPPER - x * x, 0.0))
	var arm: Array = _arms[side]
	(arm[0] as Node3D).transform = Transform3D(_along(elbow - a, out), a)
	(arm[1] as Node3D).transform = Transform3D(_along(wrist - elbow, out), elbow)
	var fingers: Vector3 = to_body.basis * (now[1] as Vector3)
	var palm: Vector3 = to_body.basis * (now[2] as Vector3)
	(hands[side] as Node3D).transform = Transform3D(_along(fingers, palm), wrist)


## A frame whose -y runs along `way`, with +z as near to `front` as it can be.
static func _along(way: Vector3, front: Vector3) -> Basis:
	var y := -way.normalized()
	var z := front - y * front.dot(y)
	z = z.normalized() if z.length() > 0.01 else y.cross(Vector3.RIGHT).normalized()
	return Basis(y.cross(z), y, z)
