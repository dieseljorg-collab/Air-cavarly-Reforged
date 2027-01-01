class_name AircraftPicker
extends RowPicker
## CHOOSE AIRCRAFT: pictures of the aircraft in a grid on the left, NATO's or the Russian ones (Sides), all or
## only one kind of them; on the right the one you tapped, large, with what it can do. The button under that
## takes it, so looking at one costs nothing. In the main menu the large one is the aircraft of the scene behind
## (live); elsewhere it is its picture. HangarPanel fills in the repair times. Emits pressed("pick:<id>") and
## pressed("close") for its owner, and "side:", "kind:" and "show:", which it deals with itself.

const KINDS := [["", "ALL"], ["attack", "ATTACK"], ["transport", "TRANSPORT"], ["plane", "PLANES"]]
const COLUMNS := 3
const GAP := 10.0

## Aeroplanes need the Germany map's runway, and fly alone: co-op leaves them out.
var planes := true
## Shows how each aircraft stands after its last flight (AirframeLog); co-op has no use for it.
var airframes := false
## Only this kind (AircraftDef.kind), "" = all.
var kind := ""
## The aircraft on the right.
var looking := ""
## The scene behind shows the aircraft; `loading`: not this one yet.
var live := false
var loading := false
var _looked: AircraftDef            # the one on the right
var _kinds := {}                    # aircraft id -> AircraftDef.kind()


func _init() -> void:
	title = "CHOOSE AIRCRAFT"


## The aircraft of the side shown: [{id, name, role, status, status_color, enabled, current}].
func rows() -> Array:
	var out := []
	for id: String in AircraftDef.ORDER:
		if Sides.of_aircraft(id) != side:
			continue
		var d := AircraftDef.by_id(id)
		if not d.available() or (d.plane and not planes):
			continue
		var cur := id == GameSettings.aircraft()
		var state := AirframeLog.current().summary(id) if airframes else ""
		out.append({"id": id, "name": d.display_name, "role": d.role_text(), "enabled": true, "current": cur,
			"status": state if state != "" else ("SELECTED" if cur else ""),
			"status_color": MenuCanvas.BAD if state.begins_with("IN THE") else AMBER})
	return out


## The rows in the grid: helicopters that fight, those that carry, aeroplanes.
func shown() -> Array:
	var all := rows()
	var out := []
	for k: Array in KINDS.slice(1):
		if kind == "" or kind == k[0]:
			out.append_array(all.filter(func(r: Dictionary) -> bool: return _kind_of(r["id"]) == k[0]))
	return out


func _kind_of(id: String) -> String:
	if not _kinds.has(id):
		_kinds[id] = AircraftDef.by_id(id).kind()
	return _kinds[id]


func open() -> void:
	visible = true
	dim_background = 0.0
	kind = ""
	side = Sides.of_aircraft(current_aircraft())
	look_at_aircraft(current_aircraft())
	_down = ""
	scroll = 0.0
	_process(0.0)
	var list := shown()
	for i in list.size():
		if list[i]["current"]:
			var y := (i / COLUMNS) * (_card().y + GAP)
			scroll_to_show(y, y + _card().y)


func look_at_aircraft(id: String) -> void:
	looking = id
	_looked = AircraftDef.by_id(id)


## After another side or kind: keep the aircraft if the grid still has it, else your own, else the first.
func _look_at_one_shown() -> void:
	scroll = 0.0
	var ids := shown().map(func(r: Dictionary) -> String: return r["id"])
	if ids.is_empty() or looking in ids:
		return
	look_at_aircraft(current_aircraft() if current_aircraft() in ids else ids[0])


func _on_pressed(id: String) -> void:
	var what := id.get_slice(":", 1)
	match id.get_slice(":", 0):
		"side":
			side = what
			kind = ""
			_look_at_one_shown()
		"kind":
			kind = what
			_look_at_one_shown()
		"show":
			look_at_aircraft(what)


# --- layout ----------------------------------------------------------------------------------
func _edge() -> float:
	return maxf(size.x * 0.035, 44.0)      # clear of rounded corners and the camera hole


## The grid's half of the screen.
func _left() -> Rect2:
	return Rect2(_edge(), 24.0, clampf(size.x * 0.49, 640.0, 1100.0), size.y - 48.0)


