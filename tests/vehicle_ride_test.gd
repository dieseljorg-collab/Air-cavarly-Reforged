extends SceneTree
## Riding in ground vehicles on the Germany map: godot --headless --path . --script res://tests/vehicle_ride_test.gd
## 1. GET OUT ON FOOT is in the menu, refused in the air; on the ground the player stands beside the parked aircraft.
## 2. He gets into the Bradley beside him, drives it with the stick, is held by a wall, a river and a cliff.
## 3. On the gun: the barrel comes onto what he looks at, rounds hit, a missile kills a tank.
## 4. Riding on top: his own rifle; an AI driver takes him to a place by road; the squad climbs on and off.
## 5. Every kind of vehicle: every place has a view and he gets out again on his feet.
## 6. Knocked out under him he is thrown clear alive; back in the aircraft everything is as it was.

const DT := 1.0 / 30.0

var fails := 0
var heli: Helicopter
var battle: Battlefield
var md: MarineDirector
var controls: TouchControls
var pool: MotorPool


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run(seconds: float, until: Callable = Callable()) -> float:
	var t := 0.0
	while t < seconds:
		battle._physics_process(DT)
		pool._process(DT)
		if md.active:
			if md.cam:
				md.cam._process(DT)
			md.step(DT)
		t += DT
		if until.is_valid() and until.call():
			break
	return t


func _put(kind: String, at: Vector3, yaw := 0.0, team := SoldierBrain.FRIENDLY) -> VehicleBrain:
	at.y = battle.ground_y(at)
	var v := VehicleBrain.new(pool.vehicles.size(), team, kind, at, yaw)
	pool._add(v)
	return v


