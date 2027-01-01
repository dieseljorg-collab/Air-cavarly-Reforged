extends SceneTree
## Monkey test: plays the real game with random touches, menu buttons, jumps across the map, hits
## and crashes, looking for script errors (in the release APK one of those can close the game).
## The scene tree runs as on the phone, so it also finds errors between frames (freed nodes...).
##
##   godot --headless --fixed-fps 30 --path . --script res://tools/monkey.gd -- mode=free seed=1
##   then look for "SCRIPT ERROR" in the output.
##
## User args: seed=N, seconds=N (game time), mode=free | campaign | marine | defense | title | <mission id>,
## aircraft=<id> (default: random), enemies=on | off (free flight), practice=on (sends
## and ends practice enemies all the time), time=day | dusk | night, weather=<id>.
## Run it with its own XDG_DATA_HOME: it presses the settings buttons too.

var rng := RandomNumberGenerator.new()
var seconds := 300.0
var mode := "free"
var aircraft := ""
var practice := false
var _trail: Array[String] = []


func _initialize() -> void:
	OS.low_processor_usage_mode_sleep_usec = 0
	GameSettings.ensure_loaded()
	var s := 1
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=")
		if kv.size() < 2:
			continue
		match kv[0]:
			"seed": s = int(kv[1])
			"seconds": seconds = float(kv[1])
			"mode": mode = kv[1]
			"aircraft": aircraft = kv[1]
			"enemies": GameSettings.with_enemies = kv[1] == "on"
			"practice": practice = kv[1] == "on"
			"time": GameSettings.time_id = kv[1]
			"weather": GameSettings.weather_id = kv[1]
	rng.seed = s
	seed(s)
	if aircraft == "":
		aircraft = AircraftDef.ORDER[rng.randi() % AircraftDef.ORDER.size()]
	GameSettings.aircraft_id = aircraft
	GameSettings.wingmen = rng.randi_range(0, 3)
	print("monkey: mode %s seed %d aircraft %s" % [mode, s, aircraft])
	_main.call_deferred()


func _start() -> void:
	paused = false
	CampaignDirector.on = mode == "campaign"
	MarineDirector.on = mode == "marine"
	DefenseDirector.on = mode == "defense"
	MissionDirector.selected = mode if not mode in ["free", "campaign", "marine", "title", "defense"] else ""
	change_scene_to_file("res://scenes/title.tscn" if mode == "title" else "res://scenes/main.tscn")


func _main() -> void:
	_start()
	await process_frame
	await process_frame
	var t := 0.0
	var next := 0.0
	var lost := 0.0
	var send := 3.0
	while t < seconds:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second
		next -= 1.0 / Engine.physics_ticks_per_second
		var w := current_scene
		if w == null:
			continue
		var heli := w.get_node_or_null("BlackHawk") as Helicopter
		send -= 1.0 / Engine.physics_ticks_per_second
		if practice and send <= 0.0 and w.has_node("Practice"):
			send = rng.randf_range(8.0, 40.0)
			var ids := PracticeDefs.SETS.map(func(d: Dictionary) -> String: return d["id"]).filter(func(_i: String) -> bool: return rng.randf() < 0.45)
			GameSettings.practice_size = rng.randi() % PracticeDefs.SIZES.size()
			_note("practice %s" % [ids])
			(w.get_node("Practice") as PracticeDirector).start(ids)
		if mode == "title" and not w is TitleScreen:
			# a while in whatever it started, then back to the title for the next menu
			lost += 1.0 / Engine.physics_ticks_per_second
			if lost > 12.0:
				lost = 0.0
				_note("back to the title")
				_start()
				await process_frame
				await process_frame
				continue
		elif heli == null and mode != "title":
			# the monkey pressed its way out to a menu: some taps there, then back into the game
			lost += 1.0 / Engine.physics_ticks_per_second
			if lost > 6.0:
				lost = 0.0
				_note("restart")
				_start()
				await process_frame
				await process_frame
				continue
		if heli and not (heli.fm.pos.is_finite() and heli.fm.vel.is_finite() and heli.fm.basis.is_finite()):
			print("MONKEY: position is not a number after: ", ", ".join(_trail))
			_start()
			await process_frame
			await process_frame
			continue
		if next <= 0.0:
			next = rng.randf_range(0.05, 1.2) if not paused else 0.1
			await _poke(heli, w)
	print("monkey: done")
	quit()


func _note(what: String) -> void:
	_trail.append(what)
	if _trail.size() > 12:
		_trail.pop_front()
	print("  > ", what)


