class_name HeliCamera
extends Camera3D
## The CAMERA button cycles chase -> cockpit -> flyby. Drag on any empty part of the screen to
## look around; in the chase view the camera drifts back behind the tail once you let go.
## Flyby is a camera on the ground ahead of the helicopter that watches it pass, then jumps ahead.

enum Mode { CHASE, COCKPIT, FLYBY }
const MODE_NAMES := ["CHASE", "COCKPIT", "FLYBY"]

var target: Helicopter
var controls: TouchControls
var gun_controls: GunControls    # CAMERA at a door gun goes back to the pilot first
var mode := Mode.CHASE
var distance := 18.0
var height := 5.0
var chase_focus := 2.2       # look-at point above the aircraft's origin
## Pilot's eye, in the model's frame (pilot sits on the right, as in the UH-60): about 0.85 m
## above the seat cushion, which clears the glare shield (top 1.57 m) and stays under the roof.
var cockpit_eye := Vector3(0.53, 1.82, -2.70)

## Render layers this camera never draws: the body of the gunner you're looking through.
const FIRST_PERSON_HIDDEN := DoorGunner.BODY_HIDDEN_LAYER

var _yaw := 0.0          # look offsets, radians
var _pitch := -0.12
var _smooth_yaw := 0.0
var _drop := 0.0
var _cockpit_hidden: Array[Node3D] = []
var _pages: CockpitPages   # live MFD pages and gauge needles in the player's cockpit
var _hud: GlassHud         # the head-up display of an aircraft without a full cockpit (AircraftDef.hud_glass)
var _display_t := 0.0     # 0 in the gunner's seat .. 1 up close to his screen (DISPLAY)
const STATION_FOV := 60.0

## Looking round a full cockpit (FullPit): how close you look, and where your head leans to.
const COCKPIT_FOV := 85.0
var full_pit := false
var zoom_fov := COCKPIT_FOV
var lean := Vector3.ZERO
var _going := {}          # an eased turn of the head: yaw, pitch, fov, lean


## Turn the head to a place in the cockpit (radians; left and up are positive).
func look_to(yaw: float, pitch: float, to_fov: float, to_lean := Vector3.ZERO) -> void:
	_going = {"yaw": yaw, "pitch": pitch, "fov": to_fov, "lean": to_lean}


func _turn_head(dt: float, dragged: bool) -> void:
	if not full_pit:
		zoom_fov = target.def.cockpit_fov if target and target.def else COCKPIT_FOV
		lean = Vector3.ZERO
		_going = {}
		return
	if dragged:
		_going.erase("yaw")
		_going.erase("pitch")
	var k := 1.0 - exp(-dt * 7.0)
	if _going.has("yaw"):
		_yaw = lerpf(_yaw, _going["yaw"], k)
		_pitch = lerpf(_pitch, _going["pitch"], k)
	if _going.has("fov"):
		zoom_fov = lerpf(zoom_fov, _going["fov"], k)
		lean = lean.lerp(_going["lean"], k)
		if absf(zoom_fov - float(_going["fov"])) < 0.2 and lean.distance_to(_going["lean"]) < 0.002 \
				and (not _going.has("yaw") or absf(_yaw - float(_going["yaw"])) + absf(_pitch - float(_going["pitch"])) < 0.004):
			_going = {}


## You look out of the pilot's eyes (not the gunner's or his sight's).
func pilot_view() -> bool:
	return mode == Mode.COCKPIT and target != null and not (target.guns != null and target.guns.station != "") \
		and not (controls != null and controls.sight_mode)


func setup(h: Helicopter, c: TouchControls) -> void:
	target = h
	controls = c
	apply_aircraft()
	controls.action.connect(func(id: String) -> void:
		if id == "view":
			cycle_view())
	_smooth_yaw = _heading_angle()
	_label()
	far = 9000.0
	cull_mask &= ~FIRST_PERSON_HIDDEN
	cull_mask &= ~SightDisplay.SIGHT_ONLY_LAYER
	current = true


## Where the cockpit eye and the chase camera sit for the target's aircraft (again after a swap).
func apply_aircraft() -> void:
	_cockpit_hidden.clear()
	if _pages == null:
		_pages = CockpitPages.new()
		_pages.name = "CockpitPages"
		add_child(_pages)
	_pages.attach(target)
	if _hud == null:
		_hud = GlassHud.new()
		_hud.name = "GlassHud"
		_hud.cam = self
		add_child(_hud)
	_hud.attach(target)
	var h: Helicopter = target
	if h.def:
		cockpit_eye = h.def.cockpit_eye
		distance = h.def.chase_distance
		height = h.def.chase_height
		chase_focus = h.def.chase_focus
		for n in h.def.cockpit_hide:
			var node := h.model.find_child(n, true, false) as Node3D if h.model else null
			if node:
				_cockpit_hidden.append(node)


