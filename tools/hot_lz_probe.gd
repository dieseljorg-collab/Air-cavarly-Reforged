extends SceneTree
## Hot LZ balance probe (the test mission "Hot LZ"): the aircraft lands by the green smoke straight
## away (no gun run first) or after the enemy line has been shot up, sits there until the
## wounded are aboard, and reports how long that took and what the aircraft took.
## godot --headless --fixed-fps 60 --path . --script res://tools/hot_lz_probe.gd -- [prep] [linger]
## (linger: stay 60 s whatever happens)

func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var prep := "prep" in OS.get_cmdline_user_args()
	var linger := "linger" in OS.get_cmdline_user_args()
	load("res://tests/sample_missions.gd").add()
	MissionDirector.selected = "t_hot"
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var md: MissionDirector = world.get_node("Mission")
	var site: MedevacSite = md.medevac_sites[0]
	var hot := site.hot
	if prep:
		for m in hot.contact:
			if randf() < 0.7:
				m._die()
			else:
				m.suppress(1.0)
	var land := site.at - hot.sector * 30.0
	land.y = world.get_node("Battlefield").ground_y(land)
	heli.fm.reset(land)
	heli.global_position = land
	var t := 0.0
	var loaded := -1.0
	var said := []
	var clock := [0.0]
	var hits := [0]
	world.get_node("Battlefield").said.connect(func(s: String) -> void: said.append("%5.1f %s" % [clock[0], s]))
	heli.hit_taken.connect(func(_p: Vector3, _z: Array) -> void: hits[0] += 1)
	while t < 60.0:
		await physics_frame
		t += 1.0 / float(Engine.physics_ticks_per_second)
		clock[0] = t
		if loaded < 0.0 and site.waiting()[0] == 0:
			loaded = t
			if not linger:
				break
		if heli.fm.crashed:
			break
	for s in said:
		print("  ", s)
	print("%s: loaded after %.0f s, %d hits, damage %.2f, crashed %s, heat %d, enemy left %d" % [
		("PREP" if prep else "COLD") + (" LINGER %.0f s" % t if linger else ""), loaded, hits[0], md.aircraft_damage(), heli.fm.crashed, hot.heat(), hot.enemy_left()])
	print("  ", heli.damage.summary() if heli.damage else "")
	quit()
