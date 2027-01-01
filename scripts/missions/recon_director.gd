class_name ReconDirector
extends Node
## A reconnaissance mission on the Germany map (mission key `recon`): Soviet units stand in fields behind the border,
## somewhere else every time. The player gets a rough mark for each (sound ranging), finds them with the gunner's
## sight, holds the crosshair on them until they are identified, and calls FireSupport. Shilkas guard them. Seen too
## early (ReconWatch), what has wheels or tracks drives to another field and has to be found again.

## What stands in the fields: vehicles in KINDS, whether they can drive away.
const GROUPS := {
	"grad": {"name": "GRAD BATTERY", "vehicles": ["bm21", "bm21", "bm21", "ural"]},
	"guns": {"name": "HOWITZER BATTERY", "vehicles": ["d30", "d30", "d30", "d30", "ural"], "stays": true},
	"sp_guns": {"name": "2S3 BATTERY", "vehicles": ["akatsiya", "akatsiya", "akatsiya", "ural"]},
	"depot": {"name": "FUEL AND AMMUNITION", "vehicles": ["uralfuel", "ural", "uralfuel", "ural"]},
	"hq": {"name": "COMMAND POST", "vehicles": ["btr70", "brdm2", "ural", "btr70"]},
	"tanks": {"name": "TANK PLATOON", "vehicles": ["t64b", "t64b", "t64b"]},
	"bmps": {"name": "BMP PLATOON", "vehicles": ["bmp1", "bmp2", "bmp1"]},
	"shilka": {"name": "SHILKA", "vehicles": ["zsu234"], "stays": true},
	"sam": {"name": "SA-8", "vehicles": ["sa8"], "stays": true},
}
const DESTROYED := 0.6               # this share of a unit's vehicles gone and it is out of the war
const ROOM := 48.0                   # m of open field round a unit
const APART := 650.0
const ROUGH := 260.0                 # m the first mark may be off
const IDENTIFY := 2.5                # s with the crosshair on it
const NEAR := 35.0                   # m from the laser dot to a vehicle
const CLARITY := 45000.0             # how far a vehicle can be told apart: this over the field of view (degrees)
const MOVE_AFTER := 60.0             # s from being seen to driving off
const RED := Color(1.0, 0.35, 0.25)
const AMBER := Color(1.0, 0.78, 0.3)

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var weather: Weather
var night: NightWorld
var fire: FireSupport
var watch := ReconWatch.new()
## {id, name, vehicles, center, mark (where we think it is), found, dead, guard, hold (s looked at)}
var groups: Array = []
## For the HUD: what the crosshair is on, 0..1, and a word for the player.
var looking := 0.0
var hint := ""
var _area: Vector2
var _radius: float
var _rng := RandomNumberGenerator.new()
var _look_t := 0.0
var _move_in := -1.0


func setup(cfg: Dictionary, h: Helicopter, b: Battlefield, c: TouchControls) -> void:
	heli = h
	battle = b
	controls = c
	_rng.randomize()
	_area = cfg["area"]
	_radius = cfg["radius"]
	var ground: Terrain = CombatMath.ground
	var hidden := func(p: Vector2) -> bool:
		return GermanyLayout.east_of_border(p) > 300.0 and FieldFinder.seen_from(ground, p, 1800.0, 40.0) >= 4
	var ids: Array = cfg["groups"]
	var at := FieldFinder.find(ground, _area, _radius, ids.size(), ROOM, APART, _rng, [], hidden)
	for i in at.size():
		_place(ids[i], at[i])
	for k in int(cfg.get("guards", 0)):
		var ward := at[k % at.size()]
		var p := FieldFinder.find(ground, ward, 420.0, 1, 22.0, 120.0, _rng, at)
		if not p.is_empty():
			_place("sam" if k < int(cfg.get("sams", 0)) else "shilka", p[0], true)
	fire = FireSupport.new()
	fire.name = "FireSupport"
	add_child(fire)
	var room := FieldFinder.find(ground, cfg["battery"], 900.0, 1, 110.0, 0.0, _rng)
	fire.setup(battle, heli, room[0] if not room.is_empty() else cfg["battery"], _area, cfg["he"], cfg["guided"])


