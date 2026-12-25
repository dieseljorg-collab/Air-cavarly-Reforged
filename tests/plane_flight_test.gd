extends SceneTree
## The C-130H flying: godot --headless --path . --script res://tests/plane_flight_test.gd
## The aeroplane flight model by itself: take-off run, climb, level cruise, turns, the stall with and
## without ASSIST, engines lost, landing with reverse and brakes, a hard landing, wheels up.

const DT := 1.0 / 60.0
const KT := HeliFlightModel.KT
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _plane() -> PlaneFlightModel:
	var fm := PlaneFlightModel.new()
	fm.configure(AircraftDef.by_id("c130").flight)
	fm.turbulence = 0.0
	return fm


func _airborne(kt: float, height := 600.0) -> PlaneFlightModel:
	var fm := _plane()
	fm.start_flying(Vector3(0, height, 0), 0.0, kt / KT)
	fm.gear = 0.0
	fm.gear_up = true
	return fm


func _fly(fm: PlaneFlightModel, seconds: float, each := Callable()) -> void:
	for i in int(seconds / DT):
		if each.is_valid():
			each.call()
		fm.step(DT)


## Down a 3 degree path to the ground at (0, 0), then stop. Returns [roll in metres, touchdown ft/min].
func _land(fm: PlaneFlightModel, kt: float) -> Array:
	fm.flap_target = 1.0
	fm.flap = 1.0
	fm.gear = 1.0
	fm.gear_up = false
	var t := 0.0
	while not fm.on_ground and not fm.crashed and t < 120.0:
		var h := fm.pos.y
		var sink := 3.0 if h > 14.0 else 1.0
		var path := asin(clampf(fm.vel.y / maxf(fm.vel.length(), 1.0), -1.0, 1.0))
		var aim := -sink / maxf(fm.vel.length(), 1.0)
		fm.cyclic.y = clampf(-aim / deg_to_rad(fm.climb_angle), -1.0, 1.0)
		fm.collective = clampf(0.30 + (kt / KT - fm.airspeed_kt() / KT) * 0.06, 0.05, 1.0) if h > 4.0 else 0.05
		fm.step(DT)
		t += DT
	var at := fm.pos
	fm.collective = 0.0
	fm.cyclic = Vector2.ZERO
	_fly(fm, 25.0)
	return [at.distance_to(fm.pos), fm.touchdown_fpm]


