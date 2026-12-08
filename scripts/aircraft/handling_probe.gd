class_name HandlingProbe
extends RefCounted
## Flies a bare flight model through a few standard manoeuvres and reports how it handles.
## Used by tests/aircraft_test.gd and tools/handling_probe.gd.

const DT := 1.0 / 60.0


static func _fm(flight: Dictionary, at: Vector3) -> HeliFlightModel:
	var fm := HeliFlightModel.new()
	fm.configure(flight)
	fm.turbulence = 0.0
	fm.wind = Vector3.ZERO
	fm.ground_height = func(_p: Vector3) -> float: return 0.0
	fm.reset(at)
	fm.engine_on = true
	fm.rpm = 1.0
	fm.on_ground = false
	return fm


## Collective that holds height: hover setting plus a PI on vertical speed and height.
static func _hold(fm: HeliFlightModel, h0: float, integ: Array) -> void:
	var err := (h0 - fm.pos.y) * 0.4 - fm.vel.y
	integ[0] = clampf(integ[0] + err * DT * 0.08, -0.5, 0.5)
	fm.collective = clampf(1.0 / fm.max_thrust_ratio + integ[0] + err * 0.06, 0.0, 1.0)


static func measure(flight: Dictionary) -> Dictionary:
	var out := {}
	# top speed and acceleration
	var fm := _fm(flight, Vector3(0, 400, 0))
	fm.collective = 1.0 / fm.max_thrust_ratio
	fm._thrust_frac = fm.collective
	var integ := [0.0]
	var top := 0.0
	var t80 := -1.0
	for i in 60 * 90:
		fm.cyclic = Vector2(0, 1.0)
		_hold(fm, 400.0, integ)
		fm.step(DT)
		top = maxf(top, fm.airspeed_kt())
		if t80 < 0.0 and fm.airspeed_kt() >= 80.0:
			t80 = i * DT
	out["top_kt"] = top
	out["t_80kt"] = t80
	out["crashed"] = fm.crashed
	out["height_lost"] = 400.0 - fm.pos.y
	# roll in: from a hover, full right stick, time to 30 degrees of bank
	fm = _fm(flight, Vector3(0, 400, 0))
	fm.collective = 1.0 / fm.max_thrust_ratio
	fm._thrust_frac = fm.collective
	var tb := -1.0
	for i in 60 * 5:
		fm.cyclic = Vector2(1.0, 0.0)
		fm.step(DT)
		var bank := rad_to_deg(-asin(clampf(fm.basis.x.y, -1.0, 1.0)))
		if bank >= 30.0:
			tb = i * DT
			break
	out["t_bank30"] = tb
	# climb at full collective
	fm = _fm(flight, Vector3(0, 100, 0))
	fm.collective = 1.0
	fm._thrust_frac = 1.0
	for i in 60 * 6:
		fm.step(DT)
	out["climb_fpm"] = fm.vertical_speed_fpm()
	# hover collective out of ground effect
	out["hover_collective"] = 1.0 / fm.max_thrust_ratio
	return out
