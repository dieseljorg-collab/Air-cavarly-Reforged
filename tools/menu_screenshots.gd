extends SceneTree
## Screenshots of the helicopter MENU (writes /tmp/shots/menu_*.png). Optional prefix after --:
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/menu_screenshots.gd -- after
var world: Node3D
var prefix := "menu"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		prefix = "menu_" + args[0]
	GameSettings.ensure_loaded()
	if args.size() > 1:
		GameSettings.aircraft_id = args[1]
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/%s_%s.png" % [prefix, name])
	print("saved ", name)


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _main() -> void:
	await _wait(5)
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	var controls: TouchControls = heli.controls
	for i in 120:
		await physics_frame
	await _save("closed")
	controls.menu_open = true
	await _wait(5)
	await _save("open")
	if controls.has_method("set_menu_tab"):
		for t in ["doors", "crew", "sensors", "lights", "game"]:
			controls.call("set_menu_tab", t)
			await _wait(5)
			await _save("tab_" + t)
	# free flight: PLAY AS MARINE, then the Marine's radio with TAKE THE CONTROLS
	controls.menu_open = false
	controls.action.emit("marine")
	for i in 90:
		await physics_frame
	await _save("marine")
	var ui := world.find_children("*", "MarineControls", true, false)
	if not ui.is_empty():
		(ui[0] as MarineControls).radio_open = true
		await _wait(5)
		await _save("marine_radio")
	quit()
