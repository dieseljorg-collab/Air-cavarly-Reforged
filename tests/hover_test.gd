extends SceneTree
## Headless check of auto hover: godot --headless --path . --script res://tests/hover_test.gd

func _init() -> void:
	var fails := 0
	var hills := func(p: Vector3) -> float: return 20.0 + 0.05 * p.x
	# engages in a slow hover and holds height, spot and heading in the default wind and gusts
	var fm := _flying(Vector3(0, 32, 0), hills)
	fm.vel = Vector3(3, 0, -2)
	var ap := AutoHover.new()
	fails += _check("engages slow and low", ap.engage(fm) == "")
	var h0 := ap.target_height
	var hdg0 := fm.heading_deg()
	var worst_h := 0.0
	for i in 60 * 40:
		ap.step(fm, 1.0 / 60.0)
		fm.step(1.0 / 60.0)
		if i > 60 * 10:
			worst_h = maxf(worst_h, absf(fm.pos.y - hills.call(fm.pos) - h0))
	var d := ap.drift(fm)
	print("after 40 s: drift %.2f m, worst height error %.2f m, heading %d -> %d, speed %.2f" % [d, worst_h, hdg0, fm.heading_deg(), fm.vel.length()])
	fails += _check("still engaged", ap.engaged and not fm.crashed)
	fails += _check("holds the spot within 2 m", d < 2.0)
	fails += _check("holds height within 1 m", worst_h < 1.0)
	fails += _check("holds heading within 3 deg", absf(wrapf(fm.heading_deg() - hdg0, -180.0, 180.0)) < 3.0)
	# pilot input takes over
	fails += _check("centred stick keeps it", not ap.pilot_override(Vector2(0.05, 0.0), 0.0, ap.collective_out))
	fails += _check("cyclic takes over", ap.pilot_override(Vector2(0.0, 0.4), 0.0, ap.collective_out))
	fails += _check("pedals take over", ap.pilot_override(Vector2.ZERO, 0.5, ap.collective_out))
	fails += _check("collective takes over", ap.pilot_override(Vector2.ZERO, 0.0, ap.collective_out + 0.1))
	# refuses fast flight and the ground
	var fast := _flying(Vector3(0, 50, 0), func(_p: Vector3) -> float: return 0.0)
	fast.vel = Vector3(0, 0, -30)
	fails += _check("refuses at 58 kt", AutoHover.new().engage(fast) != "")
	var ground := HeliFlightModel.new()
	ground.reset(Vector3.ZERO); ground.engine_on = true; ground.rpm = 1.0
	fails += _check("refuses on the ground", AutoHover.new().engage(ground) != "")
	# engaged while drifting at 7 m/s, it stops and comes back to where it would have stopped
	var drifting := _flying(Vector3(0, 15, 0), func(_p: Vector3) -> float: return 0.0)
	drifting.vel = Vector3(-7, 0, 0)
	var ap2 := AutoHover.new()
	ap2.engage(drifting)
	for i in 60 * 30:
		ap2.step(drifting, 1.0 / 60.0)
		drifting.step(1.0 / 60.0)
	print("drifting entry: drift %.2f m, speed %.2f, height %.1f" % [ap2.drift(drifting), drifting.vel.length(), drifting.pos.y])
	fails += _check("stops a 14 kt drift and settles on the spot", ap2.drift(drifting) < 2.0 and drifting.vel.length() < 1.0)
	# engine failure drops it out
	drifting.engine_on = false
	for i in 60 * 3:
		ap2.step(drifting, 1.0 / 60.0)
		drifting.step(1.0 / 60.0)
	fails += _check("drops out when the engines quit", not ap2.engaged)
	print("FAILED: %d" % fails if fails else "ALL PASSED")
	quit(1 if fails else 0)


func _flying(at: Vector3, ground: Callable) -> HeliFlightModel:
	var fm := HeliFlightModel.new()
	fm.ground_height = ground
	fm.reset(at)
	fm.engine_on = true
	fm.rpm = 1.0
	fm.on_ground = false
	fm.collective = 0.5
	fm._thrust_frac = 0.5
	return fm


func _check(what: String, ok: bool) -> int:
	print(("ok   " if ok else "FAIL ") + what)
	return 0 if ok else 1
