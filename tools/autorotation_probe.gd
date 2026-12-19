extends SceneTree
## Engine-out autorotation from cruise, flown by a scripted pilot, for every aircraft:
## godot --headless --path . --script res://tools/autorotation_probe.gd
## Lever down, hold ~70 kt glide, flare at ~25 m, level and pull the lever at ~5 m.

const DT := 1.0 / 60.0


func _init() -> void:
	for id in AircraftDef.ORDER:
		var def := AircraftDef.by_id(id)
		var fm := HeliFlightModel.new()
		fm.configure(def.flight)
		fm.reset(Vector3(0, 300, 0))
		fm.on_ground = false
		fm.engine_on = true
		fm.rpm = 1.0
		fm.collective = 0.55
		fm._thrust_frac = 0.55
		fm.vel = Vector3(0, 0, -36)
		for i in 120:
			fm.cyclic = Vector2(0, 0.25)
			fm.step(DT)
		fm.engine_on = false
		var low_rpm := 9.0
		var phase := "glide"
		var t := 0.0
		var sink_max := 0.0
		while t < 90.0 and not (fm.on_ground and fm.vel.length() < 0.5) and not fm.crashed and not fm.tumbling:
			t += DT
			var h := fm.pos.y
			var kt := fm.airspeed_kt()
			if t < 1.0:
				fm.collective = move_toward(fm.collective, 0.55, DT)    # reaction time
			else:
				match phase:
					"glide":
						fm.collective = move_toward(fm.collective, 0.0, DT * 1.5)
						fm.cyclic.y = clampf((kt - 70.0) * -0.03, -0.4, 0.5)
						if h < 30.0: phase = "flare"
					"flare":
						fm.cyclic.y = -0.8
						if h < 7.0 or kt < 20.0: phase = "level"
					"level":
						fm.cyclic.y = 0.15
						# cushion: pull as much as it takes to stop the sink, no more
						fm.collective = move_toward(fm.collective, clampf(0.15 + (-fm.vel.y - 1.0) * 0.15, 0.0, 1.0), DT * 2.0)
			fm.step(DT)
			if OS.get_cmdline_user_args().has("trace") and int(t / DT) % 60 == 0:
				print("  %4.1fs %-6s h %5.1f  %3d kt  vs %+5d  rpm %3d  coll %.2f  pitch %+5.1f  bank %+5.1f  yawr %+.2f" % [t, phase, h, kt,
					int(fm.vertical_speed_fpm()), int(fm.rpm * 100), fm.collective, fm.pitch_deg(), fm.bank_deg(), fm.ang_vel.y])
			low_rpm = minf(low_rpm, fm.rpm)
			sink_max = maxf(sink_max, -fm.vel.y)
		var impacts := fm.pop_impacts()
		print("%-7s t=%.1fs low rpm %d%%, max sink %d fpm, worst impact %.1f m/s, crashed %s, tumbling %s, %s" % [
			id, t, int(low_rpm * 100), int(sink_max * 196.85), fm.worst_impact, fm.crashed, fm.tumbling,
			", ".join(impacts.map(func(e: Dictionary) -> String: return e["text"]))])
	quit()
