class_name AirDefense
extends Node
## Puts EnemyAntiAir's rounds into the world: EnemyRounds flies each one (drop, drag, time of
## flight) and traces it through the hit zones of any aircraft in its path when it gets there.
##
## In co-op there are several aircraft (`targets`: ours and the other players'); each enemy
## shoots at the one nearest to them.

var heli: Helicopter
## Every aircraft the enemy may shoot at; empty = just `heli`.
var targets: Array = []
var battle: Battlefield
## Who shoots. FRIENDLY (NATO's own air defence, see `for_side`): the Stinger teams and the gunners of
## vehicles that are meant to ("sky" in VehicleBrain.KINDS), at the aircraft `find` returns.
var side := SoldierBrain.ENEMY
var find: Callable
var logic := EnemyAntiAir.new()
var rounds: EnemyRounds
## Who of them has which aircraft in sight.
var watch := AirWatch.new()
## MANPADS teams' homing missiles.
var missiles: EnemyMissiles
## Low cloud hides aircraft inside it, and dust shortens how far the enemy can see.
var weather: Weather
## At night the enemy sees an unlit aircraft less far (lights and flares give it away).
var night: NightWorld
## How long since a hunter last got a call-out, per aircraft and kind (sniper / rpg).
var _called := {}
const CALL_GAP := 45.0
const RADAR_CALL_GAP := 15.0
var _time := 0.0
## The radars each aircraft's warning receiver hears.
var _picture := RadarPicture.new()
var _aimed_at := {}                  # gunner's id -> the aircraft his radar goes for
var _hear_t := 0.0
var _aboard := {}                    # SA-8's vehicle id -> {left, ready}: missiles on its launcher, when it has the next six
const HEAR_EVERY := 0.2
var _base_range := -1.0
var _range_k := 1.0


func _init() -> void:
	rounds = EnemyRounds.new()
	rounds.name = "EnemyRounds"
	add_child(rounds)
	missiles = EnemyMissiles.new()
	missiles.name = "EnemyMissiles"
	add_child(missiles)
	missiles.watch = watch


func setup(h: Helicopter, b: Battlefield) -> void:
	heli = h
	battle = b
	rounds.ground_height = func(p: Vector3) -> float: return CombatMath.ground_y(p.x, p.z)
	rounds.aircraft = _aircraft
	rounds.blast = battle.blast_at
	missiles.battle = battle


## NATO's air defence against the aircraft `p_find` returns (Helicopters).
static func for_side(b: Battlefield, p_find: Callable) -> AirDefense:
	var ad := AirDefense.new()
	ad.name = "FriendlyAirDefense"
	ad.side = SoldierBrain.FRIENDLY
	ad.missiles.side = ad.side
	ad.find = p_find
	ad.setup(null, b)
	return ad


func _aircraft() -> Array:
	if side == SoldierBrain.FRIENDLY:
		return find.call().filter(func(h: Variant) -> bool: return is_instance_valid(h) and h.visible and not h.fm.crashed)
	var out: Array = []
	for h in (targets if not targets.is_empty() else [heli]):
		if is_instance_valid(h) and h.visible and not (h as Helicopter).fm.crashed:
			if weather and weather.hides(h.global_position):
				continue
			out.append(h)
	return out


const AIM_STEP := 1.0 / 30.0
var _owed := 0.0


