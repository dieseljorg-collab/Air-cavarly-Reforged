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
	_check("main menu has every item", ids == ["defense", "campaign", "missions", "marine", "free", "coop", "training", "enemies", "aircraft", "weather", "time", "credits", "settings", "tilt", "jet"])
	# enemies in free flight: there from the start, whatever a version with three maps had saved, and what to practise against
	var kept := [GameSettings.file, GameSettings.enemies(), GameSettings.practice]
	GameSettings.file = "user://menu_test_enemies.cfg"
	for old: String in ["", "zarghun", "gulf", "germany"]:
		var cfg := ConfigFile.new()
		cfg.set_value("game", "aircraft", "f16")
		if old != "":
			cfg.set_value("game", "map", old)
		cfg.save(GameSettings.file)
		GameSettings.load_settings()
		_check("settings from the time of the map '%s': enemies" % old, GameSettings.enemies() and GameSettings.aircraft() == "f16")
	ui._on_pressed("enemies")
	await process_frame
	var pp: PracticePanel = ui.find_children("*", "PracticePanel", true, false)[0] if not ui.find_children("*", "PracticePanel", true, false).is_empty() else null
	_check("ENEMIES opens the list", pp != null)
	if pp:
		for want: bool in [false, true]:
			pp._on_pressed("map")
			GameSettings.load_settings()
			_check("the switch turns them %s, and that is saved" % ("on" if want else "off"), GameSettings.enemies() == want)
		pp._on_pressed("set:fighters")
		GameSettings.load_settings()
		_check("what he picks is saved", GameSettings.practice == ["fighters"])
		pp.pressed.emit("close")
		await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.file))
	GameSettings.file = kept[0]
	GameSettings.load_settings()
	GameSettings.with_enemies = kept[1]
	GameSettings.practice = kept[2]
	for a in ui.buttons.size():
		for b in a:
			if (ui.buttons[a][2] as Rect2).intersects(ui.buttons[b][2]):
				_check("%s and %s apart" % [ui.buttons[a][0], ui.buttons[b][0]], false)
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
	var dr := InputEventScreenDrag.new()
	dr.position = bar.position + Vector2(bar.size.x * 0.8, bar.size.y * 3.0)
	ui._input(dr)
	_check("dragging on moves it along", is_equal_approx(GameSettings.volume["combat"], 0.8))
	t.pressed = false
	ui._input(t)
	dr.position = bar.position
	ui._input(dr)
	_check("lifted, the bar stays put", is_equal_approx(GameSettings.volume["combat"], 0.8))
	GameSettings.set_volume("combat", 1.0)
	ui.go_back()
	_check("back from settings to the menu", ui.screen == "main")

	# credits scroll inside their panel; missions are a list with thumb-sized rows
	root.size = Vector2i(1600, 720)
	ui._on_pressed("credits")
	await process_frame
	await process_frame
	_check("credits scroll inside the panel", ui.max_scroll() > 0.0 and ui._panel_rect().encloses(ui.list_rect))
	ui.go_back()
	await process_frame
	_check("no list left on the main menu", ui.max_scroll() == 0.0)
	var mm := MissionMenu.new()
	root.add_child(mm)
	await process_frame
	await process_frame
	var fits := true
	for b in mm.buttons:
		var r: Rect2 = b[2]
		fits = fits and r.size.y >= 58.0 and r.position.x >= 0.0 and r.end.x <= mm.size.x
	_check("mission rows are big enough and on screen", fits and mm.buttons.size() > 4)
	_check("START is on screen", Rect2(Vector2.ZERO, mm.size).encloses(_button(mm, "start")))
	mm.queue_free()

	# helicopter list: every aircraft reachable by dragging the list on a phone-sized screen
	var was := GameSettings.aircraft()
	GameSettings.set_aircraft("uh60")
	root.size = Vector2i(1600, 720)    # a 20:9 phone in landscape
	await process_frame
	ui._on_pressed("aircraft")
	await process_frame
	var pk := ui.picker
	_check("HELICOPTER opens the list", ui.screen == "aircraft" and pk.visible)
	var rows := pk.shown()
	_check("it shows NATO's aircraft (%d)" % rows.size(), rows.size() > 0 and rows.all(func(r: Dictionary) -> bool: return Sides.of_aircraft(r["id"]) == Sides.NATO))
	var tab := _button(pk, "side:russian").get_center()
	_touch(pk, tab, true)
	_touch(pk, tab, false)
	await process_frame
	_check("the RUSSIAN tab shows the others and the list stays open", pk.visible and ui.screen == "aircraft" and pk.shown().size() + rows.size() == AircraftDef.ORDER.size())
	tab = _button(pk, "side:nato").get_center()
	_touch(pk, tab, true)
	_touch(pk, tab, false)
	await process_frame
	_check("the list scrolls when it is taller than the window (%.0f > %.0f)" % [pk.list_height, pk.list_rect.size.y],
		pk.max_scroll() > 0.0)
	_check("the list window is on screen", Rect2(Vector2.ZERO, pk.size).encloses(pk.list_rect))
	var last_id := "show:" + String(rows[-1]["id"])
	var last := _button(pk, last_id)
	var take_r := _button(pk, "pick:uh60")
	_check("the button that takes it is on screen, beside the grid", take_r.has_area() and Rect2(Vector2.ZERO, pk.size).encloses(take_r) and not take_r.intersects(pk.list_rect))
	_check("the last aircraft starts below the window", last.position.y >= pk.list_rect.end.y)
	# a tap on a row hidden under the window edge does nothing
	var at := Vector2(pk.list_rect.get_center().x, pk.list_rect.end.y + 4.0)
	_touch(pk, at, true)
	_touch(pk, at, false)
	_check("no pick through the bottom edge", GameSettings.aircraft() == "uh60")
	# drag up from the middle of the list
	var from := pk.list_rect.get_center()
	_touch(pk, from, true)
	for i in 40:
		var d := InputEventScreenDrag.new()
		d.position = from - Vector2(0, (i + 1) * 30.0)
		d.relative = Vector2(0, -30.0)
		d.velocity = Vector2(0, -600.0)
		pk._input(d)
	_touch(pk, from - Vector2(0, 1200.0), false)
	_check("a drag is not a tap", GameSettings.aircraft() == "uh60" and pk.visible)
	await process_frame
	_check("dragged to the bottom (scroll %.0f of %.0f)" % [pk.scroll, pk.max_scroll()], is_equal_approx(pk.scroll, pk.max_scroll()))
	last = _button(pk, last_id)
	_check("the last aircraft is in the window now", pk.list_rect.encloses(last))
	_touch(pk, last.get_center(), true)
	_touch(pk, last.get_center(), false)
	await process_frame
	_check("a tap only shows it", pk.looking == rows[-1]["id"] and GameSettings.aircraft() == "uh60" and pk.visible and ui.screen == "aircraft")
	var take := _button(pk, "pick:" + String(rows[-1]["id"])).get_center()
	_touch(pk, take, true)
	_touch(pk, take, false)
	_check("TAKE THIS ONE picks %s" % rows[-1]["id"], GameSettings.aircraft() == rows[-1]["id"] and ui.screen == "main" and not pk.visible)
	ui._on_pressed("aircraft")
	await process_frame
	_check("reopened, the chosen aircraft is in view", pk.list_rect.encloses(_button(pk, last_id)))
	ui.go_back()
	_check("back closes the list", ui.screen == "main" and not pk.visible)
	GameSettings.set_aircraft(was)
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


func _button(c: MenuCanvas, id: String) -> Rect2:
	for b in c.buttons:
		if b[0] == id:
			return b[2]
	return Rect2()


func _touch(c: MenuCanvas, at: Vector2, down: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.pressed = down
	t.position = at
	c._input(t)
