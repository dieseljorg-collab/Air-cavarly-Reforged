extends SceneTree
## System failures from battle damage: hydraulics, tail rotor (drive, gearbox oil, jammed
## pedals), engine flameout/surge and engine-out autorotation, for every aircraft:
## godot --headless --path . --script res://tests/failures_test.gd

const DT := 1.0 / 60.0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var fails := 0
	fails += _hydraulics()
	fails += _boost_off_flight()
	fails += _tail_gearbox()
	fails += _pedal_jam()
	fails += _engines()
	fails += _engine_out_yaw()
	fails += _autorotation()
	fails += _hover_engine_cut()
	fails += _repair()
	fails += await _helicopter()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _model(id: String, seed_value: int = 7) -> HeliDamageModel:
	return HeliDamageModel.from_file(AircraftDef.by_id(id).damage_path, seed_value)


func _fm(id: String = "uh60", h: float = 100.0) -> HeliFlightModel:
	var fm := HeliFlightModel.new()
	fm.configure(AircraftDef.by_id(id).flight)
	fm.reset(Vector3(0, h, 0))
	fm.on_ground = false
	fm.engine_on = true
	fm.rpm = 1.0
	return fm


func _hyd_zones(d: HeliDamageModel) -> Array:
	return d.zones.filter(func(z: HeliDamageModel.Zone) -> bool: return z.system == "hydraulics")


func _types(ev: Array) -> Array:
	return ev.map(func(e: Dictionary) -> String: return e["type"])


func _run(d: HeliDamageModel, fm: HeliFlightModel, seconds: float, fly := false) -> Array:
	var ev := []
	for i in int(seconds / DT):
		d.update(DT, fm)
		d.override_controls(fm, DT)
		if fly:
			fm.step(DT)
		ev.append_array(d.pop_events())
	return ev


# --- hydraulics ---------------------------------------------------------------------------
func _hydraulics() -> int:
	print("== hydraulics")
	var fails := 0
	var want := {"uh60": 3, "uh1b": 1, "mi8": 2, "mi35": 2, "gazelle": 1, "ah6": 0}
	for id in want:
		fails += _check("%s has %d hydraulic systems" % [id, want[id]], _hyd_zones(_model(id)).size() == want[id])
	var d := _model("uh60")
	var fm := _fm()
	var hyd := _hyd_zones(d)
	# a hit that doesn't reach the leak threshold does nothing
	d.damage_zone(hyd[0], 5.0)
	fails += _check("light hit: no leak", hyd[0].leak_t == 0.0)
	# shot through: leaks, then loses pressure after leak_s; the others keep the controls boosted
	d.damage_zone(hyd[0], hyd[0].max_hp * 0.3)
	var ev := d.pop_events()
	fails += _check("leaking after a heavy hit (%s)" % str(_types(ev)), _types(ev).has("hyd_leak") and hyd[0].leak_t > 0.0)
	var warn := d.warnings(fm).map(func(w: Array) -> String: return w[0])
	fails += _check("leak countdown on the caution panel (%s)" % str(warn), warn.any(func(w: String) -> bool: return w.begins_with("NO 1 HYD LEAK")))
	ev = _run(d, fm, float(hyd[0].p("leak_s", 45.0)) + 1.0)
	fails += _check("pressure gone after leak_s (%s)" % str(_types(ev)), hyd[0].depressurised and _types(ev).has("hyd_press"))
	fails += _check("one of three gone: still boosted", not d.hydraulics_failed() and fm.control_lag == 1.0)
	d.damage_zone(hyd[1], 9999.0)
	fails += _check("two of three gone: backup still boosts", not d.hydraulics_failed())
	d.damage_zone(hyd[2], 9999.0)
	ev = _run(d, fm, 0.1)
	fails += _check("all gone: BOOST OFF (%s)" % str(_types(ev)), d.hydraulics_failed() and _types(ev).has("hyd_fail"))
	fails += _check("heavy controls on the flight model (authority %.2f, lag %.2f)" % [fm.control_authority, fm.control_lag],
		fm.control_authority < 0.5 and fm.control_lag < 0.5)
	warn = d.warnings(fm).map(func(w: Array) -> String: return w[0])
	fails += _check("BOOST OFF red warning (%s)" % str(warn), warn.has("HYDRAULICS: BOOST OFF"))
	# the stick trails the hands
	fm.cyclic = Vector2.ZERO
	d.override_controls(fm, DT)
	fm.cyclic = Vector2(0, 1)
	fm.collective = 1.0
	d.override_controls(fm, 0.25)
	fails += _check("stick and lever lag the hands (cyclic %.2f, lever %.2f)" % [fm.cyclic.y, fm.collective],
		fm.cyclic.y < 0.3 and fm.collective < 0.6)
	# Little Bird: push-rods, nothing to lose
	var lb := _model("ah6")
	for z in lb.zones:
		lb.damage_zone(z, 9999.0)
	fails += _check("Little Bird can't lose hydraulics", not lb.hydraulics_failed())
	return fails


