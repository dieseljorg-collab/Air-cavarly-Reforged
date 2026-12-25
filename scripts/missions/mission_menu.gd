class_name MissionMenu
extends MenuCanvas
## The first screen: pick a mission (or free flight), read the briefing, START. Starting loads
## the game world with MissionDirector.selected set. With `training` set (TRAINING on the main
## menu) it lists the training lessons instead.

const GAME_SCENE := "res://scenes/main.tscn"

## Show the TRAINING lessons instead of the missions. Static: set before the scene change.
static var training := false

var _missions: Array
var _pick := 0
var _loading := false


func _ready() -> void:
	super()
	dim_background = 0.0
	if training:
		_missions = TrainingDefs.all()
	else:
		_missions = MissionDefs.all()
		_missions.append({"id": "", "name": "Free flight", "kind": "Sandbox",
			"briefing": "The whole map with no mission (pick the map on the main menu): the squad rides in the cabin and every enemy position is manned."})
	list_fades = false
	for i in _missions.size():
		if _missions[i]["id"] == MissionDirector.selected:
			_pick = i
	_process(0.0)
	scroll_to_show(_pick * ROW_H, (_pick + 1) * ROW_H)


const ROW_H := 84.0


func _layout() -> void:
	var mx := maxf(size.x * 0.035, 44.0)
	var top := 128.0
	list_rect = Rect2(mx, top, size.x * 0.33, size.y - top - 32.0)
	list_height = _missions.size() * ROW_H
	for i in _missions.size():
		list_button("m%d" % i, _row_rect(i))
	buttons.append(["back", "BACK", Rect2(size.x - mx - 180.0, 28.0, 180.0, 58.0), false])
	var b := _brief_rect()
	buttons.append(["start", "LOADING..." if _loading else "START", Rect2(b.end.x - 24.0 - 280.0, b.end.y - 22.0 - 72.0, 280.0, 72.0), true])


func _row_rect(i: int) -> Rect2:
	return Rect2(list_rect.position.x, list_top() + i * ROW_H, list_rect.size.x - 16.0, ROW_H - 10.0)


func _brief_rect() -> Rect2:
	var x := list_rect.end.x + 28.0
	return Rect2(x, list_rect.position.y, size.x - maxf(size.x * 0.035, 44.0) - x, list_rect.size.y)


func _process(dt: float) -> void:
	AirframeLog.current().tick()
	super(dt)


func _on_pressed(id: String, asked := false) -> void:
	if _loading:
		return
	if id == "back":
		_back()
	elif id.begins_with("m"):
		_pick = int(id.substr(1))
	elif id == "start":
		if not asked and not training:
			var flies := MissionDirector.aircraft_for(_missions[_pick], GameSettings.aircraft())
			# (a mission that gives him its own aircraft has one ready)
			if flies == GameSettings.aircraft() and AirframePanel.ask(self, flies, _on_pressed.bind("start", true), _back):
				return
		MissionDirector.selected = _missions[_pick]["id"]
		_loading = true
		# draw "LOADING" first: building the valley takes a couple of seconds
		await get_tree().process_frame
		await get_tree().process_frame
		get_tree().change_scene_to_file(GAME_SCENE)


## BACK, or Android's back button: to the main menu.
func _back() -> void:
	TitleScreen.start_at_menu = true
	get_tree().change_scene_to_file(TitleScreen.SCENE)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _loading and not AirframePanel.is_over(self):
		_back()


func _paint_list(ci: Control) -> void:
	for i in _missions.size():
		var r := _row_rect(i)
		if r.end.y < list_rect.position.y or r.position.y > list_rect.end.y:
			continue
		var m: Dictionary = _missions[i]
		var on := i == _pick
		var bg := Color(0.98, 0.72, 0.24, 0.97) if on else Color(0.06, 0.075, 0.075, 0.8)
		box(ci, r, bg.lightened(0.15) if _down == "m%d" % i else bg, Color(1.0, 0.9, 0.6) if on else Color(1, 1, 1, 0.18), 2, 12)
		var ink := Color(0.09, 0.07, 0.04) if on else INK
		var title: String = m["name"].to_upper()
		ci.draw_string(font, r.position + Vector2(20, 35), title, HORIZONTAL_ALIGNMENT_LEFT, -1, fit_size(title, 28, r.size.x - 40.0), ink)
		ci.draw_string(font, r.position + Vector2(20, 61), m["kind"], HORIZONTAL_ALIGNMENT_LEFT, -1, 20, Color(ink, 0.75) if on else DIM)


func _paint() -> void:
	paint_dusk()
	text(Vector2(list_rect.position.x, 76.0), "TRAINING" if training else "MISSIONS", 52, INK)
	text(Vector2(list_rect.position.x + 2.0, 108.0), "Pick a lesson" if training else "Pick a mission", 22, AMBER)

	var m: Dictionary = _missions[_pick]
	var b := _brief_rect()
	panel(b)
	var x := b.position.x + 28.0
	var w := b.size.x - 56.0
	text(Vector2(x, b.position.y + 40.0), m["kind"].to_upper(), 20, AMBER)
	text(Vector2(x, b.position.y + 84.0), m["name"].to_upper(), 42, INK)
	var foot := b.end.y - 108.0      # START sits below
	if m.has("aircraft"):            # not everything can do this job
		var pick := GameSettings.aircraft()
		var flown := MissionDirector.aircraft_for(m, pick)
		text(Vector2(x, b.end.y - 62.0), "YOU FLY: " + AircraftDef.by_id(flown).display_name, 20, AMBER)
		if flown != pick:
			text(Vector2(x, b.end.y - 36.0), "Your own pick can't do this job", 18, DIM)
	var fs := 23
	var lines: Array = m.get("objectives", [])
	while fs > 17 and _brief_h(m["briefing"], lines.size(), w, fs) > foot - b.position.y - 100.0:
		fs -= 1
	var y := paragraph(Vector2(x, b.position.y + 124.0), m["briefing"], w, fs)
	if lines.is_empty():
		return
	y += 8.0
	text(Vector2(x, y), "OBJECTIVES", 20, AMBER)
	y += fs + 9.0
	for o in lines:
		var extra: bool = o.get("optional", false)
		draw_circle(Vector2(x + 6.0, y - fs * 0.33), 5.0, Color(DIM, 0.6) if extra else AMBER, true, -1.0, true)
		text(Vector2(x + 24.0, y), o["text"] + ("  (extra)" if extra else ""), fs, DIM if extra else INK)
		y += fs + 9.0


func _brief_h(s: String, n: int, w: float, fs: int) -> float:
	return 24.0 + font.get_multiline_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y + (0.0 if n == 0 else 30.0 + (n + 1) * (fs + 9.0))
