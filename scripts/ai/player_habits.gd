class_name PlayerHabits
extends RefCounted
## What the enemy knows about the way the player flies: the last flights as rows of points on the map, and the places
## he landed. A stretch flown again and again, and a landing zone used again and again, become known; other ways and
## other places make the enemy forget them. Plain logic without scene nodes (ports to Unity); EnemyLearning puts
## the soldiers there. Saved between battles, worth half as much the next time.

const STEP := 400.0                  # m between two points of a flight
const SAME_WAY := 350.0              # m: this near an earlier flight it is the same way
const TURNED := 1500.0               # m back from the furthest point: from there on it is another flight
const JUMP := 700.0                  # m in one look: a new aircraft at the base, not a flight
const NEAR_END := 1500.0             # m from both ends of a flight that say nothing about the way
const MAX_POINTS := 90
const MAX_LEGS := 24
const FADE := 0.95                   # what an old flight is worth after each new one
const PLACE_FADE := 0.9              # and an old landing after each new one
const SAME_PLACE := 200.0            # m
const OLD := 0.5                     # what is left of it in the next battle
## How often until they notice (a word on the radio) and until they wait there. There and back is two flights.
const ROUTE_SEEN := 2.4
const ROUTE_KNOWN := 3.4
const PLACE_SEEN := 1.7
const PLACE_KNOWN := 2.4
const HOVER_UP := 40.0               # m, a hover this low for HOVER_TIME s counts as a landing (sling loads, ropes)
const HOVER_SPEED := 4.0
const HOVER_TIME := 9.0
const VERSION := 1

## Bases: [middle, radius] each. What happens inside is no secret and no habit.
var bases: Array = []
## The flights, the oldest first: {w: worth, pts: PackedVector2Array, up: PackedFloat32Array (m above the ground),
## n: PackedFloat32Array (how often this place was passed when it was flown, this time included)}.
var legs: Array[Dictionary] = []
## The landing places: {at: Vector2, n: how often}.
var places: Array[Dictionary] = []

var _pts := PackedVector2Array()
var _up := PackedFloat32Array()
var _far := 0                        # the point of the flight furthest from its start
var _last := Vector2.INF
var _down := true                    # stands, or this landing is counted already
var _down_at := Vector2.INF
var _hover := 0.0


## One look at the aircraft: `up` m above the ground. True when something new was learned.
func step(dt: float, at: Vector2, up: float, speed: float, landed: bool) -> bool:
	if _last != Vector2.INF and at.distance_to(_last) > JUMP:
		_drop()
	_last = at
	if in_base(at):
		_down = true
		_down_at = at
		return _close()
	if _down and not landed and at.distance_to(_down_at) > SAME_PLACE:
		_down = false
	_hover = _hover + dt if not landed and up < HOVER_UP and speed < HOVER_SPEED else 0.0
	if not _down and (landed or _hover > HOVER_TIME):
		_down = true
		_down_at = at
		_note(at, up)
		_close()
		_land(at)
		return true
	if _pts.is_empty() or at.distance_to(_pts[-1]) >= STEP:
		_note(at, up)
		return _turned()
	return false


func in_base(at: Vector2) -> bool:
	for b: Array in bases:
		if at.distance_to(b[0]) < float(b[1]):
			return true
	return false


func _drop() -> void:
	_pts.clear()
	_up.clear()
	_far = 0
	_hover = 0.0
	_down = true
	_down_at = _last


func _note(at: Vector2, up: float) -> void:
	_pts.append(at)
	_up.append(up)
	if at.distance_to(_pts[0]) > _pts[_far].distance_to(_pts[0]):
		_far = _pts.size() - 1


## He flies back without having landed: the way out was one flight, the way back is the next.
func _turned() -> bool:
	if _pts.size() < MAX_POINTS and _pts[_far].distance_to(_pts[0]) - _pts[-1].distance_to(_pts[0]) < TURNED:
		return false
	var cut := _far if _pts.size() < MAX_POINTS else _pts.size() - 1
	var rest := _pts.slice(cut)
	var rest_up := _up.slice(cut)
	_pts = _pts.slice(0, cut + 1)
	_up = _up.slice(0, cut + 1)
	var new := _close()
	for i in rest.size():
		_note(rest[i], rest_up[i])
	return new


func _close() -> bool:
	var pts := _pts
	var up := _up
	_pts = PackedVector2Array()
	_up = PackedFloat32Array()
	_far = 0
	if pts.size() < 3:
		return false
	for l in legs:
		l["w"] = float(l["w"]) * FADE
	var n := PackedFloat32Array()
	for p in pts:
		var sum := 1.0
		for l in legs:
			if _passes(l["pts"], p):
				sum += float(l["w"])
		n.append(sum)
	legs.append({"w": 1.0, "pts": pts, "up": up, "n": n})
	if legs.size() > MAX_LEGS:
		legs.pop_front()
	return true


