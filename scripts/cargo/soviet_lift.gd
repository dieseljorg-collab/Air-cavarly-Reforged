class_name SovietLift
extends Node3D
## The Soviet heavy lift on the Germany map: a Mi-6 comes in from the east, lands at Geisa just behind the
## border, opens its tail and leaves a line of howitzers, ammunition or fuel behind it, rolling forward
## between two loads as the real ones did; then it goes home for the next. Nobody shoots yet.
##
## It is a `remote` Helicopter flown by a WingmanPilot. Flights only run while the player is near the place
## or watches: MENU > CREW > WATCH THE MI-6 looks at it from outside while your own aircraft stands on the
## ground. `delivered` is for the Defense mode.

const PLACE := "GEISA"
const FACING := Vector2(-1, 0)       # they come from the east and stand with the nose to the west
const LANES := [0.0, 11.0, -11.0]    # m to the side: each flight leaves its line in its own lane
const MANIFESTS := [
	["TWO D-30 HOWITZERS", [["d30", 2]]],
	["AMMUNITION", [["stores", 6]]],
	["A D-30 AND AMMUNITION", [["d30", 1], ["stores", 4]]],
	["FUEL", [["bladder", 5]]],
]
const ENTRY := 6500.0                # m out it appears, already in the air
const GONE := 7000.0
const CRUISE := 60.0                 # m/s
const CRUISE_AGL := 95.0
const COMMIT := 1500.0               # m from the place the approach begins
const PAUSE := 100.0                 # s from one leaving the picture to the next
const FIRST := 20.0
const NEAR := 14000.0                # m: further away than this nothing flies
const CLEAR_RANGE := 1200.0          # m: nobody sees the oldest line being taken away from here
const DOORS := 11.0                  # s for the clamshells and the ramp
const ROLL_OUT := 1.1                # m/s, a load on its winch line
const CREEP := 1.6                   # m/s, the aircraft between two loads
const HOLD_FRONT := -6.6             # m: from here to the ramp's hinge the loads stand
const GAP := 0.25
const VIEW_RANGE := 90.0             # m: closer than this the cargo in a shut hold is drawn
const DEPLOY := 5.0                  # s to spread a howitzer's trails

signal delivered(v: VehicleBrain, at: Vector3)
signal landed
signal gone


class Load extends RefCounted:
	var v: VehicleBrain
	var z := 0.0                      # its middle in the hold, m aft
	var half := Vector2(0.6, 0.6)     # to its front and rear end
	var frame := Transform3D.IDENTITY # where it stands once it is out
	var open := 0.0                   # a howitzer: 0 folded .. 1 ready
	var clear := false                # the aircraft has rolled on: room to spread the trails


var heli: Helicopter                  # the player's
var battle: Battlefield
var controls: TouchControls
var audio: GameAudio
var craft: Helicopter                 # the Mi-6, null between flights
var pilot: WingmanPilot
var state := ""                       # in, land, open, out (a load), creep, close, home
var manifest := 0
var lane := -1
var hold: Array[Load] = []            # front to back
var setting: Array[Load] = []         # out, not in position yet
var lines := {}                       # lane -> Array of VehicleBrain standing there
var watching := false
var cam: Camera3D
var place := Vector3.ZERO

var _spare: Array[VehicleBrain] = []
var _state_t := 0.0
var _wait := FIRST
var _count := 0
var _creep := 0.0                     # m still to roll
var _started := false
var _order: Array = []                # lanes, the oldest line first
var _yaw := 0.9
var _pitch := 0.14
var _label_t := 0.0


func setup(h: Helicopter, b: Battlefield, c: TouchControls, a: GameAudio) -> void:
	heli = h
	battle = b
	controls = c
	audio = a
	for z: Dictionary in MapLayout.LANDING_ZONES:
		if z["name"] == PLACE:
			place = Vector3(z["center"].x, 0, z["center"].y)
	place.y = _ground(place)
	if controls:
		controls.hidden_buttons.erase("soviet_lift")
		controls.action.connect(_on_action)
	_label()


func _on_action(id: String) -> void:
	if id == "soviet_lift":
		if watching:
			stop_watching()
		else:
			watch()
	elif id == "view" and watching:
		stop_watching()


func _say(text: String, seconds: float) -> void:
	if controls:
		controls.show_message(text, seconds)


func _label() -> void:
	if controls:
		controls.labels["soviet_lift"] = "BACK TO YOUR AIRCRAFT" if watching else "WATCH THE MI-6"


func _ground(p: Vector3) -> float:
	return float(heli.fm.ground_height.call(p))


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## Where the player looks from.
func _eye() -> Vector3:
	return cam.global_position if watching and cam else heli.fm.pos


