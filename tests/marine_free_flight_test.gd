extends SceneTree
## FREE FLIGHT: PLAY AS MARINE: godot --headless --path . --script res://tests/marine_free_flight_test.gd
## 1. Free flight starts with the player as the pilot; PLAY AS MARINE is in the menu and asleep.
## 2. In the air it refuses (land first); on the ground the AI crew take over, the player is a
##    Marine in the door, and the crew lift for an objective on their own.
## 3. TAKE THE CONTROLS in the air: the player flies again (hover hold on, flight buttons back),
##    the Marine stays aboard as a passenger.
## 4. Landed, swap again: the same Marine; killed: back in the pilot's seat.

const DT := 1.0 / 30.0

var fails := 0
var heli: Helicopter
var battle: Battlefield
var md: MarineDirector
var controls: TouchControls


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run(seconds: float, until: Callable = Callable()) -> float:
	var t := 0.0
	while t < seconds:
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)
		if md.active:
			md.step(DT)
		if md.marine and md.marine.health < 60.0 and md.marine.alive() and md.result == "":
			md.marine.health = 100.0
		t += DT
		if until.is_valid() and until.call():
			break
	return t


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	MarineDirector.on = false
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	md = world.get_node_or_null("Marine")
	controls = heli.controls
	_check("free flight has a sleeping Marine director", md != null and md.free_flight and not md.active)
	if md == null:
		quit(1)
		return
	for n in [heli, battle, world.get_node("AirDefense"), world.get_node("FobService"), world.get_node("RadioCalls"), md]:
		if n:
			n.set_process(false)
			n.set_physics_process(false)
	_check("player flies at the start", not heli.autopilot.is_valid() and not controls.on_foot)
	_check("PLAY AS MARINE in the menu (%s)" % heli.def.id, heli.def.seats.is_empty() == controls.hidden_buttons.has("marine"))

	# 2 ---------------------------------------------------------------------------------------
	heli.fm.on_ground = false
	var why := md.resume() if heli.def.seats.size() > 0 else "no seats"
	_check("refused in the air: " + why, why != "" and not md.active)
	heli.fm.on_ground = true
	controls.action.emit("marine")
	_check("on the ground the crew take over", md.active and heli.autopilot.is_valid())
	_check("the player is a Marine aboard", md.aboard() and controls.on_foot and md.cam != null and md.cam.current)
	var m := md.marine
	_check("TAKE THE CONTROLS on the radio", md.radio_items().any(func(i: Array) -> bool: return i[0] == "pilot"))
	var was := md.class_id
	md.radio("class")
	_check("CLASS on the pad: %s -> %s" % [was, md.class_id], md.class_id != was and m.class_id == md.class_id and battle.nodes[m.id].brain == m)
	md.radio("launch")
	var t := _run(60.0, func() -> bool: return md.pilot.agl(md.ground) > 20.0)
	_check("the crew lift on their own (%.0f s, %s)" % [t, md.state], md.pilot.agl(md.ground) > 20.0 and md.state in ["inbound", "approach", "rope_in"])

	# 3 ---------------------------------------------------------------------------------------
	var slow := heli.hover.engage_problem(heli.fm) == ""
	md.radio("pilot")
	_check("TAKE THE CONTROLS: the player flies", not md.active and not heli.autopilot.is_valid() and not controls.on_foot)
	_check("the heli camera is back", md.heli_cam.current and md.cam == null)
	_check("hover hold catches it (slow) or the collective stays where the crew had it", heli.hover.engaged if slow else absf(controls.collective - heli.fm.collective) < 0.05)
	_check("flight buttons back", not controls.hidden_buttons.has("menu"))
	_run(5.0)
	_check("still flying after the handover", not heli.fm.crashed and heli.fm.pos.y - battle.ground_y(heli.fm.pos) > 8.0)
	_check("the Marine rides along", m.state == SoldierBrain.State.RIDING and battle.keep_aboard.has(m.id))

	# 4 ---------------------------------------------------------------------------------------
	heli.fm.on_ground = true
	heli.fm.vel = Vector3.ZERO
	controls.action.emit("marine")
	_check("swap again: the same Marine", md.active and md.marine == m and md.aboard())
	m.health = 0.0
	m.state = SoldierBrain.State.DEAD
	md.step(DT)
	_run(MarineDirector.KIA_BACK + 1.0)
	_check("killed: back in the pilot's seat", not md.active and not controls.on_foot and not heli.autopilot.is_valid())
	print("marine free flight test: ", "all passed" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails > 0 else 0)