## The switches of a full cockpit that the glass of a GlassHud obeys; null = none.
func hud_from(sys: PitSystems) -> void:
	if _hud: _hud.sys = sys if sys and sys.has_method("hud_light") else null


func cycle_view() -> void:
	if not is_processing():
		return                         # another camera has the picture (SovietLift.watch)
	if controls.sight_mode:
		target.set_sight(false)        # CAMERA in the sight: back to the pilot
		return
	if target.guns and target.guns.station != "" and gun_controls:
		gun_controls.to_pilot()        # back to the pilot's seat in the view you had
		return
	mode = ((mode + 1) % MODE_NAMES.size()) as Mode
	_going = {}
	zoom_fov = COCKPIT_FOV
	lean = Vector3.ZERO
	_yaw = 0.0
	_pitch = target.def.cockpit_look if mode == Mode.COCKPIT else -0.12
	_flyby_spot = Vector3.INF
	_label()
	controls.show_message("CAMERA: " + MODE_NAMES[mode], 1.2)


func _label() -> void:
	controls.labels["view"] = "CAM: " + MODE_NAMES[mode]


var _flyby_spot := Vector3.INF


## A spot on the ground ahead of the helicopter, off to one side.
func _place_flyby(t: Transform3D) -> void:
	var v := target.fm.vel
	var dir := Vector3(v.x, 0, v.z)
	if dir.length() < 5.0:
		dir = -t.basis.z
		dir.y = 0.0
	dir = dir.normalized()
	var side := dir.cross(Vector3.UP).normalized()
	var ahead := clampf(Vector3(v.x, 0, v.z).length() * 4.0, 40.0, 160.0)
	_flyby_spot = t.origin + dir * ahead + side * 18.0
	var g: float = target.fm.ground_height.call(_flyby_spot)
	_flyby_spot.y = maxf(t.origin.y * 0.3, g) + 2.0


var _sight_env: Environment

## The sight camera cuts through the haze (SightDisplay.sight_environment).
func _sight_environment() -> void:
	var w := get_world_3d()
	var src: Environment = w.environment if w else null
	if src == null:
		return
	_sight_env = SightDisplay.sight_environment(src, _sight_env)
	environment = _sight_env


func _heading_angle() -> float:
	var f := -target.global_transform.basis.z
	return atan2(-f.x, -f.z)


