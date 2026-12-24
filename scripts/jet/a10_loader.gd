class_name A10Loader
extends RefCounted
## Opens the A-10 one part at a time on a phone. From the press of its button until everything has been on
## the screen for a while, the name of the part being opened stands in a small file. If the game goes down
## in between, the title screen finds the name, shows it with the phone's own crash record (CrashPanel), and
## that part is built in a simpler way the next time; if that fails too, it is left out.

const FILE := "user://a10_opening2.cfg"
const PARTS := {"sky": "SKY", "ground": "GROUND", "cockpit": "COCKPIT", "glass": "CANOPY GLASS", "hud": "HEAD-UP DISPLAY", "screens": "SCREENS",
	"outside": "OUTSIDE", "sound": "SOUND", "running": "RUNNING"}

static var plain := {}                    # part -> 1 simpler, 2 left out
static var fine := false                  # it has opened completely on this phone before
static var _cfg: ConfigFile


static func name_of(part: String) -> String:
	return PARTS.get(part, "START")


## The part that was being opened when the game went down, or "". Asking counts it: only for the title screen.
static func died() -> String:
	_read()
	var part: String = _cfg.get_value("a10", "opening", "")
	if part == "": return ""
	if PARTS.has(part): plain[part] = mini(int(plain.get(part, 0)) + 1, 2)
	_cfg.set_value("a10", "plain", plain)
	_cfg.set_value("a10", "fine", false)
	_cfg.set_value("a10", "opening", "")
	_cfg.save(FILE)
	return part


static func trail() -> String:
	_read()
	return _cfg.get_value("a10", "trail", "")


## The button was pressed.
static func press() -> void:
	_read()
	_cfg.set_value("a10", "trail", "")
	opening("start")


static func opening(part: String) -> void:
	_read()
	_cfg.set_value("a10", "opening", part)
	note(name_of(part))


## A line for the report: what happened on the way, with the time.
static func note(what: String) -> void:
	_read()
	_cfg.set_value("a10", "trail", ("%s  %.1f %s" % [trail(), Time.get_ticks_msec() / 1000.0, what]).right(400).strip_edges())
	_cfg.save(FILE)


static func done(complete := false) -> void:
	_read()
	_cfg.set_value("a10", "opening", "")
	if complete:
		fine = true
		_cfg.set_value("a10", "fine", true)
	_cfg.save(FILE)


static func _read() -> void:
	if _cfg: return
	_cfg = ConfigFile.new()
	_cfg.load(FILE)
	plain = _cfg.get_value("a10", "plain", {})
	fine = _cfg.get_value("a10", "fine", false)