# --- the flights -------------------------------------------------------------------------------------------
## A Mi-6 with manifest `m`, or the next one in turn. False: every lane is full and somebody looks on.
func send(m := -1) -> bool:
	if craft != null:
		return false
	var to := _free_lane()
	if to < 0:
		return false
	manifest = m if m >= 0 else _count % MANIFESTS.size()
	lane = to
	var h := Helicopter.new()
	h.remote = true
	h.def = AircraftDef.by_id("mi6")
	h.name = "Mi6_%d" % _count
	h.door_open_seconds = DOORS
	var from := _touchdown() - Vector3(FACING.x, 0, FACING.y) * ENTRY
	from.y = _ground(from) + CRUISE_AGL
	h.spawn = from
	get_parent().add_child(h)
	h.fm.ground_height = heli.fm.ground_height
	h.fx.mirror = false
	craft = h
	pilot = WingmanPilot.new()
	pilot.configure(h.def.flight)
	# forty tonnes: nothing happens quickly
	pilot.max_speed = CRUISE
	pilot.accel = 2.0
	pilot.climb = 6.0
	pilot.sink = 4.5
	pilot.yaw_rate = 0.32
	pilot.spool_rate = 1.0 / 25.0
	pilot.min_agl = 60.0
	pilot.reset(from, atan2(-FACING.x, -FACING.y))
	pilot.on_ground = false
	pilot.engine_on = true
	pilot.rpm = 1.0
	pilot.vel = Vector3(FACING.x, 0, FACING.y) * CRUISE
	pilot.land_face = Vector3(FACING.x, 0, FACING.y)
	if audio:
		audio.add_remote_aircraft(h)
	var tag := Airlift._tag("MI-6")
	tag.modulate = Color(1.0, 0.62, 0.45)
	tag.position.y = 13.0
	h.add_child(tag)
	_fill_hold(manifest)
	_count += 1
	_go("in")
	_apply()
	_say("SOVIET MI-6 INBOUND TO %s: %s" % [PLACE, MANIFESTS[manifest][0]], 4.0)
	return true


## The point its mast comes down on, its lane a little east of the middle.
func _touchdown() -> Vector3:
	var p := place + Vector3(-FACING.y, 0, FACING.x) * float(LANES[lane]) - Vector3(FACING.x, 0, FACING.y) * 8.0
	p.y = _ground(p)
	return p


func _free_lane() -> int:
	for i in LANES.size():
		if not lines.has(i):
			return i
	if _flat(_eye(), place) < CLEAR_RANGE:
		return -1
	_take_away(_order[0])
	return _order.pop_front()


## The army has driven the oldest line off to its positions.
func _take_away(i: int) -> void:
	for v: VehicleBrain in lines[i]:
		if v.slung or v.pos.distance_to(v.home) > 3.0:
			continue                           # somebody else has it
		_store(v)
	lines.erase(i)


func _store(v: VehicleBrain) -> void:
	v.slung = true
	v.pos = Vector3(0, -500, 0)
	(battle.motor_pool.views[v.id] as Node3D).visible = false
	_spare.append(v)


func _supply(kind: String) -> VehicleBrain:
	var pool := battle.motor_pool
	for v in _spare:
		if v.kind == kind:
			_spare.erase(v)
			pool.restore(v)
			return v
	var n := VehicleBrain.new(pool.vehicles.size(), SoldierBrain.ENEMY, kind, Vector3(0, -500, 0), 0.0)
	n.drill = true
	n.slung = true
	pool._add(n)
	return n


func _fill_hold(m: int) -> void:
	hold.clear()
	var rear := craft.def.ramp_hinge.z - 0.15
	var list: Array[Load] = []
	for part: Array in MANIFESTS[m][1]:
		for i in int(part[1]):
			var l := Load.new()
			l.v = _supply(part[0])
			l.v.slung = true
			l.v.heading = pilot.yaw
			var view := battle.motor_pool.views[l.v.id] as Node3D
			if part[0] == "d30":
				l.half = Vector2(-D30Travel.LENGTH.x, D30Travel.LENGTH.y)
				D30Travel.pose(view, 0.0)
				D30Travel.turn(view, l.v, true)
			else:
				var half := (SlingGear.LOADS[part[0]]["half"] as Vector2).y
				l.half = Vector2(half, half)
			l.z = rear - l.half.y
			rear = l.z - l.half.x - GAP
			list.push_front(l)
	hold = list


func room_left() -> float:
	return hold[0].z - hold[0].half.x - HOLD_FRONT if not hold.is_empty() else INF


# --- every step ---------------------------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if battle and not get_tree().paused:
		step(dt)


func step(dt: float) -> void:
	_deploy(dt)
	if watching and (not heli.fm.on_ground or heli.fm.crashed):
		stop_watching()
	if craft != null:
		_state_t += dt
		_fly(dt)
		if craft != null:
			_apply()
		return
	if not watching and _flat(heli.fm.pos, place) > NEAR:
		return
	if not _started:
		_started = true
		_first_line()
	_wait -= dt
	if _wait <= 0.0:
		if not send():
			_wait = 20.0


