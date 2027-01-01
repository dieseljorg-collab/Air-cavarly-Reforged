class_name ParaPlayer
extends Node3D
## The player as a paratrooper (MarineDirector.para). An AI Hercules (Airlift) takes him to the drop zone with his
## stick. He sits, stands up and hooks up with the others, walks to the right door as the first man and jumps on
## the green light with JUMP. His canopy is the MC1-1B, which he can steer: tilt the phone, or hold LEFT or RIGHT;
## both together brake. On the ground he gets out of his harness and is a Marine on foot again, his stick with him.
##
## Drag looks round, VIEW shows him from outside.

const ENTRY := 4300.0                # m before the drop zone the flight begins
const HOOK_AT := 2900.0              # m before it they stand up
const STICK := 12                    # with him
const HARD := 7.6                    # m/s: a harder landing hurts
const LOOK_IN := 2.0                 # rad he can look round in the cabin
const SENS := EvadeCamera.SENS
const GREEN := Color(0.3, 0.95, 0.4)
const RED := Color(1.0, 0.35, 0.25)
const AMBER := Color(1.0, 0.8, 0.3)

signal finished(jumped: bool)

var director: MarineDirector
var active := false
var outside := false                 # VIEW
var zone := Vector3.INF
var flight: Airlift.Flight
var drop: ParaDrop
var man: MarineBrain
var miss := 0.0                      # m from the smoke he came down

var _own := false                    # his men are the squad he already had
var _men: Array[SoldierBrain] = []
var _phase := ""
var _stage := -1
var _stage_t := 0.0
var _said := {}
var _rel := Vector2.ZERO             # yaw and pitch he looks, from where his body faces
var _world_yaw := 0.0
var _eye := Vector3.ZERO
var _look := Basis.IDENTITY
var _touches := {}                   # finger -> "jump" | "left" | "right"
var _smoked := false
var _wind: AudioStreamPlayer
var _tail := Vector3.INF             # where the camera outside is


func setup(d: MarineDirector) -> void:
	director = d
	_wind = AudioStreamPlayer.new()
	_wind.stream = (load("res://audio/wind_loop.ogg") as AudioStream).duplicate()
	(_wind.stream as AudioStreamOggVorbis).loop = true
	_wind.volume_db = -60.0
	add_child(_wind)


## The Hercules sets off for `at`, flying along `dir`. With `own` the squad he has now jumps with him, otherwise
## a fresh stick. Returns why not, or "".
func start(at: Vector3, dir: Vector2, own: bool) -> String:
	var air := _airlift()
	if air.ready_planes() <= 0:
		return "NO C-130 FREE RIGHT NOW"
	var b := director.battle
	man = director.marine
	zone = at
	_own = own
	_men.clear()
	if own:
		for s in b.soldiers:
			if s != man and s.state == SoldierBrain.State.RIDING and not s.wounded and b._in_squad(s, b.local_squad()):
				_men.append(s)
	flight = air.send(Airlift.TROOPS, {"name": "THE DROP ZONE", "center": Vector2(at.x, at.z)},
		{"entry": ENTRY, "hook_at": HOOK_AT, "dir": dir, "men": _men, "count": 0 if own else STICK - 1, "quiet": true})
	drop = flight.para
	var sq := drop.sq
	# his seat: on the right, the nearest to the door
	var d := flight.heli.def
	var seat := 0
	for i in d.seats.size():
		if d.seats[i].x > 0.0 and (d.seats[seat].x < 0.0 or d.seats[i].z > d.seats[seat].z):
			seat = i
	b.keep_aboard.erase(man.id)
	man.set_riding()
	man.heal_left = 0.0
	man.aiming = false
	man.door_open = false
	man.remove_meta("go")
	b.squad_of[man.id] = sq.id
	b._seat_of[man.id] = seat
	for s in b.soldiers:
		if s != man and b._in_squad(s, sq) and int(b._seat_of.get(s.id, -1)) == seat:
			b._seat_of.erase(s.id)
			b._take_seat(s, sq)
	drop.add(man)
	if not own:
		_men.assign(b.soldiers.filter(func(s: SoldierBrain) -> bool: return s != man and b._in_squad(s, sq)))
	drop.landed.connect(_on_landed)
	drop.all_down.connect(_join)
	active = true
	outside = false
	_phase = ""
	_stage = -1
	_said.clear()
	_smoked = false
	_rel = Vector2(0.5, 0.0)
	_eye = Vector3.ZERO
	_tail = Vector3.INF
	_wind.play()
	_say("YOU ARE FIRST OUT OF THE RIGHT DOOR. DROP ZONE IN %d SECONDS" % int(ENTRY / (Airlift.DROP_KT / Airlift.KT)), 5.0)
	return ""


