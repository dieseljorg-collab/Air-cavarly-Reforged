extends SceneTree
## The 1991 desert vehicles: T-72M1, Scud launcher, unarmed Humvee.
## godot --headless --path . --script res://tests/desert_vehicles_test.gd
## Part 1: models have the parts VehicleView moves; armour against the game's weapons.
## Part 2: a site with a list of armour gets a crewed T-72 (which fires single shells and drives to
## help another site) and a Scud launcher (no gunner, stays put); the squad's truck is a Humvee.

const DT := 1.0 / 60.0

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	for kind in ["t72", "scud", "humvee"]:
		var m: Node3D = VehicleView.model_scene(kind).instantiate()
		root.add_child(m)
		var wheels := m.find_children("Wheel_*", "MeshInstance3D", true, false)
		var tris := 0
		var box := AABB()
		for n: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
			for s in n.mesh.get_surface_count():
				tris += n.mesh.surface_get_array_index_len(s) / 3
			box = box.merge(n.global_transform * n.get_aabb())
		_check("%s: %d wheels, %d triangles" % [kind, wheels.size(), tris], wheels.size() == {"t72": 16, "scud": 8, "humvee": 4}[kind] and tris < 25000)
		_check("%s stands on the ground (%.2f)" % [kind, box.position.y], absf(box.position.y) < 0.06)
		if kind == "t72":
			var muzzle := m.find_child("Muzzle", true, false) as Node3D
			_check("t72: the gun points ahead (-Z)", m.has_node("Turret/Gun/Muzzle") and muzzle.global_position.z < -5.0)
			_check("t72: VehicleView finds its wheels", _view_wheels("t72") == 16)
		if kind == "scud":
			_check("scud: the missile cradle is a part of its own", m.find_child("Erector", true, false) != null)
		m.queue_free()

	var side := Vector3(1, 0, 0)
	var front := Vector3(0, -0.1, 1)
	var down := Vector3(0.2, -1, 0.1)
	_check("a .50 bounces off a T-72's side", not _through("t72", "127x99", 100.0, side))
	_check("30 mm HEDP goes through its roof from above", _through("t72", "30x113", 300.0, down))
	_check("an RPG's jet doesn't go through its front", not _through("t72", "pg7v", 100.0, front))
	_check("and does through its side", _through("t72", "pg7v", 100.0, side))
	_check("an M4 goes through a Scud launcher and a Humvee", _through("scud", "556x45", 100.0, side) and _through("humvee", "556x45", 100.0, side))

	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	world.add_child(heli)
	var battle := Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)
	battle.safe_radius = 0.0
	battle.friendly_vehicles = [["humvee", Vector3(30, 0, 14), 0.5]]
	battle.sites = [
		{"name": "Testville", "center": Vector2(0, -800), "kind": "outpost", "roles": ["rifleman", "rifleman"]},
		{"name": "Launch site", "center": Vector2(700, -900), "kind": "outpost", "armour": ["t72", "scud"],
			"roles": ["rifleman", "rifleman", "rifleman"]},
	]
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle, battle.motor_pool]:
		n.set_process(false)
	var mp := battle.motor_pool
	_check("one Humvee and two enemy vehicles", mp.vehicles.map(func(v): return v.kind) == ["humvee", "t72", "scud"])
	if mp.vehicles.size() != 3:
		_done()
		return
	var hum: VehicleBrain = mp.vehicles[0]
	var tank: VehicleBrain = mp.vehicles[1]
	var scud: VehicleBrain = mp.vehicles[2]
	_check("the Humvee stands as the layout says", absf(hum.heading - 0.5) < 1e-4)
	_check("tank and launcher keep clear of each other (%d m)" % tank.pos.distance_to(scud.pos), tank.pos.distance_to(scud.pos) > 14.0)
	_check("the T-72 has a gunner on the 125 mm", tank.gunner() != null and tank.gunner().round_id() == "125mm")
	_check("the Scud launcher has a crew and no gunner", scud.driver() != null and scud.occupants().size() == 2 and scud.gunner() == null)

	# the squad gets into the Humvee: all of them are passengers, and all of them get out
	var trucks: Array = [hum]
	mp.convoy_squad = battle.local_squad()
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY:
			s.pos = hum.pos + Vector3(4, 0, 0)
			s.state = SoldierBrain.State.REGROUP
	var n := mp._assign_seats(trucks)
	for s in hum.occupants():
		s.pos = hum.door_point(s.vehicle_seat)
	mp._seat_people()
	_check("%d of the squad get into the Humvee" % n, n == 4 and hum.driver() != null and hum.can_drive())
	_check("nobody is on a gun it doesn't have", hum.gunner() == null and not hum.occupants().any(func(s): return s.is_vehicle_gunner()))
	mp._dismount_all("")
	_check("everybody gets out again", hum.occupants().is_empty())

	# the tank gun: one shell at a time, minutes of ammunition, bursting among the men it hits
	var g := tank.gunner()
	var foe: SoldierBrain = battle.soldiers.filter(func(s): return s.team == SoldierBrain.FRIENDLY)[0]
	foe.pos = tank.pos + Vector3(0, 0, 200)
	foe.pos.y = battle.ground_y(foe.pos)
	var shells := [0]
	var bangs := [0]
	battle.shot.connect(func(_at, role, _team): shells[0] += int(role == "cannon"))
	battle.blast.connect(func(_at): bangs[0] += 1)
	var t := 0.0
	while t < 30.0:
		foe.health = 100.0
		foe.state = SoldierBrain.State.REGROUP
		g.target = foe
		g._vehicle_gun(DT, battle)
		g._shot_cd -= DT
		battle._update_in_flight(DT)
		t += DT
	_check("30 s of tank fire is 3-5 shells (%d fired, %d burst)" % [shells[0], bangs[0]], shells[0] >= 3 and shells[0] <= 5 and bangs[0] >= shells[0] - 1)

	# what kills them
	for k in 40:
		mp.blast(tank.pos, 3.0, 60.0, true)
	_check("40 bursting 30 mm shells don't scratch the tank", tank.health >= 1600.0)
	mp.blast(tank.pos, 5.0, 130.0)
	_check("nor does one RPG kill it (%d hp left)" % tank.health, not tank.destroyed)
	mp.blast(tank.pos, 8.0, 650.0)
	_check("a Hellfire does", tank.destroyed)
	mp.bullet_step(scud.pos + Vector3(0, 1.5, 0) + scud.forward() * 6.3 + scud.right() * 9.0, scud.pos + Vector3(0, 1.5, 0) + scud.forward() * 6.3)
	_check("a round through the Scud launcher's cab hits it, 6 m from its middle", scud.health < 380.0)
	mp.blast(scud.pos, 8.0, 650.0)
	_check("a Hellfire destroys the Scud launcher", scud.destroyed)
	mp._process(DT)
	_done()


func _view_wheels(kind: String) -> int:
	var view := VehicleView.new(VehicleBrain.new(0, SoldierBrain.ENEMY, kind, Vector3.ZERO, 0.0))
	root.add_child(view)
	var n := view._wheels.size()
	view.queue_free()
	return n


func _through(kind: String, rid: String, dist: float, dir: Vector3) -> bool:
	var v := VehicleBrain.new(0, SoldierBrain.ENEMY, kind, Vector3.ZERO, 0.0)
	v.take_round(rid, Ballistics.speed_at(dist, Ballistics.velocity(rid), Ballistics.drag(rid)), dir, 10.0)
	return v.last_hit_through


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	fails += int(not ok)


func _done() -> void:
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)
