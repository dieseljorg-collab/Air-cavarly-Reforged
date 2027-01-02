class_name ReplayDirector
extends Node
## REPLAY: watch the last minute of your flight again from outside, such as a landing or a crash.
##
## Records the player's aircraft all the time (FlightRecorder, 30 times a second, about 230 KB),
## and on REPLAY (side MENU, the crash message, the pause menu, the debrief, or Y on a keyboard)
## plays it back on a stand-in copy of the aircraft (a `remote` Helicopter, like another
## player's in co-op) while the real one is hidden. Rotors, levers, doors, lights, door guns with
## their tracers, rocket pairs, hits (sparks), smoke and fire, broken blades all come back.
##
## Solo, the game is paused while you watch (the battle stays where it is), and slow motion uses
## Engine.time_scale. In co-op nothing can pause, so a replay is only offered on the ground or
## after a crash, at normal speed. The battle itself is not recorded: soldiers and vehicles are
## shown as they are now. Never resets anything: leaving the replay puts you back where you were.

signal started
signal finished

enum Cam { AUTO, CHASE, ORBIT, FLYBY, TOWER, COCKPIT }
const CAM_NAMES := ["AUTO", "CHASE", "ORBIT", "FLYBY", "TOWER", "COCKPIT"]
## AUTO cuts between these, AUTO_SHOT seconds of the replay each.
const AUTO_ORDER := [Cam.CHASE, Cam.FLYBY, Cam.ORBIT, Cam.TOWER]
const AUTO_SHOT := 5.0
const SPEEDS := [1.0, 0.5, 0.25]
## Playback starts this long before the end; the time bar reaches back the whole minute.
const LEAD_IN := 25.0

var heli: Helicopter
var controls: TouchControls
var hud_layer: CanvasLayer
var world: Node3D
var recorder := FlightRecorder.new()

## True while the replay is on screen.
var playing := false
var paused := false
var at_end := false
var speed_index := 0
var cam_mode := Cam.AUTO
## Playback time, on the recorder's clock.
var t := 0.0
var coop := false

var ghost: Helicopter
var camera: Camera3D
var screen: ReplayScreen
var _ui: CanvasLayer
var _bullets: Bullets
var _prev_cam: Camera3D
var _was_paused := false
var _hud_visible := true
var _hud_mode := Node.PROCESS_MODE_INHERIT
var _clock := 0.0
var _rec_acc := 0.0
var _crash_logged := false
var _bent_log: Array = []          # [time, the blows that had bent the airframe by then (AirframeWreck)]
var _last_rocket_t := -INF
var _prev_t := 0.0
var _real_ms := 0

# camera
var _look := Vector2.ZERO           # drag offsets (yaw, pitch), radians
var _dragging := false
var _orbit_yaw := 0.0
var _smooth_yaw := 0.0
var _spot := Vector3.INF            # FLYBY camera on the ground
var _tower := Vector3.INF
var _auto_left := AUTO_SHOT
var _auto_i := 0
var _shown_cam := -1
var _cockpit_hidden: Array[Node3D] = []


## The loads under the helicopter are replayed too (null: this map has none).
var sling: SlingOps
var cargo: CargoOps


func setup(w: Node3D, h: Helicopter, c: TouchControls, layer: CanvasLayer) -> void:
	world = w
	heli = h
	controls = c
	hud_layer = layer
	name = "Replay"
	process_mode = Node.PROCESS_MODE_ALWAYS
	add_to_group("replay")
	if controls:
		controls.action.connect(_on_action)
	h.aircraft_changed.connect(func() -> void:
		if h == heli and not playing:
			# another aircraft: the old one's flight can't be shown on it
			recorder.clear()
			_bent_log.clear())
	h.hit_taken.connect(func(point: Vector3, _zones: Array) -> void:
		recorder.add_event(_clock, "hit", h.global_transform.affine_inverse() * point))
	if h.rockets:
		h.rockets.fired.connect(func(_m: Vector3) -> void:
			if _clock - _last_rocket_t > 0.05:       # one event per pair
				_last_rocket_t = _clock
				recorder.add_event(_clock, "rockets"))


func _on_action(id: String) -> void:
	if id != "replay" and id != "crash_replay":
		return
	controls.menu_open = false
	start()