## The world's Airlift, or one for him alone.
func _airlift() -> Airlift:
	var w := director.get_parent()
	var air := w.get_node_or_null("Airlift") as Airlift
	if air == null:
		air = Airlift.new()
		air.name = "Airlift"
		w.add_child(air)
		air.setup(director.heli, director.battle, null, null, director.audio, null,
			director.obstacle_index.near if director.obstacle_index else Callable())
	return air


func jump() -> ParaJump:
	return man.jump if man else null


func _say(text: String, seconds: float) -> void:
	director._say(text, seconds)


func _once(key: String, text: String, seconds: float) -> void:
	if not _said.has(key):
		_said[key] = true
		_say(text, seconds)


# --- every step ------------------------------------------------------------------------------------------------
func step(dt: float) -> void:
	if not active:
		return
	var j := jump()
	if man.is_dead():
		_stop_sound()
		return
	if not is_instance_valid(flight.heli) or (flight.heli.fm.crashed and (j == null or j.inside())):
		man._die()                            # went down with the aeroplane
		return
	if j == null:
		if flight.state == "out":
			_no_jump()
		return
	if j.inside() and flight.state == "out" and drop.phase != "go":
		_no_jump()
		return
	_stage_t += dt
	if j.stage != _stage:
		_stage = j.stage
		_stage_t = 0.0
		if _stage == ParaJump.ROLL:
			_world_yaw = j.fall.heading + _rel.x
			_hit_the_ground(j)
	if j.inside():
		_jumpmaster(j)
	elif j.in_air():
		_under_canopy(j, dt)
	_sound(j, dt)


func _jumpmaster(j: ParaJump) -> void:
	if drop.phase != _phase:
		_phase = drop.phase
		match _phase:
			"hook":
				_say("JUMPMASTER: STAND UP! HOOK UP!", 3.0)
			"ready":
				_say("JUMPMASTER: STAND IN THE DOOR!", 3.0)
			"go":
				_say("GREEN LIGHT! GO! GO! GO!", 2.5)
	if not _smoked and drop.phase != "":
		_smoked = true
		var at := zone
		at.y = float(director.ground.call(at))
		SmokeMarker.pop(self, at, SmokeMarker.YELLOW, 220.0)
	if holds("jump") and can_go():
		man.set_meta("go", true)


## Green light, and he stands in the door.
func can_go() -> bool:
	var j := jump()
	return j != null and j.stage == ParaJump.DOOR and not j.moving and drop.phase == "go"


func _under_canopy(j: ParaJump, dt: float) -> void:
	var f := j.fall
	if f.stage == ParachuteFall.FALL:
		return
	if not f.hanging():
		return
	_once("open", "GOOD CANOPY. TILT OR HOLD LEFT / RIGHT TO STEER FOR THE YELLOW SMOKE", 5.0)
	var tilt := director.controls.tilt.x if director.controls else 0.0
	tilt = signf(tilt) * maxf(absf(tilt) - 0.08, 0.0) / 0.92
	var l := maxf(-tilt, 0.0)
	var r := maxf(tilt, 0.0)
	if holds("left"):
		l = 1.0
	if holds("right"):
		r = 1.0
	f.left = move_toward(f.left, l, dt * 2.5)
	f.right = move_toward(f.right, r, dt * 2.5)
	if j.ready():
		_once("ready", "FEET AND KNEES TOGETHER", 2.5)
	elif height() < 60.0:
		_once("wind", "TURN INTO THE WIND FOR A SOFT LANDING", 3.0)


