class_name DefensePlan
extends RefCounted
## The Defense mode's plan as plain data: the eight NATO positions, the three roads the Soviets can come
## down (data/germany/defense.json, made by tools/germany/defense_routes.gd) and what each wave brings.
## No scene nodes, so it ports to Unity as a plain class. The times are first values to tune.

const FILE := "res://data/germany/defense.json"
const PREPARE := 900.0               # s before the first attack
const MANY_MISSILES := 3            # of ARMOUR_KILLERS at one position
## What stops a tank there, and what stops an aircraft (with the Stinger teams).
const ARMOUR_KILLERS := ["tow", "m2", "leo2", "marder"]
const SKY_GUNS := ["m167", "gepard"]
## Theirs: tanks, and what carries infantry and missiles.
const TANKS := ["t80bv", "t64b"]
const CARRIERS := ["bmp2", "bmp1"]
const LULL := 360.0                  # s between two waves
const OVERTIME := 180.0              # s a fight for a position may go on after its wave's time is up
const GATES := 600.0                 # s the same for a column with no position of ours left before Fulda

## The three attacks. steps: how many positions down its road a column may take (Fulda counts as one). column: the
## vehicles, in the order they drive; `side`: a second column on another road. air: [kind, number, m out, s after
## the start]. guns: the artillery behind the border opens fire. say: what the radio calls it.
const WAVES := [
	{"name": "RECONNAISSANCE", "seconds": 300.0, "steps": 1, "say": "SCOUTS WITH TWO HINDS",
		"column": ["brdm2", "brdm2", "btr70", "btr70"], "air": [["mi24v", 2, 6000.0, 40.0], ["su17", 1, 11000.0, 110.0]], "guns": false},
	{"name": "TANK ATTACK", "seconds": 480.0, "steps": 2, "say": "TANKS, INFANTRY AND JETS",
		"column": ["t64b", "bmp1", "t64b", "bmp2", "bmp1", "zsu234"], "air": [["su25", 2, 11000.0, 20.0], ["su17", 1, 11000.0, 75.0], ["mig29", 2, 9000.0, 130.0], ["mi24v", 2, 6000.0, 170.0]], "guns": true},
	{"name": "MAIN ATTACK", "seconds": 600.0, "steps": 3, "say": "EVERYTHING THEY HAVE, ON TWO ROADS",
		"column": ["t80bv", "t80bv", "bmp2", "t64b", "bmp2", "t80bv", "bmp1", "zsu234", "sa8"], "side": ["brdm2", "btr70", "btr70", "bmp1"],
		"air": [["su24", 2, 11000.0, 15.0], ["mig29", 2, 9000.0, 45.0], ["mi24v", 2, 6000.0, 120.0], ["su17", 1, 11000.0, 200.0], ["mi24v", 2, 6000.0, 330.0],
			["mig29", 2, 9000.0, 380.0], ["su25", 2, 11000.0, 420.0]], "guns": true},
]
## The artillery on the far side of the border: kind and place.
const BATTERY := [["bm21", Vector2(20650, -14620)], ["akatsiya", Vector2(20720, -14700)], ["d30", Vector2(20780, -14650)], ["zsu234", Vector2(20600, -14740)]]
const ROAD_NAMES := {"north": "NORTH ROAD", "centre": "CENTRE ROAD", "south": "SOUTH ROAD"}

## What is there to give out: how many of each the whole battle long. The aircraft that bring it are the other limit.
## f15: two fighters over the position. tornado: at the guns behind the border, or the column. rf4: photographs of the
## column, which the corps artillery fires at once the jet is back.
## by: which AI aircraft carry it (AlliedLift), "road": it drives, "air": aircraft that attack.
const ORDERS := {
	"squad": {"name": "RIFLE SQUAD", "count": 10, "by": ["uh60", "ch53"]},
	"tow": {"name": "TOW TEAM", "count": 6, "by": ["uh60", "ch53"]},
	"stinger": {"name": "STINGER TEAM", "count": 5, "by": ["uh60", "ch53"]},
	"gun": {"name": "M102 HOWITZER", "count": 4, "by": ["ch53", "uh60"]},
	"vulcan": {"name": "VULCAN GUN", "count": 3, "by": ["ch53", "uh60"]},
	"ammo": {"name": "AMMUNITION", "count": 12, "by": ["uh60", "ch53"]},
	"bradley": {"name": "M2 BRADLEY", "count": 3, "by": ["road"]},
	"leopard": {"name": "LEOPARD 2", "count": 2, "by": ["road"]},
	"marder": {"name": "MARDER", "count": 2, "by": ["road"]},
	"gepard": {"name": "GEPARD", "count": 2, "by": ["road"]},
	"m109": {"name": "M109 HOWITZER", "count": 2, "by": ["road"]},
	"c130": {"name": "C-130: GUN + AMMO", "count": 4, "by": ["c130"]},
	"para": {"name": "12 PARATROOPERS", "count": 3, "by": ["c130"]},
	"cobra": {"name": "2 COBRAS", "count": 3, "by": ["air"]},
	"a10": {"name": "2 A-10", "count": 2, "by": ["air"]},
	"f15": {"name": "2 F-15", "count": 3, "by": ["air"]},
	"tornado": {"name": "2 TORNADOS", "count": 2, "by": ["air"]},
	"rf4": {"name": "RF-4C", "count": 3, "by": ["air"]},
}

