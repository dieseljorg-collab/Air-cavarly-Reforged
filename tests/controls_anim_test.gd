extends SceneTree
## Every helicopter's cockpit has a cyclic, collective and pedals that move the right way, and the
## pilot's hands and feet go with them.
## godot --headless --path . --script res://tests/controls_anim_test.gd
var fails := 0


func check(ok: bool, what: String) -> void:
	print("PASS " if ok else "FAIL ", what)
	if not ok:
		fails += 1


func _mid(n: Node3D, root_node: Node3D) -> Vector3:
	var x := Transform3D.IDENTITY
	var p: Node = n
	while p != root_node:
		x = (p as Node3D).transform * x
		p = p.get_parent()
	return x * (n as MeshInstance3D).get_aabb().get_center()


## The point of `n` farthest from its pivot in the rest pose, carried along as it moves.
func _where(n: Node3D, local: Vector3, root_node: Node3D) -> Vector3:
	var x := Transform3D.IDENTITY
	var p: Node = n
	while p != root_node:
		x = (p as Node3D).transform * x
		p = p.get_parent()
	return x * local


func _initialize() -> void:
	for id in ["uh60", "ch47", "mi8", "mi17", "mi35", "gazelle", "ah6", "mh6", "uh1b", "uh1y", "ah64", "ah1z"]:
		var def := AircraftDef.by_id(id)
		if id == "uh1b" and not def.model_path.contains("huey"):
			print("SKIP uh1b (encrypted model not unpacked)")
			continue
		var model: Node3D = load(def.model_path).instantiate()
		var anim := HeliAnimator.new(model)
		for c in ["Cyclic_Pitch", "Cyclic_Roll", "Collective", "Pedals"]:
			check(anim.has(c), "%s has %s" % [id, c])
		var tag := "R" if def.cockpit_eye.x > -0.1 else "L"
		var cyc := model.find_children("*_Cyclic_" + tag, "MeshInstance3D", true, false)
		var col := model.find_children("*_Collective_" + tag, "MeshInstance3D", true, false)
		if col.is_empty():
			col = model.find_children("*_Collective_C", "MeshInstance3D", true, false)
		check(cyc.size() == 1 and col.size() == 1, "%s: one stick and one lever for the pilot" % id)
		if cyc.is_empty() or col.is_empty():
			continue
		var stick: MeshInstance3D = cyc[0]
		var lever: MeshInstance3D = col[0]
		var top := stick.get_aabb().get_center() * Vector3(1, 2, 1)
		var tip := lever.get_aabb().position + lever.get_aabb().size * Vector3(0.5, 1.0, 0.0)
		var hands: Array[Node] = model.find_children(def.cockpit_hide[0] + "_*ArmR*", "MeshInstance3D", true, false)
		var hand: MeshInstance3D = null
		for h in hands:
			if String(h.name).ends_with("Lo") or String(h.name).ends_with("ForeArmR"):
				hand = h
		check(hand != null, "%s: the pilot has a right forearm" % id)
		# the hand's own point nearest the grip, followed through the stick's travel
		anim.set_value("Cyclic_Pitch", 0.5)
		anim.apply()
		var rest := _where(stick, top, model)
		var hold := _local(hand, rest, model) if hand else Vector3.ZERO
		var at := {}
		var hat := {}
		for v in [0.0, 1.0]:
			anim.set_value("Cyclic_Pitch", v)
			anim.apply()
			at[v] = _where(stick, top, model)
			hat[v] = _where(hand, hold, model) if hand else Vector3.ZERO
		anim.set_value("Cyclic_Pitch", 0.5)
		check(at[0.0].z < rest.z - 0.03 and at[1.0].z > rest.z + 0.03, "%s: stick goes forward and back (%.3f, %.3f)" % [id, at[0.0].z - rest.z, at[1.0].z - rest.z])
		check(at[0.0].distance_to(hat[0.0]) < 0.03 and at[1.0].distance_to(hat[1.0]) < 0.03, "%s: the hand stays on it (%.3f, %.3f)" % [id, at[0.0].distance_to(hat[0.0]), at[1.0].distance_to(hat[1.0])])
		anim.set_value("Cyclic_Roll", 1.0)
		anim.apply()
		check(_where(stick, top, model).x > rest.x + 0.03, "%s: stick right goes right" % id)
		anim.set_value("Cyclic_Roll", 0.5)
		var low := _where(lever, tip, model)
		anim.set_value("Collective", 1.0)
		anim.apply()
		check(_where(lever, tip, model).y > low.y + 0.03 or id == "gazelle" and _where(lever, tip, model).z > low.z + 0.02, "%s: lever comes up" % id)
		var foot := model.find_child(def.cockpit_hide[0] + "_LegR_Lo", true, false) as MeshInstance3D
		if foot == null:
			foot = model.find_child(def.cockpit_hide[0] + "_ShinR", true, false) as MeshInstance3D
		check(foot != null, "%s: the pilot has a right foot" % id)
		if foot:
			var ab := foot.get_aabb()
			var toe := Vector3(ab.get_center().x, ab.position.y, ab.position.z)
			var z := {}
			for v in [0.0, 1.0]:
				anim.set_value("Pedals", v)
				anim.apply()
				z[v] = _where(foot, toe, model).z
			check(z[1.0] < z[0.0] - 0.03, "%s: right pedal pushes the right foot forward (%.3f)" % [id, z[1.0] - z[0.0]])
		model.free()
	print("ALL PASS" if fails == 0 else "FAILURES: %d" % fails)
	quit(1 if fails else 0)


func _local(n: Node3D, p: Vector3, root_node: Node3D) -> Vector3:
	var x := Transform3D.IDENTITY
	var q: Node = n
	while q != root_node:
		x = (q as Node3D).transform * x
		q = q.get_parent()
	return x.affine_inverse() * p
