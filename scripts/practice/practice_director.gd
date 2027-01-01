class_name PracticeDirector
extends Node
## Free flight's practice enemies: what the player picked on the PracticePanel (main menu, or MENU > GAME > PRACTICE
## ENEMIES in flight) is sent out, and sent again some seconds after it is beaten, until he ends it. What there is to pick
## stands in PracticeDefs. Everything here is the battle's own: crewed VehicleBrains and soldiers of the Battlefield, aircraft
## flown by AirStrike. They only wait for the player: aircraft come once he is up, never while he stands at the base.

const AGAIN := 25.0                  # s after they are beaten until the next ones come
const AIR_AGAIN := 35.0
const FIRST := 6.0                   # s in the air before the first aircraft set out
const THINK := 0.25
const FROM_BASE := 1300.0            # m away or HIGH over the ground: he is up
const HIGH := 90.0
const GAP := 32.0                    # m between two of a convoy
const CONVOY_SPEED := 11.0           # m/s
const DUEL_EYES := 1.6               # times how far their gunners see: these fields are open and they know where he is
const DUEL_RANGE := 340.0            # m: they close in this far
const DUEL_SPEED := 8.0              # m/s across the fields
const MARK_FROM_GUN := 300.0         # m: the same in the vehicle battle, where there is only the gunner's sight
const MARK_FROM := 600.0             # m: nearer than that you look for them yourself

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var layer: CanvasLayer
var audio: GameAudio
var marine: MarineDirector
## Loads the map round a point at once (the player is put into a vehicle far off).
var settle: Callable
var on := false
var kills := {"air": 0, "vehicles": 0}
var groups := {}                     # set id -> Group

var _marks: RadioMarkHud
var _huds := {}                      # set id -> EnemyAirHud
var _panel: PracticePanel
var _spare: Array[VehicleBrain] = []
var _up_t := 0.0
var _think := 0.0
var _rng := RandomNumberGenerator.new()


## One set that is out there, or on its way again.
class Group:
	var def := {}
	var state := "wait"              # wait, out
	var t := 0.0                     # s until they come
	var place := Vector3.ZERO
	var from := Vector2.ZERO         # duel: where they set out
	var vehicles: Array[VehicleBrain] = []
	var men: Array[SoldierBrain] = []
	var down := {}                   # vehicle id -> counted
	var air: PracticeAir
	var road := []                   # convoy: [road, from, to]
	var head := 0.0
	var ride: VehicleBrain           # duel: the player's
	var order_t := 0.0


func setup(h: Helicopter, b: Battlefield, c: TouchControls, p_layer: CanvasLayer, a: GameAudio, md: MarineDirector, hud: RadioMarkHud) -> void:
	heli = h
	battle = b
	controls = c
	layer = p_layer
	audio = a
	marine = md
	_marks = hud
	_rng.randomize()
	if marine:
		marine.practice = self
	if _marks:
		_marks.sources.append(marks)
	if controls:
		controls.hidden_buttons.erase("practice")
		controls.action.connect(func(id: String) -> void:
			if id == "practice":
				open_panel())


# --- the panel ----------------------------------------------------------------------------------------------------
func open_panel() -> void:
	if _panel or layer == null:
		return
	_panel = PracticePanel.new()
	_panel.director = self
	layer.add_child(_panel)
	_panel.pressed.connect(func(id: String) -> void:
		if id == "close":
			close_panel())
	_panel.open()
	if controls:
		controls.menu_open = false
	get_tree().paused = true


func close_panel() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	get_tree().paused = false


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST and _panel:
		close_panel()


# --- on and off ------------------------------------------------------------------------------------------------------
## The sets that are on.
func running() -> Array:
	return groups.keys()