func _run() -> void:
	# --- take-off
	var fm := _plane()
	fm.reset(Vector3.ZERO, 0.0)
	_fly(fm, 3.0)
	_check("it stands still with the engines off", fm.pos.length() < 0.05 and fm.on_ground)
	fm.engine_on = true
	_fly(fm, 16.0)
	_check("the propellers come up to speed (%d %%) with the brakes on" % int(fm.rpm * 100), fm.rpm > 0.99 and fm.pos.length() < 0.1)
	fm.flap_target = 0.5
	_fly(fm, 5.0)
	fm.collective = 1.0
	fm.pedals = 0.0
	var off := -1.0
	var rot := fm.rotate_speed()
	for i in int(40.0 / DT):
		if fm.airspeed_kt() > rot * KT:
			fm.cyclic.y = -0.75
		fm.step(DT)
		if not fm.on_ground and off < 0.0:
			off = -fm.pos.z
			print("     off the ground after %d m at %d kt (rotate %d kt)" % [int(off), int(fm.airspeed_kt()), int(rot * KT)])
	_check("take-off run %d m: short enough for 570 m of runway" % int(off), off > 200.0 and off < 480.0)
	_check("it climbs away (%d m, %d ft/min)" % [int(fm.pos.y), int(fm.vertical_speed_fpm())], fm.pos.y > 150.0 and fm.vertical_speed_fpm() > 1200.0 and not fm.crashed)
	# without lifting the nose it stays down for longer
	fm = _plane()
	fm.reset(Vector3.ZERO, 0.0)
	fm.engine_on = true
	fm.rpm = 1.0
	fm.collective = 1.0
	_fly(fm, 14.0)
	_check("flaps up and nose down it is still rolling at %d kt" % int(fm.airspeed_kt()), fm.on_ground and fm.airspeed_kt() > 80.0)

	# --- cruise
	fm = _airborne(200.0)
	fm.collective = 1.0
	_fly(fm, 120.0)
	print("     level at full power: %d kt" % int(fm.airspeed_kt()))
	_check("top speed %d kt" % int(fm.airspeed_kt()), fm.airspeed_kt() > 280.0 and fm.airspeed_kt() < 350.0)
	_check("ASSIST holds it level (%.0f m from 600)" % fm.pos.y, absf(fm.pos.y - 600.0) < 25.0)
	fm = _airborne(220.0)
	fm.collective = 0.45
	fm.cyclic.x = 1.0
	_fly(fm, 20.0)
	var h0 := fm.heading_deg()
	var y0 := fm.pos.y
	_fly(fm, 5.0)
	var turned := wrapf(fm.heading_deg() - h0, -180.0, 180.0)
	_check("bank %d deg to the right turns it right, %.1f deg a second" % [int(fm.bank_deg()), turned / 5.0], fm.bank_deg() > 30.0 and turned > 10.0)
	_check("and it keeps its height in the turn (%.1f m)" % (fm.pos.y - y0), absf(fm.pos.y - y0) < 6.0)
	_check("no slip (%.1f deg)" % rad_to_deg(fm.beta), absf(rad_to_deg(fm.beta)) < 3.0)
	fm.cyclic = Vector2.ZERO
	_fly(fm, 8.0)
	_check("let go, it levels its wings (%.1f deg)" % fm.bank_deg(), absf(fm.bank_deg()) < 2.0)

	# --- the stall
	fm = _airborne(150.0, 1500.0)
	fm.collective = 0.0
	var slowest := [999.0]
	_fly(fm, 60.0, func() -> void: slowest[0] = minf(slowest[0], fm.airspeed_kt()))
	print("     engines idle, stick centred: slowest %d kt, stall %d kt, sinking %d ft/min" % [int(slowest[0]), int(fm.stall_speed() * KT), int(fm.vertical_speed_fpm())])
	_check("ASSIST keeps it flying when it gets slow, in a glide", fm.airspeed_kt() > fm.stall_speed() * KT * 0.97 and fm.vertical_speed_fpm() < -300.0 and fm.vertical_speed_fpm() > -3000.0)
	fm = _airborne(150.0, 1500.0)
	fm.assist = false
	fm.collective = 0.0
	fm.cyclic.y = -1.0
	var saw := [false, 0.0]
	_fly(fm, 30.0, func() -> void:
		saw[0] = saw[0] or fm.stalled
		saw[1] = maxf(saw[1], absf(fm.bank_deg())))
	_check("ASSIST OFF, pulled all the way: it stalls and drops a wing (%d deg)" % int(saw[1]), saw[0] and saw[1] > 12.0)
	fm.cyclic = Vector2(0, 0.6)
	fm.collective = 1.0
	_fly(fm, 8.0)
	fm.assist = true
	fm.cyclic = Vector2.ZERO
	_fly(fm, 14.0)
	_check("nose down and power brings it back (%d kt at %d m)" % [int(fm.airspeed_kt()), int(fm.pos.y)], not fm.stalled and fm.vel.y > -4.0 and fm.pos.y > 300.0 and not fm.crashed)
	fm = _airborne(150.0)
	var clean := fm.stall_speed() * KT
	fm.flap = 1.0
	_check("stalls at %d kt, with flaps at %d kt" % [int(clean), int(fm.stall_speed() * KT)], clean > 95.0 and clean < 125.0 and fm.stall_speed() * KT < 95.0)
	fm.flap_target = 1.0
	fm.vel *= 1.6
	_fly(fm, 8.0)
	_check("the flaps don't stay out at %d kt (%d %%)" % [int(fm.airspeed_kt()), int(fm.flap * 100)], fm.flap < 0.55)

	# --- engines out
	fm = _airborne(160.0)
	fm.collective = 1.0
	fm.power_available = 0.75
	fm.thrust_offset = 0.25 * -10.27
	_fly(fm, 30.0)
	_check("one engine out: it flies on level (%d kt, slip %.1f deg)" % [int(fm.airspeed_kt()), rad_to_deg(fm.beta)], fm.airspeed_kt() > 200.0 and absf(fm.pos.y - 600.0) < 25.0 and absf(rad_to_deg(fm.beta)) < 8.0)
	var h1 := fm.heading_deg()
	_fly(fm, 10.0)
	_check("and drifts towards the dead engine only slowly", absf(wrapf(fm.heading_deg() - h1, -180.0, 180.0)) < 25.0)

	# --- landing
	fm = _airborne(120.0, 90.0)
	var l := _land(fm, 105.0)
	print("     touched down at %d ft/min, stopped after %d m" % [int(l[1]), int(l[0])])
	_check("it lands softly and in one piece (%d ft/min)" % int(l[1]), not fm.crashed and fm.on_ground and not fm.gear_collapsed and l[1] < 420.0)
	_check("reverse and brakes stop it in %d m" % int(l[0]), l[0] < 420.0 and fm.vel.length() < 0.2)
	var p0 := fm.pos
	_fly(fm, 5.0)
	_check("and the brakes hold it", fm.pos.distance_to(p0) < 0.05)
	fm.collective = 0.12
	fm.pedals = 1.0
	var h2 := fm.heading_deg()
	_fly(fm, 14.0)
	_check("it taxies and turns right with the rudder (%d deg)" % int(wrapf(fm.heading_deg() - h2, -180, 180)), wrapf(fm.heading_deg() - h2, -180.0, 180.0) > 20.0 and fm.vel.length() > 1.0 and fm.vel.length() < 15.0)

	fm = _airborne(115.0, 40.0)
	fm.gear = 1.0
	fm.gear_up = false
	fm.flap = 1.0
	fm.flap_target = 1.0
	fm.assist = false
	fm.vel.y = -7.0
	fm.pos.y = 2.0
	fm.collective = 0.0
	_fly(fm, 6.0)
	_check("coming down at 1,200 ft/min breaks the gear", fm.gear_collapsed)
	fm = _airborne(110.0, 40.0)
	fm.flap = 1.0
	fm.flap_target = 1.0
	_fly_down_belly(fm)
	_check("wheels up it slides on its belly and stops (%s)" % fm.crash_reason, fm.crashed and fm.vel.length() < 2.0 and fm.basis.y.y > 0.9 and fm.crash_reason.contains("Wheels-up"))

	# --- into the ground
	fm = _airborne(200.0, 200.0)
	fm.assist = false
	fm.cyclic.y = 1.0
	_fly(fm, 25.0)
	_check("dived into the ground it is wrecked", fm.crashed)
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _fly_down_belly(fm: PlaneFlightModel) -> void:
	for i in int(70.0 / DT):
		fm.collective = 0.1
		var sink := 3.0 if fm.pos.y > 10.0 else 1.0
		fm.cyclic.y = clampf(sink / maxf(fm.vel.length(), 1.0) / deg_to_rad(fm.climb_angle), -1.0, 1.0) if not fm.on_ground else 0.0
		fm.step(DT)
