extends SceneTree
## Infantry weapon models: godot --headless --path . --script res://tests/weapon_models_test.gd
## Every role on both sides gets its model with Muzzle/SupportHand/Stock markers in sensible
## places, and a Soldier builds with it.

var fails := 0


func _check(ok: bool, what: String) -> void:
	if not ok:
		fails += 1
		print("FAIL ", what)


func _initialize() -> void:
	for team in [SoldierBrain.FRIENDLY, SoldierBrain.ENEMY]:
		for role in SoldierBrain.ROLES.keys():
			var name := WeaponModels.weapon_for(role, team)
			var w := WeaponModels.make(role, team)
			_check(w != null, "%s/%d builds" % [role, team])
			if w == null:
				continue
			var mesh := w.get_node_or_null("Mesh") as MeshInstance3D
			_check(mesh != null and mesh.mesh != null, name + " has a mesh")
			for m in ["Muzzle", "SupportHand", "Stock"]:
				_check(w.get_node_or_null(m) is Marker3D, "%s has %s" % [name, m])
			var muzzle := (w.get_node("Muzzle") as Node3D).position
			var stock := (w.get_node("Stock") as Node3D).position
			# barrel along -Z, muzzle ahead of the grip, stock behind; real overall lengths
			_check(muzzle.z < -0.25 and stock.z > 0.15, "%s points along -Z (muzzle %s stock %s)" % [name, muzzle, stock])
			var length := mesh.get_aabb().size.z
			_check(length > 0.8 and length < 1.5, "%s length %.2f m" % [name, length])
			_check(WeaponModels.marker_position(name, "Muzzle").is_equal_approx(muzzle), name + " marker_position")
			print("%-9s %-15s %-9s %.3f m, %d surfaces" % ["friendly" if team == 0 else "enemy", role, name, length, mesh.mesh.get_surface_count()])
			w.free()
	var rpg := WeaponModels.make("rpg", SoldierBrain.ENEMY)
	_check(rpg.get_node_or_null("Mesh/Round") is MeshInstance3D, "RPG-7 has its round")
	rpg.free()
	_soldier.call_deferred()


func _soldier() -> void:
	await process_frame
	# soldiers build with their weapons and hide the PG-7V while reloading
	var b := SoldierBrain.new(1, SoldierBrain.ENEMY, Vector3.ZERO)
	b.set_role("rpg")
	var s := Soldier.new(b)
	root.add_child(s)
	_check(s.find_child("Weapon_RPG7", true, false) != null, "enemy RPG soldier carries an RPG7")
	b.mag = 0
	s.sync(0.016, Transform3D.IDENTITY, false)
	_check(not (s.find_child("Round", true, false) as Node3D).visible, "round hidden while reloading")
	s.queue_free()
	print("weapon_models_test: ", "OK" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