## Send `ids`; whatever was out before goes.
func start(ids: Array) -> void:
	stop(true)
	ids = PracticeDefs.known(ids)
	if "duel" in ids:
		var why := _duel_refused()
		if why != "":
			ids.erase("duel")
			_say(why, 4.0)
	GameSettings.practice = ids.duplicate()
	GameSettings.save_settings()
	if ids.is_empty():
		return
	on = true
	_up_t = 0.0
	kills = {"air": 0, "vehicles": 0}
	for id: String in ids:
		var g := Group.new()
		g.def = PracticeDefs.find(id)
		groups[id] = g
	# the far ones first: they have fewer places to choose from
	for g: Group in groups.values():
		if g.def["how"] == "duel":
			_send(g)
	for far: bool in [true, false]:
		for g: Group in groups.values():
			if g.def["how"] in ["ground", "convoy"] and bool(g.def.get("far", false)) == far:
				_send(g)
	if groups.values().any(func(g: Group) -> bool: return g.def["how"] in ["hunters", "bombers"]) and not groups.has("duel"):
		_say("PRACTICE: %s. THE AIRCRAFT COME ONCE YOU ARE UP" % PracticeDefs.names(ids), 5.0)


func stop(quiet := false) -> void:
	if not on:
		return
	on = false
	for id: String in groups:
		_clear(groups[id])
		if _huds.has(id):
			_huds[id].queue_free()
		if groups[id].air:
			groups[id].air.queue_free()
		if groups[id].ride:
			var mine: VehicleBrain = groups[id].ride
			if marine and marine.active and marine.walking:
				if marine.heli.fm.crashed:
					marine.ride.stand_down()
				else:
					marine.release()
			_away(mine)
	_huds.clear()
	groups.clear()
	if not quiet:
		_say("PRACTICE OVER: %d AIRCRAFT AND %d VEHICLES" % [kills["air"], kills["vehicles"]], 5.0)


# --- who and where the player is ---------------------------------------------------------------------------------------
## The vehicle he is in, or null.
func _mount() -> VehicleBrain:
	if marine and marine.active and marine.ride and marine.ride.riding() and not marine.ride.v.destroyed:
		return marine.ride.v
	return null


func _on_foot() -> bool:
	return marine != null and marine.active and marine.walking


## In the air and away from the pad.
func _up() -> bool:
	var fm := heli.fm
	if fm.crashed or fm.on_ground or _on_foot():
		return false
	return Vector2(fm.pos.x, fm.pos.z).length() > FROM_BASE or fm.pos.y - float(fm.ground_height.call(fm.pos)) > HIGH


func _player_at() -> Vector3:
	var v := _mount()
	return v.pos if v else (marine.marine.pos if _on_foot() and marine.marine else heli.fm.pos)


## What the helicopters hunt. An aircraft that has landed away from the base is not safe.
func _hunted() -> Array:
	var v := _mount()
	if v:
		return [v]
	if _on_foot() or heli.fm.crashed or Vector2(heli.fm.pos.x, heli.fm.pos.z).length() < FROM_BASE and heli.fm.on_ground:
		return []
	return [heli]


func _prey() -> Array:
	return [] if _on_foot() or heli.fm.on_ground else [heli]


# --- every step ------------------------------------------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if not on:
		return
	for g: Group in groups.values():
		if g.state == "out" and g.def["how"] == "convoy":
			_march(g, dt)
	_think -= dt
	if _think > 0.0:
		return
	var step := THINK - _think
	_think = THINK
	_up_t = _up_t + step if _up() or _mount() else 0.0
	for g: Group in groups.values():
		_step(g, step)
		if not on:
			return


