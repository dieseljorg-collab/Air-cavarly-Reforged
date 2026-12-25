class_name MotorPool
extends Node3D
## Ground vehicles and the infantry that use them.
##
## Friendly: an M-ATV and two M1151 Humvees wait at the FOB's truck park. When the squad is on the ground with nothing to do
## and the nearest enemy position is too far to walk (MOUNT_DISTANCE), they walk to any truck within
## reach, mount up (driver, gunner on the roof gun, passengers) and drive to a point short of it.
## They dismount when they get there or as soon as they make contact; the gunners stay on the
## guns and give covering fire, and the trucks wait there for the next move.
##
## Vehicles drive on routes from RoadRouter: friendly trucks leave the FOB through a gate and
## follow the roads where that is quicker, then go cross-country for the last stretch.
##
## Enemy: technicals (pickups with a DShK in the bed) sit at the villages with a gunner and a
## driver from the garrison. Some positions also keep light armour (ARMOUR_AT): a BRDM-2 scout car
## or a BTR-70 with its own crew, the BTR with a section of riflemen in the back; a site's "armour"
## key can also name any other kind: a T-72, T-80BV, BMP-2, Ural truck, or one that never drives off
## (a Shilka, a Scud or Grad launcher, a D-30 howitzer). When the squad
## attacks another enemy position within QRF_RANGE, they drive over as a quick reaction force: the
## technical's driver jumps out and the gun keeps firing; the BTR drops its section and both
## armoured cars stay buttoned up with the KPVT firing.
##
## Vehicles take hits from the door guns and rifles through the armour model in
## VehicleBrain.take_round (rifles bounce off the BTR, a .50 goes through a Humvee door, anything
## goes through a pickup) and from RPG and other blasts. A destroyed vehicle is a wreck that blocks sight and movement, and the
## people inside may be killed or wounded.

const MOUNT_DISTANCE := 300.0        # further than this and the squad drives
const MOUNT_REACH := 250.0           # trucks this close to the squad leader get used
const MAX_DRIVE := 2500.0            # enemy positions further than this are not driven to
const MOUNT_TIMEOUT := 60.0
const DISMOUNT_SHORT := 220.0        # stop this far short of the enemy position
const VEHICLE_REACH := 8.0           # m: no vehicle reaches further than this from its pos (half a Scud launcher diagonal + height)
const CONTACT_STOP := 260.0          # friendly contact this close to a truck: stop and get out
const QRF_RANGE := 1300.0
const QRF_SHORT := 90.0
const DIRECT_HIT := 2.5             # blast damage multiplier for a burst on the vehicle itself
const CONVOY_GAP := 20.0           # metres between trucks on the move
const FRIENDLY_TRUCKS := [["matv", Vector3(30, 0, 14)], ["gun_truck", Vector3(30, 0, 24)], ["gun_truck", Vector3(30, 0, 34)]]
## Light armour kept at enemy positions, by name (a site's own "armour" key wins).
const ARMOUR_AT := {"Kotal": "btr70", "Hill 412": "brdm2"}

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
## The vehicle whose own rounds (or sight) are being traced now: they don't strike it.
var firing: VehicleBrain = null
var router: RoadRouter
var _wreck_box := {}                 # vehicle id -> the box its wreck blocks
var ground_fire: GroundFire          # howitzers, rocket launchers and anti-tank missiles (null: co-op client)


func setup(p_bf: Battlefield) -> void:
	bf = p_bf
	if mirror:
		return
	_rng.seed = 4242
	router = RoadRouter.from_layout()
	ground_fire = GroundFire.new(self)
	add_child(ground_fire)
	for t in bf.friendly_vehicles:
		var at: Vector3 = t[1]
		at.y = bf.ground_y(at)
		_add(VehicleBrain.new(vehicles.size(), SoldierBrain.FRIENDLY, t[0], at, float(t[2]) if t.size() > 2 else 0.0))
	for i in range(1, bf._site_pos.size()):
		var st: Dictionary = bf.sites[i - 1]
		if bf.captured.has(i):
			continue      # campaign: a coalition position
		if st.get("kind", "") == "village" or st.get("technical", false):
			_spawn_technical(i)
		# "armour": one kind, or a list of them
		var armour: Variant = "" if st.get("no_armour", false) else st.get("armour", ARMOUR_AT.get(st.get("name", ""), ""))
		var kinds: Array = armour if armour is Array else ([armour] if armour != "" else [])
		if not bf.air_defence:
			kinds = kinds.filter(func(kind: String) -> bool: return kind != "zsu234")
		for k in kinds.size():
			_spawn_armour(i, kinds[k], k)
		if bf.air_defence:
			for k in int(st.get("zu23", 0)):
				_spawn_zu23(i, k)
	_refresh_near()


