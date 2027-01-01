class_name Airlift
extends Node3D
## MENU > CREW > CALL C-130: an AI Hercules comes in from the west with fresh cargo for the chosen drop zone
## and goes home again. Bundles and vehicles come down under parachutes; on the highway strip it lands, lets
## the pallets roll off while it rolls and takes off again, or makes a low pass if it brings vehicles.
## There are PLANES of them, and each is away for TURNAROUND seconds after its drop.
##
## It is a real C-130 (a `remote` Helicopter with its PlaneFlightModel), flown by _fly with the player's
## own controls: yoke, power, flaps, gear, ramp.

const PLANES := 2
const TURNAROUND := 300.0
const CHOOSE_SECONDS := 2.5          # after the last press the call goes out
const ENTRY := 6500.0                # m from the drop zone it appears, already in the air
const GONE := 7000.0                 # m from the zone it is out of the picture again
const CRUISE_KT := 170.0
const DROP_KT := 130.0
const HIGH_BUNDLE := 190.0           # m over the drop zone
const HIGH_VEHICLE := 260.0
const HIGH_TROOPS := 245.0           # 800 ft
const CLEAR := 130.0                 # m over whatever hill is ahead
const PASS := 2.6                    # m, wheels over the strip in a low pass
const STOCK := 24                    # this many vehicles, guns and pallets at most; then the oldest are fetched back
const TROOPS := 1000                 # as a manifest: a stick of paratroopers
const STICK := 16
const MOST_TROOPS := 48             # of them on the ground at a time
const FIRST_SQUAD := 20              # squad ids of the sticks
const STRIP_NAME := "AUTOBAHN STRIP"
const KT := HeliFlightModel.KT

signal dropped(manifest: int, zone: String)
signal gone(flight: Flight)


class Flight extends RefCounted:
	var heli: Helicopter
	var ops: CargoOps
	var state := "in"                 # in, drop, final, roll, off, out
	var mode := "chute"               # chute, pass, roll, para
	var para: ParaDrop                # the paratroopers it brings
	var manifest := 0
	var zone := {}
	var from := Vector3.ZERO          # the line it flies: from here ..
	var to := Vector3.ZERO            # .. to here (the zone, or the start of the strip)
	var t := 0.0
	var state_t := 0.0
	var power := 0.35
	var told := false
	var entry := ENTRY
	var hook_at := 3600.0             # m before the zone the paratroopers stand up


var heli: Helicopter                  # the player's
var battle: Battlefield
var controls: TouchControls
var drill: VehicleDrill
var audio: GameAudio
var cargo: CargoOps                   # the player's: it knows the drop zone (null: nobody calls from the menu)
var obstacles: Callable
var flights: Array[Flight] = []
var away: Array[float] = []           # seconds until each absent aircraft is ready again
var chosen := -1

var _choose_t := 0.0
var _stock: Array[VehicleBrain] = []  # everything they brought, oldest first
var _count := 0
var _label_t := 0.0


func setup(h: Helicopter, b: Battlefield, c: TouchControls, d: VehicleDrill, a: GameAudio, p_cargo: CargoOps, p_obstacles := Callable()) -> void:
	heli = h
	battle = b
	controls = c
	drill = d
	audio = a
	cargo = p_cargo
	obstacles = p_cargo.obstacles if p_cargo else p_obstacles
	if controls:
		controls.hidden_buttons.erase("airlift")
		controls.action.connect(func(id: String) -> void:
			if id == "airlift":
				choose_next())
	_label()


func ready_planes() -> int:
	return PLANES - flights.size() - away.size()


func _say(text: String, seconds: float) -> void:
	if controls:
		controls.show_message(text, seconds)


