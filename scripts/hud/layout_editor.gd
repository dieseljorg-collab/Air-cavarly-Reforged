class_name LayoutEditor
extends MenuCanvas
## SETTINGS or PAUSE > BUTTON LAYOUT: every button of the flying screen where it is now. Drag one to move it, tap it
## to make it smaller, bigger or to hide it. Each of the three pages (helicopters, jets, gunner) is its own. What you
## change is kept at once (HudLayout). The bar stands in the free middle; a button you put there can still be dragged.

signal closed

var page := "heli"
## The buttons of the top row that the aircraft being flown does not have (from PAUSE).
var gone := {}
var chosen := ""
var _finger := -1
var _from := Vector2.ZERO
var _grip := Vector2.ZERO          # from the finger to the middle of what it holds
var _under := ""                   # the button below the finger
var _moving := false
var _asked := false                # RESET was tapped once


func _ready() -> void:
	super()
	dim_background = 0.9
	set_anchors_preset(Control.PRESET_FULL_RECT)
	size = get_viewport_rect().size


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		_done()
	elif what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		_let_go()


func items() -> Array:
	return HudLayout.ITEMS[page].filter(func(it: Array) -> bool: return not (it[0] in HudLayout.TOPS and gone.has(it[0])))


func rect_of(id: String) -> Rect2:
	return HudLayout.place(page, id, size, gone)


func _kind(id: String) -> String:
	for it: Array in HudLayout.ITEMS[page]:
		if it[0] == id:
			return it[2]
	return ""


## The button at `at`: the chosen one first, then the smallest.
func item_at(at: Vector2) -> String:
	if chosen != "" and rect_of(chosen).has_point(at):
		return chosen
	var best := ""
	var least := INF
	for it: Array in items():
		var r := rect_of(it[0])
		if r.has_point(at) and r.get_area() < least:
			least = r.get_area()
			best = it[0]
	return best


## Two buttons a finger could mix up. Only what the player moved can be at fault.
func clashes(id: String) -> bool:
	if page == "gun" or HudLayout.hidden(page, id):
		return false        # the gun page holds the buttons of several guns, never all at once
	var own: Dictionary = HudLayout._own.get(page, {})
	var a := rect_of(id)
	for it: Array in items():
		var o: String = it[0]
		if o == id or HudLayout.hidden(page, o) or not (own.has(id) or own.has(o)) or "damage" in [id, o] or "tilt" in [id, o]:
			continue
		var b := rect_of(o)
		if _kind(id) == "round" and it[2] == "round":
			if a.get_center().distance_to(b.get_center()) < (a.size.x + b.size.x) * 0.46:
				return true
		elif a.grow(-4.0).intersects(b.grow(-4.0)):
			return true
	return false


func _change(middle: Vector2, bigger: float, hide: bool) -> void:
	HudLayout.put(page, chosen, middle / size, bigger, hide)


func _resize(by: float) -> void:
	_change(rect_of(chosen).get_center(), HudLayout.scale_of(page, chosen) + by, HudLayout.hidden(page, chosen))
	HudLayout.save_layout()


func _layout() -> void:
	if _moving:
		return
	var w := clampf(size.x * 0.11, 126.0, 176.0)
	var h := clampf(size.y * 0.085, 46.0, 62.0)
	var x := size.x * 0.5 - w * 1.5 - 8.0
	var y := size.y * 0.27
	for i in 3:
		buttons.append(["page_" + HudLayout.PAGES[i][0], HudLayout.PAGES[i][1], Rect2(x + i * (w + 8.0), y, w, h), page == HudLayout.PAGES[i][0]])
	y += h + 62.0
	if chosen != "":
		buttons.append(["smaller", "SMALLER", Rect2(x, y, w, h), false])
		buttons.append(["bigger", "BIGGER", Rect2(x + w + 8.0, y, w, h), false])
		if chosen not in HudLayout.KEEP:
			buttons.append(["hide", "SHOW" if HudLayout.hidden(page, chosen) else "HIDE", Rect2(x + (w + 8.0) * 2.0, y, w, h), false])
	y += h + 10.0
	if HudLayout.changed(page):
		buttons.append(["reset", "SURE?" if _asked else "RESET ALL", Rect2(x, y, w, h), false])
	buttons.append(["done", "DONE", Rect2(x + (w + 8.0) * 2.0, y, w, h), true])


