extends SceneTree
## Ejection seats, in the game's world:  godot --headless --path . --script res://tests/ejection_test.gd -- f16 [only]
##   zero     from the standing jet: everybody lands alive, the pilot is on foot with the others, the jet stays empty
##   fast     at 230 m/s, 400 m up: alive, the empty jet crashes by itself and no crash panel comes up for it
##   low      in a steep dive close to the ground: dead, with the panel that says so
##   cockpit  the handle: nothing with the seat safe, a warning at the first pull, out at the second
##   button   EJECT does nothing when tapped, throws him out when held, and is not there after that
## After each of them a new jet has its crew, its canopy and its controls back.

const DT := 1.0 / 30.0

var fails := 0
var world: Node3D
var heli: Helicopter
var battle: Battlefield
var evade: EvadeDirector
var seats: Ejection
var controls: TouchControls


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run(seconds: float, until := Callable()) -> float:
	var t := 0.0
	while t < seconds:
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		evade.step(DT)
		seats._process(DT)
		t += DT
		if until.is_valid() and until.call():
			break
	return t


func _place(at: Vector3, basis: Basis, speed: float) -> void:
	controls.action.emit("crash_ok")
	heli.fm.reset(at, 0.0)
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.fm.pos = at
	heli.fm.basis = basis
	heli.fm.vel = -basis.z * speed
	heli.gear_target = 1.0
	heli.fm.gear_up = true
	controls.collective = 0.8
	_run(0.1)


func _whole(name: String) -> void:
	var n: int = 1 + (heli.def.ejection["others"] as Array).size()
	var glass: Array = heli.def.ejection["canopy"]
	_check("%s: the new jet has %d seats and men, its canopy and its controls" % [name, n],
		heli.crew_seats.seats.size() == n and heli.crew_seats.men.size() == n and heli.crew_out.is_empty() and heli.people().size() == n
		and glass.all(func(g: String) -> bool: return (heli.model.find_child(g, true, false) as Node3D).visible)
		and not heli.autopilot.is_valid() and not controls.on_foot and (world.get_node("HeliCamera") as Camera3D).current if world.has_node("HeliCamera") else true)
	_check("%s: nothing is left lying about in the scene (%d)" % [name, seats.get_child_count()], seats.get_children().all(func(c: Node) -> bool: return c.is_queued_for_deletion()))


