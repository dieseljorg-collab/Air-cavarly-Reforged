class_name CrewFigure
extends RefCounted
## One of the seated crew built from rigid parts (the pilots, and the gunner in a gunship's front
## seat): a body "X" with "X_ArmL_Up" > "X_ArmL_Lo" and the like. Healthy, the aircraft's own
## animations move his hands. Hurt, this bends him: a jolt when he is hit; wounded he sits hunched
## with a hand pressed on the wound; dead he slumps in his straps, head down and arms limp, and
## sways as the aircraft moves. The legs stay where they are.
##
## The head is part of the body mesh. It is cut off as a piece of its own only once he is hurt, so
## a healthy crew costs nothing.

enum State { OK, WOUNDED, DEAD }

const NECK := 0.27                 # m from the top of the helmet down to the neck
const WOUND := Vector3(0.05, 0.34, -0.17)      # from the hips, in the body: where the hand goes
const SPRING := 26.0
const DAMP := 5.5

var body: MeshInstance3D
var state := State.OK
## His hands stay on the controls when he is only wounded: the left holds the wound, the right flies.
var flying := false
var _parent: Node3D
var _rest: Transform3D
var _pivot: Vector3                # his hips, in the parent's frame
var _arms: Array = []              # {up, lo, elbow, hand (in lo), side}
var _whole: Mesh
var _torso: ArrayMesh
var _head: MeshInstance3D
var _neck: Vector3                 # in the body's frame
var _stain: MeshInstance3D
var _lean := Vector2.ZERO          # forward, to the right (rad)
var _lean_v := Vector2.ZERO
var _nod := 0.0
var _hands := 0.0                  # 0 = where the animation has them .. 1 = the pose's
var _t := 0.0
var _bent := false
static var _cut := {}              # body mesh -> [torso, head]


static func find(model: Node3D, part: String) -> CrewFigure:
	var b := model.find_child(part, true, false) as MeshInstance3D
	if b == null or b.mesh == null or b.skin != null:
		return null
	var f := CrewFigure.new()
	f.body = b
	f._whole = b.mesh
	f._parent = b.get_parent_node_3d()
	f._rest = b.transform
	var box := b.transform * b.mesh.get_aabb()
	f._pivot = Vector3(box.get_center().x, box.position.y + 0.08, box.get_center().z)
	var own := b.mesh.get_aabb()
	f._neck = Vector3(own.get_center().x, own.end.y - NECK, own.get_center().z)
	for s: String in ["L", "R"]:
		var up := model.find_child("%s_Arm%s_Up" % [part, s], true, false) as MeshInstance3D
		var lo := model.find_child("%s_Arm%s_Lo" % [part, s], true, false) as MeshInstance3D
		if up and lo and lo.get_parent() == up and lo.mesh:
			f._arms.append({"up": up, "lo": lo, "side": -1.0 if s == "L" else 1.0, "hand": _far_end(lo.mesh)})
	return f


## The hand: the part of the forearm furthest from the elbow (its origin).
static func _far_end(mesh: Mesh) -> Vector3:
	var best := Vector3(0, 0, -0.3)
	var far := 0.0
	var box := mesh.get_aabb()
	for i in 8:
		far = maxf(far, box.get_endpoint(i).length())
	var sum := Vector3.ZERO
	var n := 0
	for v in mesh.get_faces():
		if v.length() > far * 0.72:
			sum += v
			n += 1
	return sum / n if n > 0 else best


## Everything of him that is posed here (AircraftJoin has to keep it apart).
func parts() -> Array:
	var out: Array = [body]
	for a: Dictionary in _arms:
		out.append_array([a["up"], a["lo"]])
	return out


func bent() -> bool:
	return _bent


## A round (or a hard knock) just struck him.
func jolt(strength := 1.0) -> void:
	_lean_v += Vector2(-2.6, 1.2 if randf() < 0.5 else -1.2) * strength


## Let the animations put the arms back before they are bent again. Call before anim.apply().
func release(anim: HeliAnimator) -> void:
	if _bent:
		for a: Dictionary in _arms:
			# an animation may turn an arm without placing it, so undo the bend first
			(a["up"] as Node3D).transform = a["up0"]
			(a["lo"] as Node3D).transform = a["lo0"]
			anim.repose(a["up"])
			anim.repose(a["lo"])


