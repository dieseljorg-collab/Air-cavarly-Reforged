class_name A10Loader
extends RefCounted
## Opens the A-10 one part at a time on a phone. Before each part its name goes into a small file, and
## the file goes away once everything has been on the screen for a while. If the phone's graphics
## driver takes the game down half way, the file is still there the next time: that part is then
## built in a plain way (or left out), and its name is shown so it can be reported.

const FILE := "user://a10_opening.cfg"
const PARTS := {"sky": "SKY", "ground": "GROUND", "cockpit": "COCKPIT", "glass": "CANOPY GLASS", "hud": "HEAD-UP DISPLAY", "screens": "SCREENS",
	"outside": "OUTSIDE", "sound": "SOUND", "running": "RUNNING"}

static var plain := {}                    # parts that crashed this phone before
static var _cfg: ConfigFile


## Reads what happened last time. Returns the part that was being opened when the game went down, or "".
static func begin() -> String:
	_cfg = ConfigFile.new()
	_cfg.load(FILE)
	var died: String = _cfg.get_value("a10", "opening", "")
	plain = {}
	for k: String in _cfg.get_value("a10", "plain", []): plain[k] = true
	if PARTS.has(died) and died != "running":
		plain[died] = true
		_cfg.set_value("a10", "plain", plain.keys())
	_write("")
	return died if PARTS.has(died) else ""


static func opening(part: String) -> void:
	_write(part)


static func done() -> void:
	_write("")


static func _write(part: String) -> void:
	_cfg.set_value("a10", "opening", part)
	_cfg.save(FILE)
