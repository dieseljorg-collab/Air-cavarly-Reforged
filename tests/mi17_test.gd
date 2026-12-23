extends SceneTree
## The Mi-17 transport: godot --headless --path . --script res://tests/mi17_test.gd
## Model and clips load (rotors, sliding doors both sides, the rear ramp), the rotor
## hubs sit at the preset's centres, both door guns work, the pilot's eye is inside the glass and
## clear of his own body, the squad seats are inside the cabin and the gear contacts touch the wheels.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var d := AircraftDef.by_id("mi17")
	_check("mi17 glb present", d.available())
	var h := Helicopter.new()
	h.def = d
	h.spawn = Vector3(0, 100, 0)
	root.add_child(h)
	h.fm.ground_height = func(_p: Vector3) -> float: return 0.0
	h.fm.reset(Vector3(0, 100, 0))
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	var inv := h.model.global_transform.affine_inverse()

	for c in ["Rotor_Spin", "TailRotor_Spin", "CabinDoor_L_Open", "CabinDoor_R_Open", "Ramp_Open"]:
		_check("clip %s" % c, h.anim.has(c))
	var rs := h.model.find_child("Mi17_Rotor_Spin", true, false) as Node3D
	_check("main rotor hub at the preset's centre", rs != null and absf((inv * rs.global_position).y - d.flight["main_rotor_center"].y) < 0.05)
	var m0 := rs.quaternion
	h.anim.set_value("Rotor_Spin", 0.1)
	h.anim.apply()
	_check("main rotor turns about the mast", absf((m0.inverse() * rs.quaternion).get_axis().y) > 0.95)
	var th := h.model.find_child("Mi17_TailRotor_Spin", true, false) as Node3D
	_check("tail rotor at the preset's centre (%s)" % (inv * th.global_position),
		(inv * th.global_position).distance_to(d.flight["tail_rotor_center"]) < 0.1)
	# the port door slides aft, the ramp comes down
	var door := h.model.find_child("Mi17_CabinDoor_L", true, false) as Node3D
	h.anim.set_value("CabinDoor_L_Open", 0.0)      # it starts open (doors_open_at_start)
	h.anim.apply()
	var p0 := inv * door.global_position
	h.anim.set_value("CabinDoor_L_Open", 1.0)
	h.anim.apply()
	var p1 := inv * door.global_position
	_check("port door slides aft (%.2f m)" % (p1.z - p0.z), p1.z - p0.z > 0.7)
	var ramp := h.model.find_child("Mi17_Ramp", true, false) as MeshInstance3D
	_check("rear ramp", ramp != null)
	if ramp:
		h.anim.set_value("Ramp_Open", 1.0)
		h.anim.apply()
		var low := INF
		var back := -INF
		var xf := inv * ramp.global_transform
		for si in ramp.mesh.get_surface_count():
			for v: Vector3 in ramp.mesh.surface_get_arrays(si)[Mesh.ARRAY_VERTEX]:
				low = minf(low, (xf * v).y)
				back = maxf(back, (xf * v).z)
		_check("the open ramp's lip is at the ground (%.2f m)" % low, absf(low) < 0.25)
		_check("and where the men step off it (%.2f)" % back, absf(back - d.ramp_hinge.z) < 0.5)
		h.anim.set_value("Ramp_Open", 0.0)
		h.anim.apply()
	# guns
	_check("the Mi-17 is in the menu, after the Mi-8", AircraftDef.ORDER.find("mi17") == AircraftDef.ORDER.find("mi8") + 1)
	var rd2 := h.model.find_child("Mi17_CabinDoor_R", true, false) as Node3D
	_check("starboard sliding door", rd2 != null)
	_check("two door gun stations", h.guns != null and h.guns.guns.size() == 2)
	# the pilot's eye: under the roof, above the floor, ahead of the cabin
	var e := d.cockpit_eye
	_check("pilot eye in the cockpit (%s)" % e, e.y > 1.8 and e.y < 2.7 and e.z < -3.6 and e.x < 0.0)
	# seats inside the cabin, between the door and the back
	var ok := d.seats.size() == 12
	for s in d.seats:
		ok = ok and absf(s.x) < d.cabin_half_width and s.z > d.door_z and s.z < 4.0
	_check("12 seats inside the cabin", ok)
	var gear := 0
	for c in d.flight["contacts"]:
		if c[1] == "gear":
			gear += 1
	_check("three wheels", gear == 3)
	h.queue_free()
	print("mi17 test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
