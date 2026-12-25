class_name CargoOps
extends Node3D
## Cargo in the hold of the C-130H: MENU > CREW > CARGO at the base picks what goes in, and the DROP button
## gets it out, in the way that fits what the aeroplane is doing:
##   in the air above 300 ft (500 ft for vehicles)  down under parachutes, 100-150 kt
##   a few metres over the ground                   a low pass: a parachute pulls each load out and it slides
##   rolling or standing on the ground              off the ramp behind you, one after the other
## MENU > CREW > DROP ZONE marks a landing zone with yellow smoke and counts down to the drop.
##
## The cargo is the same vehicles, guns, ammunition and fuel the helicopters carry (SlingGear.LOADS).
## CargoLoad is the physics, CargoRig the pallet and parachutes you see. An AI Hercules (Airlift) has one of
## these too, without `controls`: its crew loads with load_stock and drops with press().

## What fits in the hold together: [kind, how many], loaded front to back.
const MANIFESTS := [
	["AMMUNITION", [["stores", 6]]],
	["FUEL", [["bladder", 4]]],
	["AMMO + FUEL", [["stores", 3], ["bladder", 3]]],
	["2 HUMVEES", [["humvee", 2]]],
	["GUN + AMMO", [["m102", 1], ["stores", 4]]],
	["VULCAN + FUEL", [["m167", 1], ["bladder", 3]]],
	["M198 GUN", [["m198", 1]]],
]
const HOLD_FRONT := -7.2             # m: from here to HOLD_BACK the loads stand
const HOLD_BACK := 4.9
const GAP := 0.25
const RAMP_LENGTH := 3.65
const RAMP_UP := deg_to_rad(23.0)    # the closed ramp's slope
const CHUTE_BUNDLE := 90.0           # m over the ground: lowest height for a parachute drop
const CHUTE_VEHICLE := 150.0
const SKIM := 6.0                    # m: under this a low pass
const SLOW := 95.0                   # kt, slowest and fastest for a drop
const FAST := 155.0
const TAXI := 60.0                   # kt on the ground
const SPACING := 0.45                # s between two loads
const LOAD_SECONDS := 2.2
const CHOOSE_SECONDS := 1.8          # after the last press of the menu button the loading starts
const BASE_RANGE := 450.0
const SOFT := 9.5                    # m/s a load on its pallet takes; HARD wrecks it
const HARD := 16.0
const SMOKE_RANGE := 4000.0
const VIEW_RANGE := 70.0             # m: closer than this the cargo in a shut hold is drawn

## `kind` stands on the ground again at `at`; `intact` unless it broke.
signal delivered(v: VehicleBrain, at: Vector3, intact: bool)

var heli: Helicopter
var battle: Battlefield
var pool: MotorPool
var controls: TouchControls
var drill: VehicleDrill
var audio: GameAudio
var ground: Callable
var obstacles: Callable

var chosen := -1                     # index in MANIFESTS, -1: none
var hold: Array[Dictionary] = []     # front to back: {v, load, rig, slot, in_t}
var out: Array[Dictionary] = []      # left the aircraft: the same
var dropping := false
var zone := {}                       # the drop zone: {name, center}
var landed: Array[float] = []        # this drop's misses from the zone, m

var _to_load: Array[VehicleBrain] = []
var _front := HOLD_FRONT             # where the first of them begins
var _choose_t := 0.0
var _load_t := 0.0
var _gap_t := 0.0
var _was := Vector3.ZERO             # the aircraft's speed a step ago
var _smoke_t := 0.0
var _mark: MeshInstance3D
var _aim := Vector3.INF              # where the next load would come down
var _aim_t := 0.0
var _dropped := 0
var _broke := 0
var _tracks := {}                    # vehicle id -> [[time, frame, in hold, pull, fill, tug, fallen], ...]
var _rigs := {}                      # vehicle id -> CargoRig