func _add(v: VehicleBrain) -> void:
	vehicles.append(v)
	var view: VehicleView = TankView.new(v) if v is TankBrain else VehicleView.new(v)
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


## A BRDM-2, BTR-70, T-72, Shilka or Scud launcher parked at site `index` with a crew of its own (and the
## BTR's section); the `k`-th one there.
func _spawn_armour(index: int, kind: String, k := 0) -> void:
	var c: Vector3 = bf._site_pos[index]
	var to_base := Vector3(-c.x, 0, -c.z).normalized()
	# the first one toward our base, the others round the position from there
	var off := (to_base * 26.0 - Vector3(to_base.z, 0, -to_base.x) * 8.0).rotated(Vector3.UP, k * 1.25)
	var room := maxf(4.0, float(VehicleBrain.KINDS[kind]["length"]) * 0.5)
	var at := c + off
	at = CombatMath.push_out(at, bf.all_obstacles, room)
	at = CombatMath.push_out(at, bf.all_obstacles, room)
	var facing := atan2(-to_base.x, -to_base.z)
	if not _parks_clear(kind, at, facing):       # a town street too narrow for it: look further out
		for try in 60:
			var p := c + off.rotated(Vector3.UP, try * 0.7) * (1.0 + try * 0.06)
			if _parks_clear(kind, p, facing):
				at = p
				break
	at.y = bf.ground_y(at)
	if bf._too_close_to_base(at):
		return
	var v := VehicleBrain.new(vehicles.size(), SoldierBrain.ENEMY, kind, at, facing)
	_add(v)
	var roles := ["rifleman", "machine_gunner"]           # driver, gunner
	if not v.armed():
		roles = ["rifleman", "rifleman"]
	roles.append_array(VehicleBrain.KINDS[kind].get("section", []))
	var site_name: String = bf._site_names[index] if index < bf._site_names.size() else "Armour"
	for i in roles.size():
		var b := SoldierBrain.new(bf.soldiers.size(), SoldierBrain.ENEMY, at)
		b.callsign = "%s %s %d" % [site_name, v.display_name(), i + 1]
		b.set_role(roles[i])
		b.slot = 20 + k * 10 + i
		bf.group_of[b.id] = "enemy"
		b.state = SoldierBrain.State.GUARD
		b.guard_facing = v.heading
		b.facing = v.heading
		bf._site_of[b.id] = index
		bf._add(b)
		var seat := VehicleBrain.DRIVER if i == 0 else (VehicleBrain.GUNNER if i == 1 else i)
		b.vehicle = v
		b.vehicle_seat = seat
		v.seats[seat] = b
		b.enter_vehicle()
		b.pos = v.seat_point(seat)
	if (v.armed() or VehicleBrain.KINDS[kind].has("section")) and not bool(VehicleBrain.KINDS[kind].get("stays", false)):      # a Scud launcher or a Shilka stays put
		_qrf[v.id] = {"state": "waiting", "site": -1, "home_site": index}


## Is there room to park a `kind` at `at`: no wall along its length and no other vehicle?
func _parks_clear(kind: String, at: Vector3, facing: float) -> bool:
	var length := float(VehicleBrain.KINDS[kind]["length"])
	var half := float(VehicleBrain.KINDS[kind]["width"]) * 0.5
	for v in vehicles:
		if Vector2(v.pos.x - at.x, v.pos.z - at.z).length() < (length + float(v.stat("length"))) * 0.5 + 2.0:
			return false
	var ahead := Vector2(sin(facing), cos(facing)) * length * 0.25
	var middle := Vector2(at.x, at.z)
	for box: AABB in bf.all_obstacles:
		if absf(box.get_center().x - at.x) > 60.0 or absf(box.get_center().z - at.z) > 60.0:
			continue
		var r := Rect2(box.position.x, box.position.z, box.size.x, box.size.z).grow(half + 0.3)
		for k in 5:
			if r.has_point(middle + ahead * (k - 2)):
				return false
	return true