func _place(id: String, at: Vector2, guard := false) -> void:
	var def: Dictionary = GROUPS[id]
	var kinds: Array = def["vehicles"]
	var g := {"id": id, "name": def["name"], "vehicles": [], "center": Vector3.ZERO, "found": false, "dead": false, "guard": guard,
		"hold": 0.0, "moved": false}
	var turn := _rng.randf() * TAU
	for i in kinds.size():
		var p := at + (Vector2.from_angle(turn + TAU * i / kinds.size()) * 26.0 if kinds.size() > 1 else Vector2.ZERO)
		var pool := battle.motor_pool
		var v := VehicleBrain.new(pool.vehicles.size(), SoldierBrain.ENEMY, kinds[i],
			Vector3(p.x, pool.vehicle_ground(p.x, p.y), p.y), PI * 0.5 + _rng.randf_range(-0.5, 0.5))      # nose to the west
		pool._add(v)
		pool.man(v, ["rifleman", "machine_gunner"], String(v.stat("name")))
		(pool.views[v.id] as VehicleView).sync(0.0)
		g["vehicles"].append(v)
	g["center"] = _middle(g)
	g["mark"] = _rough(g["center"])
	groups.append(g)


func _rough(p: Vector3) -> Vector3:
	var a := _rng.randf() * TAU
	return p + Vector3(cos(a), 0, sin(a)) * ROUGH * sqrt(_rng.randf())


static func _living(g: Dictionary) -> Array:
	return (g["vehicles"] as Array).filter(func(v: VehicleBrain) -> bool: return not v.destroyed)


static func _middle(g: Dictionary) -> Vector3:
	var alive := _living(g)
	if alive.is_empty():
		return g["center"]
	var sum := Vector3.ZERO
	for v: VehicleBrain in alive:
		sum += v.pos
	return sum / alive.size()


# --- for MissionLogic ------------------------------------------------------------------------------------------------
func _targets() -> Array:
	return groups.filter(func(g: Dictionary) -> bool: return not g["guard"])


func found() -> int:
	return _targets().filter(func(g: Dictionary) -> bool: return g["found"] or g["dead"]).size()


func destroyed() -> int:
	return _targets().filter(func(g: Dictionary) -> bool: return g["dead"]).size()


func seen() -> bool:
	return watch.seen


## Where to fly next: the nearest unit still to be found, else the nearest one still standing. INF: none.
func next_place() -> Vector2:
	var best := Vector2.INF
	var least := INF
	for g: Dictionary in _targets():
		if g["dead"]:
			continue
		var p: Vector3 = g["center"] if g["found"] else g["mark"]
		var d := p.distance_to(heli.global_position) + (100000.0 if g["found"] else 0.0)
		if d < least:
			least = d
			best = Vector2(p.x, p.z)
	return best


## Marks for RadioMarkHud.
func hud_marks() -> Array:
	var out := []
	var i := 0
	for g: Dictionary in groups:
		if not g["guard"]:
			i += 1
		if g["dead"] or (g["guard"] and not g["found"]):
			continue
		if g["found"]:
			out.append({"at": g["center"], "label": g["name"], "colour": RED})
		else:
			out.append({"at": g["mark"], "label": "SEARCH %d" % i, "colour": AMBER})
	return out


# --- every frame -----------------------------------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	_identify(dt)
	for g: Dictionary in groups:
		if g["dead"]:
			continue
		g["center"] = _middle(g)
		var all: Array = g["vehicles"]
		if all.size() - _living(g).size() >= ceili(all.size() * DESTROYED):
			g["dead"] = true
			controls.show_message("%s DESTROYED" % g["name"], 3.5)
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.25
		_watch(0.25)
	if _move_in > 0.0:
		_move_in -= dt
		if _move_in <= 0.0:
			_move_out()


