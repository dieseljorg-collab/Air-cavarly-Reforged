extends SceneTree
## Headless check of SETTINGS > BATTERY SAVER and the frame caps:
## godot --headless --path . --script res://tests/battery_test.gd

var fails := 0


func _init() -> void:
	GameSettings.file = "user://battery_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.file))
	GameSettings.load_settings()
	GraphicsQuality.current = "medium"
	BatterySaver.phone_saver = false

	_check("AUTO by default", GameSettings.battery() == "auto")
	_check("AUTO off while the phone's saver is off", not BatterySaver.active())
	_check("flying at MEDIUM: 60 fps", BatterySaver.target_fps(true, false, true) == 60)
	_check("flying: 60 Hz simulation", BatterySaver.target_ticks(true) == 60)
	_check("menus: 30 fps", BatterySaver.target_fps(false, false, true) == 30)
	_check("paused: 30 fps", BatterySaver.target_fps(true, true, true) == 30)
	_check("out of focus: 10 fps", BatterySaver.target_fps(true, false, false) == 10)

	BatterySaver.phone_saver = true
	_check("AUTO follows the phone's saver", BatterySaver.active())
	_check("saver flying: 30 fps", BatterySaver.target_fps(true, false, true) == 30)
	_check("saver flying: 30 Hz simulation", BatterySaver.target_ticks(true) == 30)
	_check("menus keep 60 Hz physics (nothing simulates there)", BatterySaver.target_ticks(false) == 60)

	GameSettings.set_battery("off")
	_check("OFF ignores the phone's saver", not BatterySaver.active() and BatterySaver.target_fps(true, false, true) == 60)
	BatterySaver.phone_saver = false
	GameSettings.set_battery("on")
	_check("ON without the phone's saver", BatterySaver.active() and BatterySaver.target_ticks(true) == 30)
	GraphicsQuality.current = "low"
	_check("LOW stays at 30 fps", BatterySaver.target_fps(true, false, true) == 30)

	# saved and read back
	GameSettings.battery_id = ""
	GameSettings.load_settings()
	_check("saved as ON", GameSettings.battery() == "on")
	GameSettings.battery_id = "nonsense"
	_check("unknown value reads as AUTO", GameSettings.battery() == "auto")

	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.file))
	print("battery test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1