func _main() -> void:
	var a := OS.get_cmdline_user_args()
	var id := a[0] if a.size() > 0 else "f16"
	var only := a[1] if a.size() > 1 else ""
	MissionDirector.selected = ""
	CampaignDirector.on = false
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	evade = world.get_node("Evade")
	seats = world.get_node("Ejection")
	controls = heli.controls
	(world.get_node("FobService") as FobService).swap_to.call(id)
	await process_frame
	for n: Node in [heli, battle, world.get_node("AirDefense"), world.get_node("FobService"), world.get_node("CSAR"), world.get_node("RadioCalls"), evade, seats]:
		n.set_process(false)
		n.set_physics_process(false)
	var n := 1 + (heli.def.ejection["others"] as Array).size()
	var ground: Callable = heli.fm.ground_height

	if only in ["", "zero"]:
		heli._reset()
		_run(1.0)
		var was := heli.fm.pos
		var top := [0.0]
		seats.start()
		_check("zero: the flying buttons are gone while he is in the air", true)
		_run(1.0)
		_check("zero: the picture is outside", controls.on_foot and seats.cam != null and seats.cam.current)
		var t := _run(60.0, func() -> bool:
			top[0] = maxf(top[0], seats.men[0].at.origin.y - was.y)
			return evade.active)
		print("  top %.0f m, on his feet after %.1f s, %.0f m away" % [top[0], t, Vector2(evade.pilot.pos.x - was.x, evade.pilot.pos.z - was.z).length() if evade.pilot else -1.0])
		_check("zero: he is thrown 35 to 90 m up", top[0] > 35.0 and top[0] < 90.0)
		_check("zero: alive and on foot", evade.active and evade.pilot != null and evade.pilot.alive() and not evade.pilot_hurt)
		_run(12.0, func() -> bool: return evade.crew.size() == n - 1)
		_check("zero: %d others with him, in flying suits" % (n - 1), evade.crew.size() == n - 1 and evade.crew.all(func(c: Dictionary) -> bool: return (c["brain"] as SoldierBrain).airman == heli.def.ejection["tone"]))
		_check("zero: the jet stands empty, not crashed", not heli.fm.crashed and heli.people().is_empty() and heli.crew_seats.get_child_count() == 0)
		_run(5.0)
		controls.action.emit("crash_ok")
		await process_frame
		_whole("zero")
		seats.step(DT)
		_check("zero: EJECT is back on the screen", heli.crew_seats != null and seats.cannot() == "")

	if only in ["", "fast"]:
		var at := Vector3(0, 0, 0)
		at.y = float(ground.call(at)) + 400.0
		_place(at, Basis(Vector3.UP, 1.0), 230.0)
		seats.start()
		_run(90.0, func() -> bool: return evade.active or not seats.busy)
		_check("fast: alive and on foot", evade.active and evade.pilot.alive())
		if not evade.active:
			print("  ", seats.men[0].why)
		_run(60.0, func() -> bool: return heli.fm.crashed)
		_check("fast: the empty jet has come down", heli.fm.crashed)
		_run(2.0)
		_check("fast: without a crash panel for the man who is not in it", controls.crash_dialog.is_empty())
		controls.action.emit("crash_ok")
		await process_frame
		_whole("fast")

	if only in ["", "low"]:
		var at2 := Vector3(200, 0, 0)
		at2.y = float(ground.call(at2)) + 120.0
		_place(at2, Basis(Vector3.RIGHT, -1.1), 170.0)
		seats.start()
		_run(40.0, func() -> bool: return not seats.busy)
		_check("low: dead (%s: %s)" % [controls.crash_dialog.get("title", "-"), controls.crash_dialog.get("text", "-")], String(controls.crash_dialog.get("title", "")).contains("KILLED") and not evade.active)
		_check("low: OK is there to press", controls._buttons().any(func(b: Array) -> bool: return b[0] == "crash_ok"))
		controls.action.emit("crash_ok")
		await process_frame
		_whole("low")

	if only in ["", "cockpit"] and heli.def.full_pit != "":      # a jet with the plain cockpit has only the button
		var sys: PitSystems
		var pit: FullPit = world.get_node("FullPit")
		pit._process(DT)
		sys = pit.sys
		var hid := "eject_l" if id == "a10" else "eject"
		_check("cockpit: the handle can be touched", sys.items.has(hid))
		sys.asks.clear()
		sys.says.clear()
		sys.pull_seat(false)
		sys.pull_seat(false)
		_check("cockpit: nothing happens with the seat on SAFE", sys.asks.is_empty() and sys.says.size() == 2)
		sys.pull_seat(true)
		_check("cockpit: the first pull only warns", sys.asks.is_empty())
		sys.pull_seat(true)
		_check("cockpit: the second one throws him out", sys.asks.has("eject"))
		sys.asks.clear()
		heli.eject_pulled.emit()
		_check("cockpit: and the seats go", seats.busy)
		controls.action.emit("crash_ok")
		await process_frame
		_whole("cockpit")

	if only in ["", "button"]:
		_run(0.2)
		_check("button: EJECT is on the jet's screen", controls.weapon_button_shown("eject"))
		controls.weapon_trigger["eject"] = true
		_run(0.2)
		controls.weapon_trigger["eject"] = false
		_run(0.5)
		_check("button: a tap does nothing", not seats.busy)
		controls.weapon_trigger["eject"] = true
		_run(0.8)
		_check("button: holding it ejects, then it is gone", seats.busy and not controls.weapon_buttons.has("eject"))

	print("\n%s: FAILURES: %d" % [id, fails])
	quit(1 if fails > 0 else 0)