func height() -> float:
	var j := jump()
	if j == null or j.fall == null:
		return man.pos.y - float(director.ground.call(man.pos))
	return maxf(j.fall.pos.y - ParaJump.SHOULDERS - j.touch_height(), 0.0)


func _hit_the_ground(j: ParaJump) -> void:
	miss = Vector2(j.touch.x - zone.x, j.touch.z - zone.z).length()
	var v := j._drift.length()
	if v > HARD:
		man.health = maxf(man.health - (v - HARD) * 7.0, 15.0)
		_say("HARD LANDING: TOO MUCH WIND BEHIND YOU", 3.0)


func _sound(j: ParaJump, _dt: float) -> void:
	var db := -60.0
	if j.in_air():
		var v := (j.fall.vel - flight.heli.fm.wind).length()
		db = clampf(-22.0 + 20.0 * log(maxf(v, 1.0) / 12.0) / log(10.0), -30.0, -3.0)
		_wind.pitch_scale = clampf(0.75 + v * 0.008, 0.75, 1.5)
	elif j.stage in [ParaJump.DOOR, ParaJump.EXIT]:
		db = -8.0
	_wind.volume_db = lerpf(_wind.volume_db, db, 0.12)


func _stop_sound() -> void:
	if _wind.playing:
		_wind.stop()


# --- the end -----------------------------------------------------------------------------------------------------
func _on_landed(b: SoldierBrain) -> void:
	if b != man or not active:
		return
	var at := CombatMath.clear_spot(man.pos, director.battle.all_obstacles, 0.8)
	man.pos = Vector3(at.x, float(director.ground.call(at)), at.z)
	_leave()
	_say("YOU ARE DOWN, %d M FROM THE SMOKE. YOUR STICK IS LANDING ALONG THE LINE OF FLIGHT" % int(miss), 4.5)
	finished.emit(true)


## The stick is his squad from now on.
func _join() -> void:
	var b := director.battle
	for s in _men:
		if s.alive() and s.state != SoldierBrain.State.RIDING:
			b.squad_of[s.id] = 0
			b.group_of[s.id] = "squad"
			b._seat_of.erase(s.id)
	_men.clear()
	if director.marine == null or not director.on_ground_marine():
		return
	director.stick_down(drop.count, drop.injured)


## The aeroplane turned for home with him still inside.
func _no_jump() -> void:
	if jump():
		drop.men.erase(jump())
	man.jump = null
	_leave()
	_say("JUMPMASTER: NO JUMP THIS TIME", 4.0)
	finished.emit(false)


func _leave() -> void:
	active = false
	_touches.clear()
	_stop_sound()
	_show_head(true)
	man.remove_meta("go")
	director.battle.squad_of[man.id] = 0
	director.battle._seat_of.erase(man.id)
	var cam := director.cam
	if cam:
		cam.yaw = _world_yaw
		cam.pitch = clampf(_rel.y, -0.4, 0.3)
		cam._apply_view()


## The player goes back to his own aircraft while this is still on.
func cancel() -> void:
	if not active:
		return
	var j := jump()
	if j:
		drop.men.erase(j)
		drop.out.erase(j)
		if j.canopy:
			j.canopy.queue_free()
	man.jump = null
	_leave()


