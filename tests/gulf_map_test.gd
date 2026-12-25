extends SceneTree
## The Gulf War map (Kuwait, 1991): godot --headless --path . --script res://tests/gulf_map_test.gd
## 1. Switching maps: every table changes and changes back, and each map has its own campaign.
## 2. The layout: places inside the map, dry, flat, outside the FOB's safe radius, on roads; no
##    berm across a road; sections join up.
## 3. The missions of both maps name landing zones and sites of their own map.
## 4. The game: free flight and each Gulf mission start on the desert map with its fighters,
##    oil fires and buildings, and an Afghan mission still gets the valley.

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var kept := GameSettings.map()
	_switching()
	_layout()
	_missions()
	GameSettings.map_id = "gulf"          # not saved: only this run
	await _free_flight()
	for m: Dictionary in MissionDefs.all():
		if m.get("map", "") == "gulf":
			await _mission(m["id"], true)
	await _mission("first_light", false)
	MissionDirector.selected = ""
	GameSettings.map_id = kept
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _switching() -> void:
	MapLayout.use("zarghun")
	var valley := [MapLayout.OBJECTIVE, MapLayout.VILLAGES, MapLayout.SITES, MapLayout.CAPITALS, MapLayout.LANDING_ZONES, MapLayout.ROADS]
	var valley_save := CampaignState.save_path()
	MapLayout.use("gulf")
	var gulf := [MapLayout.OBJECTIVE, MapLayout.VILLAGES, MapLayout.SITES, MapLayout.CAPITALS, MapLayout.LANDING_ZONES, MapLayout.ROADS]
	var differ := true
	for k in range(1, valley.size()):       # both maps start with the first position to take in the same spot
		differ = differ and valley[k] != gulf[k]
	_check("the Gulf map swaps every table", differ and MapLayout.desert())
	_check("each map has its own campaign save", CampaignState.save_path() != valley_save and valley_save == "user://campaign.json")
	var c := CampaignState.fresh(MapLayout.SITES)
	_check("a campaign over Kuwait has all %d positions" % MapLayout.SITES.size(), c.total() == MapLayout.SITES.size())
	MapLayout.use("no such map")
	_check("an unknown map is the valley", MapLayout.current == "zarghun" and MapLayout.SITES == valley[2])


