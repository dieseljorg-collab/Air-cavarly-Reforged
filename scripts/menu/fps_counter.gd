class_name FpsCounter
extends Label
## SETTINGS > GRAPHICS > FPS: frames per second, and the slowest frame of the last second, at
## the top of the game screen between the status lines and the buttons (to see what the graphics
## setting does on a phone).

var _t := 0.0
var _worst := 0.0


func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	set_anchors_preset(Control.PRESET_CENTER_TOP)
	grow_horizontal = Control.GROW_DIRECTION_BOTH
	horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	position.y = 8.0
	offset_left = -120.0
	offset_right = 280.0
	add_theme_font_size_override("font_size", 20)
	add_theme_color_override("font_color", Color(1.0, 0.85, 0.4))
	add_theme_color_override("font_outline_color", Color(0, 0, 0))
	add_theme_constant_override("outline_size", 6)


func _process(dt: float) -> void:
	_worst = maxf(_worst, dt)
	_t += dt
	if _t < 1.0:
		return
	text = "%d FPS  (slowest %d ms)  %s" % [Engine.get_frames_per_second(), roundi(_worst * 1000.0),
		GraphicsQuality.NAMES.get(GraphicsQuality.current, "") + ("  SAVER" if BatterySaver.active() else "") + ("  AUTO -%d" % FramePace.now() if FramePace.now() > 0 else "")]
	_t = 0.0
	_worst = 0.0
