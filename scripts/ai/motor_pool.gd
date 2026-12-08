class_name MotorPool
extends Node3D
## Ground vehicles and the infantry that use them.
##
## Friendly: two gun trucks wait at the FOB. When the squad is on the ground with nothing to do
## and the nearest enemy position is too far to walk (MOUNT_DISTANCE), they walk to any truck within
## reach, mount up (driver, gunner on the roof gun, passengers) and drive to a point short of it.
## They dismount when they get there or as soon as they make contact; the gunners stay on the
## guns and give covering fire, and the trucks wait there for the next move.
##
## Vehicles drive on routes from RoadRouter: friendly trucks leave the FOB through a gate and
## follow the roads where that is quicker, then go cross-country for the last stretch.
##
## Enemy: technicals (pickups with a machine gun in the bed) sit at the villages with a gunner and
## a driver from the garrison. When the squad attacks another enemy position within QRF_RANGE, the
## technical drives over as a quick reaction force; its driver jumps out and the gun keeps firing.
##
## Vehicles take hits from the door guns and rifles (trucks are armoured, technicals are not) and
## from RPG and other blasts. A destroyed vehicle is a wreck that blocks sight and movement, and the
## people inside may be killed or wounded.

const MOUNT_DISTANCE := 300.0        # further than this and the squad drives
const MOUNT_REACH := 250.0           # trucks this close to the squad leader get used
const MAX_DRIVE := 2500.0            # enemy positions further than this are not driven to
const MOUNT_TIMEOUT := 60.0
const DISMOUNT_SHORT := 220.0        # stop this far short of the enemy position
const CONTACT_STOP := 260.0          # friendly contact this close to a truck: stop and get out
const QRF_RANGE := 1300.0
const QRF_SHORT := 90.0
const CONVOY_GAP := 20.0           # metres between trucks on the move
const FRIENDLY_TRUCKS := [Vector3(30, 0, 14), Vector3(30, 0, 24)]

var bf: Battlefield
## Co-op client: vehicles come from the host (mirror_vehicle); nothing drives here.
var mirror := false
var vehicles: Array[VehicleBrain] = []
var views := {}                      # vehicle id -> VehicleView

var convoy := "parked"               # parked, mounting, driving, deployed
var _convoy_site := -1
## The squad riding the trucks (co-op: any pilot's); squad 0 until one mounts.
var convoy_squad: Squad
var _mount_t := 0.0
var _qrf := {}                       # technical id -> {"state": "waiting"|"driving"|"done", "site": int}
var _near := {}                      # vehicle id -> obstacles near it
var _near_t := 0.0
var _rng := RandomNumberGenerator.new()
var router: RoadRouter


func setup(p_bf: Battlefield) -> void:
	bf = p_bf
	if mirror:
		return
	_rng.seed = 4242
	router = RoadRouter.from_layout()
	for p in FRIENDLY_TRUCKS:
		var at: Vector3 = p
		at.y = bf.ground_y(at)
		_add(VehicleBrain.new(vehicles.size(), SoldierBrain.FRIENDLY, "gun_truck", at, 0.0))
	for i in range(1, bf._site_pos.size()):
		var st: Dictionary = bf.sites[i - 1]
		if st.get("kind", "") == "village" or st.get("technical", false):
			_spawn_technical(i)
	_refresh_near()


func _add(v: VehicleBrain) -> void:
	vehicles.append(v)
	var view := VehicleView.new(v)
	add_child(view)
	views[v.id] = view


## A technical parked at site `index`, manned by two of its fighters.
func _spawn_technical(index: int) -> void:
	var c: Vector3 = bf._site_pos[index]
	var to_base := Vector3(-c.x, 0, -c.z).normalized()
	var at := c + to_base * 18.0 + Vector3(to_base.z, 0, -to_base.x) * 6.0
	at = CombatMath.push_out(at, bf.all_obstacles, 2.5)
	at = CombatMath.push_out(at, bf.all_obstacles, 2.5)
	at.y = bf.ground_y(at)
	var v := VehicleBrain.new(vehicles.size(), SoldierBrain.ENEMY, "technical", at, atan2(-to_base.x, -to_base.z))
	var crew := bf.soldiers.filter(func(s): return s.team == SoldierBrain.ENEMY and bf._site_of.get(s.id, -1) == index and s.role != "sniper" and s.role != "rpg")
	if crew.size() < 2:
		return
	_add(v)
	for k in 2:
		var s: SoldierBrain = crew[k]
		var seat := VehicleBrain.GUNNER if k == 0 else VehicleBrain.DRIVER
		s.vehicle = v
		s.vehicle_seat = seat
		v.seats[seat] = s
		s.enter_vehicle()
	_qrf[v.id] = {"state": "waiting", "site": -1, "home_site": index}