# --- the call --------------------------------------------------------------------------------------------
## The menu's button: what it brings; a moment after the last press the call goes out.
func choose_next() -> void:
	if ready_planes() <= 0:
		var wait: float = away.min() if not away.is_empty() else 0.0
		_say("NO C-130 FREE" + (": NEXT IN %s" % FuelPlan.clock(wait) if wait > 0.0 else ""), 2.5)
		return
	if cargo.zone.is_empty():
		_say("CHOOSE A DROP ZONE FIRST", 2.5)
		return
	if chosen < 0:
		ResourceLoader.load_threaded_request(AircraftDef.by_id("c130").model_path)
	chosen += 1
	if chosen == CargoOps.MANIFESTS.size():
		chosen = TROOPS
	elif chosen > TROOPS:
		chosen = -1
	_choose_t = CHOOSE_SECONDS
	_say("CALL OFF" if chosen < 0 else "C-130 WITH %s TO %s" % [describe(chosen), String(cargo.zone["name"]).to_upper()], CHOOSE_SECONDS)
	_label()


static func describe(m: int) -> String:
	return "%d PARATROOPERS" % STICK if m == TROOPS else CargoOps.describe(m)


func _label() -> void:
	if controls == null:
		return
	var text := "CALL C-130: %d READY" % ready_planes()
	if chosen >= 0:
		text = "C-130: " + ("PARATROOPERS" if chosen == TROOPS else String(CargoOps.MANIFESTS[chosen][0]))
	elif ready_planes() <= 0 and not away.is_empty():
		text = "C-130: IN " + FuelPlan.clock(away.min())
	elif ready_planes() <= 0:
		text = "C-130: ON THE WAY"
	controls.labels["airlift"] = text


## An aircraft with manifest `m` for `zone` ({name, center}). `how`, for paratroopers: entry and hook_at (m before the
## zone), dir (the way it flies over it), men (these jump), count (so many new ones), quiet.
func send(m: int, zone: Dictionary, how := {}) -> Flight:
	var f := Flight.new()
	f.entry = how.get("entry", ENTRY)
	f.hook_at = how.get("hook_at", f.hook_at)
	f.manifest = m
	f.zone = zone.duplicate()
	var c: Vector2 = zone["center"]
	var heavy := is_heavy(m)
	var dir: Vector2 = how.get("dir", Vector2(1, 0))
	if m == TROOPS:
		f.mode = "para"
	elif zone["name"] == STRIP_NAME and not GermanyLayout.strip.is_empty():
		f.mode = "pass" if heavy else "roll"
		var a: Vector2 = GermanyLayout.strip["a"]
		var b: Vector2 = GermanyLayout.strip["b"]
		var wind := Vector2(heli.fm.wind.x, heli.fm.wind.z)
		dir = (b - a).normalized()
		if wind.dot(dir) > 1.0:                 # into the wind
			var swap := a
			a = b
			b = swap
			dir = -dir
		c = a + dir * 60.0
		f.zone["center"] = a + dir * 500.0
	f.to = Vector3(c.x, 0, c.y)
	f.to.y = _ground(f.to)
	var e := c - dir * f.entry
	f.from = Vector3(e.x, 0, e.y)
	var h := Helicopter.new()
	h.remote = true
	h.def = AircraftDef.by_id("c130")
	h.name = "Hercules_%d" % _count
	get_parent().add_child(h)
	f.heli = h
	var fm := h.wings()
	fm.ground_height = heli.fm.ground_height
	fm.bed_height = heli.fm.bed_height
	fm.obstacles = heli.fm.obstacles
	fm.wind = heli.fm.wind
	h.fx.mirror = false
	var high := maxf(_over(f.from, f.to) + 60.0, f.to.y + 300.0)
	fm.start_flying(f.from + Vector3(0, high, 0), CargoOps._bearing(dir), CRUISE_KT / KT)
	h.global_transform = Transform3D(fm.basis, fm.pos)
	h.gear_target = 1.0
	h.anim.set_value(h.def.gear_clip, 1.0)
	battle.other_aircraft.append(h)
	if audio:
		audio.add_remote_aircraft(h)
	h.add_child(_tag("HERKY %d" % (_count % PLANES + 1)))
	_count += 1
	f.ops = CargoOps.new()
	f.ops.name = h.name + "_Cargo"
	get_parent().add_child(f.ops)
	f.ops.setup(h, battle, null, drill, audio, obstacles)
	f.ops.zone = f.zone
	if f.mode != "para":
		f.ops.load_stock(m, _supplies(m))
	f.ops.delivered.connect(func(v: VehicleBrain, _at: Vector3, _intact: bool) -> void:
		v.home = v.pos                        # it belongs here now
		v.home_heading = v.heading)
	if cargo:
		f.ops.delivered.connect(cargo.delivered.emit)
	if f.mode == "para":
		_embark(f, how.get("men", []), how.get("count", STICK))
	flights.append(f)
	if not how.get("quiet", false):
		_say("HERCULES INBOUND TO %s, %d SECONDS" % [String(f.zone["name"]).to_upper(), int(f.entry / (CRUISE_KT / KT))], 3.5)
	_label()
	return f


