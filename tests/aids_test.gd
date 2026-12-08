extends SceneTree
## Headless check of the tilt setup, gyro blending and vibration:
## godot --headless --path . --script res://tests/aids_test.gd

func _init() -> void:
	var fails := 0
	var c := TouchControls.new()
	c.size = Vector2(1600, 720)
	# setup panel changes and saved settings
	c.open_calibration(true)
	fails += _check("panel shows only its own buttons", c._buttons().size() == TouchControls.CAL_ITEMS.size())
	var sens0 := c.tilt_max_deg
	c._calib_action("cal_sens_up")
	c._calib_action("cal_dead_up")
	c._calib_action("cal_inv_roll")
	c._calib_action("cal_gyro")
	fails += _check("more sensitive = less tilt for full stick", c.tilt_max_deg < sens0)
	var path := "user://aids_test_controls.cfg"
	c.save_settings(path)
	var c2 := TouchControls.new()
	c2.load_settings(path)
	fails += _check("settings come back after a restart", is_equal_approx(c2.tilt_max_deg, c.tilt_max_deg)
		and is_equal_approx(c2.tilt_deadzone_deg, 3.0) and c2.tilt_roll_sign < 0.0 and not c2.gyro_enabled)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	for b in c._buttons():
		var r: Rect2 = b[2]
		if not c.calib_rect().encloses(r):
			fails += _check("button %s inside the panel" % b[0], false)
	# gyro blending: the phone tips 20 deg in 0.2 s and the gravity sensor lags 0.15 s behind;
	# the gyro, whichever sign the platform reports it with, should keep the estimate closer
	for flip: float in [1.0, -1.0]:
		var t := TouchControls.new()
		var dt := 1.0 / 60.0
		var angle := 0.0
		var lagged := Vector3(0, 0, -1)
		var est := Vector3.ZERO
		var err_with := 0.0
		var err_without := 0.0
		var worst_with := 0.0
		var worst_without := 0.0
		# picking the phone up: a second of small wobble teaches it which way the gyro turns
		for i in 60:
			var wob := deg_to_rad(40.0) * cos(i * dt * TAU)
			angle += wob * dt
			var tw := Vector3(0, 0, -1).rotated(Vector3(0, 1, 0), angle)
			lagged = lagged.lerp(tw, 1.0 - exp(-dt / 0.15)).normalized()
			t._with_gyro(lagged, Vector3(0, wob, 0) * flip, dt)
		angle = 0.0
		lagged = Vector3(0, 0, -1)
		for i in 30:
			t._with_gyro(lagged, Vector3.ZERO, dt)
		for i in 120:
			var rate := deg_to_rad(100.0) if i < 12 else 0.0
			angle += rate * dt
			var truth := Vector3(0, 0, -1).rotated(Vector3(0, 1, 0), angle)
			# the gyro, in the sign this platform uses
			var w := Vector3(0, rate, 0) * flip
			lagged = lagged.lerp(truth, 1.0 - exp(-dt / 0.15)).normalized()
			est = t._with_gyro(lagged, w, dt)
			err_with += rad_to_deg(est.angle_to(truth)) / 120.0
			err_without += rad_to_deg(lagged.angle_to(truth)) / 120.0
			worst_with = maxf(worst_with, rad_to_deg(est.angle_to(truth)))
			worst_without = maxf(worst_without, rad_to_deg(lagged.angle_to(truth)))
		print("gyro sign %+d: mean error %.2f deg (worst %.1f) with gyro, %.2f (worst %.1f) without" % [flip, err_with, worst_with, err_without, worst_without])
		fails += _check("gyro (sign %+d) follows the phone more closely" % flip, err_with < err_without * 0.8 and worst_with < worst_without)
		fails += _check("and settles on the sensor once still", est.angle_to(Vector3(0, 0, -1).rotated(Vector3(0, 1, 0), angle)) < deg_to_rad(0.5))
	# vibration: touchdown and a crash pulse
	var h := Haptics.new()
	var heli := Helicopter.new()
	heli._load_model()
	heli.guns = DoorGuns.new(heli.model)
	heli.damage = HeliDamageModel.from_file(heli.damage_definition)
	h.heli = heli
	heli.fm.reset(Vector3(0, 2, 0)); heli.fm.engine_on = true; heli.fm.rpm = 1.0; heli.fm.on_ground = false
	h._was_on_ground = false
	heli.fm.collective = 0.3
	for i in 120:
		heli.fm.step(1.0 / 60.0)
		h._physics_process(1.0 / 60.0)
	fails += _check("touchdown buzzes (%s)" % str(h.pulses), h.pulses.size() == 1)
	h.enabled = false
	h.pulse(50, 1.0)
	fails += _check("VIBRATION off stays quiet", h.pulses.size() == 1)
	var weak := Haptics.buzz(30, 0.2)
	fails += _check("short weak pulses are stretched so a phone can feel them (%s)" % str(weak),
		weak[0] >= 60 and weak[1] >= 0.55)
	heli.free()
	# held near upright, tipping toward you past vertical (the screen faces a little down)
	# must keep reading as pulling back, then pushing forward again must read forward
	for up_axis: int in [0, 1]:
		var tc := TouchControls.new()
		tc.gyro_enabled = false
		var seq := [[5.0, 0.0], [5.0 - 30.0, -1.0], [5.0 + 15.0, 1.0], [5.0 - 30.0, -1.0], [5.0 + 15.0, 1.0]]
		var ok := true
		var got := []
		for k in seq.size():
			var a := deg_to_rad(seq[k][0])
			var gv := Vector3(0, 0, -sin(a))
			gv[up_axis] = -cos(a)
			Input.set_gravity(gv * 9.8)
			for i in 60:
				tc._update_tilt(1.0 / 60.0)
			got.append(snappedf(tc.tilt.y, 0.01))
			if seq[k][1] == 0.0:
				ok = ok and absf(tc.tilt.y) < 0.05
			else:
				ok = ok and signf(tc.tilt.y) == seq[k][1] and absf(tc.tilt.y) > 0.2
		fails += _check("upright, tipping back past vertical and forward again (up axis %d): %s" % [up_axis, str(got)], ok)
		tc.free()
	# tilt pitch works both ways however the phone is held, upright through nearly flat
	# (landscape: the screen's up axis is x, screen facing up means gravity z < 0)
	for hold_deg: float in [0.0, 20.0, 45.0, 70.0]:
		for dir: float in [1.0, -1.0]:
			var tc := TouchControls.new()
			tc.gyro_enabled = false
			var a := deg_to_rad(hold_deg)
			Input.set_gravity(Vector3(-cos(a), 0, -sin(a)) * 9.8)
			tc._update_tilt(1.0 / 60.0)
			var b := a + dir * deg_to_rad(15.0)   # +: top tipped away, screen turns upward
			Input.set_gravity(Vector3(-cos(b), 0, -sin(b)) * 9.8)
			for i in 60:
				tc._update_tilt(1.0 / 60.0)
			fails += _check("held %d deg back, tipped %s: pitch %.2f" % [hold_deg, "away" if dir > 0 else "toward you", tc.tilt.y],
				signf(tc.tilt.y) == dir and absf(tc.tilt.y) > 0.2 and absf(tc.tilt.x) < 0.05)
			tc.free()
	Input.set_gravity(Vector3.ZERO)
	print("FAILED: %d" % fails if fails else "ALL PASSED")
	quit(1 if fails else 0)


func _check(what: String, ok: bool) -> int:
	print(("ok   " if ok else "FAIL ") + what)
	return 0 if ok else 1
