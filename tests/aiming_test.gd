extends SceneTree
## Rocket pipper and fine aim: godot --headless --path . --script res://tests/aiming_test.gd
## The rocket pipper (HeliRockets.impact_point) must predict where fired pairs really burst, in a
## dive, level and moving, at the 60 Hz and the 30 Hz (battery saver) physics rates. Fine aim
## must hold the nose where it was when FIRE went down, scale further tilt, and blend back out.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	for id in ["uh1b", "mi8"]:
		var d := AircraftDef.by_id(id)
		if not d.available():
			continue
		var h := Helicopter.new()
		h.def = d
		h.spawn = Vector3(0, 200, 0)
		root.add_child(h)
		var flat := func(_p: Vector3) -> float: return 0.0
		var hill := func(p: Vector3) -> float: return 20.0 + 0.05 * p.z    # ground rising ahead
		for case in [["dive 12 deg, still", -12.0, Vector3.ZERO, 200.0, flat, 60.0],
				["dive 8 deg, 50 m/s fwd", -8.0, Vector3(0, -5, -50), 300.0, flat, 60.0],
				["level, 40 m/s, rising ground", -2.0, Vector3(0, 0, -40), 150.0, hill, 60.0],
				["dive 15 deg at 30 Hz", -15.0, Vector3(0, -3, -30), 250.0, flat, 30.0]]:
			_case(h, id + " " + case[0], case[1], case[2], case[3], case[4], case[5])
		h.queue_free()
	_fine_aim()
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)


func _case(h: Helicopter, what: String, pitch_deg: float, vel: Vector3, alt: float, ground: Callable, hz: float) -> void:
	var r := h.rockets
	r.set_physics_process(false)
	r.ground_height = ground
	var bursts: Array[Vector3] = []
	r.exploded.connect(func(at: Vector3) -> void: bursts.append(at))
	r.rearm()
	h.fm.reset(Vector3(0, alt, 0))
	h.fm.vel = vel
	h.fm.basis = Basis(Vector3.RIGHT, deg_to_rad(pitch_deg))
	h.global_transform = Transform3D(h.fm.basis, Vector3(0, alt, 0))
	var pred: Dictionary = r.impact_point(vel)
	r._cooldown = 0.0
	r.fire_pair()
	var t := 0.0
	while r._rockets.size() > 0 and t < 15.0:
		r._physics_process(1.0 / hz)
		t += 1.0 / hz
	for c in r.exploded.get_connections():
		r.exploded.disconnect(c.callable)
	var mid := Vector3.ZERO
	for b in bursts:
		mid += b
	if bursts.is_empty():
		_check(what + ": rockets came down", false)
		return
	mid /= bursts.size()
	var p: Vector3 = pred["point"]
	var dist := h.global_position.distance_to(mid)
	var err := p.distance_to(mid) if p != Vector3.INF else INF
	print("  %s: range %.0f m, flight %.2f s (pred %.2f), pipper off by %.1f m" % [what, dist, t, pred["time"], err])
	# within the 9 m blast radius, or 1 % of range, whichever is bigger
	_check(what + ": pipper on the burst point", err < maxf(HeliRockets.BLAST_RADIUS * 0.6, dist * 0.01))


func _fine_aim() -> void:
	var tc := TouchControls.new()
	root.add_child(tc)
	tc.tilt_enabled = true
	tc.fine_aim_enabled = true
	tc.tilt = Vector2(0.1, -0.3)
	tc._update_fine_aim(1.0 / 60.0)
	_check("no fine aim without FIRE", not tc.fine_aim_active and tc.aim_tilt() == tc.tilt)
	tc.rocket_trigger = true
	tc._update_fine_aim(1.0 / 60.0)
	_check("FIRE held: fine aim on", tc.fine_aim_active)
	_check("no jump when it starts", tc.aim_tilt().is_equal_approx(Vector2(0.1, -0.3)))
	tc.tilt = Vector2(0.1, -0.1)       # tip the phone 0.2 further back
	tc._update_fine_aim(1.0 / 60.0)
	var a := tc.aim_tilt()
	_check("further tilt moves the nose 40 %% as much (%.3f)" % a.y, absf(a.y - (-0.3 + 0.2 * TouchControls.FINE_AIM_GAIN)) < 1e-4)
	tc.rocket_trigger = false
	tc._update_fine_aim(TouchControls.FINE_AIM_BLEND * 0.5)
	var mid := tc.aim_tilt()
	_check("blends back out after release (%.3f)" % mid.y, mid.y > a.y and mid.y < -0.1)
	tc._update_fine_aim(TouchControls.FINE_AIM_BLEND)
	_check("normal tilt again", tc.aim_tilt() == tc.tilt and not tc.fine_aim_active)
	tc.weapon_trigger["cannon"] = true
	tc._update_fine_aim(1.0 / 60.0)
	_check("GUN held: fine aim too", tc.fine_aim_active)
	tc.weapon_trigger["cannon"] = false
	tc._update_fine_aim(1.0)
	tc.fine_aim_enabled = false
	tc.rocket_trigger = true
	tc._update_fine_aim(1.0 / 60.0)
	_check("switched off in the menu: no fine aim", not tc.fine_aim_active and tc.aim_tilt() == tc.tilt)
	tc.rocket_trigger = false
	tc.fine_aim_enabled = true
	tc.gunner_mode = true
	tc.rocket_trigger = true
	tc._update_fine_aim(1.0 / 60.0)
	_check("not at a door gun", not tc.fine_aim_active)
	tc.queue_free()