## A ZU-23-2 dug in at site `index` (the `k`-th one there): out on the edge of the position where
## it sees the sky, with a gunner and a loader of its own. It never drives off as a QRF.
func _spawn_zu23(index: int, k: int) -> void:
	var c: Vector3 = bf._site_pos[index]
	var to_base := Vector3(-c.x, 0, -c.z).normalized()
	var st: Dictionary = bf.sites[index - 1]
	var r := 55.0 if st.get("kind", "") == "village" else 22.0
	var a := atan2(to_base.z, to_base.x) + PI * 0.5 + k * 2.3
	var at := c + Vector3(cos(a), 0, sin(a)) * r
	at = CombatMath.push_out(at, bf.all_obstacles, 3.0)
	at = CombatMath.push_out(at, bf.all_obstacles, 3.0)
	at.y = bf.ground_y(at)
	if bf._too_close_to_base(at):
		return
	var v := VehicleBrain.new(vehicles.size(), SoldierBrain.ENEMY, "zu23", at, atan2(-to_base.x, -to_base.z))
	_add(v)
	var site_name: String = bf._site_names[index] if index < bf._site_names.size() else "AA"
	var roles := ["rifleman", "machine_gunner"]           # loader, gunner
	for seat in roles.size():
		var b := SoldierBrain.new(bf.soldiers.size(), SoldierBrain.ENEMY, at)
		b.callsign = "%s ZU-23 %d" % [site_name, seat + 1]
		b.set_role(roles[seat])
		b.slot = 30 + k * 2 + seat
		bf.group_of[b.id] = "enemy"
		b.state = SoldierBrain.State.GUARD
		b.guard_facing = v.heading
		b.facing = v.heading
		bf._site_of[b.id] = index
		bf._add(b)
		b.vehicle = v
		b.vehicle_seat = seat
		v.seats[seat] = b
		b.enter_vehicle()
		b.pos = v.seat_point(seat)


## A NATO vehicle or gun put on a position with its crew: it holds there, fires at what its side sees
## and (KINDS "sky") at aircraft. The squad's convoys leave it alone.
func post(kind: String, at: Vector3, yaw: float, crew := true) -> VehicleBrain:
	at.y = vehicle_ground(at.x, at.z)
	var v := VehicleBrain.new(vehicles.size(), SoldierBrain.FRIENDLY, kind, at, yaw)
	v.posted = true
	_add(v)
	for seat in mini(2, int(v.stat("seats"))) if crew else 0:
		var b := SoldierBrain.new(bf.soldiers.size(), SoldierBrain.FRIENDLY, at)
		b.callsign = "%s %d" % [v.stat("name"), seat + 1]
		b.set_role("machine_gunner" if seat == VehicleBrain.GUNNER else "rifleman")
		b.slot = seat
		b.state = SoldierBrain.State.GUARD
		b.guard_facing = yaw
		b.facing = yaw
		bf.group_of[b.id] = "Defence"
		bf._add(b)
		b.vehicle = v
		b.vehicle_seat = seat
		v.seats[seat] = b
		b.enter_vehicle()
		b.pos = v.seat_point(seat)
	(views[v.id] as VehicleView).sync(0.0)
	return v


## Fresh men into the seats of `v` (Defense mode: a gun a helicopter set down, a Soviet vehicle with the section
## it carries), one for each of `roles`: driver, gunner, passengers.
func man(v: VehicleBrain, roles: Array, tag: String) -> void:
	for seat in mini(roles.size(), v.seats.size()):
		var b := bf.enlist(v.team, roles[seat], v.pos, "%s %d" % [tag, seat + 1])
		b.guard_facing = v.heading
		b.facing = v.heading
		b.vehicle = v
		b.vehicle_seat = seat
		v.seats[seat] = b
		b.enter_vehicle()
		b.pos = v.seat_point(seat)


## Out of the battle for good, or until it is wanted again: nobody sees it, nothing meets it.
func put_away(v: VehicleBrain) -> void:
	for seat in v.seats.size():
		var s: SoldierBrain = v.seats[seat]
		v.seats[seat] = null
		if s:
			bf.dismiss(s)
	if _wreck_box.has(v.id):
		bf.all_obstacles.erase(_wreck_box[v.id])
		bf.obstacles.erase(_wreck_box[v.id])
		_wreck_box.erase(v.id)
	ground_fire.forget(v)
	v.stop()
	v.speed = 0.0
	v.marching = false
	v.slung = true
	v.pos = Vector3(0, -500, 0)
	(views[v.id] as Node3D).visible = false


