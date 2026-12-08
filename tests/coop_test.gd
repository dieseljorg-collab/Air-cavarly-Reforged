extends SceneTree
## Co-op over a real network connection: two copies of the game on this machine, a host and a
## client, talking over ENet on localhost. Run both (tools/coop_test.sh does):
##   godot --headless --path . --script res://tests/coop_test.gd -- host
##   godot --headless --path . --script res://tests/coop_test.gd -- client
## Add "relay" after the role to play through the internet relay (AA_RELAY_URL, e.g. a local
## relay/node_server.js) with a game code instead of ENet; tools/coop_test.sh relay does.
## Host flies the Black Hawk, client the Huey. Checks:
##  1. The client joins the lobby, the host starts, both load the valley.
##  2. Each sees the other's helicopter, where the other one put it.
##  3. The client sees the host's battle: soldiers, vehicles, enemies left per site.
##  4. The client's door-gun rounds, fired at an enemy, kill or wound it on the host, and the
##     client sees that happen.
##  5. Enemies shoot at the client's aircraft (the host traces the rounds, the client takes the
##     damage).
##  6. The client's rockets explode on the host (as the client's blast).

const HOLD_HOST := Vector3(140, 0, -220)     # the host parks its aircraft here (+ ground, 40 m up)
const PORT_WAIT := 20.0

var role := "host"
var relay := false
const CODE_FILE := "/tmp/aa_coop_code.txt"
var fails := 0
var world: Node3D
var heli: Helicopter
var _hold := Vector3.INF
var _hits := 0
var _client_blasts := 0


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	role = args[0] if not args.is_empty() else "host"
	relay = args.has("relay")
	_main.call_deferred()


func _check(what: String, ok: bool) -> int:
	print("[%s] %s %s" % [role, "PASS" if ok else "FAIL", what])
	return 0 if ok else 1


func _net() -> NetSession:
	return root.get_node("Net") as NetSession


func _wait(seconds: float) -> void:
	await create_timer(seconds).timeout


## Wait until `cond` is true, up to `seconds`. Returns whether it came true.
func _until(cond: Callable, seconds: float) -> bool:
	var t := 0.0
	while t < seconds:
		if cond.call():
			return true
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()


func _main() -> void:
	var net := _net()
	net.change_scenes = false
	physics_frame.connect(_hold_aircraft)
	if role == "host":
		GameSettings.set_aircraft("uh60")
		fails += _check("host opens the game", net.host("uh60", relay) == "")
		if relay:
			fails += _check("relay gives a game code", await _until(func() -> bool: return net.game_code().length() == 6, PORT_WAIT))
			var f := FileAccess.open(CODE_FILE, FileAccess.WRITE)
			f.store_string(net.game_code())
			f.close()
		fails += _check("client joins the lobby", await _until(func() -> bool: return net.players.size() == 2, PORT_WAIT))
		await _wait(0.5)
		net.start_game()
		_load_world()
		await _host_checks()
	else:
		GameSettings.set_aircraft("uh1b")
		await _wait(1.0)
		if relay:
			await _until(func() -> bool: return FileAccess.file_exists(CODE_FILE), PORT_WAIT)
			var c := FileAccess.get_file_as_string(CODE_FILE)
			DirAccess.remove_absolute(CODE_FILE)
			fails += _check("wrong code is refused", net.join_code("000000" if c != "000000" else "111111", "uh1b") == "")
			await _until(func() -> bool: return not net.active, PORT_WAIT)
			print("[client] refusal: ", net.notice)
			fails += _check("refusal says why", net.notice.contains("No game with that code"))
			fails += _check("client connects with the code", net.join_code(c, "uh1b") == "")
		else:
			fails += _check("client connects", net.join("127.0.0.1", "uh1b") == "")
		fails += _check("client is in the lobby (2 players)", await _until(func() -> bool: return net.players.size() == 2, PORT_WAIT))
		fails += _check("host starts the game", await _until(func() -> bool: return net.in_game, PORT_WAIT))
		_load_world()
		await _client_checks()
	print("[%s] FAILURES: %d" % [role, fails])
	net.leave()
	quit(1 if fails > 0 else 0)


func _load_world() -> void:
	var scene: PackedScene = load("res://scenes/main.tscn")
	world = scene.instantiate()
	root.add_child(world)
	heli = world.get_node("BlackHawk") as Helicopter
	print("[%s] world loaded, flying %s at %s" % [role, heli.def.id, heli.spawn])


func _coop() -> CoopWorld:
	return world.get_node("Coop") as CoopWorld


## Keep our aircraft parked in the air at _hold (tests can't fly it by hand).
func _hold_aircraft() -> void:
	if heli == null or _hold == Vector3.INF:
		return
	heli.fm.pos = _hold
	heli.fm.vel = Vector3.ZERO
	heli.fm.on_ground = false


func _other() -> Helicopter:
	var c := _coop()
	return null if c.puppets.is_empty() else c.puppets.values()[0]


