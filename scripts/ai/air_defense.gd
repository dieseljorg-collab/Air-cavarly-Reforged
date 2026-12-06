class_name AirDefense
extends Node
## Puts EnemyAntiAir's rounds into the world: traces each one through the helicopter's hit
## zones and draws the tracer, ending where it hit or flying on past.

var heli: Helicopter
var battle: Battlefield
var logic := EnemyAntiAir.new()


func setup(h: Helicopter, b: Battlefield) -> void:
	heli = h
	battle = b


func _physics_process(dt: float) -> void:
	if heli == null or battle == null or heli.fm.crashed:
		return
	var shooters := []
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY:
			shooters.append(s)
	var shots := logic.update(dt, shooters, heli.aim_point(), heli.fm.vel, not heli.fm.on_ground, battle.obstacles)
	for shot: Dictionary in shots:
		var b: SoldierBrain = shot["shooter"]
		var from: Vector3 = shot["from"]
		var dir: Vector3 = shot["dir"]
		var r := heli.take_round(shot["test_from"], dir, shot["damage"])
		var to: Vector3 = (r["point"] as Vector3) if r["hit"] else from + dir * (from.distance_to(heli.aim_point()) + 60.0)
		if r["hit"] and heli.fx:
			heli.fx.spark(to)
		# face the aircraft while shooting, and show the muzzle flash
		var flat := heli.global_position - b.pos
		b.facing = atan2(-flat.x, -flat.z)
		b.firing = true
		if b.id % 2 == 0 or r["hit"]:
			battle._spawn_tracer(from, to)
