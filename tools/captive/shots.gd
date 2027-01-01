extends SceneTree
## Pictures of being taken prisoner in the Defense mode, in the real game:
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720
##   --script res://tools/captive/shots.gd -- <folder> [room]
## `room`: only the dugout, without the game around it (quick).

var out := "/tmp/captive"


func _initialize() -> void:
	_main.call_deferred()


func _shot(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_texture().get_image().save_png("%s/%s.png" % [out, name])
	print("saved ", name)


func _main() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	if "room" in args:
		var r := Dugout.new()
		r.marks = [[Vector2(17640, -19400), "RASDORF", false], [Vector2(9500, -12920), "HUNFELD", false], [Vector2(15680, -5800), "HOFBIEBER", false], [Vector2(7040, 1600), "KUNZELL", true]]
		root.add_child(r)
		for a: Array in [["wait", Vector2.ZERO, 0.0], ["point", Vector2.ZERO, 0.6], ["ask", Vector2.ZERO, 0.9], ["slam", Vector2.ZERO, 1.0], ["write", Vector2(0, -0.25), 0.0], ["dismiss", Vector2(-0.45, 0), 0.3], ["back", Vector2(0.5, 0), 0.0]]:
			r.act(a[0])
			r.look = a[1]
			for i in 90:
				r.step(0.033, a[2])
			await _shot("room_" + String(a[0]))
		quit()
		return
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "uh60"
	GameSettings.wingmen = 0
	MissionDirector.selected = ""
	CampaignDirector.on = false
	DefenseDirector.on = true
	var w: Node3D = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	for i in 6:
		await process_frame
	var dd: DefenseDirector = w.get_node("Defense")
	paused = false
	for c in dd.layer.get_children():
		if c is DefenseMap:
			(c as DefenseMap).closed.emit()
	var p: DefensePost = dd.posts[0]
	p.add_gun("tow")
	p.add_stinger()
	var heli: Helicopter = w.get_node("BlackHawk")
	var evade: EvadeDirector = w.get_node("Evade")
	# down in the fields between Hunfeld and Rasdorf
	var at := Vector3(13600, 0, -16500)
	for q in FieldFinder.find(CombatMath.ground, Vector2(at.x, at.z), 900.0, 1, 30.0, 10.0, RandomNumberGenerator.new()):
		at = Vector3(q.x, 0, q.y)
	w.settle_map(at)
	at.y = float(heli.fm.ground_height.call(at))
	heli.fm.reset(at + Vector3(0, 5, 0), 40.0)
	heli.fm.on_ground = false
	heli.fm.vel = Vector3(1.0, -8.0, -2.0)
	heli.fm.rpm = 0.3
	for i in 900:
		await physics_frame
		if heli.controls.crash_dialog.get("bail", false):
			break
	evade.pilot_alive = true
	heli.controls.action.emit("crash_bail")
	await physics_frame
	evade.pilot.pos += Vector3(-22, 0, 9)         # some way from the wreck
	evade.pilot.pos.y = evade.battle.ground_y(evade.pilot.pos)
	evade.pilot.wound(900.0)
	var h: SoldierBrain = evade.hunters[0]
	h.pos = evade.pilot.pos + Vector3(2.0, 0, 2.0)
	h.state = SoldierBrain.State.GUARD
	for i in 20:
		await physics_frame
		if evade.captivity:
			break
	var c := evade.captivity
	if c == null:
		print("NOT TAKEN ", evade.result)
		quit(1)
		return
	c.set_process(false)
	var run := func(seconds: float) -> void:
		for i in int(seconds * 30.0):
			if is_instance_valid(c):
				c.step(1.0 / 30.0)
		(c as MenuCanvas)._process(0.0)
	run.call(1.6)
	await _shot("1_taken")
	run.call(2.4)
	for k in 4:
		run.call(1.9)
		await _shot("2_camp_%d" % k)
	run.call(2.3 + 2.4)
	await _shot("3_sit")
	while not c.choosing:
		run.call(0.5)
	run.call(1.5)
	await _shot("4_question")
	c.rules.fooled.clear()
	c.answer("silent")
	run.call(0.6)
	await _shot("5_you")
	run.call(3.0)
	await _shot("6_held")
	for how in ["truth", "silent"]:
		while not c.choosing:
			run.call(0.5)
		c.answer(how)
	while c.stage != "after":
		run.call(0.5)
	await _shot("7_after")
	c.finish()
	for i in 10:
		await process_frame
	dd.open_map()
	await _shot("8_map")
	print("betrayal ", dd.betrayal, " wave ", dd.betrayed_wave, " paused ", paused)
	quit()
