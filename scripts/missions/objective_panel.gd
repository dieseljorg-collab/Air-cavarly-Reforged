class_name ObjectivePanel
extends Control
## In-game: the mission's objectives down the right side (current one lit, with progress and
## distance/bearing), and a small pause button left of the top buttons. Drawn in code; hides
## while the flight controls' side menu is open.

signal pause_pressed

var director: MissionDirector
var _font: Font


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()


const REDRAW_EVERY := 0.1            # s: a few lines of text that change now and then
var _redraw_t := 0.0

func _process(dt: float) -> void:
	var vs := get_viewport_rect().size
	if size != vs:
		position = Vector2.ZERO
		size = vs
	_redraw_t -= dt
	if _redraw_t <= 0.0:
		_redraw_t = REDRAW_EVERY
		queue_redraw()


func _pause_rect() -> Rect2:
	# left of the CAMERA / GUNNER / MENU row
	var c := director.controls if director != null else null
	if c and c.on_foot:
		return HudLayout.base("heli", "pause", size, c.hidden_buttons)
	return HudLayout.place(c.craft if c else "heli", "pause", size, c.hidden_buttons if c else {})


## The lower edge of the top row, wherever the player put his PAUSE.
func _top_row() -> float:
	return 12.0 + HudLayout.button_size(size).y


func _pause_shown() -> bool:
	return director == null or director.controls == null or director.controls.on_foot or not HudLayout.hidden(director.controls.craft, "pause")


func _input(event: InputEvent) -> void:
	var t := event as InputEventScreenTouch
	if t and t.pressed and _pause_shown() and _pause_rect().has_point(t.position) and not get_tree().paused:
		get_viewport().set_input_as_handled()
		pause_pressed.emit()


var _pause_box: StyleBoxFlat


func _draw() -> void:
	var pr := _pause_rect()
	# same look as the CAMERA / GUNNER / MENU buttons beside it
	if _pause_box == null:
		_pause_box = StyleBoxFlat.new()
		_pause_box.bg_color = Color(0.08, 0.1, 0.09, 0.62)
		_pause_box.border_color = Color(1, 1, 1, 0.45)
		_pause_box.set_border_width_all(2)
		_pause_box.set_corner_radius_all(8)
	if _pause_shown():
		draw_style_box(_pause_box, pr)
		var bw := pr.size.x * 0.14
		draw_rect(Rect2(pr.position + Vector2(pr.size.x * 0.3, pr.size.y * 0.25), Vector2(bw, pr.size.y * 0.5)), Color(1, 1, 1, 0.85))
		draw_rect(Rect2(pr.position + Vector2(pr.size.x * 0.7 - bw, pr.size.y * 0.25), Vector2(bw, pr.size.y * 0.5)), Color(1, 1, 1, 0.85))

	if director == null or director.logic == null:
		return
	if director.controls and director.controls.menu_open:
		return
	var logic := director.logic
	if director.controls and director.controls.sight_mode:
		_draw_short(logic, _top_row() + 8.0)
		return
	var w := 430.0
	var x := size.x - w - 12.0
	var y := _top_row() + 62.0     # under the door-gun ammo counters
	var lines := 1
	var tip_lines := PackedStringArray()
	var shown := _shown(logic)
	for o in shown:
		lines += 1
		if o["state"] == MissionLogic.ObjState.ACTIVE:
			lines += 1
			if o.has("tip"):
				tip_lines = _wrap(o["tip"], w - 66.0, 18)
	var h := 34.0 + lines * 26.0 + tip_lines.size() * 19.0
	MenuCanvas.box(self, Rect2(x, y, w, h), Color(0.05, 0.065, 0.065, 0.55), Color(1, 1, 1, 0.16), 2, 10)
	draw_rect(Rect2(x, y + 9, 4, h - 18), MenuCanvas.AMBER)
	_text(Vector2(x + 14, y + 26), director.mission["name"].to_upper(), 22, MenuCanvas.AMBER)
	_text_right(Vector2(x + w - 12, y + 26), MenuCanvas.clock(logic.time), 21, MenuCanvas.DIM)
	y += 38.0
	var hp := director.heli.global_position
	for o in shown:
		var st: int = o["state"]
		var mark := "[ ]"
		var c := MenuCanvas.DIM
		match st:
			MissionLogic.ObjState.ACTIVE:
				mark = "[>]"
				c = MenuCanvas.INK
			MissionLogic.ObjState.DONE:
				mark = "[x]"
				c = MenuCanvas.GOOD
			MissionLogic.ObjState.FAILED:
				mark = "[-]"
				c = MenuCanvas.BAD
		var label: String = o["text"]
		_text(Vector2(x + 14, y + 18), mark + " " + label, 21, c)
		y += 26.0
		if st == MissionLogic.ObjState.ACTIVE:
			var info := PackedStringArray()
			if o.has("at"):
				var at: Vector2 = o["at"]
				var d := at - Vector2(hp.x, hp.z)
				var deg := fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0)
				info.append("%s m  %03d°" % [_dist(d.length()), int(round(deg))])
			if o["note"] != "":
				info.append(o["note"])
			_text(Vector2(x + 52, y + 16), "   ".join(info), 19, MenuCanvas.AMBER)
			var pw := w - 66.0
			draw_rect(Rect2(x + 52, y + 21, pw, 3), Color(1, 1, 1, 0.15))
			draw_rect(Rect2(x + 52, y + 21, pw * float(o["progress"]), 3), MenuCanvas.AMBER)
			y += 26.0
			# training: the instructor's tip for this step
			for line in tip_lines:
				_text(Vector2(x + 52, y + 12), line, 18, Color(1, 1, 1, 0.8))
				y += 19.0