func _step(g: Group, dt: float) -> void:
	var how: String = g.def["how"]
	var flies := how in ["hunters", "bombers"]
	if how == "duel" and not (marine and marine.active):
		_end_duel()                       # he is back in his cockpit
		return
	if g.state == "wait":
		g.t -= dt
		if g.t <= 0.0 and (not flies or _up_t > FIRST):
			_send(g)
		return
	if flies:
		if how == "hunters":
			g.air.focus = _player_at()
		if not g.air.running():
			_wait(g, AIR_AGAIN)
		return
	for v in g.vehicles:
		if v.destroyed and not g.down.has(v.id):
			g.down[v.id] = true
			kills["vehicles"] += 1
	if how == "duel":
		var me := _player_at()
		var left := g.vehicles.filter(func(v: VehicleBrain) -> bool: return not v.destroyed)
		left.sort_custom(func(a: VehicleBrain, b: VehicleBrain) -> bool: return a.pos.distance_squared_to(me) < b.pos.distance_squared_to(me))
		if not left.is_empty():
			g.place = left[0].pos
		g.order_t -= dt
		if g.order_t <= 0.0:
			g.order_t = 3.0
			_close_in(g)
	if _beaten(g):
		_say("%s BEATEN. THE NEXT COME IN %d SECONDS" % [g.def["name"], int(AGAIN)], 4.0)
		if how == "duel" and _mount():
			marine.ride.refill()
		_wait(g, AGAIN)


func _wait(g: Group, seconds: float) -> void:
	g.state = "wait"
	g.t = seconds


func _beaten(g: Group) -> bool:
	if not g.vehicles.is_empty():
		return g.vehicles.all(func(v: VehicleBrain) -> bool: return v.destroyed)
	return g.men.filter(func(s: SoldierBrain) -> bool: return s.fighting() and not s.fled).size() * 5 <= g.men.size()


func _end_duel() -> void:
	var g: Group = groups["duel"]
	_clear(g)
	if g.ride:
		_away(g.ride)
	groups.erase("duel")
	if groups.is_empty():
		on = false


# --- sending them ------------------------------------------------------------------------------------------------------------
func _send(g: Group) -> void:
	_clear(g)
	g.state = "out"
	match String(g.def["how"]):
		"hunters", "bombers":
			_send_air(g)
		"ground":
			_send_ground(g)
		"convoy":
			_send_convoy(g)
		"duel":
			_send_duel(g)


func _size() -> int:
	return GameSettings.practice_size


func _send_air(g: Group) -> void:
	var id: String = g.def["id"]
	var bombs: bool = g.def["how"] == "bombers"
	if g.air == null:
		g.air = _make_air(id)
		if bombs:
			g.air.targets = _range_targets
			g.air.focus = Vector3(PracticeDefs.RANGE.x, CombatMath.ground_y(PracticeDefs.RANGE.x, PracticeDefs.RANGE.y), PracticeDefs.RANGE.y)
	g.air.hold_fire = not GameSettings.practice_fire
	if not bombs:
		g.air.focus = _player_at()
	# out of the east, where they come from, but not always the same way
	g.air.heading = Vector3(-1, 0, 0).rotated(Vector3.UP, _rng.randf_range(-0.9, 0.9))
	var names := PackedStringArray()
	for k: Variant in g.def["kinds"]:
		var kind: String = k[0] if bombs else k
		var n: int = k[1][_size()] if bombs else PracticeDefs.number(g.def, _size())
		if n > 0:
			g.air.launch(kind, n, float(g.def["out"]) + (float(k[2]) if bombs else 0.0))
			names.append("%d %s" % [n, AircraftDef.display_name_of(kind).get_slice(" ", 0)])
	_say("%s %s FROM THE %s" % [" AND ".join(names), "FOR THE RANGE BY THE BASE" if bombs else "COMING FOR YOU", _compass(-g.air.heading)], 5.0)


func _make_air(id: String) -> PracticeAir:
	var s := PracticeAir.new()
	s.name = "Practice_" + id
	s.battle = battle
	s.player = heli
	s.controls = controls
	s.audio = audio
	s.ground_height = heli.fm.ground_height
	s.friendly_aircraft = func() -> Array: return [heli] + battle.other_aircraft
	s.targets = _hunted
	s.prey = _prey
	s.lost.connect(func(_h: Helicopter) -> void: kills["air"] += 1)
	s.on_spawn = func(x: Helicopter) -> void:
		if audio == null:
			return
		audio.add_remote_aircraft(x)
		x.rockets.fired.connect(func(at: Vector3) -> void:
			audio.play_at(["s5_rocket_0", "s5_rocket_1"][randi() % 2], at, 0.0, randf_range(0.95, 1.05), false))
	add_child(s)
	if layer:
		var hud := EnemyAirHud.new()
		hud.wing = s
		hud.heli = heli
		layer.add_child(hud)
		layer.move_child(hud, 0)
		_huds[id] = hud
	return s


