class_name Ejection
extends Node3D
## The ejection seats of the player's jet at work (AircraftDef.ejection says which seats, how many men and which glass).
##
## Started by the EJECT button (held) or the cockpit's own handle (pulled twice): hands to the handle, the canopy flies off,
## the seats go up their rails one after the other, the back one first, rockets, the seat is steadied and falls away, the
## parachute opens, he hangs, steers by tilting the phone, rolls off on the ground and gets up. There EvadeDirector takes
## him over: on foot until the rescue comes. The empty jet flies on and comes down somewhere.
##
## What decides if he lives is the flying: upright and with time for the canopy he does, even from a standing jet; too low
## in a dive or on his back he hits the ground before it is open. Above HURTS the wind breaks bones, above KILLS it kills.

signal landed(alive: bool)

const PULL := 0.46                    # s from the handle to the first thing that happens
const CANOPY := 0.34                  # s: the glass goes
const FIRST := 0.58                   # s: the first seat leaves
const NEXT := 0.42                    # s between two seats
const CUT := 0.24                     # s: the picture goes from his eyes to the outside
const RAIL := 1.15                    # m the seat runs along its rails
const KICK := 14.0                    # m/s at their end
const ROCKET := 66.0                  # m/s2
const BURN := 0.32                    # s
const PART := 5.0                     # m/s
const SEAT_TIME := 1.25               # s in the seat after the rails, then it lets him go
const SLOW := 125.0                   # m/s: not before he is this slow
const UNBEND := 0.3                   # s from sitting to falling
const WAITS := 4.0                    # s at most
const HURTS := 265.0                  # m/s of wind
const KILLS := 400.0
const SURVIVES := 9.5                 # m/s down under what there is of a canopy, else he is dead
const BRUISES := 7.9
const HOLD := 0.55                    # s the EJECT button is held
const EYE_ROOM := 0.7                 # m the camera keeps above the ground


## One of the crew on his way out.
class Jumper:
	var seat: EjectionSeat
	var man: Airman
	var who := "pilot"
	var place := Transform3D.IDENTITY   # of his seat in the jet
	var leaves := 0.0
	var stage := "sits"                 # sits, rail, seat, air, ground, up, out
	var t := 0.0
	var run := 0.0                      # m along the rails
	var at := Transform3D.IDENTITY      # the seat, and later he
	var vel := Vector3.ZERO
	var fall: ParachuteFall
	var chute: Parachute
	var drogue: MeshInstance3D
	var dead := false
	var hurt := false
	var why := ""
	var slide := Vector3.ZERO


var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var evade: EvadeDirector
var layer: CanvasLayer
var heli_cam: HeliCamera
var audio: GameAudio

var busy := false                       # from the handle until the pilot is on his feet (or dead)
var time := 0.0
var men: Array[Jumper] = []
var cam: Camera3D
var _rush: AudioStreamPlayer
var _held := 0.0
var _loose: Array[Dictionary] = []      # canopy and empty seats: {node, vel, spin, drag, middle}
var _glass: Array[Node3D] = []          # the jet's own canopy, hidden while its double flies
var _gone := false                      # the canopy
var _hidden_ui: Array[CanvasItem] = []
var _tops := {}
var _mode := 0
var _view := false
var _yaw := 1.0
var _turned := false                    # the player has turned the picture himself
var _pitch := -0.16
var _dist := 11.0
var _heading := 0.0
var _out := false                       # this jet has been left


func setup(h: Helicopter, b: Battlefield, c: TouchControls, e: EvadeDirector, p_layer: CanvasLayer, p_cam: HeliCamera, p_audio: GameAudio = null) -> void:
	heli = h
	battle = b
	controls = c
	evade = e
	evade.ejection = self
	layer = p_layer
	heli_cam = p_cam
	audio = p_audio
	heli.was_reset.connect(_back)
	heli.aircraft_changed.connect(_back)
	heli.eject_pulled.connect(start)
	process_priority = 20                # after the cockpit and the flying camera have shown and hidden their parts


## "" = he can go, else why not.
func cannot() -> String:
	if heli.crew_seats == null:
		return "no seat"
	if busy or _out or evade.active or heli.remote or heli.riding or heli.autopilot.is_valid():
		return "busy"
	if heli.fm.crashed or not controls.crash_dialog.is_empty():
		return "crashed"
	var z := heli.damage.zone("pilot")
	return "dead" if z and z.hp <= 0.0 else ""