## The paratroopers in its seats: a squad of their own, which any helicopter can pick up once they are down.
func _embark(f: Flight, men: Array, fresh: int) -> void:
	var id := FIRST_SQUAD
	while battle.squads.has(id):
		id += 1
	var sq := battle.add_squad(id, f.heli, 0, fresh)
	for s: SoldierBrain in men:
		battle.squad_of[s.id] = id
		battle._seat_of.erase(s.id)
		battle._take_seat(s, sq)
	f.para = ParaDrop.new()
	f.para.name = f.heli.name + "_Para"
	get_parent().add_child(f.para)
	f.para.setup(f.heli, battle, null, audio, sq, null, obstacles)
	f.para.zone = f.zone
	f.para.all_down.connect(func() -> void:
		_say("%d PARATROOPERS DOWN%s%s" % [f.para.count, SlingOps.place_name(Vector3(f.zone["center"].x, 0, f.zone["center"].y)),
			", %d HURT" % f.para.injured if f.para.injured > 0 else ""], 4.0))


## Paratroopers it brought who are still on their feet out there.
func troops_out() -> int:
	return battle.soldiers.filter(func(s: SoldierBrain) -> bool: return int(battle.squad_of.get(s.id, 0)) >= FIRST_SQUAD and s.alive()).size()


## Vehicles come out behind their own parachute.
static func is_heavy(m: int) -> bool:
	return m < CargoOps.MANIFESTS.size() and CargoOps.MANIFESTS[m][1].any(func(part: Array) -> bool: return (SlingGear.LOADS[part[0]]["half"] as Vector2).y > 1.0)


static func _tag(text: String) -> Label3D:
	var tag := Label3D.new()
	tag.name = "Callsign"
	tag.text = text
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.fixed_size = true
	tag.pixel_size = 0.0011
	tag.font_size = 26
	tag.outline_size = 8
	tag.no_depth_test = true
	tag.modulate = Color(0.55, 1.0, 0.6)
	tag.position = Vector3(0, 9.0, 0)
	return tag


## What manifest `m` takes: new from the depot, or once there are STOCK of them the oldest fetched back.
func _supplies(m: int) -> Array[VehicleBrain]:
	var out: Array[VehicleBrain] = []
	for part: Array in CargoOps.MANIFESTS[m][1]:
		for i in int(part[1]):
			var v: VehicleBrain = null
			for old in _stock:
				if old.kind == part[0] and old not in out and (old.home == Vector3.INF or (not old.slung and _stock.size() >= STOCK)):
					v = old
					break
			if v == null:
				v = VehicleBrain.new(battle.motor_pool.vehicles.size(), SoldierBrain.FRIENDLY, part[0], heli.fm.pos - Vector3(0, 500, 0), 0.0)
				v.drill = true
				battle.motor_pool._add(v)
			_stock.erase(v)
			_stock.append(v)
			out.append(v)
	return out


func _ground(p: Vector3) -> float:
	return float(heli.fm.ground_height.call(p))


## The highest ground between two points.
func _over(a: Vector3, b: Vector3) -> float:
	var top := -INF
	for i in 17:
		top = maxf(top, _ground(a.lerp(b, i / 16.0)))
	return top


# --- every step ---------------------------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if battle and not get_tree().paused:
		step(dt)


