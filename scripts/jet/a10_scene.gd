class_name A10Scene
extends Node3D
## The A-10 to sit in and to walk around: the aircraft on its ramp, the systems running, the four
## displays, the sounds and the touch controls. It cannot fly yet.

const SCENE := "res://scenes/a10_cockpit.tscn"
const TICK := 1.0 / 30.0

var s: A10Systems
var pit: A10Cockpit
var screens: A10Screens
var ramp: A10Ramp
var outside: A10Outside
var out := false                          # looking from outside
var orbit := Vector3(35, 12, 21)          # degrees round, degrees up, metres away
var aim := Vector3(0, -0.2, 4.6)          # the point looked at from outside
var _orbit_now := orbit
var _aim_now := aim
var sound: A10Sound
var touch: A10Touch
var cam: Camera3D
var steps: A10Checklist
var look := Vector2(0, -22)               # degrees: left, up
var fov := 62.0
var _look_now := look
var _fov_now := fov
var _left := 0.0
var _shake := 0.0
var _gone := 0.0                          # seconds since the ejection


var ready_to_use := false
var _wait: Label


## Everything at once on a computer; on a phone one part after the other (see A10Loader).
func _ready() -> void:
	set_process(false)
	var phone := OS.has_feature("mobile") or OS.get_environment("A10_STEPS") != ""
	var layer := CanvasLayer.new()
	add_child(layer)
	var back := ColorRect.new()
	if phone:
		back.color = Color(0.05, 0.06, 0.07)
		back.set_anchors_preset(Control.PRESET_FULL_RECT)
		layer.add_child(back)
		_wait = Label.new()
		_wait.add_theme_font_override("font", MenuCanvas.ui_font())
		_wait.add_theme_font_size_override("font_size", 46)
		_wait.add_theme_color_override("font_outline_color", Color.BLACK)
		_wait.add_theme_constant_override("outline_size", 8)
		_wait.position = Vector2(60, 40)
		layer.add_child(_wait)
	var n := 0
	for part: String in A10Loader.PARTS:
		n += 1
		if phone:
			A10Loader.opening(part)
			_wait.text = "OPENING THE A-10   %d / %d   %s" % [n, A10Loader.PARTS.size(), A10Loader.PARTS[part]]
			await _drawn(2 if A10Loader.fine else 14)      # the first time slowly enough to read the name
			back.color.a = 0.0
		_open(part, layer)
		if phone:
			if part == "running": _wait.queue_free()
			await _drawn(12)
	if phone:
		await _drawn(90)
		if is_inside_tree(): A10Loader.done(true)
	if not A10Loader.plain.is_empty():
		var less := PackedStringArray()
		for part: String in A10Loader.plain: less.append(A10Loader.name_of(part))
		touch.say("Simpler on this phone: " + ", ".join(less))


func _drawn(frames: int) -> void:
	for k in frames:
		if not is_inside_tree(): return
		await get_tree().process_frame


func _open(part: String, layer: CanvasLayer) -> void:
	if not is_inside_tree(): return
	match part:
		"sky":
			ramp = A10Ramp.new()
			add_child(ramp)
			cam = Camera3D.new()              # only now: before this there is nothing to draw
			cam.near = 0.03
			cam.far = 9000.0
			cam.position = Vector3(0, 1.1, 0.66)
			cam.fov = fov
			add_child(cam)
			cam.make_current()
			GraphicsQuality.apply(GameSettings.graphics(), get_viewport(), ramp.sun, ramp.env)
			# small lettering needs a sharp picture, and this scene is light enough to afford it
			if get_viewport().msaa_3d == Viewport.MSAA_DISABLED:
				get_viewport().scaling_3d_scale = clampf(950.0 / maxf(DisplayServer.window_get_size().y, 1.0), 0.5, 1.0)
			if A10Loader.plain.has(part): ramp.sun.shadow_enabled = false
			if ramp.sun.shadow_enabled:       # only the cockpit itself throws a shadow
				ramp.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
				ramp.sun.directional_shadow_max_distance = 6.0
		"ground":
			ramp.lay_ground()
		"cockpit":
			pit = A10Cockpit.new()
			add_child(pit)
			cam.position = pit.eye
			cam.rotation_degrees = Vector3(look.y, look.x, 0)
			pit.model.visible = A10Loader.plain.get(part, 0) < 2
		"glass":
			pit.mesh("glass").visible = not A10Loader.plain.has(part)
		"hud":
			screens = A10Screens.new()
			add_child(screens)
			reset()
			if not A10Loader.plain.has(part): screens.build_hud()
		"screens":
			if not A10Loader.plain.has(part):
				screens.build_tubes()
				# the left Maverick, looking at the target tank
				screens.tv_cam.look_at_from_position(Vector3(-3.63, -1.05, 3.6), Vector3(26.0, -1.0, -940.0))
				screens.tv_cam.fov = 1.6
		"outside":
			if not A10Loader.plain.has(part):
				outside = A10Outside.new()
				add_child(outside)
		"sound":
			sound = A10Sound.new()
			sound.silent = A10Loader.plain.has(part)
			add_child(sound)
		"running":
			touch = A10Touch.new()
			touch.scene = self
			layer.add_child(touch)
			ready_to_use = true
			set_process(true)


