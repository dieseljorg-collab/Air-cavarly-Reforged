extends SceneTree
## The Cold War map (Fulda Gap): godot --headless --path . --script res://tests/germany_map_test.gd
## 1. The places: without fighting nobody holds them, with fighting the Soviets do, on ground that fits.
## 2. The data: sections join up, the airfield, runway and highway strip are level and clear, roads lie
##    on the ground, named places are on the map, the border has the right towns on each side.
## 3. The game without enemies: streams while an aircraft crosses the map without keeping
##    everything, houses and trees can be hit, and the border's far end is as well built as the base.

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["ok  " if ok else "FAIL", what, "  (%s)" % detail if detail != "" else ""])
	if not ok:
		fails += 1


func _main() -> void:
	var kept := GameSettings.enemies()
	_places()
	_data()
	GameSettings.with_enemies = false       # not saved: only this run
	MissionDirector.selected = ""
	await _game()
	GameSettings.with_enemies = true
	await _fighting()
	GameSettings.with_enemies = kept
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _places() -> void:
	MapLayout.use(false)
	_check("without fighting there are the map's places and nobody on them", MapLayout.VILLAGES.size() > 200 and MapLayout.LANDING_ZONES.size() == 8
		and MapLayout.SITES.is_empty() and MapLayout.CAPITALS.is_empty() and MapLayout.peaceful(), "%d places" % MapLayout.VILLAGES.size())
	MapLayout.use(true)
	_check("with fighting the Soviets hold some of them", not MapLayout.peaceful() and MapLayout.SITES.size() == 14 and MapLayout.CAPITALS.size() == 2
		and MapLayout.LANDING_ZONES.size() == 20)
	var t := Terrain.new()
	MapLayout.apply(t)
	t.prepare()
	var bad := []
	var far := 0
	for s: Dictionary in MapLayout.SITES:
		var c: Vector2 = s["center"]
		far += 1 if c.distance_to(MapLayout.FOB) > 3000.0 else 0
		if c.distance_to(MapLayout.FOB) < MapLayout.SAFE_RADIUS + 50.0:
			bad.append("%s is too near the base" % s["name"])
		if s["kind"] == "village" and GermanyTowns.boxes(t, c, 100.0).size() < 20:
			bad.append("%s has no houses" % s["name"])
		if t.germany.cover_at(c.x, c.y) == GermanyData.Cover.WATER:
			bad.append("%s is in the water" % s["name"])
	_check("villages among houses, clear of the base", bad.is_empty(), str(bad))
	_check("most of the fighting is further out", far >= 8, "%d sites beyond 3 km" % far)
	for z: Dictionary in GermanyBattle.LANDING_ZONES:
		if not _flat(t, z["center"], 20.0, 2.0):
			bad.append(z["name"])
	for cap: Dictionary in MapLayout.CAPITALS:
		for p: Vector2 in cap["pads"] + [cap["lift_pad"], cap["gunship_pad"]]:
			if not _flat(t, p, 10.0, 1.5):
				bad.append("%s pad %s" % [cap["name"], p])
	_check("landing zones and heliports are level and clear of houses", bad.is_empty(), str(bad))


func _flat(t: Terrain, c: Vector2, r: float, most: float) -> bool:
	for k in 12:
		var q := c + Vector2.from_angle(TAU * k / 12.0) * r
		if absf(t.height(q.x, q.y) - t.height(c.x, c.y)) > most:
			return false
	return GermanyTowns.boxes(t, c, r).is_empty()