func step(dt: float) -> void:
	if _choose_t > 0.0:
		_choose_t -= dt
		if _choose_t <= 0.0 and chosen >= 0:
			var m := chosen
			chosen = -1
			if m == TROOPS and troops_out() + STICK > MOST_TROOPS:
				_say("NO MORE PARATROOPERS: %d ARE OUT THERE" % troops_out(), 3.0)
			elif not cargo.zone.is_empty() and ready_planes() > 0:
				send(m, cargo.zone)
	for i in range(away.size() - 1, -1, -1):
		away[i] -= dt
		if away[i] <= 0.0:
			away.remove_at(i)
			_say("A C-130 IS READY AGAIN", 2.5)
	_label_t -= dt
	if _label_t <= 0.0:
		_label_t = 0.5
		_label()
	for k in range(flights.size() - 1, -1, -1):
		var f := flights[k]
		_fly(f, dt)
		var fm := f.heli.wings()
		fm.mass = f.heli.fuel_mass()
		fm.step(dt)
		f.heli.global_transform = Transform3D(fm.basis, fm.pos)
		if _over_now(f):
			flights.remove_at(k)
			_finish(f)


## Out of sight with everything it dropped on the ground, or wrecked for a while.
func _over_now(f: Flight) -> bool:
	if f.heli.fm.crashed:
		return f.state_t > 60.0
	if f.para and not f.para.out.is_empty():
		return false
	if f.state != "out" or f.ops.out.any(func(c: Dictionary) -> bool: return (c["v"] as VehicleBrain).slung):
		return false
	return Vector2(f.heli.fm.pos.x - f.to.x, f.heli.fm.pos.z - f.to.z).length() > GONE


func _finish(f: Flight) -> void:
	battle.other_aircraft.erase(f.heli)
	# what never left the hold waits for the next flight
	for c in f.ops.hold:
		var v: VehicleBrain = c["v"]
		v.home = Vector3.INF                  # (still `slung`: nobody else touches it)
		v.pos = Vector3(0, -500, 0)
		(battle.motor_pool.views[v.id] as Node3D).visible = false
	if f.para:
		var sq := f.para.sq
		for s in battle.soldiers:
			if battle._in_squad(s, sq) and s.state == SoldierBrain.State.RIDING:
				s.jump = null
				battle.dismiss(s)                 # he never got out
		sq.heli = heli
		sq.para = null
		f.para.queue_free()
	f.ops.queue_free()
	f.heli.queue_free()
	away.append(TURNAROUND)
	gone.emit(f)
	_label()


# --- the pilot ---------------------------------------------------------------------------------------------
func _go(f: Flight, state: String) -> void:
	f.state = state
	f.state_t = 0.0


func _fly(f: Flight, dt: float) -> void:
	var fm := f.heli.wings()
	f.t += dt
	f.state_t += dt
	if fm.crashed:
		if f.state != "wreck":
			_go(f, "wreck")
			_say("THE HERCULES IS DOWN", 4.0)
		return
	var line := Vector3(f.to.x - f.from.x, 0, f.to.z - f.from.z).normalized()
	var left := (f.to - fm.pos).dot(line)                 # m still to go
	var off := line.cross(fm.pos - f.to).y                 # m left of the line +
	var hdg := rad_to_deg(atan2(line.x, -line.z))
	match f.state:
		"in":
			_in(f, fm, hdg, left, off)
		"drop":
			_drop(f, fm, hdg, off)
		"jump":
			_jump(f, fm, hdg, off)
		"final":
			_final(f, fm, hdg, left, off, dt)
		"pass":
			_pass(f, fm, hdg, off)
		"roll":
			_roll(f, fm, hdg, off, -left)
		"off":
			_off(f, fm, hdg, off)
		"out":
			# left turn home to the west, climbing
			f.heli.gear_target = 1.0
			f.heli.set_ramp(false)
			fm.flap_target = 0.0
			_steer(fm, 270.0, 0.0)
			_level(f, fm, _clear_of_hills(fm, f.to.y + 420.0), CRUISE_KT)