func setup(h: Helicopter, b: Battlefield, c: TouchControls, d: VehicleDrill, a: GameAudio, p_obstacles := Callable()) -> void:
	heli = h
	battle = b
	pool = b.motor_pool
	controls = c
	drill = d
	audio = a
	obstacles = p_obstacles
	ground = func(p: Vector3) -> float: return float(heli.fm.bed_height.call(p) if heli.fm.bed_height.is_valid() else heli.fm.ground_height.call(p))
	_mark = _ring()
	add_child(_mark)
	_was = heli.fm.vel
	heli.was_reset.connect(_empty)
	heli.aircraft_changed.connect(_on_aircraft)
	if controls == null:
		return
	controls.action.connect(func(id: String) -> void:
		if id == "cargo":
			choose_next()
		elif id == "dropzone":
			next_zone()
		elif id == "cargo_drop":
			press())
	_on_aircraft()


func _ring() -> MeshInstance3D:
	var t := TorusMesh.new()
	t.inner_radius = 10.5
	t.outer_radius = 12.0
	t.rings = 40
	t.ring_segments = 4
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(1.0, 0.6, 0.1)
	m.no_depth_test = true
	t.material = m
	var i := MeshInstance3D.new()
	i.mesh = t
	i.top_level = true
	i.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	i.visible = false
	return i


func _say(text: String, seconds: float) -> void:
	if controls:
		controls.show_message(text, seconds)


func fitted() -> bool:
	return heli.def.plane and heli.def.ramp_level > 0.0


func _on_aircraft() -> void:
	_empty()
	if controls == null:
		return
	if fitted():
		controls.hidden_buttons.erase("cargo")
	else:
		controls.hidden_buttons["cargo"] = true
	controls.hidden_buttons.erase("dropzone")      # an AI Hercules drops there too (Airlift)
	_labels()


## Back at the base, or another aircraft: what was still aboard or in the air goes back to its place.
func _empty() -> void:
	for c: Dictionary in hold + out:
		if c["load"].state != CargoLoad.DOWN:
			_send_home(c["v"])
	hold.clear()
	out.clear()
	_to_load.clear()
	for id: int in _rigs:
		(_rigs[id] as Node).queue_free()
	_rigs.clear()
	_tracks.clear()
	dropping = false
	chosen = -1
	_choose_t = 0.0
	_weigh()
	_labels()


func _send_home(v: VehicleBrain) -> void:
	v.slung = false
	(pool.views[v.id] as Node3D).visible = true
	pool.restore(v)
	SlingGear.fold(pool.views[v.id], v.kind, false)
	v.pos = v.home
	v.heading = v.home_heading
	if _rigs.has(v.id):
		(_rigs[v.id] as Node).queue_free()
		_rigs.erase(v.id)
	_tracks.erase(v.id)
	pool.moved(v)


# --- loading ----------------------------------------------------------------------------------------
func at_base() -> bool:
	var p := Vector2(heli.fm.pos.x, heli.fm.pos.z)
	return heli.fm.on_ground and heli.fm.vel.length() < 0.5 \
		and (p.distance_to(MapLayout.FOB) < BASE_RANGE or (MapLayout.germany() and GermanyLayout.on_runway(p)))


## The menu's button: the next kind of load, and none after the last.
func choose_next() -> void:
	if not at_base():
		_say("STOP AT THE BASE TO LOAD CARGO", 2.5)
		return
	if dropping:
		return
	var why := troops_in_the_way()
	if why != "":
		_say(why, 3.0)
		return
	chosen += 1
	while chosen < MANIFESTS.size() and not _any_of(chosen):
		chosen += 1
	if chosen >= MANIFESTS.size():
		chosen = -1
	_choose_t = CHOOSE_SECONDS
	_say("CARGO: " + (describe(chosen) if chosen >= 0 else "NONE"), 2.0)
	_labels()


## Whether anything of manifest `m` is here to be loaded, or already in the hold.
func _any_of(m: int) -> bool:
	for part: Array in MANIFESTS[m][1]:
		if not _free(part[0], 1).is_empty() or hold.any(func(c: Dictionary) -> bool: return (c["v"] as VehicleBrain).kind == part[0]):
			return true
	return false


func troops_in_the_way() -> String:
	var sq := battle.local_squad()
	if sq and (battle.fit_aboard(sq) > 0 or sq.boarding):
		return "LET THE TROOPS OUT FIRST: CARGO NEEDS THE WHOLE HOLD"
	return ""


static func describe(m: int) -> String:
	return "%s %.1f T" % [MANIFESTS[m][0], kg_of(m) / 1000.0]


static func kg_of(m: int) -> float:
	var kg := 0.0
	for part: Array in MANIFESTS[m][1]:
		kg += float(SlingGear.LOADS[part[0]]["kg"]) * int(part[1])
	return kg


