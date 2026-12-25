extends SceneTree
## Two players in one helicopter (CoopCrew), over a real connection: two copies of the game on this
## machine (tools/coop_crew_test.sh runs all three ways):
##   godot --headless --path . --script res://tests/coop_crew_test.gd -- host door   (and: client door)
##  door:  the host flies a Black Hawk, the client is its door gunner.
##  sight: the host flies an Apache, the client has the sight, the gun and the Hellfires.
##  host:  the client flies a Black Hawk with the host as gunner, then leaves: the host flies on.

const AT := Vector3(140, 0, -220)
const WAIT := 25.0

var role := "host"
var way := "door"
var fails := 0
var world: Node3D
var heli: Helicopter
var _hold := Vector3.INF
var _turn := 0.0
var _man: SoldierBrain


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	role = a[0]
	way = a[1]
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print("[%s %s] %s %s" % [way, role, "PASS" if ok else "FAIL", what])
	if not ok:
		fails += 1


func _net() -> NetSession:
	return root.get_node("Net") as NetSession


func _until(cond: Callable, seconds := WAIT) -> bool:
	var t := 0.0
	while t < seconds and not cond.call():
		await create_timer(0.1).timeout
		t += 0.1
	return cond.call()


func _crew() -> CoopCrew:
	return (world.get_node("Coop") as CoopWorld).crew


func _other() -> int:
	for id in _net().players:
		if id != _net().my_id():
			return id
	return 0


func _main() -> void:
	var net := _net()
	net.change_scenes = false
	net.port += 1 + ["door", "sight", "host"].find(way)
	create_timer(170.0).timeout.connect(func() -> void:
		_check("done in time", false)
		quit(1))
	physics_frame.connect(func() -> void:
		if heli and _hold != Vector3.INF and not heli.remote:
			heli.fm.pos = _hold
			heli.fm.basis = Basis(Vector3.UP, _turn)
			heli.fm.vel = Vector3.ZERO
			heli.fm.on_ground = false
			heli.fm.engine_on = true
			heli.fm.rpm = 1.0)
	var flies := "ah64" if way == "sight" else "uh60"
	var pilot := (role == "host") != (way == "host")
	var mine := flies if pilot else "uh1y"
	GameSettings.set_aircraft(mine)
	if role == "host":
		_check("the game opens", net.host(mine) == "")
		_check("the client joins", await _until(func() -> bool: return net.players.size() == 2))
	else:
		await create_timer(1.0).timeout
		net.join("127.0.0.1", mine)
		await _until(func() -> bool: return net.players.size() == 2)
	if net.players.size() < 2:
		quit(1)
		return
	if not pilot:
		net.set_crew(_other())
	else:
		await _until(func() -> bool: return net.crew_of(net.my_id()).size() == 1)
		_check("nobody can be the gunner of his own gunner", not net.can_join_crew(net.my_id(), _other()))
	_check("one is the other's gunner", await _until(func() -> bool: return net.crew_of(net.my_id() if pilot else _other()).size() == 1))
	if role == "host":
		await create_timer(0.5).timeout
		net.start_game()
	await _until(func() -> bool: return net.in_game)
	world = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(world)
	heli = world.get_node("BlackHawk") as Helicopter
	if pilot:
		_hold = AT + Vector3(0, 40.0 + world.call("ground_height", AT), 0)
	_check("we sit in the %s" % flies, heli.def.id == flies and heli.riding != pilot)
	_check("nobody is drawn twice", (world.get_node("Coop") as CoopWorld).puppets.size() == (0 if pilot else 1))
	if pilot:
		await _pilot()
	else:
		await _gunner()
	print("[%s %s] FAILURES: %d" % [way, role, fails])
	net.leave()
	quit(1 if fails > 0 else 0)