## Every hulk's place, whether it is still whole or not.
func _range_targets() -> Array:
	return VehicleDrill.HULKS.map(func(h: Array) -> Vector3: return Vector3(h[1].x, CombatMath.ground_y(h[1].x, h[1].y), h[1].y))


## A field away from the other sets, not the one they were in before.
func _field(g: Group) -> Vector2:
	var all: Array = PracticeDefs.FAR if g.def.get("far", false) else PracticeDefs.NEAR
	var me := _player_at()
	var free := all.filter(func(p: Vector2) -> bool:
		return p.distance_to(Vector2(me.x, me.z)) > 1200.0 and p.distance_to(Vector2(g.place.x, g.place.z)) > 50.0 and not groups.values().any(func(o: Group) -> bool:
			return o != g and o.state == "out" and o.def["how"] in ["ground", "duel"] and Vector2(o.place.x, o.place.z).distance_to(p) < PracticeDefs.APART))
	return (free if not free.is_empty() else all)[_rng.randi() % (free.size() if not free.is_empty() else all.size())]


static func _on_ground(x: float, z: float) -> Vector3:
	return Vector3(x, CombatMath.ground_y(x, z), z)


func _send_ground(g: Group) -> void:
	var c := _field(g)
	g.place = _on_ground(c.x, c.y)
	var face := atan2(c.x, c.y)               # towards the base, where the player comes from
	var ahead := Vector2(-sin(face), -cos(face))
	var side := Vector2(cos(face), -sin(face))
	var list := PracticeDefs.kinds(g.def, _size())
	for i in list.size():
		var p := c + side * (i - (list.size() - 1) * 0.5) * 24.0 + ahead * (18.0 if i % 2 == 0 else -18.0)
		_crew(g, _fetch(list[i], SoldierBrain.ENEMY), _on_ground(p.x, p.y), face + _rng.randf_range(-0.35, 0.35))
	if g.def.has("men"):
		var roles: Array = (g.def["men"] as Array).slice(0, PracticeDefs.number(g.def, _size()))
		for i in roles.size():
			var p := c + side * (i % 8 - 3.5) * 11.0 + ahead * (i / 8) * -14.0 + Vector2(_rng.randf_range(-4, 4), _rng.randf_range(-4, 4))
			g.men.append(_man(roles[i], p, face, "Soviet %d" % (i + 1)))
	for k in int((g.def.get("manpads", [0, 0, 0]) as Array)[_size()]):
		var p := c + side * (95.0 if k == 0 else -95.0)
		var gunner := _man("rifleman", p, face, "Missile gunner")
		gunner.manpads = "strela"
		var loader := _man("rifleman", p + side * 3.0, face, "Missile loader")
		gunner.buddy = loader
		loader.buddy = gunner
		g.men.append_array([gunner, loader])
	_say("%s: %s" % [g.def["name"], _where(g.place)], 5.0)


func _man(role: String, p: Vector2, face: float, callsign: String) -> SoldierBrain:
	var at := CombatMath.clear_spot(_on_ground(p.x, p.y), battle.obstacles, 0.8)
	at.y = CombatMath.ground_y(at.x, at.z)
	var s := battle.enlist(SoldierBrain.ENEMY, role, at, callsign)
	s.guard_post = at
	s.guard_facing = face
	s.facing = face
	s.holds_fire = not GameSettings.practice_fire
	return s