# --- queries for the battlefield ---------------------------------------------------------
## Gunners of the other team, which soldiers can see and shoot at.
func gunners_against(team: int) -> Array:
	var out := []
	for v in vehicles:
		if v.team != team and not v.destroyed and v.gunner() and v.gunner().is_vehicle_gunner():
			out.append(v.gunner())
	return out


## One step of a door-gun round: hits a vehicle's box and meets its armour. True if it hit.
## The round's cartridge and speed come from Bullets.step_round / step_speed.
func bullet_step(a: Vector3, b: Vector3) -> bool:
	# cheap sphere test first: hundreds of rounds step every frame and most are nowhere near
	var mid := (a + b) * 0.5
	var reach := a.distance_to(b) * 0.5 + VEHICLE_REACH
	var reach2 := reach * reach
	for v in vehicles:
		if v == firing or v.pos.distance_squared_to(mid) > reach2:
			continue
		if _segment_hits_vehicle(v, a, b):
			if not mirror:
				var rid := Bullets.step_round if Bullets.step_round != "" else "762x51"
				var spd := Bullets.step_speed if Bullets.step_speed > 0.0 else Ballistics.velocity(rid) * 0.8
				round_hit(v, rid, spd, b - a, _rng.randf_range(45.0, 70.0))
			return true
	return false


## A bullet of `round_id` at `speed` m/s travelling along `dir` strikes vehicle `v`.
func round_hit(v: VehicleBrain, round_id: String, speed: float, dir: Vector3, amount: float) -> void:
	if v.destroyed or mirror:
		return
	if v.take_round(round_id, speed, dir, amount):
		_destroyed(v)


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


const DUG_IN := 0.85                 # how much of a burst beside it passes over a gun in its pit


## A blast at `at` (RPG, rocket): damages vehicles close to it. `small`: a 20-30 mm cannon shell.
func blast(at: Vector3, radius: float, damage: float, small := false) -> void:
	for v in vehicles:
		if v.destroyed or (small and bool(VehicleBrain.KINDS[v.kind].get("splinter_proof", false))):
			continue
		var d := maxf(0.0, v.pos.distance_to(at) - float(v.stat("length")) * 0.4)
		if d < radius:
			# a burst on the vehicle itself (an RPG's shaped charge) gets through any of these
			# armours and wrecks the inside: a Humvee or BRDM goes in one hit, a BTR in two
			var direct := d < 0.6
			v.last_blast_at = at
			if v.dug_in:
				direct = false
				d = lerpf(d, radius, DUG_IN)
			if v.take_damage(damage * 1.6 * (1.0 - d / radius) * (DIRECT_HIT if direct else 1.0), true, direct):
				_destroyed(v)


## A rifle or machine-gun round aimed at a vehicle's gunner that missed may still hit the vehicle.
## `round_id`, fired from `from`, meets the armour like any other round.
func stray_round(target: SoldierBrain, damage: float, round_id := "", from := Vector3.INF) -> void:
	if target.vehicle and _rng.randf() < 0.5:
		_round_from(target.vehicle, round_id, from, damage)


## A rifle or machine-gun round from `from` that struck vehicle `v` (aimed at its turret).
func _round_from(v: VehicleBrain, round_id: String, from: Vector3, damage: float) -> void:
	if round_id == "" or from == Vector3.INF:
		_hurt(v, damage, false)
		return
	var dist := from.distance_to(v.pos)
	var spd := Ballistics.speed_at(dist, Ballistics.velocity(round_id), Ballistics.drag(round_id))
	round_hit(v, round_id, spd, v.pos + Vector3(0, 1, 0) - from, damage)


## A round aimed at an enclosed vehicle's gunner that hit: it strikes the turret / hull.
func turret_round(target: SoldierBrain, damage: float, round_id: String, from: Vector3) -> void:
	if target.vehicle:
		_round_from(target.vehicle, round_id, from, damage)


