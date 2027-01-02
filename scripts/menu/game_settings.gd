class_name GameSettings
extends RefCounted
## Player settings from the SETTINGS screen, saved on the phone in user://settings.cfg.
## Volumes are 0..1 per group of audio buses; GameAudio calls apply_audio() once it has made
## its buses, and the menus call it at start-up for the master volume.
## Vibration lives with the tilt settings in user://controls.cfg (TouchControls reads it).

const PATH := "user://settings.cfg"
const CONTROLS_PATH := "user://controls.cfg"

## id, label, buses it sets.
const VOLUMES := [
	["master", "MASTER VOLUME", ["Master"]],
	["aircraft", "ENGINE & ROTOR", ["Aircraft"]],
	["combat", "GUNS & BATTLE", ["Weapons", "Battle"]],
	["radio", "RADIO & VOICES", ["Radio"]],
]

static var volume := {"master": 1.0, "aircraft": 1.0, "combat": 1.0, "radio": 1.0}
## Where the settings live (tests point this elsewhere).
static var file := PATH
## The helicopter picked on the title screen (AircraftDef id).
static var aircraft_id := ""
## The weather picked on the main menu (WeatherDef.ORDER id).
static var weather_id := ""
## The time of day picked on the main menu (TimeOfDay.ORDER id).
static var time_id := ""
## Free flight with the Soviets holding the villages round the base, or without enemies (main menu).
static var with_enemies := true
## Free flight: what to practise against besides (PracticeDefs ids), how many come (PracticeDefs.SIZES), whether they
## shoot back, and the vehicle of the VEHICLE BATTLE.
static var practice: Array = []
static var practice_size := 1
static var practice_fire := true
static var practice_ride := "leo2"
## How fast the engines drink (FuelPlan.ORDER id): game (default), realistic, off.
static var fuel_id := ""
## How many AI wingmen fly with the player in free flight and the campaign (0-3, Wingmen.FLEET).
static var wingmen := 2
## Each wingman's aircraft and role, "id:role" per slot (Wingmen.fleet); empty: the defaults.
static var wingman_ids: PackedStringArray = []
## Graphics quality (GraphicsQuality.ORDER id); MEDIUM until one is picked.
static var graphics_id := ""
## A frames-per-second counter in the corner of the game screen.
static var show_fps := false
## The cockpit's warning voice (VoiceWarnings), switched in the helicopter's MENU > SENSORS.
static var voice_warnings := true
## Hard turns in a jet black the player out (PilotG), switched in its MENU > FLY.
static var g_effects := true
## SETTINGS > BATTERY SAVER (BatterySaver.ORDER id); AUTO until one is picked.
static var battery_id := ""
static var _loaded := false


static func load_settings(path: String = "") -> void:
	_loaded = true
	if path == "":
		path = file
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return
	for v in VOLUMES:
		volume[v[0]] = clampf(float(cfg.get_value("volume", v[0], 1.0)), 0.0, 1.0)
	aircraft_id = str(cfg.get_value("game", "aircraft", ""))
	weather_id = str(cfg.get_value("game", "weather", ""))
	time_id = str(cfg.get_value("game", "time", ""))
	# a new key: the "enemies" and "map" of older versions are not read, everybody starts with enemies on the map
	with_enemies = bool(cfg.get_value("game", "free_enemies", true))
	practice = PracticeDefs.known(Array(cfg.get_value("game", "practice", PackedStringArray())))
	practice_size = clampi(int(cfg.get_value("game", "practice_size", 1)), 0, PracticeDefs.SIZES.size() - 1)
	practice_fire = bool(cfg.get_value("game", "practice_fire", true))
	practice_ride = str(cfg.get_value("game", "practice_ride", "leo2"))
	if practice_ride not in PracticeDefs.RIDES:
		practice_ride = PracticeDefs.RIDES[0]
	fuel_id = str(cfg.get_value("game", "fuel", ""))
	wingmen = clampi(int(cfg.get_value("game", "wingmen", 2)), 0, 3)
	wingman_ids = PackedStringArray(cfg.get_value("game", "wingman_fleet", PackedStringArray()))
	graphics_id = str(cfg.get_value("game", "graphics", ""))
	show_fps = bool(cfg.get_value("game", "show_fps", false))
	voice_warnings = bool(cfg.get_value("game", "voice_warnings", true))
	g_effects = bool(cfg.get_value("game", "g_effects", true))
	battery_id = str(cfg.get_value("game", "battery", ""))
	FramePace.level = clampi(int(cfg.get_value("game", "pace", 0)), 0, FramePace.MAX_LEVEL)
	if int(cfg.get_value("game", "pace_tuning", 0)) != FramePace.TUNING:
		FramePace.level = 0


