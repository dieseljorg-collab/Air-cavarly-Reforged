extends SceneTree
## The Mi-35M: godot --headless --path . --script res://tests/mi35_test.gd
## Model and clips load (rotors, both cabin doors in two halves, the sticks), the GSh-23V works as
## the gunner's station (view from his head, 23 mm rounds forward), two B-8V20 and eight Ataka are
## fitted and a fired Ataka leaves its tube, the Ataka follows the sight, the crew plates stop
## 12.7 mm, the crew sit inside the hull, and old saves that picked the Mi-24A get the Mi-35M.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var d := AircraftDef.by_id("mi35")
	_check("mi35 is in the menu order", AircraftDef.ORDER.has("mi35"))
	_check("the old Mi-24A is gone from the menu", not AircraftDef.ORDER.has("mi24a"))
	_check("a save that picked the Mi-24A gets the Mi-35M", AircraftDef.by_id("mi24a").id == "mi35")
	_check("mi35 glb present", d.available())
	var h := Helicopter.new()
	h.def = d
	h.spawn = Vector3(0, 100, 0)
	root.add_child(h)
	h.fm.ground_height = func(_p: Vector3) -> float: return 0.0
	h.fm.reset(Vector3(0, 100, 0))
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	var inv := h.model.global_transform.affine_inverse()

	# clips
	for c in ["Rotor_Spin", "TailRotor_Spin", "CabinDoor_L_Open", "CabinDoor_R_Open", "Cyclic_Pitch", "Cyclic_Roll", "Collective"]:
		_check("clip %s" % c, h.anim.has(c))
	var rotor := h.model.find_child("Mi35_MainRotor", true, false) as Node3D
	var tail := h.model.find_child("Mi35_TailRotor", true, false) as Node3D
	_check("rotor nodes", rotor != null and tail != null)
	var hub := h.model.find_child("Mi35_TailRotor_Spin", true, false) as Node3D
	var r0 := hub.quaternion
	h.anim.set_value("TailRotor_Spin", 0.05)
	h.anim.apply()
	var axis := (r0.inverse() * hub.quaternion).get_axis()
	_check("tail rotor turns about the model's X axis (%s)" % axis, absf(axis.x) > 0.95)
	_check("tail rotor on the port side", (inv * hub.global_position).x < -0.4)
	var rs := h.model.find_child("Mi35_Rotor_Spin", true, false) as Node3D
	var m0 := rs.quaternion
	h.anim.set_value("Rotor_Spin", 0.1)
	h.anim.apply()
	var maxis := (m0.inverse() * rs.quaternion).get_axis()
	_check("main rotor turns about the mast (%s)" % maxis, absf(maxis.y) > 0.95)
	_check("main rotor hub at the preset's centre", absf((inv * rs.global_position).y - d.flight["main_rotor_center"].y) < 0.05)
	for side in ["R", "L"]:
		var up := h.model.find_child("Mi35_CabinDoor_Up_" + side, true, false) as Node3D
		var low := h.model.find_child("Mi35_CabinDoor_Low_" + side, true, false) as Node3D
		_check("cabin door halves %s" % side, up != null and low != null)
		if up == null or low == null:
			continue
		var s := 1.0 if side == "R" else -1.0
		var au := _mesh_centre(up, inv)
		var al := _mesh_centre(low, inv)
		h.anim.set_value("CabinDoor_%s_Open" % side, 1.0)
		h.anim.apply()
		var bu := _mesh_centre(up, inv)
		var bl := _mesh_centre(low, inv)
		print("door %s upper %s -> %s, lower %s -> %s" % [side, au, bu, al, bl])
		_check("%s upper half swings up and out" % side, bu.y > au.y + 0.1 and (bu.x - au.x) * s > 0.1)
		_check("%s lower half swings down and out" % side, bl.y < al.y - 0.1 and (bl.x - al.x) * s > 0.1)
		h.anim.set_value("CabinDoor_%s_Open" % side, 0.0)
		h.anim.apply()

	# the crew: inside the hull, the pilot above and behind the gunner
	var pilot := h.model.find_child("Mi35_Pilot", true, false) as Node3D
	var gunner := h.model.find_child("DoorGunner_L", true, false) as Node3D
	_check("pilot and gunner in the model", pilot != null and gunner != null)
	_check("pilot's eye above and behind the gunner's", d.cockpit_eye.y > d.gun["eye"].y + 0.3 and d.cockpit_eye.z > d.gun["eye"].z + 0.8)

	# nose gun = gunner station L, labelled NOSE
	_check("one gun station (L)", h.guns.available() and h.guns.guns.has("L") and not h.guns.guns.has("R"))
	_check("station named NOSE", h.guns.labels.get("L") == "NOSE")
	var g: DoorGunner = h.guns.guns.get("L")
	if g:
		_check("470 rounds of 23x115", g.ammo == 470 and g.round_id == "23x115")
		h.guns.set_station("L")
		var eye := h.guns.eye_transform()
		var eye_m := inv * eye.origin
		_check("view from the gunner's head in the front seat (%s)" % eye_m, eye_m.distance_to(d.gun["eye"]) < 0.05)
		_check("gun looks ahead at rest", (-eye.basis.z).dot(-h.global_transform.basis.z) > 0.95)
		var muzzle := g.pitch_node.global_transform * g.muzzle
		var mm := inv * muzzle
		_check("muzzle in front of the nose under the chin (%s)" % mm, mm.z < -6.0 and mm.y > 0.3 and mm.y < 1.1)
		g.aim(Vector2(-10000, 0))
		g.update(0.016, false, Vector3.ZERO, null)
		_check("swings 60 deg to the left", absf(rad_to_deg(g.yaw) - 60.0) < 0.5)
		var flash := h.model.find_child("DoorGun_Flash_L", true, false) as Node3D
		_check("muzzle flash hidden at rest", flash == null or not flash.visible)
		h.guns.set_station("")

	# rockets and missiles
	_check("2 B-8V20 x 20", d.rocket_muzzles.size() == 2 and d.rockets_per_pod == 20)
	_check("8 Ataka", h.missiles.has_missiles() and h.missiles.left == 8)
	for i in 8:
		var n := h.model.find_child("Mi35_Ataka_%d" % (i + 1), true, false) as Node3D
		_check("Ataka %d on its tube node near its muzzle" % (i + 1), n != null and _mesh_front(n, inv).distance_to(d.missile_muzzles[i]) < 0.3)
	var target := Vector3(0, 0, -2000)
	var hit_at: Array = []
	h.missiles.ground_height = h.fm.ground_height
	h.missiles.blast = func(at: Vector3, _r: float, _dmg: float, _from: Vector3) -> void: hit_at.append(at)
	var aim := func() -> void:
		var s: Array = h.missiles.sight()
		h.fm.basis = Basis.looking_at(((target - (s[0] as Vector3)).normalized()), Vector3.UP)
		h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	aim.call()
	var first := h.model.find_child("Mi35_Ataka_1", true, false) as Node3D
	_check("Ataka fires", h.missiles.fire() == "" and h.missiles.left == 7)
	_check("the fired Ataka leaves its tube", first != null and not first.visible)
	var t := 0.0
	while hit_at.is_empty() and t < 25.0:
		aim.call()
		h.missiles.step(1.0 / 60.0)
		t += 1.0 / 60.0
	print("Ataka impact after %.1f s at %s" % [t, hit_at[0] if not hit_at.is_empty() else "none"])
	_check("Ataka hits within 6 m of the sight point", not hit_at.is_empty() and (hit_at[0] as Vector3).distance_to(target) < 6.0)

	# armour: the crew tub
	var dm := HeliDamageModel.from_file(d.damage_path)
	var plate := {}
	for z in dm.zones:
		if z.id == "pilot":
			plate = {"plate": z.plate_mm, "faces": z.plate_faces}
	_check("pilot plated 25 mm on every face", plate.get("plate", 0.0) >= 25.0 and (plate.get("faces", []) as Array).size() == 6)
	_check("cabin interior", h.model.find_child("Mi35_Cabin_Interior", true, false) != null)
	_check("glass named so it cracks", h.model.find_child("Mi35_Glass", true, false) != null)
	_check("gunner sight made for the Hind", h.sight != null)
	print("mi35 test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


## Middle of a mesh node's box, in the model frame.
func _mesh_centre(n: Node3D, inv: Transform3D) -> Vector3:
	var mi := n as MeshInstance3D
	if mi == null:
		mi = n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var a := mi.get_aabb()
	return inv * (mi.global_transform * a.get_center())


## Front end (-Z) of a mesh node's box, in the model frame.
func _mesh_front(n: Node3D, inv: Transform3D) -> Vector3:
	var mi := n as MeshInstance3D
	if mi == null:
		mi = n.find_children("*", "MeshInstance3D", true, false)[0] as MeshInstance3D
	var a := mi.get_aabb()
	var c := a.get_center()
	return inv * (mi.global_transform * Vector3(c.x, c.y, a.position.z))
