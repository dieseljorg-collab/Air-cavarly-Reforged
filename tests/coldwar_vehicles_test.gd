extends SceneTree
## The 1988 vehicles: godot --headless --path . --script res://tests/coldwar_vehicles_test.gd
## Part 1: every model's parts, size and cost, its running tracks; armour with reactive bricks.
## Part 2: a howitzer battery and a Grad hit a squad their side has seen, not one beside their own men;
## a BMP-2 fires a missile at armour and its section gets out; fuel trucks burn.
## Part 3: NATO's guns posted with their crews: the howitzers, the TOW, the squad's convoys leave them
## alone; Stingers, a Vulcan and a Bradley bring an enemy helicopter down.

const DT := 1.0 / 30.0
## kind: [length, width of the hull, most triangles, most draw calls], as the vehicle is seen from outside
const MODELS := {
	"t80bv": [7.4, 3.6, 51500, 12], "bmp2": [6.74, 3.15, 32500, 13], "bm21": [7.35, 2.7, 22500, 7],
	"d30": [4.4, 5.0, 6500, 3], "ural": [7.35, 2.7, 14500, 5], "uralfuel": [7.4, 2.7, 16000, 5],
	"m2": [6.45, 3.2, 42500, 13], "m113": [4.86, 2.69, 33500, 12], "m35": [7.4, 2.5, 18000, 5], "m49": [7.4, 2.5, 20500, 5],
	"m102": [1.4, 1.4, 9000, 3], "m198": [5.6, 5.1, 12000, 3], "m167": [3.6, 2.0, 8000, 3], "tow": [1.6, 2.0, 4500, 3],
	"btr70": [7.54, 2.8, 32500, 8], "brdm2": [5.75, 2.35, 27000, 6], "humvee": [4.72, 2.6, 20000, 4], "zu23": [3.12, 2.3, 15500, 3],
	"leo2": [7.72, 3.7, 69500, 15], "marder": [6.95, 3.4, 51000, 14], "gepard": [7.0, 3.3, 66500, 17], "sa8": [9.3, 3.0, 39500, 10],
	"m109": [6.3, 3.15, 54500, 15], "akatsiya": [7.77, 3.25, 47500, 14], "t64b": [7.0, 3.42, 67000, 14], "bmp1": [6.74, 3.15, 35500, 14],
	"leo1": [7.2, 3.4, 78000, 15], "t62": [6.75, 3.3, 76000, 14],
	"stores": [1.25, 1.1, 2600, 1], "bladder": [1.4, 2.2, 3100, 1],
}

