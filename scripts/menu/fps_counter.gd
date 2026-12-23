class_name FpsCounter
extends Label
## SETTINGS > GRAPHICS > FPS: frames per second, and the slowest frame of the last second, at
## the top of the game screen between the status lines and the buttons (to see what the graphics
## setting does on a phone). The next lines say where a frame's time goes and what holds the
## phone back:
##   GAME      the game's own scripts (AI, flight, the buttons)
##   DRAW      the processor's work to hand the picture to the graphics chip, with the number of
##             separate pieces (draw calls) that takes
##   GRAPHICS  the graphics chip itself ("?" where the phone doesn't tell)

var _t := 0.0
var _worst := 0.0
var _frames := 0
var _game_us := 0
var _draw_ms := 0.0
var _gpu_ms := 0.0
var _vp: RID


## Two of these, the first and the last node to run, time everything between them.
class Clock:
	extends Node
	var other: Clock
	var at := 0
	var total := 0

	func _init(first: Clock = null) -> void:
		other = first
		process_priority = 100000 if first else -100000
		process_physics_priority = process_priority
		process_mode = Node.PROCESS_MODE_ALWAYS

	func _process(_dt: float) -> void:
		_mark()

	func _physics_process(_dt: float) -> void:
		_mark()

	func _mark() -> void:
		at = Time.get_ticks_usec()
		if other:
			total += at - other.at


var _end: Clock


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
	var first := Clock.new()
	_end = Clock.new(first)
	add_child(first)
	add_child(_end)
	_vp = get_viewport().get_viewport_rid()
	RenderingServer.viewport_set_measure_render_time(_vp, true)


func _exit_tree() -> void:
	RenderingServer.viewport_set_measure_render_time(_vp, false)


func _process(dt: float) -> void:
	_worst = maxf(_worst, dt)
	_t += dt
	_frames += 1
	_draw_ms += RenderingServer.viewport_get_measured_render_time_cpu(_vp) + RenderingServer.get_frame_setup_time_cpu()
	_gpu_ms += RenderingServer.viewport_get_measured_render_time_gpu(_vp)
	if _t < 1.0:
		return
	var game := (_end.total - _game_us) / 1000.0 / _frames
	_game_us = _end.total
	var draw := _draw_ms / _frames
	var gpu := _gpu_ms / _frames
	var auto := "  AUTO -%d" % FramePace.now() if FramePace.now() > 0 else ""
	text = "%d FPS  (slowest %d ms)  %s\nGAME %.1f  DRAW %.1f (%d)  GRAPHICS %s ms\n%s" % [
		Engine.get_frames_per_second(), roundi(_worst * 1000.0),
		GraphicsQuality.NAMES.get(GraphicsQuality.current, "") + ("  SAVER" if BatterySaver.active() else "") + auto,
		game, draw, int(Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)),
		"%.1f" % gpu if gpu > 0.0 else "?", verdict(game + draw, gpu, _frames / _t, Engine.max_fps)]
	_t = 0.0
	_worst = 0.0
	_frames = 0
	_draw_ms = 0.0
	_gpu_ms = 0.0


## What keeps the frame rate under the cap: the processor (`cpu` ms a frame), the graphics chip
## (`gpu` ms), or nothing.
static func verdict(cpu: float, gpu: float, fps: float, cap: int) -> String:
	if cap <= 0 or fps >= cap * 0.93:
		return "KEEPS UP"
	return "GRAPHICS CHIP LIMITS" if gpu > cpu else "PROCESSOR LIMITS"