## The first (not destroyed) vehicle along a..b: [where the segment enters it, the vehicle], or
## [Vector3.INF, null]. Hurts nothing (the gunner sight).
func vehicle_ray(a: Vector3, b: Vector3) -> Array:
	var best := INF
	var out := [Vector3.INF, null]
	for v in vehicles:
		if v.destroyed or v == firing:
			continue
		var rot := Basis(Vector3.UP, v.heading)
		var inv := rot.inverse()
		var size := Vector3(float(v.stat("width")), float(v.stat("height")), float(v.stat("length")))
		var box := AABB(Vector3(-size.x * 0.5, 0.0, -size.z * 0.5), size)
		var hit = box.intersects_segment(inv * (a - v.pos), inv * (b - v.pos))
		if hit != null:
			var p: Vector3 = v.pos + rot * (hit as Vector3)
			var d := a.distance_squared_to(p)
			if d < best:
				best = d
				out = [p, v]
	return out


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
	bf._say("TARGET HIT: %s" % v.display_name() if v.drill else "%s DESTROYED" % (v.display_name() if v.team == SoldierBrain.FRIENDLY else "ENEMY " + v.display_name()), 2.5)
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
		if s is PilotBrain:          # the player: thrown clear and badly hurt, not dead at a roll of the dice
			s.on_shot_at(v.pos, true, minf(s.health * 0.7, 70.0), true)
			continue
		var roll := _rng.randf()
		if roll < 0.35:
			s.on_shot_at(v.pos, true, 999.0)       # killed
		elif roll < 0.7:
			s.health = 1.0
			s.on_shot_at(v.pos, true, 50.0)        # likely wounded
	var burns: Array = VehicleBrain.KINDS[v.kind].get("burns", [])
	if not burns.is_empty():         # fuel, or a load of rockets, goes up a moment later
		bf._in_flight.append([0.7, func() -> void: bf.blast_at(v.pos + Vector3(0, 1, 0), burns[0], burns[1], v.pos, "blast")])
	_block(v)


## The wreck of `v` blocks sight and movement where it lies now.
func _block(v: VehicleBrain) -> void:
	var size := Vector3(float(v.stat("width")), float(v.stat("height")) * 0.7, float(v.stat("length")))
	var ext := (Basis(Vector3.UP, v.heading) * Vector3(size.x, 0, size.z)).abs()
	var box := AABB(Vector3(v.pos.x - ext.x * 0.5, v.pos.y, v.pos.z - ext.z * 0.5), Vector3(ext.x, size.y, ext.z))
	bf.all_obstacles.append(box)
	bf.obstacles.append(box)
	_wreck_box[v.id] = box


## `v` has been carried somewhere else and put down: its wreck, if it is one, blocks the way there.
func moved(v: VehicleBrain) -> void:
	if _wreck_box.has(v.id):
		bf.all_obstacles.erase(_wreck_box[v.id])
		bf.obstacles.erase(_wreck_box[v.id])
		_block(v)
	_refresh_near()


## Put a wreck back as it was new (the targets of VehicleDrill).
func restore(v: VehicleBrain) -> void:
	if _wreck_box.has(v.id):
		bf.all_obstacles.erase(_wreck_box[v.id])
		bf.obstacles.erase(_wreck_box[v.id])
		_wreck_box.erase(v.id)
	v.health = float(v.stat("health"))
	if not v.destroyed:
		return
	v.destroyed = false
	(views[v.id] as Node).queue_free()
	views[v.id] = VehicleView.new(v)
	add_child(views[v.id])


func _ground_at(p: Vector3) -> Vector3:
	p = CombatMath.push_out(p, bf.obstacles, 0.4)
	p.y = bf.ground_y(p)
	return p


func vehicle_ground(x: float, z: float) -> float:
	return CombatMath.ground_y(x, z)


const PARKED_EVERY := 15
var _step_n := 0
var _look_t := 0.0                   # until the parked trucks next look for a squad to carry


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
	ground_fire.update(dt)
	var ground := Callable(self, "vehicle_ground")
	_step_n += 1
	for v in vehicles:
		if v.slung:
			continue
		if v.marching:
			_seat_people_of(v)
			continue
		# one that is parked only settles on the ground again now and then
		if v.parked() and (_step_n + v.id) % PARKED_EVERY != 0:
			continue
		var near: Array[AABB] = _near.get(v.id, [] as Array[AABB])
		v.update(dt, near, ground)
		_seat_people_of(v)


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
		_seat_people_of(v)


func _seat_people_of(v: VehicleBrain) -> void:
	for seat in v.seats.size():
		var s: SoldierBrain = v.seats[seat]
		if s == null:
			continue
		if s.state == SoldierBrain.State.IN_VEHICLE:
			s.pos = v.seat_point(seat)
			if seat != VehicleBrain.GUNNER:
				s.facing = v.heading + (float(v.perch[seat][1]) if v.perch.has(seat) else 0.0)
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
			_look_t -= dt
			if _look_t > 0.0:
				return
			_look_t = 0.2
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
				if bf.soldiers.any(func(s): return bf._in_squad(s, sq) and s.state == SoldierBrain.State.DISMOUNT):
					continue      # the last ones are still climbing out: nobody gets left behind
				if _medic_needed(sq):
					continue      # a wounded man close by gets patched up first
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


