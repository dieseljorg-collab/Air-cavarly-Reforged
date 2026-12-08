class_name AirDefense
extends Node
## Puts EnemyAntiAir's rounds into the world: traces each one through the helicopter's hit
## zones and draws the tracer, ending where it hit or flying on past.
##
## In co-op there are several aircraft (`targets`: ours and the other players'); each enemy
## shoots at the one nearest to them.

var heli: Helicopter
## Every aircraft the enemy may shoot at; empty = just `heli`.
var targets: Array = []
var battle: Battlefield
var logic := EnemyAntiAir.new()


func setup(h: Helicopter, b: Battlefield) -> void:
	heli = h
	battle = b


func _physics_process(dt: float) -> void:
	if heli == null or battle == null:
		return
	var aircraft: Array = []
	for h in (targets if not targets.is_empty() else [heli]):
		if is_instance_valid(h) and h.visible and not (h as Helicopter).fm.crashed:
			aircraft.append(h)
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
	var shots := logic.update(dt, shooters, target.aim_point(), target.fm.vel, not target.fm.on_ground, battle.obstacles)
	for shot: Dictionary in shots:
		var b: SoldierBrain = shot["shooter"]
		var from: Vector3 = shot["from"]
		var dir: Vector3 = shot["dir"]
		if shot.get("rocket", false):
			battle.rocket.emit(from, b.team)
		else:
			battle.shot.emit(from, b.role, b.team)
		var r := target.take_round(shot["test_from"], dir, shot["damage"])
		var to: Vector3 = (r["point"] as Vector3) if r["hit"] else from + dir * (from.distance_to(target.aim_point()) + 60.0)
		if r["hit"] and target.fx:
			target.fx.spark(to)
		if shot.get("rocket", false):
			# a rocket that misses flies on and bursts on the ground (or self-destructs)
			if not r["hit"]:
				var end := from + dir * 900.0
				var gp := from
				for k in 60:
					gp = from + dir * (k * 15.0)
					if gp.y < CombatMath.ground_y(gp.x, gp.z):
						break
				to = gp if gp.distance_to(from) < 890.0 else end
			battle.blast_at(to, 4.0, 120.0, from)
		# face the aircraft while shooting, and show the muzzle flash
		var flat := target.global_position - b.pos
		b.facing = atan2(-flat.x, -flat.z)
		b.firing = true
		if b.id % 2 == 0 or r["hit"]:
			battle._spawn_tracer(from, to)