func _identify(dt: float) -> void:
	looking = 0.0
	hint = ""
	var s := heli.sight
	if s == null or not s.active or s.point == Vector3.INF:
		return
	for g: Dictionary in groups:
		if g["found"] or g["dead"]:
			continue
		if not _living(g).any(func(v: VehicleBrain) -> bool: return v.pos.distance_to(s.point) < NEAR):
			g["hold"] = maxf(0.0, float(g["hold"]) - dt)
			continue
		if s.range_m > CLARITY / s.fov():
			hint = "SOMETHING IS THERE: ZOOM IN" if s.zoom < s.zooms.size() - 1 else "SOMETHING IS THERE: GET CLOSER"
			continue
		g["hold"] = float(g["hold"]) + dt
		looking = clampf(float(g["hold"]) / IDENTIFY, 0.0, 1.0)
		hint = "IDENTIFYING"
		if looking >= 1.0:
			g["found"] = true
			controls.show_message("FOUND: %s. PRESS ARTY" % g["name"], 4.0)


## A photo jet's pictures show these vehicles.
func photographed(seen: Array) -> void:
	for g: Dictionary in groups:
		if not g["found"] and not g["dead"] and _living(g).any(func(v: VehicleBrain) -> bool: return v in seen):
			g["found"] = true
			controls.show_message("FOUND: %s. PRESS ARTY" % g["name"], 4.0)


func _watch(dt: float) -> void:
	var at := heli.global_position
	var nearest := INF
	var reach := reach_now()
	if not heli.fm.on_ground:
		for g: Dictionary in groups:
			if g["dead"]:
				continue
			var from: Vector3 = g["center"] + Vector3(0, 2.5, 0)
			var d := from.distance_to(at)
			if d < minf(nearest, reach) and (CombatMath.ground as Terrain).clear_line(from, at):
				nearest = d
	if watch.step(dt, nearest, reach) and destroyed() < _targets().size():
		_move_in = MOVE_AFTER
		controls.show_message("THEY HAVE SEEN US: THEY WILL MOVE SOON", 4.0)


## How far off they would notice us now (m).
func reach_now() -> float:
	var sight := (night.enemy_range(heli) if night else 1.0) * (weather.enemy_range() if weather else 1.0)
	return ReconWatch.range_at(heli.fm.radar_alt_ft() / HeliFlightModel.FT, heli.fm.vel.length(), sight)


## Those that can drive go to another field, once; we lose them unless they are dead before that.
func _move_out() -> void:
	var gone := false
	for g: Dictionary in _targets():
		if g["dead"] or g["moved"] or GROUPS[g["id"]].get("stays", false):
			continue
		var c := Vector2(g["center"].x, g["center"].z)
		var others := _targets().map(func(o: Dictionary) -> Vector2: return Vector2(o["center"].x, o["center"].z))
		var to := FieldFinder.find(CombatMath.ground, c, 1000.0, 1, ROOM, 380.0, _rng, others)
		g["moved"] = true
		if to.is_empty():
			continue
		var alive := _living(g)
		for i in alive.size():
			var p := to[0] + Vector2.from_angle(TAU * i / alive.size()) * 24.0
			(alive[i] as VehicleBrain).drive_to(Vector3(p.x, battle.ground_y(Vector3(p.x, 0, p.y)), p.y))
		g["found"] = false
		g["hold"] = 0.0
		g["mark"] = _rough(Vector3(to[0].x, battle.ground_y(Vector3(to[0].x, 0, to[0].y)), to[0].y))
		gone = true
	if gone:
		controls.show_message("THEY ARE DRIVING OFF: FIND THEM AGAIN", 4.0)
