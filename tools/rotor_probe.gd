extends SceneTree
## Prints each helicopter's performance as the flight model works it out, to hold against the real figures:
## godot --headless --path . --script res://tools/rotor_probe.gd [-- id ...]

const DT := 1.0 / 60.0


func _init() -> void:
	var ids := OS.get_cmdline_user_args()
	if ids.is_empty():
		ids = PackedStringArray(["uh60", "uh1b", "uh1y", "ch47", "ch53", "ah64", "ah1z", "bo105", "mi8", "mi17", "gazelle", "mi35", "ah6", "mi6", "mi2", "ah1f"])
	print("id       pitch deg   hover kW of   max hover kg  vert ft/min  best climb  level max kt  power at 40/70/100/top kW   auto ft/min @70  rpm")
	for id in ids:
		var f := AircraftDef.by_id(id).flight
		var fm := HandlingProbe._fm(f, Vector3(0, 20, 0))
		var a := fm.aero
		var w := fm.mass * fm.G
		var have := a.engine_limit(RotorModel.RHO0)
		var climb := func(v: float) -> float:
			var lo := 0.0
			var hi := 40.0
			for i in 20:
				var c := (lo + hi) * 0.5
				if a.power_for(w / (0.97 if v < 5.0 else 1.0), 1.0, c, v, 1.225) + fm.drag_at(v) * v < have:
					lo = c
				else:
					hi = c
			return lo * 196.85
		var best := 0.0
		for v in range(15, 60, 3):
			best = maxf(best, climb.call(float(v)))
		var level := func(kt: float) -> float:
			var v := kt / fm.KT
			var lift := w * (1.0 - a.wing * pow(kt / fm.top_speed_kt, 2.0))
			return (a.power_for(lift, 1.0, fm.drag_at(v) / w * v, v, 1.225)) / 1000.0
		var vmax := 60.0
		while vmax < 260.0 and level.call(vmax) * 1000.0 < have:
			vmax += 1.0
		# autorotation, lever down
		fm = HandlingProbe._fm(f, Vector3(0, 520, 0))
		fm.engine_on = false
		fm.vel = Vector3(0, -8, -36)
		for i in int(40.0 / DT):
			fm.cyclic.y = clampf((36.0 + fm.vel.z) * 0.05 + 0.1, -0.5, 0.5)
			fm.step(DT)
		var most := fm.aero.hover_limit(RotorModel.RHO0) / fm.G
		print("%-8s %4.1f..%4.1f  %5d %5d   %6d %6d     %5d       %5d        %4d (%d)     %5d %5d %5d %5d        %5d @%d   %.2f" % [id, rad_to_deg(a.low_pitch), rad_to_deg(a.high_pitch), a.hover_w / 1000.0, have / 1000.0,
			most, fm.mass, climb.call(0.0), best, vmax, fm.top_speed_kt, level.call(40.0), level.call(70.0), level.call(100.0), level.call(fm.top_speed_kt), fm.vertical_speed_fpm(), fm.airspeed_kt(), fm.rpm])
	quit()