func _pilot() -> void:
	var battle := world.get_node("Battlefield") as Battlefield
	var gun: DoorGunner = heli.guns.guns["L"]
	if way == "door":                        # somebody to shoot at, standing in the open near us
		var men := battle.soldiers.filter(func(s: SoldierBrain) -> bool: return s.team == SoldierBrain.ENEMY and s.alive() and s.on_ground())
		_man = men[0]
		var stand := AT + Vector3(-60, 0, -90)
		stand.y = world.call("ground_height", stand)
		physics_frame.connect(func() -> void:
			if _man.alive():
				_man.pos = stand)
	var seat := "S" if way == "sight" else "L"
	_check("the gunner has his seat", await _until(func() -> bool: return heli.guns.taken.has(seat)))
	_check("our own crew keeps off his gun", not heli.guns.crew_on("L"))
	if way == "sight":
		heli.set_sight(true)
		_check("the sight is his, not ours", not heli.controls.sight_mode)
		_check("his missile flies on our screen", await _until(func() -> bool: return heli.missiles.in_flight() == 1, 40.0))
		_check("and is off our rails", await _until(func() -> bool: return heli.missiles.left == heli.def.missile_muzzles.size() - 1))
		var truck: VehicleBrain = battle.motor_pool.vehicles[int(await _target_vehicle(battle))]
		_check("it does its damage here (%s)" % truck.kind, await _until(func() -> bool: return truck.destroyed, 30.0))
		_check("then it is gone", await _until(func() -> bool: return heli.missiles.in_flight() == 0, 5.0))
	else:
		heli.guns.next_station()
		_check("GUNNER takes us to the other gun", heli.guns.station == "R")
		heli.guns.set_station("")
		_check("his gun turns here as he turns it", await _until(func() -> bool: return absf(gun.yaw - 0.4) < 0.03 and absf(gun.pitch + 0.2) < 0.03))
		_check("it fires here", await _until(func() -> bool: return gun.firing, 40.0))
		_check("we see its tracers", await _until(func() -> bool: return heli.guns.copies.count() > 0))
		_check("the rounds come off our load", await _until(func() -> bool: return gun.ammo < gun.rounds_per_gun - 20))
		await _until(func() -> bool: return not gun.firing)
		await create_timer(1.0).timeout
		print("[%s %s] ammo %d" % [way, role, gun.ammo])
	if role == "host":
		if way == "door":
			_check("his rounds hurt the enemy", await _until(func() -> bool: return not _man.alive() or _man.health < 100.0, 30.0))
	# damage to our aircraft
	heli.damage.damage_zone(heli.damage.zone("engine_1"), 9999.0)
	heli.damage.fuel *= 0.5
	await create_timer(3.0).timeout
	# turn: he turns with us
	_turn = 1.0
	await create_timer(3.0).timeout
	if way == "host":
		return                               # we leave in the air; he flies on
	if way == "door":
		_hold = Vector3.INF
		heli.controls.action.emit("reset")
	# he goes back to his own helicopter
	_check("the gunner gets his own helicopter", await _until(func() -> bool:
		return (world.get_node("Coop") as CoopWorld).puppets.size() == 1, 40.0))
	_check("it is the one he picked", (world.get_node("Coop") as CoopWorld).puppets.values()[0].def.id == "uh1y")
	_check("his gun is the crew's again", heli.guns.taken.is_empty() and heli.guns.feeds.is_empty())
	await create_timer(1.0).timeout


## The index of the enemy vehicle to shoot at: both games pick the same one.
func _target_vehicle(battle: Battlefield) -> int:
	await _until(func() -> bool: return battle.motor_pool.vehicles.size() > 5)
	var best := -1
	for i in battle.motor_pool.vehicles.size():
		var v: VehicleBrain = battle.motor_pool.vehicles[i]
		if v.team == SoldierBrain.ENEMY and v.id < battle.motor_pool.vehicles.size() and (best < 0 or v.id < battle.motor_pool.vehicles[best].id):
			best = i
	return best


## No hill between us and `at`.
func _in_view(at: Vector3) -> bool:
	for k in range(1, 40):
		var p := heli.global_position.lerp(at, k / 40.0)
		if p.y < float(world.call("ground_height", p)) + 0.3:
			return false
	return true


