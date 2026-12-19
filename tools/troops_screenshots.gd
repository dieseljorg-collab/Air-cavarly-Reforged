extends SceneTree
## Screenshots of REQUEST TROOPS and the wingman aircraft picker (writes /tmp/shots/troops_*.png):
## SETTINGS with the AIRCRAFT button, the AI WINGMEN list, HAWK 3's aircraft list, then the
## Chinook at the FOB: MENU > CREW with REQUEST TROOPS, troops walking up the ramp, a full cabin.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/troops_screenshots.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 10) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/troops_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	GameSettings.set_aircraft("ch47")
	GameSettings.wingmen = 2
	GameSettings.set_wingman(1, "ch47", "lift")
	var scene: Node = load("res://scenes/title.tscn").instantiate()
	root.add_child(scene)
	var ui: TitleScreen = scene.get_node("UI/TitleScreen")
	await process_frame
	ui._on_pressed("start")
	ui._on_pressed("settings")
	await _shot("settings", 40)
	ui._on_pressed("wing_aircraft")
	await _shot("wingmen_list")
	ui.wing_picker._on_pressed("pick:slot1")
	await _shot("wingman_aircraft")
	scene.queue_free()
	await process_frame

	var world: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 5:
		await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var controls: TouchControls = heli.controls
	var battle: Battlefield = world.get_node("Battlefield")
	for i in 120:
		await physics_frame
	controls.menu_open = true
	controls.set_menu_tab("crew")
	await _shot("menu_crew")
	controls.action.emit("troops")
	controls.action.emit("troops")
	controls.action.emit("troops")
	await _shot("menu_after", 5)
	controls.menu_open = false
	for i in 240:
		await physics_frame
	await _shot("walking", 2)
	for i in 900:
		await physics_frame
		if battle.aboard() >= 20:
			break
	var cam := heli.get_node_or_null("HeliCamera")
	await _shot("aboard_%d" % battle.aboard(), 30)
	quit()
