extends SceneTree
## The towns' houses shot to pieces (TownDamage):
## godot --headless --path . --script res://tests/town_damage_test.gd
## 1. Rockets burst on a house; one hurts it, a few bring it down; the next street is untouched.
## 2. Down: a line through it at head height is clear, aircraft and infantry have low rubble in its place.
## 3. Flying away and back: it is still a ruin, and aircraft still hit only the rubble.
## 4. Co-op: the host's hit points make the same ruin; nonsense from the net does nothing.
## 5. A house falling in kills the man in it. A howitzer shell among houses, and its cost.
## 6. Every house's drawing and boxes are what the map had before (drawn size, place in the buffers).
const ROCKET_R := 9.0
const ROCKET_D := 160.0
var fails := 0


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = true
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _near(world: Node, at: Vector3, r: float) -> Array:
	return world.obstacle_index.near(at, r).filter(func(e: Array) -> bool:
		return e[1] == "solid" and (e[0] as AABB).grow(0.1).has_point(Vector3(at.x, (e[0] as AABB).get_center().y, at.z)))


func _main() -> void:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var battle: Battlefield = world.get_node("Battlefield")
	for n in [world.get_node("BlackHawk"), battle, world.get_node("AirDefense"), world.get_node("FobService")]:
		n.set_process(false)
		n.set_physics_process(false)
	var t: Terrain = world.terrain
	var d: Destructibles = battle.destructibles
	var towns: GermanyTowns = world.get_node("Towns")
	var dmg: TownDamage = d.towns
	_check("the towns can be damaged", dmg != null)

	# an ordinary house near the fighting
	var c := MapLayout.OBJECTIVE
	world.settle_map(Vector3(c.x, t.height(c.x, c.y) + 50.0, c.y))
	var id := -1
	var best := INF
	for k in dmg._ids_in(c - Vector2.ONE * 130.0, c + Vector2.ONE * 130.0):
		var q := dmg.info(k)
		var far := Vector2(q["x"], q["z"]).distance_to(c)
		if q["kind"] == GermanyData.House.HOUSE and far < best and far < 140.0:
			best = far
			id = k
	_check("there is a house by the objective", id >= 0)
	var h := dmg.info(id)
	var mid := Vector3(h["x"], h["y"] + 2.0, h["z"])
	var a := TownDamage._world(h, Vector3(0, 2.0, h["b"] * 0.5 + 5.0))
	var b := TownDamage._world(h, Vector3(0, 2.0, 0))
	var hit := d.segment_hit(a, b)
	_check("a rocket bursts on its wall (%.1f m on)" % hit.distance_to(a), hit != Vector3.INF and absf(hit.distance_to(a) - 5.0) < 0.1)
	_check("a rocket over the roof does not", dmg.segment_hit(a + Vector3(0, 40, 0), b + Vector3(0, 40, 0)) == Vector3.INF)
	var fight := dmg._fight_boxes(id)
	_check("the infantry has its boxes", fight.all(func(x: AABB) -> bool: return battle.all_obstacles.has(x)))
	_check("aircraft hit it", _near(world, mid, 20.0).any(func(e: Array) -> bool: return (e[0] as AABB).end.y > h["y"] + 2.5))
	var man: SoldierBrain = null
	for s in battle.soldiers:
		if s.on_ground() and s.alive():
			man = s
	man.pos = Vector3(h["x"], h["y"], h["z"])
	man.health = 100.0
	dmg.blast(hit, ROCKET_R, ROCKET_D)
	_check("one rocket hurts it (%.0f %% left, look %d)" % [dmg.health(id) * 100, dmg.stage(id)], dmg.stage(id) >= 1 and not dmg.is_down(id))
	var n := 1
	while not dmg.is_down(id) and n < 10:
		battle.blast_at(hit, ROCKET_R, ROCKET_D, a, "rockets")
		n += 1
	_check("%d rockets bring it down" % n, n >= 3 and n <= 5)
	_check("the man in it is down", not man.alive())
	_check("most of the town stands (%d fell)" % dmg.fallen_count, dmg.fallen_count <= 2)
	_check("a line through it at head height is clear", dmg.segment_hit(a, TownDamage._world(h, Vector3(0, 2.0, -h["b"] * 0.5 - 0.5))) == Vector3.INF)
	_check("the infantry has rubble instead", fight.all(func(x: AABB) -> bool: return not battle.all_obstacles.has(x)) and dmg._fight_boxes(id).all(func(x: AABB) -> bool: return battle.all_obstacles.has(x)))
	_check("aircraft too", _low(world, mid, h))
	dmg.finish_now()
	var s0 := dmg.section_of(id)
	_check("its ruin is drawn", dmg._meshes.has(s0) and (dmg._meshes[s0].values()[0] as MeshInstance3D).mesh.get_surface_count() == 1)

	# away and back
	towns.unload(s0)
	_check("flown away from: ruin and boxes go", not dmg._meshes.has(s0) and _near(world, mid, 20.0).is_empty())
	towns.install(s0, towns.section_buffers(s0))
	_check("back again: still rubble only", _low(world, mid, h))
	dmg.finish_now()
	_check("and drawn", dmg._meshes.has(s0))

	# the net
	var other := -1
	for k in dmg._ids_in(Vector2(mid.x - 60, mid.z - 60), Vector2(mid.x + 60, mid.z + 60)):
		if not dmg.is_down(k):
			other = k
	var sent := []
	dmg.house_hit.connect(func(k: int) -> void: sent.append(k))
	dmg.apply_hp(other, -5.0)
	_check("the host's hit points bring a house down here too, without an echo", dmg.is_down(other) and sent.is_empty())
	var count := dmg.fallen_count
	dmg.apply_hp(-3, 0.0)
	dmg.apply_hp(1 << 40, 0.0)
	dmg.apply_hp((id / TownDamage.IDS) * TownDamage.IDS + 8000, 0.0)
	_check("nonsense from the net does nothing", dmg.fallen_count == count)

	# rounds
	var w := -1
	for k in dmg._ids_in(c - Vector2.ONE * 130.0, c + Vector2.ONE * 130.0):
		if not dmg.is_down(k) and dmg.stage(k) == 0 and dmg.info(k)["kind"] == GermanyData.House.HOUSE and battle.all_obstacles.has(dmg._fight_boxes(k)[0]):
			w = k
	var wb := dmg._fight_boxes(w)[0]
	var at := wb.get_center()
	for k in 50:
		d.round_hit(wb, at + Vector3(0, 0, 30), at, "762x51")
	_check("rifle rounds leave a house alone", dmg.health(w) == 1.0)
	for k in 50:
		d.round_hit(wb, at + Vector3(0, 0, 30), at, "127x99")
	_check("50 rounds of .50 cal only scar it (%.0f %%)" % (dmg.health(w) * 100), dmg.health(w) < 1.0 and dmg.health(w) > 0.5)

	_cost(t, dmg, towns)
	world.queue_free()
	await process_frame
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _low(world: Node, mid: Vector3, h: Dictionary) -> bool:
	var here := _near(world, mid, 20.0)
	return not here.is_empty() and here.all(func(e: Array) -> bool: return (e[0] as AABB).end.y < h["y"] + 1.3)