## The game with enemies: the far positions sleep until an aircraft comes near.
func _fighting() -> void:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 3:
		await process_frame
	var battle: Battlefield = world.get_node("Battlefield")
	var heli: Helicopter = world.get_node("BlackHawk")
	for n in [heli, battle, world.get_node("AirDefense")]:
		n.set_physics_process(false)
	_check("the Soviets wear their own uniform", battle.soldiers.filter(func(s: SoldierBrain) -> bool: return s.team == SoldierBrain.ENEMY).all(func(s: SoldierBrain) -> bool: return s.regular))
	_check("their helicopters stand at the two fields", world.get_node("EnemyAir").crews.size() == 7, "%d" % world.get_node("EnemyAir").crews.size())
	var before := battle.sleeping.size()
	_check("far sites are asleep", before >= 8, "%d" % before)
	var at: Vector2 = MapLayout.SITES[4]["center"]
	_check("Bimbach counts its fighters while asleep", battle._enemies_left(5) == 8 and battle.sleeping.has(4), "%d" % battle._enemies_left(5))
	heli.global_position = Vector3(at.x + 1500.0, 200.0, at.y + 1000.0)
	battle._update_active()
	var n := battle.soldiers.filter(func(s: SoldierBrain) -> bool: return s.team == SoldierBrain.ENEMY and battle._site_of.get(s.id, 0) == 5).size()
	_check("they turn up when the aircraft is near", n >= 6 and not battle.sleeping.has(4), "%d" % n)
	_check("sites further off still sleep", battle.sleeping.size() > 0 and battle.sleeping.size() < before, "%d" % battle.sleeping.size())
	world.queue_free()
	for i in 5:
		await process_frame