## `v` with its crew at `at`.
func _crew(g: Group, v: VehicleBrain, at: Vector3, yaw: float) -> void:
	v.pos = at
	v.heading = yaw
	v.posted = true
	battle.motor_pool.man(v, ["rifleman", "machine_gunner"] if v.armed() else ["rifleman"], v.display_name())
	for s in v.occupants():
		s.holds_fire = not GameSettings.practice_fire
		g.men.append(s)
	(battle.motor_pool.views[v.id] as VehicleView).sync(0.0)
	g.vehicles.append(v)


func _send_convoy(g: Group) -> void:
	DefensePlan.load_ground()
	var r: Array = PracticeDefs.ROADS[_rng.randi() % PracticeDefs.ROADS.size()]
	var long := DefensePlan.length(r[0])
	g.road = [r[0], long - float(r[1]), long - float(r[2])]
	g.head = g.road[1]
	var list := PracticeDefs.kinds(g.def, _size())
	for i in list.size():
		var v := _fetch(list[i], SoldierBrain.ENEMY)
		_crew(g, v, _road(g, g.head - i * GAP), _road_yaw(g, g.head - i * GAP))
		v.marching = true
	g.place = g.vehicles[0].pos
	_say("TRUCK CONVOY ON THE %s: %s" % [DefensePlan.ROAD_NAMES[r[0]], _where(g.place)], 5.0)


func _road(g: Group, s: float) -> Vector3:
	var p := DefensePlan.at(g.road[0], s)
	return _on_ground(p.x, p.y)


func _road_yaw(g: Group, s: float) -> float:
	var d := DefensePlan.at(g.road[0], s + 6.0) - DefensePlan.at(g.road[0], s - 6.0)
	return atan2(-d.x, -d.y)


## The convoy on its road, as the columns of the Defense mode drive.
func _march(g: Group, dt: float) -> void:
	g.head += CONVOY_SPEED * dt
	var first: VehicleBrain = null
	for i in g.vehicles.size():
		var v := g.vehicles[i]
		if v.destroyed:
			continue
		var s := g.head - i * GAP
		v.pos = _road(g, s)
		v.heading = lerp_angle(v.heading, _road_yaw(g, s), 0.2)
		v.speed = CONVOY_SPEED
		if first == null:
			first = v
	if first:
		g.place = first.pos
	if g.head > float(g.road[2]):
		_say("THE CONVOY GOT THROUGH. THE NEXT COMES IN %d SECONDS" % int(AGAIN), 4.0)
		_clear(g)
		_wait(g, AGAIN)


# --- the vehicle battle --------------------------------------------------------------------------------------------------------
func _duel_refused() -> String:
	if marine == null:
		return "NO VEHICLE BATTLE HERE"
	if marine.active and not marine.walking:
		return "VEHICLE BATTLE: TAKE THE CONTROLS AND LAND FIRST"
	if not marine.active and not heli.is_landed():
		return "VEHICLE BATTLE: LAND AND STOP FIRST, THEN START IT"
	return ""


func _send_duel(g: Group) -> void:
	if g.ride == null and not _take_ride(g):
		return
	var from := g.from
	var me := _player_at()
	if from.distance_to(Vector2(me.x, me.z)) < 700.0:      # he has driven there: they come from further back
		from += (from - Vector2(me.x, me.z)).normalized() * 500.0
	var toward := (Vector2(me.x, me.z) - from).normalized()
	var across := toward.orthogonal()
	var list := PracticeDefs.kinds(g.def, _size())
	for i in list.size():
		var p := from + across * (i - (list.size() - 1) * 0.5) * 38.0 - toward * (i % 2) * 30.0
		var v := _fetch(list[i], SoldierBrain.ENEMY)
		_crew(g, v, _on_ground(p.x, p.y), atan2(-toward.x, -toward.y))
		v.speed_cap = DUEL_SPEED
		for s in v.occupants():
			s.eyes = DUEL_EYES
	g.place = g.vehicles[0].pos
	g.order_t = 4.0
	_say("%d VEHICLES ATTACK FROM THE %s" % [list.size(), _compass(_on_ground(from.x, from.y) - me)], 5.0)