## "" if a replay can start now, or why not (for the HUD).
func why_not() -> String:
	if playing:
		return "REPLAY ALREADY ON"
	if recorder.duration() < 1.0:
		return "NOTHING TO REPLAY YET"
	if NetSession.session().active and not (heli.fm.crashed or heli.fm.on_ground):
		return "CO-OP: LAND FIRST, THE GAME GOES ON WHILE YOU WATCH"
	return ""


func available() -> bool:
	return why_not() == ""


func _enter_tree() -> void:
	add_to_group("replay_director")    # BatterySaver keeps the game frame rate while one plays


# --- recording ---------------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if playing or get_tree().paused or heli == null:
		return
	_clock += dt
	if heli.fm.crashed and not _crash_logged:
		recorder.add_event(_clock, "crash")
	_crash_logged = heli.fm.crashed
	var bent: Array = heli.fx.wreck.blows if heli.fx and heli.fx.wreck else []
	if bent.size() != (int((_bent_log.back()[1] as Array).size()) if not _bent_log.is_empty() else 0):
		_bent_log.append([_clock, bent.duplicate()])
		if _bent_log.size() > 60:
			_bent_log.pop_front()
	_rec_acc += dt
	if _rec_acc >= 1.0 / FlightRecorder.RATE:
		_rec_acc = fmod(_rec_acc, 1.0 / FlightRecorder.RATE)
		recorder.record(_clock, state_of(heli))
		if sling:
			sling.note(_clock)
		if cargo:
			cargo.note(_clock)


## The aircraft's state as the recorder keeps it (the co-op state, plus smoke and fire).
static func state_of(h: Helicopter) -> Dictionary:
	var fm := h.fm
	var flags := 0
	if fm.engine_on: flags |= NetProto.F_ENGINE
	if fm.on_ground: flags |= NetProto.F_GROUND
	if fm.crashed: flags |= NetProto.F_CRASHED
	if h.lights_on: flags |= NetProto.F_LIGHTS
	var guns := {"L": Vector2.ZERO, "R": Vector2.ZERO}
	if h.guns:
		for side in h.guns.guns:
			var g: DoorGunner = h.guns.guns[side]
			guns[side] = Vector2(g.yaw, g.pitch)
			if g.firing:
				flags |= NetProto.F_GUN_L if side == "L" else NetProto.F_GUN_R
	var broken := h.blades_broken()
	if broken.x: flags |= NetProto.F_MAIN_BROKEN
	if broken.y: flags |= NetProto.F_TAIL_BROKEN
	var bits := DamageFx.zone_bits(h.damage) if h.damage else Vector2i.ZERO
	return {"pos": fm.pos, "rot": fm.basis.get_rotation_quaternion(), "vel": fm.vel,
		"rpm": fm.rpm, "collective": fm.collective, "cyclic": fm.cyclic, "pedals": fm.pedals,
		"flags": flags, "doors": h.door_bits(), "gun_l": guns["L"], "gun_r": guns["R"],
		"smoke": bits.x, "fire": bits.y}


# --- playback ----------------------------------------------------------------------------------
## Opens the replay. Returns false (and says why on the HUD) if it can't.
func start() -> bool:
	var why := why_not()
	if why != "":
		if controls:
			controls.show_message("REPLAY: " + why, 2.0)
		return false
	if _clock > recorder.end_time():
		recorder.record(_clock, state_of(heli))     # right up to now
	coop = NetSession.session().active
	playing = true
	paused = false
	at_end = false
	speed_index = 0
	_was_paused = get_tree().paused
	Fx.replaying = true
	Fx.clear()
	if not coop:
		get_tree().paused = true
		Engine.time_scale = 1.0
	if hud_layer:
		_hud_visible = hud_layer.visible
		_hud_mode = hud_layer.process_mode
		hud_layer.visible = false
		hud_layer.process_mode = Node.PROCESS_MODE_DISABLED
	heli.visible = false

	_bullets = Bullets.new()
	_bullets.name = "ReplayRounds"
	_bullets.ground_height = heli.fm.ground_height
	add_child(_bullets)
	_make_ghost()
	camera = Camera3D.new()
	camera.name = "ReplayCamera"
	camera.far = 9000.0
	camera.cull_mask &= ~HeliCamera.FIRST_PERSON_HIDDEN
	add_child(camera)
	_prev_cam = get_viewport().get_camera_3d()
	camera.current = true

	_ui = CanvasLayer.new()
	_ui.layer = 20
	add_child(_ui)
	screen = ReplayScreen.new()
	screen.director = self
	_ui.add_child(screen)

	t = maxf(recorder.start_time(), recorder.end_time() - LEAD_IN)
	_prev_t = t
	_reset_camera()
	_apply(t)
	_real_ms = Time.get_ticks_msec()
	started.emit()
	return true