## What is written about the aircraft, under it.
func _info() -> Rect2:
	var x := _left().end.x + 28.0
	return Rect2(x, size.y - 24.0 - 306.0, size.x - _edge() - x, 306.0)


func _card() -> Vector2:
	var w := (_left().size.x - 14.0 - GAP * (COLUMNS - 1)) / COLUMNS
	return Vector2(w, w * 0.5 + 38.0)


func _take_rect() -> Rect2:
	var p := _info()
	return Rect2(p.position.x + 18.0, p.end.y - 18.0 - 66.0, p.size.x - 36.0, 66.0)


func _looked_row() -> Dictionary:
	for r: Dictionary in rows():
		if r["id"] == looking:
			return r
	return {}


func _layout() -> void:
	var p := _left()
	for i in Sides.ALL.size():
		buttons.append(["side:" + Sides.ALL[i], "", Rect2(p.end.x - 304.0 + i * 157.0, p.position.y, 147.0, 56.0), false, true])
	var have := {"": true}
	for r: Dictionary in rows():
		have[_kind_of(r["id"])] = true
	var tabs := KINDS.filter(func(k: Array) -> bool: return have.has(k[0]))
	var w := (p.size.x - GAP * (KINDS.size() - 1)) / KINDS.size()
	for i in tabs.size():
		buttons.append(["kind:" + String(tabs[i][0]), "", Rect2(p.position.x + i * (w + GAP), p.position.y + 68.0, w, 50.0), false, true])
	list_rect = Rect2(p.position.x, p.position.y + 130.0, p.size.x, p.size.y - 130.0)
	var c := _card()
	var n := shown()
	list_height = ceilf(float(n.size()) / COLUMNS) * (c.y + GAP) - GAP
	for i in n.size():
		list_button("show:" + String(n[i]["id"]), _card_rect(i))
	buttons.append(["close", "BACK", Rect2(size.x - _edge() - 180.0, 24.0, 180.0, 58.0), false])
	var r := _looked_row()
	if not r.is_empty() and r["enabled"]:
		buttons.append(["pick:" + looking, "KEEP THIS ONE" if r["current"] else "TAKE THIS ONE", _take_rect(), true])


func _card_rect(i: int) -> Rect2:
	var c := _card()
	return Rect2(Vector2(list_rect.position.x + (i % COLUMNS) * (c.x + GAP), list_top() + (i / COLUMNS) * (c.y + GAP)), c)


# --- drawing ---------------------------------------------------------------------------------
func _paint() -> void:
	var p := _left()
	if live:
		var shade := Color(0.03, 0.04, 0.045, 0.76)
		var x := p.end.x - 30.0
		draw_rect(Rect2(0, 0, x, size.y), shade)
		draw_polygon(PackedVector2Array([Vector2(x, 0), Vector2(x + 130.0, 0), Vector2(x + 130.0, size.y), Vector2(x, size.y)]),
			PackedColorArray([shade, Color(shade, 0.0), Color(shade, 0.0), shade]))
	else:
		draw_rect(Rect2(Vector2.ZERO, size), Color(0.045, 0.055, 0.06))
	text(Vector2(p.position.x, p.position.y + 41.0), title, fit_size(title, 38, p.size.x - 304.0 - 20.0))
	for b in buttons:
		var id := String(b[0])
		if id.begins_with("side:"):
			_paint_tab(id.get_slice(":", 1), b[2], _down == id)
		elif id.begins_with("kind:"):
			_paint_kind(id.get_slice(":", 1), b[2], _down == id)
	_paint_looked()


func _paint_kind(k: String, r: Rect2, held: bool) -> void:
	var on := k == kind
	var bg := Color(0.3, 0.24, 0.1, 0.95) if on else Color(0.1, 0.12, 0.11, 0.8)
	box(self, r, bg.lightened(0.12) if held else bg, AMBER if on else Color(1, 1, 1, 0.15), 2)
	var label := ""
	for d: Array in KINDS:
		if d[0] == k:
			label = d[1]
	text_centered(r.get_center().x, r.get_center().y + 8.0, label, 23, AMBER if on else DIM)