## Boost off: a bank asked for builds more slowly, and the auto hover won't hold.
func _boost_off_flight() -> int:
	print("== boost off in flight")
	var fails := 0
	for id in ["uh60", "uh1b", "mi8"]:
		var banks := []
		for broken in [false, true]:
			var d := _model(id)
			var fm := _fm(id)
			fm.collective = 0.5
			fm._thrust_frac = 0.5
			if broken:
				for z in _hyd_zones(d):
					d.damage_zone(z, 9999.0)
			for i in 60:
				fm.cyclic = Vector2(1, 0)
				d.update(DT, fm)
				d.override_controls(fm, DT)
				fm.step(DT)
			banks.append(fm.bank_deg())
		fails += _check("%s: 1 s of full right stick banks %.0f deg boosted, %.0f deg boost off" % [id, banks[0], banks[1]],
			banks[1] > 1.0 and banks[1] < banks[0] * 0.6)
	var d := _model("uh60")
	var fm := _fm("uh60", 10.0)
	for z in _hyd_zones(d):
		d.damage_zone(z, 9999.0)
	d.update(DT, fm)
	var hover := AutoHover.new()
	fails += _check("auto hover refuses with boost off (%s)" % hover.engage_problem(fm), hover.engage_problem(fm) == "no hydraulics")
	return fails


# --- tail rotor -----------------------------------------------------------------------------
func _tail_gearbox() -> int:
	print("== tail gearbox oil")
	var fails := 0
	var d := _model("uh1b")
	var fm := _fm("uh1b")
	var tr := d.zone("tail_rotor")
	tr.params["jam_chance"] = 0.0
	d.damage_zone(tr, tr.max_hp * 0.6)
	var ev := d.pop_events()
	fails += _check("shot-up tail gearbox leaks (%s)" % str(_types(ev)), _types(ev).has("tr_oil"))
	var warn := d.warnings(fm).map(func(w: Array) -> String: return w[0])
	fails += _check("TAIL GBX OIL countdown (%s)" % str(warn), warn.any(func(w: String) -> bool: return w.begins_with("TAIL GBX OIL")))
	ev = _run(d, fm, float(tr.p("gearbox_run_dry_s", 90.0)) - 5.0)
	fails += _check("still turning before it runs dry", tr.hp > 0.0 and not fm.tail_rotor_lost)
	ev = _run(d, fm, 6.0)
	fails += _check("then the drive fails (%s)" % str(_types(ev)), tr.hp <= 0.0 and fm.tail_rotor_lost)
	return fails


func _pedal_jam() -> int:
	print("== jammed pedals")
	var fails := 0
	var d := _model("uh60")
	d.zone("tail_rotor").params["jam_chance"] = 1.0
	var fm := _fm("uh60", 200.0)
	fm.collective = 0.5
	fm._thrust_frac = 0.5
	fm.pedals = 0.1
	d.damage_zone(d.zone("tail_rotor"), 5.0)
	var ev := _run(d, fm, 0.1)
	fails += _check("hit jams the tail rotor control (%s)" % str(_types(ev)), d.pedals_jammed and fm.pedals_jammed and _types(ev).has("tr_jam"))
	fails += _check("stuck where the pedals were (%.2f)" % d.jammed_pedals, is_equal_approx(d.jammed_pedals, 0.1))
	# pedals do nothing now
	var turn := []
	for p in [-1.0, 1.0]:
		var f2 := _fm("uh60", 200.0)
		f2.collective = 0.5
		f2._thrust_frac = 0.5
		f2.pedals_jammed = true
		f2.jammed_pedals = 0.0
		f2.pedals = p
		for i in 60:
			f2.step(DT)
		turn.append(f2.ang_vel.y)
	fails += _check("pedals do nothing (yaw rate %.2f / %.2f)" % turn, absf(turn[0] - turn[1]) < 0.05)
	# the collective steers the nose instead (UH-60 rotor turns anticlockwise: more lever = right)
	var yaw := []
	for c in [0.3, 0.7]:
		var f3 := _fm("uh60", 200.0)
		f3.pedals_jammed = true
		f3.collective = c
		f3._thrust_frac = c
		for i in 60:
			f3.step(DT)
		yaw.append(f3.ang_vel.y)
	fails += _check("less lever swings left, more right (yaw %.2f / %.2f, + = left)" % yaw, yaw[0] > 0.02 and yaw[1] < -0.02)
	return fails