# --- host --------------------------------------------------------------------------------------
func _host_checks() -> void:
	var net := _net()
	var battle := world.get_node("Battlefield") as Battlefield
	var coop := _coop()
	fails += _check("host runs the battle (not a mirror)", not battle.mirror)
	battle.blast.connect(func(_at: Vector3) -> void:
		if coop._blast_origin != 0:
			_client_blasts += 1)
	fails += _check("host sees the client's helicopter", await _until(func() -> bool: return _other() != null and _other().visible, 15.0))
	var other := _other()
	if other:
		fails += _check("it is a Huey", other.def.id == "uh1b")
		fails += _check("enemies target it too", (world.get_node("AirDefense") as AirDefense).targets.has(other))
	_hold = HOLD_HOST + Vector3(0, 40.0 + world.call("ground_height", HOLD_HOST), 0)
	var enemies_before := _count_down(battle)
	# the client does its part; we wait and watch
	var killed := await _until(func() -> bool: return _count_down(battle) > enemies_before, 40.0)
	fails += _check("the client's rounds hurt enemies here (%d down)" % _count_down(battle), killed)
	var blasts := await _until(func() -> bool: return _client_blasts > 0, 30.0)
	fails += _check("the client's rockets exploded here as its blasts (%d)" % _client_blasts, blasts)
	fails += _check("the client is still connected", net.players.size() == 2)
	await _wait(1.0)


func _count_down(battle: Battlefield) -> int:
	var n := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and not s.alive():
			n += 1
	return n


# --- client ------------------------------------------------------------------------------------
func _client_checks() -> void:
	var battle := world.get_node("Battlefield") as Battlefield
	var coop := _coop()
	fails += _check("client battle is a mirror", battle.mirror)
	fails += _check("no air defence of its own", world.get_node_or_null("AirDefense") == null)
	heli.hit_taken.connect(func(_p: Vector3, _z: Array) -> void: _hits += 1)

	fails += _check("client sees the host's helicopter", await _until(func() -> bool: return _other() != null and _other().visible, 15.0))
	var host_heli := _other()
	if host_heli:
		fails += _check("it is a Black Hawk", host_heli.def.id == "uh60")
		var want := HOLD_HOST + Vector3(0, 40.0 + world.call("ground_height", HOLD_HOST), 0)
		var there := await _until(func() -> bool: return host_heli.global_position.distance_to(want) < 2.0, 15.0)
		fails += _check("and it is where the host parked it (%.1f m off)" % host_heli.global_position.distance_to(want), there)

	fails += _check("the host's soldiers arrive", await _until(func() -> bool: return battle.soldiers.size() > 20, 10.0))
	var enemies := battle.soldiers.filter(func(s: SoldierBrain) -> bool: return s.team == SoldierBrain.ENEMY)
	var friends := battle.soldiers.filter(func(s: SoldierBrain) -> bool: return s.team == SoldierBrain.FRIENDLY)
	print("[client] mirrored %d soldiers (%d enemy, %d friendly), %d vehicles, sites %s" % [
		battle.soldiers.size(), enemies.size(), friends.size(), battle.motor_pool.vehicles.size(), str(battle._mirror_left)])
	fails += _check("enemies and the host's squad are both there", enemies.size() > 10 and friends.size() >= 8)
	fails += _check("vehicles too", battle.motor_pool.vehicles.size() > 0)
	fails += _check("enemies left per site", not battle._mirror_left.is_empty() and battle._enemies_left() > 0)
	var riding := friends.filter(func(s: SoldierBrain) -> bool: return s.state == SoldierBrain.State.RIDING)
	if not riding.is_empty() and host_heli:
		var node := battle.nodes[riding[0].id] as Node3D
		await _wait(0.3)
		fails += _check("the host's squad sits in the host's cabin (%.1f m from it)" % node.global_position.distance_to(host_heli.global_position),
			node.global_position.distance_to(host_heli.global_position) < 4.0)

	# 4. shoot an enemy from right above
	var target: SoldierBrain = null
	for s: SoldierBrain in enemies:
		if s.alive() and s.on_ground():
			target = s
			break
	fails += _check("an enemy on the ground to shoot at", target != null)
	if target:
		_hold = target.pos + Vector3(0, 22.0, 0)
		await _wait(1.0)                   # the host must see us there before our rounds count
		var bullets := world.get_node("Bullets") as Bullets
		for k in 12:
			var head := target.pos + Vector3(0, 1.0, 0)
			var from := head + Vector3(0, 18.0, 0)
			bullets.fire(from, (head - from).normalized(), Vector3.ZERO, k % 3 == 0)
			await _wait(0.15)
		var down := await _until(func() -> bool: return not target.alive(), 10.0)
		fails += _check("the enemy we shot is down on the host too (%s)" % target.state_name(), down)
		# 5. the enemy shoots back while we hover over them
		fails += _check("enemy rounds hit our aircraft (%d hits, integrity %.2f)" % [_hits, heli.damage.integrity()],
			await _until(func() -> bool: return _hits > 0, 20.0))
		fails += _check("the host's enemy tracers fly on our screen too", coop._seen_rounds != null)
		# 6. rockets
		heli.rockets.fire_pair()
	fails += _check("the host is still there", _net().active and _net().players.size() == 2)
	# stay until the host has finished its checks and leaves
	fails += _check("the host ends the session", await _until(func() -> bool: return not _net().active, 40.0))