## Put manifest `m` aboard now, without the loading time (tests, pictures, an AI crew).
func load_now(m: int) -> void:
	chosen = m
	_start_loading()
	while not _to_load.is_empty():
		_take_in(_to_load.pop_front())
	for c in hold:
		c["in_t"] = 1.0
	_labels()


## The crew of an AI aircraft: these go aboard now.
func load_stock(m: int, stock: Array[VehicleBrain]) -> void:
	chosen = m
	_to_load.assign(stock)
	_center()
	while not _to_load.is_empty():
		_take_in(_to_load.pop_front())
	for c in hold:
		c["in_t"] = 1.0


## The weight goes in the middle of the hold.
func _center() -> void:
	var length := -GAP
	for v in _to_load:
		length += 2.0 * (SlingGear.LOADS[v.kind]["half"] as Vector2).y + GAP
	_front = (HOLD_FRONT + HOLD_BACK - length) * 0.5


func _start_loading() -> void:
	for c in hold:
		_send_home(c["v"])
	hold.clear()
	_to_load.clear()
	_weigh()
	if chosen < 0:
		return
	var short := false
	for part: Array in MANIFESTS[chosen][1]:
		var free := _free(part[0], int(part[1]))
		short = short or free.size() < int(part[1])
		_to_load.append_array(free)
	if _to_load.is_empty():
		_say("NOTHING LEFT TO LOAD", 2.5)
		chosen = -1
		return
	_center()
	heli.set_ramp(true)
	_say("LOADING %s%s" % [MANIFESTS[chosen][0], ": NOT ALL OF IT IS HERE" if short else ""], 2.5)


## `n` of this kind: those standing at their place first, then those delivered or broken.
func _free(kind: String, n: int) -> Array[VehicleBrain]:
	var here: Array[VehicleBrain] = []
	var away: Array[VehicleBrain] = []
	for v in pool.vehicles:
		if v.kind != kind or v.team != SoldierBrain.FRIENDLY or v.slung or not v.occupants().is_empty() \
				or v in _to_load or (drill and drill.busy(v)):
			continue
		if v.pos.distance_to(v.home) < 6.0 and not v.destroyed and Vector2(v.pos.x, v.pos.z).distance_to(MapLayout.FOB) < BASE_RANGE:
			here.append(v)
		elif Vector2(v.home.x - MapLayout.FOB.x, v.home.z - MapLayout.FOB.y).length() < BASE_RANGE:      # not what an AI aircraft brought elsewhere
			away.append(v)
	here.append_array(away)
	return here.slice(0, n)


func _take_in(v: VehicleBrain) -> void:
	for k in range(out.size() - 1, -1, -1):
		if out[k]["v"] == v:
			out.remove_at(k)
	if v.destroyed or (controls and v.pos.distance_to(v.home) >= 6.0):
		_send_home(v)
	var spec: Dictionary = SlingGear.LOADS[v.kind]
	var l := CargoLoad.new()
	l.setup(spec, false)
	var slot := _front + l.half.y
	if not hold.is_empty():
		var before: Dictionary = hold[-1]
		slot = float(before["slot"]) + (before["load"] as CargoLoad).half.y + GAP + l.half.y
	v.slung = true
	SlingGear.fold(pool.views[v.id], v.kind, true)
	if not _rigs.has(v.id):
		var rig := CargoRig.new(v.kind)
		_rigs[v.id] = rig
		add_child(rig)
	hold.append({"v": v, "load": l, "rig": _rigs[v.id], "slot": slot, "in_t": 0.0})
	l.z = slot
	_weigh()


