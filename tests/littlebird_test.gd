extends SceneTree
## The Little Bird's two fits: godot --headless --path . --script res://tests/littlebird_test.gd
## AH-6J: twin M134s wind up, then fire alternately from both guns down the nose, flashes only
## while firing; 14 rockets. MH-6J: no weapons, six bench seats outboard, both fits in one glb.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _heli(id: String) -> Helicopter:
	var h := Helicopter.new()
	h.def = AircraftDef.by_id(id)
	h.spawn = Vector3(0, 100, 0)
	root.add_child(h)
	h.fm.ground_height = func(_p: Vector3) -> float: return 0.0
	h.fm.reset(Vector3(0, 100, 0))
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	return h


func _visible(h: Helicopter, n: String) -> bool:
	var node := h.model.find_child(n, true, false) as Node3D
	return node != null and node.is_visible_in_tree()


func _run() -> void:
	for id in ["ah6", "mh6"]:
		_check("%s is in the menu order" % id, AircraftDef.ORDER.has(id))
		_check("%s glb present" % id, AircraftDef.by_id(id).available())

	var h := _heli("ah6")
	_check("AH-6 model loaded (not the placeholder)", not h.model.has_meta("placeholder"))
	_check("AH-6 shows guns and pods", _visible(h, "LB_M134_R") and _visible(h, "LB_RocketPod_L"))
	_check("AH-6 hides the benches", not _visible(h, "LB_Benches"))
	_check("AH-6 has rotor clips (the import's panel has its own printed gauges)", h.anim.has("Rotor_Spin") and h.anim.has("TailRotor_Spin"))
	_check("twin M134 fitted, 3000 rounds", h.cannon.fitted() and h.cannon.ammo == 3000)
	_check("14 rockets in two pods", h.rockets.has_rockets() and h.rockets.left == 14)
	_check("no door guns, no troop seats", not h.guns.available() and h.def.seats.is_empty())
	_check("flashes hidden at rest", not _visible(h, "LB_Gun_Flash_R") and not _visible(h, "LB_Gun_Flash_L"))

	var bullets := Bullets.new()
	root.add_child(bullets)
	h.cannon.bullets = bullets
	# wind-up: no rounds for the first ~0.3 s
	var barrels := h.model.find_child("LB_M134_Barrels_R", true, false) as Node3D
	var b0 := barrels.transform.basis
	for i in 12:
		h.cannon.update(1.0 / 60.0, true, Vector3.ZERO)
	_check("barrels spin up before the first round (%d shots in 0.2 s)" % h.cannon.shots, h.cannon.shots == 0)
	_check("barrels turn", not barrels.transform.basis.is_equal_approx(b0))
	for i in 60:
		h.cannon.update(1.0 / 60.0, true, Vector3.ZERO)
	_check("fires ~66 rounds a second once spun up (%d in ~0.95 s)" % h.cannon.shots, h.cannon.shots >= 50 and h.cannon.shots <= 70)
	_check("flash shows while firing", _visible(h, "LB_Gun_Flash_R") or _visible(h, "LB_Gun_Flash_L"))
	# both guns take turns: muzzle positions alternate sides
	var sides := {}
	for i in 4:
		var xf := h.cannon.muzzle_transform()
		var local := h.global_transform.affine_inverse() * xf.origin
		sides[signf(local.x)] = true
		_check("muzzle %d ahead of the cabin and points down the nose" % i, local.z < -1.2 and (h.global_transform.basis.inverse() * -xf.basis.z).z < -0.99)
		h.cannon._gun_i += 1
	_check("rounds alternate between the left and right gun", sides.size() == 2)
	for i in 30:
		h.cannon.update(1.0 / 60.0, false, Vector3.ZERO)
	_check("flash hides after the trigger is let go", not _visible(h, "LB_Gun_Flash_R") and not _visible(h, "LB_Gun_Flash_L"))

	var m := _heli("mh6")
	_check("MH-6 shows the benches", _visible(m, "LB_Benches"))
	_check("MH-6 hides the guns and pods", not _visible(m, "LB_M134_R") and not _visible(m, "LB_RocketPod_R"))
	_check("MH-6 has no weapons", not m.cannon.fitted() and not m.rockets.has_rockets())
	_check("MH-6 seats six on the benches, outboard", m.def.seats.size() == 6 and m.def.seats.all(func(s: Vector3) -> bool: return absf(s.x) > 0.9))
	_check("MH-6 has no doors to open (troops step off)", m.def.cabin_doors.is_empty() and m.cabin_doors_open() >= 1.0)
	print("littlebird test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
