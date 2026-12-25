class_name CrewHud
extends Control
## What the crew just said, as a line of text low on the screen (the voices are short, and phones
## are often on mute).

var director: CrewDirector
var _font: Font
var _shown := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_font = MenuCanvas.ui_font()


func _process(_dt: float) -> void:
	var now := director.line if director and director.line_left > 0.0 else ""
	if now != _shown:
		_shown = now
		queue_redraw()


func _draw() -> void:
	if _shown == "":
		return
	var fs := 22
	var w := _font.get_string_size(_shown, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	var at := Vector2((size.x - w) * 0.5, size.y * 0.80)
	draw_rect(Rect2(at.x - 14.0, at.y - fs - 3.0, w + 28.0, fs + 15.0), Color(0, 0, 0, 0.45))
	var split := _shown.find(": ") + 1
	var who := _shown.substr(0, split)
	draw_string(_font, at, who, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, MenuCanvas.AMBER)
	draw_string(_font, at + Vector2(_font.get_string_size(who, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 0), _shown.substr(split),
		HORIZONTAL_ALIGNMENT_LEFT, -1, fs, MenuCanvas.INK)