static func save_settings(path: String = "") -> void:
	if path == "":
		path = file
	var cfg := ConfigFile.new()
	cfg.load(path)
	for v in VOLUMES:
		cfg.set_value("volume", v[0], volume[v[0]])
	cfg.set_value("game", "aircraft", aircraft_id)
	cfg.set_value("game", "weather", weather_id)
	cfg.set_value("game", "time", time_id)
	cfg.set_value("game", "free_enemies", with_enemies)
	cfg.set_value("game", "practice", PackedStringArray(practice))
	cfg.set_value("game", "practice_size", practice_size)
	cfg.set_value("game", "practice_fire", practice_fire)
	cfg.set_value("game", "practice_ride", practice_ride)
	cfg.set_value("game", "fuel", fuel_id)
	cfg.set_value("game", "wingmen", wingmen)
	cfg.set_value("game", "wingman_fleet", wingman_ids)
	cfg.set_value("game", "graphics", graphics_id)
	cfg.set_value("game", "show_fps", show_fps)
	cfg.set_value("game", "voice_warnings", voice_warnings)
	cfg.set_value("game", "g_effects", g_effects)
	cfg.set_value("game", "battery", battery_id)
	cfg.set_value("game", "pace", FramePace.level)
	cfg.set_value("game", "pace_tuning", FramePace.TUNING)
	cfg.save(path)


static func ensure_loaded() -> void:
	if not _loaded:
		load_settings()


## The chosen helicopter's id; the Black Hawk until one is picked (or if its model is missing).
static func aircraft() -> String:
	ensure_loaded()
	if aircraft_id == "" or not AircraftDef.ORDER.has(aircraft_id):
		return AircraftDef.DEFAULT
	return aircraft_id


## Each wingman's "id:role" (see Wingmen.fleet, which checks them).
static func wingman_fleet() -> PackedStringArray:
	ensure_loaded()
	return wingman_ids


## Wingman `slot` flies `id` as `role` ("gunship" / "lift").
static func set_wingman(slot: int, id: String, role: String) -> void:
	ensure_loaded()
	var cur := Wingmen.fleet()
	var out := PackedStringArray()
	for i in cur.size():
		out.append("%s:%s" % [cur[i][0], cur[i][1]])
	if slot >= 0 and slot < out.size():
		out[slot] = "%s:%s" % [id, role]
	wingman_ids = out
	save_settings()


static func set_aircraft(id: String) -> void:
	ensure_loaded()
	aircraft_id = id
	save_settings()


## The chosen weather (WeatherDef.ORDER id, "random" included); clear skies until one is picked.
static func weather() -> String:
	ensure_loaded()
	if not WeatherDef.ORDER.has(weather_id):
		return WeatherDef.DEFAULT
	return weather_id


static func set_weather(id: String) -> void:
	ensure_loaded()
	weather_id = id
	save_settings()


## The chosen time of day (TimeOfDay.ORDER id, "random" included); day until one is picked.
static func time_of_day() -> String:
	ensure_loaded()
	if not TimeOfDay.ORDER.has(time_id):
		return TimeOfDay.DEFAULT
	return time_id


static func set_time_of_day(id: String) -> void:
	ensure_loaded()
	time_id = id
	save_settings()


## Does free flight have enemies?
static func enemies() -> bool:
	ensure_loaded()
	return with_enemies


static func set_enemies(on: bool) -> void:
	ensure_loaded()
	with_enemies = on
	save_settings()


## The chosen fuel use (FuelPlan.ORDER id); GAME until one is picked.
static func fuel() -> String:
	ensure_loaded()
	if not FuelPlan.ORDER.has(fuel_id):
		return FuelPlan.DEFAULT
	return fuel_id


static func set_fuel(id: String) -> void:
	ensure_loaded()
	fuel_id = id
	save_settings()


## The chosen graphics quality (GraphicsQuality.ORDER id).
static func graphics() -> String:
	ensure_loaded()
	if not GraphicsQuality.ORDER.has(graphics_id):
		return GraphicsQuality.DEFAULT
	return graphics_id


static func set_graphics(id: String) -> void:
	ensure_loaded()
	graphics_id = id
	FramePace.level = 0            # a new choice: try it in full
	save_settings()


## The chosen battery saver mode (BatterySaver.ORDER id): auto, on or off.
static func battery() -> String:
	ensure_loaded()
	if not BatterySaver.ORDER.has(battery_id):
		return BatterySaver.DEFAULT
	return battery_id


static func set_battery(id: String) -> void:
	ensure_loaded()
	battery_id = id
	save_settings()


## Put the chosen fuel use into FuelPlan (a game starting).
static func apply_fuel() -> void:
	FuelPlan.scale = FuelPlan.SCALES[fuel()]


static func set_volume(id: String, v: float) -> void:
	ensure_loaded()
	volume[id] = clampf(snappedf(v, 0.05), 0.0, 1.0)
	apply_audio()


## Set every bus that exists right now (the game's buses only exist once GameAudio made them).
static func apply_audio() -> void:
	ensure_loaded()
	for v in VOLUMES:
		var lin: float = volume[v[0]]
		for bus_name in v[2]:
			var i := AudioServer.get_bus_index(bus_name)
			if i == -1:
				continue
			AudioServer.set_bus_mute(i, lin <= 0.001)
			AudioServer.set_bus_volume_db(i, linear_to_db(maxf(lin, 0.001)))


## Phone vibration, shared with TILT SETUP.
static func haptics_enabled(path: String = CONTROLS_PATH) -> bool:
	var cfg := ConfigFile.new()
	if cfg.load(path) != OK:
		return true
	return bool(cfg.get_value("feel", "haptics", true))


static func set_haptics(on: bool, path: String = CONTROLS_PATH) -> void:
	var cfg := ConfigFile.new()
	cfg.load(path)
	cfg.set_value("feel", "haptics", on)
	cfg.save(path)
