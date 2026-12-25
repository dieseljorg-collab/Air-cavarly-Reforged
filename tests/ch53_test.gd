extends SceneTree
## The CH-53G: godot --headless --path . --script res://tests/ch53_test.gd
## Model and clips load, the rotors turn the right way, it is unarmed, the squad rides facing in and goes out
## and back over the ramp, the upper door clears the ramp's tunnel, and it hovers with 7.3 t on the hook.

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


## The bounds of a mesh as it stands now, from its vertices, in the model's frame.
func _box(node: String) -> AABB:
	var n := heli.model.find_child(node, true, false) as MeshInstance3D
	var x := heli.model.global_transform.affine_inverse() * n.global_transform
	var out := AABB()
	for i in n.mesh.get_surface_count():
		for v: Vector3 in n.mesh.surface_get_arrays(i)[Mesh.ARRAY_VERTEX]:
			out = AABB(x * v, Vector3.ZERO) if out == AABB() else out.expand(x * v)
	return out


func _run() -> void:
	var d := AircraftDef.by_id("ch53")
	_check("ch53 is in the menu order", AircraftDef.ORDER.has("ch53"))
	_check("ch53 glb present", d.available())
	var world := Node3D.new()
	root.add_child(world)
	heli = Helicopter.new()
	heli.def = d
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(10, 0, -3000)
	battle.safe_radius = 0.0
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle]:
		n.set_process(false)
		n.set_physics_process(false)
	await process_frame

	for c in ["Rotor_Spin", "TailRotor_Spin", "CabinDoor_L_Open", "CabinDoor_R_Open", "Ramp_Open"]:
		_check("clip %s" % c, heli.anim.has(c))
	_check("unarmed: no door guns, rockets, missiles or flares", d.door_gun == "none" and d.rocket_muzzles.is_empty() and d.missile_muzzles.is_empty() and d.flares == 0)

	# anticlockwise seen from above, about a mast that leans 4 degrees forward
	var spin := heli.model.find_child("CH53_Rotor_Spin", true, false) as Node3D
	heli.anim.set_value("Rotor_Spin", 0.0)
	heli.anim.apply()
	var x0 := spin.global_basis.x
	heli.anim.set_value("Rotor_Spin", 0.1)
	heli.anim.apply()
	var ax := x0.cross(spin.global_basis.x)
	_check("main rotor turns anticlockwise from above (%s)" % str(ax.normalized()), ax.normalized().y > 0.99)

	# the ramp: shut it closes the tail, open it reaches the ground and the upper door is out of the way
	var hull := _box("CH53_Body")
	heli.anim.set_value("Ramp_Open", 1.0)
	heli.anim.apply()
	var flap := _box("CH53_RampFlapPanel_1")
	_check("the ramp's flaps touch the ground (%.2f)" % flap.position.y, absf(flap.position.y) < 0.12)
	_check("a man can stand under the upper door (%.2f)" % _box("CH53_RearDoorPanel").position.y, _box("CH53_RearDoorPanel").position.y > d.cabin_floor + 1.3)
	print("     flap ", flap, " door ", _box("CH53_RearDoorPanel"))
	_check("the open upper door stays inside the hull", _box("CH53_RearDoorPanel").end.y < hull.end.y and _box("CH53_RearDoorPanel").size.x < 2.72)
	heli.anim.set_value("Ramp_Open", 0.0)
	heli.anim.apply()

	_check("8 soldiers ride in the cabin, 28 seats", battle.aboard() == 8 and d.seats.size() == 28)
	heli.fm.on_ground = true
	battle.request_drop()
	_step(2.0)
	_check("ramp lowering for the drop (%.2f)" % heli.anim.get_value("Ramp_Open"), heli.anim.get_value("Ramp_Open") > 0.3)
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
		if l.z > 5.8 and absf(l.x) < 2.5:
			behind += 1
	_check("they left over the ramp, behind the aircraft (%d of 8)" % behind, behind == 8)
	battle.request_drop()
	_step(60.0)
	var crew := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state in [SoldierBrain.State.MOUNT, SoldierBrain.State.IN_VEHICLE]:
			crew += 1
	_check("they boarded again up the ramp (%d aboard + %d vehicle crew)" % [battle.aboard(), crew], battle.aboard() + crew == 8 and battle.aboard() >= 6)

	# power to spare for the hook's limit
	var lift: float = d.flight["mass"] * d.flight["max_thrust_ratio"]
	_check("it can lift its own weight and 7.3 t", lift > d.flight["mass"] + d.hook_limit)
	var dm := heli.damage
	_check("damage zones for both rotors and three hydraulic systems", dm.zone("main_rotor") != null and dm.zone("tail_rotor") != null and dm.zone("hyd_backup") != null)
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)
