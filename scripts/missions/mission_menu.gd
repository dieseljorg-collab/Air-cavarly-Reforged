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
			"briefing": "The whole valley with no mission: the squad rides in the cabin, every enemy position is manned, and the training position 150 m north of the pad is there to practise drops and door-gun runs on."})
	for i in _missions.size():
		if _missions[i]["id"] == MissionDirector.selected:
			_pick = i


func _layout() -> void:
	var left := size.x * 0.05
	var top := size.y * 0.2
	var w := size.x * 0.3
	var h := minf(72.0, (size.y * 0.72) / _missions.size() - 10.0)
	for i in _missions.size():
		buttons.append(["m%d" % i, "", Rect2(left, top + i * (h + 10.0), w, h), false])
	buttons.append(["start", "LOADING..." if _loading else "START", Rect2(size.x - 60.0 - 260.0, size.y - 60.0 - 70.0, 260.0, 70.0), true])
	buttons.append(["back", "BACK", Rect2(size.x - 60.0 - 180.0, size.y * 0.05, 180.0, 60.0), false])


func _on_pressed(id: String) -> void:
	if _loading:
		return
	if id == "back":
		_back()
	elif id.begins_with("m"):
		_pick = int(id.substr(1))
	elif id == "start":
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
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and not _loading:
		_back()


func _paint() -> void:
	# backdrop: dusk sky over dark ridges
	var sky_top := Color(0.1, 0.14, 0.22)
	var sky_low := Color(0.55, 0.42, 0.3)
	for i in 24:
		var y0 := size.y * i / 24.0
		draw_rect(Rect2(0, y0, size.x, size.y / 24.0 + 1.0), sky_top.lerp(sky_low, float(i) / 23.0))
	var ridge := PackedVector2Array([Vector2(0, size.y)])
	for k in 33:
		var x := size.x * k / 32.0
		ridge.append(Vector2(x, size.y * (0.72 + 0.08 * sin(k * 0.9) + 0.05 * sin(k * 2.3 + 1.0))))
	ridge.append(Vector2(size.x, size.y))
	draw_colored_polygon(ridge, Color(0.07, 0.08, 0.09))
	draw_rect(Rect2(Vector2.ZERO, size), Color(0, 0, 0, 0.35))

	text(Vector2(size.x * 0.05, size.y * 0.1), "AERIAL ASSAULT", 44, AMBER)
	text(Vector2(size.x * 0.05, size.y * 0.1 + 34), "Select a lesson" if training else "Select a mission", 22, DIM)

	for i in _missions.size():
		var r: Rect2 = buttons[i][2]
		var m: Dictionary = _missions[i]
		if i == _pick:
			draw_rect(r, Color(AMBER, 0.25))
			draw_rect(Rect2(r.position, Vector2(6, r.size.y)), AMBER)
		text(r.position + Vector2(20, r.size.y * 0.45), m["name"].to_upper(), 24, AMBER if i == _pick else INK)
		text(r.position + Vector2(20, r.size.y * 0.45 + 24), m["kind"], 17, DIM)

	# briefing
	var m2: Dictionary = _missions[_pick]
	var bx := size.x * 0.4
	var bw := size.x * 0.55
	var by := size.y * 0.2
	draw_rect(Rect2(bx - 24, by - 10, bw + 48, size.y * 0.62), Color(0, 0, 0, 0.45))
	text(Vector2(bx, by + 30), "BRIEFING", 18, DIM)
	text(Vector2(bx, by + 68), m2["name"].to_upper(), 34, AMBER)
	var y := paragraph(Vector2(bx, by + 110), m2["briefing"], bw, 21)
	if m2.has("objectives"):
		y += 18
		text(Vector2(bx, y), "OBJECTIVES", 18, DIM)
		y += 30
		var room := (by - 10 + size.y * 0.62 - 12) - y
		var step := minf(30.0, room / maxf(1.0, m2["objectives"].size()))
		for o in m2["objectives"]:
			text(Vector2(bx, y), ("+  " if o.get("optional", false) else "-  ") + o["text"], 21 if step >= 26.0 else 18, DIM if o.get("optional", false) else INK)
			y += step