var fails := 0
var world: Node3D
var battle: Battlefield
var pool: MotorPool


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	for kind: String in MODELS:
		_model(kind, MODELS[kind])
	_armour()
	_arcs()
	await _artillery()
	await _missile()
	await _nato_guns()
	await _nato_sky()
	print("coldwar_vehicles_test: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _model(kind: String, want: Array) -> void:
	var v := VehicleBrain.new(1, SoldierBrain.ENEMY, kind, Vector3.ZERO, 0.0)
	var view := VehicleView.new(v)
	root.add_child(view)
	var tris := 0
	var draws := 0
	var box := AABB()
	for n: MeshInstance3D in view._model.find_children("*", "MeshInstance3D", true, false):
		if n.name == "" or n == view._flash or not n.visible:
			continue
		draws += n.mesh.get_surface_count()
		for s in n.mesh.get_surface_count():
			tris += n.mesh.surface_get_array_index_len(s) / 3
		if n.name not in ["Gun", "Turret"]:
			box = box.merge(n.global_transform * n.get_aabb())
	_check("%s: %d triangles in %d draw calls" % [kind, tris, draws], tris <= want[2] and draws <= want[3])
	_check("%s stands on the ground (%.2f), %.2f x %.2f m" % [kind, box.position.y, box.size.z, box.size.x],
		absf(box.position.y) < (0.2 if kind == "m198" else 0.09) and absf(box.size.z - float(want[0])) < 0.45 and absf(box.size.x - float(want[1])) < 0.35)
	_check("%s has what its weapons need" % kind, (not v.armed() or view._gun != null) and view._model.find_child("Muzzle", true, false) != null
		and (not VehicleBrain.KINDS[kind].has("missile") or view._model.find_child("Launcher", true, false) != null))
	if RideSpots.posts(v).has("driver"):
		var open: Node3D = view._open
		var hidden: bool = open != null and not open.visible and (view._shut == null or view._shut.visible)
		view.open_up(true)
		var shown: bool = open != null and open.visible and (view._shut == null or not view._shut.visible)
		view.open_up(false)
		_check("%s: its driver's place opens for the player only" % kind, hidden and shown and not open.visible)
	if kind in ["t80bv", "bmp2", "m2", "m113", "leo2", "marder", "gepard", "m109", "akatsiya", "t64b", "bmp1", "leo1", "t62"]:
		_check("%s: a shoe is %.0f mm long" % [kind, view._shoe * 1000.0], view._shoe > 0.13 and view._shoe < 0.19)
		v.speed = 4.0
		view._run_track(0.01)
		var p: Vector2 = view._track.get_shader_parameter("phase")
		# 4 cm forward: the shoes on the ground slide back 4 cm under the hull
		_check("%s: its tracks run %s" % [kind, p], absf(p.x - (1.0 - 0.04 / view._shoe)) < 0.01 and absf(p.x - p.y) < 0.001)
		v.heading = 0.01
		view._run_track(0.01)
		p = view._track.get_shader_parameter("phase")
		_check("%s: and faster on the outside of a turn" % kind, absf(p.x - p.y) > 0.05)
	view.queue_free()


func _armour() -> void:
	var front := Vector3(0, 0, 1)
	var side := Vector3(1, 0, 0)
	_check("an RPG doesn't get through the T-80's front", not _through("t80bv", "pg7v", front))
	_check("a HOT or TOW doesn't either, the bricks see to that", not _through("t80bv", "atgm", front))
	_check("but one does from behind", _through("t80bv", "atgm", -front))
	_check("a T-72's bare side does not stop an RPG", _through("t72", "pg7v", side))
	_check("the T-80's bricks do", not _through("t80bv", "pg7v", side))
	_check("a .50 stops on the BMP's nose", not _through("bmp2", "127x99", front))
	_check("30 mm goes through its side", _through("bmp2", "30x113", side))
	_check("a 7.62 door gun doesn't", not _through("bmp2", "762x51", side))
	_check("the Bradley's side stops 14.5 mm", not _through("m2", "145x114", side))
	_check("not 30 mm, and no RPG", _through("m2", "30x165", side) and _through("m2", "pg7v", front))
	_check("a T-64's side does not stop an RPG, its front does", _through("t64b", "pg7v", side) and not _through("t64b", "pg7v", front))
	_check("the BMP-1's 73 mm goes through a Bradley, not a Leopard's front", _through("m2", "73mm", front) and not _through("leo2", "73mm", front))
	_check("the Leopard 1 and the T-62 go through each other's front, not through a T-80's", _through("leo1", "115mm", front) and _through("t62", "105x617", front) and not _through("t80bv", "105x617", front))
	_check("neither stops an RPG, both stop 30 mm in front", _through("leo1", "pg7v", front) and _through("t62", "pg7v", front) and not _through("leo1", "30x165", front) and not _through("t62", "30x165", front))
	_check("an M109 stops a rifle, no .50", not _through("m109", "762x54r", side) and _through("m109", "127x108", side))
	_check("the Leopard's front stops an RPG, a TOW from behind does not stop", not _through("leo2", "pg7v", front) and _through("leo2", "tow2", -front))
	_check("the Marder's front stops 30 mm, its side does not", not _through("marder", "30x165", front) and _through("marder", "30x165", side))
	_check("a .50 goes through an SA-8", _through("sa8", "127x99", side))
	_check("an M113 stops 7.62 and no more", not _through("m113", "762x54r", side) and _through("m113", "127x108", side))
	_check("the Bradley's 25 mm goes through a BMP's side, not a T-80's", _through("bmp2", "25x137", side) and not _through("t80bv", "25x137", side))
	_check("a truck stops nothing", _through("ural", "762x51", side))


func _through(kind: String, rid: String, dir: Vector3) -> bool:
	var v := VehicleBrain.new(0, SoldierBrain.ENEMY, kind, Vector3.ZERO, 0.0)
	v.take_round(rid, Ballistics.velocity(rid) * 0.95, dir, 10.0)
	return v.last_hit_through


func _arcs() -> void:
	var worst := 0.0
	for far: float in [1600.0, 5000.0, 12000.0]:
		var to := Vector3(far * 0.6, 40.0, far * 0.8)
		var arc := GroundFire.solve(Vector3(0, 2, 0), to, 445.0)
		var t: float = arc["time"]
		worst = maxf(worst, (Vector3(0, 2, 0) + arc["vel"] * t - Vector3(0, 0.5 * GroundFire.G * t * t, 0)).distance_to(to))
	_check("the arcs end where they should (%.3f m)" % worst, worst < 0.05)


func _battle(sites: Array) -> void:
	world = Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(6000, 0, 6000)
	battle.safe_radius = 0.0
	battle.friendly_vehicles = []
	battle.sites = sites
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	pool = battle.motor_pool
	for n in [heli, battle, pool, pool.ground_fire]:
		n.set_process(false)
		n.set_physics_process(false)
	pool._seat_people()
	for v in pool.vehicles:
		(pool.views[v.id] as VehicleView).sync(DT)


func _kind(kind: String) -> VehicleBrain:
	return pool.vehicles.filter(func(x: VehicleBrain) -> bool: return x.kind == kind)[0]


func _step(seconds: float, each := Callable()) -> void:
	for i in int(seconds / DT):
		pool.ground_fire.update(DT)
		pool.ground_fire._process(DT)
		battle._update_in_flight(DT)
		if each.is_valid():
			each.call()


func _artillery() -> void:
	_battle([{"name": "Battery", "center": Vector2(0, -2600), "kind": "outpost", "armour": ["d30", "bm21"], "roles": ["rifleman"]}])
	var gun := _kind("d30")
	var grad := _kind("bm21")
	_check("both are crewed and stay where they are", gun.gunner() != null and not grad.occupants().is_empty() and not pool._qrf.has(gun.id) and not pool._qrf.has(grad.id))
	_step(8.0)
	_check("nothing fired while nobody is known", pool.ground_fire.missions.is_empty())
	var landed := []
	battle.blast.connect(func(at: Vector3) -> void: landed.append(at))
	var said := []
	battle.said.connect(func(t: String) -> void: said.append(t))
	var at := gun.pos + Vector3(120, 0, 2300)
	var man := SoldierBrain.new(battle.soldiers.size(), SoldierBrain.FRIENDLY, at)
	man.health = 1.0e6
	battle._add(man)
	battle.group_of[man.id] = "squad"
	var seen := func() -> void: battle.report_contact(SoldierBrain.ENEMY, man)
	# one of their own close by: they hold their fire
	var own: SoldierBrain = battle.soldiers.filter(func(s: SoldierBrain) -> bool: return s.team == SoldierBrain.ENEMY and s.vehicle == null)[0]
	var was := own.pos
	own.pos = at + Vector3(60, 0, 0)
	_step(7.0, seen)
	_check("no fire on a target beside their own men", pool.ground_fire.missions.is_empty())
	own.pos = was
	_step(3.5, seen)
	_check("then both take the target", pool.ground_fire.missions.size() == 2)
	_check("the squad hears about it %s" % [said], "INCOMING ROCKETS" in said and "INCOMING ARTILLERY" in said)
	_check("the guns point at it (%.2f, up %.2f)" % [gun.lay.x, gun.lay.y], absf(angle_difference(gun.lay.x, atan2(-120.0, -2300.0))) < 0.02 and gun.lay.y > 0.15)
	_check("the layer goes round with the gun", Vector2(gun.seat_point(1).x - gun.pos.x, gun.seat_point(1).z - gun.pos.z).length() < 1.2)
	_step(75.0)
	var off := landed.map(func(p: Vector3) -> float: return p.distance_to(man.pos))
	off.sort()
	_check("46 rounds come down, half within %.0f m, the worst at %.0f m" % [off[off.size() / 2] if off.size() else -1.0, off[-1] if off.size() else -1.0],
		landed.size() == 46 and off[23] < 40.0 and off[-1] < 140.0)
	_check("and hurt him", man.health < 1.0e6)
	_check("both are done and loading", pool.ground_fire.missions.is_empty() and gun.lay == Vector2.INF)
	_step(20.0, seen)
	_check("no more rockets while they load", not pool.ground_fire.missions.has(grad.id))
	pool.blast(grad.pos, 8.0, 650.0)
	var n := landed.size()
	_step(1.5)
	_check("a launcher hit by a missile goes up with its rockets", grad.destroyed and landed.size() > n)
	world.queue_free()
	await process_frame


func _missile() -> void:
	_battle([{"name": "Section", "center": Vector2(0, -2600), "kind": "outpost", "armour": "bmp2", "roles": ["rifleman"]}])
	var bmp := _kind("bmp2")
	_check("the BMP carries its seven men", bmp.occupants().size() == 9 and pool._qrf.has(bmp.id))
	var truck := VehicleBrain.new(pool.vehicles.size(), SoldierBrain.FRIENDLY, "btr70", bmp.pos + Vector3(0, 0, 900), 0.0)
	pool._add(truck)
	var man := SoldierBrain.new(battle.soldiers.size(), SoldierBrain.FRIENDLY, truck.pos)
	battle._add(man)
	man.vehicle = truck
	man.vehicle_seat = VehicleBrain.GUNNER
	truck.seats[VehicleBrain.GUNNER] = man
	man.enter_vehicle()
	var g := bmp.gunner()
	battle.fire(g, man)
	_check("it fires a Konkurs at an armoured car", int(pool.ground_fire._missiles_left.get(bmp.id, 0)) == 3 and not truck.destroyed)
	battle.fire(g, man)
	_check("and the gun while it loads the next", int(pool.ground_fire._missiles_left[bmp.id]) == 3)
	pool.ground_fire.fire_missile(bmp, truck, 1.0)
	_step(5.0)
	_check("which burns it out", truck.destroyed)
	_check("the section gets out behind it", (bmp.door_point(4) - bmp.pos).dot(bmp.forward()) < -3.5)
	world.queue_free()
	await process_frame


func _enemy_in(kind: String, at: Vector3) -> SoldierBrain:
	var v := VehicleBrain.new(pool.vehicles.size(), SoldierBrain.ENEMY, kind, at, 0.0)
	v.pos.y = pool.vehicle_ground(at.x, at.z)
	pool._add(v)
	var man := SoldierBrain.new(battle.soldiers.size(), SoldierBrain.ENEMY, v.pos)
	battle._add(man)
	man.vehicle = v
	man.vehicle_seat = VehicleBrain.GUNNER
	v.seats[VehicleBrain.GUNNER] = man
	man.enter_vehicle()
	return man


func _nato_guns() -> void:
	_battle([])
	var c := Vector3(0, 0, -2600)
	var light := pool.post("m102", c, 0.0)
	var heavy := pool.post("m198", c + Vector3(30, 0, 0), 0.0)
	_check("they stand there with their crews", light.gunner() != null and heavy.occupants().size() == 2)
	_check("the convoys leave them alone", pool._friendly_trucks().is_empty())
	var landed := []
	battle.blast.connect(func(at: Vector3) -> void: landed.append(at))
	var t72 := _enemy_in("t72", c + Vector3(3300, 0, 300))
	var seen := func() -> void: battle.report_contact(SoldierBrain.FRIENDLY, t72)
	_step(3.5, seen)
	_check("both take a tank their side has seen", pool.ground_fire.missions.size() == 2)
	_step(9.0)
	_check("the 155 is still being swung round (%.2f)" % heavy.heading, landed.is_empty() and absf(heavy.heading) > 0.5 and absf(light.heading) < 0.01)
	_step(66.0)
	_check("within what its carriage turns", absf(angle_difference(heavy.heading, atan2(-3270.0, -300.0))) < 0.40)
	var worst := 0.0
	for p: Vector3 in landed:
		worst = maxf(worst, p.distance_to(t72.pos))
	_check("ten shells come down round it (worst %.0f m)" % worst, landed.size() == 10 and worst < 100.0)
	# the M109: the same shell, its turret turns and the hull stays
	landed.clear()
	light.drill = true                   # these two are out of it
	heavy.drill = true
	pool.ground_fire.missions.clear()
	var sp := pool.post("m109", c + Vector3(-60, 0, 60), 0.0)
	var to := t72.pos + Vector3(0, 0, 200)
	_check("an M109 takes a fire mission", pool.ground_fire.fire_mission(sp, to))
	_step(75.0)
	_check("four shells from its turret, the hull has not moved (%d)" % landed.size(), landed.size() == 4 and absf(sp.heading) < 0.01
		and landed.all(func(p: Vector3) -> bool: return p.distance_to(to) < 100.0))
	# the TOW: missiles for armour, nothing for a truck
	var tow := pool.post("tow", c + Vector3(-60, 0, 0), 0.0)
	var truck := _enemy_in("ural", tow.pos + Vector3(0, 0, -900))
	battle.fire(tow.gunner(), truck)
	_check("a TOW is not for trucks", not pool.ground_fire._missiles_left.has(tow.id) and truck.alive())
	var driver := _enemy_in("bmp2", tow.pos + Vector3(80, 0, -2200))
	var bmp := driver.vehicle
	battle.fire(tow.gunner(), driver)
	_check("it goes at a BMP 2200 m away", int(pool.ground_fire._missiles_left.get(tow.id, 0)) == 5)
	pool.ground_fire.fire_missile(tow, bmp, 1.0)
	_step(14.0)
	_check("which doesn't survive it", bmp.destroyed)
	var fuel := pool.post("bladder", c + Vector3(100, 0, 0), 0.0, false)
	pool.blast(fuel.pos, 5.0, 300.0)
	_check("a fuel drum burns", fuel.destroyed)
	world.queue_free()
	await process_frame


func _nato_sky() -> void:
	for who: String in ["stinger", "m167", "m2", "marder", "gepard"]:
		_battle([])
		var c := Vector3(0, 0, -2600)
		c.y = CombatMath.ground_y(c.x, c.z)
		var bandit := Helicopter.new()
		world.add_child(bandit)
		bandit.set_physics_process(false)
		bandit.set_process(false)
		var far := 2000.0 if who == "stinger" else 800.0
		bandit.global_position = c + Vector3(far, 260, 0)
		bandit.fm.on_ground = false
		bandit.fm.engine_on = true
		bandit.fm.vel = Vector3(-20, 0, 0)
		var ad := AirDefense.for_side(battle, func() -> Array: return [bandit])
		world.add_child(ad)
		ad.set_physics_process(false)
		var gunner := battle.post_stinger(c, -PI * 0.5) if who == "stinger" else pool.post(who, c, -PI * 0.5).gunner()
		var struck := [0]
		bandit.hit_taken.connect(func(_at: Vector3, _zones: Array) -> void: struck[0] += 1)
		var t := 0.0
		while t < 14.0 and struck[0] == 0:
			t += DT
			bandit.global_position += bandit.fm.vel * DT
			ad._physics_process(DT)
			ad.rounds._physics_process(DT)
		_check("%s hits a helicopter %d m away after %.1f s" % [who, far, t], struck[0] > 0 and gunner.team == SoldierBrain.FRIENDLY)
		world.queue_free()
		await process_frame


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	fails += int(not ok)