# --- queries for the battlefield ---------------------------------------------------------
## Gunners of the other team, which soldiers can see and shoot at.
func gunners_against(team: int) -> Array:
	var out := []
	for v in vehicles:
		if v.team != team and not v.destroyed and v.gunner() and v.gunner().is_vehicle_gunner():
			out.append(v.gunner())
	return out


## One step of a door-gun round: hits a vehicle's box. True if it hit.
func bullet_step(a: Vector3, b: Vector3) -> bool:
	for v in vehicles:
		if _segment_hits_vehicle(v, a, b):
			if not mirror:
				_hurt(v, _rng.randf_range(45.0, 70.0), false)
			return true
	return false


## Co-op client: create or update vehicle `d.id` from the host (see NetProto.read_vehicles).
func mirror_vehicle(d: Dictionary) -> void:
	var id: int = d["id"]
	var v: VehicleBrain
	if views.has(id):
		v = (views[id] as VehicleView).v
	else:
		v = VehicleBrain.new(id, d["team"], d["kind"], d["pos"], d["heading"])
		_add(v)
	var to: Vector3 = d["pos"]
	v.pos = to if v.pos.distance_to(to) > 15.0 else v.pos.lerp(to, 0.5)
	v.heading = d["heading"]
	v.speed = d["speed"]
	v.destroyed = d["destroyed"]


## A blast at `at` (RPG, rocket): damages vehicles close to it.
func blast(at: Vector3, radius: float, damage: float) -> void:
	for v in vehicles:
		if v.destroyed:
			continue
		var d := maxf(0.0, v.pos.distance_to(at) - float(v.stat("length")) * 0.4)
		if d < radius:
			_hurt(v, damage * 1.6 * (1.0 - d / radius), true)


## A rifle or machine-gun round aimed at a vehicle's gunner that missed may still hit the vehicle.
func stray_round(target: SoldierBrain, damage: float) -> void:
	if target.vehicle and _rng.randf() < 0.5:
		_hurt(target.vehicle, damage, false)


func _segment_hits_vehicle(v: VehicleBrain, a: Vector3, b: Vector3) -> bool:
	if v.destroyed:
		return false
	# into the vehicle's frame, where it is an axis-aligned box
	var inv := Basis(Vector3.UP, v.heading).inverse()
	var la := inv * (a - v.pos)
	var lb := inv * (b - v.pos)
	var size := Vector3(float(v.stat("width")), float(v.stat("height")), float(v.stat("length")))
	var box := AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size)
	return CombatMath.segment_hits_box(la, lb, box)


func _hurt(v: VehicleBrain, amount: float, is_blast: bool) -> void:
	if v.take_damage(amount, is_blast):
		_destroyed(v)


func _destroyed(v: VehicleBrain) -> void:
	bf._say("%s DESTROYED" % ("GUN TRUCK" if v.team == SoldierBrain.FRIENDLY else "ENEMY TECHNICAL"), 2.5)
	bf._spawn_blast(v.pos + Vector3(0, 1, 0))
	for seat in v.seats.size():
		var s: SoldierBrain = v.seats[seat]
		if s == null:
			continue
		v.seats[seat] = null
		if s.state != SoldierBrain.State.IN_VEHICLE:
			continue
		var at := _ground_at(v.door_point(seat))
		s.leave_vehicle(at)
		var roll := _rng.randf()
		if roll < 0.35:
			s.on_shot_at(v.pos, true, 999.0)       # killed
		elif roll < 0.7:
			s.health = 1.0
			s.on_shot_at(v.pos, true, 50.0)        # likely wounded
	# the wreck blocks sight and movement from now on
	var size := Vector3(float(v.stat("width")), float(v.stat("height")) * 0.7, float(v.stat("length")))
	var ext := (Basis(Vector3.UP, v.heading) * Vector3(size.x, 0, size.z)).abs()
	var box := AABB(Vector3(v.pos.x - ext.x * 0.5, v.pos.y, v.pos.z - ext.z * 0.5), Vector3(ext.x, size.y, ext.z))
	bf.all_obstacles.append(box)
	bf.obstacles.append(box)


