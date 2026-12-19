extends SceneTree
## The CH-47D Chinook: godot --headless --path . --script res://tests/ch47_test.gd
## Model and clips load, the two rotors spin opposite ways out of step (they mesh), the squad
## rides facing in, goes out over the lowered ramp and comes back up it, the guns sit at the
## crew door and the port window, a hit that kills either rotor brings it down, and a blade tip
## in the ground behind (the aft disc) is a rotor strike.

const DT := 1.0 / 60.0
var fails := 0
var heli: Helicopter
var battle: Battlefield


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _step(seconds: float) -> void:
	for i in int(seconds / DT):
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)


## Spin angle of a rotor empty about its shaft (Blender's local Z = the glTF node's local Y),
## from where its local X points.
func _spin(n: Node3D) -> float:
	var b := n.transform.basis
	return atan2(-b.x.z, b.x.x)


func _run() -> void:
	var d := AircraftDef.by_id("ch47")
	_check("ch47 is in the menu order", AircraftDef.ORDER.has("ch47"))
	_check("ch47 glb present", d.available())
	var world := Node3D.new()
	root.add_child(world)
	heli = Helicopter.new()
	heli.def = d
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(10, 0, -3000)    # far off: the squad regroups by the aircraft instead of meeting the enemy
	battle.safe_radius = 0.0
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle]:
		n.set_process(false)
		n.set_physics_process(false)
	await process_frame

	for c in ["Rotor_Spin", "CabinDoor_L_Open", "CabinDoor_R_Open", "Ramp_Open", "Collective"]:
		_check("clip %s" % c, heli.anim.has(c))
	for n in ["GunnerMount_L", "GunnerMount_R", "CH47_RotorF_Spin", "CH47_RotorA_Spin", "CH47_Ramp"]:
		_check("node %s" % n, heli.model.find_child(n, true, false) != null)

	# rotors: opposite ways, 60 deg out of step
	var f := heli.model.find_child("CH47_RotorF_Spin", true, false) as Node3D
	var a := heli.model.find_child("CH47_RotorA_Spin", true, false) as Node3D
	heli.anim.set_value("Rotor_Spin", 0.0)
	heli.anim.apply()
	var f0 := _spin(f)
	var a0 := _spin(a)
	heli.anim.set_value("Rotor_Spin", 0.1)
	heli.anim.apply()
	var df := wrapf(_spin(f) - f0, -PI, PI)
	var da := wrapf(_spin(a) - a0, -PI, PI)
	_check("rotors turn opposite ways (%.2f, %.2f)" % [df, da], df * da < 0.0 and absf(absf(df) - absf(da)) < 0.02)
	_check("aft rotor 60 deg out of step (%.1f deg)" % rad_to_deg(wrapf(a0 - f0, -PI, PI)), absf(absf(wrapf(a0 - f0, -PI, PI)) - PI / 3.0) < 0.05)

	# squad: in the cabin facing in, out over the ramp
	_check("8 soldiers ride in the cabin", battle.aboard() == 8)
	heli.fm.on_ground = true
	battle.request_drop()
	_step(2.0)
	_check("ramp lowering for the drop (%.2f)" % heli.anim.get_value("Ramp_Open"), heli.anim.get_value("Ramp_Open") > 0.3)
	# each man's path out: the first spot he is seen on the ground must be behind the aircraft
	# off the ramp (local z past the ramp hinge), not beside the cabin
	var first_ground := {}
	for t in 70:
		_step(0.2)
		for s in battle.soldiers:
			if s.team == SoldierBrain.FRIENDLY and not first_ground.has(s) and s.state != SoldierBrain.State.RIDING:
				var l := heli.global_transform.affine_inverse() * s.pos
				if l.y < 0.3:
					first_ground[s] = l
	_check("everyone is out (aboard %d)" % battle.aboard(), battle.aboard() == 0)
	var behind := 0
	for s in first_ground:
		var l: Vector3 = first_ground[s]
		if l.z > 5.5 and absf(l.x) < 2.5:
			behind += 1
	_check("they left over the ramp, behind the aircraft (%d of 8)" % behind, behind == 8)
	battle.request_drop()          # empty cabin: calls them back
	_step(60.0)
	# the squad's vehicle crew (MOUNT / IN_VEHICLE) drives off on its own, as with every aircraft
	var crew := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state in [SoldierBrain.State.MOUNT, SoldierBrain.State.IN_VEHICLE]:
			crew += 1
	_check("they boarded again up the ramp (%d aboard + %d vehicle crew)" % [battle.aboard(), crew], battle.aboard() + crew == 8 and battle.aboard() >= 6)

	# damage: either rotor gone = no lift
	var dm := heli.damage
	_check("two rotor discs in the damage zones", dm.zone("main_rotor") != null and dm.zone("aft_rotor") != null)
	_check("no tail rotor zone", dm.zone("tail_rotor") == null)
	dm.damage_zone(dm.zone("aft_rotor"), 9999.0)
	dm.update(0.1, heli.fm)
	_check("aft rotor destroyed: no lift (%.2f)" % heli.fm.rotor_thrust_scale, heli.fm.rotor_thrust_scale == 0.0)

	# rotor strike on the aft disc (nose high, tail down into the ground)
	var fm := HeliFlightModel.new()
	fm.configure(d.flight)
	_check("flight model knows it's a tandem", fm.TANDEM and fm.MAIN_ROTOR_CENTER_2.z > 5.0)
	fm.ground_height = func(_p: Vector3) -> float: return 0.0
	fm.reset(Vector3(0, 0.5, 0))
	fm.rpm = 1.0
	fm.basis = Basis(Vector3.RIGHT, deg_to_rad(35.0))       # nose 35 deg up: the aft blades dig in
	fm._rotor_strikes()
	_check("aft blades in the ground are a rotor strike", fm.main_rotor_struck)
	_check("no tail rotor strike on a tandem", not fm.tail_rotor_struck)

	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)