func _poke(heli: Helicopter, w: Node) -> void:
	var r := rng.randf()
	if heli == null or paused:
		if rng.randf() < 0.75:
			_menu(w)
		else:
			await _tap()
		return
	var c := heli.controls
	if rng.randf() < 0.3 and (_on_foot(w) or _cockpit(w)):
		return
	if not c.crash_dialog.is_empty() and r < 0.5:
		var ids := ["crash_ok", "crash_replay"]
		if c.crash_dialog.get("continue", false):
			ids.append("crash_continue")
		if c.crash_dialog.get("bail", false):
			ids.append_array(["crash_bail", "crash_bail"])
		_act(c, ids[rng.randi() % ids.size()])
	elif r < 0.4:
		await _tap()
	elif r < 0.7:
		var ids: Array[String] = []
		for it in TouchControls.MENU_ITEMS + TouchControls.TOP_BUTTONS:
			if not c.hidden_buttons.get(it[0], false):
				ids.append(it[0])
		for id in c.weapon_buttons:
			ids.append(id)
		ids.append("rockets")
		_act(c, ids[rng.randi() % ids.size()])
	elif r < 0.8:
		c.collective = rng.randf()
		c.cyclic = Vector2(rng.randf_range(-1, 1), rng.randf_range(-1, 1)) * rng.randf()
		c.pedals = rng.randf_range(-1, 1)
	elif r < 0.9:
		_jump(heli, w)
	elif r < 0.93 and not c.on_foot:
		_note("hit")
		for i in rng.randi_range(1, 12):
			var d := Vector3(rng.randfn(), rng.randfn() * 0.5, rng.randfn()).normalized()
			heli.take_round(heli.aim_point() + d * 40.0, (-d + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.05).normalized(),
				rng.randf_range(10.0, 120.0), INF, ["762x39", "127x108", "23x115"][rng.randi() % 3], 700.0)
	elif r < 0.96:
		_kill_someone(w)
	else:
		for n in get_nodes_in_group("replay_director"):
			if (n as ReplayDirector).playing and rng.randf() < 0.5:
				_note("replay stop")
				(n as ReplayDirector).stop()


## A button of the menu that is up (menu, pause, debrief), or the replay's way out.
func _menu(w: Node) -> void:
	for n in get_nodes_in_group("replay_director"):
		var rd := n as ReplayDirector
		if rd.playing:
			match rng.randi() % 5:
				0: rd.toggle_pause()
				1: rd.cycle_speed()
				2: rd.cycle_camera()
				3: rd.back(rng.randf_range(-10.0, 10.0))
				4:
					_note("replay stop")
					rd.stop()
			return
	var menus: Array[MenuCanvas] = []
	for n in w.find_children("*", "Control", true, false):
		if n is MenuCanvas and (n as Control).is_visible_in_tree() and not (n as MenuCanvas).buttons.is_empty():
			menus.append(n)
	if w is TitleScreen and (w as TitleScreen).screen != "title" and (menus.is_empty() or (w as TitleScreen).screen == "tilt" or rng.randf() < 0.15):
		_note("title: back from %s" % (w as TitleScreen).screen)
		(w as TitleScreen).go_back()        # the phone's back button
		return
	if menus.is_empty():
		return
	var m: MenuCanvas = menus.back()
	var b: Array = m.buttons[rng.randi() % m.buttons.size()]
	if b[0] in ["host", "join", "quit"]:
		return
	_note("%s: %s" % [m.get_script().get_global_name(), b[0]])
	m.pressed.emit(b[0])
	if is_instance_valid(m):
		m._on_pressed(b[0])


func _act(c: TouchControls, id: String) -> void:
	if rng.randf() < 0.1 and not c.arms().is_empty():     # WEAPON, tapped, or a line of its list
		c.next_arm()
		c.pick_arm(c.arms()[rng.randi() % c.arms().size()][0])
	_note(id)
	c.action.emit(id)


## On foot (Marine, or a pilot who bailed out): any button he has now, the radio's list, or a walk to a vehicle.
func _on_foot(w: Node) -> bool:
	for n in w.find_children("*", "Node2D", true, false) + w.find_children("*", "Control", true, false):
		var ui := n as MarineControls
		if ui == null or not ui.visible or ui.director == null or ui.director.marine == null:
			continue
		var d := ui.director
		if rng.randf() < 0.1 and not d.aboard() and ui._ride() == null and d.battle.motor_pool:
			var near := d.battle.motor_pool.vehicles.filter(func(v: VehicleBrain) -> bool: return not v.destroyed)
			if not near.is_empty():
				var v: VehicleBrain = near[rng.randi() % near.size()]
				_note("walk to " + v.display_name())
				d.marine.pos = v.pos + Vector3(3.0, 0.0, 0.0)
				return true
		var ids: Array = ui._small_buttons().keys()
		for it: Array in ui._top_items():
			ids.append(it[0])
			if it[0] in ["getin", "seat", "leave", "board"]:
				ids.append_array([it[0], it[0]])
		if ui.radio_open:
			for it: Array in d.radio_items():
				ids.append("r:" + str(it[0]))
		if ids.is_empty():
			return false
		var id: String = ids[rng.randi() % ids.size()]
		_note("foot: " + id)
		ui._press(id)
		return true
	return false