func _data() -> void:
	MapLayout.use(false)
	var t := Terrain.new()
	MapLayout.apply(t)
	t.prepare()
	var g := t.germany
	_check("37 km of sections", t.sections == 48 and t.size == 36864.0)
	# neighbours share their edge exactly
	var worst := 0.0
	for s: Vector2i in [Vector2i(8, 36), Vector2i(10, 24), Vector2i(34, 9), Vector2i(36, 40)]:
		var a: PackedFloat32Array = g.section(s.x, s.y)["heights"]
		var e: PackedFloat32Array = g.section(s.x + 1, s.y)["heights"]
		var d: PackedFloat32Array = g.section(s.x, s.y + 1)["heights"]
		for k in 65:
			worst = maxf(worst, maxf(absf(a[k * 65 + 64] - e[k * 65]), absf(a[64 * 65 + k] - d[k])))
	_check("sections join up", worst < 0.001, "%.3f m" % worst)
	# both airfields: level, clear and long enough for jets
	for side: String in GermanyLayout.AIRFIELDS:
		var f: Dictionary = GermanyLayout.AIRFIELDS[side]
		var lo := INF
		var hi := -INF
		var bare := true
		var half := float(f["runway_length"]) * 0.5
		for k in 41:
			for w: float in [-60.0, -20.0, 0.0, 20.0]:
				var p := GermanyLayout.runway_spot(side, lerpf(-half - 55.0, half + 55.0, k / 40.0), w)
				lo = minf(lo, t.height(p.x, p.y) - float(f["level"]))
				hi = maxf(hi, t.height(p.x, p.y) - float(f["level"]))
				bare = bare and g.cover_at(p.x, p.y) == GermanyData.Cover.BARE
		_check("%s: %d m of level, clear runway" % [f["name"], int(half * 2.0)], half >= 900.0 and lo > -0.1 and hi < 0.1 and bare, "%.2f to %.2f" % [lo, hi])
		# nothing under a landing 2 degrees flat on either approach, trees and roofs included
		var low := INF
		for end: float in [-1.0, 1.0]:
			for d in range(100, 2000, 40):
				for w: float in [-40.0, 0.0, 40.0]:
					var p := GermanyLayout.runway_spot(side, end * (half + d), w)
					var wood: bool = g.cover_at(p.x, p.y) in [GermanyData.Cover.CONIFER, GermanyData.Cover.BROAD]
					low = minf(low, float(f["level"]) + (d + 200.0) * tan(deg_to_rad(3.0)) - t.height(p.x, p.y) - (18.0 if wood else 0.0))
		_check("%s: both approaches are clear" % f["name"], low > 5.0, "%.0f m under a 3 degree approach" % low)
		var base: Vector2 = f["base"]
		_check("%s: the pad is level ground" % f["name"], absf(t.height(base.x, base.y) - float(f["level"])) < 0.1)
	# the highway strip
	var a: Vector2 = GermanyLayout.strip["a"]
	var b: Vector2 = GermanyLayout.strip["b"]
	var len := a.distance_to(b)
	var off := 0.0
	var trees := 0
	for k in 81:
		for w: float in [-18.0, 0.0, 18.0]:
			var d := (b - a) / len
			var p := a + d * len * k / 80.0 + Vector2(-d.y, d.x) * w
			off = maxf(off, absf(t.height(p.x, p.y) - GermanyLayout.strip_height(len * k / 80.0)))
			if g.cover_at(p.x, p.y) in [GermanyData.Cover.CONIFER, GermanyData.Cover.BROAD]:
				trees += 1
	_check("the highway strip is 1.6 km, even and clear", len > 1500.0 and off < 0.4 and trees == 0, "%.0f m, %.2f m off, %d in the woods" % [len, off, trees])
	# roads on the ground, bridges above it
	var n := 0
	var far := 0
	var decks := 0
	for s: Vector2i in [Vector2i(8, 33), Vector2i(11, 26), Vector2i(20, 20), Vector2i(35, 10), Vector2i(13, 35)]:
		var o := t.origin + Vector2(s) * 768.0
		for r: Dictionary in g.section(s.x, s.y)["roads"]:
			if int(r["cls"]) >= 20:
				continue
			for i in range(int(r["from"]), int(r["to"]) + 1):
				var p: Vector3 = r["pts"][i]
				var gap := p.y - t.height(p.x + o.x, p.z + o.y)
				if r["bridge"][i]:
					decks += 1
				else:
					n += 1
					far += 1 if absf(gap) > 1.5 else 0
	_check("roads lie on the ground", n > 1000 and far < n * 0.03, "%d of %d more than 1.5 m off, %d bridge samples" % [far, n, decks])
	_drawn_roads(t)
	# the coarse far grid agrees with the ground
	var gap := 0.0
	for k in 200:
		var p := t.origin + Vector2(fposmod(k * 977.0, 36000.0), fposmod(k * 1531.0, 36000.0)).snapped(Vector2(96, 96))
		gap = maxf(gap, absf(g.far_height(p.x, p.y) - t.height(p.x, p.y)))
	_check("the far ground is the same ground", gap < 0.1, "%.2f m" % gap)
	# places
	var half := Rect2(t.origin, Vector2(t.size, t.size)).grow(-300.0)
	var out := MapLayout.VILLAGES.filter(func(v: Dictionary) -> bool: return not half.has_point(v["center"]))
	_check("every place is on the map", out.size() < 4, str(out.map(func(v: Dictionary) -> String: return v["name"])))
	var side := func(name: String) -> float:
		for v: Dictionary in MapLayout.VILLAGES:
			if v["name"] == name:
				return GermanyLayout.east_of_border(v["center"])
		return NAN
	var geisa: float = side.call("Geisa")
	var fulda: float = side.call("Fulda")
	var rasdorf: float = side.call("Rasdorf")
	_check("Geisa is in the East; Fulda and Rasdorf in the West", geisa * fulda < 0.0 and fulda * rasdorf > 0.0, "%.0f, %.0f, %.0f m" % [geisa, fulda, rasdorf])
	_check("Point Alpha looks over the border from the West", GermanyLayout.east_of_border(GermanyLayout.alpha) * fulda > 0.0
		and absf(GermanyLayout.east_of_border(GermanyLayout.alpha)) < 150.0, "%.0f m" % GermanyLayout.east_of_border(GermanyLayout.alpha))
	for lz: Dictionary in MapLayout.LANDING_ZONES:
		var c: Vector2 = lz["center"]
		var tilt := t.normal(c.x, c.y)
		_check("%s can be landed on" % lz["name"], tilt.y > 0.985 and not g.cover_at(c.x, c.y) in [GermanyData.Cover.CONIFER, GermanyData.Cover.BROAD, GermanyData.Cover.WATER],
			"%.1f degrees" % rad_to_deg(acos(clampf(tilt.y, -1.0, 1.0))))


