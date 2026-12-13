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
var logic := EnemyAntiAir.new()
var rounds: EnemyRounds
## Low cloud hides aircraft inside it, and dust shortens how far the enemy can see.
var weather: Weather
## At night the enemy sees an unlit aircraft less far (lights and flares give it away).
var night: NightWorld
var _base_range := -1.0
var _range_k := 1.0


func _init() -> void:
	rounds = EnemyRounds.new()
	rounds.name = "EnemyRounds"
	add_child(rounds)


func setup(h: Helicopter, b: Battlefield) -> void:
	heli = h
	battle = b
	rounds.ground_height = func(p: Vector3) -> float: return CombatMath.ground_y(p.x, p.z)
	rounds.aircraft = _aircraft
	rounds.blast = battle.blast_at


func _aircraft() -> Array:
	var out: Array = []
	for h in (targets if not targets.is_empty() else [heli]):
		if is_instance_valid(h) and h.visible and not (h as Helicopter).fm.crashed:
			if weather and weather.hides(h.global_position):
				continue
			out.append(h)
	return out


func _physics_process(dt: float) -> void:
	if heli == null or battle == null:
		return
	if _base_range < 0.0:
		_base_range = logic.range_airborne
	_range_k = weather.enemy_range() if weather else 1.0
	logic.range_airborne = _base_range * _range_k
	var aircraft := _aircraft()
	if aircraft.is_empty():
		return
	# each enemy picks the nearest aircraft
	var groups := {}
	for s in battle.soldiers:
		if s.team != SoldierBrain.ENEMY:
			continue
		var best: Helicopter = aircraft[0]
		if aircraft.size() > 1:
			var bd := INF
			for h: Helicopter in aircraft:
				var d := s.pos.distance_squared_to(h.global_position)
				if d < bd:
					bd = d
					best = h
		if not groups.has(best):
			groups[best] = []
		groups[best].append(s)
	for h: Helicopter in groups:
		_volley(dt, h, groups[h])


func _volley(dt: float, target: Helicopter, shooters: Array) -> void:
	if night:
		logic.range_airborne = _base_range * _range_k * night.enemy_range(target)
	var shots := logic.update(dt, shooters, target.aim_point(), target.fm.vel, not target.fm.on_ground, battle.obstacles)
	for shot: Dictionary in shots:
		var b: SoldierBrain = shot["shooter"]
		var from: Vector3 = shot["from"]
		if shot.get("rocket", false):
			battle.rocket.emit(from, b.team)
		else:
			battle.shot.emit(from, "machine_gunner" if b.is_vehicle_gunner() else b.role, b.team)
		rounds.fire(from, shot["vel"], shot["round"], shot["damage"], shot["tracer"], false, shot.get("rocket", false))
		# face the aircraft while shooting, and show the muzzle flash
		var flat := target.global_position - b.pos
		b.facing = atan2(-flat.x, -flat.z)
		b.firing = true