## This jet has been left: whoever watches it need not wait for its crew.
func left() -> bool:
	return _out


# --- the button ----------------------------------------------------------------------------------
func _button(dt: float) -> void:
	if heli.crew_seats == null or cannot() != "":
		controls.weapon_buttons.erase("eject")
		_held = 0.0
		return
	if not controls.weapon_buttons.has("eject"):
		controls.weapon_buttons["eject"] = {"label": "EJECT", "count": -1, "held": 0.0}
	_held = _held + dt if controls.weapon_trigger.get("eject", false) else 0.0
	controls.weapon_buttons["eject"]["held"] = clampf(_held / HOLD, 0.0, 1.0)
	if _held >= HOLD:
		_held = 0.0
		start()


# --- out -----------------------------------------------------------------------------------------
func start() -> void:
	if cannot() != "":
		return
	busy = true
	_out = true
	time = 0.0
	_gone = false
	controls.weapon_buttons.erase("eject")
	controls.weapon_trigger.clear()
	controls.menu_open = false
	controls.show_message("", 0.0)
	var crew := heli.crew_seats
	var n := crew.seats.size()
	for k in n:
		var j := Jumper.new()
		j.seat = crew.seats[k]
		j.man = crew.men[k]
		j.who = "pilot" if k == 0 else "copilot"
		j.place = j.seat.transform
		# the back seat, or the one beside him, goes first
		j.leaves = FIRST + (NEXT if k == 0 and n > 1 else 0.0)
		var z := heli.damage.zone(j.who)
		j.dead = z != null and z.hp <= 0.0
		j.hurt = z != null and z.hp < z.max_hp * 0.55
		men.append(j)
		if not j.dead:
			j.man.play("Pull_" + j.seat.kind, 0.1, 0.667 / PULL)
		heli.crew_out[j.who] = true
	heli.hover.disengage()
	_heading = heli.fm.basis.get_euler().y
	_play("a10_light", heli.fm.pos, -4.0)


func _process(dt: float) -> void:
	if heli == null:
		return
	_button(dt)
	step(dt)


## One step (tests call this directly).
func step(dt: float) -> void:
	if dt > 0.05:                         # a stutter does not throw the sums
		step(dt * 0.5)
		step(dt * 0.5)
		return
	for g in _glass:
		if is_instance_valid(g):
			g.visible = false
	_fly_loose(dt)
	if men.is_empty():
		return
	time += dt
	if busy and not _view and time >= CUT:
		_take_view()
	if not _gone and time >= CANOPY:
		_jettison()
	for j in men:
		_step_man(j, dt)
	if _view:
		_film(dt)


func _play(key: String, at: Vector3, db := 0.0, pitch := 1.0) -> void:
	if audio:
		audio.play_at(key, at, db, pitch)


## The canopy: its double flies, the real one is hidden until there is a new jet.
func _jettison() -> void:
	_gone = true
	heli.autopilot = _nobody_flies
	var b := heli.fm.basis
	var panes: Array = heli.def.ejection["canopy"]
	for k in panes.size():
		var real := heli.model.find_child(panes[k], true, false) as Node3D
		if real == null:
			continue
		var d := real.duplicate(0) as Node3D
		for m: Node3D in d.find_children("*", "Node3D", true, false):
			m.visible = true
		add_child(d)
		d.global_transform = real.global_transform
		d.visible = true
		real.visible = false
		_glass.append(real)
		var side := signf(real.position.x) if panes.size() > 1 and absf(real.position.x) > 0.1 else 0.35
		_loose.append({"node": d, "vel": heli.fm.vel + b * Vector3(side * 9.0, 9.0 + 1.5 * k, 11.0 + 2.0 * k),
			"spin": b * Vector3(-4.2, 0.5, -side * 1.6), "drag": 24.0, "middle": _middle(d)})
	_play("a10_eject", heli.fm.pos, 2.0, 1.15)


static func _middle(n: Node3D) -> Vector3:
	var box := AABB()
	var first := true
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		var x := Transform3D.IDENTITY
		var up: Node = m
		while up != n:
			x = (up as Node3D).transform * x
			up = up.get_parent()
		var one := x * m.get_aabb()
		box = one if first else box.merge(one)
		first = false
	return box.get_center()