func _gunner() -> void:
	var battle := world.get_node("Battlefield") as Battlefield
	var controls := heli.controls
	_check("we get a seat at once", await _until(func() -> bool: return _crew().my_station() == ("S" if way == "sight" else "L")))
	_check("no flight controls, no pilot's weapons", controls.crew_seat and not controls.rockets_fitted and controls.weapon_buttons.is_empty())
	controls.action.emit("engine")
	var over: Vector3 = AT + Vector3(0, 40.0 + float(world.call("ground_height", AT)), 0)
	_check("we are where the pilot flies", await _until(func() -> bool: return heli.global_position.distance_to(over) < 2.0))
	await create_timer(0.5).timeout
	var cam := root.get_viewport().get_camera_3d()
	_check("we look out of the aircraft (%.1f m)" % cam.global_position.distance_to(heli.global_position), cam.global_position.distance_to(heli.global_position) < 6.0)
	var gun: DoorGunner = heli.guns.guns["L"]
	if way == "sight":
		var v: VehicleBrain = battle.motor_pool.vehicles[int(await _target_vehicle(battle))]
		await create_timer(2.0).timeout
		# the sight is laid on it by hand: the hills are in the way of a real look
		heli.missiles.target_point = func() -> Vector3: return v.pos + Vector3.UP
		heli.missiles.ground_height = func(_p: Vector3) -> float: return -500.0
		heli.missiles.hit_test = func(a: Vector3, b: Vector3) -> bool:
			return Geometry3D.get_closest_point_to_segment(v.pos + Vector3.UP, a, b).distance_to(v.pos) < 2.0
		_check("a missile goes", heli.missiles.fire() == "")
		_check("its count holds with the pilot's", heli.missiles.left == heli.def.missile_muzzles.size() - 1)
		await create_timer(1.5).timeout
		_check("and still does when he has answered", heli.missiles.left == heli.def.missile_muzzles.size() - 1)
		_check("the target is gone here too", await _until(func() -> bool: return v.destroyed, 30.0))
	else:
		gun.yaw = 0.4
		gun.pitch = -0.2
		await create_timer(3.0).timeout
		# hold the trigger, and send a few rounds straight at a man (the gun points at nothing)
		var fire := InputEventScreenTouch.new()
		fire.pressed = true
		fire.position = Vector2(root.get_visible_rect().size.x * 0.87, root.get_visible_rect().size.y * 0.34)
		root.push_input(fire, true)
		await create_timer(2.0).timeout
		_check("our gun fires", gun.firing)
		fire.pressed = false
		root.push_input(fire, true)
		await create_timer(1.0).timeout
		_check("no longer", not gun.firing)
		_check("the pilot's count and ours agree (%d fired, %d left)" % [heli.guns.spent["L"], gun.ammo],
			heli.guns.spent["L"] > 20 and gun.ammo == gun.rounds_per_gun - heli.guns.spent["L"])
		if way == "door":
			var near: Array = battle.soldiers.filter(func(s: SoldierBrain) -> bool: return s.team == SoldierBrain.ENEMY and s.alive() and s.on_ground() and _in_view(s.pos + Vector3.UP))
			near.sort_custom(func(a: SoldierBrain, b: SoldierBrain) -> bool: return a.pos.distance_to(heli.global_position) < b.pos.distance_to(heli.global_position))
			var man: SoldierBrain = near[0]
			print("[%s %s] a man %.0f m away" % [way, role, man.pos.distance_to(heli.global_position)])
			for k in 20:
				var to := man.pos + Vector3.UP
				var from := heli.global_position + (to - heli.global_position).normalized() * 8.0
				(world.get_node("Bullets") as Bullets).fire(from, Ballistics.aim_dir(from, to, "762x51", Vector3.ZERO, 3, 869.0), Vector3.ZERO, true)
				await create_timer(0.1).timeout
	_check("our engine is shot out when the pilot's is", await _until(func() -> bool: return heli.damage.zone("engine_1").hp <= 0.0, 60.0))
	_check("and his fuel is ours", heli.damage.fuel < heli.damage.fuel_capacity * 0.6)
	_check("we turn with him", await _until(func() -> bool: return absf(heli.fm.basis.get_euler().y - 1.0) < 0.05))
	if way != "host":
		if way == "door":
			_check("we land with him", await _until(func() -> bool: return heli.is_landed()))
			_check("MENU offers our own helicopter", not controls.hidden_buttons.has("seat") and controls.labels["seat"] == "FLY MY OWN")
			controls.action.emit("seat")
		else:
			controls.action.emit("seat")
			_check("not in the air", controls.message.begins_with("LAND FIRST"))
			_net().set_crew(0)
		_check("the host gives it", await _until(func() -> bool: return _net().pilot_of(_net().my_id()) == 0))
		# the game would load the world again now; here we only send where the new one stands
		await create_timer(6.0).timeout
		return
	# the pilot leaves
	var riders := battle.aboard(battle.squads[1])
	_check("his squad rides with us (%d), and none of ours" % riders, riders == 8 and battle.aboard() == 0)
	_check("the pilot leaves", await _until(func() -> bool: return _net().players.size() == 1, 40.0))
	await create_timer(0.5).timeout
	_check("we have the controls", not heli.riding and not heli.remote and not controls.crew_seat and controls.rockets_fitted == not heli.def.rocket_muzzles.is_empty())
	_check("still in the air, holding the hover", not heli.fm.on_ground and heli.hover.engaged and heli.global_position.distance_to(over) < 30.0)
	_check("in the same shot-up aircraft", heli.def.id == "uh60" and heli.damage.zone("engine_1").hp <= 0.0)
	_check("the squad is ours now (%d)" % battle.aboard(), battle.aboard() == riders and battle.squads.size() == 1)
	_check("with the crew, the cockpit and the ground crew of a pilot", heli.guns.crew != null and world.has_node("FullPit") and world.has_node("MyCrew"))
	await create_timer(4.0).timeout
	_check("and it keeps flying (%.0f m up)" % (heli.global_position.y - over.y + 40.0), not heli.fm.crashed and heli.fm.engine_on)