func _loading(dt: float) -> void:
	if _choose_t > 0.0:
		_choose_t -= dt
		if _choose_t <= 0.0:
			if at_base() and troops_in_the_way() == "":
				_start_loading()
			else:
				chosen = -1
				_labels()
		return
	if _to_load.is_empty() and not hold.any(func(c: Dictionary) -> bool: return c["in_t"] < 1.0):
		return
	if not at_base():
		# off before the last pallet was in: it stays behind
		_to_load.clear()
		for c in hold:
			c["in_t"] = 1.0
		_labels()
		return
	if heli.ramp_open() < 0.95:
		return
	_load_t -= dt
	if _load_t <= 0.0 and not _to_load.is_empty():
		_load_t = LOAD_SECONDS
		_take_in(_to_load.pop_front())
		_sound("a10_clunk", 0.8, heli.fm.pos)
	for c in hold:
		c["in_t"] = minf(float(c["in_t"]) + dt / LOAD_SECONDS, 1.0)
	if _to_load.is_empty() and hold[-1]["in_t"] >= 1.0:
		_say("%d %s ABOARD, %.1f T: CLOSE THE RAMP" % [hold.size(), "LOAD" if hold.size() == 1 else "LOADS", heli.cargo_kg / 1000.0], 3.5)


## The hold's weight on the wings, the seats folded away, and no room for troops.
func _weigh() -> void:
	var kg := 0.0
	for c in hold:
		kg += (c["load"] as CargoLoad).kg
	heli.cargo_kg = kg
	heli.hold_full = not hold.is_empty() or not _to_load.is_empty()
	_fold_seats(heli, heli.hold_full)


static func _fold_seats(craft: Helicopter, away: bool) -> void:
	if craft.model == null:
		return
	for n: Array in [["C130_Seats", not away], ["C130_SeatsStowed", away]]:
		var node := craft.model.find_child(n[0], true, false) as Node3D
		if node:
			node.visible = n[1]


# --- the drop zone ------------------------------------------------------------------------------------
func next_zone() -> void:
	var all := MapLayout.LANDING_ZONES
	var at := -1
	for i in all.size():
		if not zone.is_empty() and all[i]["name"] == zone["name"]:
			at = i
	at += 1
	zone = all[at] if at < all.size() else {}
	_smoke_t = 0.0
	if zone.is_empty():
		_say("DROP ZONE: NONE", 1.5)
	else:
		_say("DROP ZONE %s: YELLOW SMOKE, %.1f KM AT %03d" % [String(zone["name"]).to_upper(), _zone_to().length() / 1000.0, _bearing(_zone_to())], 3.5)
	_labels()


func _zone_to() -> Vector2:
	var c: Vector2 = zone["center"]
	return c - Vector2(heli.fm.pos.x, heli.fm.pos.z)


static func _bearing(d: Vector2) -> int:
	return int(fposmod(rad_to_deg(atan2(d.x, -d.y)), 360.0))


func _labels() -> void:
	if controls == null:
		return
	controls.labels["cargo"] = "CARGO: " + (String(MANIFESTS[chosen][0]) if chosen >= 0 else "NONE")
	controls.labels["dropzone"] = "DROP ZONE: " + (String(zone["name"]).to_upper() if not zone.is_empty() else "NONE")
	_button()


func _button() -> void:
	if controls == null:
		return
	if not fitted() or hold.is_empty():
		controls.weapon_buttons.erase("cargo_drop")
		controls.weapon_trigger.erase("cargo_drop")
		return
	var text := "STOP" if dropping else ("DROP" if heli.ramp_open() >= heli.def.ramp_level - 0.02 else "RAMP")
	controls.weapon_buttons["cargo_drop"] = {"label": text, "count": hold.size(), "offset": Vector2(-2.3, 0.0), "hue": Color(1.0, 0.72, 0.2)}


# --- the drop -------------------------------------------------------------------------------------------
## The round button: opens the ramp, then drops, then stops the drop.
func press() -> void:
	if hold.is_empty():
		return
	if dropping:
		_stop("DROP STOPPED")
		return
	if heli.ramp_open() < heli.def.ramp_level - 0.02:
		heli.set_ramp(true)
		_say("RAMP OPENING", 2.0)
		return
	var why := problem()
	if why != "":
		_say(why, 3.0)
		return
	dropping = true
	_gap_t = 0.0
	_dropped = 0
	_broke = 0
	landed.clear()
	_say("GREEN LIGHT", 1.5)
	_sound("caution_chime", 1.2, heli.fm.pos)
	_button()


## The jump light in the cockpit (FullPit): GREEN starts the drop, off GREEN stops it.
func jump_light(green: bool) -> void:
	if green and hold.is_empty():
		_say("GREEN LIGHT: the hold is empty", 2.0)
	elif green != dropping:
		press()


func _stop(text: String) -> void:
	dropping = false
	_say(text, 3.0)
	_button()