## What an earlier flight has left: the place is not empty when the player sees it first.
func _first_line() -> void:
	lane = LANES.size() - 1
	var line: Array = []
	var f := Vector3(FACING.x, 0, FACING.y)
	for i in 2:
		var v := _supply("d30")
		var at := _touchdown() + f * (9.0 * i - 10.2)
		at.y = _ground(at)
		v.pos = at
		v.heading = atan2(-FACING.x, -FACING.y)
		_settle(v)
		line.append(v)
	lines[lane] = line
	_order.append(lane)
	lane = -1


func _settle(v: VehicleBrain) -> void:
	v.home = v.pos
	v.home_heading = v.heading
	v.slung = false
	(battle.motor_pool.views[v.id] as Node3D).visible = true
	battle.motor_pool.moved(v)


func _go(s: String) -> void:
	state = s
	_state_t = 0.0


func _fly(dt: float) -> void:
	var p := pilot
	var ground: Callable = heli.fm.ground_height
	var f := Vector3(FACING.x, 0, FACING.y)
	match state:
		"in":
			var to := _touchdown()
			var d := Vector3(to.x - p.pos.x, 0, to.z - p.pos.z)
			_cruise(dt, d.normalized())
			if d.length() < COMMIT:
				_go("land")
		"land":
			if p.land(dt, _touchdown(), ground, CRUISE_AGL):
				_go("open")
				landed.emit()
		"open":
			p.park(dt, ground, true)
			craft.set_ramp(true)
			if craft.ramp_open() > 0.99:
				_go("out")
		"out":
			p.park(dt, ground, true)
			_unload(dt)
		"creep":
			p.park(dt, ground, true)
			# off gently and to a stop again
			var v := minf(CREEP, minf(0.25 + _state_t * 0.8, 0.15 + _creep * 0.7))
			var go := minf(v * dt, _creep)
			_creep -= go
			p.pos += f * go
			p.pos.y = _ground(p.pos)
			if _creep <= 0.01:
				for l in setting:
					l.clear = true
				_go("close" if hold.is_empty() else "out")
		"close":
			p.park(dt, ground, true)
			craft.set_ramp(false)
			if craft.ramp_open() < 0.01 and _state_t > 3.0:
				_go("home")
				_say("MI-6 HAS LEFT %s AT %s" % [MANIFESTS[manifest][0], PLACE], 3.5)
		"home":
			_cruise(dt, -f)
			if _flat(p.pos, place) > GONE:
				_finish()


func _cruise(dt: float, way: Vector3) -> void:
	var want := way * CRUISE
	want.y = clampf((_ground(pilot.pos) + CRUISE_AGL - pilot.pos.y) * 0.3, -pilot.sink, pilot.climb)
	pilot.steer(dt, want, heli.fm.ground_height, way if pilot.on_ground or pilot.vel.length() < 8.0 else Vector3.ZERO)


func _apply() -> void:
	var fm := craft.fm
	fm.pos = pilot.pos
	fm.basis = pilot.basis()
	fm.vel = pilot.vel
	fm.rpm = pilot.rpm
	fm.engine_on = pilot.engine_on
	fm.on_ground = pilot.on_ground
	fm.collective = pilot.collective
	fm.cyclic = pilot.cyclic
	fm.pedals = pilot.pedals
	craft.global_transform = Transform3D(fm.basis, fm.pos)


func _finish() -> void:
	craft.queue_free()
	craft = null
	lane = -1
	state = ""
	_wait = PAUSE if not watching else 4.0
	gone.emit()


# --- the hold ------------------------------------------------------------------------------------------------
## Height of what a load stands on `z` m aft in the aircraft: the floor, the ramp, the ground.
func _floor(z: float) -> float:
	var a := craft.def.ramp_hinge
	var b := RAMP_END
	if z <= a.z:
		return a.y + 0.035
	if z < b.z:
		return lerpf(a.y + 0.035, b.y + 0.02, (z - a.z) / (b.z - a.z))
	return _ground(pilot.pos + pilot.basis() * Vector3(0, 0, z)) - pilot.pos.y


const RAMP_END := Vector3(0, 0.08, 7.37)


func _in_hold(l: Load) -> Transform3D:
	var gun := l.v.kind == "d30"
	var reach := 0.45 if gun else l.half.x * 0.8
	var a := _floor(l.z - reach)
	var b := _floor(l.z + reach)
	var y := maxf((a + b) * 0.5, _floor(l.z))
	if gun:
		y += D30Travel.LIFT * (1.0 - l.open)
	return Transform3D(Basis(Vector3.RIGHT, atan2(a - b, reach * 2.0)), Vector3(0, y, l.z))