## The squad's medic is working on a wounded man, or has one within reach.
func _medic_needed(sq: Squad) -> bool:
	for s in bf.soldiers:
		if s.role == "medic" and s.alive() and s.on_ground() and bf._in_squad(s, sq) \
				and (s.state == SoldierBrain.State.TREAT or bf.wounded_near(s, SoldierBrain.TREAT_RANGE) != null):
			return true
	return false


func _squad() -> Squad:
	if convoy_squad == null or not bf.squads.values().has(convoy_squad):
		convoy_squad = bf.local_squad()
	return convoy_squad


func _friendly_trucks() -> Array:
	return vehicles.filter(func(v): return v.team == SoldierBrain.FRIENDLY and not v.player and not v.drill and not v.posted)


## The player's tank within `radius` of `at` (it holds ground like men on foot do).
func player_near(at: Vector3, radius: float) -> bool:
	for v in vehicles:
		if v.player and not v.destroyed and not v.occupants().is_empty() \
				and Vector2(v.pos.x - at.x, v.pos.z - at.z).length() < radius:
			return true
	return false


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
		var order := [VehicleBrain.GUNNER, VehicleBrain.DRIVER] if v.armed() else [VehicleBrain.DRIVER, VehicleBrain.GUNNER]
		for k in range(2, v.seats.size()):
			order.append(k)
		if people.size() == 1 and v.driver() == null:
			order = [VehicleBrain.DRIVER]      # one man alone: he drives (a gunner would sit there)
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
			if s == null or (seat == VehicleBrain.GUNNER and v.armed()) or s.state != SoldierBrain.State.IN_VEHICLE:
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
					bf._say("ENEMY %s MOVING TO %s" % [v.display_name(), bf._site_names[fight].to_upper()], 3.0)
			"driving":
				if v.arrived() or not v.can_drive():
					q["state"] = "done"
					# armour stays buttoned up and drops its section; a technical's driver gets out
					var out: Array = range(2 if v.armed() else 1, v.seats.size()) if v.enclosed() else [VehicleBrain.DRIVER]
					for seat in out:
						var d: SoldierBrain = v.seats[seat]
						if d and d.state == SoldierBrain.State.IN_VEHICLE:
							v.seats[seat] = null
							d.leave_vehicle(_ground_at(v.door_point(seat)))


# --- drawing --------------------------------------------------------------------------------
const FAR_VIEW := 350.0              # m: vehicles further away are moved every FAR_EVERY frames
const FAR_EVERY := 3
const SHOW_EVERY := 4                # frames between looks at who is visible in the vehicles
var _show_n := 0
var _far_dt := {}                    # vehicle id -> time not yet given to its view

func _process(dt: float) -> void:
	if mirror:
		# carry on at the last reported speed between the host's snapshots
		for v in vehicles:
			if not v.destroyed and absf(v.speed) > 0.05:
				v.pos += v.forward() * v.speed * dt
				v.pos.y = vehicle_ground(v.pos.x, v.pos.z)
	_show_n += 1
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	for v in vehicles:
		if cam and (_show_n + v.id) % FAR_EVERY != 0 and cam.global_position.distance_squared_to(v.pos) > FAR_VIEW * FAR_VIEW:
			_far_dt[v.id] = float(_far_dt.get(v.id, 0.0)) + dt     # a few pixels tall: every few frames
			continue
		(views[v.id] as VehicleView).sync(dt + float(_far_dt.get(v.id, 0.0)))
		_far_dt[v.id] = 0.0
	# who is seen on or in a vehicle changes when they get in or out: no need to look every frame
	if _show_n % SHOW_EVERY != 1 and cam:
		return
	for v in vehicles:
		for seat in v.seats.size():
			var s: SoldierBrain = v.seats[seat]
			if s and bf.nodes.has(s.id):
				# passengers and drivers are inside; the gunner stands up in the hatch / bed, or
				# sits inside the turret of the armoured cars
				(bf.nodes[s.id] as Node3D).visible = v.perch.has(seat) or ((seat == VehicleBrain.GUNNER or VehicleBrain.KINDS[v.kind].has("gun_x")) and not v.enclosed()) or s.state != SoldierBrain.State.IN_VEHICLE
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