func _game() -> void:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 10:
		await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var streamer: MapStreamer = world.streamer
	_check("the aircraft stands on its pad", absf(heli.global_position.y) < 3.0 and Vector2(heli.global_position.x, heli.global_position.z).length() < 5.0, str(heli.global_position))
	var foes := battle.soldiers.filter(func(s: SoldierBrain) -> bool: return s.team == SoldierBrain.ENEMY)
	_check("no enemies, only the drill's empty vehicles", foes.is_empty() and battle.motor_pool.vehicles.all(func(v: VehicleBrain) -> bool: return v.drill) and world.get_node_or_null("EnemyAir") == null,
		"%d enemies, %s vehicles, %s" % [foes.size(), str(battle.motor_pool.vehicles.map(func(v: VehicleBrain) -> String: return "%s %s" % [v.kind, v.pos])), world.get_node_or_null("EnemyAir")])
	streamer.settle(Vector3(0, 60, 0))
	var towns: GermanyTowns = world.get_node("Towns")
	_check("Fulda's houses are there", towns.house_count > 8000, "%d" % towns.house_count)
	# a house can be hit
	var s: Vector2i = world.terrain.section_of(2400, -800)
	streamer.settle(Vector3(2400, 60, -800))
	var src: PackedFloat32Array = world.terrain.germany.section(s.x, s.y)["houses"]
	var o: Vector2 = world.terrain.origin + Vector2(s) * 768.0
	var at := Vector3(src[0] + o.x, 0, src[1] + o.y)
	at.y = world.terrain.height(at.x, at.z) + 2.0
	_check("an aircraft can hit a house", world.obstacle_index.near(at, 1.0).any(func(e: Array) -> bool: return (e[0] as AABB).has_point(at) and e[1] == "solid"))
	# across the whole map and back again, at 90 m/s with the worker thread, sped up: what is loaded stays small
	var most := 0
	var t0 := Time.get_ticks_msec()
	for k in 25:
		var p := Vector2(0, 0).lerp(Vector2(24000, -22000), k / 24.0)
		streamer.settle(Vector3(p.x, 400, p.y))
		streamer._unload_far()
		most = maxi(most, world.terrain.ready_count())
	print("      25 stops across the map in %d ms" % (Time.get_ticks_msec() - t0))
	_check("only the land near by is kept", most < 260 and world.get_node("Terrain").meshes.size() < 420 and towns._loaded.size() < 160,
		"%d sections of heights, %d meshes, %d towns" % [most, world.get_node("Terrain").meshes.size(), towns._loaded.size()])
	streamer.settle(Vector3(0, 60, 0))
	streamer._unload_far()
	_check("and it comes back", streamer.work_left() == 0 and absf(world.terrain.height(0, 0)) < 0.1)
	# the ground under the aircraft answers anywhere, loaded or not
	var h: float = world.terrain.height(21700, -18600)
	_check("Geisa's ground is found without loading it first", h > -90.0 and h < 60.0, "%.1f m" % h)
	world.queue_free()
	for i in 5:
		await process_frame


## The roads as drawn follow the drawn ground to a few centimetres, but for bridges and the ramps beside them.
func _drawn_roads(t: Terrain) -> void:
	var ground := GermanyGround.new(t)
	var n := 0
	var off := 0
	var under := 0
	for s: Vector2i in [Vector2i(8, 33), Vector2i(20, 20), Vector2i(35, 10), Vector2i(13, 35)]:
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				t.ensure_section(s.x + dx, s.y + dz)
		var store := t.snapshot()
		var ruler := GermanyRoads.new(t, store, s, 0)
		var road: Array = ground.section_arrays(store, s, 0)["road"]
		var v: PackedVector3Array = road[Mesh.ARRAY_VERTEX]
		var ix: PackedInt32Array = road[Mesh.ARRAY_INDEX]
		for i in range(0, ix.size(), 3):
			var c := (v[ix[i]] + v[ix[i + 1]] + v[ix[i + 2]]) / 3.0
			var gap := c.y - ruler.drawn_height(c.x, c.z)
			n += 1
			off += 1 if gap > 0.06 else 0
			under += 1 if gap < -0.01 else 0
	_check("drawn roads lie flat on the drawn ground", n > 2000 and off < n * 0.03 and under < n * 0.001, "%d of %d pieces over it, %d under" % [off, n, under])
