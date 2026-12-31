extends SceneTree
## Each helicopter preset flies: godot --headless --path . --script res://tests/aircraft_test.gd
## Parks steady on its gear, lifts off, hovers near half collective, holds an auto hover,
## climbs and reaches a sensible top speed. Prints the numbers used to tune the presets.

const DT := 1.0 / 60.0

var _handling := {}


func _init() -> void:
	var fails := 0
	for id in AircraftDef.ORDER:
		if id == "gazelle_dg":
			continue    # flies exactly as the Gazelle
		if AircraftDef.by_id(id).plane:
			continue    # cannot hover: plane_flight_test
		fails += _aircraft(AircraftDef.by_id(id))
	# each one feels different: Black Hawk fastest and quickest to bank, Huey slowest,
	# Mi-8 the slowest to bank
	var a: Dictionary = _handling
	print("== handling order")
	fails += _check_s("Black Hawk > Mi-8 > Huey on top speed", a.uh60.top_kt > a.mi8.top_kt + 10.0 and a.mi8.top_kt > a.uh1b.top_kt + 10.0)
	fails += _check_s("Black Hawk banks quickest, Mi-8 slowest", a.uh60.t_bank30 < a.uh1b.t_bank30 and a.uh1b.t_bank30 < a.mi8.t_bank30)
	fails += _check_s("Black Hawk accelerates quickest, Huey slowest", a.uh60.t_80kt < a.mi8.t_80kt and a.mi8.t_80kt < a.uh1b.t_80kt)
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
	# auto hover holds it, once it is off its ground cushion
	fm.collective += 0.03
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
	fails += _check(d, "climbs at full collective", air.vertical_speed_fpm() > 600.0)
	# handling: top speed (holding height), acceleration, roll-in
	var r := HandlingProbe.measure(d.flight)
	_handling[d.id] = r
	print("top speed %.0f kt (preset %.0f), 0-80 kt %.1f s, 30 deg bank %.2f s, height lost %.1f m" % [
		r.top_kt, d.flight["top_speed_kt"], r.t_80kt, r.t_bank30, r.height_lost])
	fails += _check(d, "top speed within 8 kt of its preset", absf(r.top_kt - d.flight["top_speed_kt"]) < 8.0 and not r.crashed)
	fails += _check(d, "holds height at full speed on the collective", absf(r.height_lost) < 5.0)
	fails += _check(d, "rolls into 30 deg bank", r.t_bank30 > 0.0)
	return fails


func _check(d: AircraftDef, what: String, ok: bool) -> int:
	print(("ok   " if ok else "FAIL ") + d.id + ": " + what)
	return 0 if ok else 1


func _check_s(what: String, ok: bool) -> int:
	print(("ok   " if ok else "FAIL ") + what)
	return 0 if ok else 1
