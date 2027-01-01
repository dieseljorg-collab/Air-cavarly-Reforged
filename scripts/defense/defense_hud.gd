class_name DefenseHud
extends Control
## The Defense mode over the flight: a panel at the top with the clock, where the attack comes and the position you
## fly to (a tap opens the map), and marks over the positions and Soviet columns within sight.

const MARKS := 9000.0                # m: positions further off are only on the map
const TOWN_MARKS := 1800.0
const SEEN := 2500.0                 # m: columns this close get a mark, photographed ones from as far as a position
const BLUE := Color(0.45, 0.72, 1.0)
const RED := Color(1.0, 0.32, 0.25)

var director: DefenseDirector
var heli: Helicopter
var controls: TouchControls
var _font: Font
var _panel := Rect2()
var _t := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()


func _process(dt: float) -> void:
	_t += dt
	queue_redraw()


func _input(event: InputEvent) -> void:
	var t := event as InputEventScreenTouch
	if t and t.pressed and _panel.has_area() and _panel.has_point(t.position) and not get_tree().paused:
		get_viewport().set_input_as_handled()
		director.open_map()


func _draw() -> void:
	_panel = Rect2()
	if director == null or controls.on_foot:
		return
	_marks()
	if controls.menu_open or controls.calib_open or not controls.crash_dialog.is_empty() or controls.sight_mode:
		return
	# between the squad's lines on the left and the buttons on the right
	var w := clampf(size.x * 0.27, 330.0, 430.0)
	var x := size.x * 0.53 - w * 0.5
	var y := 10.0
	var wave := director.phase == "wave"
	var p := director.marked
	var h := 66.0 if p == null else 114.0
	_panel = Rect2(x, y, w, h)
	MenuCanvas.box(self, _panel, Color(0.05, 0.065, 0.065, 0.62), Color(1, 1, 1, 0.2), 2, 10)
	draw_rect(Rect2(x, y + 9, 4, h - 18), RED if wave else MenuCanvas.AMBER)
	var title: String = {"prepare": "PREPARE", "lull": "NEXT ATTACK IN", "won": "FULDA HOLDS", "lost": "FULDA HAS FALLEN"}.get(director.phase, "ATTACK %d OF %d" % [director.wave + 1, DefensePlan.WAVES.size()])
	_text(Vector2(x + 14, y + 28), title, 22, RED if wave else MenuCanvas.AMBER)
	if director.phase in ["prepare", "lull", "wave"]:
		_right(Vector2(x + w - 12, y + 28), MenuCanvas.clock(maxf(director.time_left, 0.0)), 24, MenuCanvas.INK)
	_text(Vector2(x + 14, y + 53), director.threat(), 18, MenuCanvas.INK)
	if p:
		var d := Vector2(p.center.x - heli.global_position.x, p.center.z - heli.global_position.z)
		_text(Vector2(x + 14, y + 81), p.name, 20, BLUE)
		_right(Vector2(x + w - 12, y + 81), "%.1f KM  %03d°" % [d.length() / 1000.0, int(fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0))], 20, BLUE)
		_text(Vector2(x + 14, y + 104), p.summary(), _fit(p.summary(), 17, w - 28), MenuCanvas.DIM)


func _marks() -> void:
	var cam := get_viewport().get_camera_3d()
	var screen := get_viewport_rect().grow(150.0)
	if cam == null:
		return
	for p in director.posts:
		var at := p.center + Vector3(0, 14, 0)
		var d := at.distance_to(cam.global_position)
		if (d > MARKS and p != director.marked) or d < 120.0 or cam.is_position_behind(at):
			continue
		var s := cam.unproject_position(at)
		if not screen.has_point(s):
			continue
		var col := MenuCanvas.DIM if p.lost else BLUE
		var k := 7.0 if p != director.marked else 10.0
		draw_colored_polygon(PackedVector2Array([s + Vector2(0, -k), s + Vector2(k, 0), s + Vector2(0, k), s + Vector2(-k, 0)]), Color(col, 0.9))
		_text(s + Vector2(k + 5, 6), "%.1f km" % (d / 1000.0) if d < 3000.0 else "%s  %.1f km" % [p.name, d / 1000.0], 17, Color(col, 0.95))
	for t in director.towns:             # a town of ours close by: its name and who holds it
		var at := t.center + Vector3(0, 16, 0)
		var d := at.distance_to(cam.global_position)
		if t.lost or d > TOWN_MARKS or d < 90.0 or cam.is_position_behind(at):
			continue
		var s := cam.unproject_position(at)
		if not screen.has_point(s):
			continue
		draw_rect(Rect2(s - Vector2(4, 4), Vector2(8, 8)), Color(BLUE, 0.85))
		_text(s + Vector2(10, 5), "%s  %d MEN" % [t.name, t.fit_men()], 15, Color(BLUE, 0.85))
	for c in director.columns:
		if c.state == "gone" or c.beaten():
			continue
		var at := c.position() + Vector3(0, 6, 0)
		if at.distance_to(cam.global_position) > (MARKS if director.time < director.seen_until else SEEN) or cam.is_position_behind(at):
			continue
		var s := cam.unproject_position(at)
		if not screen.has_point(s):
			continue
		draw_colored_polygon(PackedVector2Array([s + Vector2(-9, -8), s + Vector2(9, -8), s + Vector2(0, 7)]), Color(RED, 0.6 + 0.4 * sin(_t * 5.0)))
		_text(s + Vector2(14, 4), "COLUMN  %d" % c.living().size(), 17, RED)


func _fit(s: String, fs: int, width: float) -> int:
	while fs > 11 and _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width:
		fs -= 1
	return fs


func _text(at: Vector2, s: String, fs: int, c: Color) -> void:
	draw_string_outline(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.7))
	draw_string(_font, at, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, c)


func _right(at: Vector2, s: String, fs: int, c: Color) -> void:
	_text(at - Vector2(_font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 0), s, fs, c)
