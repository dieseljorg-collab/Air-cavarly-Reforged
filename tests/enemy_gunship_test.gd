extends SceneTree
## Enemy Mi-2URN gunships: godot --headless --path . --script res://tests/enemy_gunship_test.gd
## Needs models/mi2.glb (tools/licensed_models.sh decrypt <debug.keystore>). Flat ground.
## One Mi-2 at each capital on its own pad, armed with the NR-23 and 32 S-5. A Black Hawk near
## Nawabad: its Mi-2 starts up and makes cannon runs at it (hits, never rams). An aircraft on the
## ground near Mirzakhel gets rockets and cannon. Coalition rounds shoot one down: counted.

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
	Battlefield.hunters_default = false
	_check("the Mi-2 model is in the project (decrypt it first)", AircraftDef.by_id("mi2").available())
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
	wing.troop_lifts = false
	world.add_child(wing)
	wing.setup(battle, player, null, func(_p: Vector3) -> float: return 0.0)
	player_bullets = Bullets.new()
	player_bullets.hit_test = battle.bullet_step
	world.add_child(player_bullets)

	var mi2s: Array = wing.crews.filter(func(c: EnemyHeli) -> bool: return c is EnemyGunship)
	_check("a Mi-2 at each capital (%d of %d crews)" % [mi2s.size(), wing.crews.size()], mi2s.size() == 2 and wing.crews.size() == 5)
	var naw: EnemyGunship = mi2s.filter(func(c: EnemyHeli) -> bool: return c.capital["name"] == "Nawabad")[0]
	var mir: EnemyGunship = mi2s.filter(func(c: EnemyHeli) -> bool: return c.capital["name"] == "Mirzakhel")[0]
	var h := naw.heli
	_check("armed as the Mi-2URN: NR-23 with 100 rounds, 32 rockets, no door guns",
			h.cannon.fitted() and h.cannon.ammo == 100 and h.rockets.left == 32 and h.guns.guns.is_empty())
	_check("its cannon muzzle comes from the model", h.model.find_child("Mi2_Cannon_Muzzle", true, false) != null)
	_check("called MI-2 in messages", naw.short_name() == "MI-2")
	# the Mi-8s out of the way: this is the Mi-2's test
	for c: EnemyHeli in wing.crews.duplicate():
		if not c is EnemyGunship:
			battle.air_targets.erase(c.heli)
			c.heli.queue_free()
			wing.crews.erase(c)
	_run(3.0)
	_check("parked, engines off", naw.state == "parked" and not h.fm.engine_on)

	# a Black Hawk hovering 2 km south of Nawabad
	var hold := Vector3(3500, 90, -1300)
	_hold_player(hold, false)
	var t := 0.0
	var hits0 := player.damage.rounds_hit
	var closest := INF
	var states := {}
	while t < 240.0 and player.damage.rounds_hit - hits0 < 3:
		_run(1.0, hold, false)
		t += 1.0
		states[naw.state] = true
		if naw.airborne():
			closest = minf(closest, h.global_position.distance_to(player.global_position))
	print("  after %d s: %s, cannon shots %d, player hit %d times, closest %.0f m, states %s" % [t, naw.state, h.cannon.shots, player.damage.rounds_hit - hits0, closest, states.keys()])
	_check("it took off and went for the Black Hawk with the cannon (%d shots)" % h.cannon.shots, h.cannon.shots > 0 and states.has("guns"))
	_check("and hit it (%d hits in %d s)" % [player.damage.rounds_hit - hits0, t], player.damage.rounds_hit - hits0 >= 2)
	_check("breaking away before ramming (closest %.0f m)" % closest, closest > 60.0)
	_check("never further than the leash from home", Vector2(h.fm.pos.x - 3500, h.fm.pos.z + 3300).length() < EnemyHeli.LEASH + 300.0)

	# the Black Hawk's gunner answers with .50 rounds
	var before := h.damage.rounds_hit
	for i in 400:
		var from := player.global_position + Vector3(0, -1, 0)
		var aim := h.aim_point()
		var dir := Ballistics.aim_dir(from, aim + h.fm.vel * Ballistics.flight_time("127x99", from.distance_to(aim)), "127x99")
		player_bullets.fire(from, dir, Vector3.ZERO, false, "127x99")
		_run(0.1, hold, false)
		if naw.state == "dead":
			break
	print("  Mi-2 took %d hits, integrity %.2f, state %s" % [h.damage.rounds_hit - before, h.damage.integrity(), naw.state])
	_check("coalition rounds hit the Mi-2 (%d)" % (h.damage.rounds_hit - before), h.damage.rounds_hit - before > 5)
	for z in h.damage.zones:
		h.damage.damage_zone(z, 99999.0)
	_run(40.0, hold, false)
	_check("shot down: counted (%s)" % str(battle.tally.get("E Mi-2 shot down", 0)),
			int(battle.tally.get("E Mi-2 shot down", 0)) == 1 and naw.state == "dead" and not battle.air_targets.has(h))
	_check("a replacement Mi-2 is due on its pad", wing._respawn.size() == 1 and wing._respawn[0][1] == EnemyAirWing.GUNSHIP_PAD)

	# a Black Hawk sitting on the ground 1.6 km from Mirzakhel's heliport: rockets and cannon
	var pos := Vector3(-3460 + 1100, 0.0, 2540 + 1150)
	_hold_player(pos, true)
	var booms: Array = []
	mir.heli.rockets.exploded.connect(func(at: Vector3) -> void: booms.append(at))
	t = 0.0
	while t < 300.0 and booms.size() < 6:
		_run(1.0, pos, true)
		t += 1.0
	var near := 0
	for b: Vector3 in booms:
		if Vector2(b.x - pos.x, b.z - pos.z).length() < 100.0:
			near += 1
	print("  rockets: %d, within 100 m: %d, after %d s, state %s, misses %s" % [booms.size(), near, t, mir.state, booms.map(func(b: Vector3) -> int: return int(Vector2(b.x - pos.x, b.z - pos.z).length()))])
	_check("Mirzakhel's Mi-2 makes a rocket pass at the landed aircraft (%d)" % booms.size(), booms.size() >= 4)
	# S-5s from a small, light Mi-2 at ~1 km scatter: most within 100 m (the Mi-8 manages 60)
	_check("and they land near it (%d of %d within 100 m)" % [near, booms.size()], near * 2 >= booms.size())

	print("enemy gunship test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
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
