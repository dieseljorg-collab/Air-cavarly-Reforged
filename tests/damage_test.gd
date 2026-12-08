extends SceneTree
## Headless check of hit zones and what damage does to the flight model:
## godot --headless --path . --script res://tests/damage_test.gd

const DEF := "res://data/damage/blackhawk.json"
const DT := 1.0 / 60.0


func _init() -> void:
	var fails := 0
	var d := HeliDamageModel.from_file(DEF, 7)
	fails += _check("loads %d zones for %s" % [d.zones.size(), d.aircraft], d.zones.size() >= 10)

	# a round through the cockpit from the left: skin, then copilot (left seat), the pilot behind
	var hits := d.trace(Vector3(-10, 1.45, -2.75), Vector3.RIGHT)
	var order := []
	for h in hits:
		order.append((h[0] as HeliDamageModel.Zone).id)
	print("left to right through the cockpit: ", order)
	fails += _check("cockpit ray meets fuselage, copilot, pilot in order", order.slice(0, 3) == ["fuselage", "copilot", "pilot"])
	var r := d.apply_round(Vector3(-10, 1.45, -2.75), Vector3.RIGHT, 30.0)
	fails += _check("skin passes part of the round on to the crew (copilot %d hp)" % d.zone("copilot").hp,
		d.zone("copilot").hp < 100.0 and d.zone("fuselage").hp < 900.0)
	fails += _check("a round from below the tail meets the tail rotor or boom",
		_ids(d.trace(Vector3(0.4, -20, 10.0), Vector3.UP)).has("tail_rotor"))
	fails += _check("a ray down through the disc meets the main rotor", _ids(d.trace(Vector3(5, 30, 0), Vector3.DOWN)).has("main_rotor"))
	fails += _check("a ray clear of the aircraft meets nothing", d.trace(Vector3(-10, 8, 20), Vector3.RIGHT).is_empty())
	# blades cover only part of the disc: most rounds go through
	var through := 0
	for i in 400:
		var dd := HeliDamageModel.from_file(DEF, i + 1)
		if dd.apply_round(Vector3(6, 30, 0), Vector3.DOWN, 10.0)["hit"]:
			through += 1
	fails += _check("about one round in ten through the disc hits a blade (%d / 400)" % through, through > 15 and through < 70)

	# a few rifle rounds into the fuselage are minor: nothing changes in flight
	d.reset()
	for i in 8:
		d.apply_round(Vector3(-10, 1.0, -1.0 + i * 0.1), Vector3.RIGHT, 9.0)
	var fm := _hover()
	d.update(DT, fm)
	fails += _check("fuselage hits are minor (no warnings: %s)" % str(d.warnings(fm)), d.warnings(fm).is_empty() and fm.power_available == 1.0 and fm.control_authority == 1.0)

	# pilot killed: the copilot takes the controls after a moment
	d.reset()
	d.damage_zone(d.zone("pilot"), 200.0)
	fails += _check("pilot killed, copilot taking over", d.flying == "copilot" and not d.can_fly())
	for i in 60 * 3:
		d.update(DT, fm)
	fails += _check("copilot has the controls", d.can_fly())
	# both killed: nobody flies and it goes in
	d.damage_zone(d.zone("copilot"), 200.0)
	fm = _hover()
	var t := 0.0
	var went_in := ""
	while t < 40.0 and went_in == "":
		d.update(DT, fm)
		d.override_controls(fm, DT)
		fm.step(DT)
		t += DT
		for e: Dictionary in fm.pop_impacts():
			if e["crash"]:
				went_in = e["text"]
	fails += _check("nobody at the controls goes in (%s after %.0f s)" % [went_in, t], went_in != "")

	# wounded pilot: shakier, softer controls, still flying
	d.reset()
	d.damage_zone(d.zone("pilot"), 60.0)
	fm = _hover()
	d.update(DT, fm)
	fails += _check("wounded pilot: noise %.2f, authority %.2f" % [fm.control_noise, fm.control_authority], fm.control_noise > 0.1 and fm.control_authority < 1.0 and d.can_fly())

	# tail rotor shot off in the hover: the aircraft spins
	d.reset()
	d.damage_zone(d.zone("tail_rotor"), 500.0)
	fm = _hover()
	var spin := _yaw_over(d, fm, 4.0)
	fails += _check("tail rotor gone in the hover spins it (%d deg in 4 s)" % int(spin), spin > 180.0)
	# ... but in fast forward flight the fin keeps it nearly straight
	fm = _hover()
	fm.vel = -fm.basis.z * 60.0
	fm.collective = 0.55
	var drift := _yaw_over(d, fm, 4.0)
	fails += _check("tail rotor gone at speed: much less yaw (%d deg in 4 s)" % int(drift), drift < spin * 0.5)
	# ... and with the power off (autorotation) the torque goes away
	d.reset()
	d.damage_zone(d.zone("tail_rotor"), 500.0)
	fm = _hover()
	fm.engine_on = false
	fm.collective = 0.1
	var auto_yaw := _yaw_over(d, fm, 2.0)
	fails += _check("tail rotor gone, engines off: little yaw (%d deg in 2 s)" % int(auto_yaw), auto_yaw < 60.0)

	# one engine out: half power. Pulling hard droops the rotor, a light lever holds it
	d.reset()
	d.damage_zone(d.zone("engine_1"), 500.0)
	fm = _hover()
	fm.collective = 0.9
	_fly(d, fm, 6.0)
	fails += _check("one engine out: power %.2f, rotor droops to %d%% at high collective" % [fm.power_available, int(fm.rpm * 100)], fm.power_available == 0.5 and fm.rpm < 0.75)
	fm = _hover()
	fm.collective = 0.4
	_fly(d, fm, 6.0)
	fails += _check("one engine out: rotor holds %d%% at low collective" % int(fm.rpm * 100), fm.rpm > 0.98)

	# both engines out: autorotation keeps the rotor turning in a descent with the lever down
	d.reset()
	d.damage_zone(d.zone("engine_1"), 500.0)
	d.damage_zone(d.zone("engine_2"), 500.0)
	fm = _hover(400.0)
	fm.collective = 0.08
	fm.cyclic = Vector2(0, 0.3)
	_fly(d, fm, 15.0)
	print("autorotation after 15 s: rpm %d%%, sink %d fpm, alt %d ft" % [int(fm.rpm * 100), int(fm.vertical_speed_fpm()), int(fm.altitude_ft())])
	fails += _check("autorotation keeps rotor RPM up (%d%%)" % int(fm.rpm * 100), fm.rpm > 0.8 and not fm.crashed)

	# transmission hit hard: oil leak, then it seizes and the rotor stops
	d.reset()
	d.damage_zone(d.zone("transmission"), 100.0)
	fm = _hover(3000.0)
	# oil runs out twice as fast with the rotor turning: UH-60 gearbox ~2 min of game time
	_fly(d, fm, float(d.zone("transmission").p("run_dry_s", 60.0)) / 2.0 + 5.0)
	fails += _check("transmission runs dry and seizes (rpm %d%%)" % int(fm.rpm * 100), d.seized and fm.power_available == 0.0 and fm.rpm < 0.5)

	# main rotor destroyed: no lift, it falls and crashes
	d.reset()
	d.damage_zone(d.zone("main_rotor"), 999.0)
	fm = _hover(80.0)
	_fly(d, fm, 15.0)
	fails += _check("main rotor failure crashes (%s)" % fm.crash_reason, fm.crashed)

	# fuel leak empties the tanks and stops the engines
	d.reset()
	d.fuel = 30.0
	d.fuel_leak = 5.0
	fm = _hover(1000.0)
	_fly(d, fm, 8.0)
	fails += _check("empty tanks: no power (%s)" % str(d.warnings(fm)), fm.power_available == 0.0)

	# rotor head hit counts against the main rotor
	d.reset()
	d.apply_round(Vector3(-10, 3.3, 0), Vector3.RIGHT, 50.0)
	fails += _check("rotor head hits damage the main rotor (%d hp)" % d.zone("main_rotor").hp, d.zone("main_rotor").hp < 220.0)

	# enemies firing at a hovering aircraft: they hit, mostly the big zones
	var aa := EnemyAntiAir.new(3)
	var shooters := []
	for i in 6:
		var b := SoldierBrain.new(i, SoldierBrain.ENEMY, Vector3(-10 + i * 4, 0, -150))
		shooters.append(b)
	d = HeliDamageModel.from_file(DEF, 11)
	var heli_x := Transform3D(Basis.IDENTITY, Vector3(0, 30, -20))
	var fired := 0
	var hit := 0
	var counts := {}
	for i in 60 * 30:
		for s: Dictionary in aa.update(DT, shooters, heli_x * Vector3(0, 1.4, 0), Vector3.ZERO, true, [] as Array[AABB]):
			fired += 1
			var res := _fly_round(d, heli_x, s)
			if res["hit"]:
				hit += 1
				var first: String = res["zones"][0]
				counts[first] = counts.get(first, 0) + 1
	print("30 s hovering 130 m from 6 riflemen: %d rounds, %d hits, first zone hit: %s" % [fired, hit, counts])
	print("  warnings: ", d.warnings())
	fails += _check("riflemen fire and hit a hovering aircraft", fired > 100 and hit > 10)
	fails += _check("most hits land in the fuselage", int(counts.get("fuselage", 0)) >= hit / 3)
	var far := EnemyAntiAir.new(4)
	var none := far.update(1.0, shooters, Vector3(0, 30, 600), Vector3.ZERO, true, [] as Array[AABB])
	fails += _check("out of range: no fire", none.is_empty())

	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


