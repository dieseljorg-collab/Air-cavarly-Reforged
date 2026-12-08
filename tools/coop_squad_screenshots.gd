extends SceneTree
## Co-op squad screenshots (writes /tmp/shots/coop_squad_*.png): the client lands its Huey, its
## own squad gets out (run by the host's game) and is picked up again. Start the host first:
##   godot --headless --path . --script res://tools/coop_squad_screenshots.gd -- host &
##   VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/coop_squad_screenshots.gd -- client

const LZ := Vector3(-380, 0, -420)

var role := "client"
var heli: Helicopter
var world: Node3D
var _hold := Vector3.INF
var _landed := true


func _initialize() -> void:
	var a := OS.get_cmdline_user_args()
	role = a[0] if not a.is_empty() else "client"
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	physics_frame.connect(func() -> void:
		if heli and _hold != Vector3.INF:
			heli.fm.pos = _hold
			heli.fm.vel = Vector3.ZERO
			heli.fm.basis = Basis(Vector3.UP, deg_to_rad(-35.0))
			heli.fm.on_ground = _landed
			heli.fm.engine_on = true
			heli.fm.rpm = 1.0
			heli.fm.collective = 0.1 if _landed else 0.55)
	_main.call_deferred()


func _net() -> NetSession:
	return root.get_node("Net") as NetSession


func _shot(name: String, frames := 20) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/coop_squad_%s.png" % name)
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
		GameSettings.set_aircraft("uh60")
		net.host("uh60")
		await _wait_for(func() -> bool: return net.players.size() == 2, 60.0)
		await create_timer(1.0).timeout
		net.start_game()
		_game()
		_landed = false
		_hold = Vector3(-120, 40, 40)
		await _wait_for(func() -> bool: return net.players.size() < 2, 120.0)
		quit()
		return
	GameSettings.set_aircraft("uh1b")
	await create_timer(1.0).timeout
	net.join("127.0.0.1", "uh1b")
	await _wait_for(func() -> bool: return net.in_game, 30.0)
	_game()
	_hold = LZ + Vector3(0, world.call("ground_height", LZ), 0)
	var battle := world.get_node("Battlefield") as Battlefield
	await _wait_for(func() -> bool: return battle.soldiers.size() > 20, 15.0)
	await create_timer(3.0).timeout
	await _shot("aboard", 10)
	heli.controls.action.emit("drop")
	await create_timer(7.0).timeout
	await _shot("dropped", 10)
	heli.controls.action.emit("drop")          # PICK UP
	await create_timer(3.0).timeout
	await _shot("pickup", 10)
	net.leave()
	quit()


func _game() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	heli = world.get_node("BlackHawk")