func height() -> float:
	return heli.fm.pos.y - float(ground.call(heli.fm.pos))


## In the air, and low enough for a load to slide away instead of falling.
func skimming() -> bool:
	return not heli.fm.on_ground and height() < SKIM


## Why the next load cannot go now, or "".
func problem() -> String:
	var fm := heli.fm
	if fm.crashed:
		return "NO DROP"
	if hold[-1]["in_t"] < 1.0 or not _to_load.is_empty():
		return "STILL LOADING"
	var kt := fm.airspeed_kt()
	if fm.on_ground:
		if fm.vel.length() * HeliFlightModel.KT > TAXI:
			return "TOO FAST TO ROLL IT OFF: BELOW %d KT" % int(TAXI)
		return ""
	if absf(fm.bank_deg()) > 20.0:
		return "LEVEL THE WINGS TO DROP"
	if kt > FAST:
		return "TOO FAST TO DROP: BELOW %d KT" % int(FAST)
	var low := CHUTE_VEHICLE if _heavy(hold[-1]) else CHUTE_BUNDLE
	if height() >= SKIM and height() < low:
		return "TOO LOW FOR PARACHUTES: ABOVE %d FT, OR BELOW %d FT TO SLIDE IT OUT" % [int(low * HeliFlightModel.FT / 10.0) * 10, int(SKIM * HeliFlightModel.FT)]
	return ""


static func _heavy(c: Dictionary) -> bool:
	return (c["load"] as CargoLoad).half.y > 1.0


func _physics_process(dt: float) -> void:
	if heli == null:
		return
	_smoke(dt)
	if not fitted():
		return
	var fm := heli.fm
	var acc := (fm.vel - _was) / dt
	_was = fm.vel
	if acc.length() > 60.0:              # put somewhere else, not flown there
		acc = Vector3.ZERO
	_loading(dt)
	if fm.crashed and dropping:
		dropping = false
	if dropping:
		_release(dt)
	_roll(dt, acc)
	_fly(dt)
	_status(dt)
	_button()


## The next load is let go, aftmost first.
func _release(dt: float) -> void:
	_gap_t -= dt
	var next: Dictionary = {}
	for k in range(hold.size() - 1, -1, -1):
		if (hold[k]["load"] as CargoLoad).state == CargoLoad.HOLD:
			next = hold[k]
			break
	if next.is_empty():
		if hold.is_empty():
			dropping = false
		return
	var why := problem()
	if why != "":
		if not why.begins_with("STILL"):
			_stop(why)
		return
	if _gap_t > 0.0:
		return
	var l: CargoLoad = next["load"]
	var pulled := not heli.fm.on_ground and (_heavy(next) or skimming())
	if pulled and hold[-1] != next:
		return                            # each has its own parachute to pull it: one at a time
	# rolling along, the aeroplane draws away from each by itself
	if heli.fm.on_ground and heli.fm.vel.length() < 5.0 and not _room_behind(l):
		return
	_gap_t = SPACING + (0.8 if pulled else 0.0)
	l.setup(SlingGear.LOADS[(next["v"] as VehicleBrain).kind], pulled)
	l.low_pass = skimming()
	l.state = CargoLoad.ROLL
	l.v = 0.3
	_sound("a10_clunk", 1.1, heli.fm.pos)


## On the ground the last one has to be clear of the ramp before the next goes.
func _room_behind(l: CargoLoad) -> bool:
	if (hold[-1]["load"] as CargoLoad).state == CargoLoad.ROLL:
		return false
	var end := heli.fm.pos + heli.fm.basis * Vector3(0, 0, ramp_end() + l.half.y)
	for v in pool.vehicles:
		if v.slung and not out.any(func(c: Dictionary) -> bool: return c["v"] == v):
			continue
		var reach := float((SlingGear.LOADS[v.kind]["half"] as Vector2).y) if SlingGear.can(v.kind) else float(v.stat("length")) * 0.5
		if Vector2(v.pos.x - end.x, v.pos.z - end.z).length() < reach + l.half.y + 0.4:
			return false
	return true


## The ramp's slope now (down is minus), and how far aft it ends.
func ramp_angle() -> float:
	return RAMP_UP * (1.0 - heli.ramp_open() / heli.def.ramp_level)


func ramp_end() -> float:
	return heli.def.ramp_hinge.z + RAMP_LENGTH * cos(ramp_angle())


