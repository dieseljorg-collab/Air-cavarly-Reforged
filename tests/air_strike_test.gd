extends SceneTree
## The air strikes on the Germany map: godot --headless --path . --script res://tests/air_strike_test.gd [-- defended | -- nato | -- combat]
## The aircraft (models, clips, weapons), the practice from the menu against the hulks with nobody hurt and the
## watching camera. With "nato": the same by the Cobras, A-10s and F-16s. With "defended": the same strike flown into NATO's air defence, as Defense mode will have it.

const DT := 1.0 / 30.0
var fails := 0
var world: Node3D
var strike: AirStrike
var battle: Battlefield
var controls: TouchControls
var heli: Helicopter
var button := "air_strike"
var title := "SOVIET AIR STRIKE"


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false      # neither is saved
	GameSettings.aircraft_id = "uh60"
	MissionDirector.selected = ""
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	for i in 3:
		await process_frame
	root.get_node("Battery").set_process(false)        # it would set its own rate
	Engine.max_fps = 0
	Engine.time_scale = 20.0
	Engine.physics_ticks_per_second = 600         # the game's steps of 1/30 s, twenty times as fast
	Engine.max_physics_steps_per_frame = 64
	heli = world.get_node("BlackHawk")
	var nato := "nato" in OS.get_cmdline_user_args()
	strike = world.get_node("NatoStrike" if nato else "AirStrike")
	if nato:
		button = "nato_strike"
		title = "NATO AIR STRIKE"
	battle = world.get_node("Battlefield")
	controls = heli.controls
	paused = true                                 # only the strike and what it hits go on: quicker
	for n: Node in [strike, battle]:
		n.process_mode = Node.PROCESS_MODE_ALWAYS
	for id in ["mi24v", "su25", "ah1f"]:
		_check("%s is for the computer only" % id, not AircraftDef.ORDER.has(id) and AircraftDef.by_id(id).available())
	_check("nothing comes by itself", not strike.running() and battle.air_targets.is_empty())
	_check("the menu offers it", not controls.hidden_buttons.has(button) and controls.labels[button] == title)
	if "combat" in OS.get_cmdline_user_args():
		await _combat()
	elif "defended" in OS.get_cmdline_user_args():
		await _defended()
	else:
		await _practice()
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _practice() -> void:
	var blasts: Array = []
	battle.blast.connect(func(at: Vector3) -> void: blasts.append(at))
	var over := [false]
	strike.finished.connect(func() -> void: over[0] = true)
	var photos := []
	strike.photographed.connect(func(kind: String, _at: Vector3) -> void: photos.append(kind))
	var lost := [0]
	strike.lost.connect(func(_h: Helicopter) -> void: lost[0] += 1)
	controls.action.emit(button)
	_check("it starts, and the button now watches", strike.running() and controls.labels[button] == "WATCH THE AIR STRIKE")
	controls.action.emit(strike.other._plan["id"])
	_check("the other side waits", not strike.other.running())
	var t := 0.0
	var low := INF
	var seen := {}
	var states := {}
	var arms := {}
	var watched := false
	while not over[0] and t < 800.0:
		await physics_frame
		t += DT
		for c: Variant in strike._all():
			var h: Helicopter = c.heli
			if not seen.has(h):
				seen[h] = String(h.name)
				_model(h)
			if h.fm.crashed:
				print("  crashed: ", h.name, " ", h.fm.crash_reason, " in ", c.state)
			low = minf(low, h.fm.pos.y - float(h.fm.ground_height.call(h.fm.pos)))
			states["%s %s" % [h.def.id, c.state]] = true
			arms[h.name] = [h.rockets.left, h.missiles.left, h.cannon.ammo, c.bombs.left if c is AttackJet else 0, h.damage.integrity()]
		if not watched and t > 45.0 and not strike.jets.is_empty():
			watched = true
			controls.action.emit(button)
			await process_frame
			strike._look(0.0)                 # it flew on since, this test runs fast
			_check("a camera flies beside one of them", strike.watching and root.get_camera_3d() == strike.cam and strike.cam.global_position.distance_to(strike._shown.global_position) < 40.0)
			controls.action.emit("view")
			_check("CAMERA goes back", not strike.watching and root.get_camera_3d() is HeliCamera)
	print("  ", states.keys(), "\n  ", arms, "  lowest %.0f m" % low)
	_check("over after %.0f s, everybody home" % t, over[0] and lost[0] == 0)
	var kinds: Array = strike._plan["waves"].map(func(w: Array) -> String: return w[0])
	_check("all of them came: %s" % [kinds], strike._plan["waves"].all(func(w: Array) -> bool: return seen.values().filter(func(n: String) -> bool: return w[0] in n).size() == w[1]))
	_check("the photo jet brought its pictures home", photos.size() == 1 and photos[0] in AirStrike.PHOTO)
	_check("nobody shot his own wingman", arms.values().all(func(a: Array) -> bool: return a[4] > 0.999))
	_check("they kept clear of the ground", low > 12.0)
	var hulks: Array = strike._drill.hulks
	var dead := hulks.filter(func(v: VehicleBrain) -> bool: return v.destroyed).size()
	var wild := 0
	var near := 0
	for b: Vector3 in blasts:
		var d := INF
		for v: VehicleBrain in hulks:
			d = minf(d, Vector2(b.x - v.pos.x, b.z - v.pos.z).length())
		wild += int(d > 260.0)
		near += int(d < 40.0)
	_check("%d of %d hulks destroyed" % [dead, hulks.size()], dead >= 4)
	_check("%d explosions, %d within 40 m of a hulk, %d further than 260 m" % [blasts.size(), near, wild], blasts.size() > 25 and near > blasts.size() * 0.5 and wild == 0)
	_check("nobody is left in the sky", battle.air_targets.is_empty() and strike.live().is_empty())
	_check("the line at the airfield is unharmed", strike._drill.line.values().all(func(v: VehicleBrain) -> bool: return not v.destroyed))
	_check("the button offers the next one", controls.labels[button] == title)