# --- engines ---------------------------------------------------------------------------------
func _engines() -> int:
	print("== engines")
	var fails := 0
	var d := _model("uh60")
	var fm := _fm()
	var e1 := d.zone("engine_1")
	e1.params["flameout_chance"] = 1.0
	e1.params["fire_chance"] = 0.0
	d.damage_zone(e1, e1.max_hp * 0.7)
	var ev := _run(d, fm, 0.1)
	fails += _check("critical hit flames the engine out (%s)" % str(_types(ev)), e1.flamed_out and _types(ev).has("engine_out"))
	fails += _check("half the power left (%.2f)" % fm.power_available, is_equal_approx(fm.power_available, 0.5))
	var warn := d.warnings(fm).map(func(w: Array) -> String: return w[0])
	fails += _check("NO 1 ENGINE OUT on the panel (%s)" % str(warn), warn.has("NO 1 ENGINE OUT"))
	# a critical engine surges
	var d2 := _model("uh60")
	var e2 := d2.zone("engine_2")
	e2.params["flameout_chance"] = 0.0
	e2.params["fire_chance"] = 0.0
	d2.damage_zone(e2, e2.max_hp * 0.7)
	var fm2 := _fm()
	var lo := 9.0
	var hi := 0.0
	for i in 600:
		d2.update(DT, fm2)
		lo = minf(lo, fm2.power_available)
		hi = maxf(hi, fm2.power_available)
	fails += _check("critical engine surges (power %.2f..%.2f)" % [lo, hi], hi - lo > 0.04 and hi <= 1.0)
	return fails


## Engine cut in a hover: the tail rotor is still pushing for the hover torque, so the nose kicks
## the way the blades turn (left on a UH-60, right on a Mi-8) until the pedals catch it.
func _engine_out_yaw() -> int:
	print("== engine-out yaw kick")
	var fails := 0
	for id in ["uh60", "mi8"]:
		var fm := _fm(id, 200.0)
		fm.assist = false
		fm.collective = 0.5
		fm._thrust_frac = 0.5
		for i in 30:
			fm.step(DT)
		fm.engine_on = false
		for i in 30:
			fm.step(DT)
		var left := fm.ang_vel.y > 0.0
		fails += _check("%s: nose kicks %s (yaw %.2f)" % [id, "left" if left else "right", fm.ang_vel.y],
			left == (not fm.rotor_clockwise) and absf(fm.ang_vel.y) > 0.05)
	return fails


# --- autorotation ---------------------------------------------------------------------------
## A scripted pilot: lever down, hold ~70 kt, flare at ~25 m, level and cushion at ~7 m.
## Returns [crashed, worst impact m/s, lowest rotor rpm, seconds].
static func autorotate(id: String, pilot := true) -> Array:
	var fm := HeliFlightModel.new()
	fm.configure(AircraftDef.by_id(id).flight)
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
	var phase := "glide"
	var t := 0.0
	var low := 9.0
	while t < 90.0 and not (fm.on_ground and fm.vel.length() < 0.5) and not fm.crashed and not fm.tumbling:
		t += DT
		var h := fm.pos.y
		var kt := fm.airspeed_kt()
		if t < 1.0 or not pilot:
			fm.collective = move_toward(fm.collective, 0.55, DT)       # reaction time
		else:
			match phase:
				"glide":
					fm.collective = move_toward(fm.collective, 0.0, DT * 1.5)
					fm.cyclic.y = clampf((kt - 70.0) * -0.03, -0.4, 0.5)
					if h < 30.0: phase = "flare"
				"flare":
					# as much nose-up as keeps it coming down: a light rotor climbs away in a hard flare
					fm.cyclic.y = clampf(-0.8 + (fm.vel.y + 5.0) * 0.25, -0.8, 0.0)
					if h < 7.0 or kt < 20.0: phase = "level"
				"level":
					fm.cyclic.y = 0.15
					fm.collective = move_toward(fm.collective, clampf(0.15 + (-fm.vel.y - 1.0) * 0.15, 0.0, 1.0), DT * 2.0)
		fm.step(DT)
		low = minf(low, fm.rpm)
	# let a tumbling touchdown settle
	for i in 300:
		if fm.crashed:
			break
		fm.step(DT)
	return [fm.crashed, fm.worst_impact, low, t]