## Air drag of a thing that falls no faster than `terminal`.
static func _dragged(vel: Vector3, wind: Vector3, terminal: float, dt: float) -> Vector3:
	var air := vel - wind
	return wind + air / (1.0 + ParachuteFall.G / (terminal * terminal) * air.length() * dt)


func _ground(p: Vector3) -> float:
	return float(heli.fm.ground_height.call(p))


func _fly_loose(dt: float) -> void:
	for l in _loose:
		if l.get("still", false) or not is_instance_valid(l["node"]):
			continue
		var n: Node3D = l["node"]
		l["vel"] = _dragged(l["vel"], heli.fm.wind, l["drag"], dt) + Vector3.DOWN * ParachuteFall.G * dt
		var spin: Vector3 = l["spin"]
		var mid: Vector3 = n.global_transform * (l["middle"] as Vector3)
		var b := n.global_basis
		if spin.length() > 0.01:
			b = Basis(spin.normalized(), spin.length() * dt) * b
		mid += (l["vel"] as Vector3) * dt
		var low: float = _ground(mid) + float(l.get("lies", 0.25))
		if mid.y < low:
			mid.y = low
			var v: Vector3 = l["vel"]
			l["vel"] = Vector3(v.x * 0.5, maxf(-v.y * 0.22, 0.0), v.z * 0.5)
			l["spin"] = spin * 0.45
			if (l["vel"] as Vector3).length() < 1.2:
				l["still"] = true
		n.global_transform = Transform3D(b.orthonormalized(), mid - b.orthonormalized() * (l["middle"] as Vector3))


## The jet without its crew: as it was trimmed, a slow roll and the nose down. On the ground it stands.
func _nobody_flies(dt: float) -> void:
	var fm := heli.fm
	fm.cyclic = Vector2.ZERO if fm.on_ground else Vector2(0.28, 0.10)
	fm.pedals = 0.0
	if fm.on_ground:
		fm.collective = 0.0
		fm.engine_on = false
	else:
		fm.collective = minf(fm.collective, 0.7)
	fm.step(dt)
	for e: Dictionary in fm.pop_impacts():
		heli.impact.emit(e)


# --- a man ---------------------------------------------------------------------------------------
func _step_man(j: Jumper, dt: float) -> void:
	j.t += dt
	j.man.step(dt)
	match j.stage:
		"sits":
			if not j.dead:
				j.seat.pull(smoothstep(0.66, 0.92, time / PULL))
			if heli.fm.crashed:                     # it was faster than the seat
				j.stage = "lost"
				j.dead = true
				j.why = "The jet hit the ground before the seat was out"
				if j.who == "pilot":
					_finish_dead(j)
			elif time >= j.leaves:
				_rail(j)
		"rail":
			j.run += lerpf(3.0, KICK, sqrt(clampf(j.run / RAIL, 0.0, 1.0))) * dt
			var jet := Transform3D(heli.fm.basis, heli.fm.pos)
			j.at = jet * (j.place * Transform3D(Basis.IDENTITY, Vector3(0.0, j.run, 0.0)))
			j.seat.global_transform = j.at
			if j.run >= RAIL:
				_leave(j)
		"seat":
			_ride(j, dt)
		"air":
			_hang(j, dt)
		"ground":
			_roll(j, dt)
		"up":
			if j.man.done() and not j.dead:
				j.stage = "out"
				_on_his_feet(j)


func _rail(j: Jumper) -> void:
	j.stage = "rail"
	j.t = 0.0
	j.at = j.seat.global_transform
	j.seat.reparent(self)
	j.man.visible = true
	if not j.dead:
		j.seat.pull(1.0)
		j.man.play("Ride_" + j.seat.kind, 0.08)
	_play("a10_eject", j.at.origin, 4.0, 0.95 if j.who == "pilot" else 1.05)


func _leave(j: Jumper) -> void:
	j.stage = "seat"
	j.t = 0.0
	j.seat.burn(true)                   # the rocket lights at the end of the rails
	j.vel = heli.fm.vel + j.at.basis.y.normalized() * KICK
	if men.size() > 1:                              # two seats part, or their parachutes would meet
		j.vel += j.at.basis.x.normalized() * (-PART if j.who == "pilot" else PART)
	var wind := (j.vel - heli.fm.wind).length()
	if wind > KILLS:
		j.dead = true
		j.why = "Ejected at %d knots: nobody survives that wind" % int(wind * 1.944)
	elif wind > HURTS:
		j.hurt = true
	_play("s5_rocket_0", j.at.origin, 2.0)