## Two F-15s against two MiG-29s: they find each other, fire, and it ends.
func _combat() -> void:
	strike = world.get_node("NatoStrike")
	var east := world.get_node("AirStrike") as AirStrike
	for n: Node in [strike, east]:
		n.process_mode = Node.PROCESS_MODE_ALWAYS
	controls.action.emit("air_combat")
	_check("it starts on both sides", strike.running() and east.running() and controls.labels["air_combat"] == "WATCH THE AIR COMBAT")
	var over := {}
	var down := {"f15": 0, "mig29": 0}
	for s: AirStrike in [strike, east]:
		s.finished.connect(func() -> void: over[s] = true)
		s.lost.connect(func(h: Helicopter) -> void:
			down[h.def.id] += 1
			print("  ", h.name, " down: ", h.fm.crash_reason))
	var t := 0.0
	var fired := {}
	var gun := {}
	var states := {}
	var warned := {}
	var low := INF
	var near := INF
	var parts := {}
	while over.size() < 2 and t < 420.0:
		await physics_frame
		t += DT
		for s: AirStrike in [strike, east]:
			for j: FighterJet in s.jets:
				if not parts.has(j.heli.name):
					parts[j.heli.name] = true
					_model(j.heli)
					_check("%s: its missiles hang on it" % j.heli.name, j.missiles_left() == j.heli.def.air_missiles.size() and j._nodes.all(func(n: Array) -> bool: return n[1] != null and (n[1] as Node3D).is_visible_in_tree()))
				fired[j.heli.name] = j.fired
				gun[j.heli.name] = j.heli.cannon.ammo
				states["%s %s" % [j.heli.def.id, j.state]] = true
				warned[j.heli.name] = maxi(int(warned.get(j.heli.name, -1)), j.heli.radar.level())
				if j.alive() and j.heli.damage.integrity() > 0.99:
					low = minf(low, j.heli.fm.pos.y - float(j.heli.fm.ground_height.call(j.heli.fm.pos)))
				if is_instance_valid(j.target):
					near = minf(near, j.heli.fm.pos.distance_to(j.target.fm.pos))
	print("  ", states.keys(), "\n  missiles fired ", fired, "  shells left ", gun, "  warned ", warned, "  hits ", strike.air_missiles.hits, "/", strike.air_missiles.launches, " and ", east.air_missiles.hits, "/", east.air_missiles.launches, "  lost ", down, "  nearest %.0f m, lowest %.0f m" % [near, low])
	_check("over after %.0f s" % t, over.size() == 2)
	_check("both sides fired missiles", strike.air_missiles.launches > 0 and east.air_missiles.launches > 0)
	_check("somebody was hit", strike.air_missiles.hits + east.air_missiles.hits > 0)
	_check("they heard each other's radar", warned.values().any(func(l: int) -> bool: return l >= RadarDefence.Level.LOCK))
	_check("nobody flew into the ground by himself", low > 25.0)
	_check("nothing is left in the air", battle.air_targets.is_empty() and strike.live().is_empty() and strike.air_missiles.logic.missiles.is_empty())
	_check("the hulks are untouched", strike._drill.hulks.all(func(v: VehicleBrain) -> bool: return not v.destroyed))
	_check("the button offers the next one", controls.labels["air_combat"] == "AIR COMBAT" and controls.labels["nato_strike"] == "NATO AIR STRIKE" and controls.labels["air_strike"] == "SOVIET AIR STRIKE")