## Call after anim.apply(). `up`: the sky, in the aircraft's frame (it banks: a dead man sways).
func update(dt: float, up: Vector3) -> void:
	if state == State.OK and not _bent and _lean_v == Vector2.ZERO:
		return
	if not is_instance_valid(body):
		return
	_t += dt
	var want := Vector2.ZERO
	var nod := 0.0
	var hands := 0.0
	match state:
		State.WOUNDED:
			# hunched, breathing hard, a stab of pain now and then
			var pain := pow(maxf(0.0, sin(_t * 1.3)), 24.0)
			want = Vector2(0.20 + 0.02 * sin(_t * 3.1) + 0.10 * pain, 0.10 if flying else -0.13)
			nod = 0.30 + 0.05 * sin(_t * 3.1 + 0.6) + 0.25 * pain
			hands = 1.0
		State.DEAD:
			want = Vector2(0.44 + clampf(up.z, -0.6, 0.6) * -0.5, 0.17 - clampf(up.x, -0.8, 0.8) * 0.5)
			nod = 0.75
			hands = 1.0
	dt = minf(dt, 0.05)
	var limp := 0.55 if state == State.DEAD else 1.0
	_lean_v += ((want - _lean) * SPRING * limp - _lean_v * DAMP * limp) * dt
	_lean += _lean_v * dt
	_lean = Vector2(clampf(_lean.x, -0.25, 0.72), clampf(_lean.y, -0.5, 0.5))
	_nod = lerpf(_nod, nod, 1.0 - exp(-dt * 4.0))
	_hands = move_toward(_hands, hands, dt / 0.5)
	if state == State.OK and _lean.length() < 0.004 and _lean_v.length() < 0.02 and _nod < 0.01 and _hands == 0.0:
		_straight()
		return
	_bend()


func _bend() -> void:
	if not _bent:
		_bent = true
		_split()
	var r := Basis(Vector3.BACK, -_lean.y) * Basis(Vector3.RIGHT, -_lean.x)
	var tilt := Transform3D(r, _pivot - r * _pivot)
	body.transform = tilt * _rest
	_show_pieces()
	_head.transform = Transform3D(Basis(Vector3.RIGHT, -_nod) * Basis(Vector3.BACK, -_lean.y * 0.8), _neck)
	for a: Dictionary in _arms:
		_pose_arm(a, tilt)


func _pose_arm(a: Dictionary, tilt: Transform3D) -> void:
	var up: MeshInstance3D = a["up"]
	var lo: MeshInstance3D = a["lo"]
	var holder := up.get_parent_node_3d()
	var on_body := holder == body
	# the parent's frame throughout; an arm that hangs on the body has already come along
	var out := body.transform if on_body else Transform3D.IDENTITY
	a["up0"] = up.transform          # where the animation has it; release() puts it back
	a["lo0"] = lo.transform
	var up0: Transform3D = out * (a["up0"] as Transform3D)
	var lo0: Transform3D = a["lo0"]
	var hand0 := up0 * (lo0 * (a["hand"] as Vector3))
	var shoulder := up0.origin if on_body else tilt * up0.origin
	var side: float = a["side"]
	var goal := hand0
	if state == State.DEAD:
		goal = _pivot + Vector3(side * 0.17, 0.10, -0.30 + 0.05 * side)      # in his lap
	elif state == State.WOUNDED:
		if side < 0.0:
			goal = tilt * (_pivot + WOUND)
		elif not flying:
			goal = _pivot + Vector3(side * 0.16, 0.12, -0.34)
	goal = hand0.lerp(goal, smoothstep(0.0, 1.0, _hands))
	# two bones: shoulder, elbow, hand
	var elbow0 := up0 * lo0.origin
	var l1 := up0.origin.distance_to(elbow0)
	var l2 := elbow0.distance_to(hand0)
	var way := goal - shoulder
	var d := clampf(way.length(), absf(l1 - l2) + 0.01, l1 + l2 - 0.004)
	var dir := way.normalized()
	var x := (l1 * l1 - l2 * l2 + d * d) / (2.0 * d)
	var out_way := Vector3(side * 0.8, -0.7, 0.35)          # elbows point down and out
	out_way = (out_way - dir * out_way.dot(dir)).normalized()
	var elbow := shoulder + dir * x + out_way * sqrt(maxf(l1 * l1 - x * x, 0.0))
	var hand := shoulder + dir * d
	var b1 := Basis(_arc(elbow0 - up0.origin, elbow - shoulder)) * up0.basis
	var up1 := Transform3D(b1, shoulder)
	var lo1 := up1 * lo0
	var b2 := Basis(_arc(lo1 * (a["hand"] as Vector3) - lo1.origin, hand - lo1.origin)) * lo1.basis
	up.transform = out.affine_inverse() * up1
	lo.transform = up1.affine_inverse() * Transform3D(b2, lo1.origin)


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	if from.length() < 1e-5 or to.length() < 1e-5:
		return Quaternion.IDENTITY
	var f := from.normalized()
	var t := to.normalized()
	var c := f.dot(t)
	if c > 0.99999:
		return Quaternion.IDENTITY
	if c < -0.99999:
		return Quaternion(f.cross(Vector3.RIGHT if absf(f.x) < 0.9 else Vector3.UP).normalized(), PI)
	return Quaternion(f, t)