## Out of the cockpit and onto the gun of his own vehicle, in the field.
func _take_ride(g: Group) -> bool:
	var spot: Array = PracticeDefs.DUELS[_rng.randi() % PracticeDefs.DUELS.size()]
	g.from = spot[1]
	var d: Vector2 = spot[1] - spot[0]
	if marine.active:
		marine.ride.leave(true)
	elif marine.walk() != "":
		return false
	var v := _fetch(GameSettings.practice_ride, SoldierBrain.FRIENDLY)
	v.pos = _on_ground(spot[0].x, spot[0].y)
	v.heading = atan2(-d.x, -d.y)
	v.posted = true
	(battle.motor_pool.views[v.id] as VehicleView).sync(0.0)
	g.ride = v
	marine.marine.pos = v.pos + v.right() * (float(v.stat("width")) * 0.5 + 1.0)
	if settle.is_valid():
		settle.call(v.pos)
	marine.ride.enter(v, "gunner")
	marine.ride.refill()
	return true


## They drive up to DUEL_RANGE of him, each a little beside the other, and stop there to shoot.
func _close_in(g: Group) -> void:
	var me := _player_at()
	for i in g.vehicles.size():
		var v := g.vehicles[i]
		if v.destroyed or not DefensePost.crewed(v):
			continue
		var from := Vector3(v.pos.x - me.x, 0, v.pos.z - me.z)
		if from.length() < DUEL_RANGE + 40.0:
			v.stop()
			continue
		var way := from.normalized().rotated(Vector3.UP, (i - (g.vehicles.size() - 1) * 0.5) * 0.06)
		var to := me + way * (DUEL_RANGE + (i % 3) * 25.0)
		v.drive_to(_on_ground(to.x, to.z))


# --- taking them away --------------------------------------------------------------------------------------------------------------
func _clear(g: Group) -> void:
	if g.air:
		g.air.clear()
	for v in g.vehicles:
		_away(v)
	for s in g.men:
		if battle.soldiers[s.id] == s and s.state != SoldierBrain.State.IN_VEHICLE and s.pos.y > -400.0:
			battle.dismiss(s)
	g.vehicles.clear()
	g.men.clear()
	g.down.clear()


func _away(v: VehicleBrain) -> void:
	v.speed_cap = INF
	battle.motor_pool.put_away(v)


## One put away before, or a new one.
func _fetch(kind: String, side: int) -> VehicleBrain:
	var pool := battle.motor_pool
	for v in _spare:
		if v.kind == kind and v.team == side and v.slung:
			pool.restore(v)
			v.slung = false
			v.player = false
			(pool.views[v.id] as Node3D).visible = true
			return v
	var n := VehicleBrain.new(pool.vehicles.size(), side, kind, Vector3(0, -500, 0), 0.0)
	pool._add(n)
	_spare.append(n)
	return n


# --- telling him -------------------------------------------------------------------------------------------------------------------
## Where the ones on the ground are, for RadioMarkHud.
func marks() -> Array:
	var out := []
	if not on:
		return out
	var me := _player_at()
	for g: Group in groups.values():
		if g.state == "out" and g.def.has("mark") and me.distance_to(g.place) > (MARK_FROM_GUN if g.def["how"] == "duel" else MARK_FROM):
			out.append({"at": g.place, "label": g.def["mark"], "colour": Color(SmokeMarker.RED, 0.85)})
	return out


func _where(p: Vector3) -> String:
	var d := p - _player_at()
	return "%.1f KM %s" % [Vector2(d.x, d.z).length() / 1000.0, _compass(d)]


func _compass(d: Vector3) -> String:
	return ["NORTH", "NORTH-EAST", "EAST", "SOUTH-EAST", "SOUTH", "SOUTH-WEST", "WEST", "NORTH-WEST"][posmod(roundi(atan2(d.x, -d.z) / (PI * 0.25)), 8)]


func _say(text: String, seconds: float) -> void:
	if controls:
		controls.show_message(text, seconds)