# --- what he sees ------------------------------------------------------------------------------------------------
func view(cam: MarineCamera, dt: float) -> void:
	var d := cam.controls.take_look_delta() if cam.controls else Vector2.ZERO
	_rel.x = wrapf(_rel.x - d.x * SENS, -PI, PI)
	_rel.y = clampf(_rel.y - d.y * SENS, -1.35, 1.25)
	var j := jump()
	if j == null or not is_instance_valid(flight.heli):
		return
	var ahead := 0.0
	if BatterySaver.glides():
		ahead = Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	var plane := flight.heli.global_transform
	var x := j.frame(plane, ahead)
	var turn := _rel.x
	if j.inside():
		if d == Vector2.ZERO and _stage_t < 1.6 and j.stage != ParaJump.SIT:      # he looks where he goes
			_rel = _rel.lerp(Vector2(0.0, -0.05), 1.0 - exp(-dt * 3.0))
		_rel.x = clampf(_rel.x, -LOOK_IN, LOOK_IN)
		turn = _rel.x
	var base := x.basis.orthonormalized()
	if j.stage >= ParaJump.ROLL:
		_world_yaw -= d.x * SENS
		base = Basis(Vector3.UP, _world_yaw)
		turn = 0.0
		if j.stage == ParaJump.ROLL:
			base = base * Basis(Vector3.BACK, 0.7 * sin(PI * clampf(j.t / ParaJump.ROLL_TIME, 0.0, 1.0)))
	else:
		_world_yaw = _yaw_of(base * Basis(Vector3.UP, turn))
	_look = Basis(_look.orthonormalized().get_rotation_quaternion().slerp(base.get_rotation_quaternion(), 1.0 - exp(-dt * 16.0))) if dt > 0.0 and _eye != Vector3.ZERO else base
	if outside:
		_outside(cam, j, x, turn, dt)
		return
	var head := _head(x)
	_eye = head if _eye == Vector3.ZERO or dt <= 0.0 else _eye.lerp(head, 1.0 - exp(-dt * 14.0))
	var see := _look * Basis(Vector3.UP, turn)
	cam.global_position = x * _eye + see * Vector3(0, 0.07, -0.13)
	cam.global_basis = see * Basis(Vector3.RIGHT, _rel.y)
	cam.near = 0.05
	cam.fov = 74.0
	cam._hide_body(false)
	_show_head(false)
	var body := director.battle.nodes.get(man.id) as Soldier
	if body and j.stage == ParaJump.GET_UP and body._kit.has("open"):
		(body._kit["open"] as Node3D).visible = false          # he bends over it: it would fill the view
	cam._hide_neighbours(false)
	cam.yaw = _world_yaw


static func _yaw_of(b: Basis) -> float:
	return atan2(b.z.x, b.z.z)


## His head, in the frame of his body.
func _head(x: Transform3D) -> Vector3:
	var n := director.battle.nodes.get(man.id) as Soldier
	if n == null or n._skel == null:
		return Vector3(0, 1.6, 0)
	var bone := n._skel.find_bone("head")
	return x.affine_inverse() * (n._skel.global_transform * n._skel.get_bone_global_pose(bone).origin)


## Through his own eyes his helmet would be in the way.
func _show_head(on: bool) -> void:
	var n := director.battle.nodes.get(man.id) as Soldier
	if n and n._skel:
		n._skel.set_bone_pose_scale(n._skel.find_bone("head"), Vector3.ONE if on else Vector3.ONE * 0.001)


## From outside: behind him in the air, from the middle of the cabin while he is inside.
func _outside(cam: MarineCamera, j: ParaJump, x: Transform3D, turn: float, dt: float) -> void:
	var focus := x * Vector3(0, 1.1, 0)
	var at: Vector3
	if j.stage < ParaJump.EXIT:
		at = flight.heli.global_transform * Vector3(-j.side * 0.5, flight.heli.def.cabin_floor + 1.75, minf(j.at.z + 2.3, 5.4))
	else:
		var b := Basis(Vector3.UP, _world_yaw if j.stage >= ParaJump.ROLL else _yaw_of(x.basis) + turn) * Basis(Vector3.RIGHT, clampf(_rel.y - 0.25, -1.3, 0.9))
		at = focus + b * Vector3(0, 0.8, 7.5)
		at.y = maxf(at.y, float(director.ground.call(at)) + 0.6)
	if _tail == Vector3.INF or dt <= 0.0 or j.stage < ParaJump.EXIT:
		_tail = at - focus
	_tail = _tail.lerp(at - focus, 1.0 - exp(-dt * 6.0))
	cam.global_position = focus + _tail
	cam.look_at(focus, Vector3.UP)
	cam.near = 0.1
	cam.fov = 66.0
	_show_head(true)
	cam._hide_body(false)
	cam._hide_neighbours(false)
	cam.yaw = _world_yaw