func _layout() -> void:
	MapLayout.use("gulf")
	var t := Terrain.new()
	MapLayout.apply(t)
	t.prepare()
	var half := t.size * 0.5 - 300.0
	var places := []
	for s in MapLayout.SITES:
		places.append([s["name"], s["center"]])
	for lz in MapLayout.LANDING_ZONES:
		places.append([lz["name"], lz["center"]])
	for c in MapLayout.CAPITALS:
		for p in c["pads"]:
			places.append(["%s pad" % c["name"], p])
	places.append(["Reaper 2-2", MissionDefs.BURGAN_CRASH])
	places.append(["medevac fallback", Vector2(-1500, 600)])
	places.append(["CSAR fallback", Vector2(1800, 900)])
	var outside := []
	var wet := []
	var rough := []
	for p in places:
		var c: Vector2 = p[1]
		if maxf(absf(c.x), absf(c.y)) > half:
			outside.append(p[0])
		var h0 := t.height(c.x, c.y)
		if h0 < Terrain.WATER_LEVEL + 1.0:
			wet.append(p[0])
		for k in 12:
			var q: Vector2 = c + Vector2.from_angle(TAU * k / 12.0) * 20.0
			if absf(t.height(q.x, q.y) - h0) > 1.5:
				rough.append(p[0])
				break
	_check("%d places inside the map %s" % [places.size(), outside], outside.is_empty())
	_check("all dry %s" % [wet], wet.is_empty())
	_check("all flat within 20 m %s" % [rough], rough.is_empty())
	var near := MapLayout.SITES.filter(func(s: Dictionary) -> bool: return (s["center"] as Vector2).distance_to(MapLayout.FOB) < MapLayout.SAFE_RADIUS)
	_check("no enemy position within %d m of the FOB" % MapLayout.SAFE_RADIUS, near.is_empty())
	var off_road := MapLayout.VILLAGES.filter(func(v: Dictionary) -> bool: return t.distance_to_road(v["center"], 200.0) > 150.0)
	_check("every town is on a road", off_road.is_empty())
	var lit := MapLayout.LANDING_ZONES.filter(func(lz: Dictionary) -> bool: return GulfLayout.near_fire(lz["center"], 100.0))
	_check("no landing zone in a burning well", lit.is_empty())
	# a road is drivable: no step steeper than 1 in 3 along it, so no berm lies across one
	var steep := 0.0
	var where := Vector2.ZERO
	var sunk := 0
	for r: PackedVector2Array in t.roads:
		for k in range(1, r.size()):
			if maxf(absf(r[k].x), absf(r[k].y)) > half + 250.0:
				continue
			var a := t.height(r[k - 1].x, r[k - 1].y)
			var b := t.height(r[k].x, r[k].y)
			if b < Terrain.WATER_LEVEL:
				sunk += 1
			var g := absf(b - a) / maxf(1.0, r[k].distance_to(r[k - 1]))
			if g > steep:
				steep = g
				where = r[k]
	_check("roads are drivable (steepest %.2f at %s)" % [steep, where], steep < 0.4)
	_check("no road runs under the sea", sunk == 0)
	# the oil field's furniture: clear of the roads, the fires, the pools and each other
	var pumps := []
	for p: Vector2 in GulfLayout.PUMP_JACKS + [GulfLayout.TANK_FARM]:
		var room := 85.0 if p == GulfLayout.TANK_FARM else 14.0
		if t.distance_to_road(p, 200.0) < room or GulfLayout.near_fire(p, 60.0) \
				or GulfLayout.OIL_LAKES.any(func(l: Array) -> bool: return (l[0] as Vector2).distance_to(p) < float(l[1]) + 12.0) \
				or MapLayout.LANDING_ZONES.any(func(l: Dictionary) -> bool: return (l["center"] as Vector2).distance_to(p) < 60.0) \
				or MapLayout.VILLAGES.any(func(v: Dictionary) -> bool: return (v["center"] as Vector2).distance_to(p) < float(v["radius"]) + room):
			pumps.append(p)
	_check("pump jacks and tanks stand clear %s" % [pumps], pumps.is_empty())
	_pump_jack()
	var a := t.make_section(9, 13)
	var b := t.make_section(10, 13)
	var same := true
	for j in t.row:
		same = same and is_equal_approx(a[j * t.row + t.row - 1], b[j * t.row])
	_check("neighbouring sections share their edges", same)
	var worst := 0.0        # the section's quick way of adding berms and the plain one agree
	for q: Vector2 in GulfLayout.BERM_LINE:
		for k in 9:
			var gp := ((q + Vector2(k * 7.0 - 28.0, k * 9.0 - 36.0)) / t.cell).round() * t.cell
			if maxf(absf(gp.x), absf(gp.y)) < half and t.distance_to_road(gp, 60.0) > 50.0:
				worst = maxf(worst, absf(t.height(gp.x, gp.y) - t.point_height(gp.x, gp.y)))
	_check("the berms are the same near and far (%.3f m)" % worst, worst < 0.01)
	_check("Kuwait Bay and the Gulf are water, the west is not",
		t.height(4000, -2200) < Terrain.WATER_LEVEL and t.height(5900, 1500) < Terrain.WATER_LEVEL and t.height(-4000, 0) > 0.0)
	_check("the Mutla Ridge stands over Al Jahra (%.0f m)" % (t.height(1330, -3420) - t.height(2250, -2050)),
		t.height(1330, -3420) - t.height(2250, -2050) > 50.0)


## Round one turn of the crank the beam rocks, the rod follows the head and the arms keep hold of
## the beam's tail.
func _pump_jack() -> void:
	var j := PumpJack.new()
	j.running = false
	root.add_child(j)
	var low := INF
	var high := -INF
	var gap := 0.0
	for k in 48:
		j.pose(TAU * k / 48.0)
		var clamp_y := j._rod.position.y + (2.88 - 0.99) * PumpJack.SCALE
		low = minf(low, clamp_y)
		high = maxf(high, clamp_y)
		var tail: Vector3 = j._beam.transform * Vector3(PumpJack.TAIL.x, PumpJack.TAIL.y, 0.0)
		gap = maxf(gap, absf(Vector2(tail.x - j._pitman.position.x, tail.y - j._pitman.position.y).length() - PumpJack.PITMAN))
	_check("the pump jack strokes (%.1f to %.1f m) and its arms stay joined (%.3f m)" % [low, high, gap],
		high - low > 1.5 and low > 1.0 and high < j._beam.position.y and gap < 0.01)
	j.free()