## Sitting straight again (patched up at the base, or a new man in the seat).
func _straight() -> void:
	_bent = false
	_lean = Vector2.ZERO
	_lean_v = Vector2.ZERO
	_nod = 0.0
	body.transform = _rest
	body.mesh = _whole
	_head.visible = false
	_stain.visible = false
	var joined := false
	for c in body.get_children():
		if c.has_meta("joined"):
			(c as Node3D).visible = true
			joined = true
	if joined:
		body.layers = 0             # the joined copy draws him


## His own two pieces are drawn, not the copy AircraftJoin made of him sitting straight.
func _show_pieces() -> void:
	if body.mesh != _torso:
		body.mesh = _torso
	for c in body.get_children():
		if c.has_meta("joined"):
			(c as Node3D).visible = false
			if body.layers == 0:
				body.layers = 1
	_head.layers = body.layers
	_head.visible = true
	_stain.layers = body.layers
	_stain.visible = state != State.OK


func _split() -> void:
	if _head:
		return
	if not _cut.has(_whole):
		_cut[_whole] = [_piece(false), _piece(true)]
	_torso = _cut[_whole][0]
	_head = MeshInstance3D.new()
	_head.name = "CrewHead"
	_head.set_meta("damage_mark", true)       # AircraftJoin leaves it alone
	_head.mesh = _cut[_whole][1]
	body.add_child(_head)
	# blood where the hand goes
	_stain = MeshInstance3D.new()
	_stain.name = "CrewWound"
	_stain.set_meta("damage_mark", true)
	var s := SphereMesh.new()
	s.radius = 0.075
	s.height = 0.15
	s.radial_segments = 10
	s.rings = 5
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.20, 0.015, 0.012)
	m.roughness = 0.45
	s.material = m
	_stain.mesh = s
	var front := _rest.affine_inverse() * (_pivot + Vector3(WOUND.x, WOUND.y - 0.03, -0.135))
	_stain.transform = Transform3D(Basis.from_scale(Vector3(1.0, 1.25, 0.28)), front)
	body.add_child(_stain)


## The body's triangles above (or below) the neck; the head turns about the neck.
func _piece(head: bool) -> ArrayMesh:
	var out := ArrayMesh.new()
	for s in _whole.get_surface_count():
		var arr := _whole.surface_get_arrays(s)
		var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(v.size())
			for i in v.size():
				idx[i] = i
		var keep := PackedInt32Array()
		for t in range(0, idx.size() - 2, 3):
			if ((v[idx[t]].y + v[idx[t + 1]].y + v[idx[t + 2]].y) / 3.0 > _neck.y) == head:
				keep.append(idx[t])
				keep.append(idx[t + 1])
				keep.append(idx[t + 2])
		if keep.is_empty():
			continue
		if head:
			for i in v.size():
				v[i] -= _neck
			arr[Mesh.ARRAY_VERTEX] = v
		arr[Mesh.ARRAY_INDEX] = keep
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(out.get_surface_count() - 1, body.get_active_material(s))
	return out