func stop() -> void:
	if not playing:
		return
	playing = false
	Fx.replaying = false
	Fx.clear()
	Engine.time_scale = 1.0
	for n in [ghost, _bullets, camera, _ui]:
		if is_instance_valid(n):
			n.queue_free()
	ghost = null
	screen = null
	if is_instance_valid(_prev_cam):
		_prev_cam.current = true
	if hud_layer:
		hud_layer.visible = _hud_visible
		hud_layer.process_mode = _hud_mode
	heli.visible = true
	if coop:
		recorder.cut()        # the world went on while we watched
	else:
		get_tree().paused = _was_paused
	finished.emit()


func _exit_tree() -> void:
	Engine.time_scale = 1.0


func _make_ghost() -> void:
	var s := recorder.sample(recorder.end_time())
	ghost = Helicopter.new()
	ghost.remote = true
	ghost.def = heli.def
	ghost.spawn = s["pos"]
	ghost.name = "ReplayAircraft"
	ghost.process_mode = Node.PROCESS_MODE_ALWAYS
	world.add_child(ghost)
	ghost.fm.ground_height = heli.fm.ground_height
	ghost.remote_bullets = _bullets
	if ghost.rockets:
		ghost.rockets.ground_height = heli.rockets.ground_height if heli.rockets else ghost.rockets.ground_height
		ghost.rockets.blast = Callable()       # only the look of it: nothing gets hurt twice
	_cockpit_hidden.clear()
	for n in ghost.def.cockpit_hide:
		var node := ghost.model.find_child(n, true, false) as Node3D if ghost.model else null
		if node:
			_cockpit_hidden.append(node)


## Put the stand-in aircraft where the recording says it was at `at`.
func _apply(at: float) -> void:
	var s := recorder.sample(at)
	if s.is_empty() or ghost == null:
		return
	var fm := ghost.fm
	fm.pos = s["pos"]
	fm.basis = Basis(s["rot"] as Quaternion)
	fm.vel = s["vel"]
	fm.rpm = s["rpm"]
	fm.collective = s["collective"]
	fm.cyclic = s["cyclic"]
	fm.pedals = s["pedals"]
	var f: int = s["flags"]
	fm.engine_on = f & NetProto.F_ENGINE != 0
	fm.on_ground = f & NetProto.F_GROUND != 0
	fm.torque = fm.steady_torque()
	fm.crashed = f & NetProto.F_CRASHED != 0
	ghost.lights_on = f & NetProto.F_LIGHTS != 0
	ghost.set_door_bits(s["doors"])
	var gl: Vector2 = s["gun_l"]
	var gr: Vector2 = s["gun_r"]
	# no rounds while paused, so a frozen frame doesn't pile up tracers
	var live := not paused
	ghost.remote_guns = {"L": [gl.x, gl.y, live and f & NetProto.F_GUN_L != 0], "R": [gr.x, gr.y, live and f & NetProto.F_GUN_R != 0]}
	ghost.set_blades_broken(f & NetProto.F_MAIN_BROKEN != 0, f & NetProto.F_TAIL_BROKEN != 0)
	if ghost.fx:
		ghost.fx.forced_smoke = s["smoke"]
		ghost.fx.forced_fire = s["fire"]
		var bent := []
		for e: Array in _bent_log:
			if float(e[0]) <= at + 0.02:
				bent = e[1]
		ghost.fx.show_blows(bent)
	ghost.global_transform = Transform3D(fm.basis, fm.pos)
	if sling:
		sling.show_at(at, ghost)
	if cargo:
		cargo.show_at(at, ghost)


func _events(lo: float, hi: float) -> void:
	if ghost == null:
		return
	for e in recorder.events_between(lo, hi):
		match e[1]:
			"hit":
				if ghost.fx:
					ghost.fx.spark(ghost.global_transform * (e[2] as Vector3))
			"rockets":
				if ghost.rockets:
					ghost.rockets.rearm()
					ghost.rockets.set("_cooldown", 0.0)
					ghost.rockets.fire_pair()


