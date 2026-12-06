extends SceneTree
## Headless check of the flight model: godot --headless --path . --script res://tests/flight_test.gd

func _init() -> void:
	var fails := 0
	var fm := HeliFlightModel.new()
	fm.reset(Vector3.ZERO)
	fm.collective = 0.7
	for i in 60 * 3:
		fm.step(1.0 / 60.0)
	fails += _check("no lift-off before the rotor spools up", fm.on_ground and fm.pos.y == 0.0)
	fm.engine_on = true
	fm.collective = 0.0
	for i in 60 * 10:
		fm.step(1.0 / 60.0)
	fails += _check("rotor at full RPM after 10 s", fm.rpm >= 0.99)
	fails += _check("still on the ground with the lever down", fm.on_ground)
	fm.collective = 0.65
	for i in 60 * 5:
		fm.step(1.0 / 60.0)
	fails += _check("climbs with collective up (%.1f m)" % fm.pos.y, fm.pos.y > 10.0 and not fm.crashed)
	# find a hover
	var best := 0.0
	var best_vs := 99.0
	for c in range(30, 70):
		var t := HeliFlightModel.new()
		t.reset(Vector3(0, 100, 0)); t.rpm = 1.0; t.engine_on = true; t.on_ground = false
		t.collective = c / 100.0
		for i in 60 * 4:
			t.step(1.0 / 60.0)
		if absf(t.vel.y) < best_vs:
			best_vs = absf(t.vel.y); best = c / 100.0
	print("hover collective out of ground effect: ", best)
	fails += _check("hover collective between 0.4 and 0.6", best > 0.4 and best < 0.6)
	# forward flight
	fm.collective = best + 0.12
	fm.cyclic = Vector2(0, 0.6)
	for i in 60 * 20:
		fm.step(1.0 / 60.0)
	print("after pushing forward: %d kt, pitch %.1f deg, alt %d ft, crashed %s" % [fm.airspeed_kt(), fm.pitch_deg(), fm.altitude_ft(), fm.crashed])
	fails += _check("flies forward", fm.airspeed_kt() > 30.0 and not fm.crashed)
	# bank right and turn
	var h0 := fm.heading_deg()
	fm.cyclic = Vector2(0.7, 0.6)
	for i in 60 * 4:
		fm.step(1.0 / 60.0)
	print("heading %d -> %d, bank %.1f" % [h0, fm.heading_deg(), fm.bank_deg()])
	fails += _check("right cyclic turns right", fposmod(fm.heading_deg() - h0, 360.0) > 5.0 and fposmod(fm.heading_deg() - h0, 360.0) < 180.0)
	# pedals right turn nose right on the spot
	var p := HeliFlightModel.new()
	p.reset(Vector3(0, 50, 0)); p.rpm = 1.0; p.engine_on = true; p.on_ground = false; p.collective = best
	p.pedals = 1.0
	for i in 60:
		p.step(1.0 / 60.0)
	fails += _check("right pedal yaws right (hdg %d)" % p.heading_deg(), p.heading_deg() > 20.0 and p.heading_deg() < 180.0)
	# hard landing
	var d := HeliFlightModel.new()
	d.reset(Vector3(0, 60, 0)); d.on_ground = false
	for i in 60 * 6:
		d.step(1.0 / 60.0)
	fails += _check("falling from 60 m crashes", d.crashed)
	fm.cyclic = Vector2.ZERO
	for i in 60 * 6:
		fm.step(1.0 / 60.0)
	fails += _check("levels out when the stick is let go (pitch %.1f, bank %.1f)" % [fm.pitch_deg(), fm.bank_deg()], absf(fm.pitch_deg()) < 3.0 and absf(fm.bank_deg()) < 3.0)
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
