extends SceneTree
## Screenshots of the title screen and main menu (writes /tmp/shots/title_*.png):
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/title_screenshots.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 20) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/title_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	var t0 := Time.get_ticks_msec()
	var scene: Node = load("res://scenes/title.tscn").instantiate()
	root.add_child(scene)
	var ui: TitleScreen = scene.get_node("UI/TitleScreen")
	await process_frame
	print("title scene ready in %d ms (backdrop %d ms)" % [Time.get_ticks_msec() - t0, (scene as TitleBackdrop).build_ms])
	await _shot("title", 40)
	ui._on_pressed("start")
	await _shot("main", 60)
	ui._on_pressed("settings")
	GameSettings.volume["radio"] = 0.6
	await _shot("settings")
	ui._on_pressed("back")
	ui._on_pressed("credits")
	await _shot("credits")
	ui._on_pressed("back")
	ui._on_pressed("tilt")
	await _shot("tilt_setup")
	ui.go_back()
	await _shot("back_to_main", 5)
	scene.queue_free()
	await process_frame
	var menu: Node = load("res://scenes/menu.tscn").instantiate()
	root.add_child(menu)
	await _shot("missions")
	quit()