## The thickest part of Fulda.
func _cost(t: Terrain, dmg: TownDamage, towns: GermanyTowns) -> void:
	var s := Vector2i.ZERO
	var most := 0
	for sz in t.germany.sections:
		for sx in t.germany.sections:
			var k: int = (t.germany.section(sx, sz)["houses"] as PackedFloat32Array).size() / 7
			if k > most:
				most = k
				s = Vector2i(sx, sz)
	_check("house ids fit (%d in the fullest section)" % most, most < TownDamage.IDS)
	var t0 := Time.get_ticks_usec()
	var data := towns.section_buffers(s)
	var t1 := Time.get_ticks_usec()
	towns.install(s, data)
	var t2 := Time.get_ticks_usec()
	print("   fullest section: made in %.1f ms (worker), put up in %.2f ms" % [(t1 - t0) / 1000.0, (t2 - t1) / 1000.0])
	var c := t.section_center(s)
	var id: int = dmg._ids_in(c, c + Vector2.ONE * 60.0)[0]
	var h := dmg.info(id)
	var at := Vector3(h["x"], h["y"] + 1.0, h["z"])
	t0 = Time.get_ticks_usec()
	for k in 100:
		dmg.segment_hit(at + Vector3(20, 3, 15), at + Vector3(14, 2, 9))
	t1 = Time.get_ticks_usec()
	print("   a rocket's step among the houses: %.0f us" % ((t1 - t0) / 100.0))
	var was := dmg.fallen_count
	var worst := 0
	var sum := 0
	for k in 12:
		t0 = Time.get_ticks_usec()
		dmg.blast(at + Vector3(k * 9.0 - 50.0, 0, (k % 3) * 20.0 - 20.0), 18.0, 420.0)
		dmg._process(0.016)
		t1 = Time.get_ticks_usec()
		worst = maxi(worst, t1 - t0)
		sum += t1 - t0
	print("   12 howitzer shells: %d houses down, %.2f ms a shell, worst %.2f ms" % [dmg.fallen_count - was, sum / 12000.0, worst / 1000.0])
	_check("a shell costs under 8 ms on a PC", worst < 8000)
	t0 = Time.get_ticks_usec()
	dmg.finish_now()
	print("   their ruins: %.1f ms of worker time" % ((Time.get_ticks_usec() - t0) / 1000.0))
	for m: MeshInstance3D in dmg._meshes[s].values():
		print("   ruin mesh: %d triangles" % (m.mesh.surface_get_array_len(0) / 3))