## Playback controls (the replay screen calls these).
func toggle_pause() -> void:
	if at_end:
		at_end = false
		seek(maxf(recorder.start_time(), recorder.end_time() - LEAD_IN))
		paused = false
	else:
		paused = not paused
	_time_scale()


func cycle_speed() -> void:
	if coop:
		return
	speed_index = (speed_index + 1) % SPEEDS.size()
	_time_scale()


func speed() -> float:
	return SPEEDS[speed_index]


func cycle_camera() -> void:
	cam_mode = ((cam_mode + 1) % CAM_NAMES.size()) as Cam
	_reset_camera()


func back(seconds: float) -> void:
	seek(t - seconds)


func seek(to: float) -> void:
	t = clampf(to, recorder.start_time(), recorder.end_time())
	_prev_t = t
	at_end = t >= recorder.end_time()
	_spot = Vector3.INF
	_time_scale()
	_apply(t)


## Drag on the picture to look around (CHASE, ORBIT, COCKPIT).
func look(delta: Vector2, held: bool) -> void:
	_look += Vector2(-delta.x, -delta.y) * 0.005
	_look.y = clampf(_look.y, -1.2, 1.2)
	_dragging = held


func _time_scale() -> void:
	if coop:
		Engine.time_scale = 1.0
	else:
		Engine.time_scale = 0.0 if paused or at_end else SPEEDS[speed_index]


func _process(dt: float) -> void:
	if not playing:
		return
	var now := Time.get_ticks_msec()
	var real_dt := clampf((now - _real_ms) / 1000.0, 0.0, 0.1)
	_real_ms = now
	if not paused and not at_end:
		# solo: dt is already scaled by Engine.time_scale (slow motion)
		t += dt
		if t >= recorder.end_time():
			t = recorder.end_time()
			at_end = true
			_time_scale()
	_apply(t)
	if t > _prev_t:
		_events(_prev_t, t)
	_prev_t = t
	var play_dt := 0.0 if (paused or at_end) else real_dt * (1.0 if coop else speed())
	_update_camera(real_dt, play_dt)


# --- cameras -----------------------------------------------------------------------------------
func camera_name() -> String:
	if cam_mode == Cam.AUTO:
		return "AUTO (%s)" % CAM_NAMES[AUTO_ORDER[_auto_i]]
	return CAM_NAMES[cam_mode]


func _reset_camera() -> void:
	_look = Vector2.ZERO
	_spot = Vector3.INF
	_tower = Vector3.INF
	_auto_left = AUTO_SHOT
	_auto_i = 0
	_shown_cam = -1
	if ghost:
		_smooth_yaw = _heading(ghost.global_transform)
		_orbit_yaw = _smooth_yaw + 0.8


func _heading(xf: Transform3D) -> float:
	var f := -xf.basis.z
	return atan2(-f.x, -f.z)


func _ground(p: Vector3) -> float:
	return float(heli.fm.ground_height.call(p))


func _update_camera(real_dt: float, play_dt: float) -> void:
	if ghost == null or camera == null:
		return
	var mode: int = cam_mode
	if cam_mode == Cam.AUTO:
		_auto_left -= play_dt
		if _auto_left <= 0.0:
			_auto_left = AUTO_SHOT
			_auto_i = (_auto_i + 1) % AUTO_ORDER.size()
		mode = AUTO_ORDER[_auto_i]
	if mode != _shown_cam:
		_shown_cam = mode
		_spot = Vector3.INF
		_tower = Vector3.INF
		_look = Vector2.ZERO
		_smooth_yaw = _heading(ghost.global_transform)
		_orbit_yaw = _smooth_yaw + 0.8
	for n in _cockpit_hidden:
		n.visible = mode != Cam.COCKPIT
	var xf := ghost.global_transform
	var d := ghost.def
	var focus := xf.origin + Vector3(0, d.chase_focus, 0)
	camera.fov = 60.0
	camera.near = 0.25
	match mode:
		Cam.COCKPIT:
			camera.fov = 85.0
			camera.near = 0.05
			_look.x = clampf(_look.x, -2.6, 2.6)
			camera.global_position = xf * d.cockpit_eye
			camera.global_basis = xf.basis.orthonormalized() * Basis(Vector3.UP, _look.x) * Basis(Vector3.RIGHT, _look.y - 0.10)
			return
		Cam.CHASE:
			if not _dragging:
				_look = _look.lerp(Vector2.ZERO, 1.0 - exp(-real_dt * 0.8))
			_smooth_yaw = lerp_angle(_smooth_yaw, _heading(xf), 1.0 - exp(-real_dt * 2.5))
			_place_around(focus, _smooth_yaw + _look.x, 0.12 - _look.y, d.chase_distance, d.chase_height * 0.3)
		Cam.ORBIT:
			if not _dragging:
				_orbit_yaw += play_dt * 0.35
			_place_around(focus, _orbit_yaw + _look.x, 0.25 - _look.y, d.chase_distance * 1.5, 0.0)
		Cam.FLYBY:
			if _spot == Vector3.INF or _spot.distance_to(xf.origin) > 240.0 \
					or ((xf.origin - _spot).dot(ghost.fm.vel) > 0.0 and _spot.distance_to(xf.origin) > 70.0):
				_spot = _flyby_spot(xf)
			_watch_from(_spot, focus)
		Cam.TOWER:
			if _tower == Vector3.INF or _tower.distance_to(xf.origin) > 700.0:
				_tower = _tower_spot()
			_watch_from(_tower, focus)


