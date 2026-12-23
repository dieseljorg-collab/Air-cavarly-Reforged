class_name BatterySaver
extends Node
## Keeps the phone from burning battery on frames nobody needs. Runs as the autoload "Battery"
## (process mode ALWAYS, so it also works while the game is paused) and sets the frame cap and
## the simulation rate every frame from what is on screen:
##
##  - flying: the GRAPHICS preset's cap (LOW 30, MEDIUM/HIGH 60) or, with BATTERY SAVER on,
##    30 frames and a 30 Hz simulation (the flight model, AI, bullets and guns step half as
##    often; everything in the game is time-based, so it plays the same, a little less smooth).
##    Tilt is read every frame either way.
##  - title screen, menus, pause menu, debrief, campaign map: 30 frames (still UI, a 3D backdrop).
##  - the game out of focus (notification shade pulled down, a call or dialog on top): 10 frames.
##
## FramePace steps the same two down by itself on a phone that can't keep up.
##
## SETTINGS > BATTERY SAVER is AUTO (the default: on while the phone's own battery saver is on),
## ON or OFF. The phone's setting is read through Android's PowerManager every few seconds.

const ORDER := ["auto", "on", "off"]
const DEFAULT := "auto"
const NAMES := {"auto": "AUTO", "on": "ON", "off": "OFF"}
const HINTS := {"auto": "on with the phone's battery saver", "on": "30 fps, longer flights", "off": "full frame rate"}

const SAVER_FPS := 30
const SAVER_TICKS := 30
const NORMAL_TICKS := 60
const MENU_FPS := 30
const UNFOCUSED_FPS := 10
const PHONE_CHECK_EVERY := 5.0      # seconds between PowerManager reads

## The game world while one is up (World sets it); null on the menus.
static var game_scene: Node = null
## The phone's own battery saver, as last read (false off Android).
static var phone_saver := false

var pace := FramePace.new()
var _focused := true
var _phone_t := 0.0
var _pm: Variant = null


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_read_phone()
	# before anything else of a frame and of a step
	get_tree().process_frame.connect(_glide)
	get_tree().physics_frame.connect(_unglide)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_APPLICATION_FOCUS_OUT:
			_focused = false
		NOTIFICATION_APPLICATION_FOCUS_IN:
			_focused = true
			_read_phone()             # they may have switched it in the shade
		NOTIFICATION_APPLICATION_RESUMED:
			_focused = true
			_read_phone()


func _process(dt: float) -> void:
	_phone_t += dt
	if _phone_t >= PHONE_CHECK_EVERY:
		_read_phone()
	var in_game := is_instance_valid(game_scene) and game_scene.is_inside_tree()
	var replay := in_game and _replay_playing()
	var fps := target_fps(in_game, get_tree().paused and not replay, _focused)
	if Engine.max_fps != fps:
		Engine.max_fps = fps
	var ticks := target_ticks(in_game, _in_helicopter() and not replay)
	if Engine.physics_ticks_per_second != ticks:
		Engine.physics_ticks_per_second = ticks
	# A slow frame may catch up a step or two, no more: with Godot's 8, a phone that needs longer
	# for a step than the step is long runs more and more of them every frame and grinds down to a
	# few frames a second. Below 20 fps the game now slows down a little instead.
	var steps := max_steps(ticks)
	if Engine.max_physics_steps_per_frame != steps:
		Engine.max_physics_steps_per_frame = steps
	_pace(dt, in_game and not replay and not get_tree().paused and _focused, fps)


func _pace(dt: float, flying: bool, cap: int) -> void:
	if not flying:
		pace.restart()
		return
	if pace.frame(dt, cap):
		GameSettings.save_settings()
		GraphicsQuality.apply_pace(get_viewport(), game_scene.get_node_or_null("Sun") as DirectionalLight3D)


## Simulation steps one frame may run to catch up.
static func max_steps(ticks: int) -> int:
	return 3 if ticks > SAVER_TICKS else 2


## Whether the saver is in force now (SETTINGS > BATTERY SAVER, AUTO following the phone).
static func active() -> bool:
	match GameSettings.battery():
		"on":
			return true
		"off":
			return false
	return phone_saver


## The frame cap for what is on screen.
static func target_fps(in_game: bool, paused: bool, focused: bool) -> int:
	if not focused:
		return UNFOCUSED_FPS
	if not in_game or paused:
		return MENU_FPS
	var cap := int(GraphicsQuality.preset()["max_fps"])
	return mini(cap, SAVER_FPS) if active() or FramePace.half_rate() else cap


## Simulation steps a second: 30 with the saver on while flying, 60 otherwise. On a phone that
## can't keep up also 30 when looking from or at a helicopter, which then glides between the steps
## (the tank and the men on foot are moved by the steps alone).
static func target_ticks(in_game: bool, in_helicopter := false) -> int:
	var light := active() or FramePace.half_rate() or (in_helicopter and FramePace.light_simulation())
	return SAVER_TICKS if in_game and light else NORMAL_TICKS


func _in_helicopter() -> bool:
	return get_viewport().get_camera_3d() is HeliCamera


## Whether helicopters are moved on between two steps: when more frames are drawn than simulated.
static func glides() -> bool:
	return Engine.physics_ticks_per_second < Engine.max_fps


const GLIDE_RANGE := 700.0           # m: further off, a step at a time is not seen
var _gliding: Array = []

func _glide() -> void:
	if not glides() or get_tree().paused or not is_instance_valid(game_scene) or _replay_playing():
		return
	var ahead := Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for h: Helicopter in get_tree().get_nodes_in_group(Helicopter.GROUP):
		if cam.global_position.distance_squared_to(h.fm.pos) < GLIDE_RANGE * GLIDE_RANGE:
			h.glide(ahead)
			_gliding.append(h)


func _unglide() -> void:
	for h: Variant in _gliding:
		if is_instance_valid(h):
			(h as Helicopter).unglide()
	_gliding.clear()


func _replay_playing() -> bool:
	var r := get_tree().get_first_node_in_group("replay_director")
	return r != null and bool(r.get("playing"))


func _read_phone() -> void:
	_phone_t = 0.0
	if not OS.has_feature("android") or not Engine.has_singleton("AndroidRuntime"):
		return
	if _pm == null:
		var ctx: Variant = Engine.get_singleton("AndroidRuntime").getApplicationContext()
		if ctx == null:
			return
		_pm = ctx.getSystemService("power")
		if _pm == null:
			return
	phone_saver = _pm.isPowerSaveMode() == true
