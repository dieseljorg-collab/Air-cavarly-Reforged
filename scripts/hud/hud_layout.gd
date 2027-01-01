class_name HudLayout
extends RefCounted
## Where the flying screen's buttons are. Every one has its own place here (base); what the player moved, resized or
## hid in the BUTTON LAYOUT editor is kept in user://layout.cfg and laid over that. Three pages, each on its own:
##   heli  flying a helicopter      jet  flying an aeroplane      gun  at a door gun or the gunner's sight
## Places are kept as shares of the screen, so they also fit after the picture's shape changes.

const PATH := "user://layout.cfg"
const PAGES := [["heli", "HELICOPTERS"], ["jet", "JETS"], ["gun", "GUNNER"]]
## id, name, what it is: "round", "box", "lever" (a tall slider) or "bar".
const ITEMS := {
	"heli": [["power", "COLLECTIVE", "lever"], ["pedals", "PEDALS", "bar"], ["damage", "DAMAGE", "box"], ["tilt", "TILT", "box"],
		["fire", "FIRE", "round"], ["weapon", "WEAPON", "round"], ["flare", "FLARE", "round"], ["chaff", "CHAFF", "round"], ["jam", "JAM", "round"],
		["release", "RELEASE LOAD", "round"], ["look", "LOOK (COCKPIT)", "box"],
		["pause", "PAUSE", "box"], ["view", "CAMERA", "box"], ["gunner", "GUNNER", "box"], ["sight", "SIGHT", "box"], ["menu", "MENU", "box"]],
	"jet": [["power", "POWER", "lever"], ["pedals", "RUDDER", "bar"], ["damage", "DAMAGE", "box"], ["tilt", "TILT", "box"],
		["fire", "FIRE", "round"], ["weapon", "WEAPON", "round"], ["flare", "FLARE", "round"], ["chaff", "CHAFF", "round"], ["jam", "JAM", "round"],
		["cargo_drop", "DROP CARGO / MEN", "round"], ["eject", "EJECT (HOLD)", "round"], ["look", "LOOK (COCKPIT)", "box"],
		["pause", "PAUSE", "box"], ["view", "CAMERA", "box"], ["menu", "MENU", "box"]],
	"gun": [["aim", "AIM", "round"], ["gun_fire", "FIRE", "round"], ["zoom", "ZOOM", "round"], ["sight_gun", "GUN", "round"],
		["display", "DISPLAY", "round"], ["flir", "FLIR", "round"], ["next", "NEXT TARGET", "round"], ["arty", "ARTILLERY", "round"]],
}
## Without these there is no flying, or no way back: they can move and grow, but not go.
const KEEP := ["power", "menu", "fire", "aim", "gun_fire"]
## The round buttons beside FIRE, in FIRE's radii from its middle, and their size against it.
const ROUND := {"fire": [Vector2.ZERO, 1.0], "weapon": [Vector2(-1.95, 0.22), 0.78], "flare": [Vector2(3.4, -3.0), 1.0],
	"chaff": [Vector2(1.82, -4.68), 1.0], "jam": [Vector2(3.98, -5.07), 1.0], "release": [Vector2(0.0, -2.3), 1.0],
	"cargo_drop": [Vector2(0.0, -2.3), 1.0]}
const TOPS := ["view", "gunner", "sight", "menu"]
const SMALLEST := 0.6
const LARGEST := 1.8

static var file := PATH
## page -> id -> [x, y, size, hidden]: the middle as shares of the screen
static var _own := {}
static var _loaded := false


static func ensure_loaded() -> void:
	if not _loaded:
		load_layout()


static func load_layout() -> void:
	_loaded = true
	_own = {}
	var cfg := ConfigFile.new()
	if cfg.load(file) != OK:
		return
	for page: String in ITEMS:
		for it: Array in ITEMS[page]:
			var v: Variant = cfg.get_value(page, it[0], [])
			if not (v is Array) or v.size() != 4 or not (v[0] is float and v[1] is float and v[2] is float and v[3] is bool):
				continue
			if is_finite(v[0]) and is_finite(v[1]) and is_finite(v[2]):
				put(page, it[0], Vector2(v[0], v[1]), v[2], v[3])


static func save_layout() -> void:
	var cfg := ConfigFile.new()
	for page: String in _own:
		for id: String in _own[page]:
			cfg.set_value(page, id, _own[page][id])
	cfg.save(file)


static func put(page: String, id: String, middle: Vector2, bigger := 1.0, hide := false) -> void:
	if not _own.has(page):
		_own[page] = {}
	_own[page][id] = [clampf(middle.x, 0.0, 1.0), clampf(middle.y, 0.0, 1.0), clampf(bigger, SMALLEST, LARGEST), hide and id not in KEEP]


