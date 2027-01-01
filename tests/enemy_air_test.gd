extends SceneTree
## Enemy Mi-8s at the capitals: godot --headless --path . --script res://tests/enemy_air_test.gd
## Flat ground. A coalition aircraft near Bimbach sounds the alarm there (not at Pilgerzell): its
## two Mi-8s start up, take off and come for it with the door guns. Coalition rounds damage a
## Mi-8 through its hit zones; one shot down is counted and a replacement is due. An aircraft
## sitting on the ground near Pilgerzell gets a rocket pass that lands close to it.

const DT := 1.0 / 30.0

var fails := 0
var world: Node3D
var battle: Battlefield
var wing: EnemyAirWing
var player: Helicopter
var player_bullets: Bullets


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	world = Node3D.new()
	root.add_child(world)
	player = Helicopter.new()
	player.def = AircraftDef.by_id("uh60")
	world.add_child(player)
	battle = Battlefield.new()
	battle.sites = MapLayout.SITES.duplicate(true)
	battle.enemy_position = Vector3(0, 0, -9000)
	world.add_child(battle)
	battle.setup(player, null, null, world)
	wing = EnemyAirWing.new()
	wing.troop_lifts = false       # the lifts have their own test (enemy_lift_test)
	wing.gunships = false          # and the Mi-2s (enemy_gunship_test)
	world.add_child(wing)
	wing.setup(battle, player, null, func(_p: Vector3) -> float: return 0.0)
	player_bullets = Bullets.new()
	player_bullets.hit_test = battle.bullet_step
	world.add_child(player_bullets)

	_check("3 Mi-8s parked: 2 at Bimbach, 1 at Pilgerzell (%d)" % wing.crews.size(), wing.crews.size() == 3)
	_check("they are air targets for coalition rounds", battle.air_targets.size() == 3)
	var naw := wing.crews.filter(func(c: EnemyHeli) -> bool: return c.capital["name"] == "Bimbach")
	var mir := wing.crews.filter(func(c: EnemyHeli) -> bool: return c.capital["name"] == "Pilgerzell")
	_run(5.0)
	_check("nothing near: all parked, engines off", wing.crews.all(func(c: EnemyHeli) -> bool: return c.state == "parked" and not c.heli.fm.engine_on))

	_check("parked ones rest where they stand", wing.crews.all(func(c: EnemyHeli) -> bool:
		return c.heli.resting and c.heli.global_position.distance_to(c.home) < 3.0))

	# a Black Hawk hovering 2 km south of Bimbach
	_hold_player(Vector3(-5130, 90, -1675), false)
	_run(1.0)
	_check("alarm at Bimbach, not at Pilgerzell", wing.alarm(MapLayout.CAPITALS[0]) and not wing.alarm(MapLayout.CAPITALS[1]))
	_run(60.0, Vector3(-5130, 90, -1675), false)
	var up := naw.filter(func(c: EnemyHeli) -> bool: return c.airborne())
	print("  Bimbach states: ", naw.map(func(c: EnemyHeli) -> String: return "%s %.0fm agl" % [c.state, c.heli.fm.pos.y]))
	_check("both Bimbach Mi-8s took off within a minute (%d)" % up.size(), up.size() == 2)
	_check("and run again", naw.all(func(c: EnemyHeli) -> bool: return not c.heli.resting and c.heli.can_process()))
	_check("Pilgerzell's stays parked", mir[0].state == "parked")
	var t := 0.0
	var hits0 := player.damage.rounds_hit
	while t < 120.0 and player.damage.rounds_hit - hits0 < 5:
		_run(1.0, Vector3(-5130, 90, -1675), false)
		t += 1.0
	print("  after %d s: states %s, player hit %d times, integrity %.2f" % [t, naw.map(func(c: EnemyHeli) -> String: return c.state), player.damage.rounds_hit - hits0, player.damage.integrity()])
	_check("they attack the Black Hawk with the door guns (hit %d times in %d s)" % [player.damage.rounds_hit - hits0, t], player.damage.rounds_hit - hits0 >= 5)
	var closest := INF
	for c: EnemyHeli in naw:
		closest = minf(closest, c.heli.global_position.distance_to(player.global_position))
	_check("from gun range, not ramming (closest %.0f m)" % closest, closest > 150.0 and closest < 1100.0)
	_check("and never further than the leash from home", naw.all(func(c: EnemyHeli) -> bool: return Vector2(c.heli.fm.pos.x + 5130, c.heli.fm.pos.z + 3675).length() < EnemyHeli.LEASH + 300.0))

	# the Black Hawk's gunner answers with .50 rounds at the nearest Mi-8
	var m8: EnemyHeli = naw[0]
	var before := m8.heli.damage.rounds_hit
	for i in 300:
		var from := player.global_position + Vector3(0, -1, 0)
		var aim := m8.heli.aim_point()
		var dir := Ballistics.aim_dir(from, aim + m8.heli.fm.vel * Ballistics.flight_time("127x99", from.distance_to(aim)), "127x99")
		player_bullets.fire(from, dir, Vector3.ZERO, false, "127x99")
		_run(0.1, Vector3(-5130, 90, -1675), false)
	var hit_n := m8.heli.damage.rounds_hit - before
	print("  Mi-8 took %d hits, integrity %.2f, state %s" % [hit_n, m8.heli.damage.integrity(), m8.state])
	_check("coalition rounds hit the Mi-8's zones (%d)" % hit_n, hit_n > 10)
	_check("badly hurt it goes home or goes down (%s)" % m8.state, m8.state in ["rtb", "landing", "rearm", "dead"] or m8.heli.damage.integrity() > EnemyHeli.HURT)
	# finish it off
	for z in m8.heli.damage.zones:
		m8.heli.damage.damage_zone(z, 99999.0)
	_run(40.0, Vector3(-5130, 90, -1675), false)
	_check("shot down: counted (%s) and off the target list" % str(battle.tally.get("E Mi-8 shot down", 0)),
		int(battle.tally.get("E Mi-8 shot down", 0)) == 1 and not battle.air_targets.has(m8.heli) and m8.state == "dead")
	_check("a replacement is due at Bimbach", wing._respawn.size() == 1)

	# the player away: the other one goes home and lands to rearm
	_hold_player(Vector3(0, 0, 0), true)
	_run(EnemyHeli.QUIET_RTB + 120.0)
	var other: EnemyHeli = naw[1]
	print("  remaining Bimbach Mi-8: %s, %.0f m from its pad" % [other.state, other.heli.global_position.distance_to(other.home)])
	_check("with nothing to fight it lands back on its pad (%s)" % other.state, other.state in ["rearm", "parked"] and other.heli.global_position.distance_to(other.home) < 10.0)

	# a Black Hawk sitting on the ground 1.6 km from Pilgerzell's heliport: a rocket pass
	var pos := Vector3(6947 + 1100, 0.0, 2150 + 1150)
	_hold_player(pos, true)
	var booms: Array = []
	mir[0].heli.rockets.exploded.connect(func(at: Vector3) -> void: booms.append(at))
	t = 0.0
	while t < 300.0 and booms.size() < 6:
		_run(1.0, pos, true)
		t += 1.0
	var near := 0
	for b: Vector3 in booms:
		if Vector2(b.x - pos.x, b.z - pos.z).length() < 80.0:
			near += 1
	print("  rocket impacts: %d, within 80 m: %d, after %d s, state %s" % [booms.size(), near, t, mir[0].state])
	_check("Pilgerzell's Mi-8 makes a rocket pass at the landed aircraft (%d rockets)" % booms.size(), booms.size() >= 4)
	_check("and the rockets land near it (%d of %d within 80 m)" % [near, booms.size()], near * 2 >= booms.size())

	print("enemy air test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _hold_player(p: Vector3, landed: bool) -> void:
	player.fm.pos = p
	player.fm.vel = Vector3.ZERO
	player.fm.on_ground = landed
	player.global_position = p


func _run(seconds: float, hold := Vector3.INF, landed := false) -> void:
	for i in int(round(seconds / DT)):
		if hold != Vector3.INF:
			_hold_player(hold, landed)
		battle._physics_process(DT)
		wing._physics_process(DT)
		for c: EnemyHeli in wing.crews:
			if is_instance_valid(c.heli):
				c.heli._physics_process(DT)
				c.heli._process(DT)
				c.heli.rockets._physics_process(DT)
				c.bullets.step(DT)
		for w in wing.wrecks:
			if is_instance_valid(w[0]):
				(w[0] as Helicopter)._physics_process(DT)
		player_bullets.step(DT)


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1
