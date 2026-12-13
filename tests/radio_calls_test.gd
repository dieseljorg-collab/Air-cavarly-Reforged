extends SceneTree
## Radio target calls: godot --headless --path . --script res://tests/radio_calls_test.gd
## The squad on the ground 220 m from the free-flight objective knows where its fighters are:
## with the aircraft overhead, the leader calls the most dangerous one (the RPG or the machine
## gun), pops green smoke on the squad and red smoke on the target. Killing it brings "TARGET
## DOWN". Nobody calls with the aircraft 3 km away.

const DT := 1.0 / 30.0

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var radio: RadioCalls = world.get_node("RadioCalls")
	for n in [heli, battle, world.get_node("AirDefense"), world.get_node("FobService"), radio]:
		n.set_process(false)
		n.set_physics_process(false)
	var said: Array[String] = []
	battle.said.connect(func(t: String) -> void: said.append(t))
	var obj := battle.site_position(0)
	var squad_at := obj + Vector3(0, 0, 220)
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY:
			battle._put_down(s, squad_at + Vector3(randf_range(-4, 4), 0, randf_range(-4, 4)))
			s.state = SoldierBrain.State.GUARD
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY:
			battle.report_contact(SoldierBrain.FRIENDLY, s)

	# far away: no call
	heli.global_position = Vector3(0, 80, 2000)
	for i in 60:
		radio._physics_process(DT)
	_check("no call with the aircraft %d m away" % int(heli.global_position.distance_to(squad_at)), radio.marks.is_empty())

	heli.global_position = squad_at + Vector3(0, 120, 400)
	for i in 60:
		radio._physics_process(DT)
	_check("the leader calls a target with the aircraft overhead (%d)" % radio.marks.size(), radio.marks.size() == 1)
	if radio.marks.is_empty():
		_finish(world)
		return
	var m: Dictionary = radio.marks[0]
	var t: SoldierBrain = m["target"]
	_check("it is the most dangerous one: %s" % t.role, t.role in ["rpg", "machine_gunner"])
	var line := ""
	for s in said:
		if s.contains("CLEARED HOT"):
			line = s
	print("  " + line)
	_check("the call gives smoke, distance and direction", line.contains("GREEN SMOKE") and line.contains(" M ") and line.contains("NORTH"))
	var smokes := 0
	for n in radio.get_children():
		if n is SmokeMarker:
			smokes += 1
	_check("green and red smoke are burning (%d)" % smokes, smokes == 2)
	var red: SmokeMarker = m["smoke"][1]
	_check("red smoke on the target (%.1f m)" % red.global_position.distance_to(t.pos), red.global_position.distance_to(t.pos) < 1.0)
	# only one call at a time
	for i in 120:
		radio._physics_process(DT)
	_check("no second call while the first is live", radio.marks.size() == 1)
	# kill it
	t.health = 0.0
	t._die()
	said.clear()
	radio._physics_process(DT)
	var down := false
	for s in said:
		down = down or s.contains("TARGET DOWN")
	_check("killing it: GOOD HITS, TARGET DOWN", down and radio.marks.is_empty())
	# after the gap, the next one
	for i in int((RadioCalls.CALL_GAP + 2.0) / DT):
		radio._physics_process(DT)
	_check("after %d s the next target is called" % int(RadioCalls.CALL_GAP), radio.marks.size() == 1 and radio.marks[0]["target"] != t)
	_finish(world)


func _finish(world: Node) -> void:
	world.queue_free()
	await process_frame
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
