extends SceneTree
## The 12 x 12 km map and its streaming:
## godot --headless --path . --script res://tests/map_test.gd
## 1. Terrain sections: made in any order (or on another thread) they join up exactly, and the
##    no-roads far sampler matches the real ground away from roads.
## 2. The layout: every village, outpost and LZ is on the map, dry and flat, outside the FOB's
##    safe radius, and every village has a road.
## 3. The game streams: it starts with only the sections round the base, flying the camera to
##    Nawabad loads full detail and trees there on the background thread and drops them at the
##    base, and the far sites' fighters only appear once the aircraft comes near.

var world: Node3D


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var fails := 0
	fails += _sections()
	fails += _layout()
	fails += await _streaming()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _sections() -> int:
	var fails := 0
	var t := Terrain.new()
	MapLayout.apply(t)
	t.prepare()
	fails += _check("the map is 12 x 12 km in %d x %d sections" % [t.sections, t.sections],
		is_equal_approx(t.size, 12288.0) and t.sections == 16)
	# two neighbours made separately share their edge exactly
	var a := t.make_section(9, 7)
	var b := t.make_section(10, 7)
	var c := t.make_section(9, 8)
	var same := true
	for j in t.row:
		same = same and is_equal_approx(a[j * t.row + t.row - 1], b[j * t.row])
	for i in t.row:
		same = same and is_equal_approx(a[(t.row - 1) * t.row + i], c[i])
	fails += _check("neighbouring sections share their edges", same)
	# made on a worker thread: the same numbers
	var th := Thread.new()
	th.start(t.make_section.bind(9, 7))
	var w: PackedFloat32Array = th.wait_to_finish()
	fails += _check("a section made on another thread is identical", w == a)
	fails += _check("nothing is made until asked (%d sections)" % t.ready_count(), t.ready_count() == 0)
	var h := t.height(3500, -3300)
	fails += _check("asking for a height makes just its section (%d)" % t.ready_count(), t.ready_count() == 1 and h > Terrain.WATER_LEVEL)
	var worst := 0.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	for k in 200:
		var p := Vector2(rng.randf_range(-6000, 6000), rng.randf_range(-6000, 6000))
		if t.distance_to_road(p, 60.0) < 60.0:
			continue
		# the grid lookup is bilinear, so compare on grid points
		var gp := Vector2(round(p.x / t.cell) * t.cell, round(p.y / t.cell) * t.cell)
		worst = maxf(worst, absf(t.height(gp.x, gp.y) - t.point_height(gp.x, gp.y)))
	fails += _check("the far-terrain sampler matches the ground off the roads (%.3f m)" % worst, worst < 0.01)
	var high := 0.0
	for k in 64:
		var p := Vector2.from_angle(TAU * k / 64.0) * 5600.0
		high = maxf(high, t.height(p.x, p.y))
	fails += _check("mountains towards the edge (highest %.0f m)" % high, high > 300.0)
	return fails


func _layout() -> int:
	var fails := 0
	var t := Terrain.new()
	MapLayout.apply(t)
	t.prepare()
	var half := t.size * 0.5 - 300.0
	var ok_inside := true
	var ok_dry := true
	var ok_flat := true
	var bad := []
	var places := []
	for s in MapLayout.SITES:
		places.append([s["name"], s["center"]])
	for lz in MapLayout.LANDING_ZONES:
		places.append([lz["name"], lz["center"]])
	for p in places:
		var c: Vector2 = p[1]
		if absf(c.x) > half or absf(c.y) > half:
			ok_inside = false
			bad.append(p[0])
		var h0 := t.height(c.x, c.y)
		if h0 < Terrain.WATER_LEVEL + 1.0:
			ok_dry = false
			bad.append(p[0])
		for k in 12:
			var q: Vector2 = c + Vector2.from_angle(TAU * k / 12.0) * 20.0
			if absf(t.height(q.x, q.y) - h0) > 1.5:
				ok_flat = false
				bad.append(p[0])
				break
	fails += _check("%d places, all well inside the map" % places.size(), ok_inside)
	fails += _check("none in the river", ok_dry)
	fails += _check("all flat within 20 m %s" % str(bad), ok_flat)
	var far := 0
	for s in MapLayout.SITES:
		if (s["center"] as Vector2).distance_to(MapLayout.FOB) > 3000.0:
			far += 1
	fails += _check("most of the fighting is out in the province (%d sites beyond 3 km)" % far, far >= 10)
	var roads_ok := true
	for v in MapLayout.VILLAGES:
		if t.distance_to_road(v["center"], 200.0) > 150.0:
			roads_ok = false
			print("  no road to ", v["name"])
	fails += _check("every village is on a road", roads_ok)
	return fails


