extends SceneTree
## The C-130H as the game flies it: godot --headless --path . --script res://tests/c130_test.gd
## Model, clips and propellers, the POWER lever, FLAPS and GEAR buttons, the ramp level in the air, troops
## over the ramp, an engine shot out, changing between a helicopter and the aeroplane.

const DT := 1.0 / 60.0
var fails := 0
var heli: Helicopter
var battle: Battlefield
var controls: TouchControls


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _step(seconds: float, with_battle := false) -> void:
	for i in int(seconds / DT):
		heli._physics_process(DT)
		heli._process(DT)
		if with_battle:
			battle._physics_process(DT)
			battle._process(DT)


func _run() -> void:
	var d := AircraftDef.by_id("c130")
	_check("c130 is in the menu order", AircraftDef.ORDER.has("c130"))
	_check("c130 glb present", d.available())
	var world := Node3D.new()
	root.add_child(world)
	heli = Helicopter.new()
	heli.def = d
	world.add_child(heli)
	controls = TouchControls.new()
	controls.tilt_enabled = false
	world.add_child(controls)
	controls.tilt_enabled = false
	controls.assist_mode = "on"
	heli.attach_controls(controls)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(10, 0, -3000)
	battle.safe_radius = 0.0
	world.add_child(battle)
	battle.setup(heli, controls, null, world)
	for n in [heli, battle, controls]:
		n.set_process(false)
		n.set_physics_process(false)
	await process_frame

	for c in ["Rotor_Spin", "Flaps_Down", "Aileron", "Elevator", "Rudder", "Gear_Up", "Ramp_Open", "CabinDoor_L_Open", "CabinDoor_R_Open", "CrewDoor_Open", "Collective", "Cyclic_Pitch", "Cyclic_Roll", "Pedals"]:
		_check("clip %s" % c, heli.anim.has(c))
	_check("it flies by the aeroplane model", heli.wings() != null)
	_check("unarmed, 40 seats, no hook", d.door_gun == "none" and d.rocket_muzzles.is_empty() and d.seats.size() == 40 and d.hook_limit == 0.0)
	_check("the lever says POWER; FLAPS and GEAR in the menu, no AUTO HOVER", controls.lever_name == "POWER" and not controls.hidden_buttons.has("flaps") and not controls.hidden_buttons.has("gear") and controls.hidden_buttons.has("hover"))

	# clockwise seen from behind (the view along -z)
	var spin := heli.model.find_child("C130_Prop2_Spin", true, false) as Node3D
	heli.anim.set_value("Rotor_Spin", 0.0)
	heli.anim.apply()
	var x0 := spin.global_basis.x
	heli.anim.set_value("Rotor_Spin", 0.1)
	heli.anim.apply()
	var ax := x0.cross(spin.global_basis.x).normalized()
	if ax.length() < 0.5:
		var y0 := spin.global_basis.y
		heli.anim.set_value("Rotor_Spin", 0.2)
		heli.anim.apply()
		ax = y0.cross(spin.global_basis.y).normalized()
	_check("the propellers turn clockwise from behind (%s)" % str(ax), ax.z < -0.95)

	# troops go out over the ramp and come back in
	_check("8 soldiers ride along", battle.aboard() == 8)
	battle.request_drop()
	_step(16.0, true)
	_check("the ramp is on the ground and everyone is out (aboard %d)" % battle.aboard(), battle.aboard() == 0 and heli.anim.get_value("Ramp_Open") > 0.95)
	battle.request_drop()
	_step(60.0, true)
	_check("they come back aboard (%d)" % battle.aboard(), battle.aboard() >= 6)
	for i in 2:
		if heli._door_target["Ramp_Open"] > 0.5:
			controls.action.emit("door_rear")
	_step(6.0)

	# start, flaps, take off with the buttons
	controls.action.emit("engine")
	_step(15.0)
	_check("engines running, blades blurred", heli.fm.rpm > 0.99 and not heli._prop_blur.blades[0].visible and heli._prop_blur.get_child(0).visible)
	var discs := {}
	for c in heli._prop_blur.get_children():
		discs[roundi((c as Node3D).position.x * 10)] = true
	_check("one blur at each propeller %s" % str(discs.keys()), discs.size() == 4)
	controls.action.emit("gear")
	_check("the gear stays down on the ground", heli.gear_target == 0.0)
	controls.action.emit("flaps")
	_check("FLAPS half", is_equal_approx(heli.wings().flap_target, 0.5))
	controls.collective = 1.0
	var stick := Vector2.ZERO
	for i in int(35.0 / DT):
		if heli.plane_status().begins_with("ROTATE") or not heli.fm.on_ground:
			stick = Vector2(0, -0.7)
		controls.cyclic = stick
		heli._physics_process(DT)
		heli._process(DT)
	print("     ", heli.fm.pos, "  ", controls.hud_lines[0])
	_check("off it goes at the word ROTATE", not heli.fm.on_ground and heli.fm.pos.y > 60.0)
	controls.cyclic = Vector2.ZERO
	controls.action.emit("gear")
	_step(8.0)
	_check("gear up", heli.fm.gear_up and heli.wings().gear < 0.02 and heli.anim.get_value("Gear_Up") > 0.98)
	controls.action.emit("door_rear")
	_step(6.0)
	_check("in the air the ramp opens level (%.2f)" % heli.anim.get_value("Ramp_Open"), absf(heli.anim.get_value("Ramp_Open") - d.ramp_level) < 0.02)
	battle.request_drop()
	_check("nobody fast-ropes from an aeroplane", battle.aboard() >= 6 and not battle.local_squad().rope_pending)
	_check("AUTO HOVER does nothing", not heli._hover_on() and not heli.hover.engaged)
	var bits := heli.door_bits()
	_check("replay knows gear and flaps", bits & Helicopter.GEAR_UP_BIT != 0 and bits & Helicopter.FLAPS_BIT != 0)

	# number one engine shot out
	var z := heli.damage.zone("engine_1")
	heli.damage.damage_zone(z, 9999.0)
	_step(12.0)
	_check("three engines left, the pull is off centre", absf(heli.fm.power_available - 0.75) < 0.2 and heli.wings().thrust_offset < -2.0)
	_check("still flying level (%d kt)" % int(heli.fm.airspeed_kt()), not heli.fm.crashed and absf(heli.fm.vel.y) < 3.0)
	_check("a hint that fits an aeroplane", heli._event_text({"text": "X", "type": "power_lost"}).contains("GLIDE"))

	# into a helicopter and back
	heli.change_aircraft(AircraftDef.by_id("uh60"))
	_check("a helicopter flies like one again", heli.wings() == null and controls.lever_name == "COLL" and controls.hidden_buttons.has("flaps") and not controls.hidden_buttons.has("hover"))
	_check("and its cabin doors have their own names", not controls.labels.has("door_cabin_l"))
	heli.change_aircraft(d)
	_check("and back", heli.wings() != null and heli.fm.mass > 40000.0)
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)
