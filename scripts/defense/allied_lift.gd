class_name AlliedLift
extends Node3D
## NATO's transport helicopters in the Defense mode: two Black Hawks and a CH-53G, flown by the computer. The map
## sends them (DefenseMap): one picks up what was ordered behind Sickels, flies it to the position low over the
## hills, lands or sets its sling load down, and is ready again once it is home. They can be shot down; a new one
## comes after a while. Kinematic flying (WingmanPilot), like the wingmen and the Mi-6.

const FLEET := [["uh60", "DUSTOFF 11"], ["uh60", "DUSTOFF 12"], ["ch53", "HEAVY 21"]]
const START := Vector3(-1900, 0, 700)        # where they load, west of the airfield
const CRUISE_AGL := 55.0
const LANDING_FROM := 420.0          # m from the place the approach begins
const UNLOAD := 7.0
const LOADING := 25.0                # s on the ground at home before the next flight
const REPLACE := 240.0
const HOMEWARD := 160.0              # m/s of the way home nobody sees
const GONE := 2600.0                 # m from its last place, and from the player, it is out of the picture
const SLUNG := {"gun": "m102", "vulcan": "m167"}
const PENDANT := 2.5                 # m of cable over the ring of the sling

signal delivered(what: String, post: DefensePost, at: Vector3)
signal lost(callsign: String)


class Flight extends RefCounted:
	var craft: Array                  # its row of FLEET
	var heli: Helicopter
	var pilot := WingmanPilot.new()
	var what := ""
	var post: DefensePost
	var to := Vector3.ZERO
	var state := "in"                 # in, land, out, home, falling, wreck
	var t := 0.0
	var gun: VehicleBrain             # on the hook
	var gear: SlingGear


var heli: Helicopter                  # the player's
var battle: Battlefield
var controls: TouchControls
var audio: GameAudio
var defence: AirDefense               # the enemy's, which may shoot at them
var ground: Callable
var flights: Array[Flight] = []
var away := {}                        # row of FLEET -> seconds until it is ready again
var spare: Callable                   # (kind) -> VehicleBrain, for the guns they bring


func setup(h: Helicopter, b: Battlefield, c: TouchControls, a: GameAudio, d: AirDefense) -> void:
	heli = h
	battle = b
	controls = c
	audio = a
	defence = d
	ground = h.fm.ground_height


func free_craft(what: String) -> int:
	for k: String in DefensePlan.ORDERS[what]["by"]:
		for i in FLEET.size():
			if FLEET[i][0] == k and _is_ready(i):
				return i
	return -1


func _is_ready(i: int) -> bool:
	return not away.has(i) and not flights.any(func(f: Flight) -> bool: return f.craft == FLEET[i])


func ready_count() -> int:
	var n := 0
	for i in FLEET.size():
		n += int(_is_ready(i))
	return n


## Seconds until the next one is free, or -1: it is still flying.
func next_ready() -> float:
	return away.values().min() if not away.is_empty() else -1.0


## Seconds a flight to `post` takes.
static func flight_time(post: DefensePost) -> float:
	return Vector2(post.center.x - START.x, post.center.z - START.z).length() / 70.0 + 25.0


## Off with `what` (DefensePlan.ORDERS) to `post`. False when none of them is free.
func send(what: String, post: DefensePost) -> bool:
	var i := free_craft(what)
	if i < 0:
		return false
	var f := Flight.new()
	f.craft = FLEET[i]
	f.what = what
	f.post = post
	f.to = post.spot(DefensePost.LANDING + Vector2((flights.size() % 3 - 1) * 24.0, 0))
	if SLUNG.has(what):
		f.to = post.free_spot(SLUNG[what])
	var h := Helicopter.new()
	h.remote = true
	h.def = AircraftDef.by_id(f.craft[0])
	h.name = "Lift_%s" % String(f.craft[1]).replace(" ", "_")
	var from := START + Vector3(0, 0, i * 60.0)
	from.y = float(ground.call(from)) + 70.0
	h.spawn = from
	get_parent().add_child(h)
	h.fm.ground_height = ground
	h.fx.mirror = false
	h.remote_round.connect(func(lf: Vector3, ld: Vector3, dmg: float, rid: String, speed: float) -> void:
		h.damage.apply_round(lf, ld, dmg, INF, rid, speed))
	f.heli = h
	f.pilot.configure(h.def.flight)
	f.pilot.max_speed = 76.0
	var d := Vector3(f.to.x - from.x, 0, f.to.z - from.z).normalized()
	f.pilot.reset(from, atan2(-d.x, -d.z))
	f.pilot.on_ground = false
	f.pilot.engine_on = true
	f.pilot.rpm = 1.0
	f.pilot.vel = d * 40.0
	f.pilot.land_face = post.toward
	var tag := Airlift._tag(f.craft[1])
	tag.position.y = 6.0
	h.add_child(tag)
	battle.other_aircraft.append(h)
	if audio:
		audio.add_remote_aircraft(h)
	if SLUNG.has(what):
		f.gun = spare.call(SLUNG[what])
		f.gun.slung = true
		(battle.motor_pool.views[f.gun.id] as Node3D).visible = true
		SlingGear.fold(battle.motor_pool.views[f.gun.id], f.gun.kind, true)
		f.gear = SlingGear.new()
		add_child(f.gear)
	flights.append(f)
	post.coming += 1
	_apply(f)
	_say("%s: %s FOR %s, %s" % [f.craft[1], DefensePlan.ORDERS[what]["name"], post.name, MenuCanvas.clock(flight_time(post))], 3.0)
	return true


func _say(text: String, seconds: float) -> void:
	if controls:
		controls.show_message(text, seconds)


