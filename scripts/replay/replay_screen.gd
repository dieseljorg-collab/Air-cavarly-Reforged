class_name ReplayScreen
extends MenuCanvas
## The replay's controls over the picture: EXIT (top right), a time bar to drag through the last
## minute (red tick = crash, white tick = a restart), BACK 10S, PLAY / PAUSE, SPEED (1x, 1/2,
## 1/4, solo only) and CAMERA (AUTO, CHASE, ORBIT, FLYBY, TOWER, COCKPIT). Drag anywhere else
## on the picture to look around.

var director: ReplayDirector
var _bar_touch := -1
var _look_touch := -1
var _look_last := Vector2.ZERO
var _blink := 0.0


func _ready() -> void:
	super()
	dim_background = 0.0
	name = "ReplayScreen"


func _process(dt: float) -> void:
	_blink += maxf(dt, 1.0 / 60.0) if Engine.time_scale > 0.0 else 1.0 / 60.0
	super(dt)


func _bh() -> float:
	return clampf(size.y * 0.085, 48.0, 66.0)


func bar_rect() -> Rect2:
	var bh := _bh()
	return Rect2(28.0, size.y - bh - 18.0 - 44.0, size.x - 56.0, 22.0)


func _layout() -> void:
	if director == null:
		return
	var bh := _bh()
	var y := size.y - bh - 16.0
	buttons.append(["exit", "EXIT REPLAY", Rect2(size.x - 24.0 - 210.0, 16.0, 210.0, bh), true])
	buttons.append(["back", "BACK 10 S", Rect2(24.0, y, 170.0, bh), false])
	var play := "PLAY" if director.paused or director.at_end else "PAUSE"
	if director.at_end:
		play = "PLAY AGAIN"
	buttons.append(["play", play, Rect2(206.0, y, 190.0, bh), false])
	if not director.coop:
		var sp := ["SPEED 1X", "SPEED 1/2", "SPEED 1/4"]
		buttons.append(["speed", sp[director.speed_index], Rect2(408.0, y, 170.0, bh), false])
	var cw := 290.0
	buttons.append(["cam", "CAM: " + director.camera_name(), Rect2(size.x - 24.0 - cw, y, cw, bh), false])


func _on_pressed(id: String) -> void:
	match id:
		"exit": director.stop()
		"back": director.back(10.0)
		"play": director.toggle_pause()
		"speed": director.cycle_speed()
		"cam": director.cycle_camera()


func _bar_time(x: float) -> float:
	var r := bar_rect()
	var u := clampf((x - r.position.x) / r.size.x, 0.0, 1.0)
	var rec := director.recorder
	return rec.start_time() + u * rec.duration()


func _input(event: InputEvent) -> void:
	if director == null or not director.playing:
		return
	if event is InputEventScreenTouch:
		var tch := event as InputEventScreenTouch
		if tch.pressed:
			for b in buttons:
				if (b[2] as Rect2).grow(4.0).has_point(tch.position):
					_down = b[0]
					get_viewport().set_input_as_handled()
					return
			if _bar_touch == -1 and bar_rect().grow_individual(0, 22, 0, 18).has_point(tch.position):
				_bar_touch = tch.index
				director.seek(_bar_time(tch.position.x))
			elif _look_touch == -1:
				_look_touch = tch.index
				_look_last = tch.position
				director.look(Vector2.ZERO, true)
		else:
			if tch.index == _bar_touch:
				_bar_touch = -1
			elif tch.index == _look_touch:
				_look_touch = -1
				director.look(Vector2.ZERO, false)
			elif _down != "":
				var hit := ""
				for b in buttons:
					if (b[2] as Rect2).grow(4.0).has_point(tch.position):
						hit = b[0]
				var was := _down
				_down = ""
				if hit == was:
					_on_pressed(hit)
		get_viewport().set_input_as_handled()
	elif event is InputEventScreenDrag:
		var dr := event as InputEventScreenDrag
		if dr.index == _bar_touch:
			director.seek(_bar_time(dr.position.x))
		elif dr.index == _look_touch:
			director.look(dr.position - _look_last, true)
			_look_last = dr.position
		get_viewport().set_input_as_handled()


func _paint() -> void:
	if director == null:
		return
	var rec := director.recorder
	# dark backing so the buttons read over bright sky and sand (MenuCanvas draws them on top)
	for b in buttons:
		if not b[3]:
			draw_rect(b[2], Color(0.03, 0.04, 0.05, 0.55))
	# REPLAY tag, top left, with a blinking dot
	var on := fmod(_blink, 1.0) < 0.6
	draw_circle(Vector2(44, 50), 11.0, Color(0.95, 0.15, 0.1, 1.0 if on else 0.25))
	text_outlined(Vector2(66, 62), "REPLAY", 34, INK)
	var behind := rec.end_time() - director.t
	var info := "-%s" % clock(ceilf(behind)) if behind > 0.05 else "END"
	if not director.coop and director.speed_index > 0:
		info += "   SLOW MOTION"
	if director.paused and not director.at_end:
		info += "   PAUSED"
	text_outlined(Vector2(66, 98), info, 24, AMBER)
	if director.coop:
		text_outlined(Vector2(66, 130), "CO-OP: THE GAME GOES ON", 20, DIM)

	# time bar
	var r := bar_rect()
	draw_rect(r, Color(0, 0, 0, 0.45))
	var u := 0.0 if rec.duration() <= 0.0 else (director.t - rec.start_time()) / rec.duration()
	draw_rect(Rect2(r.position, Vector2(r.size.x * u, r.size.y)), Color(AMBER, 0.75))
	draw_rect(r, Color(1, 1, 1, 0.5), false, 2.0)
	for ct in rec.cut_times():
		_tick(ct, Color(1, 1, 1, 0.9))
	for e in rec.events:
		if e[1] == "crash":
			_tick(e[0], Color(1.0, 0.25, 0.2))
	var kx := r.position.x + r.size.x * u
	draw_rect(Rect2(kx - 4.0, r.position.y - 8.0, 8.0, r.size.y + 16.0), INK)
	var s := "-%s" % clock(rec.duration())
	text_outlined(Vector2(r.position.x, r.position.y - 12.0), s, 18, DIM, 4)
	var nw := font.get_string_size("NOW", HORIZONTAL_ALIGNMENT_LEFT, -1, 18).x
	text_outlined(Vector2(r.end.x - nw, r.position.y - 12.0), "NOW", 18, DIM, 4)
	if director.cam_mode in [ReplayDirector.Cam.CHASE, ReplayDirector.Cam.ORBIT, ReplayDirector.Cam.COCKPIT]:
		text_centered(size.x * 0.5, r.position.y - 12.0, "drag to look around", 18, DIM, 4)


func _tick(at: float, c: Color) -> void:
	var rec := director.recorder
	if rec.duration() <= 0.0:
		return
	var r := bar_rect()
	var x := r.position.x + r.size.x * (at - rec.start_time()) / rec.duration()
	draw_line(Vector2(x, r.position.y - 6.0), Vector2(x, r.end.y + 6.0), c, 3.0)
