extends SceneTree
## The jets' WEAPON and FIRE buttons on the Germany map: what the button goes through, a missile on an enemy jet, a
## Maverick on a wreck. godot --headless --fixed-fps 60 --path . --script res://tests/jet_weapons_test.gd -- a10|f16|...

const DT := 1.0 / 60.0
var fails := 0
var id := "f16"
var world: Node3D
var heli: Helicopter
var fm: PlaneFlightModel
var w: JetWeapons


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty(): id = args[0]
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false          # neither is saved
	GameSettings.aircraft_id = id
	GameSettings.wingmen = 0
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _press(button: String) -> void:
	var c := heli.controls
	var p := c.weapon_center(button)
	c._touch_down(5, p)
	c._touch_up(5)


func _fly(at: Vector3, to: Vector3, speed: float) -> void:
	var d := to - at
	fm.start_flying(at, rad_to_deg(atan2(d.x, -d.z)), speed)
	fm.gear = 0.0
	heli.gear_target = 1.0
	heli.controls.collective = 0.8


## Points the whole aircraft at `goal` for `seconds` or until `done`.
func _point(goal: Callable, seconds: float, done: Callable) -> bool:
	for i in int(seconds / DT):
		if done.call(): return true
		var at: Vector3 = goal.call()
		if at == Vector3.INF: break
		var d := (at - fm.pos).normalized()
		fm.basis = Basis.looking_at(d, Vector3.UP)
		fm.vel = d * fm.vel.length()
		fm.ang_vel = Vector3.ZERO
		await physics_frame
	return done.call()


func _run() -> void:
	for i in 3: await process_frame
	heli = world.get_node("BlackHawk")
	fm = heli.wings()
	w = heli.weapons
	fm.turbulence = 0.0
	var c := heli.controls
	_check("%s carries %s" % [heli.def.display_name, w.carried.map(func(k: String) -> String: return "%s %d" % [w.title(k), w.left(k)])], heli.def.id == id and not w.carried.is_empty())
	_check("one FIRE button, and WEAPON where there is something to switch to", c.weapon_button_shown("jet_fire") and c.weapon_button_shown("weapon") == (w.carried.size() > 1)
		and not c.weapon_buttons.has("cannon") and not c.weapon_buttons.has("bomb"))
	for k: String in w.carried:
		_check("a node for every %s" % w.title(k), k in ["gun", "camera"] or (heli.missiles.rail_nodes() + heli.bombs.nodes() + w.missiles.map(func(m: Array) -> Node3D: return m[1])).all(func(n: Node3D) -> bool: return n != null))
	var seen: Array = []
	for i in w.carried.size():
		seen.append(w.current())
		_press("weapon")
	_check("WEAPON goes through all of them and back to the first: %s" % [seen], seen == Array(w.carried) and w.picked == 0)
	fm.engine_on = true
	fm.rpm = 1.0
	for i in 60: await physics_frame
	var full: FullPit = world.get_node_or_null("FullPit")
	if full and full.sys: full.sys.quick_start(1.0)
	for k: String in w.carried:
		if k in ["gun", "bomb"]: continue
		if k in JetWeapons.GROUND: await _maverick(k)
		elif k == "camera": await _cameras()
		else: await _air(k)
	_check("nothing broke (%s)" % fm.crash_reason, not fm.crashed)
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _air(kind: String) -> void:
	var strike: AirStrike = world.get_node("AirStrike")
	w.pick(kind)
	var had := w.left(kind)
	var down := false
	for shot in 2:
		strike.launch("su25", 1, 6000.0)
		for i in 30: await physics_frame
		var foe: Helicopter = strike.live()[-1]
		foe.flares.left = 0                       # it would throw them
		foe.radar.chaff_left = 0
		_fly(foe.fm.pos - foe.fm.vel.normalized() * (1700.0 if kind in ["r60", "aim9"] else 2600.0) + Vector3(0, 250.0, 0), foe.fm.pos, 200.0)
		var goal := func() -> Vector3: return foe.fm.pos if is_instance_valid(foe) else Vector3.INF
		if shot == 0:
			_press("jet_fire")
			_check("%s stays on its rail without a lock" % w.title(), w.left(kind) == had)
		var got := await _point(goal, 6.0, w.locked)
		_check("%s locks on the enemy jet: %s, with its tone and box" % [w.title(), w.target_name()], got and w.target_name() != "" and w.tone() == 1.0 and w.target_spot() != Vector2.INF)
		_check("nothing about it is written on the screen (%s)" % heli.controls.message, not _written())
		var before := w.left(kind)
		_press("jet_fire")
		_check("FIRE sends one off (%d left)" % w.left(kind), w.left(kind) == before - 1 and w.air.logic.missiles.size() > 0)
		var gone := func() -> bool: return w.air.logic.missiles.is_empty()
		await _point(goal, 14.0, gone)
		for i in 120: await physics_frame
		# the second one may find the first aircraft again; a Su-25 often flies on with one of these in an engine
		down = not is_instance_valid(foe) or strike.live().any(func(h: Helicopter) -> bool: return h.fm.crashed or h.damage.integrity() < 0.75 or h.damage.zones.any(func(z: HeliDamageModel.Zone) -> bool: return z.fraction() < 0.25))
		if down: break
	_check("it brings the jet down or cripples it (%d hits)" % w.air.hits, down and w.air.hits > 0)


