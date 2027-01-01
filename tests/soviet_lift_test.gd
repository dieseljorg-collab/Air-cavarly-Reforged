extends SceneTree
## The Mi-6 and its flights on the Germany map: godot --headless --path . --script res://tests/soviet_lift_test.gd
## The model and its clips, a flight with each kind of cargo that lands behind the border, leaves its line
## and goes home, the howitzers' trails, and the camera that watches it.

const DT := 1.0 / 30.0
var fails := 0
var world: Node3D
var heli: Helicopter
var lift: SovietLift
var controls: TouchControls


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false          # neither is saved
	GameSettings.aircraft_id = "uh60"
	MissionDirector.selected = ""
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	for i in 3:
		await process_frame
	paused = true
	heli = world.get_node("BlackHawk")
	lift = world.get_node("SovietLift")
	controls = heli.controls
	_check("Geisa lies behind the border", GermanyLayout.east_of_border(Vector2(lift.place.x, lift.place.z)) > 500.0)
	_check("not for the player's hangar", not AircraftDef.ORDER.has("mi6") and AircraftDef.by_id("mi6").available())
	for i in 300:
		lift.step(DT)
	_check("nothing flies while the player is far away", lift.craft == null and lift.lines.is_empty())
	_watch()
	world.settle_map(lift.place)
	_model()
	for m in SovietLift.MANIFESTS.size():
		if m > 0:
			_check("the next one is sent", lift.send(m))
		_flight(m)
	_check("the oldest line was taken away for the fourth", lift.lines.size() == SovietLift.LANES.size())
	var n: int = heli.battle.motor_pool.vehicles.size() if "battle" in heli else lift.battle.motor_pool.vehicles.size()
	lift._store(lift.lines[lift._order[0]][0])
	lift._supply(lift._spare[0].kind)
	_check("what was taken away is used again", lift.battle.motor_pool.vehicles.size() == n)
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _watch() -> void:
	heli.fm.on_ground = true
	heli.fm.vel = Vector3.ZERO
	var own := root.get_camera_3d()
	_check("the button is there", not controls.hidden_buttons.has("soviet_lift"))
	controls.action.emit("soviet_lift")
	_check("watching: a Mi-6 comes at once and the camera is on it", lift.watching and lift.craft != null and root.get_camera_3d() == lift.cam
		and lift.cam.global_position.distance_to(lift.craft.global_position) < 80.0)
	var mode: int = own.mode
	controls.action.emit("view")
	_check("CAMERA goes back to your own aircraft, in the view you had", not lift.watching and root.get_camera_3d() == own and own.is_processing() and own.mode == mode)
	_check("two howitzers of an earlier flight stand there", lift.lines.size() == 1)


func _model() -> void:
	var h := lift.craft
	for c in ["Rotor_Spin", "TailRotor_Spin", "Ramp_Open"]:
		_check("clip %s" % c, h.anim.has(c))
	var spin := h.model.find_child("MI6_Rotor_Spin", true, false) as Node3D
	h.anim.set_value("Rotor_Spin", 0.0)
	h.anim.apply()
	var x0 := spin.global_basis.x
	h.anim.set_value("Rotor_Spin", 0.1)
	h.anim.apply()
	var ax := x0.cross(spin.global_basis.x).normalized()
	_check("main rotor turns clockwise from above %s" % ax, ax.y < -0.98)
	h.anim.set_value("Ramp_Open", 0.0)
	h.anim.apply()
	_check("damage zones for both rotors and engines", h.damage.zone("main_rotor") != null and h.damage.zone("tail_rotor") != null and h.damage.zone("engine_2") != null)
	var kg := 0.0
	for m: Array in SovietLift.MANIFESTS:
		kg = 0.0
		for part: Array in m[1]:
			kg += float(part[1]) * (3200.0 if part[0] == "d30" else float(SlingGear.LOADS[part[0]]["kg"]))
		_check("%s: %.1f t, not more than 12" % [m[0], kg / 1000.0], kg <= 12000.0)


func _flight(m: int) -> void:
	print("== ", SovietLift.MANIFESTS[m][0])
	var want := 0
	for part: Array in SovietLift.MANIFESTS[m][1]:
		want += int(part[1])
	_check("%d loads in the hold, %.2f m to spare" % [lift.hold.size(), lift.room_left()], lift.hold.size() == want and lift.room_left() >= 0.0)
	var got: Array = []
	var on := func(v: VehicleBrain, at: Vector3) -> void: got.append([v, at])
	lift.delivered.connect(on)
	var t := 0.0
	var low := INF
	var lean := 0.0
	var sunk := 0.0
	var state := ""
	while lift.craft != null and t < 700.0:
		lift.step(DT)
		if lift.craft == null:
			break
		lift.craft._animate(DT)
		lift._process(DT)
		t += DT
		if lift.state != state:
			state = lift.state
			print("     %5.1f s %s" % [t, state])
		var fm := lift.craft.fm
		if state in ["in", "home"] and lift._state_t > 25.0:
			low = minf(low, fm.pos.y - world.ground_height(fm.pos))
		if state in ["open", "out", "creep"]:
			lean = maxf(lean, absf(fm.pitch_deg()) + absf(fm.bank_deg()))
			for l in lift.hold:
				var f := lift.craft.global_transform * lift._in_hold(l)
				sunk = maxf(sunk, world.ground_height(f.origin) - f.origin.y)
	for i in 300:
		lift._deploy(DT)
	_check("home again after %.0f s, never under 40 m on the way (%.0f)" % [t, low], lift.craft == null and low > 40.0)
	_check("level on its wheels while it unloads (%.1f)" % lean, lean < 3.0)
	_check("no load goes into the ground (%.2f)" % sunk, sunk < 0.05)
	_check("%d delivered" % got.size(), got.size() == want)
	lift.delivered.disconnect(on)
	var near := INF
	var far := 0.0
	for i in got.size():
		var v: VehicleBrain = got[i][0]
		far = maxf(far, Vector2(v.pos.x - lift.place.x, v.pos.z - lift.place.z).length())
		_check("  %s stands on the ground" % v.kind, not v.slung and absf(v.pos.y - world.ground_height(v.pos)) < 0.1)
		for k in i:
			near = minf(near, v.pos.distance_to(got[k][0].pos) - (6.0 if v.kind == "d30" and got[k][0].kind == "d30" else 1.3))
		if v.kind == "d30":
			var view := lift.battle.motor_pool.views[v.id] as Node3D
			var body := view.find_child("Body", true, false) as MeshInstance3D
			_check("  its trails are spread again", body.mesh == body.get_meta("whole"))
	_check("in the clearing (%.0f m from its middle) and clear of each other (%.1f)" % [far, near], far < 38.0 and near > 0.0)
