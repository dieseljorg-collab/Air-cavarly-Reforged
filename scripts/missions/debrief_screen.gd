class_name DebriefScreen
extends MenuCanvas
## After a mission: result, each objective, casualties, enemy losses, aircraft damage, time,
## score and a 0-3 star rating. RETRY reloads the mission; MISSIONS goes back to the menu.

signal retry
signal to_menu
signal replay

var mission: Dictionary
var data: Dictionary     # MissionLogic.debrief()
## REPLAY is offered: watch the end of the mission again (back here afterwards).
var can_replay := false


func _ready() -> void:
	super()
	dim_background = 0.92


func _layout() -> void:
	var by := size.y - 110.0
	if can_replay:
		buttons.append(["menu", "MISSIONS", Rect2(size.x * 0.5 - 400, by, 250, 70), false])
		buttons.append(["replay", "REPLAY", Rect2(size.x * 0.5 - 125, by, 250, 70), false])
		buttons.append(["retry", "RETRY", Rect2(size.x * 0.5 + 150, by, 250, 70), true])
		return
	buttons.append(["menu", "MISSIONS", Rect2(size.x * 0.5 - 290, by, 270, 70), false])
	buttons.append(["retry", "RETRY", Rect2(size.x * 0.5 + 20, by, 270, 70), true])


func _on_pressed(id: String) -> void:
	if id == "retry":
		retry.emit()
	elif id == "menu":
		to_menu.emit()
	elif id == "replay":
		replay.emit()


func _paint() -> void:
	var ok: bool = data["result"] == MissionLogic.Result.SUCCESS
	var cx := size.x * 0.5
	var x := cx - 560.0
	text(Vector2(x, 70), "DEBRIEF  /  " + mission["name"].to_upper(), 22, DIM)
	text(Vector2(x, 122), "MISSION COMPLETE" if ok else "MISSION FAILED", 46, GOOD if ok else BAD)
	if not ok and data["reason"] != "":
		text(Vector2(x, 156), data["reason"], 21, INK)
	# stars
	for i in 3:
		_star(Vector2(cx + 420 + i * 52, 104), 22.0, i < int(data["stars"]))

	# objectives, left column
	var y := 210.0
	text(Vector2(x, y), "OBJECTIVES", 18, DIM)
	y += 34
	for o in data["objectives"]:
		var st: int = o["state"]
		var done := st == MissionLogic.ObjState.DONE
		var c := GOOD if done else (BAD if st == MissionLogic.ObjState.FAILED else DIM)
		text(Vector2(x, y), ("[x] " if done else "[-] ") + o["text"], 22, c)
		if done and o.has("done_at"):
			text(Vector2(x + 470, y), clock(o["done_at"]), 20, DIM)
		y += 34

	# numbers, right column
	var rx := cx + 120.0
	var ry := 210.0
	text(Vector2(rx, ry), "AFTER ACTION", 18, DIM)
	ry += 34
	var rows := [
		["Mission time", clock(data["time"])],
		["Friendly killed", str(data["friendly_kia"])],
		["Squad wounded", str(data["squad_wia"])],
		["Enemy killed or wounded", str(data["enemies_killed"])],
		["Aircraft damage", "%d %%" % int(round(float(data["damage"]) * 100.0))],
	]
	for r in rows:
		text(Vector2(rx, ry), r[0], 22, INK)
		var w := font.get_string_size(r[1], HORIZONTAL_ALIGNMENT_LEFT, -1, 22).x
		text(Vector2(rx + 420 - w, ry), r[1], 22, AMBER)
		ry += 34
	ry += 10
	draw_line(Vector2(rx, ry - 20), Vector2(rx + 420, ry - 20), Color(1, 1, 1, 0.3), 1.0)
	text(Vector2(rx, ry + 12), "SCORE", 26, INK)
	var s := str(data["score"])
	var sw := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, 34).x
	text(Vector2(rx + 420 - sw, ry + 14), s, 34, AMBER)


func _star(c: Vector2, r: float, lit: bool) -> void:
	var pts := PackedVector2Array()
	for k in 10:
		var a := -PI / 2.0 + k * PI / 5.0
		var rr := r if k % 2 == 0 else r * 0.45
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	if lit:
		draw_colored_polygon(pts, AMBER)
	pts.append(pts[0])
	draw_polyline(pts, AMBER if lit else Color(1, 1, 1, 0.35), 2.0)
