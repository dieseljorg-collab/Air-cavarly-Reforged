extends SceneTree
## The SA-8 missile launcher: godot --headless --path . --script res://tests/sa8_test.gd
## Its radar needs its lock, the pilot hears of it (tag "8" on the scope), a missile leaves the launcher and strikes
## whoever does nothing about it. Chaff fools some, going low or behind a hill makes it lose him. Six, then it loads.

const DT := 1.0 / 30.0

var fails := 0
var world: Node3D
var heli: Helicopter
var battle: Battlefield
var air: AirDefense
var v: VehicleBrain
var struck := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	_check("a Russian vehicle, without a seat for a player's gunner", Sides.of_vehicle("sa8") == Sides.RUSSIAN
		and not RideSpots.can_gun(VehicleBrain.new(0, SoldierBrain.ENEMY, "sa8", Vector3.ZERO, 0.0)))
	await _set_up()
	var said: Array[String] = []
	battle.said.connect(func(t: String) -> void: said.append(t))
	_hover(1800.0, 150.0, EnemyAntiAir.RADAR_LOCK - 0.3)
	_check("no missile before the radar has him", air.missiles.launches == 0)
	_check("the pilot is told: %s" % [said], said.any(func(t: String) -> bool: return t.begins_with("SA-8 RADAR")))
	var heard := RadarPicture.new().of(heli.get_instance_id(), heli.aim_point(), [v], air.logic, air._aimed_at, battle.obstacles, 1.0)
	_check("an 8 on the warning scope", heard.size() == 1 and heard[0]["tag"] == "8" and heard[0]["level"] == RadarDefence.Level.TRACK)
	_hover(1800.0, 150.0, 2.0)
	_check("then one flies", air.missiles.launches == 1)
	var m: Dictionary = air.missiles.logic.missiles[0] if not air.missiles.logic.missiles.is_empty() else {"from": Vector3.ZERO}
	_check("off the launcher", (m["from"] as Vector3).distance_to(v.pos) < 6.0 and (m["from"] as Vector3).y > v.pos.y + 2.5)
	_hover(1800.0, 150.0, 8.0)
	_check("and strikes whoever just hovers", struck == 1)
	heli.damage.reset()

	# twenty each: nothing done, chaff thrown, gone low once it is on its way
	var hits := {}
	for how: String in ["nothing", "chaff", "low"]:
		hits[how] = 0
		for i in 20:
			hits[how] += int(_one(how))
	_check("of 20 missiles hit: %s" % [hits], hits["nothing"] >= 18 and hits["chaff"] <= 10 and hits["low"] <= 3)

	air._aboard.clear()
	air.missiles.launches = 0
	_hover(1800.0, 150.0, 110.0, true)
	_check("six missiles, then it has to load (%d in 110 s)" % air.missiles.launches, air.missiles.launches >= 6 and air.missiles.launches <= 9)
	var n := air.missiles.launches
	air._aboard.clear()
	_hover(200.0, 60.0, 20.0, true)
	_check("nothing at somebody right beside it", air.missiles.launches == n)
	_hover(1800.0, 10.0, 8.0, true)
	n = air.missiles.launches
	_hover(1800.0, 10.0, 15.0, true)
	_check("nor at somebody down low", air.missiles.launches == n)
	battle.motor_pool.blast(v.pos, 8.0, 650.0)
	_check("a Hellfire kills it", v.destroyed)
	print("sa8_test: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _set_up() -> void:
	world = Node3D.new()
	root.add_child(world)
	heli = Helicopter.new()
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)
	battle.safe_radius = 0.0
	battle.sites = [{"name": "Radar site", "center": Vector2(500, -900), "kind": "outpost", "armour": "sa8", "roles": ["rifleman"]}]
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	air = AirDefense.new()
	world.add_child(air)
	air.setup(heli, battle)
	for n in [heli, battle, battle.motor_pool, air, air.rounds, air.missiles]:
		n.set_process(false)
		n.set_physics_process(false)
	await process_frame
	v = battle.motor_pool.vehicles.filter(func(x: VehicleBrain) -> bool: return x.kind == "sa8")[0]
	battle.soldiers = battle.soldiers.filter(func(s: SoldierBrain) -> bool: return s.vehicle == v)
	battle.motor_pool._seat_people()
	heli.hit_taken.connect(func(_at: Vector3, _zones: Array) -> void: struck += 1)


## He hangs `away` m from it and `up` m high.
func _hover(away: float, up: float, seconds: float, unhurt := false) -> void:
	var at := v.pos + Vector3(0, 0, away)
	at.y = CombatMath.ground_y(at.x, at.z) + up
	heli.global_position = at
	heli.fm.pos = at
	heli.fm.vel = Vector3.ZERO
	heli.fm.on_ground = false
	for i in int(seconds / DT):
		_step()
		if unhurt:
			heli.damage.reset()
			heli.fm.crashed = false


func _step() -> void:
	air._physics_process(DT)
	battle.motor_pool.views[v.id].sync(DT)
	heli.radar.step(DT)


## One missile at him flying past at 1,500 m; true if it strikes.
func _one(how: String) -> bool:
	heli.damage.reset()
	heli.fm.crashed = false
	heli.radar.setup("uh60")
	air.logic.forget(v.gunner().id)
	air._aboard.clear()
	air.missiles.logic.missiles.clear()
	air.missiles.launches = 0
	struck = 0
	heli.fm.vel = Vector3(50, 0, 0)
	var at := v.pos + Vector3(-250, 0, 1500)
	var up := 80.0 if how == "low" else 150.0
	var t := 0.0
	while t < 40.0:
		t += DT
		at.x += 50.0 * DT if air.missiles.launches > 0 else 0.0
		if air.missiles.launches > 0:
			if how == "low":
				up = maxf(up - 45.0 * DT, 8.0)
			elif how == "chaff" and int(t / DT) % 20 == 0:
				heli.radar.throw_chaff()
		at.y = CombatMath.ground_y(at.x, at.z) + up
		heli.global_position = at
		heli.fm.pos = at
		heli.fm.on_ground = false
		_step()
		if struck > 0 or (air.missiles.launches > 0 and air.missiles.logic.missiles.is_empty()):
			break
	return struck > 0


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	fails += int(not ok)
