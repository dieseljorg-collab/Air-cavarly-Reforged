extends SceneTree
## Sling loads on the Germany map: godot --headless --path . --script res://tests/sling_test.gd
## Each helicopter picks a load, AUTO HOVER takes it over, it is hooked up, lifted, flown, and set down;
## then the ways it goes wrong: dropped, swung too hard, too heavy for the hook, a crash, RESET.

const DT := 1.0 / 60.0
var fails := 0
var world: Node3D
var heli: Helicopter
var ops: SlingOps
var controls: TouchControls
var pool: MotorPool


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false      # not saved
	MissionDirector.selected = ""
	_main.call_deferred()


func _main() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 3:
		await process_frame
	paused = true
	heli = world.get_node("BlackHawk")
	ops = world.get_node("SlingOps")
	controls = heli.controls
	pool = ops.pool
	controls.tilt_enabled = false
	for v in pool.vehicles:
		(pool.views[v.id] as VehicleView).sync(0.0)
	_physics_alone()
	for run: Array in [["uh1b", "stores", 5], ["uh60", "humvee", 6], ["ch47", "m198", 7], ["ch53", "m198", 7]]:
		_flight(run[0], run[1])
	_goes_wrong()
	print("sling_test: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


## The cable without a pilot: a load on an aircraft that is held still hangs, swings at the right pace, and
## pulls with its weight, at 30 steps a second as at 60.
func _physics_alone() -> void:
	for hz: float in [60.0, 30.0]:
		var fm := HeliFlightModel.new()
		fm.pos = Vector3(0, 100, 0)
		var l := SlingLoad.new()
		l.setup(SlingGear.LOADS["m102"], Transform3D(Basis.IDENTITY, Vector3.ZERO))
		l.pos = Vector3(0, 100 - l.length(), 0)
		l.on_ground = false
		var flat := func(_p: Vector3) -> float: return 0.0
		for i in int(12 * hz):
			l.step(1.0 / hz, fm, Vector3.ZERO, flat)
		_check("%d Hz: it hangs straight (%.1f deg) and pulls its weight (%.0f of %.0f N)" % [hz, rad_to_deg(l.swing()), l.tension, 1500 * 9.81],
			l.swing() < 0.02 and absf(l.tension - 1500 * 9.81) < 150 and fm.ext_force.y < 0)
		l.vel.x = 2.0
		var passes: Array[float] = []
		var t := 0.0
		while t < 40.0:
			var was := l.pos.x
			l.step(1.0 / hz, fm, Vector3.ZERO, flat)
			t += 1.0 / hz
			if (was < 0.0) != (l.pos.x < 0.0):
				passes.append(t)
		var period := (passes[4] - passes[0]) / 2.0
		_check("%d Hz: swings every %.2f s (pendulum: %.2f)" % [hz, period, TAU * sqrt(l.length() / 9.81)], absf(period - TAU * sqrt(l.length() / 9.81)) < 0.15)


var clock := 0.0

func _steps(seconds: float, each := Callable()) -> void:
	for i in int(seconds / DT):
		clock += DT
		if i % 3 == 0:
			ops.note(clock)
		if each.is_valid():
			each.call()
		heli._physics_process(DT)
		ops._physics_process(DT)
		if i % 6 == 0:
			heli._update_hud()
			ops._process(DT * 6)


func _airborne(id: String, over: Vector3, height: float) -> void:
	if heli.def.id != id:
		heli.fm.reset(Vector3.ZERO)
		heli.change_aircraft(AircraftDef.by_id(id))
	heli.hover.disengage()
	controls.crash_dialog = {}
	controls.cyclic = Vector2.ZERO
	heli._was_crashed = false
	heli.damage.reset()
	heli.fm.reset(Vector3(over.x, over.y + height, over.z), 20.0)
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	controls.collective = 0.55
	heli.fm.collective = 0.55
	heli.fm._thrust_frac = 0.55


func _pick(kind: String) -> VehicleBrain:
	ops._pick(null, false)
	for i in 12:
		controls.action.emit("sling")
		if ops.picked and ops.picked.kind == kind:
			return ops.picked
	return null


## Up to the load hanging under a hovering aircraft.
func _lift(id: String, kind: String) -> VehicleBrain:
	_airborne(id, Vector3(0, 0, 0), 12.0)
	var v := _pick(kind)
	if v == null:
		_check("%s is offered the %s" % [id, kind], false)
		return null
	_airborne(id, v.pos + Vector3(8, 0, -6), 12.0)
	controls.action.emit("hover")
	_steps(30.0)
	return v


func _flight(id: String, kind: String) -> void:
	print("-- %s, %s" % [id, kind])
	var v := _lift(id, kind)
	if v == null:
		return
	var fm := heli.fm
	_check("hooked up", ops.hanging() and ops.body == v and v.slung)
	if not ops.hanging():
		print("   ", heli.hook_aid, " hover ", heli.hover.engaged, " pos ", fm.pos, " load ", v.pos, " vel ", fm.vel)
		return
	var clear := ops.load.pos.y - ops.load.cg.y - CombatMath.ground_y(v.pos.x, v.pos.z)
	_check("AUTO HOVER lifted it clear (%.1f m, collective %.2f, rotor %.2f, swing %.1f deg)" % [clear, fm.collective, fm.rpm, rad_to_deg(ops.load.swing())],
		clear > 2.0 and clear < 4.5 and fm.rpm > 0.97 and ops.load.swing() < 0.1)
	_check("RELEASE is there", controls.weapon_buttons.has("release"))
	# off to the west and up: gently on the stick
	controls.collective = fm.collective + 0.03
	heli.hover.disengage()
	var top := [0.0, 0.0]
	_steps(60.0, func() -> void:
		var want := 60.0
		controls.collective = clampf(controls.collective + ((want - fm.pos.y) * 0.02 - fm.vel.y * 0.06) * DT, 0.3, 0.92)
		controls.cyclic = controls.cyclic.move_toward(Vector2(0, clampf((36.0 - fm.airspeed_kt() / 1.944) * 0.08, 0.0, 0.55)), DT * 0.2)
		top[0] = maxf(top[0], fm.airspeed_kt())
		top[1] = maxf(top[1], ops.load.swing() if ops.load else 0.0))
	_check("flies %.0f kt with it, %.0f m up, worst swing %.0f deg" % [top[0], fm.pos.y, rad_to_deg(top[1])], top[0] > 55.0 and fm.pos.y > 25.0 and top[1] < SlingOps.SWING_RED and ops.hanging())
	if not ops.hanging():
		return
	var flown := {}
	# slow down, then down by the crew's words: the load touches gently
	_steps(40.0, func() -> void:
		controls.collective = clampf(controls.collective + ((maxf(45.0, CombatMath.ground_y(fm.pos.x, fm.pos.z) + 35.0) - fm.pos.y) * 0.02 - fm.vel.y * 0.06) * DT, 0.2, 0.92)
		var f := -fm.basis.z
		var vf := fm.vel.dot(f)
		var vr := fm.vel.dot(fm.basis.x)
		controls.cyclic = controls.cyclic.move_toward(Vector2(clampf(-vr * 0.06, -0.3, 0.3), clampf(-vf * 0.06, -0.4, 0.4)), DT * 0.4))
	var sank := [fm.vel.y]
	var down := func() -> void:
		if ops.load == null or ops.load.on_ground:
			return
		controls.collective = clampf(controls.collective + (-1.2 - fm.vel.y) * 0.08 * DT + (sank[0] - fm.vel.y) * 0.08, 0.2, 0.92)
		sank[0] = fm.vel.y
		var vf := fm.vel.dot(-fm.basis.z)
		var vr := fm.vel.dot(fm.basis.x)
		controls.cyclic = controls.cyclic.move_toward(Vector2(clampf(-vr * 0.06, -0.3, 0.3), clampf(-vf * 0.06, -0.4, 0.4)), DT * 0.4)
		flown[clock] = ops.load.frame().origin
		if ops.load.pos.y - ops.load.cg.y - CombatMath.ground_y(ops.load.pos.x, ops.load.pos.z) < 0.15:
			controls.action.emit("release")
	for i in 100:                          # long enough for a landing on a falling slope, wherever the wind took it
		if ops.load == null or ops.load.on_ground:
			break
		_steps(1.0, down)
	_steps(15.0, down)                     # (no longer: the replay only keeps the last while)
	_check("set down whole at %s, %.0f%% health, upright, %.2f m off the ground, released %s" % [v.pos.round(), 100.0 * v.health / float(v.stat("health")), v.pos.y - CombatMath.ground_y(v.pos.x, v.pos.z), ops.load == null],
		ops.load == null and not v.slung and not v.destroyed and v.health > 0.99 * float(v.stat("health")) and absf(v.pos.y - CombatMath.ground_y(v.pos.x, v.pos.z)) < 0.2)
	_check("it stays there, far from its place (%.0f m)" % v.pos.distance_to(v.home), v.pos.distance_to(v.home) > 300.0)
	_check("nothing pulls on the aircraft now, RELEASE is gone", fm.ext_force == Vector3.ZERO and not controls.weapon_buttons.has("release"))
	var when: float = flown.keys()[maxi(flown.size() - 60, 0)]      # a second before it was let go
	var then: Vector3 = flown[when]
	ops.show_at(when, heli)
	_check("the replay shows it in the air again (%.1f m off)" % (pool.views[v.id] as Node3D).global_position.distance_to(then),
		(pool.views[v.id] as Node3D).global_position.distance_to(then) < 2.0 and ops.gear.visible)
	(pool.views[v.id] as VehicleView).sync(0.0)
	_check("and is drawn there", (pool.views[v.id] as Node3D).global_position.distance_to(v.pos) < 0.1)


func _goes_wrong() -> void:
	print("-- what goes wrong")
	_airborne("uh1b", Vector3.ZERO, 12.0)
	_check("a Huey is not offered the M198 or a Humvee", _pick("m198") == null and _pick("humvee") == null)
	_airborne("ah64", Vector3.ZERO, 12.0)
	_check("an Apache has no hook", controls.hidden_buttons.has("sling") and ops.choices().is_empty())

	var v := _lift("uh60", "stores")
	if ops.hanging():
		heli.fm.pos.y += 40.0
		ops.load.pos.y += 40.0
		_steps(0.5)
		controls.action.emit("release")
		_check("high up, one press only asks", ops.hanging())
		controls.action.emit("release")
		_check("the second lets go", not ops.hanging() and ops.load != null)
		_steps(6.0)
		_check("dropped from 40 m it is broken", v.destroyed and not v.slung and ops.load == null)
		heli.fm.pos += Vector3(300, 60, 300)
		_steps(SlingOps.REPLACE_AFTER + 1.0, func() -> void: heli.fm.vel = Vector3.ZERO)
		_check("the base puts out another", not v.destroyed and v.pos.distance_to(v.home) < 0.5)
	else:
		_check("stores hooked up", false)

	v = _lift("uh60", "bladder")
	if ops.hanging():
		heli.fm.pos.y += 80.0
		ops.load.pos.y += 80.0
		_steps(1.0)
		ops.load.vel += Vector3(11.0, 0, 0)
		_steps(6.0)
		_check("swung too hard, the cable is cut", not ops.hanging())
		_steps(8.0)
	else:
		_check("drum hooked up", false)

	v = _lift("uh60", "m167")
	_check("the Vulcan hangs", ops.hanging())
	heli.fm._crash("test")
	_steps(8.0)
	_check("a crash lets go of it", not ops.hanging() and not v.slung)
	heli._reset()
	v = _lift("ch47", "humvee")
	_check("a Chinook takes a Humvee", ops.hanging())
	heli._reset()
	_check("RESET puts it back in its place", ops.load == null and v.pos.distance_to(v.home) < 0.5 and not v.slung)
	_check("and the drill still starts", _drill_ok())


func _drill_ok() -> bool:
	var d: VehicleDrill = world.get_node("VehicleDrill")
	d.start()
	return d.running() and not d.busy(d.line["m198"]) and d.busy(d.line["m113"])


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	fails += int(not ok)
