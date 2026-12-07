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


static func save_settings(path: String = "") -> void:
	if path == "":
		path = file
	var cfg := ConfigFile.new()
	cfg.load(path)
	for v in VOLUMES:
		cfg.set_value("volume", v[0], volume[v[0]])
	cfg.save(path)


static func ensure_loaded() -> void:
	if not _loaded:
		load_settings()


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
