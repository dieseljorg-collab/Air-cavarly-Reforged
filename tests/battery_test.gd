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
	GameSettings.set_battery("off")
	_check("LOW simulates at 30 Hz, one step a frame", BatterySaver.target_ticks(true) == 30)
	GameSettings.set_battery("on")

	# a phone that can't keep up: one step down at a time, until it does
	GameSettings.set_battery("off")
	GraphicsQuality.current = "medium"
	var pace := FramePace.new()
	for i in 1200:
		pace.frame(1.0 / 60.0, 60)
	_check("60 fps: nothing taken off", FramePace.now() == 0 and BatterySaver.target_ticks(true) == 60)
	for i in 160:
		pace.frame(1.0 / 40.0, 60)
	_check("40 fps for a few seconds: shadows off, smaller 3D view", FramePace.now() == 1 and not FramePace.shadows() and FramePace.scale() < 1.0)
	_check("on foot or in the tank still 60 Hz", BatterySaver.target_ticks(true) == 60)
	_check("from a helicopter 30 Hz, up to 60 frames", BatterySaver.target_ticks(true, true) == 30 and BatterySaver.target_fps(true, false, true) == 60)
	for i in 125:
		pace.frame(1.0 / 40.0, 60)
	_check("still 40 fps: steady 30 fps and 30 Hz", BatterySaver.target_fps(true, false, true) == 30 and BatterySaver.target_ticks(true) == 30)
	for i in 600:
		pace.frame(1.0 / 30.0, 30)
	_check("30 fps held: stays there", FramePace.now() == 2)
	for i in 20:
		pace.frame(0.6, 30)
	_check("single hitches don't count", FramePace.now() == 2)
	GameSettings.save_settings()
	FramePace.level = 0
	GameSettings.load_settings()
	_check("saved for the next flight", FramePace.level == 2)
	var old := ConfigFile.new()
	old.load(GameSettings.file)
	old.set_value("game", "pace_tuning", FramePace.TUNING - 1)
	old.save(GameSettings.file)
	GameSettings.load_settings()
	_check("a lighter version of the game tries in full again", FramePace.level == 0)
	FramePace.level = 2
	GraphicsQuality.current = "high"
	_check("HIGH is left alone", FramePace.now() == 0 and BatterySaver.target_fps(true, false, true) == 60)
	GameSettings.set_graphics("medium")
	GraphicsQuality.current = "medium"
	_check("picking GRAPHICS starts afresh", FramePace.level == 0)
	_check("MEDIUM on a 2520 x 1080 phone: the 3D view 760 lines high", absf(GraphicsQuality.scale_3d(Vector2i(2520, 1080)) * 1080.0 - 760.0) < 1.0)
	_check("MEDIUM on a 1600 x 720 phone: 85 % as before", absf(GraphicsQuality.scale_3d(Vector2i(1600, 720)) - 0.85) < 0.001)
	_check("catch-up steps are few", BatterySaver.max_steps(60) == 3 and BatterySaver.max_steps(30) == 2)
	GraphicsQuality.current = "low"
	GameSettings.set_battery("on")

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
