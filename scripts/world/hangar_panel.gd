class_name HangarPanel
extends MenuCanvas
## SWAP AIRCRAFT at the base: one row per aircraft with what it is for and whether it is ready
## or still in the hangar being repaired. Tap a ready one to take it. The game is paused while
## this is open (FobService opens and closes it).

var fob: FobService


func _panel_rect() -> Rect2:
	var w := clampf(size.x * 0.6, 520.0, 860.0)
	var h := clampf(size.y * 0.8, 320.0, 620.0)
	return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)


func _row_h() -> float:
	return clampf(size.y * 0.13, 64.0, 92.0)


func _layout() -> void:
	if fob == null:
		return
	var p := _panel_rect()
	var y := p.position.y + 74.0
	for c: Dictionary in fob.choices():
		var r := Rect2(p.position.x + 18.0, y, p.size.x - 36.0, _row_h() - 10.0)
		# a tap area only: the row is drawn in _paint
		buttons.append(["pick:" + String(c["id"]), "", r, false, true])
		y += _row_h()
	var bh := clampf(size.y * 0.075, 40.0, 56.0)
	buttons.append(["close", "BACK", Rect2(p.end.x - 18.0 - 180.0, p.end.y - 18.0 - bh, 180.0, bh), false])


func _paint() -> void:
	if fob == null:
		return
	var p := _panel_rect()
	draw_rect(p, Color(0.07, 0.08, 0.09, 0.95))
	draw_rect(p, Color(1, 1, 1, 0.35), false, 2.0)
	text(p.position + Vector2(22, 46), "HANGAR: CHANGE AIRCRAFT", 32, AMBER)
	var y := p.position.y + 74.0
	for c: Dictionary in fob.choices():
		var r := Rect2(p.position.x + 18.0, y, p.size.x - 36.0, _row_h() - 10.0)
		var held := _down == "pick:" + String(c["id"])
		var ready: bool = c["ready"] and not c["current"]
		draw_rect(r, Color(1, 1, 1, 0.2 if held else (0.1 if ready else 0.04)))
		draw_rect(r, AMBER if ready else Color(1, 1, 1, 0.3), false, 2.0)
		text(r.position + Vector2(16, r.size.y * 0.45), String(c["name"]), 28, INK if ready or c["current"] else DIM)
		text(r.position + Vector2(16, r.size.y * 0.82), String(c["role"]), 20, DIM)
		var status := "READY"
		var col := GOOD
		if c["current"]:
			status = "FLYING NOW"
			col = AMBER
		elif not c["ready"]:
			status = "IN REPAIR  " + MenuCanvas.clock(float(c["seconds"]))
			col = BAD
		var w := font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, 26).x
		text(Vector2(r.end.x - 16.0 - w, r.position.y + r.size.y * 0.6), status, 26, col)
		y += _row_h()
	paragraph(Vector2(p.position.x + 22.0, p.end.y - 70.0),
		"The aircraft you leave is repaired in the hangar for as long as its damage takes.",
		p.size.x - 240.0, 18, DIM)
