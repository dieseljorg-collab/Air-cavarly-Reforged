extends SceneTree
## FOB turnaround and the safe zone round the base:
## godot --headless --path . --script res://tests/fob_test.gd
## 1. The map: no enemy site, soldier or technical within MapLayout.SAFE_RADIUS of the FOB, and a
##    hover over the pad for a minute draws no fire.
## 2. Each aircraft lands on the pad shot up (every zone down to a fifth, an engine on fire, a
##    leak, the pilot dead, tanks nearly dry, guns, rockets and fire bottles empty) with three of its squad
##    killed: the ground crew repairs, refuels and rearms it, and three replacements walk out
##    of the barracks and board. Lifting off part-way stops the work.

const DT := 1.0 / 30.0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var fails := 0
	fails += await _safe_zone()
	for id in AircraftDef.ORDER:
		var d := AircraftDef.by_id(id)
		if d.available():
			fails += _turnaround(d)
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


# --- 1. nobody hostile near the base ------------------------------------------------------
func _safe_zone() -> int:
	var fails := 0
	var r := MapLayout.SAFE_RADIUS
	var fob := MapLayout.FOB
	var near_site := INF
	for s in MapLayout.SITES:
		near_site = minf(near_site, (s["center"] as Vector2).distance_to(fob))
	for v in MapLayout.VILLAGES:
		near_site = minf(near_site, (v["center"] as Vector2).distance_to(fob) - float(v["radius"]))
	fails += _check("enemy sites and villages are beyond %d m (nearest %d m)" % [int(r), int(near_site)], near_site >= r)
	fails += _check("the free-flight objective is beyond %d m (%d m)" % [int(r), int(MapLayout.OBJECTIVE.distance_to(fob))],
		MapLayout.OBJECTIVE.distance_to(fob) >= r + 50.0)

	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var air: Node = world.get_node("AirDefense")
	for n in [heli, battle, air, world.get_node("FobService")]:
		n.set_process(false)
		n.set_physics_process(false)
	var nearest := INF
	var enemies := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY:
			enemies += 1
			nearest = minf(nearest, Vector2(s.pos.x - fob.x, s.pos.z - fob.y).length())
	fails += _check("%d enemies on the map, nearest %d m from the FOB" % [enemies, int(nearest)], enemies > 10 and nearest >= r)
	var tech_near := INF
	for v in battle.motor_pool.vehicles:
		if v.team == SoldierBrain.ENEMY:
			tech_near = minf(tech_near, Vector2(v.pos.x, v.pos.z).length())
	fails += _check("technicals beyond %d m (nearest %d m)" % [int(r), int(tech_near)], tech_near >= r)
	# a minute hovering 40 m over the pad: nobody can reach it
	var hits := [0]
	heli.hit_taken.connect(func(_p: Vector3, _z: Array) -> void: hits[0] += 1)
	heli.fm.reset(Vector3(0, 40, 0))
	heli.fm.on_ground = false
	for i in int(60.0 / DT):
		heli.fm.pos = Vector3(0, 40, 0)
		heli.fm.vel = Vector3.ZERO
		heli.fm.on_ground = false
		heli.global_position = heli.fm.pos
		battle._physics_process(DT)
		air._physics_process(DT)
	fails += _check("no rounds hit while hovering over the base for 60 s (%d)" % hits[0], hits[0] == 0)
	world.queue_free()
	await process_frame
	return fails


# --- 2. repair, rearm, replenish ----------------------------------------------------------
func _turnaround(d: AircraftDef) -> int:
	var fails := 0
	print("== ", d.display_name)
	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	heli.def = d
	world.add_child(heli)
	var battle := Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)     # nobody fighting
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	var fob := FobService.new()
	world.add_child(fob)
	fob.setup(heli, battle, null)
	for n in [heli, battle, fob]:
		n.set_process(false)
		n.set_physics_process(false)
	_run(heli, battle, null, 2.0)

	# shot up on the way home
	var dmg := heli.damage
	for z in dmg.zones:
		if z.system != "crew":
			z.hp = z.max_hp * 0.2
	for z in dmg.zones:
		if z.system == "engine":
			z.on_fire = true
			z.shut_down = true
			break
	dmg.bottles_left = 0
	var pilot := dmg.zone(dmg.flying)
	pilot.hp = 0.0
	dmg.flying = ""
	dmg.fuel = dmg.fuel_capacity * 0.05
	dmg.fuel_leak = 1.0
	for g: DoorGunner in heli.guns.guns.values():
		g.ammo = 0
	heli.rockets.left = 0
	var killed := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and killed < 3:
			s.state = SoldierBrain.State.DEAD
			s.health = 0.0
			killed += 1
	var seats := d.seats.size()
	var before := battle.aboard()
	fails += _check("shot up: integrity %d%%, %d aboard, %d to replace" % [int(dmg.integrity() * 100), before, battle.replacements_needed()],
		dmg.integrity() < 0.4 and battle.replacements_needed() == mini(3, seats))

	# lift off after 5 s of work: the crew stops, nothing more gets done
	_run(heli, battle, fob, 5.0)
	fails += _check("the crew started work (%s)" % battle.status_extra, fob.active)
	var part := dmg.integrity()
	heli.fm.on_ground = false
	heli.fm.pos.y = 5.0
	fob.step(DT)
	fails += _check("lifting off stops the service", not fob.active)
	fails += _check("fire out and leak plugged already", dmg.fuel_leak == 0.0 and not dmg.zones.any(func(z): return z.on_fire))
	heli.fm.pos.y = 0.0
	heli.fm.on_ground = true
	heli.fm.vel = Vector3.ZERO

	# land again and let them finish
	_run(heli, battle, fob, 45.0)
	fails += _check("repaired (%d%% -> %d%%)" % [int(part * 100), int(dmg.integrity() * 100)], dmg.integrity() > 0.999)
	fails += _check("refuelled (%d / %d kg)" % [int(dmg.fuel), int(dmg.fuel_capacity)], dmg.fuel >= dmg.fuel_capacity - 0.1)
	fails += _check("a pilot at the controls (%s)" % dmg.flying, dmg.flying != "" and dmg.can_fly())
	var full := true
	for g: DoorGunner in heli.guns.guns.values():
		full = full and g.ammo == g.rounds_per_gun
	fails += _check("door guns reloaded", full)
	fails += _check("fire bottles replaced (%d/%d)" % [dmg.bottles_left, dmg.bottle_names.size()], dmg.bottles_left == dmg.bottle_names.size())
	fails += _check("shut-down engine back on line", not dmg.zones.any(func(z): return z.shut_down))
	if heli.rockets.has_rockets():
		fails += _check("rockets reloaded (%d)" % heli.rockets.left, heli.rockets.left == d.rockets_per_pod * d.rocket_muzzles.size())
	var want := mini(before + 3, seats)
	fails += _check("replacements boarded: %d aboard of %d seats (want %d)" % [battle.aboard(), seats, want], battle.aboard() == want)
	fails += _check("nobody left to replace", battle.replacements_needed() == 0 or battle.aboard() == seats)
	fails += _check("status says ready (%s)" % battle.status_extra, battle.status_extra.contains("ready to go"))
	world.queue_free()
	return fails


func _run(heli: Helicopter, battle: Battlefield, fob: FobService, seconds: float) -> void:
	for i in int(seconds / DT):
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)
		if fob:
			fob.step(DT)


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