func _ground_at(p: Vector3) -> Vector3:
	p = CombatMath.push_out(p, bf.obstacles, 0.4)
	p.y = bf.ground_y(p)
	return p


func vehicle_ground(x: float, z: float) -> float:
	return CombatMath.ground_y(x, z)


# --- every physics frame -------------------------------------------------------------------
func update(dt: float) -> void:
	_near_t -= dt
	if _near_t <= 0.0:
		_near_t = 1.0
		_refresh_near()
	_seat_people()
	_update_convoy(dt)
	_update_qrf()
	_keep_spacing()
	var ground := Callable(self, "vehicle_ground")
	for v in vehicles:
		var near: Array[AABB] = _near.get(v.id, [] as Array[AABB])
		v.update(dt, near, ground)
	_seat_people()


## Trucks on the move keep CONVOY_GAP behind the one ahead instead of driving on top of it.
func _keep_spacing() -> void:
	var trucks := _friendly_trucks()
	for i in trucks.size():
		var v: VehicleBrain = trucks[i]
		v.speed_cap = INF
		if convoy != "driving":
			continue
		for k in i:
			var lead: VehicleBrain = trucks[k]
			if lead.destroyed or lead.arrived():
				continue
			var to := Vector3(lead.pos.x - v.pos.x, 0, lead.pos.z - v.pos.z)
			if to.length() < CONVOY_GAP and to.dot(v.forward()) > 0.0:
				v.speed_cap = minf(v.speed_cap, maxf(lead.speed, 0.0) * to.length() / CONVOY_GAP)


func _refresh_near() -> void:
	for v in vehicles:
		var near: Array[AABB] = []
		for box in bf.all_obstacles:
			var c := box.get_center()
			if Vector2(c.x - v.pos.x, c.z - v.pos.z).length() < 150.0:
				near.append(box)
		_near[v.id] = near


## Keep occupants on their seats, take the hit or killed ones out, and seat those who reached
## their door.
func _seat_people() -> void:
	for v in vehicles:
		for seat in v.seats.size():
			var s: SoldierBrain = v.seats[seat]
			if s == null:
				continue
			if s.state == SoldierBrain.State.IN_VEHICLE:
				s.pos = v.seat_point(seat)
				if seat != VehicleBrain.GUNNER:
					s.facing = v.heading
			elif s.state == SoldierBrain.State.MOUNT:
				if s.pos.distance_to(v.door_point(seat)) < 1.6 and not v.destroyed:
					s.enter_vehicle()
					s.pos = v.seat_point(seat)
			elif s.state == SoldierBrain.State.WOUNDED or s.state == SoldierBrain.State.DEAD:
				# hit up on the gun or on the way in: falls off beside the vehicle
				if s.vehicle == v:
					s.pos = _ground_at(v.door_point(seat))
					s.vehicle = null
					s.vehicle_seat = -1
				v.seats[seat] = null
			else:
				v.seats[seat] = null            # gave up getting in
				if s.vehicle == v:
					s.vehicle = null
					s.vehicle_seat = -1