func _ride(j: Jumper, dt: float) -> void:
	var b := j.at.basis.orthonormalized()
	if j.t < BURN:
		j.vel += b.y * ROCKET * dt
	else:
		j.seat.burn(false)
		if not j.seat.booms(true):
			_stream(j)
	# the drogue (or the K-36's booms) slows the seat, but pulls no harder than 11 g
	var before := j.vel
	j.vel = _dragged(j.vel, heli.fm.wind, 62.0 if j.t < BURN else 42.0, dt)
	j.vel = before.move_toward(j.vel, 11.0 * ParachuteFall.G * dt) + Vector3.DOWN * ParachuteFall.G * dt
	# it is turned upright with its face to the wind
	var air := j.vel - heli.fm.wind
	var flat := Vector3(air.x, 0.0, air.z)
	var way := -b.z
	way.y = 0.0
	if flat.length() > 12.0:
		way = flat
	if way.length() < 0.1:
		way = b.y * Vector3(1, 0, 1) if absf(b.y.y) < 0.99 else Vector3.FORWARD
	var rock := 0.20 * exp(-j.t * 1.1) * sin(j.t * 6.5)
	var want := Basis.looking_at(way.normalized(), Vector3.UP) * Basis(Vector3.RIGHT, rock + 0.10)
	b = b.slerp(want.orthonormalized(), 1.0 - exp(-dt * (0.9 if j.t < BURN else 3.2)))
	j.at = Transform3D(b.orthonormalized(), j.at.origin + j.vel * dt)
	j.seat.global_transform = j.at
	if j.drogue and is_instance_valid(j.drogue):
		_trail(j)
	if j.at.origin.y < _ground(j.at.origin) + 0.55:
		_struck(j, true)
	elif j.t > SEAT_TIME and (air.length() < SLOW and j.vel.y < 2.0 or j.t > WAITS):      # at the top of his arc, or the canopy would open under him
		_let_go(j)


## The little drogue on its line behind an American or British seat.
func _stream(j: Jumper) -> void:
	if j.drogue:
		return
	j.drogue = MeshInstance3D.new()
	j.drogue.mesh = _drogue_mesh()
	j.drogue.top_level = true
	j.seat.add_child(j.drogue)


func _trail(j: Jumper) -> void:
	var from := j.at * Vector3(0.0, 0.85, 0.32)
	var back := -(j.vel - heli.fm.wind)
	back = back.normalized() if back.length() > 4.0 else Vector3.UP
	var side := back.cross(Vector3.UP if absf(back.y) < 0.95 else Vector3.RIGHT).normalized()
	var k := clampf((j.t - BURN) / 0.22, 0.05, 1.0)
	j.drogue.global_transform = Transform3D(Basis(side, back, side.cross(back)).scaled_local(Vector3(k, k, k)), from)


static var _drogue: ArrayMesh

## Along +Y: eight lines 3.4 m long and a cone of cloth ribbons, one behind the other with air between them, 1.2 m wide.
static func _drogue_mesh() -> ArrayMesh:
	if _drogue:
		return _drogue
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var n := 20
	var rings := []
	for r in 9:                                       # a shallow dome, cut into ribbons
		for edge: float in [0.0, 0.72]:
			var w := (r + edge) / 9.0 * 1.42
			rings.append([0.60 * cos(w), 3.4 + 0.52 * sin(w)])
	for r in range(0, rings.size() - 1, 2):
		for i in n:
			var a := TAU * i / n
			var b := TAU * (i + 1) / n
			var p := [Vector3(cos(a) * rings[r][0], rings[r][1], sin(a) * rings[r][0]), Vector3(cos(b) * rings[r][0], rings[r][1], sin(b) * rings[r][0]),
				Vector3(cos(b) * rings[r + 1][0], rings[r + 1][1], sin(b) * rings[r + 1][0]), Vector3(cos(a) * rings[r + 1][0], rings[r + 1][1], sin(a) * rings[r + 1][0])]
			var shade := Color(0.62, 0.60, 0.50) * (0.92 if r % 4 == 0 else 1.0)
			for c: int in [0, 2, 1, 0, 3, 2]:
				st.set_color(shade)
				st.add_vertex(p[c])
	for i in 10:                                      # the tapes that hold the ribbons together
		var a := TAU * i / 10
		var w := Vector3(-sin(a), 0.0, cos(a)) * 0.013
		for r in rings.size() - 1:
			var p := Vector3(cos(a) * (rings[r][0] + 0.004), rings[r][1], sin(a) * (rings[r][0] + 0.004))
			var q := Vector3(cos(a) * (rings[r + 1][0] + 0.004), rings[r + 1][1], sin(a) * (rings[r + 1][0] + 0.004))
			for v: Vector3 in [p - w, q - w, q + w, p - w, q + w, p + w]:
				st.set_color(Color(0.50, 0.49, 0.41))
				st.add_vertex(v)
	for i in 10:
		var a := TAU * i / 10
		var end := Vector3(cos(a) * 0.60, 3.4, sin(a) * 0.60)
		var w := Vector3(-sin(a), 0.0, cos(a)) * 0.006
		for v: Vector3 in [Vector3.ZERO - w, end - w, end + w, Vector3.ZERO - w, end + w, Vector3.ZERO + w]:
			st.set_color(Color(0.75, 0.73, 0.66))
			st.add_vertex(v)
	st.generate_normals()
	_drogue = st.commit()
	var m := StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.9
	_drogue.surface_set_material(0, m)
	return _drogue


