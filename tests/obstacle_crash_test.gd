extends SceneTree
## Headless check of crashes into things on the ground (walls, buildings, trees) and into the
## river: godot --headless --path . --script res://tests/obstacle_crash_test.gd
const DT := 1.0 / 60.0
var flat := func(_p: Vector3) -> float: return 0.0

func _init() -> void:
	var fails := 0
	# flying into a house wall at 40 kt, 3 m up: wrecked
	var idx := ObstacleIndex.new()
	idx.add(AABB(Vector3(-10, -0.4, -30), Vector3(20, 6.4, 8)), "solid")
	var fm := _flying(Vector3(0, 3.0, 0), idx)
	fm.vel = Vector3(0, 0, -20.0)
	var ev := _collect(fm, 3.0)
	fails += _check("40 kt into a house: wrecked (%s / %s)" % [_texts(ev), fm.crash_reason], fm.crashed and fm.crash_reason.contains("building"))
	fails += _check("and it didn't go through the house (nose z %.1f)" % (fm.pos + fm.basis * Vector3(0, 0.6, -4.5)).z, (fm.pos + fm.basis * Vector3(0, 0.6, -4.5)).z > -25.5)
	fails += _check("worst hit is recorded (%.1f m/s)" % fm.worst_impact, fm.worst_impact > 9.0)

	# drifting into the wall at walking pace: a bump, not a wreck
	fm = _flying(Vector3(0, 3.0, -18.0), idx)
	fm.vel = Vector3(0, 0, -2.0)
	ev = _collect(fm, 3.0)
	fails += _check("2 m/s into the wall: bumped, not wrecked (%s)" % _texts(ev), not fm.crashed and fm.pos.z > -22.0 - 1.0)

	# 120 kt into a thin mud wall: the step is longer than the wall is thick, it must still hit
	var thin := ObstacleIndex.new()
	thin.add(AABB(Vector3(-20, -0.4, -40.3), Vector3(40, 4.0, 0.6)), "solid")
	fm = _flying(Vector3(0, 1.5, 0), thin)
	fm.vel = Vector3(0, 0, -62.0)
	ev = _collect(fm, 2.0)
	fails += _check("120 kt into a 0.6 m wall: caught, wrecked (%s)" % _texts(ev), fm.crashed and fm.worst_impact > 20.0)

	# hovering down next to a tree: the crown is under the rotor disc
	var wood := ObstacleIndex.new()
	for tb: Array in ObstacleIndex.tree_boxes(Vector3(6.0, 0, 0), 2.5, 2.6, 8.0, 0.35):
		wood.add(tb[0], tb[1])
	fm = _flying(Vector3(0, 12.0, 0), wood)
	fm.collective = 0.42
	fm._thrust_frac = 0.42
	ev = _collect(fm, 8.0)
	fails += _check("settling beside a tree: MAIN ROTOR STRIKE on the tree (%s)" % _texts(ev), fm.main_rotor_struck and _texts(ev).contains("TREE"))
	fails += _check("and the reason says so (%s)" % fm.crash_reason, fm.crash_reason.contains("tree"))

	# skimming the treetops with the belly at 30 kt: branches scrape, it flies on
	var forest := ObstacleIndex.new()
	for i in 6:
		for tb: Array in ObstacleIndex.tree_boxes(Vector3(0, 0, -20.0 - i * 9.0), 2.5, 2.6, 8.0, 0.35):
			forest.add(tb[0], tb[1])
	fm = _flying(Vector3(0, 6.6, 0), forest)
	fm.vel = Vector3(0, 0, -15.0)
	fm.collective = 0.44
	fm._thrust_frac = 0.44
	ev = _collect(fm, 3.0)
	fails += _check("belly through treetops at 30 kt: branches, not a wreck (%s)" % _texts(ev), _texts(ev).contains("BRANCHES") and not fm.crashed)

	# landing on a flat roof: sits there without a fuss
	var roof := ObstacleIndex.new()
	var house := AABB(Vector3(-8, -0.4, -8), Vector3(16, 4.4, 16))
	roof.add(house, "solid")
	var on_roof := func(p: Vector3) -> float: return 4.0 if house.has_point(Vector3(p.x, 1.0, p.z)) else 0.0
	fm = _flying(Vector3(0, 6.0, 0), roof, on_roof)
	fm.vel = Vector3(0, -1.0, 0)
	fm.collective = 0.33
	fm._thrust_frac = 0.33
	ev = _collect(fm, 6.0)
	fails += _check("landing on a flat roof: settled up there (y %.2f, %s)" % [fm.pos.y, _texts(ev)], absf(fm.pos.y - 4.0) < 0.15 and not fm.crashed and not fm.tumbling)

	# the river: 3.5 m deep in the middle, the bank shelving up to 0.6 m deep
	var bed := func(p: Vector3) -> float: return -3.5 if p.x < 20.0 else -0.6
	var surface := func(p: Vector3) -> float: return maxf(float(bed.call(p)), 0.0)
	fm = _flying(Vector3(0, 2.0, 0), ObstacleIndex.new(), surface, bed)
	fm.vel = Vector3(0, -1.5, 0)
	fm.collective = 0.3
	fm._thrust_frac = 0.3
	ev = _collect(fm, 12.0)
	fails += _check("set down gently in deep water: it sinks and floods (%s / %s)" % [_texts(ev), fm.crash_reason], fm.ditched and fm.crashed and fm.crash_reason.contains("Ditched"))
	fails += _check("and settles on the river bed (y %.1f)" % fm.pos.y, fm.pos.y < -2.5)
	fm = _flying(Vector3(30, 2.0, 0), ObstacleIndex.new(), surface, bed)
	fm.vel = Vector3(0, -1.5, 0)
	fm.collective = 0.3
	fm._thrust_frac = 0.3
	ev = _collect(fm, 10.0)
	fails += _check("landing in a 0.6 m ford: stands on the bottom (y %.2f, %s)" % [fm.pos.y, _texts(ev)], not fm.crashed and not fm.ditched and absf(fm.pos.y + 0.6) < 0.15)
	fm = _flying(Vector3(0, 6.0, 0), ObstacleIndex.new(), surface, bed)
	fm.vel = Vector3(0, -18.0, -10.0)
	fm.collective = 0.0
	fm._thrust_frac = 0.0
	ev = _collect(fm, 2.0)
	fails += _check("hitting the water at 18 m/s: wrecked (%s)" % _texts(ev), fm.crashed and _texts(ev).contains("water"))
	# rotor tips into the water when it rolls
	fm = _flying(Vector3(0, 1.0, 0), ObstacleIndex.new(), surface, bed)
	fm.basis = Basis(Vector3.BACK, deg_to_rad(-40.0))
	ev = _collect(fm, 1.5)
	fails += _check("banked 40 deg low over the river: blades hit the water (%s)" % _texts(ev), _texts(ev).contains("WATER") and fm.main_rotor_struck)
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)


func _flying(at: Vector3, idx: ObstacleIndex, ground: Callable = flat, bed: Callable = Callable()) -> HeliFlightModel:
	var fm := HeliFlightModel.new()
	fm.ground_height = ground
	if bed.is_valid():
		fm.bed_height = bed
		fm.water_level = 0.0
	fm.obstacles = idx.near
	fm.turbulence = 0.0
	fm.reset(at)
	fm.engine_on = true
	fm.rpm = 1.0
	fm.on_ground = false
	fm.collective = 0.5
	fm._thrust_frac = 0.5
	return fm


func _collect(fm: HeliFlightModel, seconds: float) -> Array:
	var out := []
	for i in int(seconds / DT):
		fm.step(DT)
		out.append_array(fm.pop_impacts())
	return out


func _texts(events: Array) -> String:
	var t := PackedStringArray()
	for e: Dictionary in events:
		t.append(e["text"])
	return ", ".join(t)


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
