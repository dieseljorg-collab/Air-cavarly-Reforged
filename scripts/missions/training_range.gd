class_name TrainingRange
extends Node3D
## Gunnery lesson targets: plywood boards on posts, in two staggered rows across the range,
## facing south (toward the base). Rounds that strike a board stop there; HITS_TO_DROP hits, or
## a rocket or shell bursting close by, knock it flat. Battlefield.bullet_step / blast_at /
## small_blast pass every round and blast here first (Battlefield.range_targets).

const HITS_TO_DROP := 3
const BOARD := Vector3(3.0, 2.2, 0.12)    # width, height, thickness
const POST_H := 1.0                        # bottom of the board above the ground
const BLAST_REACH := 4.0                   # metres beyond a blast's radius that still topples a board

signal target_down(index: int)

## One per board: {pos (foot, world), box (AABB), hits, down, node, fall (0..1)}.
var targets: Array = []
var _face_mat: StandardMaterial3D
var _down_mat: StandardMaterial3D


func build(center: Vector2, count: int, ground_y: Callable) -> void:
	_face_mat = _mat(Color(0.92, 0.9, 0.82))
	_down_mat = _mat(Color(0.45, 0.42, 0.38))
	var bull := _mat(Color(0.85, 0.15, 0.1))
	var wood := _mat(Color(0.42, 0.3, 0.18))
	var flag := _mat(Color(1.0, 0.45, 0.05))
	var per_row := ceili(count / 2.0)
	for i in count:
		var row := i / per_row
		var k := i % per_row
		var x := center.x + (k - (per_row - 1) * 0.5) * 22.0 + row * 11.0
		var z := center.y - 15.0 + row * 30.0
		var foot := Vector3(x, float(ground_y.call(Vector3(x, 0, z))), z)
		var n := Node3D.new()
		n.name = "Target%d" % i
		n.position = foot
		add_child(n)
		for side in [-1.0, 1.0]:
			_box(n, Vector3(side * BOARD.x * 0.4, (POST_H + BOARD.y) * 0.5, 0.1), Vector3(0.1, POST_H + BOARD.y, 0.1), wood)
		# the board hinges at its foot so it can fall backwards
		var hinge := Node3D.new()
		hinge.name = "Hinge"
		hinge.position = Vector3(0, POST_H, 0)
		n.add_child(hinge)
		var face := _box(hinge, Vector3(0, BOARD.y * 0.5, 0), BOARD, _face_mat)
		face.name = "Face"
		_box(hinge, Vector3(0, BOARD.y * 0.5, BOARD.z * 0.5 + 0.01), Vector3(1.1, 1.1, 0.02), bull)
		_box(hinge, Vector3(0, BOARD.y * 0.5, BOARD.z * 0.5 + 0.02), Vector3(0.4, 0.4, 0.02), _face_mat)
		# an orange marker pole beside each board, to find them from the air
		_box(n, Vector3(BOARD.x * 0.5 + 0.8, 2.5, 0), Vector3(0.15, 5.0, 0.15), flag)
		_box(n, Vector3(BOARD.x * 0.5 + 1.25, 4.6, 0), Vector3(0.9, 0.6, 0.04), flag)
		# a little thicker than the plywood, so a fast round can't slip through between steps
		var box := AABB(foot + Vector3(-BOARD.x * 0.5, POST_H, -0.4), Vector3(BOARD.x, BOARD.y, 0.8))
		targets.append({"pos": foot, "box": box, "hits": 0, "down": false, "node": n, "fall": 0.0})


func down_count() -> int:
	var c := 0
	for t in targets:
		if t["down"]:
			c += 1
	return c


## A round's step from a to b: true if it struck a standing board (the round stops).
func bullet_step(a: Vector3, b: Vector3) -> bool:
	for i in targets.size():
		var t: Dictionary = targets[i]
		if t["down"]:
			continue
		if CombatMath.segment_hits_box(a, b, t["box"]):
			t["hits"] = int(t["hits"]) + 1
			if int(t["hits"]) >= HITS_TO_DROP:
				_drop(i)
			return true
	return false


## Rockets, missiles and shells: boards within reach of the burst go down.
func blast(at: Vector3, radius: float) -> void:
	for i in targets.size():
		var t: Dictionary = targets[i]
		if not t["down"] and (t["box"] as AABB).get_center().distance_to(at) <= radius + BLAST_REACH:
			_drop(i)


func _drop(i: int) -> void:
	var t: Dictionary = targets[i]
	t["down"] = true
	var face := (t["node"] as Node3D).get_node("Hinge/Face") as MeshInstance3D
	face.material_override = _down_mat
	target_down.emit(i)


func _process(dt: float) -> void:
	for t in targets:
		if t["down"] and float(t["fall"]) < 1.0:
			t["fall"] = minf(1.0, float(t["fall"]) + dt * 2.5)
			var hinge := (t["node"] as Node3D).get_node("Hinge") as Node3D
			hinge.rotation.x = -deg_to_rad(85.0) * ease(float(t["fall"]), 0.4)


func _box(parent: Node3D, at: Vector3, s: Vector3, m: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = s
	mi.mesh = bm
	mi.position = at
	mi.material_override = m
	parent.add_child(mi)
	return mi


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = 0.9
	return m