## The seat lets him go and falls away by itself; the parachute is pulled out.
func _let_go(j: Jumper) -> void:
	j.stage = "air"
	j.t = 0.0
	j.man.reparent(self)
	j.seat.strapped(false)
	if j.drogue:
		j.drogue.queue_free()
		j.drogue = null
	var b := j.at.basis
	_loose.append({"node": j.seat, "vel": j.vel + b * Vector3(0.0, -2.5, 5.0), "spin": b * Vector3(2.6, 0.7, 0.9), "drag": 62.0, "middle": Vector3(0, 0.25, 0.15), "lies": 0.3})
	j.fall = ParachuteFall.make("pilot", j.at * Vector3(0.0, 0.52, -0.06), j.vel + b * Vector3(0.0, 0.5, -1.0))
	j.fall.heading = b.get_euler().y
	j.fall.up = b.y
	j.fall.open(0.32)
	if j.who == "pilot":
		j.fall.glide = 1.6
		j.fall.turn_rate = TAU / 11.0
	j.chute = Parachute.new("pilot")
	add_child(j.chute)
	j.man.play("HangDead" if j.dead else "Drop", UNBEND)


func _hang(j: Jumper, dt: float) -> void:
	var f := j.fall
	if j.who == "pilot" and busy:
		var x := clampf(controls.cyclic_input().x * 1.3, -1.0, 1.0)
		f.left = move_toward(f.left, maxf(-x, 0.0), dt * 2.5)
		f.right = move_toward(f.right, maxf(x, 0.0), dt * 2.5)
	var was := f.stage
	f.step(dt, heli.fm.wind)
	if f.stage == ParachuteFall.STREAM and was == ParachuteFall.FALL:
		_play("chute_open", f.pos, 4.0)
	var gy := _ground(f.pos)
	j.vel = f.vel
	if not j.dead:
		if f.stage == ParachuteFall.FILL and j.man.clip == "Drop":
			j.man.play("Snatch", 0.12)
		elif f.stage == ParachuteFall.OPEN and j.man.clip == "Snatch" and j.man.done():
			j.man.play("Hang", 0.3)
			if j.who == "pilot" and busy:
				battle._say("TILT TO STEER", 3.0)
		elif j.man.clip == "Hang" and f.time_to(gy + Airman.SHOULDERS) < 0.9:
			j.man.play("Brace", 0.25)
	# falling free he turns from sitting to lying on the air, then he hangs straight under the canopy
	var hang := f.hang_basis()
	var k := 1.0 if f.stage >= ParachuteFall.FILL else 0.0
	j.at.basis = j.at.basis.orthonormalized().slerp(hang.orthonormalized(), 1.0 - exp(-dt * lerpf(2.0, 9.0, k)))
	# while the two clips mix his hips stay where they were: sitting they are counted from the seat, falling from his feet
	var bent := clampf(1.0 - f.age / UNBEND, 0.0, 1.0) if f.stage == ParachuteFall.FALL else 0.0
	j.at.origin = f.pos - j.at.basis * (Vector3(0.0, Airman.SHOULDERS, 0.0) - (Vector3(0.0, Airman.HIPS_UP, 0.0) - Airman.HIPS) * bent)
	j.man.global_transform = j.at
	j.chute.show_fall(f)
	if f.pos.y <= gy + Airman.SHOULDERS - 0.06:
		_struck(j, false)