func _physics_process(dt: float) -> void:
	if (heli == null and side == SoldierBrain.ENEMY) or battle == null:
		return
	if _base_range < 0.0:
		_base_range = logic.range_airborne
	_range_k = weather.enemy_range() if weather else 1.0
	logic.range_airborne = _base_range * _range_k
	_time += dt
	var aircraft := _aircraft()
	missiles.step(dt, aircraft)
	if aircraft.is_empty():
		return
	# who shoots at whom: 30 times a second is enough (the rounds and missiles in the air fly on
	# at every step)
	_owed += dt
	if _owed < AIM_STEP * 0.99:
		return
	dt = _owed
	_owed = 0.0
	if side == SoldierBrain.ENEMY:
		_update_hunters(dt, aircraft)
	# each enemy picks the nearest aircraft. Most of them are far out of range of all of them:
	# those only look again every FAR_LOOK seconds, spread out so they don't all look at once.
	var groups := {}
	var far := logic.range_airborne * logic.longest_reach() + FAR_MARGIN
	var far2 := far * far
	for s in battle.soldiers:
		if s.team != side or (side == SoldierBrain.FRIENDLY and not (s.is_vehicle_gunner() and VehicleBrain.KINDS[s.vehicle.kind].has("sky"))):
			continue
		if s.lies_in_wait or s.holds_fire:
			continue
		if float(_far_until.get(s.id, 0.0)) > _time:
			continue
		if missiles.armed(s):
			continue      # a MANPADS gunner with a missile left keeps his eye on the launcher
		var best: Helicopter = aircraft[0]
		var bd := INF
		for h: Helicopter in aircraft:
			var d := s.pos.distance_squared_to(h.global_position)
			if d < bd:
				bd = d
				best = h
		if s.vehicle and s.vehicle.has_radar() and not logic.tracking.has(s.id):
			s.air_aim = Vector3.INF      # nothing on the radar: the dish goes back to searching
		var sam: bool = s.vehicle != null and VehicleBrain.KINDS[s.vehicle.kind].has("sam")
		if bd > (pow(logic.range_airborne * logic.reach_of(s) + FAR_MARGIN, 2.0) if sam else far2):
			_far_until[s.id] = _time + FAR_LOOK * (0.75 + 0.5 * float(s.id % 8) / 7.0)
			logic.forget(s.id)
			continue
		if not (s.vehicle and s.vehicle.has_radar()) and not watch.sees(s, best, battle.obstacles):
			logic.forget(s.id)           # he has not seen it
			continue
		if not groups.has(best):
			groups[best] = []
		groups[best].append(s)
	for h: Helicopter in groups:
		_volley(dt, h, groups[h])
	_hear_t -= dt
	if side == SoldierBrain.ENEMY and _hear_t <= 0.0:
		_hear_t = HEAR_EVERY
		_tell_receivers(aircraft)


## Every aircraft's warning receiver hears the radars that look at it.
func _tell_receivers(aircraft: Array) -> void:
	var radars := battle.motor_pool.vehicles.filter(func(v: VehicleBrain) -> bool:
		return v.team == side and not v.drill and v.has_radar()) if battle.motor_pool else []
	for h: Helicopter in aircraft:
		if h.radar.receiver:
			var key := h.get_instance_id()
			h.radar.hear("battle", _picture.of(key, h.aim_point(), radars, logic, _aimed_at, battle.obstacles, _time))


## An enemy further than his longest reach plus FAR_MARGIN from every aircraft looks up again
## after about FAR_LOOK seconds (no aircraft covers the margin in that time).
const FAR_LOOK := 0.5
const FAR_MARGIN := 150.0
var _far_until := {}                 # soldier id -> _time he looks again


func _volley(dt: float, target: Helicopter, shooters: Array) -> void:
	if night:
		logic.range_airborne = _base_range * _range_k * night.enemy_range(target)
	for b: SoldierBrain in shooters:
		if b.vehicle and b.vehicle.has_radar():
			_aimed_at[b.id] = target.get_instance_id()
	var shots := logic.update(dt, shooters, target.aim_point(), target.fm.vel, not target.fm.on_ground, battle.obstacles,
		target.crew_point(), battle.hunters.settle(target.get_instance_id()) if side == SoldierBrain.ENEMY else 0.0, target.radar)
	for b: SoldierBrain in logic.new_tracks:
		_call_out(target, "sam" if VehicleBrain.KINDS[b.vehicle.kind].has("sam") else "radar", b.pos)
	for b: SoldierBrain in shooters:
		if logic.tracking.has(b.id):       # the turret and the dish follow the aircraft, firing or not
			_lay_on(b, target)
	for shot: Dictionary in shots:
		var b: SoldierBrain = shot["shooter"]
		if shot.has("sam"):
			_fire_sam(b, target)
			continue
		var from: Vector3 = shot["from"]
		if shot.get("rocket", false):
			battle.rocket.emit(from, b.team)
		else:
			battle.shot.emit(from, "machine_gunner" if b.is_vehicle_gunner() else b.role, b.team)
		rounds.fire(from, shot["vel"], shot["round"], shot["damage"], shot["tracer"], false, shot.get("rocket", false))
		if shot.get("hunter", false):
			_call_out(target, "rpg" if shot.get("rocket", false) else "sniper", from)
		# face the aircraft while shooting, and show the muzzle flash
		_lay_on(b, target)
		b.firing = true


