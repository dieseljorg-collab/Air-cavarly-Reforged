extends SceneTree
## Stick step responses per aircraft (assist on, still air), to tune how each one feels.

const DT := 1.0 / 60.0

func _fm(d: AircraftDef) -> HeliFlightModel:
	var fm := HeliFlightModel.new()
	fm.configure(d.flight)
	fm.turbulence = 0.0
	fm.ground_height = func(_p: Vector3) -> float: return 0.0
	fm.reset(Vector3(0, 400, 0))
	fm.engine_on = true
	fm.rpm = 1.0
	fm.on_ground = false
	fm.collective = 1.0 / fm.max_thrust_ratio
	fm._thrust_frac = fm.collective
	return fm

func _axis(d: AircraftDef, roll: bool) -> String:
	var fm := _fm(d)
	var tgt: float = (d.flight.get("max_assist_bank", 40.0) if roll else d.flight.get("max_assist_pitch", 25.0)) * 0.5
	var peak := 0.0
	var t90 := -1.0
	var rel_over := 0.0
	var settle := -1.0
	for i in 60 * 8:
		var on := i < 60 * 3
		fm.cyclic = (Vector2(0.5, 0) if roll else Vector2(0, 0.5)) if on else Vector2.ZERO
		fm.collective = 1.0 / fm.max_thrust_ratio / maxf(cos(deg_to_rad(fm.pitch_deg())) * cos(deg_to_rad(fm.bank_deg())), 0.5)
		fm.step(DT)
		var a := fm.bank_deg() if roll else -fm.pitch_deg()
		if on:
			peak = maxf(peak, a)
			if t90 < 0 and a >= tgt * 0.9: t90 = i * DT
		else:
			rel_over = minf(rel_over, a)
			if absf(a) > 1.0: settle = -1.0
			elif settle < 0: settle = i * DT - 3.0
	return "%s 90%% %4.2fs over %4.1f%%  release over %4.1fdeg settle %4.2fs" % ["roll " if roll else "pitch", t90, (peak / tgt - 1.0) * 100.0, -rel_over, settle]

func _yaw(d: AircraftDef) -> String:
	var fm := _fm(d)
	var maxr := 0.0
	var t90 := -1.0
	var h0 := 0.0
	var over := 0.0
	var fin := 0.0
	for i in 60 * 6:
		fm.pedals = 1.0 if i < 120 else 0.0
		fm.step(DT)
		var r := -rad_to_deg(fm.ang_vel.y)
		if i < 120:
			if t90 < 0 and r >= d.flight["yaw_rate"] * 57.3 * 0.9: t90 = i * DT
			maxr = maxf(maxr, r)
			h0 = fm.heading_deg()
		else:
			over = maxf(over, wrapf(fm.heading_deg() - h0, -180, 180))
			fin = wrapf(fm.heading_deg() - h0, -180, 180)
	# collective kick with pedals centred: heading change
	fm = _fm(d)
	var hs := fm.heading_deg()
	var drift := 0.0
	for i in 60 * 3:
		fm.collective = 1.0 / fm.max_thrust_ratio + 0.25
		fm.step(DT)
		drift = wrapf(fm.heading_deg() - hs, -180, 180)
	return "yaw %3.0f deg/s 90%% %4.2fs coast %4.1fdeg back %4.1f | +0.25 coll heading %+5.1fdeg" % [maxr, t90, over, over - fin, drift]

func _stop(d: AircraftDef) -> String:
	var fm := _fm(d)
	for i in 60 * 60:
		fm.cyclic = Vector2(0, 0.8)
		fm.collective = 1.0 / fm.max_thrust_ratio / maxf(cos(deg_to_rad(fm.pitch_deg())), 0.5)
		fm.step(DT)
	var v0 := fm.airspeed_kt()
	var t := -1.0
	var lost := fm.pos.y
	for i in 60 * 40:
		fm.cyclic = Vector2(0, -1.0)
		fm.collective = clampf(1.0 / fm.max_thrust_ratio + (lost - fm.pos.y) * 0.05 - fm.vel.y * 0.08, 0, 1)
		fm.step(DT)
		if fm.airspeed_kt() < 10.0:
			t = i * DT
			break
	return "stop from %3.0f kt: %4.1fs" % [v0, t]

func _init() -> void:
	for id in AircraftDef.ORDER:
		var d := AircraftDef.by_id(id)
		print("%-18s %s | %s | %s | %s" % [d.display_name.substr(0, 18), _axis(d, false), _axis(d, true), _yaw(d), _stop(d)])
	quit()