func _in(f: Flight, fm: PlaneFlightModel, hdg: float, left: float, off: float) -> void:
	var near := left < 3600.0
	var high := f.to.y + (HIGH_VEHICLE if is_heavy(f.manifest) else HIGH_BUNDLE)
	fm.flap_target = 0.5 if near else 0.0
	_steer(fm, hdg, off)
	if f.mode == "para":
		high = f.to.y + HIGH_TROOPS
	elif f.mode != "chute":
		_level(f, fm, _clear_of_hills(fm, f.to.y + 190.0), DROP_KT if near else CRUISE_KT)
		if left < 3000.0:
			_go(f, "final")
		return
	_level(f, fm, _clear_of_hills(fm, high), DROP_KT if near else CRUISE_KT)
	if f.para:
		if left < f.hook_at and f.para.phase == "" and not f.para.men.is_empty():
			f.para.hook_up()
	elif near:
		f.heli.set_ramp(true)
	if left < 1800.0:
		_go(f, "jump" if f.para else "drop")


## Straight and level over the zone; the green light at the moment that puts the middle load on the smoke.
func _drop(f: Flight, fm: PlaneFlightModel, hdg: float, off: float) -> void:
	_steer(fm, hdg, off)
	_level(f, fm, _clear_of_hills(fm, f.to.y + (HIGH_VEHICLE if is_heavy(f.manifest) else HIGH_BUNDLE)), DROP_KT)
	if not f.told:
		if f.ops.to_go(f.ops._where()).x < 0.1:
			f.ops.press()
			if f.ops.dropping:
				_green(f)
			elif f.ops.to_go(f.ops._where()).x < -8.0:
				_say("HERCULES: NO DROP, " + f.ops.problem(), 3.0)
				_go(f, "out")
	elif f.ops.hold.is_empty() and f.state_t > 2.0:
		_go(f, "out")
	elif not f.ops.dropping:
		f.ops.press()
		if f.state_t > 60.0:
			_go(f, "out")


## The same with paratroopers: the green light so that the middle of the stick comes down on the smoke.
func _jump(f: Flight, fm: PlaneFlightModel, hdg: float, off: float) -> void:
	_steer(fm, hdg, off)
	_level(f, fm, _clear_of_hills(fm, f.to.y + HIGH_TROOPS), DROP_KT)
	var p := f.para
	if p.men.is_empty():
		if f.state_t > 2.0:
			_go(f, "out")
		return
	if p.phase != "ready" or p.to_go(p.where()).x > 0.1:
		if f.state_t > 90.0:
			_go(f, "out")
		return
	if p.problem() != "":
		if p.to_go(p.where()).x < -8.0 and not f.told:
			_say("HERCULES: NO JUMP, " + p.problem(), 3.0)
			_go(f, "out")
		return
	p.green()
	if not f.told:
		_green(f)


func _green(f: Flight) -> void:
	f.told = true
	_say("HERCULES: GREEN LIGHT", 2.5)
	dropped.emit(f.manifest, f.zone["name"])


## Down a three degree path to the start of the strip, and the flare.
func _final(f: Flight, fm: PlaneFlightModel, hdg: float, left: float, off: float, _dt: float) -> void:
	var land := f.mode == "roll"
	f.heli.gear_target = 0.0
	fm.flap_target = 1.0 if land and left < 2400.0 else 0.5
	f.heli.set_ramp(true)
	var h := fm.pos.y - _ground(fm.pos)
	if fm.on_ground:
		fm.cyclic = Vector2.ZERO
		_go(f, "roll" if land else "off")
		return
	if not land and h < 9.0 and left < 200.0:
		_go(f, "pass")
		return
	var kt := 105.0 if land else 125.0
	var down := deg_to_rad(3.0)
	var high := fm.pos.y - (f.to.y + 3.0 + maxf(left, 0.0) * tan(down))
	var path := -down - clampf(high * 0.0025, -0.05, 0.05)
	if h < 7.0:
		path = -0.030
	fm.cyclic.y = clampf(-path / deg_to_rad(fm.climb_angle), -1.0, 1.0)
	_steer(fm, hdg, off)
	if h < 5.0:
		fm.cyclic.x = 0.0
		fm.collective = 0.05 if land else fm.collective
	else:
		_throttle(f, fm, kt)