## Some switches, handles and knobs of the full cockpit, whatever they do; now and then the next step of its checklist.
func _cockpit(w: Node) -> bool:
	for n in w.find_children("*", "", true, false):
		var full := n as FullPit
		if full == null or not full.shown or full.pit == null or full.touch == null:
			continue
		for i in rng.randi_range(1, 8):
			if rng.randf() < 0.3:
				full.touch._do_step()
				continue
			var it: Dictionary = full.pit.items[rng.randi() % full.pit.items.size()]
			if not it.has("reach") or not (it.has("pos") or it["kind"] in ["button", "knob", "wheel", "throttle"]):
				continue
			var most: float = float((it["pos"] as Array).size() - 1) if it.has("pos") else 1.0
			var x := rng.randf() if it["kind"] in ["knob", "throttle"] else float(rng.randi_range(0, int(most)))
			_trail.append("pit " + str(it["id"]))
			full.touch._work(it, x)
			if it["kind"] in ["button", "spot"]:
				full.touch._let_go(it)
		return true
	return false


## A finger somewhere on the screen, held and dragged for a few frames. Often right on a button
## of whatever menu is up.
func _tap() -> void:
	var size := root.get_visible_rect().size
	var at := Vector2(rng.randf() * size.x, rng.randf() * size.y)
	if rng.randf() < 0.3:
		at = Vector2(size.x * rng.randf_range(0.75, 1.0), size.y * rng.randf_range(0.0, 0.5))
	var idx := rng.randi_range(0, 2)
	_touch(at, true, idx)
	for i in rng.randi_range(1, 12):
		await physics_frame
		if rng.randf() < 0.5:
			var d := InputEventScreenDrag.new()
			d.index = idx
			d.relative = Vector2(rng.randf_range(-40, 40), rng.randf_range(-40, 40))
			at += d.relative
			d.position = at
			root.push_input(d)
	_touch(at, false, idx)


func _touch(at: Vector2, down: bool, idx: int) -> void:
	var e := InputEventScreenTouch.new()
	e.index = idx
	e.position = at
	e.pressed = down
	root.push_input(e)
	if idx == 0:
		var m := InputEventMouseButton.new()       # Buttons of the menus take the emulated mouse
		m.button_index = MOUSE_BUTTON_LEFT
		m.position = at
		m.global_position = at
		m.pressed = down
		root.push_input(m)


## Somewhere else at once: an enemy position, the base, a crew waiting for a pickup; flying or landed.
func _jump(heli: Helicopter, w: Node) -> void:
	if heli.fm.crashed or heli.autopilot.is_valid() or heli.controls.on_foot:
		return
	var battle := w.get_node("Battlefield") as Battlefield
	var places: Array[Vector3] = [Vector3.ZERO, heli.fm.pos, heli.fm.pos]
	for i in battle.site_count():
		places.append(battle.site_position(i))
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.on_ground() and not s.is_dead() and rng.randf() < 0.2:
			places.append(s.pos)
	var p: Vector3 = places[rng.randi() % places.size()]
	if p.length() > 100.0:
		p += Vector3(rng.randf_range(-300, 300), 0, rng.randf_range(-300, 300)) * rng.randf()
	var g: float = w.ground_height(p)
	var land := rng.randf() < 0.6
	p.y = g + (0.0 if land else rng.randf_range(4.0, 150.0))
	_note("jump to %s%s" % [Vector3i(p), " landed" if land else ""])
	heli.fm.reset(p, rng.randf() * 360.0)
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	if land:
		heli.controls.collective = 0.0
		heli.controls.cyclic = Vector2.ZERO
	else:
		heli.fm.pos = p
		heli.fm.on_ground = false
		heli.controls.collective = rng.randf_range(0.4, 0.8)


func _kill_someone(w: Node) -> void:
	var battle := w.get_node("Battlefield") as Battlefield
	var r := rng.randf()
	var enemy_air := battle.air_targets.filter(func(h) -> bool: return is_instance_valid(h))
	var other_air := battle.other_aircraft.filter(func(h) -> bool: return is_instance_valid(h))
	if r < 0.4 and not enemy_air.is_empty():
		var h: Helicopter = enemy_air[rng.randi() % enemy_air.size()]
		_note("shoot down " + h.name)
		h.take_round(h.aim_point() + Vector3(0, 0, 6), Vector3(0, 0, -1), 4000.0, 20.0, "atgm", 0.0)
	elif r < 0.7 and not other_air.is_empty():
		var o: Helicopter = other_air[rng.randi() % other_air.size()]
		_note("hit " + o.name)
		for i in 6:
			o.take_round(o.aim_point() + Vector3(0, 0, 6), Vector3(0, 0, -1), 400.0, 20.0, "127x108", 800.0)
	elif not battle.soldiers.is_empty():
		var s: SoldierBrain = battle.soldiers[rng.randi() % battle.soldiers.size()]
		_note("blast at " + s.callsign)
		battle.blast_at(s.pos, 12.0, 200.0, s.pos + Vector3(30, 10, 0))
