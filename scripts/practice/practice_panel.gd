class_name PracticePanel
extends MenuCanvas
## Whom to fight in free flight: a card for every set of PracticeDefs to switch on and off, as many together as you like,
## how many come and whether they shoot. On the main menu (no `director`) it also has the switch for the enemies who hold
## villages round the map, and what you pick is there when you take off. In flight (MENU > GAME > PRACTICE ENEMIES) START
## sends them and END takes them away. Emits pressed("close").

var director: PracticeDirector
var _picked: Array = []


func open() -> void:
	GameSettings.ensure_loaded()
	_picked = (director.running() if director and director.on else GameSettings.practice).duplicate()
	visible = true
	_down = ""
	_process(0.0)


func _panel_rect() -> Rect2:
	var w := clampf(size.x * 0.8, 620.0, 1180.0)
	var h := size.y - 2.0 * clampf(size.y * 0.03, 10.0, 36.0)
	return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)


func _layout() -> void:
	var p := _panel_rect()
	var gap := 10.0
	var x := p.position.x + 20.0
	var w := p.size.x - 40.0
	var y := p.position.y + 72.0
	var bh := clampf(size.y * 0.095, 54.0, 72.0)
	var foot := p.end.y - 14.0 - bh
	var half := (w - gap) * 0.5
	var n := PracticeDefs.SETS.size()
	var lines := (n + 1) / 2 + (1 if director == null else 0)
	var ch := (foot - 14.0 - y - gap * (lines - 1)) / lines
	if director == null:
		buttons.append(["map", "", Rect2(x, y, w, ch), false, true])
		y += ch + gap
	for i in n:
		buttons.append(["set:" + String(PracticeDefs.SETS[i]["id"]), "", Rect2(x + (i % 2) * (half + gap), y + (i / 2) * (ch + gap), half, ch), false, true])
	var row: Array = [["size", "HOW MANY: " + PracticeDefs.SIZES[GameSettings.practice_size]], ["fire", "THEY SHOOT: " + ("YES" if GameSettings.practice_fire else "NO")]]
	if "duel" in _picked:
		row.append(["ride", "YOU: " + String(VehicleBrain.KINDS[GameSettings.practice_ride]["name"])])
	if director:
		if director.on:
			row.append(["end", "END"])
		row.append(["start", "START"])
	row.append(["close", "BACK"])
	var wide := 0.0
	var share := {"size": 1.6, "fire": 1.5, "ride": 1.6}
	for b: Array in row:
		wide += float(share.get(b[0], 1.0))
	var unit := (w - gap * (row.size() - 1)) / wide
	for b: Array in row:
		var bw := unit * float(share.get(b[0], 1.0))
		buttons.append([b[0], b[1], Rect2(x, foot, bw, bh), b[0] == "start"])
		x += bw + gap


func _paint() -> void:
	var p := _panel_rect()
	panel(p)
	text(p.position + Vector2(22.0, 48.0), "PRACTICE ENEMIES" if director else "FREE FLIGHT: ENEMIES", 34, INK)
	var hint := "Tap as many as you like. New ones come when they are beaten"
	var fs := fit_size(hint, 20, p.size.x - 440.0)
	text(Vector2(p.end.x - 22.0 - text_width(hint, fs), p.position.y + 46.0), hint, fs, DIM)
	for b in buttons:
		var id: String = b[0]
		if id == "map":
			_paint_choice(b[2], "ENEMIES ROUND THE MAP", "Soviet troops hold 14 villages and hills, with vehicles, flak and helicopters", GameSettings.enemies(), _down == id)
		elif id.begins_with("set:"):
			var s := PracticeDefs.find(id.substr(4))
			_paint_choice(b[2], s["name"], s["text"], s["id"] in _picked, _down == id)


func _paint_choice(r: Rect2, name: String, line: String, on: bool, held: bool) -> void:
	var bg := Color(0.3, 0.24, 0.1, 0.95) if on else Color(0.13, 0.155, 0.15, 0.9)
	box(self, r, bg.lightened(0.15) if held else bg, AMBER if on else Color(1, 1, 1, 0.2), 3 if on else 2)
	var c := Vector2(r.position.x + 32.0, r.get_center().y)
	draw_arc(c, 12.0, 0, TAU, 28, AMBER if on else DIM, 3.0, true)
	if on:
		draw_circle(c, 6.5, AMBER, true, -1.0, true)
	var nfs := int(clampf(r.size.y * 0.34, 20.0, 28.0))
	var lfs := int(clampf(r.size.y * 0.25, 15.0, 20.0))
	var room := r.size.x - 76.0
	text(Vector2(r.position.x + 60.0, r.get_center().y - 2.0), name, fit_size(name, nfs, room), INK)
	text(Vector2(r.position.x + 60.0, r.get_center().y + lfs + 4.0), line, fit_size(line, lfs, room), DIM)


func _on_pressed(id: String) -> void:
	if id.begins_with("set:"):
		var s := id.substr(4)
		if s in _picked:
			_picked.erase(s)
		else:
			_picked.append(s)
		_picked = PracticeDefs.known(_picked)
		if director == null:
			GameSettings.practice = _picked.duplicate()
	match id:
		"map":
			GameSettings.with_enemies = not GameSettings.with_enemies
		"size":
			GameSettings.practice_size = (GameSettings.practice_size + 1) % PracticeDefs.SIZES.size()
		"fire":
			GameSettings.practice_fire = not GameSettings.practice_fire
		"ride":
			var all := PracticeDefs.RIDES
			GameSettings.practice_ride = all[(all.find(GameSettings.practice_ride) + 1) % all.size()]
		"start":
			director.start(_picked)
			pressed.emit("close")
			return
		"end":
			director.stop()
			pressed.emit("close")
			return
		"close":
			return
	GameSettings.save_settings()
