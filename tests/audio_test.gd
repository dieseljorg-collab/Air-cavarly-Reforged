extends SceneTree
## Headless check that every sound loads and the right players run for what is happening:
## godot --headless --path . --script res://tests/audio_test.gd

var fails := 0


func _init() -> void:
	var world: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var audio: GameAudio = world.get_node("GameAudio")
	var heli: Helicopter = audio.heli
	_check("loaded %d sounds" % audio._streams.size(), audio._streams.size() >= 30)
	for key in ["rotor_loop", "turbine_loop", "turbine_start", "minigun_loop", "explosion_0", "radio_contact"]:
		_check("has " + key, audio._streams.has(key))
	_check("buses exist", AudioServer.get_bus_index("Battle") != -1 and AudioServer.get_bus_index("Radio") != -1)
	_check("silent with the engines off", not audio._rotor.playing and not audio._turbine.playing)

	heli.fm.engine_on = true
	await _frames(10)
	_check("start sequence plays on ENGINE", audio._start.playing)
	await _frames(60 * 10)
	_check("rotor and turbine loops at full RPM (rpm %.2f, rotor pitch %.2f)" % [heli.fm.rpm, audio._rotor.pitch_scale],
		audio._rotor.playing and audio._turbine.playing and absf(audio._rotor.pitch_scale - 17.2 / 16.0) < 0.05)

	if heli.guns.available():
		var gc: GunControls = world.find_children("*", "GunControls", true, false)[0]
		gc.process_mode = Node.PROCESS_MODE_DISABLED     # it reads the FIRE button each frame
		heli.guns.set_station("L")
		heli.guns.trigger = true
		await _frames(5)
		_check("spin-up while the barrels come up to speed", audio._guns["L"]["spin"].playing)
		await _frames(40)
		_check("minigun loop while firing", audio._guns["L"]["loop"].playing)
		heli.guns.trigger = false
		await _frames(3)
		_check("loop stops and barrels wind down on release", not audio._guns["L"]["loop"].playing and audio._guns["L"]["spin"].playing)

	var b := audio.battle
	var far := heli.global_position + Vector3(0, 0, -343.0)
	b.shot.emit(far, "rifleman", SoldierBrain.FRIENDLY)
	_check("a shot 343 m away waits about a second for the sound", audio._delayed.size() >= 1 and audio._delayed[-1][0] - audio._time > 0.8)
	b.blast.emit(heli.global_position + Vector3(10, 0, 0))
	await _frames(70)
	var busy := 0
	for p in audio._pool:
		if p.playing:
			busy += 1
	_check("battle sounds played from the pool (%d busy)" % busy, busy >= 2 and audio._delayed.is_empty())

	b.said.emit("DOORS OPEN: TROOPS OUT")
	await _frames(2)
	_check("squad message becomes radio chatter", audio._radio.playing)

	heli.damage_event.emit({"text": "NO. 1 ENGINE FIRE", "level": 2, "type": "fire", "zone": "engine_l"})
	_check("engine fire queued on the radio", audio._radio_queue.has("radio_engine_fire") or audio._radio.playing)

	for i in 40:
		b.shot.emit(far, "machine_gunner", SoldierBrain.ENEMY)
	await _frames(90)
	_check("a long burst steals voices instead of piling up", audio._delayed.is_empty())

	print("audio_test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)


func _frames(n: int) -> Signal:
	for i in n - 1:
		await physics_frame
	return physics_frame


func _check(what: String, ok: bool) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1