## Where a load whose middle is `z` aft stands in the aircraft.
func _in_hold(z: float) -> Transform3D:
	var h := heli.def.ramp_hinge
	var a := ramp_angle()
	var on := smoothstep(h.z - 0.4, h.z + 0.9, z)
	var y := heli.def.cabin_floor + minf(maxf(z - h.z, 0.0), RAMP_LENGTH * cos(a)) * tan(a)
	return Transform3D(Basis(Vector3.RIGHT, -a * on), Vector3(0, y + CargoLoad.PALLET + 0.01, z))


func _roll(dt: float, acc: Vector3) -> void:
	var fm := heli.fm
	var aft := (Vector3.DOWN * HeliFlightModel.G - acc).dot(fm.basis.z)
	var slow := fm.on_ground and fm.vel.length() < 3.0
	for k in range(hold.size() - 1, -1, -1):
		var c := hold[k]
		var l: CargoLoad = c["load"]
		if l.state != CargoLoad.ROLL:
			continue
		var down := 0.0
		if l.z > heli.def.ramp_hinge.z:
			down = -sin(ramp_angle()) * HeliFlightModel.G
		l.roll(dt, aft + down, fm.airspeed_kt() / HeliFlightModel.KT, not fm.on_ground)
		if slow:
			l.v = minf(l.v, 1.6)              # the crew lets it down on a line
		if k + 1 < hold.size():               # not into the one behind it
			var next: CargoLoad = hold[k + 1]["load"]
			var most := next.z - next.half.y - l.half.y - 0.1
			if l.z > most:
				l.z = most
				l.v = next.v
		if l.z < ramp_end() + (l.half.y if slow else 0.0):
			continue
		var at := Transform3D(fm.basis, fm.pos) * _in_hold(l.z)
		hold.remove_at(k)
		out.append(c)
		_dropped += 1
		l.low_pass = l.low_pass or fm.on_ground
		l.leave(at, fm.vel + fm.basis.z * l.v, not fm.on_ground)
		if not fm.on_ground:
			_sound("a10_pop", 0.7, fm.pos)
		_weigh()
		if hold.is_empty():
			dropping = false
			chosen = -1
			_say("LOAD CLEAR" if _dropped == 1 else "ALL %d LOADS CLEAR" % _dropped, 2.5)
			_labels()


func _fly(dt: float) -> void:
	var wind := heli.fm.wind_now()
	for k in range(out.size() - 1, -1, -1):
		var c := out[k]
		var l: CargoLoad = c["load"]
		var v: VehicleBrain = c["v"]
		if l.state == CargoLoad.DOWN and l.pressed >= 1.0 and l.fallen > CargoLoad.LIE:
			out.remove_at(k)
			continue
		if l.state == CargoLoad.DOWN and v.slung == false:
			l.step(dt, wind, ground)
			continue
		var was := l.state
		l.step(dt, wind, ground, obstacles)
		for speed in l.hits:
			_struck(c, speed)
		l.hits.clear()
		v.pos = l.frame().origin
		v.heading = l.yaw
		if l.state == CargoLoad.DOWN and l.pressed >= 1.0:
			_set_down(c)
		elif was != l.state and l.state == CargoLoad.DOWN and not zone.is_empty():
			landed.append(Vector2(v.pos.x, v.pos.z).distance_to(zone["center"]))


func _struck(c: Dictionary, speed: float) -> void:
	var v: VehicleBrain = c["v"]
	if speed > 1.0:
		_sound("hit_metal_1", 0.7, v.pos)
	if speed <= SOFT or v.destroyed:
		return
	v.health -= float(v.stat("health")) * (speed - SOFT) / (HARD - SOFT)
	if v.health <= 0.0:
		v.health = 0.0
		v.destroyed = true
		_broke += 1
		pool._destroyed(v)


## At rest: a vehicle on the ground like any other again.
func _set_down(c: Dictionary) -> void:
	var v: VehicleBrain = c["v"]
	v.slung = false
	SlingGear.fold(pool.views[v.id], v.kind, false)
	pool.moved(v)
	delivered.emit(v, v.pos, not v.destroyed)
	if out.any(func(o: Dictionary) -> bool: return (o["v"] as VehicleBrain).slung) or dropping:
		return
	var text := "%d %s DOWN%s" % [_dropped, "LOAD" if _dropped == 1 else "LOADS", SlingOps.place_name(v.pos)]
	if not landed.is_empty():
		var mean := 0.0
		for d in landed:
			mean += d
		text += ", %d M FROM THE SMOKE" % int(mean / landed.size())
	if _broke > 0:
		text += ", %d BROKEN" % _broke
	_say(text, 4.0)