# --- buttons -------------------------------------------------------------------------------------------------------
func holds(id: String) -> bool:
	if id in _touches.values():
		return true
	match id:
		"jump":
			return Input.is_physical_key_pressed(KEY_SPACE)
		"left":
			return Input.is_physical_key_pressed(KEY_A)
		"right":
			return Input.is_physical_key_pressed(KEY_D)
	return false


func _buttons(size: Vector2) -> Dictionary:
	var j := jump()
	if j == null:
		return {}
	if j.inside():
		return {"jump": Vector2(size.x * 0.88, size.y * 0.70)}
	if j.in_air():
		return {"left": Vector2(size.x * 0.11, size.y * 0.72), "right": Vector2(size.x * 0.89, size.y * 0.72)}
	return {}


static func _radius(size: Vector2) -> float:
	return size.y * 0.12


## A finger; true when it was for a button here.
func touch(e: InputEvent, size: Vector2) -> bool:
	if e is InputEventScreenTouch:
		var t := e as InputEventScreenTouch
		if not t.pressed:
			return _touches.erase(t.index)
		var all := _buttons(size)
		for id: String in all:
			if t.position.distance_to(all[id]) < _radius(size) * 1.2:
				_touches[t.index] = id
				return true
	elif e is InputEventScreenDrag:
		return _touches.has((e as InputEventScreenDrag).index)
	return false


func let_go() -> void:
	_touches.clear()


# --- the HUD --------------------------------------------------------------------------------------------------------
func draw(ui: MarineControls) -> void:
	var j := jump()
	if j == null or man.is_dead() or not is_instance_valid(flight.heli):
		return
	var s := ui.size
	var x := 18.0
	ui._text(Vector2(x, 34.0), "PARATROOPER", 21, Color(1, 0.85, 0.3))
	var lines: Array = []
	var all := _buttons(s)
	var r := _radius(s)
	if j.inside():
		var fm := flight.heli.fm
		lines.append(["C-130: %d FT, %d KT" % [int(drop.height() * HeliFlightModel.FT), int(fm.airspeed_kt())], Color(0.75, 0.92, 1.0)])
		lines.append(["DROP ZONE %s" % RadioMarkHud._dist(Vector2(zone.x - fm.pos.x, zone.z - fm.pos.z).length()), Color(0.95, 0.9, 0.4)])
		lines.append(["WIND %d KT%s" % [int(fm.wind.length() * ParaDrop.KNOTS), ": STRONG" if fm.wind.length() > ParaDrop.WINDY else ""], Color.WHITE])
		var go := drop.phase == "go"
		var c: Vector2 = all["jump"]
		ui.draw_circle(c, r, Color(0.1, 0.65, 0.2, 0.8) if can_go() else Color(0.6, 0.12, 0.08, 0.5))
		ui.draw_arc(c, r, 0, TAU, 40, Color(1, 1, 1, 0.6), 2.0)
		ui._centered(c + Vector2(0, 7), "JUMP", 24, Color.WHITE if can_go() else Color(1, 1, 1, 0.5))
		var text := "SIT TIGHT"
		var hue := Color.WHITE
		match drop.phase:
			"hook":
				text = "RED LIGHT: HOOK UP"
				hue = RED
			"ready":
				var left := drop.to_go(drop.where()).x
				text = "RED LIGHT: GREEN IN %d S" % ceili(maxf(left, 0.0))
				hue = RED
			"go":
				text = "GREEN LIGHT: JUMP"
				hue = GREEN
		var at := Vector2(s.x * 0.5, s.y * 0.86)
		if drop.phase != "":
			ui.draw_circle(at + Vector2(0, -46.0), 13.0, GREEN if go else RED)
		ui._centered(at, text, 26, hue)
	elif j.in_air():
		var f := j.fall
		if f.hanging():
			for id: String in all:
				var on := holds(id)
				ui.draw_circle(all[id], r, Color(0.95, 0.65, 0.15, 0.75) if on else Color(0.08, 0.1, 0.09, 0.55))
				ui.draw_arc(all[id], r, 0, TAU, 40, Color(1, 1, 1, 0.55), 2.0)
				ui._centered(all[id] + Vector2(0, 7), "BRAKE" if holds("left") and holds("right") else id.to_upper(), 20, Color.WHITE)
			_dial(ui, f, Vector2(s.x * 0.5, s.y * 0.80), s.y * 0.095)
			_ring(ui, f)
		var h := height()
		lines.append(["HEIGHT %d M" % int(h), Color.WHITE if h > 60.0 else AMBER])
		lines.append(["DOWN %.0f M/S" % maxf(-f.vel.y, 0.0), Color.WHITE])
		lines.append(["DROP ZONE %d M" % int(Vector2(zone.x - f.pos.x, zone.z - f.pos.z).length()), Color(0.95, 0.9, 0.4)])
	var y := 60.0
	for l: Array in lines:
		ui._text(Vector2(x, y), l[0], 17, l[1])
		y += 23.0