static func _passes(way: PackedVector2Array, p: Vector2) -> bool:
	var i := 0
	while i < way.size() - 1:
		# points lie STEP or a little more apart: from one far off, the next few cannot be near either
		var off := way[i].distance_to(p)
		if off > 3.0 * STEP:
			i += maxi(1, int((off - 2.0 * STEP) / (STEP * 1.2)))
			continue
		if Geometry2D.get_closest_point_to_segment(p, way[i], way[i + 1]).distance_to(p) < SAME_WAY:
			return true
		i += 1
	return false


func _land(at: Vector2) -> void:
	var here := {}
	for p in places:
		p["n"] = float(p["n"]) * PLACE_FADE
		if here.is_empty() and at.distance_to(p["at"]) < SAME_PLACE:
			here = p
	if here.is_empty():
		here = {"at": at, "n": 0.0}
		places.append(here)
	here["n"] = float(here["n"]) + 1.0
	here["at"] = at
	places = places.filter(func(p: Dictionary) -> bool: return float(p["n"]) > 0.2)


# --- what they make of it -------------------------------------------------------------------------------------
## Everything they have noticed, the best known first: {kind: "route" or "landing", at, up, known: enough to wait there}.
## `ok`: (Vector2) -> bool, stretches nobody waits at. Of a route the best known point of each flight; `others`: the
## rest of the stretch known as well, the nearest first.
func noticed(ok := Callable()) -> Array:
	var out: Array = []
	for p in places:
		if float(p["n"]) >= PLACE_SEEN:
			out.append({"kind": "landing", "at": p["at"], "up": 0.0, "known": float(p["n"]) >= PLACE_KNOWN,
				"rank": float(p["n"]) / PLACE_KNOWN})
	for l in legs:
		var same := route_points(l, ok)
		if not same.is_empty():
			var best := same[0]
			var n := float(l["n"][best]) * float(l["w"])
			if n >= ROUTE_SEEN:
				out.append({"kind": "route", "at": l["pts"][best], "up": l["up"][best], "known": n >= ROUTE_KNOWN, "rank": n / ROUTE_KNOWN,
					"others": same.slice(1).map(func(i: int) -> Vector2: return l["pts"][i])})
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return a["rank"] > b["rank"])
	return out


## The points of flight `l` passed most often, the one in the middle of them first, then outwards.
static func route_points(l: Dictionary, ok := Callable()) -> Array[int]:
	var pts: PackedVector2Array = l["pts"]
	var n: PackedFloat32Array = l["n"]
	var top := 0.0
	var same: Array[int] = []
	for i in pts.size():
		if n[i] < top - 0.01 or pts[i].distance_to(pts[0]) < NEAR_END or pts[i].distance_to(pts[-1]) < NEAR_END \
				or (ok.is_valid() and not ok.call(pts[i])):
			continue
		if n[i] > top + 0.01:
			top = n[i]
			same.clear()
		same.append(i)
	var middle := same[same.size() / 2] if not same.is_empty() else 0
	same.sort_custom(func(a: int, b: int) -> bool: return absi(a - middle) < absi(b - middle))
	return same


# --- from one battle to the next --------------------------------------------------------------------------------
func to_data() -> Dictionary:
	var l: Array = legs.map(func(x: Dictionary) -> Dictionary:
		var flat: Array = []
		for i in (x["pts"] as PackedVector2Array).size():
			var p: Vector2 = x["pts"][i]
			flat.append_array([roundi(p.x), roundi(p.y), roundi(x["up"][i]), snappedf(x["n"][i], 0.01)])
		return {"w": snappedf(x["w"], 0.001), "pts": flat})
	return {"version": VERSION, "legs": l, "places": places.map(func(p: Dictionary) -> Array:
		return [roundi(p["at"].x), roundi(p["at"].y), snappedf(p["n"], 0.001)])}


func from_data(d: Dictionary) -> void:
	legs.clear()
	places.clear()
	if int(d.get("version", 0)) != VERSION:
		return
	for x: Dictionary in d["legs"]:
		var l := {"w": float(x["w"]) * OLD, "pts": PackedVector2Array(), "up": PackedFloat32Array(), "n": PackedFloat32Array()}
		var flat: Array = x["pts"]
		for i in flat.size() / 4:
			l["pts"].append(Vector2(flat[i * 4], flat[i * 4 + 1]))
			l["up"].append(float(flat[i * 4 + 2]))
			l["n"].append(float(flat[i * 4 + 3]))
		if (l["pts"] as PackedVector2Array).size() > 2 and float(l["w"]) > 0.1:
			legs.append(l)
	for p: Array in d["places"]:
		places.append({"at": Vector2(p[0], p[1]), "n": float(p[2]) * OLD})


static func path(map: String) -> String:
	return "user://habits_%s.json" % map


func save(map: String) -> void:
	var f := FileAccess.open(path(map), FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(to_data()))


func load_from(map: String) -> void:
	if not FileAccess.file_exists(path(map)):
		return
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(path(map)))
	if d is Dictionary:
		from_data(d)