## Stinger teams, Vulcans and Bradleys round the hulks.
func _defended() -> void:
	var ad := AirDefense.for_side(battle, strike.live)
	world.add_child(ad)
	ad.process_mode = Node.PROCESS_MODE_ALWAYS
	var east := atan2(strike.heading.x, strike.heading.z)
	for i in 3:
		battle.post_stinger(strike.focus + Vector3(140 + 60 * i, 0, -120 + 110 * i), east)
	for i in 2:
		battle.motor_pool.post("m167", strike.focus + Vector3(110, 0, -70 + 130 * i), east)
	var lost: Array[String] = []
	strike.lost.connect(func(h: Helicopter) -> void: lost.append(h.def.id))
	var over := [false]
	strike.finished.connect(func() -> void: over[0] = true)
	strike.practice()
	var t := 0.0
	var hurt := {}
	var flares := 0
	while not over[0] and t < 700.0:
		await physics_frame
		t += DT
		for c: Variant in strike._all():
			hurt[c.heli.name] = c.heli.damage.integrity()
			flares = maxi(flares, 64 - c.heli.flares.left)
	print("  shot down ", lost, " the rest ", hurt, " after %.0f s" % t)
	_check("NATO hits them", not lost.is_empty() or hurt.values().any(func(x: float) -> bool: return x < 0.97))
	_check("they throw flares", flares > 0)
	_check("it ends", over[0] and strike.live().is_empty() and battle.air_targets.is_empty())


func _model(h: Helicopter) -> void:
	var clips := (["Gear_Up"] if h.def.retractable_gear else []) + ([] if h.def.plane else ["Rotor_Spin", "TailRotor_Spin"])
	_check("%s: clips %s" % [h.def.id, clips], clips.all(func(c: String) -> bool: return h.anim.has(c)))
	for n in h.def.bomb_nodes + h.def.missile_nodes + h.def.main_blades + (h.def.cockpit_hide if h.def.ejection.is_empty() else []):      # CrewSeats takes the plain figures out
		if h.model.find_child(n, true, false) == null:
			_check("%s has %s" % [h.def.id, n], false)
	if h.def.retractable_gear:
		_check("%s flies with its wheels up" % h.def.id, h.anim.get_value("Gear_Up") > 0.99)