func _paint_list(ci: Control) -> void:
	var list := shown()
	for i in list.size():
		var r := _card_rect(i)
		if r.end.y < list_rect.position.y or r.position.y > list_rect.end.y:
			continue
		var c: Dictionary = list[i]
		var id: String = c["id"]
		var on := id == looking
		var bg := Color(0.24, 0.27, 0.26, 0.95) if on else Color(0.12, 0.145, 0.14, 0.9)
		box(ci, r, bg.lightened(0.12) if _down == "show:" + id else bg, AMBER if on else Color(1, 1, 1, 0.16), 3 if on else 2)
		picture(ci, id, Rect2(r.position + Vector2(6.0, 6.0), Vector2(r.size.x - 12.0, r.size.y - 42.0)))
		var fs := fit_size(c["name"], 23, r.size.x - 20.0)
		ci.draw_string(font, Vector2(r.position.x + 10.0, r.end.y - 13.0), c["name"], HORIZONTAL_ALIGNMENT_LEFT, -1, fs,
			AMBER if c["current"] else INK)
		var status: String = c["status"]
		if status != "":
			var sfs := fit_size(status, 16, r.size.x - 30.0)
			var w := text_width(status, sfs)
			box(ci, Rect2(r.position + Vector2(7.0, 7.0), Vector2(w + 14.0, 24.0)), Color(0.03, 0.04, 0.04, 0.85), Color(0, 0, 0, 0), 0, 6)
			ci.draw_string(font, r.position + Vector2(14.0, 25.0), status, HORIZONTAL_ALIGNMENT_LEFT, -1, sfs, c["status_color"])


func _paint_looked() -> void:
	if _looked == null:
		return                   # not opened yet
	var p := _info()
	var above := Rect2(p.position.x, 96.0, p.size.x, p.position.y - 108.0)
	if not live:
		picture(self, looking, above)
	elif loading:
		text_outlined(Vector2(above.position.x, above.end.y - 6.0), "LOADING...", 20, AMBER)
	if footer != "":
		paragraph(Vector2(p.position.x, 46.0), footer, p.size.x - 200.0, 18, DIM)
	box(self, p, Color(0.05, 0.065, 0.065, 0.88), Color(1, 1, 1, 0.16), 2, 16)
	var d := _looked
	var row := _looked_row()
	var x := p.position.x + 20.0
	var w := p.size.x - 40.0
	text(Vector2(x, p.position.y + 46.0), d.display_name, fit_size(d.display_name, 38, w))
	var role := d.role_text().get_slice(":", 0) + "  -  NEEDS A RUNWAY" if d.plane else d.kind().to_upper() + " HELICOPTER"
	text(Vector2(x, p.position.y + 74.0), role, 20, AMBER)
	# four numbers
	var facts := [["TOP SPEED", "%d KT" % roundi(d.flight["top_speed_kt"])], ["TROOPS", str(d.seats.size()) if not d.seats.is_empty() else "-"],
		["CARGO HOOK", "%.1f T" % (d.hook_limit / 1000.0) if d.hook_limit > 0.0 else "-"], ["FLARES", str(d.flares) if d.flares > 0 else "-"]]
	var fw := (w - GAP * 3.0) / 4.0
	for i in facts.size():
		var r := Rect2(x + i * (fw + GAP), p.position.y + 86.0, fw, 60.0)
		box(self, r, Color(1, 1, 1, 0.06), Color(0, 0, 0, 0), 0, 8)
		text(r.position + Vector2(12.0, 22.0), facts[i][0], fit_size(facts[i][0], 16, fw - 20.0), DIM)
		text(r.position + Vector2(12.0, 50.0), facts[i][1], 27)
	var arms := d.arms()
	var line := "Unarmed" if arms.is_empty() else ",  ".join(arms)
	var fs := 22
	while fs > 15 and font.get_multiline_string_size(line, HORIZONTAL_ALIGNMENT_LEFT, w, fs).y > 54.0:
		fs -= 1
	paragraph(Vector2(x, p.position.y + 174.0), line, w, fs)
	if not row.is_empty() and not row["enabled"]:       # in the hangar: still in repair, or the one he sits in
		var r := _take_rect()
		box(self, r, Color(0.1, 0.12, 0.11, 0.9), Color(1, 1, 1, 0.15))
		text_centered(r.get_center().x, r.get_center().y + 9.0, row["status"], 26, row["status_color"])
