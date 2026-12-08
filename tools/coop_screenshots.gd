extends SceneTree
## Co-op screenshots (writes /tmp/shots/coop_*.png). Start a host without a window, then the
## client that takes the pictures:
##   godot --headless --path . --script res://tools/coop_screenshots.gd -- host &
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/coop_screenshots.gd -- client
## The host hovers its Black Hawk in front of the client's pad.

var role := "client"
var heli: Helicopter
var _hold := Vector3.INF


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	role = a[0] if not a.is_empty() else "client"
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


func _shot(name: String, frames := 20) -> void:
	for i in frames:
		await process_frame
	if role == "client":
		root.get_viewport().get_texture().get_image().save_png("/tmp/shots/coop_%s.png" % name)
		print("saved ", name)


func _wait_for(cond: Callable, seconds: float) -> void:
	var t := 0.0
	while t < seconds and not cond.call():
		await create_timer(0.1).timeout
		t += 0.1


func _main() -> void:
	var net := _net()
	net.change_scenes = false
	if role == "host":
		net.host("uh60")
		await _wait_for(func() -> bool: return net.players.size() == 2, 60.0)
		await create_timer(4.0).timeout
		net.start_game()
		_game()
		_hold = Vector3(-55, 14, -12)
		await _wait_for(func() -> bool: return net.players.size() < 2, 90.0)
		quit()
		return
	# client: the menu screens, then join and take pictures in the valley
	GameSettings.set_aircraft("uh1b")
	var title: Node = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	var ui: TitleScreen = title.get_node("UI/TitleScreen")
	await process_frame
	ui._on_pressed("start")
	await _shot("main_menu", 60)
	ui._on_pressed("coop")
	await _shot("choose")
	ui.coop._on_pressed("join")
	for k in "192.168.1.":
		ui.coop._on_pressed("key:" + k)
	net.found["192.168.1.40"] = {"name": "PILOT 1's game", "players": 1, "in_game": false, "seen": 1e12}
	await _shot("join")
	net.found.clear()
	ui.coop.ip_text = ""
	ui.coop._join("127.0.0.1")
	await _wait_for(func() -> bool: return net.players.size() == 2, 20.0)
	await _shot("lobby", 30)
	await _wait_for(func() -> bool: return net.in_game, 20.0)
	title.queue_free()
	await process_frame
	_game()
	await create_timer(6.0).timeout
	await _shot("in_flight_chase", 10)
	quit()


func _game() -> void:
	var w: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(w)
	heli = w.get_node("BlackHawk")
