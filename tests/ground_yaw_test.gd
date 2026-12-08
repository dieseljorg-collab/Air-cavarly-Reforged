extends SceneTree
## Headless check that a parked or landed helicopter keeps its heading with the pedals centred:
## godot --headless --path . --script res://tests/ground_yaw_test.gd

const DT := 1.0 / 60.0


func _init() -> void:
	var fails := 0
	for id in ["uh60", "uh1b", "mi8"]:
		var def := AircraftDef.by_id(id)
		var fm := HeliFlightModel.new()
		fm.configure(def.flight)
		fm.reset(Vector3.ZERO, 30.0)
		fm.engine_on = true
		fm.rpm = 1.0
		# sitting on the pad, rotor turning, collective down
		var h0 := fm.heading_deg()
		for i in 60 * 20:
			fm.step(DT)
		var turned := absf(wrapf(fm.heading_deg() - h0, -180.0, 180.0))
		print("%s parked 20 s at flat pitch: heading %.1f -> %.1f" % [id, h0, fm.heading_deg()])
		fails += _check(id + " parked keeps heading", turned < 1.0)
		# raising the collective toward lift-off must not swing it either
		fm.collective = 0.4
		h0 = fm.heading_deg()
		for i in 60 * 3:
			fm.step(DT)
		turned = absf(wrapf(fm.heading_deg() - h0, -180.0, 180.0))
		print("%s collective 0.4 on the ground: heading change %.1f" % [id, turned])
		fails += _check(id + " spooling up keeps heading", turned < 1.0 or not fm.on_ground)
		# lift off, hover, then land and sit with the collective down
		fm.collective = 0.62
		for i in 60 * 4:
			fm.step(DT)
		fails += _check(id + " lifted off", not fm.on_ground)
		fm.collective = 0.42
		var t := 0
		while not fm.on_ground and t < 60 * 30:
			fm.step(DT)
			t += 1
		fm.collective = 0.0
		for i in 60 * 3:
			fm.step(DT)
		fails += _check(id + " landed", fm.on_ground and not fm.crashed)
		h0 = fm.heading_deg()
		for i in 60 * 20:
			fm.step(DT)
		turned = absf(wrapf(fm.heading_deg() - h0, -180.0, 180.0))
		print("%s after landing 20 s: heading change %.1f" % [id, turned])
		fails += _check(id + " landed keeps heading", turned < 1.0)
		# the pedals still turn it on the ground
		fm.pedals = 1.0
		h0 = fm.heading_deg()
		for i in 60 * 2:
			fm.step(DT)
		fm.pedals = 0.0
		turned = wrapf(fm.heading_deg() - h0, -180.0, 180.0)
		print("%s right pedal 2 s on the ground: %.1f deg" % [id, turned])
		fails += _check(id + " pedals still turn it on the ground", turned > 5.0)
	print("FAILED: %d" % fails if fails else "ALL PASSED")
	quit(1 if fails else 0)


func _check(name: String, ok: bool) -> int:
	print(("  ok   " if ok else "  FAIL ") + name)
	return 0 if ok else 1
