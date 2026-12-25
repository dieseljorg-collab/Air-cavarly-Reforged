class_name AircraftPicker
extends MenuCanvas
## CHOOSE HELICOPTER: one row per aircraft (name, what it is for, a status on the right) in a
## list you drag up and down, so it fits a phone however many aircraft the game has. Tap a row
## to take it. The main menu and co-op use it as it is; the base hangar (HangarPanel) fills the
## rows with repair times. Emits pressed("pick:<id>") and pressed("close").

var title := "CHOOSE HELICOPTER"
var footer := ""
## What the rows are, for the "N AIRCRAFT - DRAG TO SCROLL" hint.
var count_word := "AIRCRAFT"
## Aeroplanes need the Germany map's runway, and fly alone: co-op leaves them out.
var planes := true


## Rows to show: [{id, name, role, status, status_color, enabled, current}].
func rows() -> Array:
	var out := []
	for id: String in AircraftDef.ORDER:
		var d := AircraftDef.by_id(id)
		if not d.available() or (d.plane and not planes):
			continue
		var cur := id == GameSettings.aircraft()
		out.append({"id": id, "name": d.display_name, "role": d.role_text(), "enabled": true, "current": cur,
			"status": "SELECTED" if cur else ("GERMANY MAP" if d.plane and GameSettings.map() != "germany" else ""), "status_color": AMBER})
	return out


func open() -> void:
	visible = true
	_down = ""
	scroll = 0.0
	_process(0.0)
	# start with the current aircraft in view
	var list := rows()
	for i in list.size():
		if list[i]["current"]:
			scroll_to_show(i * _row_h(), (i + 1) * _row_h())


func _panel_rect() -> Rect2:
	var w := clampf(size.x * 0.62, 560.0, 900.0)
	var h := size.y - 2.0 * clampf(size.y * 0.04, 12.0, 40.0)
	return Rect2((size.x - w) * 0.5, (size.y - h) * 0.5, w, h)


func _header_h() -> float:
	return clampf(size.y * 0.11, 60.0, 84.0)


func _footer_h() -> float:
	return clampf(size.y * 0.1, 56.0, 76.0)


func _row_h() -> float:
	return clampf(size.y * 0.12, 70.0, 92.0)


func _layout() -> void:
	var p := _panel_rect()
	var list := rows()
	list_rect = Rect2(p.position.x + 14.0, p.position.y + _header_h(), p.size.x - 28.0,
		p.size.y - _header_h() - _footer_h())
	list_height = list.size() * _row_h()
	for i in list.size():
		var r := Rect2(list_rect.position.x, list_top() + i * _row_h() + 4.0, list_rect.size.x - 14.0, _row_h() - 8.0)
		list_button("pick:" + String(list[i]["id"]), r)
	var bh := _footer_h() - 18.0
	buttons.append(["close", "BACK", Rect2(p.end.x - 18.0 - 180.0, p.end.y - 9.0 - bh, 180.0, bh), false])


func _paint() -> void:
	var p := _panel_rect()
	panel(p)
	var fs := int(clampf(_header_h() * 0.45, 26.0, 36.0))
	text(Vector2(p.position.x + 22.0, p.position.y + _header_h() * 0.5 + fs * 0.4), title, fs, INK)
	var n := rows().size()
	if max_scroll() > 0.5:
		var hint := "%d %s  -  DRAG TO SCROLL" % [n, count_word]
		var w := font.get_string_size(hint, HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
		text(Vector2(p.end.x - 22.0 - w, p.position.y + _header_h() * 0.5 + 7.0), hint, 18, DIM)
	if footer != "":
		paragraph(Vector2(p.position.x + 22.0, p.end.y - _footer_h() + 26.0), footer, p.size.x - 250.0, 17, DIM)


func _paint_list(ci: Control) -> void:
	var list := rows()
	for i in list.size():
		var c: Dictionary = list[i]
		var r := Rect2(list_rect.position.x, list_top() + i * _row_h() + 4.0, list_rect.size.x - 14.0, _row_h() - 8.0)
		if r.end.y < list_rect.position.y or r.position.y > list_rect.end.y:
			continue
		var held := _down == "pick:" + String(c["id"])
		var on: bool = c["enabled"] and not c["current"]
		var lit: bool = on or c["current"]
		var bg := Color(0.16, 0.19, 0.18, 0.95) if on else Color(0.1, 0.12, 0.11, 0.7)
		if c["current"]:
			bg = Color(0.3, 0.24, 0.1, 0.95)
		box(ci, r, bg.lightened(0.15) if held else bg, AMBER if c["current"] else Color(1, 1, 1, 0.2 if lit else 0.1), 3 if c["current"] else 2)
		var nfs := int(clampf(r.size.y * 0.36, 22.0, 30.0))
		var rfs := int(clampf(r.size.y * 0.25, 16.0, 20.0))
		var status: String = c["status"]
		var sfs := int(clampf(r.size.y * 0.3, 18.0, 26.0))
		var sw := font.get_string_size(status, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs).x if status != "" else 0.0
		var room := r.size.x - 32.0 - (sw + 20.0 if sw > 0.0 else 0.0)
		ci.draw_string(font, r.position + Vector2(16, r.size.y * 0.47), String(c["name"]), HORIZONTAL_ALIGNMENT_LEFT,
			room, nfs, INK if lit else DIM)
		ci.draw_string(font, r.position + Vector2(16, r.size.y * 0.83), String(c["role"]), HORIZONTAL_ALIGNMENT_LEFT,
			room, rfs, DIM)
		if status != "":
			ci.draw_string(font, Vector2(r.end.x - 16.0 - sw, r.position.y + r.size.y * 0.5 + sfs * 0.36), status,
				HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, c["status_color"])