## Camera `dist` from `focus`, at heading `yaw` and `pitch` down, kept above the ground.
func _place_around(focus: Vector3, yaw: float, pitch: float, dist: float, lift: float) -> void:
	var dir := Vector3(sin(yaw), 0.0, cos(yaw)) * cos(pitch) + Vector3(0, sin(pitch), 0)
	var pos := focus + dir * dist + Vector3(0, lift, 0)
	pos.y = maxf(pos.y, _ground(pos) + 1.0)
	camera.global_position = pos
	if pos.distance_to(focus) > 0.3:
		camera.look_at(focus, Vector3.UP)


## A fixed camera at `from` that turns to follow the aircraft and zooms in as it gets far away.
func _watch_from(from: Vector3, focus: Vector3) -> void:
	camera.global_position = from
	var dist := from.distance_to(focus)
	if dist > 0.5:
		camera.look_at(focus, Vector3.UP)
	camera.fov = clampf(rad_to_deg(2.0 * atan(16.0 / maxf(dist, 1.0))), 8.0, 65.0)


## FLYBY: a spot on the ground beside where the aircraft is going to be in a few seconds (the
## replay knows), so it flies past the camera.
func _flyby_spot(xf: Transform3D) -> Vector3:
	var ahead := recorder.sample(minf(t + 3.5, recorder.end_time()))
	var p: Vector3 = ahead.get("pos", xf.origin)
	var dir := p - xf.origin
	dir.y = 0.0
	if dir.length() < 8.0:
		dir = -xf.basis.z
		dir.y = 0.0
		p = xf.origin + dir.normalized() * 30.0
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var spot := p + side * 22.0
	spot.y = maxf(_ground(spot), Terrain.WATER_LEVEL) + 2.0
	spot.y = maxf(spot.y, xf.origin.y - 120.0)
	return spot


## TOWER: one camera up on a mast to the side of where the flight goes over the next stretch,
## far enough back to see it all (the end of the replay, the crash or landing, when near it).
func _tower_spot() -> Vector3:
	var a := recorder.sample(t)
	var b := recorder.sample(minf(t + 12.0, recorder.end_time()))
	var pa: Vector3 = a["pos"]
	var pb: Vector3 = b["pos"]
	var mid := (pa + pb) * 0.5
	var along := pb - pa
	along.y = 0.0
	if along.length() < 5.0:
		along = Vector3(1, 0, 0.3)
	var side := along.normalized().cross(Vector3.UP)
	var back := clampf(along.length() * 0.6, 60.0, 220.0)
	var spot := mid + side * back
	spot.y = maxf(_ground(spot), Terrain.WATER_LEVEL) + 14.0
	return spot


# --- keyboard and the back button ----------------------------------------------------------------
func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo or not playing:
		return
	match k.physical_keycode:
		KEY_ESCAPE: stop()
		KEY_SPACE: toggle_pause()
		KEY_C: cycle_camera()
		KEY_LEFT: back(5.0)
		KEY_S: cycle_speed()
		_: return
	get_viewport().set_input_as_handled()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and playing:
		stop()
