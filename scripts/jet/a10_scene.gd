class_name A10Scene
extends Node3D
## The A-10 cockpit to sit in: the aircraft on its ramp, the systems running, the four displays,
## the sounds and the touch controls. It cannot fly yet.

const SCENE := "res://scenes/a10_cockpit.tscn"
const TICK := 1.0 / 30.0

var s: A10Systems
var pit: A10Cockpit
var screens: A10Screens
var ramp: A10Ramp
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


func _ready() -> void:
	ramp = A10Ramp.new()
	add_child(ramp)
	pit = A10Cockpit.new()
	add_child(pit)
	sound = A10Sound.new()
	add_child(sound)
	cam = Camera3D.new()
	cam.near = 0.03
	cam.far = 9000.0
	add_child(cam)
	cam.make_current()
	GraphicsQuality.apply(GameSettings.graphics(), get_viewport(), ramp.sun, ramp.env)
	# small lettering needs a sharp picture, and this scene is light enough to afford it
	get_viewport().msaa_3d = Viewport.MSAA_2X
	get_viewport().scaling_3d_scale = clampf(950.0 / maxf(DisplayServer.window_get_size().y, 1.0), 0.5, 1.0)
	if ramp.sun.shadow_enabled:               # only the cockpit itself throws a shadow
		ramp.sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		ramp.sun.directional_shadow_max_distance = 6.0
	var layer := CanvasLayer.new()
	add_child(layer)
	touch = A10Touch.new()
	touch.scene = self
	layer.add_child(touch)
	reset()


## Cold and dark again.
func reset() -> void:
	s = A10Systems.new()
	s.setup(pit.items)
	s.step(TICK)
	steps = A10Checklist.new()
	if screens == null:
		screens = A10Screens.new()
		add_child(screens)
		screens.build(s, pit)
		# the left Maverick, looking at the target tank
		screens.tv_cam.look_at_from_position(Vector3(-4.8, -1.0, 0.5), Vector3(26.0, -1.0, -940.0))
		screens.tv_cam.fov = 1.6
	screens.s = s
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
		ramp.show_lights(A10Effects.lights(s))
		sound.step(A10Effects.hum(s), s.firing, 1.0 - s.canopy)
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


func _view(dt: float) -> void:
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
	TitleScreen.start_at_menu = true
	get_tree().change_scene_to_file(TitleScreen.SCENE)


func _exit_tree() -> void:
	get_viewport().msaa_3d = GraphicsQuality.preset()["msaa"]
	GraphicsQuality.apply_pace(get_viewport(), null)


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		leave()