func _process(dt: float) -> void:
	if target == null:
		return
	var d := controls.take_look_delta() if controls else Vector2.ZERO
	var at_gun := target.guns != null and target.guns.station != ""
	# the pilot is dead and the co-pilot flies: you look out of that seat, at the empty hands beside you
	var other := target.other_seat_eye()
	var in_seat := not at_gun and mode == Mode.COCKPIT
	for n in _cockpit_hidden:
		n.visible = not in_seat or other != Vector3.INF
	var cop: CrewFigure = target.crew_figures.get("copilot")
	if cop:
		cop.body.visible = not (in_seat and other != Vector3.INF)
	var sd: SightDisplay = target.sight_display
	_display_t = move_toward(_display_t, 1.0 if sd and sd.zoomed else 0.0, dt * 3.0)
	if controls and controls.sight_mode and target.sight and target.sight.active and sd:
		# the gunner's seat: swipes turn the sight, you watch its picture on his screen
		target.sight.aim(d)
		environment = null
		fov = STATION_FOV
		near = 0.02
		for n in _cockpit_hidden:
			n.visible = true
		var vs := get_viewport().get_visible_rect().size
		global_transform = sd.view_pose(_display_t, STATION_FOV, vs.x / maxf(vs.y, 1.0))
		return
	if controls and controls.sight_mode and target.sight and target.sight.active:
		# the gunner sight: swipes turn it, the view is its camera
		target.sight.aim(d)
		cull_mask |= SightDisplay.SIGHT_ONLY_LAYER
		global_transform = target.sight.eye_transform()
		fov = target.sight.fov()
		near = 0.6
		for n in _cockpit_hidden:
			n.visible = true
		_sight_environment()
		return
	environment = null
	cull_mask &= ~SightDisplay.SIGHT_ONLY_LAYER
	if at_gun:
		# at a door gun: swipes aim the gun and the view looks down its barrels
		target.guns.aim(d)
		global_transform = target.guns.eye_transform()
		fov = 70.0
		near = 0.03
		return
	var in_pit := full_pit and mode == Mode.COCKPIT
	if controls and mode == Mode.COCKPIT:
		var pinch := controls.take_pinch()
		if in_pit and pinch != 1.0:
			_going.erase("fov")
			zoom_fov = clampf(zoom_fov * pinch, 16.0, 90.0)
	_turn_head(dt, d.length() > 0.5)
	fov = zoom_fov if mode == Mode.COCKPIT else 60.0
	near = 0.05 if mode == Mode.COCKPIT else 0.25
	var sens := 0.005 * (zoom_fov / COCKPIT_FOV if in_pit else 1.0)
	_yaw -= d.x * sens
	_pitch = clampf(_pitch - d.y * sens, -1.4 if in_pit else -1.2, 1.4 if in_pit else 0.9)
	var t := target.global_transform

	if mode == Mode.COCKPIT:
		_yaw = clampf(_yaw, -2.6, 2.6)
		global_position = t * ((cockpit_eye if other == Vector3.INF else other) + lean + _body_g(dt))
		var b := t.basis.orthonormalized() * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
		global_basis = b
		return

	if mode == Mode.FLYBY:
		if _flyby_spot == Vector3.INF or _flyby_spot.distance_to(t.origin) > 260.0 \
				or (t.origin - _flyby_spot).dot(target.fm.vel) > 0.0 and _flyby_spot.distance_to(t.origin) > 70.0:
			_place_flyby(t)
		global_position = _flyby_spot
		var focus2 := t.origin + Vector3(0, 2.0, 0)
		if global_position.distance_to(focus2) > 0.5:
			look_at(focus2, Vector3.UP)
		# zoom in as it gets further away
		fov = clampf(rad_to_deg(2.0 * atan(14.0 / maxf(global_position.distance_to(focus2), 1.0))), 12.0, 70.0)
		return

	if not controls or not controls.is_looking():
		_yaw = lerp_angle(_yaw, 0.0, 1.0 - exp(-dt * 0.8))
		_pitch = lerpf(_pitch, -0.12, 1.0 - exp(-dt * 0.8))
	if target.def.plane and target.wings().jet and not target.fm.on_ground:
		_behind_jet(t, dt)
		return
	_chase_up = Vector3.UP
	_chase_way = Vector3.ZERO
	_smooth_yaw = lerp_angle(_smooth_yaw, _heading_angle(), 1.0 - exp(-dt * 2.5))
	var yaw := _smooth_yaw + _yaw
	var dir := Vector3(sin(yaw), 0.0, cos(yaw)) * cos(_pitch) + Vector3(0, -sin(_pitch), 0)
	_drop = lerpf(_drop, target.load_drop, 1.0 - exp(-dt * 1.5))      # room for a load underneath
	var focus := t.origin + Vector3(0, chase_focus - _drop * 0.45, 0)
	var pos := focus + dir * (distance + _drop * 0.9) + Vector3(0, height * 0.3, 0)
	pos.y = maxf(pos.y, float(target.fm.ground_height.call(pos)) + 1.0)
	global_position = pos
	look_at(focus, Vector3.UP)


var _sag := 0.0

## The pilot's head in a jet: pressed down by the g, shaken when the wing is near its limit.
func _body_g(dt: float) -> Vector3:
	if not (target.def.plane and target.wings().jet) or target.fm.on_ground or target.fm.crashed:
		_sag = 0.0
		return Vector3.ZERO
	var w := target.wings()
	_sag = lerpf(_sag, clampf(w.load_g - 1.0, -3.0, 8.0) * 0.0045, 1.0 - exp(-dt * 5.0))
	var t := Time.get_ticks_msec() * 0.001
	var shake := w.buffet * w.buffet * 0.004
	return Vector3(sin(t * 71.0) * shake * 0.5, -_sag + sin(t * 93.0) * shake, 0.0)


var _chase_way := Vector3.ZERO         # behind a jet: the way the camera looks, eased
var _chase_up := Vector3.UP

## Behind a jet that rolls and loops: along its nose, up over the top of a loop with it, and level again by itself. A
## compass heading alone would swing the camera round every time the nose passes the vertical.
func _behind_jet(t: Transform3D, dt: float) -> void:
	var nose := -t.basis.z.normalized()
	if _chase_way == Vector3.ZERO:
		_chase_way = nose
	var k := 1.0 - exp(-dt * 4.0)
	_chase_way = _chase_way.slerp(nose, k).normalized() if _chase_way.dot(nose) > -0.99 else nose
	# up is carried along and turned towards the sky, the less so the steeper it looks
	var level := Vector3.UP - _chase_way * _chase_way.y
	var steep := level.length()
	_chase_up = (_chase_up - _chase_way * _chase_up.dot(_chase_way)).normalized()
	if steep > 0.05:
		var off := _chase_up.signed_angle_to(level / steep, _chase_way)
		_chase_up = _chase_up.rotated(_chase_way, off * (1.0 - exp(-dt * 3.0 * steep * steep)))
	_smooth_yaw = _heading_angle()
	var look := Basis.looking_at(_chase_way, _chase_up) * Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, _pitch)
	var focus := t.origin + _chase_up * chase_focus
	var pos := focus + look.z * distance + _chase_up * height * 0.3
	pos.y = maxf(pos.y, float(target.fm.ground_height.call(pos)) + 1.0)
	global_position = pos
	look_at(focus, look.y)
