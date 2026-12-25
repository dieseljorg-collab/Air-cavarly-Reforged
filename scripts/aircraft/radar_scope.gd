class_name RadarScope
extends Control
## The radar warning scope over the damage diagram, for aircraft that carry a receiver: our nose is up,
## each radar stands where it is ("23" = a Shilka), the further out the further away. A diamond round it:
## it follows us; flashing red: its guns are laid. A missile the warner sees stands there as a red M.
## There only while there is something on it, in the cockpit too: the scope on the real panel shows the
## same but is a thumbnail on a phone. The receiver's switch in the full cockpits works for both.

const GREEN := Color(0.45, 1.0, 0.5)
const AMBER := Color(1.0, 0.75, 0.2)
const RED := Color(1.0, 0.25, 0.15)
const EVERY := 1.0 / 15.0
const STAYS := 4.0                   # s it stays after the last one has gone

var heli: Helicopter
var controls: TouchControls
var _font: Font
var _t := 0.0
var _owed := 0.0
var _left := 0.0


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()
	hide()


func missile() -> bool:
	return heli.def.missile_warner and heli.incoming_missile_m != INF


func _process(dt: float) -> void:
	_t += dt
	_left = STAYS if heli.radar.level() >= 0 or missile() else _left - dt
	visible = _left > 0.0 and heli.radar.hears() and not heli.fm.crashed and not heli.autopilot.is_valid() \
			and not controls.on_foot
	_owed -= dt
	if visible and _owed <= 0.0:
		_owed = EVERY
		queue_redraw()


func _draw() -> void:
	var r := size.y * 0.095
	var c := Vector2(maxf(size.x * 0.16, 200.0), size.y * 0.285)
	draw_circle(c, r, Color(0.02, 0.05, 0.03, 0.6), true, -1.0, true)
	draw_arc(c, r, 0, TAU, 48, Color(GREEN, 0.8), 2.0, true)
	for k in 12:
		var d := Vector2.from_angle(k * TAU / 12.0)
		draw_line(c + d * r, c + d * r * (0.86 if k % 3 == 0 else 0.93), Color(GREEN, 0.8), 1.5)
	draw_line(c - Vector2(5, 0), c + Vector2(5, 0), GREEN, 1.5)
	draw_line(c - Vector2(0, 5), c + Vector2(0, 5), GREEN, 1.5)
	var blink := fmod(_t, 0.3) < 0.18
	for ct: Dictionary in heli.radar.contacts():
		var level := int(ct["level"])
		var p := c + RadarDefence.on_scope(heli.fm.pos, heli.fm.basis, ct["pos"]) * r
		var col: Color = [GREEN, AMBER, RED][level]
		if level == RadarDefence.Level.LOCK and not blink:
			col = Color(col, 0.35)
		_word(p, ct["tag"], col)
		if level >= RadarDefence.Level.TRACK:
			var s := 18.0
			draw_polyline(PackedVector2Array([p + Vector2(0, -s), p + Vector2(s, 0), p + Vector2(0, s), p + Vector2(-s, 0), p + Vector2(0, -s)]), col, 2.0, true)
	if missile() and heli.incoming_missile_at != Vector3.INF:
		var way := RadarDefence.on_scope(heli.fm.pos, heli.fm.basis, heli.incoming_missile_at).normalized()
		_word(c + way * r * 0.6, "M", RED if blink else Color(RED, 0.4), 20)
	if heli.radar.jamming():
		var at := c + Vector2(r + 10.0, 6.0)
		var words := "JAMMING %d" % ceili(heli.radar.jam_left)
		draw_string_outline(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, 4, Color(0, 0, 0, 0.8))
		draw_string(_font, at, words, HORIZONTAL_ALIGNMENT_LEFT, -1, 18, GREEN)


func _word(at: Vector2, s: String, col: Color, fs := 18) -> void:
	var w := _font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var p := at + Vector2(-w * 0.5, fs * 0.36)
	draw_string_outline(_font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, 4, Color(0, 0, 0, 0.8))
	draw_string(_font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, col)
