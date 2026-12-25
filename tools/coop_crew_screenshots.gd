extends SceneTree
## Pictures of two players in one helicopter (writes /tmp/shots/crew_*.png): the host flies `aircraft`,
## the client is its gunner. Start both, each with a window:
##   xvfb-run -a godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/coop_crew_screenshots.gd -- host uh60 &
##   xvfb-run -a godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/coop_crew_screenshots.gd -- client uh60

var role := "client"
var aircraft := "uh60"
var heli: Helicopter
var world: Node3D
var _hold := Vector3.INF


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	role = a[0]
	aircraft = a[1]
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	physics_frame.connect(func() -> void:
		if heli and _hold != Vector3.INF:
			heli.fm.pos = _hold
			heli.fm.vel = Vector3.ZERO
			heli.fm.basis = Basis(Vector3.UP, deg_to_rad(-35.0))
			heli.fm.on_ground = false
			heli.fm.engine_on = true
			heli.fm.rpm = 1.0
			heli.fm.collective = 0.55)
	_main.call_deferred()


func _net() -> NetSession:
	return root.get_node("Net") as NetSession


func _shot(name: String, frames := 10) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/crew_%s_%s_%s.png" % [aircraft, role, name])
	print("saved ", name)


func _wait_for(cond: Callable, seconds: float) -> void:
	var t := 0.0
	while t < seconds and not cond.call():
		await create_timer(0.1).timeout
		t += 0.1


func _main() -> void:
	var net := _net()
	net.change_scenes = false
	GameSettings.set_aircraft(aircraft if role == "host" else "uh1y")
	var title: Node = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	var ui: TitleScreen = title.get_node("UI/TitleScreen")
	await process_frame
	ui._on_pressed("start")
	ui._on_pressed("coop")
	if role == "host":
		ui.coop._on_pressed("host")
	else:
		await create_timer(3.0).timeout
		ui.coop._on_pressed("join")
		ui.coop._join("127.0.0.1")
	await _wait_for(func() -> bool: return net.players.size() == 2, 60.0)
	if role == "client":
		await _shot("lobby_before", 20)
		net.set_crew(1)
	await _wait_for(func() -> bool: return net.crew_of(1).size() == 1, 60.0)
	await _shot("lobby_after", 20)
	if role == "host":
		await create_timer(5.0).timeout
		net.start_game()
	await _wait_for(func() -> bool: return net.in_game, 60.0)
	title.queue_free()
	await process_frame
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	heli = world.get_node("BlackHawk")
	if role == "host":
		_hold = Vector3(-55, 14, -12)
		await _wait_for(func() -> bool: return heli.guns.feeds.size() > 0, 90.0)
		await create_timer(12.0).timeout
		await _shot("pilot")
		heli.controls.menu_open = true
		await _shot("menu")
		await _wait_for(func() -> bool: return net.players.size() < 2, 90.0)
		quit()
		return
	await create_timer(6.0).timeout
	await _shot("seat")
	if aircraft == "uh60":
		heli.guns.current().yaw = 0.3
		heli.guns.trigger = true
		var hold := func() -> void: heli.guns.trigger = true
		physics_frame.connect(hold)
		await create_timer(2.0).timeout
		await _shot("firing", 4)
		physics_frame.disconnect(hold)
	heli.controls.menu_open = true
	await _shot("menu")
	heli.controls.menu_open = false
	heli.guns.set_station("")
	heli.set_sight(false)
	await create_timer(1.5).timeout
	await _shot("looking_out")
	quit()