func _stand_by(v: VehicleBrain) -> void:
	md.marine.pos = v.pos + v.right() * (float(v.stat("width")) * 0.5 + 1.0)


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	MarineDirector.on = false
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	GameSettings.with_enemies = false
	seed(7)
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	md = world.get_node_or_null("Marine")
	controls = heli.controls
	pool = battle.motor_pool
	for n in [heli, battle, pool, pool.ground_fire, md, world.get_node_or_null("VehicleDrill"), world.get_node_or_null("AirDefense")]:
		if n:
			n.set_process(false)
			n.set_physics_process(false)

	# 1 -----------------------------------------------------------------------------------------
	_check("GET OUT ON FOOT in the menu", md != null and not controls.hidden_buttons.has("walk"))
	heli.fm.on_ground = false
	_check("refused in the air", md.walk() != "" and not md.active)
	heli.fm.on_ground = true
	controls.action.emit("walk")
	var m := md.marine
	_check("on foot beside the parked aircraft (%.1f m)" % md._cockpit_distance(), md.active and md.walking and m.alive() and m.on_ground() \
		and not heli.autopilot.is_valid() and md._cockpit_distance() < 4.0)
	m.move = Vector2(0, 1)
	var from := m.pos
	for i in 60:
		m.move = Vector2(0, 1)
		battle._physics_process(DT)
	m.move = Vector2.ZERO
	_check("he walks (%.1f m in 2 s)" % m.pos.distance_to(from), m.pos.distance_to(from) > 3.0)
	_check("the radio works on foot", md.radio_items().any(func(i: Array) -> bool: return i[0] == "call_vehicle"))

	# 2 -----------------------------------------------------------------------------------------
	var brad: VehicleBrain = null
	for v in pool.vehicles:
		if v.kind == "m2":
			brad = v
	_check("a Bradley at the airfield", brad != null and brad.drill)
	_stand_by(brad)
	_check("GET IN offered", md.ride.at_hand() == brad)
	var mag := m.mag
	_check("in", md.ride.enter(brad) and md.ride.post == "driver" and brad.driver() == m)
	_check("an AI gunner beside him", brad.gunner() != null and brad.gunner() != m)
	_check("the drill leaves it alone", not brad.drill and brad.player)
	# out on open ground, away from the line
	brad.pos = Vector3(-60, 0, -40)
	brad.pos.y = battle.ground_y(brad.pos)
	brad.heading = PI * 0.5
	from = brad.pos
	var top := 0.0
	brad.hand = Vector2(0, 1)
	for i in 40:
		_run(0.1)
		brad.hand = Vector2(0, 1)
		top = maxf(top, brad.speed)
	_check("it drives (%.0f m, %.0f km/h)" % [brad.pos.distance_to(from), top * 3.6], brad.pos.distance_to(from) > 12.0)
	_check("he goes with it", m.pos.distance_to(brad.pos) < 2.0)
	var yaw := brad.heading
	for i in 10:
		brad.hand = Vector2(1, 0)
		_run(0.1)
	_check("stick right turns it right on its tracks", wrapf(brad.heading - yaw, -PI, PI) < -0.3)
	brad.hand = Vector2(0, 0)
	_run(4.0)
	_check("stick let go: it stops", absf(brad.speed) < 0.1)
	# a wall across its way
	var f := brad.forward()
	var wall := AABB(brad.pos + f * 14.0 - Vector3(6, 1, 6), Vector3(12, 5, 12))
	battle.all_obstacles.append(wall)
	pool._refresh_near()
	from = brad.pos
	for i in 40:
		brad.hand = Vector2(0, 1)
		_run(0.1)
	_check("a building stops it (%.1f m)" % brad.pos.distance_to(from), not wall.has_point(brad.pos + Vector3.UP) and brad.pos.distance_to(from) < 14.0)
	battle.all_obstacles.erase(wall)
	pool._refresh_near()
	# by itself: the water and the slope, with a ground made for it
	var t := VehicleBrain.new(9999, SoldierBrain.FRIENDLY, "m113", Vector3(0, Terrain.WATER_LEVEL + 1.0, 0), 0.0)
	t.by_hand = true
	for i in 300:
		t.hand = Vector2(0, 1)
		t.update(DT, [], func(_x: float, z: float) -> float: return Terrain.WATER_LEVEL + 1.0 + minf(z, 0.0) * 0.1)
	_check("deep water holds it (%s at %.0f m)" % [t.held_up, t.pos.z], t.held_up == "water" and t.pos.z > -25.0)
	t = VehicleBrain.new(9999, SoldierBrain.FRIENDLY, "m113", Vector3(0, 500, 0), 0.0)
	t.by_hand = true
	for i in 300:
		t.hand = Vector2(0, 1)
		t.update(DT, [], func(_x: float, z: float) -> float: return 500.0 + maxf(-z - 20.0, 0.0) * 1.2)
	_check("a cliff holds it (%s at %.0f m)" % [t.held_up, t.pos.z], t.held_up == "slope" and t.pos.z > -24.0)
	t.hand = Vector2(0, -1)
	for i in 60:
		t.update(DT, [], func(_x: float, _z: float) -> float: return 500.0)
	_check("it backs away", t.speed < -2.0)

	# 3 -----------------------------------------------------------------------------------------
	brad.hand = Vector2.ZERO
	_run(2.0)
	brad.pos = _open_ground()
	_run(0.3)
	var range_at := brad.pos + Vector3(0, 0, -500)
	var prey := _put("btr70", range_at, 0.0, SoldierBrain.ENEMY)
	md.ride.next_post()
	_check("SEAT: on the gun, an AI drives", md.ride.post == "gunner" and brad.gunner() == m and brad.driver() != null)
	var r := md.ride
	var mark := [prey]
	var aim := func() -> void:
		var to: Vector3 = mark[0].pos + Vector3(0, 1.2, 0) - r._sight_from()
		r.look_yaw = atan2(-to.x, -to.z)
		r.look_pitch = atan2(to.y, Vector2(to.x, to.z).length())
	aim.call()
	var took := _run(6.0, func() -> bool: aim.call(); return r.laid() and r.aim_vehicle == prey)
	_check("the turret comes round onto the BTR (%.1f s, %.0f m)" % [took, r.range_m], took < 5.9)
	var hp := prey.health
	var had := r.rounds()
	for i in 60:
		aim.call()
		r.fire()
		_step_guns()
		_run(DT)
	_run(1.5)
	for i in 60:
		_step_guns()
	_check("25 mm rounds hit it (%d fired, health %.0f of %.0f)" % [had - r.rounds(), prey.health, hp], prey.health < hp and r.rounds() < had)
	var tank := _put("t72", brad.pos + Vector3(300, 0, -900), 0.0, SoldierBrain.ENEMY)
	mark[0] = tank
	for i in 200:
		aim.call()
		_run(DT)
	var left := r.missiles()
	hp = tank.health
	for k in 3:
		aim.call()
		r.fire_missile()
		_run(8.0, func() -> bool: aim.call(); return tank.destroyed)
		pool.ground_fire._ready_at.erase(brad.id)
		_run(0.2)
		if tank.destroyed or tank.health < hp * 0.6:
			break
	_check("a TOW strikes the T-72 (%d left, health %.0f of %.0f)" % [r.missiles(), tank.health, hp], r.missiles() < left and tank.health < hp * 0.6)

	# 4 -----------------------------------------------------------------------------------------
	r.next_post()
	_check("SEAT: riding on top, seen there", r.post == "rider" and brad.perch.has(m.vehicle_seat) and m.vehicle_seat >= 2)
	_check("he has his rifle and its magazine (%d)" % m.mag, m.mag == mag)
	var man := battle.enlist(SoldierBrain.ENEMY, "rifleman", brad.pos + brad.right() * 60.0, "target")
	man.pos.y = battle.ground_y(man.pos)
	var to := man.pos - brad.pos
	r.look_yaw = wrapf(atan2(-to.x, -to.z) - brad.heading, -PI, PI)
	if not RideSpots.under_cover(brad):
		_check("a clear shot from the deck", r._clear_shot())
	var shots := m.shots
	for i in 90:
		m.trigger = true
		battle._physics_process(DT)
		md.cam._process(0.0)
		md.step(DT)
		m.trigger = true
	m.trigger = false
	_check("he shoots from up there (%d shots)" % (m.shots - shots), m.shots > shots)
	battle.dismiss(man)
	battle.request_drop()
	var sq := battle.local_squad()
	for s in battle.soldiers:
		if s != m and battle._in_squad(s, sq) and s.state == SoldierBrain.State.RIDING and r._squad_near(brad.pos).size() < 3:
			battle._seat_of.erase(s.id)
			s.leave_vehicle(pool._ground_at(brad.pos - brad.forward() * 9.0 + brad.right() * randf_range(-3, 3)))
	_check("the squad can get on", r.squad_can_mount())
	var n := r.squad_mount()
	_run(25.0, func() -> bool: return r.squad_aboard() >= n)
	_check("%d of %d of the squad on top" % [r.squad_aboard(), n], n > 0 and r.squad_aboard() == n)
	var places := r.places()
	_check("places to send the driver (%d)" % places.size(), places.size() >= 3)
	var ms := Time.get_ticks_msec()
	var land := CombatMath.ground as Terrain
	var far: Array = places[mini(2, places.size() - 1)]
	var way := RideRoads.route(land.germany, Vector2(brad.pos.x, brad.pos.z), Vector2(far[1].x, far[1].z))
	ms = Time.get_ticks_msec() - ms
	var length := 0.0
	for i in way.size() - 1:
		length += way[i].distance_to(way[i + 1])
	_check("by road to %s: %.1f km in %d points, planned in %d ms" % [far[0], length / 1000.0, way.size(), ms], way.size() > 10 and length < brad.pos.distance_to(far[1]) * 2.5)
	from = brad.pos
	r.drive_to(far[1], far[0])
	r.take_plans(true)
	_run(60.0)
	_check("the driver is on his way (%.0f m in a minute, %s)" % [brad.pos.distance_to(from), r.order], brad.pos.distance_to(from) > 150.0)
	r.halt()
	_run(6.0)
	_check("and stops when told", absf(brad.speed) < 0.2)
	r.drive_to(Vector3(20400, 0, -20300), "FAR")
	r.take_plans(true)
	_check("a long way in stages (%d points)" % brad._route.size(), r._far.has(brad.id) and brad._route.size() > 10 and r.under_way(brad))
	r.halt()
	_run(3.0)
	_check("the squad came along", r.squad_aboard() == n)
	_check("out again", r.leave() and not r.riding() and m.on_ground() and m.pos.distance_to(brad.pos) < 8.0)
	_check("the squad got off too", brad.perch.is_empty())
	_check("his magazine is his own", m.mag <= m.mag_size())

	# 5 -----------------------------------------------------------------------------------------
	var spot := Vector3(-60, 0, -40)
	for kind: String in VehicleBrain.KINDS:
		if kind == "m1a1":
			continue
		var v := _put(kind, spot)
		if not RideSpots.can_ride(v):
			_check("%s: nothing to ride" % kind, v.is_static())
			v.pos = Vector3(0, -500, 0)
			v.slung = true
			continue
		_stand_by(v)
		var ok := r.enter(v)
		var seen := []
		for k in RideSpots.posts(v).size():
			seen.append(r.post)
			for out: bool in [false, true]:
				r.outside = out
				_run(0.1)
				var view: VehicleView = pool.views.get(v.id)
				if view and view._open:
					ok = ok and view._open.visible == (not out and RideSpots.opened(v, r.post))
				ok = ok and md.cam.global_position.is_finite() and md.cam.global_position.distance_to(v.pos) < 25.0 and md.ui._top_items().size() > 1
			ok = ok and v.seats[m.vehicle_seat] == m and v.occupants().count(m) == 1
			r.next_post()
		ok = ok and r.leave() and m.on_ground() and v.occupants().count(m) == 0
		var gone: VehicleView = pool.views.get(v.id)
		ok = ok and (gone == null or gone._open == null or not gone._open.visible)
		_check("%s: %s" % [kind, ", ".join(seen)], ok)
		pool.put_away(v)

	# 6 -----------------------------------------------------------------------------------------
	var b := _put("m113", spot)
	_stand_by(b)
	m.heal()
	r.enter(b, "rider")
	_run(0.5)
	b.health = 1.0
	pool._hurt(b, 500.0, true)
	_run(0.2)
	_check("knocked out: thrown clear, alive (health %.0f, state %d)" % [m.health, m.state], not r.riding() and m.alive() and m.vehicle == null and m.health < 95.0)
	m.heal()
	m.state = SoldierBrain.State.GUARD
	# called to him
	_run(1.0)
	r.call_vehicle()
	r.take_plans(true)
	_check("a vehicle answers the radio (%s)" % (r.called.display_name() if r.called else "none"), r.called != null)
	if r.called:
		var c := r.called
		_run(150.0, func() -> bool: return r.called == null)
		_check("and comes (%.0f m away)" % VehicleRide._gap(c, m.pos), VehicleRide._gap(c, m.pos) < 16.0 and not c.destroyed)
	m.pos = md._cockpit_door()
	md.board_marine()
	_check("in the pilot's seat again", not md.active and not controls.on_foot and heli.is_landed())
	_check("the vehicles are what they were", brad.drill and not brad.player and r._hired.is_empty() and brad.gunner() == null)
	controls.action.emit("marine")
	_check("PLAY AS MARINE still works after it", md.active and md.aboard() and not md.walking)
	md.release()
	controls.action.emit("walk")
	_check("and on foot again after that", md.walking and m.on_ground() and md.marine == m)
	heli.fm.crashed = true
	controls.crash_dialog = {"title": "CRASHED"}
	md.step(DT)
	_check("the parked aircraft lost: he fights on, no crash panel", md.active and controls.crash_dialog.is_empty())
	md.radio("pilot")
	_check("a new one waits at the base", not md.active and not heli.fm.crashed and heli.is_landed())
	print("%d failed" % fails)
	quit(1 if fails else 0)


## Somewhere with 900 m of clear view to the north.
func _open_ground() -> Vector3:
	for k in 400:
		var p := Vector3(randf_range(-6000, 6000), 0, randf_range(-6000, 6000))
		p.y = battle.ground_y(p)
		var ok := md.obstacle_index.near(p, 30.0).is_empty() and p.y > Terrain.WATER_LEVEL + 3.0
		for to: Vector3 in [Vector3(0, 0, -500), Vector3(300, 0, -900)]:
			var q := p + to
			q.y = battle.ground_y(q) + 1.2
			ok = ok and CombatMath.ground.clear_line(p + Vector3.UP * 2.6, q)
		if ok:
			return p
	return Vector3.ZERO


func _step_guns() -> void:
	md.ride._guns._physics_process(DT)