## Cold and dark again.
func reset() -> void:
	s = A10Systems.new()
	s.setup(pit.items)
	s.step(TICK)
	steps = A10Checklist.new()
	screens.setup(s, pit)
	pit.stick = Vector2.ZERO
	pit.pedals = 0.0
	_gone = 0.0


func _process(dt: float) -> void:
	_left = minf(_left + dt, TICK * 4.0)
	var ticked := false
	while _left >= TICK:
		_left -= TICK
		s.step(TICK)
		ticked = true
		var was := steps.at
		if steps.update(s) and was != steps.at:
			sound.play("tone")
	if ticked:
		_react()
		pit.canopy_lost = s.canopy_lost
		pit.circuits = s.circuits()
		pit.body.set_shader_parameter("flood", Vector3(1.0, 0.86, 0.62) * s.flood() * 0.4)
		pit.pose(s.sw, s.val, s.lit, TICK)
		var lights := A10Effects.lights(s)
		ramp.show_lights(lights)
		if outside: outside.step(s, pit.stick, pit.pedals, lights, TICK)
		sound.step(A10Effects.hum(s), s.firing, 0.0 if out else 1.0 - s.canopy)
	screens.step(dt)
	_view(dt)


var _was_caution := false
func _react() -> void:
	for e in s.events:
		if e.begins_with("say:"): touch.say(e.substr(4))
		else: sound.play(e)
	s.events.clear()
	if s._master and not _was_caution: sound.play("caution")
	_was_caution = s._master
	if s.firing:
		_shake = 1.0
		Haptics.buzz(40, 0.7)


## In the seat, or outside.
func go_outside(on: bool) -> void:
	if outside == null:
		touch.say("The outside view is off: it closed the game on this phone")
		return
	out = on
	outside.view(not on)
	pit.visible = not on
	cam.near = 0.1 if on else 0.03
	_orbit_now = orbit
	_aim_now = aim
	if ramp.sun.shadow_enabled:
		ramp.sun.directional_shadow_max_distance = 45.0 if on else 6.0


func _view_outside(dt: float) -> void:
	orbit.y = clampf(orbit.y, -8.0, 80.0)
	orbit.z = clampf(orbit.z, 2.2, 60.0)
	var k := 1.0 - exp(-dt * 10.0)
	_orbit_now = _orbit_now.lerp(orbit, k)
	_aim_now = _aim_now.lerp(aim, k)
	var a := Vector2(deg_to_rad(_orbit_now.x), deg_to_rad(_orbit_now.y))
	var at := _aim_now + Vector3(-sin(a.x) * cos(a.y), sin(a.y), -cos(a.x) * cos(a.y)) * _orbit_now.z
	at.y = maxf(at.y, A10Ramp.GROUND + 0.25)
	cam.look_at_from_position(at, _aim_now)
	cam.fov = 50.0


func _view(dt: float) -> void:
	if out and not s.ejected:
		_view_outside(dt)
		return
	var lean := 34.0 if s.on("harness") else 18.0      # a locked harness keeps you back in the seat
	fov = clampf(fov, lean, 82.0)
	look.x = clampf(look.x, -165.0, 165.0)
	look.y = clampf(look.y, -84.0, 60.0)
	var k := 1.0 - exp(-dt * 14.0)
	_look_now = _look_now.lerp(look, k)
	_fov_now = lerpf(_fov_now, fov, k)
	_shake = maxf(0.0, _shake - dt * 5.0)
	var jolt := Vector3(randf() - 0.5, randf() - 0.5, 0) * _shake
	cam.position = pit.eye + Vector3(-0.05 * sin(deg_to_rad(_look_now.x)), s.seat * 0.06, 0) + jolt * 0.004
	cam.rotation_degrees = Vector3(_look_now.y + jolt.x, _look_now.x + jolt.y, 0)
	cam.fov = _fov_now
	if s.ejected:
		_gone += dt
		cam.position.y += 30.0 * _gone + 6.0 * _gone * _gone if _gone < 1.2 else 45.0
		if _gone > 3.5: reset()


## Turn the head to a control, close enough to read it.
func show_control(id: String) -> void:
	if not pit.index.has(id): return
	var p := pit.grab_point(pit.items[pit.index[id]])
	var d := p - pit.eye
	look = Vector2(rad_to_deg(atan2(-d.x, -d.z)), rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length())))
	fov = 34.0


func leave() -> void:
	A10Loader.done()
	TitleScreen.start_at_menu = true
	get_tree().change_scene_to_file(TitleScreen.SCENE)


func _exit_tree() -> void:
	A10Loader.note("scene closed")
	get_viewport().msaa_3d = GraphicsQuality.preset()["msaa"]
	GraphicsQuality.apply_pace(get_viewport(), null)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		leave()
	elif what == NOTIFICATION_APPLICATION_PAUSED:
		A10Loader.note("put away")
	elif what == NOTIFICATION_WM_CLOSE_REQUEST:
		A10Loader.note("asked to close")
