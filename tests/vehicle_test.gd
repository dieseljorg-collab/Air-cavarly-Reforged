extends SceneTree
## Headless check of the vehicles: godot --headless --path . --script res://tests/vehicle_test.gd
## The squad is dropped at the FOB, mounts the two gun trucks, drives to an outpost 800 m away,
## dismounts short of it and attacks; a technical from a second outpost comes as a reaction force.

const DT := 1.0 / 60.0

var heli: Helicopter
var battle: Battlefield
var seen := {}


func _initialize() -> void:
	var world := Node3D.new()
	root.add_child(world)
	heli = Helicopter.new()
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)     # the default objective is out of the way
	battle.safe_radius = 0.0                           # Testville is 800 m from the pad
	battle.sites = [
		{"name": "Testville", "center": Vector2(0, -800), "kind": "outpost", "technical": true,
			"roles": ["rifleman", "machine_gunner", "rifleman", "rifleman"]},
		{"name": "Farpost", "center": Vector2(700, -900), "kind": "outpost", "technical": true,
			"roles": ["rifleman", "rifleman", "rifleman"]},
	]
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle, battle.motor_pool]:
		n.set_process(false)
		n.set_physics_process(false)
	_main.call_deferred()


func _main() -> void:
	await process_frame
	var fails := 0
	var mp := battle.motor_pool
	var trucks: Array = mp.vehicles.filter(func(v): return v.kind == "gun_truck")
	var techs: Array = mp.vehicles.filter(func(v): return v.kind == "technical")
	var matvs: Array = mp.vehicles.filter(func(v): return v.kind == "matv")
	fails += _check("an M-ATV and 2 Humvees at the FOB and 2 crewed technicals", trucks.size() == 2 and matvs.size() == 1 and techs.size() == 2 \
		and techs.all(func(v): return v.gunner() != null and v.driver() != null))

	battle.request_drop()
	var t := 0.0
	var mounted_at := -1.0
	var rolling_at := -1.0
	var dismount_at := -1.0
	while t < 240.0:
		_run(1.0)
		t += 1.0
		if mounted_at < 0 and battle.soldiers.filter(func(s): return s.team == 0 and s.state == SoldierBrain.State.IN_VEHICLE).size() == 8:
			mounted_at = t
		if rolling_at < 0 and mp.convoy == "driving":
			rolling_at = t
		if dismount_at < 0 and rolling_at > 0 and mp.convoy == "deployed":
			dismount_at = t
		if int(t) % 20 == 0:
			print("t=%3d  convoy %-8s  truck at %s  %s" % [t, mp.convoy, str(trucks[0].pos.snapped(Vector3.ONE)), _states()])
		if dismount_at > 0 and t > dismount_at + 90.0:
			break
	fails += _check("the whole squad mounted up (at %d s)" % mounted_at, mounted_at > 0)
	fails += _check("the trucks drove off (at %d s)" % rolling_at, rolling_at > 0)
	var dist: float = trucks[0].pos.distance_to(battle._site_pos[1])
	fails += _check("they stopped short of Testville (%d m) and got out (at %d s)" % [dist, dismount_at], dismount_at > 0 and dist < 400.0 and dist > 60.0)
	fails += _check("truck gunners stayed on the guns", trucks.filter(func(v): return v.gunner() != null).size() >= 1)
	fails += _check("the squad fought after dismounting", seen.has("f:engage") or seen.has("f:take cover"))
	fails += _check("a gun-truck gunner fired", seen.has("truck gunner fired"))
	fails += _check("the Farpost technical came as a reaction force", seen.has("qrf"))
	var inside := 0
	for s in battle.soldiers:
		if s.state == SoldierBrain.State.IN_VEHICLE:
			continue
		for b in battle.all_obstacles:
			if b.has_point(Vector3(s.pos.x, s.pos.y + 0.3, s.pos.z)):
				inside += 1
	fails += _check("nobody ended up inside a wall (%d)" % inside, inside == 0)

	# damage: door-gun rounds barely scratch the armoured truck, an RPG-size blast wrecks a technical
	var tr: VehicleBrain = trucks[1]
	var h0 := tr.health
	for k in 10:
		battle.bullet_step(tr.pos + Vector3(0, 30, 10), tr.pos + Vector3(0, 0.8, 0))
	fails += _check("10 door-gun hits on a gun truck: %d -> %d hp" % [h0, tr.health], tr.health < h0 and tr.health > h0 * 0.8)
	var te: VehicleBrain = techs.filter(func(v): return not v.destroyed)[0] if techs.any(func(v): return not v.destroyed) else techs[0]
	var wreck_already := te.destroyed      # the fight may have got it
	var obstacles_before := battle.all_obstacles.size()
	var crew: Array = te.occupants()
	battle.blast_at(te.pos, 5.0, 130.0, te.pos)
	battle.blast_at(te.pos, 5.0, 130.0, te.pos)
	_run(0.2)
	fails += _check("two RPG hits destroy a technical", te.destroyed)
	fails += _check("its wreck blocks sight", battle.all_obstacles.size() > obstacles_before or obstacles_before == 0 or wreck_already)
	fails += _check("its crew is out (killed, wounded or on foot)", crew.all(func(s): return s.state != SoldierBrain.State.IN_VEHICLE))

	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _run(seconds: float) -> void:
	for i in int(seconds / DT):
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)
		battle.motor_pool._process(DT)
		for s in battle.soldiers:
			seen[("f:" if s.team == 0 else "e:") + s.state_name()] = true
			if s.team == 0 and s.is_vehicle_gunner() and s.firing:
				seen["truck gunner fired"] = true
		for k in battle.motor_pool._qrf:
			if battle.motor_pool._qrf[k]["state"] != "waiting":
				seen["qrf"] = true


func _states() -> String:
	var d := {}
	for s in battle.soldiers:
		if not s.is_dead():
			var k := ("F " if s.team == 0 else "E ") + s.state_name()
			d[k] = d.get(k, 0) + 1
	return str(d)


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
