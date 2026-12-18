extends SceneTree
## What 3 s of a small roll input (0.3, a tilt held too long) and a collective pull do at hover and at cruise.
## godot --headless --path . --script res://tools/spin_probe.gd -- [aircraft_id] [off|on|agile]
const DT := 1.0 / 60.0

func _init() -> void:
	var args := OS.get_cmdline_user_args()
	var id: String = args[0] if args.size() > 0 else "mh6"
	var mode: String = args[1] if args.size() > 1 else "off"
	for start_speed in [0.0, 25.0]:
		var fm := HeliFlightModel.new()
		fm.configure(AircraftDef.by_id(id).flight)
		fm.turbulence = 0.0
		fm.reset(Vector3(0, 60, 0))
		fm.on_ground = false
		fm.engine_on = true
		fm.rpm = 1.0
		fm.assist = mode != "off"
		if mode == "agile" and "agile" in fm:
			fm.set("agile", true)
		fm.vel = Vector3(0, 0, -start_speed)
		var ap := AutoHover.new()
		# hover collective
		fm.collective = 1.0 / fm.max_thrust_ratio
		fm._thrust_frac = fm.collective
		print("== %s %s, start %d m/s" % [id, mode, start_speed])
		for i in int(12.0 / DT):
			var t := i * DT
			fm.cyclic = Vector2(0.3 if t >= 1.0 and t < 4.0 else 0.0, 0.1 if start_speed > 0 else 0.0)
			fm.pedals = 0.0
			# hold height roughly
			fm.collective = clampf(1.0 / fm.max_thrust_ratio / maxf(fm.basis.y.y, 0.5) - fm.vel.y * 0.05, 0, 1) + (0.25 if t > 3.0 and t < 6.0 else 0.0)
			fm.step(DT)
			if i % 60 == 0:
				var f := -fm.basis.z
				var r := fm.basis.x
				print("t %4.1f  bank %6.1f  pitch %6.1f  yawrate %6.1f deg/s  speed %5.1f  alt %5.1f" % [t, rad_to_deg(-asin(r.y)), rad_to_deg(asin(f.y)), rad_to_deg(fm.ang_vel.y), Vector2(fm.vel.x, fm.vel.z).length(), fm.pos.y])
	quit()