## A photo jet over the wrecks: the pictures show them, and count once it is well away.
func _cameras() -> void:
	var hulks: Array = world.get_node("AirStrike")._drill.hulks
	w.pick("camera")
	var home: Array = []
	w.photos_home.connect(func(at: Vector3, seen: Array) -> void: home.append([at, seen]))
	var goal: VehicleBrain = hulks[0]
	var film := w.left()
	_fly(goal.pos + Vector3(0, 300, 100), goal.pos + Vector3(0, 300, -4000), 200.0)
	_press("jet_fire")
	_check("FIRE takes a picture (%d left)" % w.left(), w.left() == film - 1 and w.photos.size() == 1 and goal in w.photos[0][1])
	for i in 30: await physics_frame
	_check("near the enemy it does not count yet", home.is_empty())
	_fly(goal.pos + Vector3(0, 900, -4600), goal.pos + Vector3(0, 900, -9000), 200.0)
	for i in 10: await physics_frame
	_check("away from there it does: %s" % heli.controls.message, home.size() == 1 and goal in home[0][1] and heli.controls.message.begins_with("PHOTOS: "))


func _maverick(kind: String) -> void:
	var hulks: Array = world.get_node("AirStrike")._drill.hulks
	w.pick(kind)
	var goal: VehicleBrain = hulks[0]
	_fly(goal.pos + Vector3(1500, 700, 2000), goal.pos, 140.0)
	var aim := func() -> Vector3: return goal.pos + Vector3(0, 1, 0)
	var got := await _point(aim, 5.0, w.locked)
	_check("%s locks: %s %s" % [w.title(), w.target_name(), heli.missiles_safe], got)
	if not got: return
	goal = w.target
	_press("jet_fire")
	_check("it leaves its rail (%d left, %s)" % [w.left(), heli.controls.message], w.left() == 1 and not (heli.missiles.rail_nodes()[0] as Node3D).visible)
	# and turns away: nobody has to hold the nose there
	_fly(fm.pos + Vector3(0, 300, 0), fm.pos + Vector3(1000, 0, -1000), 150.0)
	for i in int(20.0 / DT):
		await physics_frame
		if heli.missiles.in_flight() == 0: break
	_check("the vehicle is destroyed (%s)" % goal.kind, goal.destroyed)


## Lock and launch belong to the tone and the head-up display, never to the screen.
func _written() -> bool:
	var all := heli.controls.message + " " + " ".join(heli.controls.hud_lines)
	for word: String in ["LOCK", "NO TARGET", "AIM-", "WEAPON", "AWAY"]:
		if word in all: return true
	return false