func _autorotation() -> int:
	print("== autorotation")
	var fails := 0
	for id in AircraftDef.ORDER:
		if AircraftDef.by_id(id).plane:
			continue    # no rotor to come down on: plane_flight_test flies it with an engine out
		var r := autorotate(id)
		fails += _check("%s: engine out at 1000 ft, flown down: lands (impact %.1f m/s, rotor low %d%%, %.0f s)" % [id, r[1], int(r[2] * 100), r[3]],
			not r[0] and float(r[1]) < 7.0)
	var r := autorotate("uh60", false)
	fails += _check("uh60: lever left up, rotor bleeds dry and it crashes (rotor low %d%%)" % int(r[2] * 100), r[0] and float(r[2]) < 0.5)
	# lever down, the rotor holds up in the glide (no overspeed past the clamp)
	var fm := _fm("uh60", 400.0)
	fm.vel = Vector3(0, 0, -35)
	fm.engine_on = false
	fm.collective = 0.0
	var sink := 0.0
	for i in 60 * 15:
		fm.cyclic.y = clampf((fm.airspeed_kt() - 70.0) * -0.03, -0.4, 0.5)
		fm.step(DT)
		sink = -fm.vertical_speed_fpm()
	fails += _check("steady glide: rotor %d%%, %d ft/min down (real UH-60 ~2,000-2,300)" % [int(fm.rpm * 100), int(sink)],
		fm.rpm > 0.9 and sink > 1200.0 and sink < 2400.0)
	return fails


## Engine cut in a low hover (hover autorotation): hold the lever, then pull it as it settles.
func _hover_engine_cut() -> int:
	print("== engine cut in a low hover")
	var fails := 0
	for id in ["uh60", "uh1b", "ah6"]:
		var fm := _fm(id, 0.0)
		fm.reset(Vector3.ZERO)
		fm.engine_on = true
		fm.rpm = 1.0
		# lift to a 2 m hover
		var c := 0.5
		for i in 60 * 8:
			c = clampf(c + (2.0 - fm.pos.y) * 0.002 - fm.vel.y * 0.01, 0.0, 1.0)
			fm.collective = c
			fm.step(DT)
		fm.engine_on = false
		for i in 60 * 6:
			if fm.crashed:
				break
			fm.collective = clampf(c + (-fm.vel.y) * 0.2, 0.0, 1.0)
			fm.step(DT)
		fails += _check("%s: engine cut at %.1f m, cushioned down (impact %.1f m/s)" % [id, 2.0, fm.worst_impact], not fm.crashed and fm.worst_impact < 7.0)
	return fails


func _repair() -> int:
	print("== FOB repair")
	var fails := 0
	var d := _model("uh60")
	var fm := _fm()
	for z in _hyd_zones(d):
		d.damage_zone(z, 9999.0)
	d.zone("engine_1").flamed_out = true
	d.pedals_jammed = true
	for i in 600:
		if d.repair_step(0.1, 0.2, 0.2):
			break
	d.update(DT, fm)
	fails += _check("repaired: boost back, engine relit, pedals free",
		not d.hydraulics_failed() and not d.zone("engine_1").flamed_out and not d.pedals_jammed and fm.control_lag == 1.0)
	return fails


# --- in the game -------------------------------------------------------------------------------
func _helicopter() -> int:
	print("== helicopter")
	var fails := 0
	var heli := Helicopter.new()
	heli.def = AircraftDef.by_id("uh60")
	root.add_child(heli)
	var tc := TouchControls.new()
	root.add_child(tc)
	await process_frame
	heli.attach_controls(tc)
	heli.set_physics_process(false)
	heli.fm.reset(Vector3(0, 300, 0))
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.fm.vel = Vector3(0, 0, -35)
	tc.collective = 0.5
	var got := []
	heli.damage_event.connect(func(e: Dictionary) -> void: got.append(e["type"]))
	heli._physics_process(DT)
	heli.damage.damage_zone(heli.damage.zone("engine_1"), 9999.0)
	heli.damage.damage_zone(heli.damage.zone("engine_2"), 9999.0)
	heli._physics_process(DT)
	fails += _check("both engines shot out: ENGINE POWER LOST event (%s)" % str(got), got.has("power_lost"))
	heli._update_hud()
	var line := String(tc.hud_lines[0])
	fails += _check("coach: lever down (%s)" % line.get_slice("   ", 6), line.contains("COLLECTIVE DOWN"))
	tc.collective = 0.0
	heli.fm.collective = 0.0
	heli.fm.pos.y = 15.0
	heli._update_hud()
	line = String(tc.hud_lines[0])
	fails += _check("coach near the ground: flare (%s)" % line, line.contains("FLARE"))
	heli.fm.pos.y = 4.0
	heli._update_hud()
	line = String(tc.hud_lines[0])
	fails += _check("coach at the bottom: cushion (%s)" % line, line.contains("CUSHION"))
	heli.queue_free()
	tc.queue_free()
	return fails


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