func _streaming() -> int:
	var fails := 0
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 3:
		await process_frame
	var t: Terrain = world.terrain
	var st: MapStreamer = world.streamer
	var view: TerrainView = world.get_node("Terrain")
	var veg: Vegetation = world.get_node("Vegetation")
	var battle: Battlefield = world.get_node("Battlefield")
	var heli: Helicopter = world.get_node("BlackHawk")
	for n in [heli, battle, world.get_node("AirDefense")]:
		n.set_physics_process(false)
	fails += _check("the game started with part of the map (%d of %d sections)" % [t.ready_count(), t.sections * t.sections],
		t.ready_count() < t.sections * t.sections / 2)
	fails += _check("background thread on (%s)" % st.threaded, st.threaded or OS.get_processor_count() < 2)
	var far_horizon := 0
	for k in view.meshes:
		if k.z == 2:
			far_horizon += 1
	fails += _check("the whole map has a horizon mesh (%d)" % far_horizon, far_horizon == t.sections * t.sections)
	var nawabad := Vector2(3500, -3300)
	var ns := t.section_of(nawabad.x, nawabad.y)
	fails += _check("no full detail at Nawabad yet", not view.meshes.has(Vector3i(ns.x, ns.y, 0)))
	var sleeping_before := battle.sleeping.size()
	fails += _check("far sites are asleep (%d)" % sleeping_before, sleeping_before >= 10)
	var i_naw := -1
	for i in battle.sites.size():
		if battle.sites[i]["name"] == "Nawabad":
			i_naw = i
	fails += _check("Nawabad counts its fighters while asleep (%d)" % battle._enemies_left(i_naw + 1), battle._enemies_left(i_naw + 1) == 8)
	# fly the camera there: the streamer follows it on its own
	st.center = Vector3(nawabad.x, 200, nawabad.y)
	var cam := root.get_viewport().get_camera_3d()
	if cam:
		cam.set_process(false)
		cam.set_physics_process(false)
		cam.global_position = st.center
	var t0 := Time.get_ticks_msec()
	var slowest := 0
	while st.work_left() > 0 and Time.get_ticks_msec() - t0 < 60000:
		var f0 := Time.get_ticks_usec()
		await process_frame
		slowest = maxi(slowest, Time.get_ticks_usec() - f0)
	print("  streamed Nawabad in %d ms, slowest frame %.1f ms" % [Time.get_ticks_msec() - t0, slowest / 1000.0])
	fails += _check("full detail and trees at Nawabad", view.meshes.has(Vector3i(ns.x, ns.y, 0)) and veg.is_loaded(ns))
	var fs := t.section_of(0, 0)
	fails += _check("dropped at the base, 4.8 km behind", not view.meshes.has(Vector3i(fs.x, fs.y, 0)) and not veg.is_loaded(fs))
	var lod0 := 0
	for k in view.meshes:
		if k.z == 0:
			lod0 += 1
	fails += _check("only a few full-detail sections held (%d)" % lod0, lod0 <= 16)
	# the aircraft goes there: Nawabad's fighters turn up
	heli.global_position = Vector3(nawabad.x - 1500.0, 300.0, nawabad.y + 1500.0)
	battle._update_active()
	var fighters := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and battle._site_of.get(s.id, 0) == i_naw + 1:
			fighters += 1
	fails += _check("Nawabad's fighters appear when the aircraft is near (%d)" % fighters, fighters >= 6 and not (i_naw in battle.sleeping))
	fails += _check("sites further off still sleep (%d)" % battle.sleeping.size(), battle.sleeping.size() > 0 and battle.sleeping.size() < sleeping_before)
	world.queue_free()
	await process_frame
	return fails


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
