extends SceneTree
## Headless check of the main menu: settings saved and applied, screens and the back button.
## godot --headless --path . --script res://tests/menu_test.gd

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	# volumes: saved, loaded, and applied to the buses that exist
	var path := "user://menu_test_settings.cfg"
	GameSettings.file = path    # leave the real settings alone
	GameSettings.set_volume("master", 0.5)
	GameSettings.set_volume("radio", 0.0)
	GameSettings.save_settings(path)
	GameSettings.volume = {"master": 1.0, "aircraft": 1.0, "combat": 1.0, "radio": 1.0}
	GameSettings.load_settings(path)
	_check("volumes come back after a restart", is_equal_approx(GameSettings.volume["master"], 0.5)
		and GameSettings.volume["radio"] == 0.0)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	GameSettings.apply_audio()
	var m := AudioServer.get_bus_index("Master")
	_check("master bus at half volume", absf(AudioServer.get_bus_volume_db(m) - linear_to_db(0.5)) < 0.01)
	AudioServer.add_bus()
	AudioServer.set_bus_name(AudioServer.bus_count - 1, "Radio")
	GameSettings.apply_audio()
	_check("radio at 0 is muted", AudioServer.is_bus_mute(AudioServer.get_bus_index("Radio")))
	GameSettings.set_volume("master", 1.0)
	GameSettings.set_volume("radio", 1.0)

	var cpath := "user://menu_test_controls.cfg"
	GameSettings.set_haptics(false, cpath)
	var tc := TouchControls.new()
	tc.load_settings(cpath)
	_check("vibration switch reaches the flight controls", not tc.haptics_enabled and not GameSettings.haptics_enabled(cpath))
	DirAccess.remove_absolute(ProjectSettings.globalize_path(cpath))
	tc.free()

	# screens
	var ui := TitleScreen.new()
	root.add_child(ui)
	await process_frame
	await process_frame
	_check("starts on the title", ui.screen == "title")
	ui._on_pressed("start")
	_check("tap goes to the main menu", ui.screen == "main")
	await process_frame
	var ids := []
	for b in ui.buttons:
		ids.append(b[0])
	_check("main menu has every item", ids == ["missions", "free", "coop", "aircraft", "weather", "tilt", "settings", "credits"])
	for b in ui.buttons:
		if not Rect2(Vector2.ZERO, ui.size).encloses(b[2]):
			_check("%s on screen" % b[0], false)
		if (b[2] as Rect2).size.y < 48.0:
			_check("%s big enough for a thumb" % b[0], false)
	ui._on_pressed("tilt")
	await process_frame
	_check("tilt setup opens its panel", ui.screen == "tilt" and ui.setup.calib_open and ui.setup.visible)
	ui.go_back()
	_check("back closes tilt setup", ui.screen == "main" and not ui.setup.calib_open)
	ui._on_pressed("settings")
	await process_frame
	var bar: Rect2 = ui._bar_rects["combat"]
	var t := InputEventScreenTouch.new()
	t.pressed = true
	t.position = bar.position + Vector2(bar.size.x * 0.3, bar.size.y * 0.5)
	ui._input(t)
	_check("tapping a bar sets that volume", is_equal_approx(GameSettings.volume["combat"], 0.3))
	GameSettings.set_volume("combat", 1.0)
	ui.go_back()
	_check("back from settings to the menu", ui.screen == "main")
	ui.go_back()
	_check("back from the menu to the title", ui.screen == "title")
	ui.queue_free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	print("menu test: %s" % ("PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)


func _check(what: String, ok: bool) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		fails += 1