# --- friendly convoy ----------------------------------------------------------------------
func _update_convoy(dt: float) -> void:
	var f := SoldierBrain.FRIENDLY
	match convoy:
		"parked", "deployed":
			if not bf.contacts(f).is_empty():
				return
			# the first squad (co-op: any pilot's) standing by the trucks, far from the fight
			for sq: Squad in bf.squads.values():
				if sq.order != "regroup" or sq.regroup_time < 4.0:
					continue
				var lead := bf.leader_of(sq)
				if lead == null:
					continue
				var site: int = bf._nearest_site_with_enemies(lead.pos)
				if site < 0 or lead.pos.distance_to(bf._site_pos[site]) < MOUNT_DISTANCE \
						or lead.pos.distance_to(bf._site_pos[site]) > MAX_DRIVE:
					continue
				var trucks := _trucks_near(lead.pos)
				if trucks.is_empty():
					continue
				convoy_squad = sq
				if _assign_seats(trucks) == 0:
					continue
				convoy = "mounting"
				_convoy_site = site
				_mount_t = 0.0
				bf._say("MOUNT UP: TRUCKS TO %s" % bf._site_names[site].to_upper(), 3.0, sq)
				return
		"mounting":
			_mount_t += dt
			if not bf.contacts(f).is_empty():
				# contact while getting in: forget the trucks and fight
				for v in _friendly_trucks():
					for seat in v.seats.size():
						var s: SoldierBrain = v.seats[seat]
						if s and s.state == SoldierBrain.State.MOUNT:
							v.seats[seat] = null
							s.vehicle = null
							s.vehicle_seat = -1
							s.state = SoldierBrain.State.REGROUP
				convoy = "deployed"
				_dismount_all("CONTACT: DISMOUNT")
				return
			var waiting := 0
			for v in _friendly_trucks():
				for s in v.occupants():
					if s.state == SoldierBrain.State.MOUNT:
						waiting += 1
			if waiting == 0 or _mount_t > MOUNT_TIMEOUT:
				_depart()
		"driving":
			var stop := false
			var all_there := true
			for v in _friendly_trucks():
				if not v.arrived():
					all_there = false
				if v.health < float(v.stat("health")) * 0.85:
					stop = true
				if v.gunner() and v.gunner().target:
					stop = true
				for k in bf.contacts(f):
					var p: Vector3 = bf.contacts(f)[k]
					if p.distance_to(v.pos) < CONTACT_STOP:
						stop = true
			var moving := _friendly_trucks().filter(func(v): return not v.destroyed and v.can_drive())
			if moving.is_empty():
				stop = true
			if stop or all_there:
				for v in _friendly_trucks():
					v.stop()
				if _friendly_trucks().all(func(v): return absf(v.speed) < 0.5):
					convoy = "deployed"
					_dismount_all("CONTACT: DISMOUNT" if stop and not all_there else "DISMOUNT")


func _squad() -> Squad:
	if convoy_squad == null or not bf.squads.values().has(convoy_squad):
		convoy_squad = bf.local_squad()
	return convoy_squad


func _friendly_trucks() -> Array:
	return vehicles.filter(func(v): return v.team == SoldierBrain.FRIENDLY and v.kind == "gun_truck")


func _trucks_near(p: Vector3) -> Array:
	return _friendly_trucks().filter(func(v): return not v.destroyed and v.pos.distance_to(p) < MOUNT_REACH)


## Everyone fit on the ground gets a seat: gunners first (machine gunners if we have them).
func _assign_seats(trucks: Array) -> int:
	var sq := _squad()
	var people := bf.soldiers.filter(func(s): return bf._in_squad(s, sq) and s.alive() and s.on_ground() and not s.holds_post \
		and s.state != SoldierBrain.State.BOARD and s.state != SoldierBrain.State.TREAT)
	people.sort_custom(func(a, b): return (a.role == "machine_gunner") and not (b.role == "machine_gunner"))
	var n := 0
	for v in trucks:
		var order := [VehicleBrain.GUNNER, VehicleBrain.DRIVER]
		for k in range(2, v.seats.size()):
			order.append(k)
		for seat in order:
			if v.seats[seat] != null:
				continue
			if people.is_empty():
				break
			var s: SoldierBrain = people.pop_front()
			bf.release_cover(s)
			v.seats[seat] = s
			s.start_mount(v, seat)
			n += 1
	return n


func _depart() -> void:
	var trucks := _friendly_trucks().filter(func(v): return not v.destroyed and v.can_drive())
	if trucks.is_empty():
		convoy = "deployed"
		_dismount_all("")
		return
	var site_pos: Vector3 = bf._site_pos[_convoy_site]
	var start: Vector3 = trucks[0].pos
	var dir := Vector3(start.x - site_pos.x, 0, start.z - site_pos.z).normalized()
	var side := Vector3(dir.z, 0, -dir.x)
	var short := minf(DISMOUNT_SHORT, maxf(start.distance_to(site_pos) - 40.0, 0.0))
	for i in trucks.size():
		var v: VehicleBrain = trucks[i]
		var dest := site_pos + dir * short + side * (i * 10.0 - (trucks.size() - 1) * 5.0)
		dest.y = bf.ground_y(dest)
		_drive(v, dest)
	convoy = "driving"
	bf._say("TRUCKS ROLLING TO %s" % bf._site_names[_convoy_site].to_upper(), 2.5, _squad())


