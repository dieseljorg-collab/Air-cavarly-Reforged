class_name GermanyLayout
extends RefCounted
## The Cold War map: the Fulda Gap in the autumn of 1988, 37 x 37 km at real scale, from Fulda in
## the south-west to Point Alpha and Geisa behind the inner German border in the north-east.
## World (0, 0) is the main pad of Sickels Army Airfield. The ground, roads, houses and border are
## in GermanyData; this holds the named places (data/germany/fulda.json, from tools/germany) in the
## same form as MapLayout's tables.

const PLACES := "res://data/germany/fulda.json"
## Nobody holds it: where a squad would walk to from the airfield, for code that needs a spot.
const OBJECTIVE := Vector2(900, -900)
## The two air bases. `base` is the middle of the helicopter pad, `level` the height of their level
## ground, `runway_yaw` turns the runway's direction from east (counter-clockwise). tools/germany/build_map.py
## levels the ground, leads the roads round it and must have the same numbers. The real runway of
## Sickels was 600 m: too short for jets, so here it runs on westwards over the fields. The Soviet
## airfield is invented: open farmland near Oechsen, 7 km behind the border.
const AIRFIELDS := {
	"nato": {"name": "SICKELS", "base": Vector2(0, 0), "level": 0.0, "runway_centre": Vector2(-350, 145.3),
		"runway_length": 1800.0, "runway_width": 40.0, "runway_yaw": 0.079},
	"soviet": {"name": "OECHSEN", "base": Vector2(28298, -23627), "level": 76.0, "runway_centre": Vector2(28746, -23920),
		"runway_length": 2000.0, "runway_width": 45.0, "runway_yaw": 1.1519},
}
## Radar domes on the Wasserkuppe, the Rhoen's highest hill.
const RADOMES := [Vector2(21560, 4715), Vector2(21625, 4690), Vector2(21690, 4735), Vector2(21600, 4775)]
const TOWER := Vector2(-189, -143)            # where the airfield's control tower still stands

static var villages: Array = []
static var landing_zones: Array = []
static var roads: Array = []                  # the Autobahn and the federal roads, as control points
const APPROACH := 900.0
static var strip := {}                        # the highway strip: a, b (its ends), grade, h0
static var alpha := Vector2.ZERO              # Observation Post Alpha
static var watchtowers: Array = []            # [x, z, kind]
static var border: Array = []                 # Array of PackedVector2Array


static func load_places() -> void:
	if not villages.is_empty():
		return
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(PLACES))
	for p: Dictionary in d["places"]:
		var pop := float(p["pop"])
		if p["kind"] in ["town", "village", "locality"] or pop > 0.0:
			villages.append({"name": p["name"], "center": Vector2(p["x"], p["z"]), "radius": clampf(sqrt(pop) * 6.0, 120.0, 1500.0), "style": "german"})
	for z: Dictionary in d["lzs"]:
		landing_zones.append({"name": z["name"], "center": Vector2(z["x"], z["z"])})
	for r: Dictionary in d["roads"]:
		roads.append((r["points"] as Array).map(func(q: Array) -> Vector2: return Vector2(q[0], q[1])))
	var s: Dictionary = d["strip"]
	strip = {"a": Vector2(s["a"][0], s["a"][1]), "b": Vector2(s["b"][0], s["b"][1]), "grade": s["grade"], "h0": s["h0"]}
	alpha = Vector2(d["alpha"][0], d["alpha"][1])
	watchtowers = d["watchtowers"]
	for l: Array in d["border"]:
		var line := PackedVector2Array()
		for q: Array in l:
			line.append(Vector2(q[0], q[1]))
		border.append(line)


## Where an aeroplane starts its take-off, at the end nearer the parking areas: [position, heading in degrees].
static func runway_start(side := "nato") -> Array:
	var f: Dictionary = AIRFIELDS[side]
	var along := runway_along(side)
	var p := runway_spot(side, 14.0 - float(f["runway_length"]) * 0.5, 0.0)
	return [Vector3(p.x, f["level"], p.y), rad_to_deg(atan2(along.x, -along.y))]


static func runway_along(side: String) -> Vector2:
	var yaw: float = AIRFIELDS[side]["runway_yaw"]
	return Vector2(cos(yaw), -sin(yaw))


## The place `u` m along the runway from its middle and `v` m to the right of it. Both bases have
## their taxiway and parking on the left (v < 0).
static func runway_spot(side: String, u: float, v: float) -> Vector2:
	var d := runway_along(side)
	return (AIRFIELDS[side]["runway_centre"] as Vector2) + d * u + Vector2(-d.y, d.x) * v


## Is `p` on that base's runway or the taxiway beside it?
static func on_runway(p: Vector2, side := "nato") -> bool:
	var d := runway_along(side)
	var o := p - (AIRFIELDS[side]["runway_centre"] as Vector2)
	var v := o.dot(Vector2(-d.y, d.x))
	return absf(o.dot(d)) < float(AIRFIELDS[side]["runway_length"]) * 0.5 + 70.0 and v > -90.0 and v < 35.0


## Is `p` under the landing approach to one end of the highway strip? APPROACH m long, wider further out.
static func on_approach(p: Vector2) -> bool:
	if strip.is_empty():
		return false
	var a: Vector2 = strip["a"]
	var b: Vector2 = strip["b"]
	var d := (b - a).normalized()
	var s := (p - a).dot(d)
	var out := maxf(-s, s - a.distance_to(b))         # m beyond the nearer end
	return out > -60.0 and out < APPROACH and absf((p - a).cross(d)) < 42.0 + maxf(out, 0.0) * 0.03


static func near_strip(p: Vector2, reach: float) -> bool:
	if strip.is_empty():
		return false
	return Geometry2D.get_closest_point_to_segment(p, strip["a"], strip["b"]).distance_to(p) < reach + APPROACH + 80.0


## Height of the highway strip's surface `s` metres along it from end a.
static func strip_height(s: float) -> float:
	return float(strip["h0"]) + float(strip["grade"]) * s


## Metres from the border at (x, z): positive in the East.
static func east_of_border(p: Vector2) -> float:
	var best := INF
	var side := 0.0
	for line: PackedVector2Array in border:
		for i in line.size() - 1:
			var q := Geometry2D.get_closest_point_to_segment(p, line[i], line[i + 1])
			var d := p.distance_to(q)
			if d < best:
				best = d
				side = (line[i + 1] - line[i]).cross(p - line[i])
	return best * signf(side)
