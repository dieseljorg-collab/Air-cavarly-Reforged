extends SceneTree
## The ZSU-23-4 Shilka: godot --headless --path . --script res://tests/shilka_test.gd
## Part 1: the model's moving parts, size and cost; its armour. Part 2: its radar takes a moment to
## track an aircraft, warns the pilot, then the guns hit far out; down low it loses him. The dish
## searches, then follows with the turret and guns. It guards its position.

const DT := 1.0 / 30.0

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	_model()
	_armour()
	await _radar()
	print("shilka_test: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _model() -> void:
	var m: Node3D = VehicleView.model_scene("zsu234").instantiate()
	root.add_child(m)
	var tris := 0
	var draws := 0
	var box := AABB()
	for n: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		draws += n.mesh.get_surface_count()
		for s in n.mesh.get_surface_count():
			tris += n.mesh.surface_get_array_index_len(s) / 3
		if n.name not in ["Radar", "Dish", "Gun", "Turret"]:
			box = box.merge(n.global_transform * n.get_aabb())
	_check("%d triangles in %d draw calls" % [tris, draws], tris < 32000 and draws <= 13)
	_check("stands on the ground (%.2f), %.2f x %.2f m" % [box.position.y, box.size.x, box.size.z],
		absf(box.position.y) < 0.06 and absf(box.size.x - 3.13) < 0.12 and absf(box.size.z - 6.3) < 0.25)
	var muzzle := m.get_node_or_null("Turret/Gun/Muzzle") as Node3D
	_check("guns point ahead (-Z)", muzzle != null and muzzle.global_position.z < -2.6)
	_check("radar and dish turn on the turret", m.has_node("Turret/Radar/Dish"))
	_check("the dish looks ahead", (m.get_node("Turret/Radar/Dish") as MeshInstance3D).get_aabb().get_center().z > -0.2)
	m.queue_free()


func _armour() -> void:
	var side := Vector3(1, 0, 0)
	_check("a 7.62 door gun bounces off", not _through("762x51", side))
	_check("a .50 goes through its side", _through("127x99", side))
	_check("30 mm goes through its roof", _through("30x113", Vector3(0.2, -1, 0.1)))


func _through(rid: String, dir: Vector3) -> bool:
	var v := VehicleBrain.new(0, SoldierBrain.ENEMY, "zsu234", Vector3.ZERO, 0.0)
	v.take_round(rid, Ballistics.speed_at(100.0, Ballistics.velocity(rid), Ballistics.drag(rid)), dir, 10.0)
	return v.last_hit_through


func _radar() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	world.add_child(heli)
	var battle := Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)
	battle.safe_radius = 0.0
	battle.sites = [
		{"name": "Testville", "center": Vector2(0, -900), "kind": "outpost", "roles": ["rifleman"]},
		{"name": "Radar site", "center": Vector2(500, -900), "kind": "outpost", "armour": "zsu234", "roles": ["rifleman"]},
	]
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	var air := AirDefense.new()
	world.add_child(air)
	air.setup(heli, battle)
	for n in [heli, battle, battle.motor_pool, air, air.rounds, air.missiles]:
		n.set_process(false)
		n.set_physics_process(false)
	await process_frame
	var pool := battle.motor_pool
	var found := pool.vehicles.filter(func(x: VehicleBrain) -> bool: return x.kind == "zsu234")
	_check("one Shilka at its site, crewed", found.size() == 1 and found[0].gunner() != null and found[0].driver() != null)
	if found.size() != 1:
		return
	var v: VehicleBrain = found[0]
	var view: VehicleView = pool.views[v.id]
	_check("it guards its position (no quick reaction force)", not pool._qrf.has(v.id))
	battle.soldiers = battle.soldiers.filter(func(s: SoldierBrain) -> bool: return s.vehicle == v)       # only its crew
	pool._seat_people()
	var cam := Camera3D.new()
	world.add_child(cam)
	cam.global_position = v.pos + Vector3(20, 10, 0)
	cam.make_current()
	var said: Array[String] = []
	battle.said.connect(func(t: String) -> void: said.append(t))

	# searching: the dish goes round
	view.sync(DT)
	var a0 := view._radar.rotation.y
	for i in 15:
		view.sync(DT)
	_check("the dish turns while it searches", absf(angle_difference(a0, view._radar.rotation.y)) > 0.4)

	# 1,000 m out and 90 m up
	var hits := _hover(air, heli, view, v, 1000.0, 90.0, RADAR_WAIT)
	_check("no shots before the radar has him (%d)" % hits[0], hits[0] == 0)
	_check("the pilot is told about the radar %s" % [said], said.any(func(t: String) -> bool: return t.begins_with("RADAR GUN")))
	hits = _hover(air, heli, view, v, 1000.0, 90.0, 20.0)
	_check("then it fires and hits at 1,000 m (%d rounds, %d hits)" % hits, hits[0] > 100 and hits[1] >= 3)     # 5 to 8 as a rule, by chance
	var dish := -view._dish.global_basis.z.normalized()
	var gun := -view._gun.global_basis.z.normalized()
	var to := (heli.global_position - view._dish.global_position).normalized()
	_check("dish and guns point at him (%.0f, %.0f deg off)" % [rad_to_deg(dish.angle_to(to)), rad_to_deg(gun.angle_to(to))],
		dish.angle_to(to) < 0.1 and gun.angle_to(to) < 0.12)
	heli.damage.reset()

	# the same place at 10 m: lost in the clutter
	_hover(air, heli, view, v, 1000.0, 10.0, 3.0)
	hits = _hover(air, heli, view, v, 1000.0, 10.0, 12.0)
	_check("nothing fired at an aircraft 10 m off the ground (%d)" % hits[0], hits[0] == 0)
	_check("and the radar has let go", not air.logic.tracking.has(v.gunner().id) and v.gunner().air_aim == Vector3.INF)

	pool.blast(v.pos, 8.0, 650.0)
	_check("a Hellfire kills it", v.destroyed)
	view.sync(DT)
	world.queue_free()
	await process_frame


const RADAR_WAIT := EnemyAntiAir.RADAR_LOCK - 0.3


## Hold the helicopter `dist` m from the vehicle, `up` m over the ground; [rounds fired, hits].
func _hover(air: AirDefense, heli: Helicopter, view: VehicleView, v: VehicleBrain, dist: float, up: float, seconds: float) -> Array:
	var at := v.pos + Vector3(0, 0, dist)
	at.y = CombatMath.ground_y(at.x, at.z) + up
	var fired := [0]
	var count := func(_at: Vector3, _role: String, _team: int) -> void: fired[0] += 1
	air.battle.shot.connect(count)
	var before := air.rounds.hits
	for i in int(seconds / DT):
		heli.global_transform = Transform3D(Basis.IDENTITY, at)
		heli.fm.pos = at
		heli.fm.on_ground = false
		heli.fm.vel = Vector3.ZERO
		air._physics_process(DT)
		air.rounds.step(DT)
		view.sync(DT)
	air.battle.shot.disconnect(count)
	return [fired[0], air.rounds.hits - before]


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	fails += int(not ok)