static var positions: Array = []     # {name, road, center: Vector2, along: m down its road}, from the border inwards
static var towns: Array = []         # the same and "walls": the towns on the roads between them, with a few men each (TownPost)
static var roads := {}               # id -> PackedVector2Array from the border to Fulda
static var _marks := {}              # id -> metres down the road of each of its points


## Attack `w` after the Soviets have looked at the position it meets first, `name`, with `anti_tank` ARMOUR_KILLERS
## and `anti_air` Stinger teams and SKY_GUNS. They answer the weakest point, one change an attack: a heavier vehicle in
## front where nothing stops a tank, another Hind where nothing shoots at them, more infantry and shells against many
## missiles. "why": what they saw, for the radio and the map.
static func adapted(w: Dictionary, name: String, anti_tank: int, anti_air: int) -> Dictionary:
	var out := w.duplicate(true)
	var column: Array = out["column"]
	if anti_tank == 0:
		var light := column.find_custom(func(k: String) -> bool: return k in CARRIERS)
		column[light if light >= 0 else column.find("btr70")] = "t80bv" if light >= 0 else "bmp1"
		out["why"] = "NO TOW AT %s, HEAVIER ARMOUR COMES" % name
	elif anti_air == 0:
		for a: Array in out["air"]:
			if a[0] == "mi24v":
				a[1] = int(a[1]) + 1
				break
		out["why"] = "NO STINGERS AT %s, ONE MORE HIND COMES" % name
	elif anti_tank >= MANY_MISSILES and column.filter(func(k: String) -> bool: return k in TANKS).size() > 1:
		column[column.rfind_custom(func(k: String) -> bool: return k in TANKS)] = "bmp2"
		out["heavy"] = true
		out["why"] = "MANY TOW AT %s, MORE INFANTRY AND SHELLS COME" % name
	return out


## Attack `w` when a captured pilot has talked (`know`, Interrogation.knowledge): their guns fire in every attack, and
## with what he said about the air defence another Hind comes.
static func informed(w: Dictionary, know: Dictionary) -> Dictionary:
	var out := w.duplicate(true)
	out["guns"] = true
	if know.get("air", false):
		for a: Array in out["air"]:
			if a[0] == "mi24v":
				a[1] = int(a[1]) + 1
				out["say"] = String(out["say"]).replace("TWO HINDS", "THREE HINDS")
				break
	return out


static func load_ground() -> void:
	if not positions.is_empty():
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(FILE))
	for id: String in d["roads"]:
		var way := PackedVector2Array()
		for p: Array in d["roads"][id]:
			way.append(Vector2(p[0], p[1]))
		roads[id] = way
		var marks := PackedFloat32Array([0.0])
		for i in way.size() - 1:
			marks.append(marks[i] + way[i].distance_to(way[i + 1]))
		_marks[id] = marks
	for p: Dictionary in d["positions"]:
		positions.append({"name": p["name"], "road": p["road"], "center": Vector2(p["x"], p["z"]), "along": float(p["along"])})
	for p: Dictionary in d["towns"]:
		towns.append({"name": p["name"], "road": p["road"], "center": Vector2(p["x"], p["z"]), "along": float(p["along"]),
			"walls": (p["walls"] as Array).map(func(q: Array) -> Vector2: return Vector2(q[0], q[1]))})


# --- along a road ------------------------------------------------------------------------------------------
static func length(road: String) -> float:
	return _marks[road][-1]


## The point `s` metres down `road`.
static func at(road: String, s: float) -> Vector2:
	var way: PackedVector2Array = roads[road]
	var marks: PackedFloat32Array = _marks[road]
	if s <= 0.0:
		return way[0]
	var i := marks.bsearch(s)
	if i >= way.size():
		return way[-1]
	return way[i - 1].lerp(way[i], (s - marks[i - 1]) / maxf(marks[i] - marks[i - 1], 0.01))


## The points of `road` between `from` and `to` metres, both ends with it (backwards if `to` is less).
static func stretch(road: String, from: float, to: float) -> PackedVector2Array:
	var lo := minf(from, to)
	var hi := maxf(from, to)
	var out := PackedVector2Array([at(road, lo)])
	var way: PackedVector2Array = roads[road]
	var marks: PackedFloat32Array = _marks[road]
	for i in way.size():
		if marks[i] > lo + 1.0 and marks[i] < hi - 1.0:
			out.append(way[i])
	out.append(at(road, hi))
	if to < from:
		out.reverse()
	return out


## The positions on `road`, from the border inwards (indices into `positions`).
static func on_road(road: String) -> Array[int]:
	var out: Array[int] = []
	for i in positions.size():
		if positions[i]["road"] == road:
			out.append(i)
	return out
