extends SceneTree
## Every rotary gun in the game turns in place about the line it fires along: the cluster lies fore
## and aft, stays on its bearing and never swings out of the space it takes up at rest.
## Guns with one barrel don't turn at all.
## godot --headless --path . --script res://tests/gun_spin_test.gd
var fails := 0


func _check(label: String, ok: bool) -> void:
	print("  ok  " if ok else "FAIL  ", label)
	if not ok:
		fails += 1


func _initialize() -> void:
	_main.call_deferred()


## The cluster's box in `space`, measured from its corners' real vertices.
func _box(n: Node3D, space: Node3D) -> AABB:
	var out := AABB()
	var first := true
	var meshes: Array = n.find_children("*", "MeshInstance3D", true, false)
	if n is MeshInstance3D:
		meshes.append(n)
	for m: MeshInstance3D in meshes:
		var to := space.global_transform.affine_inverse() * m.global_transform
		for v in m.mesh.get_faces():
			if first:
				out = AABB(to * v, Vector3.ZERO)
				first = false
			else:
				out = out.expand(to * v)
	return out


func _steady(label: String, n: Node3D, turn: Callable) -> void:
	var space := n.get_parent_node_3d()
	var rest := _box(n, space)
	var long := rest.size.z > 3.0 * maxf(rest.size.x, rest.size.y)
	_check("%s lies fore and aft (%.2f x %.2f x %.2f m)" % [label, rest.size.x, rest.size.y, rest.size.z], long)
	var before := n.transform.basis
	var off := 0.0
	for i in 12:
		turn.call()
		var b := _box(n, space)
		off = maxf(off, maxf((b.position - rest.position).abs()[(b.position - rest.position).abs().max_axis_index()],
			(b.end - rest.end).abs()[(b.end - rest.end).abs().max_axis_index()]))
	_check("%s turns" % label, not n.transform.basis.is_equal_approx(before))
	_check("%s turns in place (strays %.1f mm)" % [label, off * 1000.0], off < 0.012)


func _main() -> void:
	for id in AircraftDef.ORDER:
		var h := Helicopter.new()
		h.def = AircraftDef.by_id(id)
		root.add_child(h)
		h.fm.ground_height = func(_p: Vector3) -> float: return 0.0
		h.fm.reset(Vector3(0, 100, 0))
		h.global_transform = Transform3D(Basis.IDENTITY, Vector3(0, 100, 0))
		for b: Node3D in h.cannon._spinners:
			h.cannon._spin = 1.0
			_steady("%s %s" % [id, b.name], b, func() -> void: h.cannon.update(0.011, true, Vector3.ZERO))
		for g: DoorGunner in h.guns.guns.values():
			if g.barrels == null:
				continue
			var label := "%s %s" % [id, g.barrels.name]
			if g.barrel_revs > 0.0:
				_steady(label, g.barrels, func() -> void: g.update(0.011, true, Vector3.ZERO, null))
			else:
				var at := g.barrels.transform
				for i in 12:
					g.update(0.011, true, Vector3.ZERO, null)
				_check("%s, one barrel, stays still" % label, g.barrels.transform.is_equal_approx(at))
		h.free()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
