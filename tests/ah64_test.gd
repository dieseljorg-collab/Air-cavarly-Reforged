extends SceneTree
## The AH-64A: godot --headless --path . --script res://tests/ah64_test.gd
## Model and spin clips load, the rotors turn about the right axes, the M230 works as the CPG's
## gun station (30 mm, forward under the chin), 2 x 19 Hydra and 8 Hellfires are fitted, a Hellfire
## fired through the TADS lands on the dot, and the aircraft stands on its wheels.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var d := AircraftDef.by_id("ah64")
	_check("ah64 is in the menu order", AircraftDef.ORDER.has("ah64"))
	_check("ah64 glb present", d.available())
	var h := Helicopter.new()
	h.def = d
	h.spawn = Vector3(0, 100, 0)
	root.add_child(h)
	h.fm.ground_height = func(_p: Vector3) -> float: return 0.0
	h.fm.reset(Vector3(0, 100, 0))
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	var inv := h.model.global_transform.affine_inverse()

	for c in ["Rotor_Spin", "TailRotor_Spin"]:
		_check("clip %s" % c, h.anim.has(c))
	var main := h.model.find_child("AH64_MainRotor", true, false) as Node3D
	var tail := h.model.find_child("AH64_TailRotor", true, false) as Node3D
	_check("rotor meshes", main != null and tail != null)
	if main and tail:
		var hub := h.model.find_child("AH64_Rotor_Spin", true, false) as Node3D
		var q0 := hub.global_transform.basis.get_rotation_quaternion()
		var t0 := tail.global_transform.basis.get_rotation_quaternion()
		h.anim.set_value("Rotor_Spin", 0.1)
		h.anim.set_value("TailRotor_Spin", 0.1)
		h.anim.apply()
		var ma := (q0.inverse() * hub.global_transform.basis.get_rotation_quaternion()).get_axis()
		var ta := (t0.inverse() * tail.global_transform.basis.get_rotation_quaternion()).get_axis()
		_check("main rotor turns about the mast (%s)" % ma, absf(ma.y) > 0.95)
		_check("tail rotor turns about the lateral axis (%s)" % ta, absf(ta.x) > 0.95)
		var tp := inv * (h.model.find_child("AH64_TailRotor_Hub", true, false) as Node3D).global_position
		_check("tail rotor on the port side, at the fin (%s)" % tp, tp.x < -0.4 and tp.z > 8.5)
		var mp := inv * hub.global_position
		_check("main rotor hub over the origin (%s)" % mp, absf(mp.x) < 0.05 and absf(mp.z) < 0.05 and mp.y > 3.0)
		var mc := inv * (main.global_transform * (main as MeshInstance3D).get_aabb().get_center())
		_check("rotor blades sit on the hub, not above it (%s)" % mc, mc.distance_to(mp) < 0.3)

	_check("one gun station (L) labelled GUN", h.guns.available() and h.guns.guns.has("L") and h.guns.labels.get("L") == "GUN")
	var g: DoorGunner = h.guns.guns.get("L")
	if g:
		_check("1200 rounds of 30x113", g.ammo == 1200 and g.round_id == "30x113")
		h.guns.set_station("L")
		var muzzle := inv * (g.pitch_node.global_transform * g.muzzle)
		_check("muzzle ahead under the chin (%s)" % muzzle, muzzle.z < -3.6 and muzzle.y > 0.2 and muzzle.y < 1.2 and absf(muzzle.x) < 0.1)
		g.aim(Vector2(-10000, 0))
		g.update(0.016, false, Vector3.ZERO, null)
		_check("slews 110 deg", absf(rad_to_deg(g.yaw) - 110.0) < 0.5)
		h.guns.set_station("")
	_check("CPG in the front seat", h.model.find_child("DoorGunner_L", true, false) != null)
	# our own cockpits (tools/ah64/ah64_cockpit.py): the shell, the lit MPD screens, both crew,
	# and each eye inside its cockpit, behind its panel, with the CPG ahead of and below the pilot
	for n in ["AH64_Pit", "AH64_PitScreens", "AH64_Shield", "AH64_Pilot"]:
		_check("cockpit node %s" % n, h.model.find_child(n, true, false) != null)
	var pe := d.cockpit_eye
	var ge: Vector3 = d.gun["eye"]
	_check("pilot eye in the rear cockpit (%s)" % pe, pe.z > -1.9 and pe.z < -0.7 and pe.y > 2.2 and pe.y < 2.7 and absf(pe.x) < 0.05)
	_check("CPG eye in the front cockpit, below the pilot's (%s)" % ge, ge.z < -2.05 and ge.z > -3.0 and ge.y < pe.y)
	var pit := h.model.find_child("AH64_Pit", true, false) as MeshInstance3D
	if pit:
		var bb := pit.global_transform * pit.get_aabb()
		var inv2 := h.model.global_transform.affine_inverse()
		var lo := inv2 * bb.position
		var hi := inv2 * bb.end
		var mn := Vector3(minf(lo.x, hi.x), minf(lo.y, hi.y), minf(lo.z, hi.z))
		var mx := Vector3(maxf(lo.x, hi.x), maxf(lo.y, hi.y), maxf(lo.z, hi.z))
		_check("cockpit stays inside the canopy width (%s .. %s)" % [mn, mx], mn.x > -0.7 and mx.x < 0.7)
		_check("cockpit spans both stations", mn.z < -3.0 and mx.z > -0.8)

	_check("2 M261 x 19 Hydra 70", d.rocket_muzzles.size() == 2 and d.rockets_per_pod == 19 and d.rocket_kind == "hydra70")
	_check("8 Hellfires", h.missiles.has_missiles() and h.missiles.left == 8)
	var rails: Array[Node3D] = []
	for n in d.missile_nodes:
		var rn := h.model.find_child(n, true, false) as Node3D
		if rn:
			rails.append(rn)
	_check("8 Hellfires on the rails as model nodes", rails.size() == 8 and rails.all(func(r: Node3D) -> bool: return r.visible))
	if rails.size() == 8:
		# each node sits at its muzzle (left/right, upper/lower pair) so the right one disappears
		var ok := true
		for i in 8:
			var mi := rails[i] as MeshInstance3D
			var c := mi.get_aabb().get_center() if mi else Vector3.INF
			var mz: Vector3 = d.missile_muzzles[i]
			if absf(c.x - mz.x) > 0.15 or absf(c.y - mz.y) > 0.15:
				ok = false
				print("rail %d at %s, muzzle %s" % [i, c, mz])
		_check("each rail node sits at its muzzle", ok)
	_check("Hellfire numbers (425 m/s, 8 km)", h.missiles.cruise_speed == 425.0 and h.missiles.max_range == 8000.0)
	_check("TADS sight made", h.sight != null)
	if h.sight:
		var s := h.sight
		s.ground_height = func(_p: Vector3) -> float: return 0.0
		s.enter()
		var nose := -h.global_transform.basis.z
		nose.y = 0.0
		var gp := Vector3(0, 100, 0) + nose.normalized().rotated(Vector3.UP, deg_to_rad(15.0)) * 3000.0
		gp.y = 0.0
		s.look_at_point(gp)
		s.update()
		var hits := []
		h.missiles.blast = func(at: Vector3, _r: float, _d: float, _f: Vector3) -> void: hits.append(at)
		h.missiles.ground_height = func(_p: Vector3) -> float: return 0.0
		h.missiles.fire()
		_check("fired Hellfire left its rail, the other 7 stay",
			rails.size() == 8 and not rails[0].visible and rails.slice(1).all(func(r: Node3D) -> bool: return r.visible))
		var t := 0.0
		while hits.is_empty() and t < 25.0:
			h.missiles.step(1.0 / 60.0)
			s.update()
			t += 1.0 / 60.0
		print("hellfire to the dot: %s after %.1f s" % [hits, t])
		_check("Hellfire lands on the dot", not hits.is_empty() and (hits[0] as Vector3).distance_to(gp) < 6.0)
		_check("Hellfire is fast: 3 km in under 10 s", t < 10.0)
		s.leave()
		h.missiles.rearm()
		_check("rearm puts the Hellfire back on the rail", rails.size() == 8 and rails.all(func(r: Node3D) -> bool: return r.visible))

	var dm := HeliDamageModel.from_file(d.damage_path)
	_check("damage zones load", dm.zones.size() > 10)
	_check("30 mm round known to the network", Ballistics.ORDER.has("30x113"))
	# stands on its wheels: the lowest contacts are the three gear points at y 0
	var gear := 0
	for c in d.flight["contacts"]:
		if c[1] == "gear":
			gear += 1
			_check("gear contact on the ground", is_zero_approx(c[0].y))
	_check("three wheels", gear == 3)
	print("ah64 test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
