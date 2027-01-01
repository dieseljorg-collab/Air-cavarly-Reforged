extends SceneTree
## Enemy Mi-8 troop lifts and ATGMs on enemy helicopters:
##   godot --headless --path . --script res://tests/enemy_lift_test.gd
## Flat ground. Each capital keeps a troop lift on its own pad. Haimbach has the coalition flag up with two
## of ours guarding it: some minutes later the nearest lift (Bimbach's) takes off, makes a rocket
## pass at our men by the position, lands, drops eight fighters who run for the flag; with ours
## gone they pull it down (Battlefield.can_retake, as in free flight). The lift flies home and
## lands to rearm and take on fresh fighters. Then the ATGMs: a HOT, a Falanga and a Hellfire
## each fired at a hovering Mi-8 from the front, side and rear bring it down.

const DT := 1.0 / 30.0
const HAIMBACH := 1

var fails := 0
var world: Node3D
var battle: Battlefield
var wing: EnemyAirWing
var player: Helicopter


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	Battlefield.hunters_default = false
	world = Node3D.new()
	root.add_child(world)
	_build("uh60")
	_check("a troop lift on its own pad at each capital (%d crews)" % wing.crews.size(),
			wing.crews.filter(func(c: EnemyHeli) -> bool: return c is EnemyTroopLift).size() == 2)
	var lifts: Array = wing.crews.filter(func(c: EnemyHeli) -> bool: return c is EnemyTroopLift)
	var naw: EnemyTroopLift = lifts.filter(func(c: EnemyHeli) -> bool: return c.capital["name"] == "Bimbach")[0]
	_check("the lifts are air targets", battle.air_targets.has(naw.heli))
	_check("parked with eight fighters aboard", naw.state == "parked" and naw.troops == 8)
	_run(1.0)
	var shown := naw.heli.find_children("*Troop_1*", "Node3D", true, false).front() as Node3D
	_check("fighters visible in the cabin", shown != null and shown.visible)

	# two of ours hold Haimbach
	var hold := Vector3(-690, 0, -330)
	battle.spawn_garrison(HAIMBACH, ["rifleman", "rifleman"])
	_run(EnemyAirWing.LIFT_DELAY - 20.0, hold)
	_check("no lift before LIFT_DELAY (%s)" % naw.state, naw.state == "parked")
	_run(25.0, hold)
	_check("then Bimbach's lift is sent to Haimbach (%s, site %d)" % [naw.state, naw.site], naw.site == HAIMBACH and naw.state != "parked")
	var lz := naw.lz
	print("  LZ %s, %.0f m from the flag" % [lz, Vector2(lz.x, lz.z).distance_to(Vector2(battle.flag_position(HAIMBACH).x, battle.flag_position(HAIMBACH).z))])
	var booms: Array = []
	naw.heli.rockets.exploded.connect(func(at: Vector3) -> void: booms.append(at))
	var t := 0.0
	var states := {}
	while t < 600.0 and naw.troops > 0 and naw.alive():
		_run(1.0, hold)
		t += 1.0
		states[naw.state] = true
	print("  after %d s: %s, states seen %s, rockets %d, lift integrity %.2f" % [t, naw.state, states.keys(), booms.size(), naw.heli.damage.integrity()])
	var near := 0
	for b: Vector3 in booms:
		if Vector2(b.x - battle.flag_position(HAIMBACH).x, b.z - battle.flag_position(HAIMBACH).z).length() < 120.0:
			near += 1
	_check("it made a rocket pass at our men first (%d rockets, %d within 120 m)" % [booms.size(), near], booms.size() >= 4 and near * 2 >= booms.size())
	_check("it landed at the LZ and dropped its fighters (%d)" % naw.dropped, naw.dropped >= 6)
	var attackers := battle.attackers_left(HAIMBACH)
	_check("they are attackers on Haimbach (%d)" % attackers, attackers >= 6)
	_check("cabin troops hidden once out", shown != null and not shown.visible)
	# ours there are overrun (or already gone): the flag comes down
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY:
			if s.alive():
				s._die()
	var lost := []
	battle.site_lost.connect(func(i: int, n: int) -> void: lost.append([i, n]))
	t = 0.0
	while t < 240.0 and lost.is_empty():
		_run(1.0, hold)
		t += 1.0
	_check("the Soviets pulled Haimbach's flag down (%s after %d s)" % [str(lost), t], not lost.is_empty() and not battle.captured.has(HAIMBACH))
	t = 0.0
	while t < 600.0 and not naw.state in ["rearm", "parked"]:
		_run(1.0, hold)
		t += 1.0
	_check("the lift flew home and landed (%s, %.0f m from its pad)" % [naw.state, naw.heli.global_position.distance_to(naw.home)],
			naw.state in ["rearm", "parked"] and naw.heli.global_position.distance_to(naw.home) < 15.0)
	_run(EnemyHeli.REARM_TIME + 2.0, hold)
	_check("rearmed with fresh fighters (%s, %d aboard)" % [naw.state, naw.troops], naw.state == "parked" and naw.troops == 8)

	# ATGMs at a hovering Mi-8
	for shot in [["gazelle", Vector3(0, 0, 1500)], ["mi35", Vector3(1500, 0, 0)], ["ah64", Vector3(0, 0, -1500)]]:
		_atgm(shot[0], shot[1])

	print("enemy lift test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _build(kind: String) -> void:
	if battle:
		battle.queue_free()
		wing.queue_free()
		player.queue_free()
	player = Helicopter.new()
	player.def = AircraftDef.by_id(kind)
	world.add_child(player)
	battle = Battlefield.new()
	battle.sites = MapLayout.SITES.duplicate(true)
	battle.enemy_position = Vector3(0, 0, -9000)
	battle.captured[HAIMBACH] = true
	battle.can_retake = true
	world.add_child(battle)
	battle.setup(player, null, null, world)
	battle.sleeping.erase(HAIMBACH - 1)
	wing = EnemyAirWing.new()
	wing.gunships = false          # the Mi-2s have their own test (enemy_gunship_test)
	world.add_child(wing)
	wing.setup(battle, player, null, func(_p: Vector3) -> float: return 0.0)


## One missile of `kind`'s at a Mi-8 hovering 80 m up, fired from `offset` away.
func _atgm(kind: String, offset: Vector3) -> void:
	_build(kind)
	var m8: EnemyHeli = wing.crews[0]
	var tpos := Vector3(3000, 80, -2000)
	m8.heli.fm.reset(tpos, 0.0)
	m8.heli.fm.on_ground = false
	m8.heli.fm.engine_on = true
	m8.heli.fm.rpm = 1.0
	m8.heli.global_position = tpos
	m8.state = "patrol"
	var ms := player.missiles
	ms.ground_height = func(_p: Vector3) -> float: return 0.0
	ms.blast = battle.blast_at
	ms.hit_test = battle.bullet_step
	ms.air_hit = battle.missile_air_step
	var ppos := tpos + offset
	player.fm.reset(ppos, 0.0)
	player.fm.on_ground = false
	# nose on the Mi-8 from the sight (the missile flies down the sight line)
	var sight_at := ppos + Vector3(0, def_y(), 0)
	var xf := Transform3D(Basis.looking_at(m8.heli.aim_point() - sight_at, Vector3.UP), ppos)
	player.global_transform = xf
	var hits0 := m8.heli.damage.rounds_hit
	ms.fire()
	for i in int(40.0 / DT):
		player.global_transform = xf
		player.fm.pos = ppos
		player.fm.vel = Vector3.ZERO
		if ms.in_flight() > 0:
			# hovering still until the missile arrives (the sight stays where it was put)
			m8.heli.fm.pos = tpos
			m8.heli.fm.vel = Vector3.ZERO
			m8.heli.global_position = tpos
		ms.step(DT)
		battle._physics_process(DT)
		wing._physics_process(DT)
		for c: EnemyHeli in wing.crews:
			if is_instance_valid(c.heli):
				c.heli._physics_process(DT)
				c.heli._process(DT)
		if m8.state == "dead":
			break
	print("  %s: Mi-8 hit %d, integrity %.2f, %s" % [kind, m8.heli.damage.rounds_hit - hits0, m8.heli.damage.integrity(), m8.state])
	_check("%s missile brings the Mi-8 down (%s)" % [kind, m8.state], m8.state == "dead" and int(battle.tally.get("E Mi-8 shot down", 0)) == 1)


func def_y() -> float:
	return player.def.aim_point.y


func _hold_player(p: Vector3) -> void:
	player.fm.pos = p
	player.fm.vel = Vector3.ZERO
	player.fm.on_ground = true
	player.global_position = p


func _run(seconds: float, hold := Vector3(0, 0, 0)) -> void:
	for i in int(round(seconds / DT)):
		_hold_player(hold)
		battle._physics_process(DT)
		wing._physics_process(DT)
		for c: EnemyHeli in wing.crews:
			if is_instance_valid(c.heli):
				c.heli._physics_process(DT)
				c.heli._process(DT)
				c.heli.rockets._physics_process(DT)
				c.bullets.step(DT)


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1