## Round his heading: where the wind pushes him (blue arrow) and where the smoke is (yellow).
func _dial(ui: MarineControls, f: ParachuteFall, c: Vector2, r: float) -> void:
	ui.draw_circle(c, r, Color(0, 0, 0, 0.35))
	ui.draw_arc(c, r, 0, TAU, 40, Color(1, 1, 1, 0.5), 2.0)
	ui.draw_colored_polygon(PackedVector2Array([c + Vector2(0, -9), c + Vector2(6, 7), c + Vector2(-6, 7)]), Color.WHITE)
	var w := flight.heli.fm.wind
	if Vector2(w.x, w.z).length() > 0.5:
		var d := _on_dial(f, w)
		var tip := c + d * r * 0.92
		var n := Vector2(-d.y, d.x)
		var blue := Color(0.5, 0.8, 1.0)
		ui.draw_line(c + d * r * 0.3, tip, blue, 4.0)
		ui.draw_colored_polygon(PackedVector2Array([tip + d * 6.0, tip - d * 8.0 + n * 8.0, tip - d * 8.0 - n * 8.0]), blue)
	var z := zone - f.pos
	if Vector2(z.x, z.z).length() > 8.0:
		ui.draw_circle(c + _on_dial(f, z) * r, 8.0, Color(1.0, 0.9, 0.25))
	ui._centered(c + Vector2(0, r + 22.0), "WIND %d KT" % int(Vector2(w.x, w.z).length() * ParaDrop.KNOTS), 15, Color(0.6, 0.85, 1.0))


## `v` of the world as he sees it on the dial: up is ahead.
func _on_dial(f: ParachuteFall, v: Vector3) -> Vector2:
	var l := Basis(Vector3.UP, f.heading).inverse() * Vector3(v.x, 0, v.z)
	return Vector2(l.x, l.z).normalized()


## Where he comes down if he changes nothing.
func lands_at() -> Vector3:
	var f := jump().fall
	var t := height() / maxf(f.sink, 0.1)
	var go := f.vel
	go.y = 0.0
	var at := f.pos + go * t
	at.y = float(director.ground.call(at))
	return at


func _ring(ui: MarineControls, _f: ParachuteFall) -> void:
	var cam := ui.get_viewport().get_camera_3d()
	if cam == null:
		return
	var at := lands_at()
	var pts := PackedVector2Array()
	for i in 25:
		var p := at + Vector3(cos(TAU * i / 24.0), 0.0, sin(TAU * i / 24.0)) * 6.0
		if cam.is_position_behind(p):
			return
		pts.append(cam.unproject_position(p))
	ui.draw_polyline(pts, GREEN, 2.5)


func marks() -> Array:
	return [{"at": zone, "label": "DROP ZONE", "colour": SmokeMarker.YELLOW}]
