extends SceneTree
## Ground vehicle armour and the enemy light armour:
## godot --headless --path . --script res://tests/vehicle_armour_test.gd
## Part 1 checks VehicleBrain.take_round against published plate thicknesses and penetration.
## Part 2 puts a BTR-70 and a BRDM-2 at two outposts: they are crewed, rifles bounce off them,
## the BTR comes to help the other outpost and drops its section there.

const DT := 1.0 / 60.0

var heli: Helicopter
var battle: Battlefield


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var fails := 0
	# --- part 1: penetration --------------------------------------------------------------
	var side := Vector3(1, 0, 0)          # a vehicle at heading 0 looks down -Z: this hits its side
	var front := Vector3(0, -0.1, 1)       # travelling toward its back: into the front
	var down := Vector3(0.2, -1, 0.1)      # from a helicopter above
	fails += _check("AK at 100 m bounces off a BTR-70's side", not _through("btr70", "762x39", 100.0, side))
	fails += _check("PKM at 50 m goes through a BTR-70's 7 mm side", _through("btr70", "762x54r", 50.0, side))
	fails += _check("PKM at 400 m doesn't", not _through("btr70", "762x54r", 400.0, side))
	fails += _check("M134 from above bounces off a BTR-70's roof", not _through("btr70", "762x51", 150.0, down))
	fails += _check("M2 .50 at 500 m goes through a BTR-70's side", _through("btr70", "127x99", 500.0, side))
	fails += _check("DShK at 300 m goes through a Humvee door", _through("gun_truck", "127x108", 300.0, side))
	fails += _check("AK at 50 m doesn't go through a Humvee door", not _through("gun_truck", "762x39", 50.0, side))
	fails += _check("DShK at 400 m doesn't go through an M-ATV's front", not _through("matv", "127x108", 400.0, front))
	fails += _check("KPVT 14.5 mm at 500 m goes through an M-ATV's side", _through("matv", "145x114", 500.0, side))
	fails += _check("AK goes through a pickup anywhere", _through("technical", "762x39", 300.0, side) and _through("technical", "762x39", 300.0, front))
	fails += _check("the roof is what a round from above hits", _face("btr70", down) == "top")
	fails += _check("a round from ahead hits the front", _face("btr70", front) == "front")
	# damage: 30 AK hits barely mark a BTR; 30 .50 hits wreck it
	var btr := VehicleBrain.new(0, SoldierBrain.ENEMY, "btr70", Vector3.ZERO, 0.0)
	for k in 30:
		btr.take_round("762x39", 600.0, side, 30.0)
	fails += _check("30 AK hits on a BTR-70: %d / 650 hp left" % btr.health, btr.health > 600.0)
	for k in 30:
		btr.take_round("127x99", 750.0, side, 50.0)
	fails += _check("30 .50 hits destroy it", btr.destroyed)

	# --- part 2: crewed armour at enemy positions ----------------------------------------------
	var world := Node3D.new()
	root.add_child(world)
	heli = Helicopter.new()
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)
	battle.safe_radius = 0.0
	battle.sites = [
		{"name": "Testville", "center": Vector2(0, -800), "kind": "outpost", "armour": "brdm2",
			"roles": ["rifleman", "machine_gunner", "rifleman", "rifleman"]},
		{"name": "Farpost", "center": Vector2(700, -900), "kind": "outpost", "armour": "btr70",
			"roles": ["rifleman", "rifleman", "rifleman"]},
	]
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle, battle.motor_pool]:
		n.set_process(false)
	var mp := battle.motor_pool
	var brdm: VehicleBrain = mp.vehicles.filter(func(v): return v.kind == "brdm2")[0]
	var btr2: VehicleBrain = mp.vehicles.filter(func(v): return v.kind == "btr70")[0]
	fails += _check("BRDM-2 crewed by a driver and a gunner", brdm.driver() != null and brdm.gunner() != null and brdm.occupants().size() == 2)
	fails += _check("BTR-70 has its crew and a 4-man section (%d aboard)" % btr2.occupants().size(), btr2.occupants().size() == 6)
	fails += _check("their gunners fire 14.5 mm", brdm.gunner().round_id() == "145x114")
	fails += _check("the gunners sit inside the turret (not shown)", brdm.enclosed() and btr2.enclosed())
	# rifles at the BRDM's gunner hit the armour, not the man inside
	var gunner := brdm.gunner()
	var h0 := brdm.health
	for k in 20:
		mp.turret_round(gunner, 40.0, "556x45", brdm.pos + Vector3(150, 1, 0))
	fails += _check("20 M4 rounds at the BRDM: gunner unhurt (%d hp), vehicle %d -> %d" % [gunner.health, h0, brdm.health],
		gunner.health >= 100.0 and brdm.health > h0 * 0.9)
	# a door gun from above: 7.62 bounces off, the KPVT keeps its crew
	for k in 20:
		battle.bullet_step(brdm.pos + Vector3(0, 40, 20), brdm.pos + Vector3(0, 1.2, 0))
	fails += _check("20 door-gun 7.62 hits from above barely mark it (%d hp)" % brdm.health, brdm.health > h0 * 0.85)
	# an RPG burst on it: one hit kills the BRDM, a BTR takes two
	mp.blast(brdm.pos, 5.0, 130.0)
	fails += _check("one RPG hit destroys the BRDM-2", brdm.destroyed)
	# the squad attacks Testville: the BTR from Farpost (~700 m) comes and drops its section
	var friend: SoldierBrain = battle.soldiers.filter(func(s): return s.team == SoldierBrain.FRIENDLY)[0]
	friend.pos = battle._site_pos[1] + Vector3(0, 0, 150)
	battle.report_contact(SoldierBrain.ENEMY, friend)
	var dropped := false
	var t := 0.0
	while t < 150.0 and not dropped:
		for i in 60:
			battle.report_contact(SoldierBrain.ENEMY, friend)
			mp.update(DT)
		t += 1.0
		dropped = btr2.occupants().size() == 2 and mp._qrf[btr2.id]["state"] == "done"
	fails += _check("the BTR drove to Testville and dropped its section (%d s, %d m away)" % [t, btr2.pos.distance_to(battle._site_pos[1])],
		dropped and btr2.pos.distance_to(battle._site_pos[1]) < 200.0)
	fails += _check("its crew stays aboard on the gun", btr2.driver() != null and btr2.gunner() != null)
	mp.blast(btr2.pos, 5.0, 130.0)
	var after_one := btr2.destroyed
	mp.blast(btr2.pos, 5.0, 130.0)
	fails += _check("a BTR-70 survives one RPG hit and not two", not after_one and btr2.destroyed)

	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _through(kind: String, rid: String, dist: float, dir: Vector3) -> bool:
	var v := VehicleBrain.new(0, SoldierBrain.ENEMY, kind, Vector3.ZERO, 0.0)
	var spd := Ballistics.speed_at(dist, Ballistics.velocity(rid), Ballistics.drag(rid))
	v.take_round(rid, spd, dir, 10.0)
	return v.last_hit_through


func _face(kind: String, dir: Vector3) -> String:
	var v := VehicleBrain.new(0, SoldierBrain.ENEMY, kind, Vector3.ZERO, 0.0)
	return v.strike_face(dir)[0]


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
