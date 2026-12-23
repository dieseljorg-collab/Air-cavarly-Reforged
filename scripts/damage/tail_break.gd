class_name TailBreak
extends RefCounted
## Tears the tail off the model: everything behind a cut across the boom comes away as one
## piece of wreckage that tumbles to the ground, smoking, while the rest flies on without it.
##
## Works on any model without preparing it in Blender: a mesh wholly behind the cut goes with
## the tail, a mesh that crosses it (a fuselage modelled in one piece) is split triangle by
## triangle at the cut, which leaves a ragged torn edge. The main rotor is never cut. `restore()`
## puts it all back (FOB repair, reset).

var model: Node3D
var cut_z := 0.0
var debris: TailDebris
var _hidden: Array[Node3D] = []
var _swapped := {}             # MeshInstance3D -> its whole mesh
var _keep: Array[Node] = []    # never cut (the main rotor and what hangs off it)


## `cut_z`: where the boom breaks, model frame (+Z is aft). `keep`: nodes (and all under them)
## that are never cut, such as the main rotor.
func _init(m: Node3D, at_z: float, keep: Array[Node] = []) -> void:
	model = m
	cut_z = at_z
	_keep = keep


func is_broken() -> bool:
	return debris != null


## Breaks it off. `vel`: the aircraft's velocity (world), the wreck keeps it; `ground`: terrain
## height under a world point; `world_parent`: where the wreck lives once it has left.
func tear(world_parent: Node, vel: Vector3, ground: Callable) -> TailDebris:
	if debris != null:
		return debris
	var join := AircraftJoin.of(model)
	if join:
		join.undo()                  # the parts are cut one by one
	var pieces: Array = []          # [mesh, materials, transform in the model frame]
	var to_model := model.global_transform.affine_inverse()
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or not mi.is_visible_in_tree() or _kept(mi):
			continue
		if mi.has_meta("damage_mark"):
			continue                 # bullet holes come along with the mesh they are on
		var xf := to_model * mi.global_transform
		var box := xf * mi.get_aabb()
		if box.end.z <= cut_z:
			continue
		if box.position.z >= cut_z:
			pieces.append([mi.mesh, _materials(mi), xf])
			_carry_marks(mi, pieces, to_model, -INF)
			mi.visible = false
			_hidden.append(mi)
			continue
		var halves := _split(mi.mesh, xf, cut_z)
		if halves.is_empty():
			continue
		var mats := _materials(mi)
		_swapped[mi] = mi.mesh
		mi.mesh = halves[0]
		_rematerial(mi, halves[2], mats)
		pieces.append([halves[1], _pick(mats, halves[3]), xf, halves[4]])
		_hidden.append_array(_carry_marks(mi, pieces, to_model, cut_z))
	debris = TailDebris.new()
	debris.name = "TailWreck"
	world_parent.add_child(debris)
	debris.build(pieces, model.global_transform, cut_z, vel, ground)
	return debris


## Back in one piece.
func restore() -> void:
	for n in _hidden:
		if is_instance_valid(n):
			n.visible = true
	_hidden.clear()
	for mi: MeshInstance3D in _swapped:
		if is_instance_valid(mi):
			mi.mesh = _swapped[mi]
			for i in mi.get_surface_override_material_count():
				mi.set_surface_override_material(i, null)
	_swapped.clear()
	if debris and is_instance_valid(debris):
		debris.queue_free()
	debris = null
	var join := AircraftJoin.of(model)
	if join:
		join.again()


func _kept(n: Node) -> bool:
	for k in _keep:
		if is_instance_valid(k) and (n == k or k.is_ancestor_of(n)):
			return true
	return false


static func _materials(mi: MeshInstance3D) -> Array:
	var out := []
	for i in mi.mesh.get_surface_count():
		out.append(mi.get_active_material(i))
	return out


static func _pick(mats: Array, which: PackedInt32Array) -> Array:
	var out := []
	for i in which:
		out.append(mats[i])
	return out


## The front half keeps only some surfaces: hand each its material again by its old index.
static func _rematerial(mi: MeshInstance3D, which: PackedInt32Array, mats: Array) -> void:
	for j in which.size():
		mi.set_surface_override_material(j, mats[which[j]])


## Bullet holes on the part behind the cut go with the wreck (copies; the originals behind the
## cut are returned so they can be hidden).
static func _carry_marks(mi: MeshInstance3D, pieces: Array, to_model: Transform3D, cut: float) -> Array[Node3D]:
	var gone: Array[Node3D] = []
	for c in mi.get_children():
		if c is MeshInstance3D and c.has_meta("damage_mark") and c.visible:
			var m := c as MeshInstance3D
			var xf: Transform3D = to_model * m.global_transform
			if xf.origin.z > cut:
				pieces.append([m.mesh, [m.material_override], xf])
				if cut > -INF:
					m.visible = false
					gone.append(m)
	return gone


## Splits `mesh` (placed by `xf` in the model frame) at z = `cut`, each triangle going to the side
## its centre is on. Returns [front ArrayMesh, rear ArrayMesh, front surface indices, rear surface
## indices, the rear half's box in the model frame], or [] if every triangle is on one side.
static func _split(mesh: Mesh, xf: Transform3D, cut: float) -> Array:
	var front := ArrayMesh.new()
	var rear := ArrayMesh.new()
	var fi := PackedInt32Array()
	var ri := PackedInt32Array()
	var any_front := false
	var any_rear := false
	var rear_box := AABB()
	var rear_first := true
	for s in mesh.get_surface_count():
		var arr := mesh.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array
		if arr[Mesh.ARRAY_INDEX] != null and (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size() > 0:
			idx = arr[Mesh.ARRAY_INDEX]
		else:
			idx = PackedInt32Array(range(verts.size()))
		var a := PackedInt32Array()
		var b := PackedInt32Array()
		for t in range(0, idx.size() - 2, 3):
			var c := (xf * verts[idx[t]] + xf * verts[idx[t + 1]] + xf * verts[idx[t + 2]]) / 3.0
			var dst := b if c.z > cut else a
			if c.z > cut:
				for k in 3:
					var w := xf * verts[idx[t + k]]
					if rear_first:
						rear_box = AABB(w, Vector3.ZERO)
						rear_first = false
					else:
						rear_box = rear_box.expand(w)
			dst.append(idx[t])
			dst.append(idx[t + 1])
			dst.append(idx[t + 2])
		if not a.is_empty():
			var fa := arr.duplicate()
			fa[Mesh.ARRAY_INDEX] = a
			front.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, fa)
			fi.append(s)
			any_front = true
		if not b.is_empty():
			var ra := arr.duplicate()
			ra[Mesh.ARRAY_INDEX] = b
			rear.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, ra)
			ri.append(s)
			any_rear = true
	if not (any_front and any_rear):
		return []
	return [front, rear, fi, ri, rear_box]
