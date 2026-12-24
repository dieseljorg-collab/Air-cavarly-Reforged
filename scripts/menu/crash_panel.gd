class_name CrashPanel
extends CanvasLayer
## After the A-10 took the game down: which part it was and what the phone recorded, to photograph or copy.

var body := ""
var _buttons := {}                        # name -> Panel


## Puts the panel over `on` when the A-10 did not finish opening the last time.
static func show_if_needed(on: Node) -> CrashPanel:
	var part := A10Loader.died()
	if part == "": return null
	var p := CrashPanel.new()
	p.body = "A-10 stopped at: %s\nSteps: %s\nVersion %s\n%s" % [A10Loader.name_of(part), A10Loader.trail(), ProjectSettings.get_setting("application/config/version", "?"), CrashReport.text()]
	on.add_child(p)
	return p


func _ready() -> void:
	layer = 100
	var back := ColorRect.new()
	back.color = Color(0.03, 0.04, 0.05, 0.97)
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	add_child(back)
	_label("THE A-10 CLOSED THE GAME", Vector2(60, 24), 40, Color(1.0, 0.75, 0.3))
	_label("Please send Claude a screenshot of this page. The next time, the A-10 opens without the part that failed.", Vector2(60, 76), 24, Color.WHITE)
	var t := _label(body, Vector2(60, 116), 19, Color(0.8, 0.88, 0.85))
	t.autowrap_mode = TextServer.AUTOWRAP_ARBITRARY
	t.size = Vector2(1240, 590)
	t.clip_text = true
	_button("COPY", 40.0)
	_button("CLOSE", 140.0)


func _label(s: String, at: Vector2, fs: int, c: Color) -> Label:
	var l := Label.new()
	l.text = s
	l.position = at
	l.add_theme_font_size_override("font_size", fs)
	l.add_theme_color_override("font_color", c)
	l.add_theme_constant_override("line_spacing", -2)
	add_child(l)
	return l


func _button(s: String, y: float) -> void:
	var b := ColorRect.new()
	b.color = Color(0.2, 0.32, 0.3)
	b.position = Vector2(1360, y)
	b.size = Vector2(190, 76)
	add_child(b)
	var l := _label(s, b.position, 30, Color.WHITE)
	l.size = b.size
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_buttons[s] = [b, l]


## Takes every touch while it is up, so the menu below stays still.
func _input(e: InputEvent) -> void:
	if not (e is InputEventScreenTouch or e is InputEventScreenDrag or e is InputEventMouse): return
	get_viewport().set_input_as_handled()
	var t := e as InputEventScreenTouch
	if t == null or not t.pressed: return
	if (_buttons["CLOSE"][0] as ColorRect).get_global_rect().grow(12).has_point(t.position):
		queue_free()
	elif (_buttons["COPY"][0] as ColorRect).get_global_rect().grow(12).has_point(t.position):
		DisplayServer.clipboard_set(body)
		_buttons["COPY"][1].text = "COPIED"