## The last load goes down the ramp on its winch line, and then the aircraft rolls clear of it.
func _unload(dt: float) -> void:
	var l: Load = hold[-1]
	l.z += ROLL_OUT * dt * clampf(_state_t, 0.15, 1.0)
	if l.z - l.half.x < RAMP_END.z + 0.3:
		return
	l.frame = Transform3D(pilot.basis(), pilot.pos) * _in_hold(l)
	hold.erase(l)
	setting.append(l)
	if l.v.kind != "d30":
		l.clear = true
	# room for the next one's own length, and for a gun crew to swing its barrel round
	_creep = 5.0
	if not hold.is_empty():
		_creep = hold[-1].half.x + hold[-1].half.y + (4.0 if l.v.kind == "d30" or hold[-1].v.kind == "d30" else 0.7)
	_go("creep")


## The howitzers' crews lower them on their jacks, spread the trails and turn the barrels to the front.
func _deploy(dt: float) -> void:
	for k in range(setting.size() - 1, -1, -1):
		var l := setting[k]
		if not l.clear:
			continue
		var view := battle.motor_pool.views[l.v.id] as Node3D
		if l.v.kind == "d30" and l.open < 1.0:
			l.open = minf(l.open + dt / DEPLOY, 1.0)
			l.frame.origin.y -= dt / DEPLOY * D30Travel.LIFT
			D30Travel.pose(view, smoothstep(0.0, 1.0, l.open))
			if l.open < 1.0:
				continue
			D30Travel.turn(view, l.v, false)
		setting.remove_at(k)
		l.v.pos = l.frame.origin
		l.v.pos.y = _ground(l.v.pos)
		l.v.heading = l.frame.basis.get_euler().y
		_settle(l.v)
		if not lines.has(lane):
			lines[lane] = []
			_order.append(lane)
		lines[lane].append(l.v)
		delivered.emit(l.v, l.v.pos)


func _process(dt: float) -> void:
	if heli == null:
		return
	if watching:
		_look(dt)
	if craft != null:
		var view_from := get_viewport().get_camera_3d()
		var seen := craft.ramp_open() > 0.02 or view_from == null or view_from.global_position.distance_to(craft.global_position) < VIEW_RANGE
		for l in hold:
			_show(l, craft.global_transform * _in_hold(l), seen)
	for l in setting:
		_show(l, l.frame, true)


func _show(l: Load, xf: Transform3D, seen: bool) -> void:
	var view := battle.motor_pool.views[l.v.id] as VehicleView
	view.visible = seen
	view.hang(xf)


# --- looking at it -------------------------------------------------------------------------------------------
func watch() -> void:
	if not heli.fm.on_ground or heli.fm.vel.length() > 1.0:
		_say("LAND FIRST, THEN WATCH THE MI-6", 3.0)
		return
	var own := get_viewport().get_camera_3d() as HeliCamera
	if own == null:
		return
	if not _started:
		_started = true
		_first_line()
	if craft == null:
		send()
	cam = Camera3D.new()
	cam.name = "Mi6Camera"
	cam.far = own.far
	cam.fov = 55.0
	cam.near = 0.2
	cam.cull_mask = own.cull_mask
	cam.set_meta("own", own)
	add_child(cam)
	own.set_process(false)
	watching = true
	_look(0.0)
	cam.current = true
	controls.menu_open = false
	_say("SWIPE TO LOOK ROUND IT. CAMERA BRINGS YOU BACK", 4.0)
	_label()


func stop_watching() -> void:
	if not watching:
		return
	watching = false
	var own := cam.get_meta("own") as HeliCamera
	cam.current = false
	cam.queue_free()
	cam = null
	if is_instance_valid(own):
		own.set_process(true)
		own.current = true
	_label()


## Round the aircraft in the air, round its loads while it stands; between flights, over the place.
func _look(dt: float) -> void:
	var d := controls.take_look_delta()
	_yaw -= d.x * 0.005
	_pitch = clampf(_pitch + d.y * 0.004, -0.05, 1.2)
	if d == Vector2.ZERO and not controls.is_looking():
		_yaw += dt * 0.05
	var at := place + Vector3(0, 3, 0)
	var far := 48.0
	if craft != null:
		at = craft.global_transform * Vector3(0, 3.6, 5.0)
		if state in ["open", "out", "creep", "close"]:
			far = 27.0
			at = craft.global_transform * Vector3(0, 2.0, 7.0)
	_far = lerpf(_far, far, 1.0 - exp(-dt * 0.8))
	var out := Basis(Vector3.UP, _yaw) * Basis(Vector3.RIGHT, -_pitch) * Vector3(0, 0, _far)
	var eye := at + out
	eye.y = maxf(eye.y, _ground(eye) + 1.4)
	cam.global_position = eye
	cam.look_at(at, Vector3.UP)


var _far := 48.0