## The ground.
func _struck(j: Jumper, in_seat: bool) -> void:
	var down := -j.vel.y
	var at := j.at.origin
	at.y = _ground(at)
	var n := _slope(at)
	if in_seat:
		j.man.reparent(self)
		j.seat.burn(false)
		if j.drogue:
			j.drogue.queue_free()
		_loose.append({"node": j.seat, "vel": j.vel * 0.3, "spin": j.at.basis * Vector3(3, 1, 2), "drag": 60.0, "middle": Vector3(0, 0.25, 0.15), "lies": 0.3})
	var into := maxf(-j.vel.dot(n), down)
	if in_seat or into > SURVIVES + 2.0 * clampf(j.vel.length() / 20.0, 0.0, 1.0):
		j.dead = true
		if j.why == "":
			j.why = "He hit the ground in the seat: too low" if in_seat else "Too low: the parachute was not open yet"
	elif into > BRUISES:
		j.hurt = true
	if j.fall:
		j.fall.land(at.y + Airman.SHOULDERS)
	if j.chute:
		if j.chute.visible:
			j.chute.touch_down(at, heli.fm.wind, n)
		else:
			j.chute.queue_free()
	j.stage = "ground"
	j.t = 0.0
	j.slide = Vector3(j.vel.x, 0.0, j.vel.z).limit_length(6.0)
	j.at = Transform3D(Basis(Vector3.UP, j.at.basis.get_euler().y), at)
	if j.dead:
		j.man.play("Death" if j.man.has("Death") else "HangDead", 0.1)
	else:
		j.man.play("Roll", 0.1)
	_play("body_land", at, 0.0)
	if j.dead and j.who == "pilot":
		_finish_dead(j)
	elif j.dead:
		landed.emit(false)


func _slope(p: Vector3) -> Vector3:
	var e := 0.7
	return Vector3(_ground(p - Vector3(e, 0, 0)) - _ground(p + Vector3(e, 0, 0)), 2.0 * e, _ground(p - Vector3(0, 0, e)) - _ground(p + Vector3(0, 0, e))).normalized()


func _roll(j: Jumper, dt: float) -> void:
	j.slide = j.slide.lerp(Vector3.ZERO, 1.0 - exp(-dt * 4.0))
	j.at.origin += j.slide * dt
	j.at.origin.y = _ground(j.at.origin)
	var n := _slope(j.at.origin)
	var yaw := j.at.basis.get_euler().y
	# lying and rolling he keeps to the slope
	j.man.global_transform = Transform3D(Basis(Quaternion(Vector3.UP, n)) * Basis(Vector3.UP, yaw), j.at.origin)
	if not j.dead and j.man.done():
		j.stage = "up"
		j.t = 0.0
		j.man.play("GetUp", 0.0)


## Up again: the pilot goes on as the man on foot, the other one comes to him.
func _on_his_feet(j: Jumper) -> void:
	var at := j.man.global_transform * Airman.ROLLED
	at.y = _ground(at)
	var yaw := j.man.global_basis.get_euler().y + PI
	j.man.visible = false
	landed.emit(true)
	if j.who != "pilot":
		evade.crew_landed(j.who, at, yaw, j.hurt)
		return
	busy = false
	_give_view()
	evade.eject_landed(at, yaw, j.hurt)


func _finish_dead(j: Jumper) -> void:
	landed.emit(false)
	busy = false
	controls.on_foot = false                       # the panel's buttons
	heli._show_crash("PILOT KILLED", j.why, false)