func _physics_process(dt: float) -> void:
	if battle == null:
		return
	for i: int in away.keys():
		away[i] = float(away[i]) - dt
		if float(away[i]) <= 0.0:
			away.erase(i)
	for k in range(flights.size() - 1, -1, -1):
		var f := flights[k]
		f.t += dt
		_fly(f, dt)
		_apply(f)
		if f.state == "gone":
			flights.remove_at(k)
			_finish(f)


func _go(f: Flight, state: String) -> void:
	f.state = state
	f.t = 0.0


static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


func _fly(f: Flight, dt: float) -> void:
	var p := f.pilot
	p.missile = f.heli.break_from()
	if f.state != "falling" and f.state != "wreck":
		var d := f.heli.damage
		if p.engine_on:
			d.update(dt, f.heli.fm)
		d.pop_events()
		if not d.can_fly() or d.seized or d.tail_separated or d.integrity() < 0.25:
			_shot_down(f)
	match f.state:
		"in":
			if f.post.lost:                      # too late: back with it
				_say("%s: %s IS LOST, COMING HOME" % [f.craft[1], f.post.name], 3.5)
				_drop_job(f)
				_go(f, "home")
				return
			_cruise(f, dt, f.to)
			if _flat(p.pos, f.to) < LANDING_FROM:
				_go(f, "land")
		"land":
			if f.gun:
				if p.hover_at(dt, f.to, ground, _hang(f) - 0.4, CRUISE_AGL) or (f.t > 60.0 and _flat(p.pos, f.to) < 12.0):
					_unload(f)
			elif p.land(dt, f.to, ground, CRUISE_AGL):
				f.heli.set_cabin_doors(true)
				f.heli.set_ramp(true)
				_go(f, "out")
		"out":
			p.park(dt, ground, true)
			if f.t > UNLOAD and f.what != "":
				_unload(f)
			elif f.what == "" and f.t > 5.0:
				f.heli.set_cabin_doors(false)
				f.heli.set_ramp(false)
				_go(f, "home")
		"home":
			_cruise(f, dt, START)
			if _flat(p.pos, START) < 200.0 or (_flat(p.pos, f.to) > GONE and _flat(p.pos, heli.fm.pos) > GONE):
				_go(f, "gone")
		"falling":
			if p.fall(dt, ground):
				_go(f, "wreck")
				battle.blast_at(p.pos + Vector3(0, 1, 0), 6.0, 120.0, p.pos, "crash")
		"wreck":
			if f.t > 45.0:
				_go(f, "gone")


## How far under the aircraft the load's wheels are.
static func _hang(f: Flight) -> float:
	return PENDANT + float(SlingGear.LOADS[f.gun.kind]["apex"]) - f.heli.def.hook.y


func _cruise(f: Flight, dt: float, to: Vector3) -> void:
	var p := f.pilot
	var way := Vector3(to.x - p.pos.x, 0, to.z - p.pos.z).normalized()
	var want := way * (56.0 if f.gun else p.max_speed)
	want.y = clampf((float(ground.call(p.pos)) + CRUISE_AGL - p.pos.y) * 0.3, -p.sink, p.climb)
	p.steer(dt, want, ground)


func _unload(f: Flight) -> void:
	var what := f.what
	var at := f.to
	if f.gun:
		var v := f.gun
		v.slung = false
		v.pos = f.to
		v.heading = f.post.yaw()
		SlingGear.fold(battle.motor_pool.views[v.id], v.kind, false)
		battle.motor_pool.moved(v)
		f.post.man_gun(v)
		f.gun = null
		f.gear.queue_free()
		f.gear = null
		_go(f, "home")
	else:
		at = f.pilot.pos + f.post.toward * 4.0
		_go(f, "out")
	f.what = ""
	f.post.coming -= 1
	delivered.emit(what, f.post, at)


func _drop_job(f: Flight) -> void:
	if f.what != "":
		f.post.coming -= 1
		f.what = ""
	if f.gun:
		battle.motor_pool.put_away(f.gun)
		f.gun = null
		f.gear.queue_free()
		f.gear = null


func _shot_down(f: Flight) -> void:
	_say("%s IS GOING DOWN" % f.craft[1], 4.0)
	_drop_job(f)
	_go(f, "falling")
	lost.emit(f.craft[1])


func _finish(f: Flight) -> void:
	battle.other_aircraft.erase(f.heli)
	var i := FLEET.find(f.craft)
	# (out of sight it does not fly on: the rest of its way home is only counted, and counted short)
	away[i] = REPLACE if f.pilot.crashed else LOADING + _flat(f.pilot.pos, START) / HOMEWARD
	f.heli.queue_free()


func _apply(f: Flight) -> void:
	var p := f.pilot
	var fm := f.heli.fm
	fm.pos = p.pos
	fm.basis = p.basis()
	fm.vel = p.vel
	fm.rpm = p.rpm
	fm.engine_on = p.engine_on
	fm.on_ground = p.on_ground
	fm.crashed = p.crashed
	fm.collective = p.collective
	fm.cyclic = p.cyclic
	fm.pedals = p.pedals
	f.heli.global_transform = Transform3D(fm.basis, fm.pos)
	if f.gun:
		var spec: Dictionary = SlingGear.LOADS[f.gun.kind]
		var hook := f.heli.global_transform * f.heli.def.hook
		var xf := Transform3D(Basis(Vector3.UP, p.yaw), hook - Vector3(0, PENDANT + float(spec["apex"]), 0))
		xf.origin -= xf.basis * Vector3(0, 0, (spec["cg"] as Vector3).z)
		f.gun.pos = xf.origin
		f.gun.heading = p.yaw
		(battle.motor_pool.views[f.gun.id] as VehicleView).hang(xf)
		f.gear.lay(f.gun.kind, xf, hook, PENDANT)
