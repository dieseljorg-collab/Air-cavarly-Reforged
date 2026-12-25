class_name D30Travel
extends RefCounted
## Folds a D-30 howitzer the way it is towed: on its wheels, the two front trails swung back beside the
## rear one and the barrel turned round over them. The vehicle's model stands in the firing position
## (tools/coldwar/d30.py); this moves its parts.

const LIFT := 0.35                   # m the gun stands higher on its wheels
const SLEW_SECONDS := 9.0            # barrel round to the front (GroundFire.SLEW)
const LENGTH := Vector2(-1.15, 3.85) # front and rear end of the folded gun, m aft of its middle
const SPREAD := deg_to_rad(120.0)    # between the trails
const SHUT := deg_to_rad(4.0)        # what is left of it when folded
const APART := 0.27                  # m between their heads when folded
## The turned parts in the middle of the Body, [radius, height]: everything else is a trail.
const CORE := [[0.44, 0.0], [0.44, 0.035], [0.30, 0.055], [0.16, 0.08], [0.13, 0.30], [0.30, 0.32], [0.40, 0.36], [0.40, 0.45], [0.33, 0.47], [0.0, 0.47]]

static var _side := PackedInt32Array()       # per vertex of the Body: 0 stays, -1 / 1 a front trail
static var _whole: Mesh


## `open`: 0 folded, 1 in the firing position. The barrel (see turn) is separate.
static func pose(view: Node3D, open: float) -> void:
	var body := view.find_child("Body", true, false) as MeshInstance3D
	if body == null:
		return
	if not body.has_meta("whole"):
		body.set_meta("whole", body.mesh)
	var whole := body.get_meta("whole") as Mesh
	if open >= 1.0:
		body.mesh = whole
		return
	var out := ArrayMesh.new()
	for s in whole.get_surface_count():
		var arr := whole.surface_get_arrays(s)
		var at: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var nrm: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
		if whole != _whole or _side.size() != at.size():
			_side = _sides(at)
			_whole = whole
		var move := {}
		for k: int in [-1, 1]:
			var turn := Basis(Vector3.UP, -k * (SPREAD - SHUT) * (1.0 - open))
			move[k] = Transform3D(turn, Vector3(k * APART * (1.0 - open), 0, 0))
		for i in at.size():
			if _side[i] != 0:
				at[i] = move[_side[i]] * at[i]
				nrm[i] = move[_side[i]].basis * nrm[i]
		arr[Mesh.ARRAY_VERTEX] = at
		arr[Mesh.ARRAY_NORMAL] = nrm
		arr[Mesh.ARRAY_TANGENT] = null
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
		out.surface_set_material(s, whole.surface_get_material(s))
	body.mesh = out


## The barrel straight to the rear (folded) or left to the crew.
static func turn(view: Node3D, v: VehicleBrain, back: bool) -> void:
	if not back:
		v.lay = Vector2.INF
		return
	v.lay = Vector2(v.heading + PI, 0.0)
	var turret := view.find_child("Turret", true, false) as Node3D
	if turret:
		turret.rotation.y = PI


static func _sides(at: PackedVector3Array) -> PackedInt32Array:
	var out := PackedInt32Array()
	out.resize(at.size())
	for i in at.size():
		var p := at[i]
		var r := Vector2(p.x, p.z).length()
		if CORE.any(func(c: Array) -> bool: return absf(r - c[0]) < 0.002 and absf(p.y - c[1]) < 0.002):
			continue
		var a := atan2(p.x, p.z)                    # 0 aft, + to the right
		if absf(a) > SPREAD * 0.5:
			out[i] = 1 if a > 0.0 else -1
	return out
