extends SceneTree
## Friendly gun trucks leave the FOB through a gate and follow the roads on the real map:
## godot --headless --path . --script res://tests/truck_route_test.gd
## 1. RoadRouter on its own: a route from the truck park to Haimbach goes out of a gate and
##    along the roads; one to the north objective uses the north gate; nothing crosses the
##    edge of the base.
## 2. The two trucks, crewed, are sent to each enemy position from the motor pool's convoy code and
##    have to get out of the base and arrive short of it without getting stuck on the wall.

const DT := 1.0 / 30.0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var fails := 0
	fails += _router()
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	for n in [heli, battle, world.get_node("AirDefense"), world.get_node("FobService"), battle.motor_pool]:
		n.set_process(false)
		n.set_physics_process(false)
	for site in ["Niederrode", "Haimbach", "Objective", "Maberzell", "Hill 300"]:
		fails += _drive(battle, site)
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _router() -> int:
	var fails := 0
	var r := RoadRouter.from_layout()
	var park := Vector2(30, 19)
	var edelzell: Vector2 = MapLayout.SITES[8]["center"]
	var to_e := r.route(park, edelzell + Vector2(-200, 60))
	fails += _check("route to Edelzell has %d points" % to_e.size(), to_e.size() > 5)
	fails += _check("it leaves by the east gate", _passes(to_e, Vector2(130, 5), 12.0))
	var on := 0
	for p in to_e:
		if MapLayout.ROADS.any(func(road: Array) -> bool: return _passes(PackedVector2Array(road), p, 15.0)):
			on += 1
	fails += _check("most of it on roads (%d of %d points)" % [on, to_e.size()], on >= to_e.size() - 4)
	fails += _check("it never crosses the edge of the base", not _crosses_wall(to_e))
	var to_obj := r.route(park, MapLayout.OBJECTIVE + Vector2(0, 220))
	fails += _check("route to the objective leaves by the north gate", _passes(to_obj, Vector2(0, -45), 30.0))
	fails += _check("and never crosses the wall", not _crosses_wall(to_obj))
	var back := r.route(edelzell + Vector2(-200, 60), park)
	fails += _check("route back into the base comes through a gate", not _crosses_wall(back) and back[back.size() - 1].distance_to(park) < 1.0)
	return fails


func _drive(battle: Battlefield, site_name: String) -> int:
	var mp := battle.motor_pool
	var site := battle._site_names.find(site_name)
	var trucks: Array = mp._friendly_trucks()
	# park them back at the FOB and put a crew in each
	var friends := battle.soldiers.filter(func(s): return s.team == SoldierBrain.FRIENDLY and s.alive())
	for i in trucks.size():
		var v: VehicleBrain = trucks[i]
		v.pos = v.home
		v.heading = 0.0
		v.speed = 0.0
		v.stop()
		for seat in 2:
			if v.seats[seat] == null:
				var s: SoldierBrain = friends.pop_back()
				s.vehicle = v
				s.vehicle_seat = seat
				v.seats[seat] = s
				s.enter_vehicle()
	mp._convoy_site = site
	mp._depart()
	var t := 0.0
	var out_at := -1.0
	var gap := INF
	while t < 300.0 and mp.convoy == "driving":
		for k in int(1.0 / DT):
			mp._keep_spacing()
			for v in trucks:
				var near: Array[AABB] = []
				for box in battle.all_obstacles:
					var c := box.get_center()
					if Vector2(c.x - v.pos.x, c.z - v.pos.z).length() < 150.0:
						near.append(box)
				v.update(DT, near, Callable(mp, "vehicle_ground"))
		t += 1.0
		if out_at < 0 and trucks.all(func(v): return not _in_base(Vector2(v.pos.x, v.pos.z))):
			out_at = t
		if trucks.all(func(v): return v.arrived()):
			break
		if t > 10.0 and not trucks[0].arrived():          # parked side by side at the end
			gap = minf(gap, trucks[0].pos.distance_to(trucks[1].pos))
		if int(t) % 20 == 0:
			print("  %s t=%3d  trucks at %s %s" % [site_name, t, str(trucks[0].pos.snapped(Vector3.ONE)), str(trucks[1].pos.snapped(Vector3.ONE))])
	var fails := 0
	fails += _check("%s: both trucks out of the base (at %d s)" % [site_name, out_at], out_at > 0)
	var far := 0.0
	for v in trucks:
		far = maxf(far, v.pos.distance_to(battle._site_pos[site]))
	fails += _check("%s: both arrived short of it in %d s (furthest %d m away)" % [site_name, t, far],
		trucks.all(func(v): return v.arrived()) and far < 320.0)
	fails += _check("%s: the trucks kept apart on the way (closest %.1f m)" % [site_name, gap], gap > 8.0)
	return fails


func _in_base(p: Vector2) -> bool:
	return p.x > -131.0 and p.x < 131.0 and p.y > -46.0 and p.y < 151.0


func _passes(pts: PackedVector2Array, p: Vector2, tol: float) -> bool:
	for j in pts.size() - 1:
		if Geometry2D.get_closest_point_to_segment(p, pts[j], pts[j + 1]).distance_to(p) < tol:
			return true
	return false


## True if a leg goes through the edge of the base anywhere but a gate.
func _crosses_wall(pts: PackedVector2Array) -> bool:
	var r := RoadRouter.from_layout()
	for j in pts.size() - 1:
		if r.crosses_wall(pts[j], pts[j + 1]):
			return true
	return false


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