func _sound(key: String, pitch: float, at: Vector3) -> void:
	if audio:
		audio.play_at(key, at, 0.0, pitch, false)


# --- what the pilot sees --------------------------------------------------------------------------------
func _smoke(dt: float) -> void:
	if zone.is_empty() or controls == null:
		return
	_smoke_t -= dt
	if _smoke_t <= 0.0 and _zone_to().length() < SMOKE_RANGE:
		_smoke_t = SmokeMarker.BURN
		var c: Vector2 = zone["center"]
		var p := Vector3(c.x, 0, c.y)
		p.y = float(ground.call(p))
		SmokeMarker.pop(self, p, SmokeMarker.YELLOW)


func _status(dt: float) -> void:
	heli.load_line = ""
	if controls == null:
		return
	_aim_t -= dt
	var ready := not hold.is_empty() and heli.ramp_open() >= heli.def.ramp_level - 0.02 and not heli.fm.on_ground
	if not ready:
		_aim = Vector3.INF
	elif _aim_t <= 0.0:
		_aim_t = 0.2
		_aim = _where()
	_mark.visible = _aim != Vector3.INF
	if _mark.visible:
		_mark.global_position = _aim + Vector3(0, 1.5, 0)
	if hold.is_empty() and zone.is_empty():
		return
	var parts := PackedStringArray()
	if not hold.is_empty():
		parts.append("CARGO %d %s %.1f T" % [hold.size(), "LOAD" if hold.size() == 1 else "LOADS", heli.cargo_kg / 1000.0])
	if not zone.is_empty():
		var d := _zone_to()
		parts.append("%s %.1f KM AT %03d" % [String(zone["name"]).to_upper(), d.length() / 1000.0, _bearing(d)])
	if ready:
		parts.append(cue())
	heli.load_line = "   ".join(parts)


## The countdown to the drop zone, or how far ahead the load would land.
func cue() -> String:
	var why := problem()
	if why != "":
		return why
	if _aim == Vector3.INF:
		return ""
	var fm := heli.fm
	if zone.is_empty() or _zone_to().length() > 6000.0:
		return "LANDS %d M AHEAD" % int(Vector2(_aim.x - fm.pos.x, _aim.z - fm.pos.z).length())
	var to := to_go(_aim)
	var left := to.x
	var side := to.y
	var text := "PAST THE DROP ZONE" if left < -1.5 else ("DROP NOW" if left < 0.8 else "DROP IN %d S" % ceili(left))
	if absf(side) > 15.0:
		text += "   %d M %s" % [int(absf(side)), "RIGHT" if side > 0.0 else "LEFT"]
	return text


## With the next load landing at `aim`: seconds until it is time to drop, and metres the zone lies to the right.
func to_go(aim: Vector3) -> Vector2:
	var flat := Vector2(heli.fm.vel.x, heli.fm.vel.z)
	var speed := maxf(flat.length(), 1.0)
	var go := flat / speed
	var c: Vector2 = zone["center"]
	var miss := c - Vector2(aim.x, aim.z)
	# the middle of the stick, not its first load, belongs on the smoke
	var stick := 0.0 if skimming() else (hold.size() - 1) * SPACING * 0.5
	return Vector2(miss.dot(go) / speed - stick, miss.dot(Vector2(-go.y, go.x)))


## Where the next load would come down if the button were pressed now.
func _where() -> Vector3:
	var fm := heli.fm
	var c := hold[-1]
	var l: CargoLoad = c["load"]
	var tugged := _heavy(c) or skimming()
	var a := CargoLoad.PUSH + maxf(HeliFlightModel.G * -fm.basis.z.y - CargoLoad.ROLLERS * HeliFlightModel.G, 0.0)
	if tugged:
		a += CargoLoad.TUG * 0.6 * pow(fm.vel.length() / CargoLoad.TUG_SPEED, 2.0)
	var way := maxf(ramp_end() - l.z, 0.5)
	var t := sqrt(2.0 * way / a)
	return CargoLoad.predict(SlingGear.LOADS[(c["v"] as VehicleBrain).kind], tugged, skimming(),
		fm.pos + fm.vel * t + fm.basis * Vector3(0, 1.0, ramp_end()), fm.vel + fm.basis.z * minf(a * t, 15.0), fm.wind_now(), ground)