## A few metres over the concrete while the parachutes pull the loads out.
func _pass(f: Flight, fm: PlaneFlightModel, hdg: float, off: float) -> void:
	var h := fm.pos.y - _ground(fm.pos)
	_steer(fm, hdg, off)
	fm.cyclic.x = clampf(fm.cyclic.x, -0.12, 0.12)
	fm.cyclic.y = clampf((h - PASS) * 0.10 + fm.vel.y * 0.08, -1.0, 1.0)
	_throttle(f, fm, 125.0)
	if not f.told and h < 4.5 and f.state_t > 0.5:
		f.ops.press()
		if f.ops.dropping:
			_green(f)
	if (f.told and f.ops.hold.is_empty()) or f.state_t > 14.0:
		_go(f, "off")


## Brake to a fast taxi, the pallets off one after the other, and away again.
func _roll(f: Flight, fm: PlaneFlightModel, hdg: float, off: float, along: float) -> void:
	_nose_wheel(fm, hdg, off)
	fm.flap_target = 0.5
	var v := fm.vel.length()
	if f.ops.hold.is_empty() or along > 950.0:
		if f.state_t > 3.0:
			_go(f, "off")
		return
	fm.collective = 0.0 if v > 11.0 else (0.22 if v < 8.0 else 0.06)
	if v < 14.0 and not f.ops.dropping:
		f.ops.press()
		if f.ops.dropping and not f.told:
			_green(f)


## Take off, or climb away from the low pass.
func _off(f: Flight, fm: PlaneFlightModel, hdg: float, off: float) -> void:
	fm.collective = 1.0
	fm.flap_target = 0.5
	if fm.on_ground:
		_nose_wheel(fm, hdg, off)
		fm.cyclic.y = -0.8 if fm.airspeed_kt() > fm.rotate_speed() * KT else 0.0
		return
	fm.pedals = 0.0
	_steer(fm, hdg, off)
	fm.cyclic.y = -0.6
	if fm.pos.y - _ground(fm.pos) > 90.0:
		_go(f, "out")


# --- hands ---------------------------------------------------------------------------------------------------
## Along `hdg`, back onto the line if `off` it (m, + to its left).
func _steer(fm: PlaneFlightModel, hdg: float, off: float) -> void:
	var drift := rad_to_deg(atan2(fm.vel.x, -fm.vel.z))                 # its track, not its nose: the wind
	var err := wrapf(hdg - drift + clampf(off * 0.12, -25.0, 25.0), -180.0, 180.0)
	fm.cyclic.x = clampf(err * 0.05, -0.8, 0.8)


## Hold `y` and `kt`.
func _level(f: Flight, fm: PlaneFlightModel, y: float, kt: float) -> void:
	var path := clampf((y - fm.pos.y) * 0.004 - fm.vel.y * 0.004, -0.10, 0.12)
	fm.cyclic.y = clampf(-path / deg_to_rad(fm.climb_angle), -1.0, 1.0)
	_throttle(f, fm, kt)


func _throttle(f: Flight, fm: PlaneFlightModel, kt: float) -> void:
	var err := kt - fm.airspeed_kt()
	f.power = clampf(f.power + err * 0.00015, 0.08, 0.8)
	fm.collective = clampf(f.power + err * 0.02, 0.05, 1.0)


func _nose_wheel(fm: PlaneFlightModel, hdg: float, off: float) -> void:
	var err := wrapf(hdg - fm.heading_deg() + clampf(off * 0.8, -8.0, 8.0), -180.0, 180.0)
	fm.pedals = clampf(err * 0.02, -0.25, 0.25)


## `y`, or more if a hill comes up.
func _clear_of_hills(fm: PlaneFlightModel, y: float) -> float:
	for t: float in [0.0, 5.0, 10.0, 16.0, 24.0]:
		y = maxf(y, _ground(fm.pos + Vector3(fm.vel.x, 0, fm.vel.z) * t) + CLEAR)
	return y