func _middle_text(s: String, y: float, fs: int, col: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	text(Vector2((size.x - w) * 0.5, y), s, fs, col)


func _paint() -> void:
	for it: Array in items():
		if it[0] != chosen:
			_draw_item(it)
	if not _moving:
		var h := clampf(size.y * 0.085, 46.0, 62.0)
		var y := size.y * 0.27 + h + 40.0
		if chosen == "":
			_middle_text("Drag a button to move it, tap it for more", y, 22, DIM)
		else:
			var it: Array = items().filter(func(i: Array) -> bool: return i[0] == chosen)[0]
			_middle_text("%s   %d%%%s" % [it[1], roundi(HudLayout.scale_of(page, chosen) * 100.0),
				"   HIDDEN" if HudLayout.hidden(page, chosen) else ("   overlaps another button" if clashes(chosen) else "")], y, 24,
				BAD if clashes(chosen) else INK)
	for it: Array in items():
		if it[0] == chosen:
			_draw_item(it)


func _draw_item(it: Array) -> void:
	var id: String = it[0]
	var r := rect_of(id)
	var hid := HudLayout.hidden(page, id)
	var line := AMBER if id == chosen else (BAD if clashes(id) else Color(1, 1, 1, 0.55))
	var fill := Color(0.22, 0.27, 0.26, 0.85)
	if hid:
		line.a *= 0.45
		fill.a = 0.2
	if it[2] == "round":
		draw_circle(r.get_center(), r.size.x * 0.5, fill)
		draw_arc(r.get_center(), r.size.x * 0.5, 0.0, TAU, 48, line, 3.0, true)
	else:
		box(self, r, fill, line, 3)
	var words := PackedStringArray([it[1]])
	if r.size.x < 120.0 or it[2] == "round":
		words = (it[1] as String).split(" ")
	var fs := 22
	for s in words:
		fs = fit_size(s, fs, maxf(r.size.x - 10.0, 40.0))
	var y := r.get_center().y - (words.size() - 1) * fs * 0.55 + fs * 0.35
	for s in words:
		var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
		text(Vector2(r.get_center().x - w * 0.5, y), s, fs, Color(INK, 0.4) if hid else INK)
		y += fs * 1.1


func _input(event: InputEvent) -> void:
	if not is_visible_in_tree():
		return
	var t := event as InputEventScreenTouch
	var d := event as InputEventScreenDrag
	if t and t.pressed and _finger < 0:
		_finger = t.index
		_from = t.position
		_under = item_at(t.position)
		_grip = rect_of(_under).get_center() - t.position if _under != "" else Vector2.ZERO
		super(event)
	elif d and d.index == _finger:
		if not _moving and _under != "" and d.position.distance_to(_from) > DRAG_START:
			_moving = true
			_down = ""
			chosen = _under
			_asked = false
		if _moving:
			_change(d.position + _grip, HudLayout.scale_of(page, chosen), HudLayout.hidden(page, chosen))
	elif t and not t.pressed and t.index == _finger:
		_finger = -1
		if _moving:
			_moving = false
			_change(rect_of(chosen).get_center(), HudLayout.scale_of(page, chosen), HudLayout.hidden(page, chosen))
			HudLayout.save_layout()
		elif _down != "":
			super(event)
		else:
			chosen = _under
			_asked = false
	get_viewport().set_input_as_handled()


func _let_go() -> void:
	if _moving:
		HudLayout.save_layout()
	_finger = -1
	_moving = false
	_down = ""


func _on_pressed(id: String) -> void:
	var sure := id == "reset" and _asked
	_asked = id == "reset" and not _asked
	if sure:
		HudLayout.reset(page)
		HudLayout.save_layout()
		chosen = ""
	match id:
		"smaller": _resize(-0.1)
		"bigger": _resize(0.1)
		"hide":
			_change(rect_of(chosen).get_center(), HudLayout.scale_of(page, chosen), not HudLayout.hidden(page, chosen))
			HudLayout.save_layout()
		"done": _done()
	if id.begins_with("page_"):
		page = id.trim_prefix("page_")
		chosen = ""


func _done() -> void:
	_let_go()
	closed.emit()