## Flies one enemy round (Ballistics) at a parked aircraft and applies it where it strikes.
func _fly_round(d: HeliDamageModel, heli_x: Transform3D, s: Dictionary) -> Dictionary:
	var inv := heli_x.affine_inverse()
	var p: Vector3 = s["from"]
	var v: Vector3 = s["vel"]
	var rid: String = s["round"]
	var t := 0.0
	while t < 4.0:
		var nv := Ballistics.step_velocity(v, Ballistics.drag(rid), DT, Ballistics.thrust_at(rid, t))
		var np := p + (v + nv) * 0.5 * DT
		var seg := np - p
		if (np - heli_x.origin).length() < 40.0:
			var res := d.apply_round(inv * p, (inv.basis * seg).normalized(), s["damage"], seg.length())
			if res["hit"]:
				return res
		p = np
		v = nv
		t += DT
	return {"hit": false}


func _hover(alt: float = 60.0) -> HeliFlightModel:
	var fm := HeliFlightModel.new()
	fm.reset(Vector3(0, alt, 0))
	fm.rpm = 1.0
	fm.engine_on = true
	fm.on_ground = false
	fm.collective = 0.5
	return fm


func _fly(d: HeliDamageModel, fm: HeliFlightModel, seconds: float) -> float:
	var t := 0.0
	while t < seconds and not fm.crashed:
		d.update(DT, fm)
		d.override_controls(fm, DT)
		fm.step(DT)
		t += DT
	return t


func _yaw_over(d: HeliDamageModel, fm: HeliFlightModel, seconds: float) -> float:
	var total := 0.0
	var last := fm.heading_deg()
	var t := 0.0
	while t < seconds and not fm.crashed:
		d.update(DT, fm)
		fm.step(DT)
		var h := fm.heading_deg()
		total += absf(wrapf(h - last, -180.0, 180.0))
		last = h
		t += DT
	return total


func _ids(hits: Array) -> Array:
	var out := []
	for h in hits:
		out.append((h[0] as HeliDamageModel.Zone).id)
	return out


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