# --- drawing --------------------------------------------------------------------------------------------
func _process(_dt: float) -> void:
	if heli == null or not fitted():
		return
	var plane := heli.global_transform
	var cam := get_viewport().get_camera_3d()
	var seen := heli.ramp_open() > 0.03 or cam == null or cam.global_position.distance_to(plane.origin) < VIEW_RANGE
	for c in hold:
		var l: CargoLoad = c["load"]
		var z := l.z
		if l.state == CargoLoad.HOLD:
			z = lerpf(ramp_end() + l.half.y, float(c["slot"]), smoothstep(0.0, 1.0, float(c["in_t"])))
		_show(c["v"], plane * _in_hold(z), seen, plane.basis.z, 0.0, l.tug, 0.0, false)
	var ahead := 0.0
	if BatterySaver.glides():
		ahead = Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
	for c in out:
		var l: CargoLoad = c["load"]
		var xf := l.frame()
		xf.origin += l.vel * ahead
		if (c["v"] as VehicleBrain).slung:
			_show(c["v"], xf, true, l.pull, l.fill, l.tug, l.fallen, true)
		else:
			(c["rig"] as CargoRig).show_chutes(l.pull, l.fill, l.tug, l.fallen)


func _show(v: VehicleBrain, xf: Transform3D, seen: bool, pull: Vector3, fill: float, tug: float, fallen: float, strapped: bool) -> void:
	var view := pool.views[v.id] as VehicleView
	var rig := _rigs.get(v.id) as CargoRig
	view.visible = seen
	view.hang(xf)
	if rig:
		rig.visible = seen
		rig.place(xf, strapped and fill > 0.0 and fallen < CargoLoad.COLLAPSE)
		rig.show_chutes(pull, fill, tug, fallen)


# --- replay ----------------------------------------------------------------------------------------------
## Remember where the cargo is at `t` (ReplayDirector's clock).
func note(t: float) -> void:
	var old := t - FlightRecorder.SECONDS - 5.0
	for id: int in _tracks.keys():
		if float(_tracks[id][-1][0]) < old:
			_tracks.erase(id)
	for c in hold:
		var l: CargoLoad = c["load"]
		_note(c, [t, _in_hold(l.z), true, Vector3.BACK, 0.0, l.tug, 0.0], old)
	for c in out:
		var l: CargoLoad = c["load"]
		_note(c, [t, l.frame(), false, l.pull, l.fill, l.tug, l.fallen], old)


func _note(c: Dictionary, row: Array, old: float) -> void:
	var id := (c["v"] as VehicleBrain).id
	if not _tracks.has(id):
		_tracks[id] = []
	var track: Array = _tracks[id]
	track.append(row)
	if float(track[0][0]) < old:
		track.pop_front()


## Put all cargo where it was at `t`, that in the hold into the replay's own aircraft.
func show_at(t: float, craft: Helicopter) -> void:
	_mark.visible = false
	var loaded := false
	for id: int in _tracks:
		var track: Array = _tracks[id]
		var k := track.bsearch_custom([t], func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var a: Array = track[clampi(k - 1, 0, track.size() - 1)]
		var b: Array = track[mini(k, track.size() - 1)]
		var row := a.duplicate()
		if b[0] > a[0] and t > a[0] and b[0] - a[0] < 0.5 and a[2] == b[2]:
			var w := float((t - a[0]) / (b[0] - a[0]))
			row[1] = (a[1] as Transform3D).interpolate_with(b[1], w)
			for i: int in [4, 5, 6]:
				row[i] = lerpf(a[i], b[i], w)
		var xf: Transform3D = row[1]
		var pull: Vector3 = row[3]
		if row[2]:
			loaded = true
			xf = craft.global_transform * xf
			pull = craft.global_transform.basis.z
		_show(pool.vehicles[id], xf, true, pull, row[4], row[5], row[6], not row[2])
	_fold_seats(craft, loaded)