static func reset(page: String) -> void:
	ensure_loaded()
	_own.erase(page)


static func changed(page: String) -> bool:
	ensure_loaded()
	return not (_own.get(page, {}) as Dictionary).is_empty()


static func hidden(page: String, id: String) -> bool:
	ensure_loaded()
	var own: Dictionary = _own.get(page, {})
	return own.has(id) and own[id][3]


static func scale_of(page: String, id: String) -> float:
	ensure_loaded()
	var own: Dictionary = _own.get(page, {})
	return own[id][2] if own.has(id) else 1.0


## Where this one is now: `home`, or where the player put it, whole on the screen.
static func rect(page: String, id: String, screen: Vector2, home: Rect2) -> Rect2:
	ensure_loaded()
	var own: Dictionary = _own.get(page, {})
	if not own.has(id):
		return home
	var v: Array = own[id]
	var s: Vector2 = (home.size * float(v[2])).min(screen)
	var at := Vector2(v[0], v[1]) * screen - s * 0.5
	return Rect2(at.clamp(Vector2.ZERO, screen - s), s)


static func place(page: String, id: String, screen: Vector2, gone := {}) -> Rect2:
	return rect(page, id, screen, base(page, id, screen, gone))


static func button_size(screen: Vector2) -> Vector2:
	return Vector2(clampf(screen.x * 0.085, 104.0, 150.0), clampf(screen.y * 0.075, 40.0, 60.0))


static func _ring(c: Vector2, r: float) -> Rect2:
	return Rect2(c - Vector2(r, r), Vector2(r, r) * 2.0)


## Its own place. `gone`: the buttons of the top row this aircraft does not have, the others close up.
static func base(page: String, id: String, z: Vector2, gone := {}) -> Rect2:
	if page == "gun":
		return _base_gun(id, z)
	var right := Vector2(z.x * 0.87, z.y * 0.70)
	if ROUND.has(id):
		var r := z.y * 0.095
		var fire := Vector2(right.x - z.y * 0.15 - r - z.x * 0.035, z.y * 0.74)
		return _ring(fire + (ROUND[id][0] as Vector2) * r, r * float(ROUND[id][1]))
	var lever := Rect2(z.x * 0.035, z.y * 0.24, clampf(z.x * 0.05, 56.0, 90.0), z.y * 0.66)
	match id:
		"power":
			return lever
		"pedals":
			var half := z.x * 0.085
			return Rect2(lever.end.x + z.x * 0.12 - half, z.y * 0.84 - 21.0, half * 2.0, 42.0)
		"tilt":
			return _ring(right, z.y * 0.15)
		"damage":
			var k := clampf(z.y * 0.012, 6.0, 11.0)
			return Rect2(Vector2(maxf(z.x * 0.16, 200.0), z.y * 0.48) + Vector2(-9.5, -6.5) * k, Vector2(19.0, 19.5) * k)
		"eject":
			return _ring(Vector2(lever.get_center().x, z.y * 0.122), z.y * 0.056)
		"look":
			return Rect2(z.x * 0.5 - 65.0, z.y - 82.0, 130.0, 46.0)
	var b := button_size(z)
	var row: Array = TOPS.filter(func(t: String) -> bool: return not gone.has(t) and (page != "jet" or t in ["view", "menu"]))
	var x := z.x - row.size() * (b.x + 8.0)
	if id == "pause":
		return Rect2(x - b.y - 8.0, 12.0, b.y, b.y)
	return Rect2(x + maxi(row.find(id), 0) * (b.x + 8.0), 12.0, b.x, b.y)


static func _base_gun(id: String, z: Vector2) -> Rect2:
	var fire := Vector2(z.x * 0.87, z.y * 0.34)
	var fr := z.y * 0.09
	var small := z.y * 0.065
	var zoom := fire + Vector2(-fr * 2.3, fr * 0.25)
	var low := Vector2(z.x * 0.065, z.y * 0.75)
	match id:
		"aim": return _ring(Vector2(z.x * 0.87, z.y * 0.70), z.y * 0.15)
		"gun_fire": return _ring(fire, fr)
		"zoom": return _ring(zoom, small)
		"sight_gun": return _ring(zoom + Vector2(-small * 0.4, small * 2.6), z.y * 0.075)
		"display": return _ring(low, small)
		"flir": return _ring(low + Vector2(small * 2.25, 0.0), small)
		"next": return _ring(low + Vector2(0.0, small * 2.25), small)
	return _ring(low - Vector2(0.0, small * 2.7), z.y * 0.08)      # arty
