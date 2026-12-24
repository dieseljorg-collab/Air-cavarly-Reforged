extends SceneTree
## The 1988 vehicles: godot --headless --path . --script res://tests/coldwar_vehicles_test.gd
## Part 1: every model's parts, size and cost, its running tracks; armour with reactive bricks.
## Part 2: a howitzer battery and a Grad hit a squad their side has seen, not one beside their own men;
## a BMP-2 fires a missile at armour and its section gets out; fuel trucks burn.

const DT := 1.0 / 30.0
## kind: [length, width of the hull, most triangles, most draw calls]
const MODELS := {
	"t80bv": [7.4, 3.6, 41000, 12], "bmp2": [6.74, 3.15, 32500, 12], "bm21": [7.35, 2.7, 21000, 6],
	"d30": [4.4, 5.0, 6500, 3], "ural": [7.35, 2.7, 14500, 4], "uralfuel": [7.4, 2.7, 16000, 4],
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
		if n.name == "" or n == view._flash:
			continue
		draws += n.mesh.get_surface_count()
		for s in n.mesh.get_surface_count():
			tris += n.mesh.surface_get_array_index_len(s) / 3
		if n.name not in ["Gun", "Turret"]:
			box = box.merge(n.global_transform * n.get_aabb())
	_check("%s: %d triangles in %d draw calls" % [kind, tris, draws], tris <= want[2] and draws <= want[3])
	_check("%s stands on the ground (%.2f), %.2f x %.2f m" % [kind, box.position.y, box.size.z, box.size.x],
		absf(box.position.y) < 0.09 and absf(box.size.z - float(want[0])) < 0.45 and absf(box.size.x - float(want[1])) < 0.35)
	_check("%s has what its weapons need" % kind, (not v.armed() or view._gun != null) and view._model.find_child("Muzzle", true, false) != null
		and (not VehicleBrain.KINDS[kind].has("missile") or view._model.find_child("Launcher", true, false) != null))
	if kind in ["t80bv", "bmp2"]:
		_check("%s: a shoe is %.0f mm long" % [kind, view._shoe * 1000.0], view._shoe > 0.13 and view._shoe < 0.18)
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


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	fails += int(not ok)