# --- the picture ---------------------------------------------------------------------------------
func _take_view() -> void:
	_view = true
	_mode = heli_cam.mode
	heli_cam.mode = HeliCamera.Mode.CHASE           # shows what the pilot's own eyes do not see of the jet
	heli_cam._process(0.0)
	heli_cam.set_process(false)
	controls.on_foot = true
	controls.take_look_delta()
	for b in TouchControls.TOP_BUTTONS:
		_tops[b[0]] = controls.hidden_buttons.get(b[0], false)
		controls.hidden_buttons[b[0]] = true
	for n in layer.get_children():
		if n is DamageHud or n is GunControls or n is AtgmSight or n is SightControls:
			(n as CanvasItem).visible = false
			n.set_process_input(false)
			n.set_process(false)
			_hidden_ui.append(n)
	cam = Camera3D.new()
	cam.name = "EjectionCamera"
	cam.far = heli_cam.far
	cam.near = 0.15
	cam.fov = 58.0
	cam.cull_mask = heli_cam.cull_mask
	add_child(cam)
	_yaw = 1.0
	_pitch = -0.10
	_dist = 12.0
	_film(0.0)
	cam.current = true
	_turned = false
	if audio and audio.has_sound("wind_loop"):
		_rush = AudioStreamPlayer.new()
		_rush.stream = audio.looped("wind_loop")
		_rush.volume_db = -60.0
		cam.add_child(_rush)
		_rush.play()
	if battle._label:
		battle._label.visible = false


func _give_view() -> void:
	if not _view:
		return
	_view = false
	controls.on_foot = false
	for id: String in _tops:
		if _tops[id]:
			controls.hidden_buttons[id] = true
		else:
			controls.hidden_buttons.erase(id)
	_tops.clear()
	for n in _hidden_ui:
		if is_instance_valid(n):
			n.visible = true
			n.set_process_input(true)
			n.set_process(true)
	_hidden_ui.clear()
	if battle._label:
		battle._label.visible = true
	heli_cam.mode = _mode as HeliCamera.Mode
	heli_cam.set_process(true)
	heli_cam.current = true
	cam.queue_free()
	cam = null
	_rush = null


## Beside and behind him; a finger on the screen turns it round him.
func _film(dt: float) -> void:
	var j := men[0]
	var d := controls.take_look_delta()
	_yaw -= d.x * 0.005
	if d != Vector2.ZERO:
		_turned = true
	if not _turned:                                 # from his side, so the canopy does not open in front of the camera
		_yaw = lerpf(_yaw, 0.6 if j.stage == "air" and j.fall.stage == ParachuteFall.OPEN and j.fall.age > 1.0 else 1.15, 1.0 - exp(-dt * 0.9))
	_pitch = clampf(_pitch - d.y * 0.005, -1.3, 0.9)
	var focus := j.seat.global_position + Vector3(0, 0.4, 0) if j.stage in ["sits", "lost", "rail", "seat"] else j.man.global_transform * Vector3(0, 1.0, 0)
	var far := 12.0
	match j.stage:
		"rail", "seat":
			far = 9.0
		"air":
			far = 7.0
			if j.fall.stage >= ParachuteFall.FILL:
				far = lerpf(7.0, 15.0, j.fall.fill)
				focus.y += 3.4 * j.fall.fill * clampf((j.fall.pos.y - _ground(j.fall.pos)) / 12.0, 0.0, 1.0)
			_heading = lerp_angle(_heading, j.fall.heading, 1.0 - exp(-dt * 1.2))
		"ground", "up", "out":
			far = 5.0
	_dist = lerpf(_dist, far, 1.0 - exp(-dt * 2.2))
	var b := Basis(Vector3.UP, _heading + _yaw) * Basis(Vector3.RIGHT, _pitch)
	var at := focus + b.z * _dist
	at.y = maxf(at.y, _ground(at) + EYE_ROOM)
	cam.global_position = at
	cam.look_at(focus, Vector3.UP)
	if _rush:                                     # the air rushing past, until he hangs in the quiet
		var wind := (j.vel - heli.fm.wind).length() if j.stage in ["seat", "air"] else 0.0
		_rush.volume_db = lerpf(_rush.volume_db, linear_to_db(clampf(wind / 90.0, 0.0001, 1.0)) - 3.0, 1.0 - exp(-dt * 5.0))


# --- a new jet -----------------------------------------------------------------------------------
func _back() -> void:
	if not _out:
		return
	_give_view()
	busy = false
	_out = false
	if heli.autopilot == _nobody_flies:
		heli.autopilot = Callable()
	for j in men:
		for n: Node in [j.seat, j.man, j.chute]:
			if n and is_instance_valid(n) and not n.is_queued_for_deletion():
				n.queue_free()
	men.clear()
	for l in _loose:
		if is_instance_valid(l["node"]):
			(l["node"] as Node).queue_free()
	_loose.clear()
	for g in _glass:
		if is_instance_valid(g):
			g.visible = true
	_glass.clear()
	heli.crew_out.clear()
	if heli.crew_seats:
		heli.crew_seats.fill(heli.def)
