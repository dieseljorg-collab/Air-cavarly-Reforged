extends SceneTree
## The UH-1Y Venom (own model, tools/uh1y): godot --headless --path . --script res://tests/uh1y_test.gd
## Model and clips load (both rotors, sliding cabin doors, hinged pilot doors), the rotor head
## turns with its pitch links and swashplate ring, the rotor hubs sit at the preset's centres, both door guns and the rocket pods work, the pilot's eye is
## in the cockpit and the eight squad seats are inside the cabin.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var d := AircraftDef.by_id("uh1y")
	_check("uh1y glb present", d.available())
	var h := Helicopter.new()
	h.def = d
	h.spawn = Vector3(0, 100, 0)
	root.add_child(h)
	h.fm.ground_height = func(_p: Vector3) -> float: return 0.0
	h.fm.reset(Vector3(0, 100, 0))
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	var inv := h.model.global_transform.affine_inverse()

	for c in ["Rotor_Spin", "TailRotor_Spin", "CabinDoor_L_Open", "CabinDoor_R_Open", "PilotDoor_L_Open", "PilotDoor_R_Open"]:
		_check("clip %s" % c, h.anim.has(c))
	var rs := h.model.find_child("UH1Y_MainRotor", true, false) as Node3D
	_check("main rotor hub at the preset's centre", rs != null and absf((inv * rs.global_position).y - d.flight["main_rotor_center"].y) < 0.05)
	var m0 := rs.quaternion
	h.anim.set_value("Rotor_Spin", 0.1)
	h.anim.apply()
	_check("main rotor turns about the mast", absf((m0.inverse() * rs.quaternion).get_axis().y) > 0.95)
	var head := h.model.find_child("UH1Y_RotHead", true, false) as Node3D
	_check("rotor head (links, swashplate ring) turns with the rotor", head != null and head.get_parent() == rs)
	var th := h.model.find_child("UH1Y_TailRotor", true, false) as Node3D
	_check("tail rotor at the preset's centre (%s)" % (inv * th.global_position),
		(inv * th.global_position).distance_to(d.flight["tail_rotor_center"]) < 0.1)
	for s in ["L", "R"]:
		var door := h.model.find_child("UH1Y_CabinDoor_" + s, true, false) as Node3D
		h.anim.set_value("CabinDoor_%s_Open" % s, 0.0)      # it starts open (doors_open_at_start)
		h.anim.apply()
		var p0 := inv * door.global_position
		var hp := h.model.find_child("UH1Y_HingedPanel_" + s, true, false) as Node3D
		var hz0 := (inv * hp.global_position).z if hp else 0.0
		h.anim.set_value("CabinDoor_%s_Open" % s, 1.0)
		h.anim.apply()
		var p1 := inv * door.global_position
		_check("%s door slides aft (%.2f m)" % [s, p1.z - p0.z], p1.z - p0.z > 1.0)
		# the gunner's window panel rides back with it, out of the gun's way
		_check("%s gunner's window panel rides back with the door" % s, hp != null and (inv * hp.global_position).z - hz0 > 1.5)
	# rescue hoist on the left door: arm swings out, cable pays out ~30 m
	var hook := h.model.find_child("UH1Y_HoistHook", true, false) as Node3D
	_check("rescue hoist hook in the model", hook != null)
	if hook:
		h.anim.set_value("Hoist_Deploy", 0.0)
		h.anim.set_value("Hoist_Lower", 0.0)
		h.anim.apply()
		var k0 := inv * hook.global_position
		h.anim.set_value("Hoist_Deploy", 1.0)
		h.anim.apply()
		var k1 := inv * hook.global_position
		_check("hoist arm swings out of the left door (x %.2f -> %.2f)" % [k0.x, k1.x], k0.x > -1.3 and k1.x < -1.45)
		h.anim.set_value("Hoist_Lower", 1.0)
		h.anim.apply()
		var k2 := inv * hook.global_position
		_check("hoist cable pays out (%.1f m)" % (k1.y - k2.y), k1.y - k2.y > 25.0)
		h.anim.set_value("Hoist_Lower", 0.0)
		h.anim.set_value("Hoist_Deploy", 0.0)
		h.anim.apply()
	_check("fast-rope anchors on the door sills", d.rope_anchors[0].y < d.cabin_floor + 0.2)
	_check("two door gun stations", h.guns != null and h.guns.guns.size() == 2)
	_check("rocket pods in the model", h.model.find_child("UH1Y_Pod_L", true, false) != null)
	var e := d.cockpit_eye
	_check("pilot eye in the cockpit, right seat (%s)" % e, e.y > 1.8 and e.y < 2.3 and e.z < -2.4 and e.x > 0.4)
	var ok := d.seats.size() == 8
	for s in d.seats:
		ok = ok and absf(s.x) < d.cabin_half_width and s.z > -1.0 and s.z < 1.2 and s.y > 0.6
	_check("8 seats inside the cabin", ok)
	h.queue_free()
	print("uh1y test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
