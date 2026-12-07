extends SceneTree
## Each helicopter preset flies: godot --headless --path . --script res://tests/aircraft_test.gd
## Parks steady on its gear, lifts off, hovers near half collective, holds an auto hover,
## climbs and reaches a sensible top speed. Prints the numbers used to tune the presets.

const DT := 1.0 / 60.0


func _init() -> void:
	var fails := 0
	for id in AircraftDef.ORDER:
		fails += _aircraft(AircraftDef.by_id(id))
	print("aircraft test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _fm(d: AircraftDef) -> HeliFlightModel:
	var fm := HeliFlightModel.new()
	fm.configure(d.flight)
	fm.turbulence = 0.0
	fm.wind = Vector3.ZERO
	fm.ground_height = func(_p: Vector3) -> float: return 0.0
	fm.reset(Vector3.ZERO)
	return fm


func _aircraft(d: AircraftDef) -> int:
	var fails := 0
	print("== ", d.display_name)
	# parked: settles on its gear, level, no fuselage or tail contact
	var fm := _fm(d)
	for i in 60 * 4:
		fm.step(DT)
	var tilt := rad_to_deg(fm.basis.y.angle_to(Vector3.UP))
	print("parked: height %.3f m, tilt %.2f deg, speed %.3f" % [fm.pos.y, tilt, fm.vel.length()])
	fails += _check(d, "sits still on its gear", not fm.crashed and fm.vel.length() < 0.05 and tilt < 3.0 and absf(fm.pos.y) < 0.3)
	# spool up and find the hover collective
	fm.engine_on = true
	for i in int(60 * (d.flight["spool_up_time"] + 2.0)):
		fm.step(DT)
	fails += _check(d, "rotor up to speed", fm.rpm > 0.95)
	var lift_off := -1.0
	for c in range(0, 101):
		fm.collective = c / 100.0
		for i in 30:
			fm.step(DT)
		if not fm.on_ground and fm.vel.y > 0.2:
			lift_off = c / 100.0
			break
	print("lifts off at collective %.2f" % lift_off)
	fails += _check(d, "lifts off between 0.35 and 0.7 collective", lift_off > 0.35 and lift_off < 0.7)
	# auto hover holds it
	for i in 60 * 3:
		fm.step(DT)
	var ap := AutoHover.new()
	var why := ap.engage(fm)
	var h0 := fm.pos.y
	for i in 60 * 20:
		ap.step(fm, DT)
		fm.step(DT)
	print("auto hover: '%s', height %.1f -> %.1f, drift %.2f m, collective %.2f" % [why, h0, fm.pos.y, ap.drift(fm), ap.collective_out])
	fails += _check(d, "auto hover holds", why == "" and ap.engaged and not fm.crashed and ap.drift(fm) < 3.0)
	# full collective climb from a hover
	var air := _fm(d)
	air.reset(Vector3(0, 100, 0))
	air.engine_on = true
	air.rpm = 1.0
	air.on_ground = false
	air.collective = 1.0
	air._thrust_frac = 1.0
	for i in 60 * 6:
		air.step(DT)
	print("full collective: climbing %.0f ft/min" % air.vertical_speed_fpm())
	fails += _check(d, "climbs at full collective", air.vertical_speed_fpm() > 1200.0)
	# top speed: full forward stick in assist, collective to hold height
	var fast := _fm(d)
	fast.reset(Vector3(0, 300, 0))
	fast.engine_on = true
	fast.rpm = 1.0
	fast.on_ground = false
	fast.collective = 0.6
	fast._thrust_frac = 0.6
	var top := 0.0
	for i in 60 * 40:
		fast.cyclic = Vector2(0, 1.0)
		fast.collective = clampf(0.6 - fast.vel.y * 0.05, 0.0, 1.0)
		fast.step(DT)
		top = maxf(top, fast.airspeed_kt())
	print("top speed %.0f kt, height %.0f m" % [top, fast.pos.y])
	fails += _check(d, "top speed 90..200 kt", top > 90.0 and top < 200.0 and not fast.crashed)
	return fails


func _check(d: AircraftDef, what: String, ok: bool) -> int:
	print(("ok   " if ok else "FAIL ") + d.id + ": " + what)
	return 0 if ok else 1