## A long list would reach down to the buttons on the right: then only the one of the moment, what comes next and the
## optional ones.
func _shown(logic: MissionLogic) -> Array:
	if logic.objectives.size() <= 4 or logic.result != MissionLogic.Result.RUNNING:
		return logic.objectives
	var next := logic.current + 1
	return logic.objectives.filter(func(o: Dictionary) -> bool:
		return o.get("optional", false) or is_same(o, logic.active()) or (next < logic.objectives.size() and is_same(o, logic.objectives[next])))


## In the gunner's sight its buttons need the room: only the objective of the moment, right under the top row.
func _draw_short(logic: MissionLogic, y: float) -> void:
	var o := logic.active()
	if o.is_empty():
		return
	var w := 430.0
	var x := size.x - w - 12.0
	MenuCanvas.box(self, Rect2(x, y, w, 58.0), Color(0.05, 0.065, 0.065, 0.55), Color(1, 1, 1, 0.16), 2, 10)
	_text(Vector2(x + 14, y + 24), o["text"], 20, MenuCanvas.INK)
	_text(Vector2(x + 14, y + 47), o["note"], 18, MenuCanvas.AMBER)
	_text_right(Vector2(x + w - 12, y + 47), MenuCanvas.clock(logic.time), 18, MenuCanvas.DIM)


## Break `s` into lines no wider than `width` pixels at font size `fs`.
func _wrap(s: String, width: float, fs: int) -> PackedStringArray:
	var out := PackedStringArray()
	var line := ""
	for word in s.split(" "):
		var t := word if line == "" else line + " " + word
		if line != "" and _font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
			out.append(line)
			line = word
		else:
			line = t
	if line != "":
		out.append(line)
	return out


func _dist(m: float) -> String:
	return "%.1f k" % (m / 1000.0) if m >= 1000.0 else str(int(m))


func _text(at: Vector2, s: String, fs: int, c: Color) -> void:
	draw_string_outline(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.7))
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


func _text_right(at: Vector2, s: String, fs: int, c: Color) -> void:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	_text(at - Vector2(w, 0), s, fs, c)