func _missions() -> void:
	var bad := []
	for m: Dictionary in MissionDefs.all():
		MapLayout.use(m.get("map", MapLayout.DEFAULT))
		var sites := MapLayout.SITES.map(func(s: Dictionary) -> String: return s["name"])
		for s: String in m.get("sites", []):
			if not sites.has(s):
				bad.append([m["id"], s])
		for o: Dictionary in m["objectives"]:
			if o.has("site") and not sites.has(o["site"]):
				bad.append([m["id"], o["site"]])
			if o["type"] == "insert":
				var hit: bool = (MapLayout.LANDING_ZONES + m.get("zones", [])).any(func(l: Dictionary) -> bool: return (l["center"] as Vector2).distance_to(o["at"]) < 1.0)
				if not hit and str(o["text"]).contains("LZ"):
					bad.append([m["id"], o["text"]])
	_check("missions only name places of their own map %s" % [bad], bad.is_empty())


func _start(id: String) -> Node3D:
	MissionDirector.selected = id
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 90:
		await physics_frame
	return world


func _stop(world: Node3D) -> void:
	world.queue_free()
	for i in 3:
		await process_frame


func _free_flight() -> void:
	var world := await _start("")
	var battle: Battlefield = world.get_node("Battlefield")
	_check("free flight is over Kuwait", MapLayout.current == "gulf" and (world.terrain as Terrain).desert)
	_check("the oil wells burn", world.find_children("*", "OilFires", true, false).size() == 1 \
		or world.get_children().any(func(n: Node) -> bool: return n is OilFires))
	_check("%d positions to take" % battle._site_names.size(), battle._site_names.size() >= MapLayout.SITES.size())
	var pool: MotorPool = battle.motor_pool
	var kinds := pool.vehicles.map(func(v: VehicleBrain) -> String: return v.kind)
	_check("T-72s, one Scud launcher and Humvees are out there (%d, %d, %d)" % [kinds.count("t72"), kinds.count("scud"), kinds.count("humvee")],
		kinds.count("t72") == 6 and kinds.count("scud") == 1 and kinds.count("humvee") == 1 and not kinds.has("matv"))
	_check("a Shilka at Al Jahra, Kuwait City and Ali Al Salem (%d)" % kinds.count("zsu234"), kinds.count("zsu234") == 3)
	var stuck := []
	for v: VehicleBrain in pool.vehicles:
		var room := float(v.stat("width")) * 0.5
		for k in 5:           # along its length: not in a wall
			var p := v.pos + v.forward() * float(v.stat("length")) * (k * 0.25 - 0.5) * 0.9 + Vector3(0, 1.2, 0)
			if battle.world_obstacles.any(func(b: AABB) -> bool: return b.grow(room * 0.6).has_point(p)):
				stuck.append([v.kind, v.pos])
				break
		for u: VehicleBrain in pool.vehicles:
			if u.id > v.id and u.pos.distance_to(v.pos) < (float(u.stat("length")) + float(v.stat("width"))) * 0.5:
				stuck.append([v.kind, u.kind, v.pos])
	_check("no vehicle is parked in a wall or another vehicle %s" % [stuck], stuck.is_empty())
	_check("the Black Hawk stands on the pad", absf(world.get_node("BlackHawk").global_position.y) < 6.0)
	_check("buildings to hit (%d obstacles)" % battle.world_obstacles.size(), battle.world_obstacles.size() > 800)
	var t: Terrain = world.terrain
	_check("the airfield is level", absf(t.height(-3000, -2620) - t.height(-1800, -2620)) < 1.0)
	await _stop(world)


func _mission(id: String, gulf: bool) -> void:
	var world := await _start(id)
	var battle: Battlefield = world.get_node("Battlefield")
	_check("mission %s: on the right map" % id, MapLayout.desert() == gulf)
	var d: Dictionary = MissionDefs.find(id)
	for s: String in d.get("sites", []):
		var n := battle._enemies_left(battle._site_names.find(s))
		_check("  fighters at %s (%d)" % [s, n], n > 0)
	if d.has("csar"):
		_check("  the downed crew is waiting", battle.group_of.values().count("Crew") == int(d["csar"]["crew"]))
	await _stop(world)


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1