## The SA-8 behind gunner `b` has its lock: a missile for `target`, if one is left and none is on its way there from
## here. The radar leads it: once the track is broken it flies on blind.
func _fire_sam(b: SoldierBrain, target: Helicopter) -> void:
	var v := b.vehicle
	var d: Dictionary = v.stat("sam")
	var a: Dictionary = _aboard.get_or_add(v.id, {"left": int(d["count"]), "ready": 0.0})
	if int(a["left"]) <= 0:
		if _time < float(a["ready"]):
			return
		a["left"] = int(d["count"])
	a["left"] = int(a["left"]) - 1
	if int(a["left"]) == 0:
		a["ready"] = _time + float(d["reload"])
	var pool := battle.motor_pool
	var view: Node3D = pool.views.get(v.id) if pool else null
	var rail := view.find_child("Muzzle" if int(a["left"]) % 2 == 0 else "MuzzleL", true, false) as Node3D if view else null
	var from := rail.global_position if rail and rail.is_inside_tree() else v.pos + Vector3(0, 3.2, 0)
	var dir := ((target.global_position - from).normalized() + Vector3(0, 0.35, 0)).normalized()
	var key := target.get_instance_id()
	var radar := logic
	var aimed := _aimed_at
	missiles.launch(from + dir, dir * Manpads.EJECT_SPEED, String(d["kind"]), target, func() -> bool:
		return radar.tracking.has(b.id) and int(aimed.get(b.id, 0)) == key and b.fighting() and not v.destroyed)
	v.last_shot = Time.get_ticks_msec()
	if pool and pool.ground_fire:
		pool.ground_fire.backblast(from, -dir)


func _lay_on(b: SoldierBrain, target: Helicopter) -> void:
	var flat := target.global_position - b.pos
	b.facing = atan2(-flat.x, -flat.z)
	b.air_aim = target.global_position


## Snipers and RPG teams (HeliHunters): how settled each aircraft is, and the RPG teams going
## after the ones that hang about.
func _update_hunters(dt: float, aircraft: Array) -> void:
	var states := []
	for h: Helicopter in aircraft:
		var key := h.get_instance_id()
		battle.hunters.track(key, h.fm.vel, h.fm.on_ground, dt)
		states.append({"key": key, "pos": h.global_position, "vel": h.fm.vel, "on_ground": h.fm.on_ground})
	for ev: Dictionary in battle.hunters.update(dt, states, battle):
		for h: Helicopter in aircraft:
			if h.get_instance_id() == int(ev["key"]):
				_call_out(h, "rpg_moving", ev["from"])


## The crew (or the squad on the radio) shout a warning, not more often than CALL_GAP.
func _call_out(h: Helicopter, kind: String, from: Vector3) -> void:
	if side != SoldierBrain.ENEMY:
		return
	var k := "%d:%s" % [h.get_instance_id(), kind]
	if _time - float(_called.get(k, -INF)) < (RADAR_CALL_GAP if kind in ["radar", "sam"] else CALL_GAP):
		return
	_called[k] = _time
	var d := from - h.global_position
	var where := "%s, %d m" % [battle._compass(d), int(Vector2(d.x, d.z).length())]
	var text := ""
	match kind:
		"sniper": text = "SNIPER %s - keep moving!" % where
		"rpg": text = "RPG launch %s - break, break!" % where
		"radar": text = "RADAR GUN %s - get low or get behind cover!" % where
		"sam": text = "SA-8 RADAR %s - get low, chaff ready!" % where
		"rpg_moving": text = "RPG team moving on us from %s - don't hang about" % where
	battle.warn_aircraft(h, text)