## Send `v` to `dest` along a route: through a gate if it has to leave or enter the base, and
## along the roads where they help.
func _drive(v: VehicleBrain, dest: Vector3) -> void:
	var pts: Array[Vector3] = []
	for p in router.route(Vector2(v.pos.x, v.pos.z), Vector2(dest.x, dest.z)):
		pts.append(Vector3(p.x, bf.ground_y(Vector3(p.x, 0, p.y)), p.y))
	pts[pts.size() - 1] = dest
	v.drive_route(pts)


## Everyone but the gunners gets out; the squad regroups beside the trucks and moves on.
func _dismount_all(msg: String) -> void:
	var stop_at := Vector3.ZERO
	var n := 0
	for v in _friendly_trucks():
		for seat in v.seats.size():
			var s: SoldierBrain = v.seats[seat]
			if s == null or seat == VehicleBrain.GUNNER or s.state != SoldierBrain.State.IN_VEHICLE:
				continue
			v.seats[seat] = null
			s.leave_vehicle(_ground_at(v.door_point(seat)))
			stop_at += s.pos
			n += 1
	if n > 0:
		bf.move_squad_to(stop_at / n, _squad())
		if msg != "":
			bf._say(msg, 2.0, _squad())


# --- enemy quick reaction force ---------------------------------------------------------
func _update_qrf() -> void:
	var known: Dictionary = bf.contacts(SoldierBrain.ENEMY)     # friendlies the enemy knows about
	for v in vehicles:
		if not _qrf.has(v.id) or v.destroyed:
			continue
		var q: Dictionary = _qrf[v.id]
		match q["state"]:
			"waiting":
				if not v.can_drive():
					continue
				# a fight at another position in reach, and none at home
				var home: Vector3 = bf._site_pos[q["home_site"]]
				var fight := -1
				for k in known:
					var p: Vector3 = known[k]
					if p.distance_to(home) < 300.0:
						fight = -1
						break
					for i in bf._site_pos.size():
						if i != q["home_site"] and p.distance_to(bf._site_pos[i]) < 300.0 \
								and bf._site_pos[i].distance_to(home) < QRF_RANGE and bf._enemies_left(i) > 0:
							fight = i
				if fight >= 0:
					var target: Vector3 = bf._site_pos[fight]
					var dir := Vector3(v.pos.x - target.x, 0, v.pos.z - target.z).normalized()
					var dest := target + dir * QRF_SHORT
					dest.y = bf.ground_y(dest)
					_drive(v, dest)
					q["state"] = "driving"
					q["site"] = fight
					bf._say("ENEMY TECHNICAL MOVING TO %s" % bf._site_names[fight].to_upper(), 3.0)
			"driving":
				if v.arrived() or not v.can_drive():
					q["state"] = "done"
					var d := v.driver()
					if d and d.state == SoldierBrain.State.IN_VEHICLE:
						v.seats[VehicleBrain.DRIVER] = null
						d.leave_vehicle(_ground_at(v.door_point(VehicleBrain.DRIVER)))


# --- drawing --------------------------------------------------------------------------------
func _process(dt: float) -> void:
	if mirror:
		# carry on at the last reported speed between the host's snapshots
		for v in vehicles:
			if not v.destroyed and absf(v.speed) > 0.05:
				v.pos += v.forward() * v.speed * dt
				v.pos.y = vehicle_ground(v.pos.x, v.pos.z)
	for v in vehicles:
		(views[v.id] as VehicleView).sync(dt)
		for seat in v.seats.size():
			var s: SoldierBrain = v.seats[seat]
			if s and bf.nodes.has(s.id):
				# passengers and drivers are inside; the gunner stands up in the hatch / bed
				(bf.nodes[s.id] as Node3D).visible = seat == VehicleBrain.GUNNER or s.state != SoldierBrain.State.IN_VEHICLE
	for s in bf.soldiers:
		if s.vehicle == null and bf.nodes.has(s.id) and s.state != SoldierBrain.State.RIDING:
			(bf.nodes[s.id] as Node3D).visible = true


func status_line() -> String:
	match convoy:
		"mounting":
			return "TRUCKS  mounting up for %s" % bf._site_names[_convoy_site]
		"driving":
			var v: VehicleBrain = _friendly_trucks()[0]
			return "TRUCKS  driving to %s, %d m to go" % [bf._site_names[_convoy_site], int(v.pos.distance_to(bf._site_pos[_convoy_site]))]
	return ""
