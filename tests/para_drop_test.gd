extends SceneTree
## Paratroopers on the Germany map: godot --headless --path . --script res://tests/para_drop_test.gd -- drop|limits|call|player|marine
##   drop    the player's C-130: hook up, green light, static lines, canopies, landing, the squad together again
##   limits  too low, too fast, red light halfway, landing with everybody hooked up
##   call    an AI Hercules brings a stick of 16
##   player  PLAY AS PARATROOPER: the player jumps, steers, lands and has his stick
##   marine  MARINE, INSERT: PARACHUTE: his own squad jumps with him, the helicopter comes after

const DT := 1.0 / 30.0
const KT := HeliFlightModel.KT
var fails := 0
var world: Node3D
var heli: Helicopter
var fm: PlaneFlightModel
var battle: Battlefield
var controls: TouchControls
var para: ParaDrop
var said: Array[String] = []


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false          # neither is saved
	var part := (OS.get_cmdline_user_args() + PackedStringArray(["drop"]))[0]
	GameSettings.aircraft_id = "c130" if part in ["drop", "limits"] else "uh60"
	MissionDirector.selected = ""
	if part == "marine":
		MarineDirector.on = true
		MarineDirector.insert_mode = "para"
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_run.call_deferred(part)


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run(part: String) -> void:
	for i in 3:
		await process_frame
	paused = true
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield") if world.has_node("Battlefield") else heli.get_parent().find_children("*", "Battlefield", false, false)[0]
	controls = heli.controls
	para = world.get_node_or_null("ParaDrop")
	match part:
		"drop":
			_drop()
		"limits":
			_limits()
			_cockpit_light()
		"call":
			_call_one()
		"player", "marine":
			_player(part == "marine")
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _steps(seconds: float, kt := 130.0, until := Callable()) -> float:
	for i in int(seconds / DT):
		if until.is_valid() and until.call():
			return i * DT
		fm.cyclic = Vector2(clampf(fm.bank_deg() * -0.03, -0.3, 0.3), clampf((fm.vel.y + 0.0) * 0.05, -0.4, 0.4))
		fm.collective = clampf(fm.collective + (kt - fm.airspeed_kt()) * 0.002, 0.1, 1.0)
		fm.step(DT)
		heli.global_transform = Transform3D(fm.basis, fm.pos)
		heli._animate(DT)
		heli.load_line = ""
		para.step(DT)
		battle._physics_process(DT)
		if i % 3 == 0:
			para._process(DT)
			battle._process(DT * 3.0)
	return seconds


func _up(high: float, kt: float) -> void:
	fm = heli.wings()
	var z: Dictionary = MapLayout.LANDING_ZONES[0]
	var p := Vector3(z["center"].x - 3000.0, 0, z["center"].y)
	world.settle_map(p)
	var g := -INF
	for i in 30:
		g = maxf(g, world.ground_height(p + Vector3(i * 200.0, 0, 0)))
	p.y = maxf(g - 40.0, world.ground_height(p)) + high
	fm.start_flying(p, 90.0, kt / KT)
	fm.flap = 0.5
	fm.flap_target = 0.5
	fm.collective = 0.4
	heli.global_transform = Transform3D(fm.basis, fm.pos)


func _mine() -> Array:
	return battle.soldiers.filter(func(s: SoldierBrain) -> bool: return battle.group_of.get(s.id, "") == "squad")


func _drop() -> void:
	_check("on the ground nobody wears a parachute, the button is not there", para.men.is_empty() and not controls.weapon_buttons.has("para_drop"))
	var sent := battle.request_troops(8)
	_check("the base sends 8 more", sent == 8)
	for s: SoldierBrain in _mine():
		if s.state == SoldierBrain.State.BOARD:
			s.set_riding()
			battle._take_seat(s)
	battle.local_squad().boarding = false
	heli.set_ramp(false)
	heli.anim.set_value("Ramp_Open", 0.0)
	_up(260.0, 130.0)
	_steps(1.0)
	_check("in the air all 16 wear one: %d" % para.men.size(), para.men.size() == 16)
	_check("the button says HOOK UP", controls.weapon_buttons.get("para_drop", {}).get("label", "") == "HOOK UP")
	battle._update_label()
	_check("and so does DROP TROOPS in the menu: " + controls.labels["drop"], controls.labels["drop"] == "HOOK UP")
	battle.request_drop()
	_check("which hooks them up", para.phase == "hook")
	var t := _steps(20.0, 130.0, func() -> bool: return para.phase == "ready")
	_check("ready after %.1f s, doors open" % t, t > 3.0 and t < 12.0 and heli.doors_open(ParaDrop.DOOR_NAMES) > 0.95)
	var doors := para.men.filter(func(j: ParaJump) -> bool: return j.stage == ParaJump.DOOR)
	_check("one stands in each door", doors.size() == 2 and doors[0].side != doors[1].side)
	var tight := INF
	for a in para.men:
		for b in para.men:
			if a != b:
				tight = minf(tight, a.at.distance_to(b.at))
	_check("nobody stands in another: %.2f m" % tight, tight > 0.5)
	_check("no door opens into the hold's ramp", heli.ramp_open() < 0.01)
	_steps(0.5)
	_check("the countdown: " + heli.load_line, "PARATROOPERS" in heli.load_line and para.aim != Vector3.INF)
	var aim := para.aim
	var first_at := fm.pos
	controls.action.emit("para_drop")
	_check("green light", para.phase == "go")
	t = _steps(30.0, 130.0, func() -> bool: return para.men.is_empty())
	_check("all 16 out in %.1f s" % t, t > 7.0 and t < 11.0 and para.out.size() == 16)
	for s: SoldierBrain in _mine():
		if s.state != SoldierBrain.State.JUMP:
			print("     ", s.callsign, " ", s.state_name(), " ", s.pos, " ", battle.keep_aboard.has(s.id), " ", s.get_script().resource_path)
	_check("they count as in the air, not on the ground or aboard", battle.aboard() == 0 and _mine().filter(func(s: SoldierBrain) -> bool: return s.on_ground()).is_empty())
	var first := para.out[0]
	var most := 0.0
	var open_at := INF
	var behind := 0.0
	for i in 200:
		_steps(DT)
		most = maxf(most, first.fall.load_g)
		if first.fall.hanging() and open_at == INF:
			open_at = i * DT
	_check("every canopy is open", para.out.all(func(j: ParaJump) -> bool: return j.fall.stage == ParachuteFall.OPEN))
	var near := INF
	for a in para.out:
		for b in para.out:
			if a != b:
				near = minf(near, a.fall.pos.distance_to(b.fall.pos))
	_check("nobody in another's canopy: %.0f m" % near, near > 11.0)
	_check("the doors shut again behind them", _steps(12.0) > 0.0 and heli.doors_open(ParaDrop.DOOR_NAMES) < 0.05)
	_steps(8.0)
	t = _steps(70.0, 130.0, func() -> bool: return para.out.any(func(j: ParaJump) -> bool: return j.stage == ParaJump.ROLL))
	var down: ParaJump = para.out.filter(func(j: ParaJump) -> bool: return j.stage == ParaJump.ROLL)[0]
	_check("down at %.1f m/s, rucksack first" % -first.fall.vel.y, down.ruck >= 1.0)
	var off := Vector2(first.touch.x - aim.x, first.touch.z - aim.z).length() if first.touch != Vector3.INF else -1.0
	_steps(25.0, 130.0, func() -> bool: return para.out.is_empty())
	off = Vector2(first.touch.x - aim.x, first.touch.z - aim.z).length()
	print("     jumped at ", first_at, " ring ", aim, " landed ", first.touch, " slip ", first.slip, " wind ", fm.wind_now())
	_check("the first came down %.0f m from where the ring was" % off, off < 45.0)
	_check("all out of their harness", para.out.is_empty() and _mine().all(func(s: SoldierBrain) -> bool: return s.jump == null))
	var bad := 0
	for s: SoldierBrain in _mine():
		if absf(s.pos.y - battle.ground_y(s.pos)) > 1.0 or battle.ground_y(s.pos) < Terrain.WATER_LEVEL:
			bad += 1
	_check("everybody stands on dry ground", bad == 0)
	print("     hurt: ", para.injured, "  ", said)
	var lost := _mine().filter(func(s: SoldierBrain) -> bool: return s.is_dead()).size()
	_check("nobody died", lost == 0)
	_steps(150.0, 130.0, _together)
	_check("the squad is together again, %.0f m apart" % _spread(), _spread() < 40.0)
	var j: Soldier = battle.nodes[_mine()[0].id]
	_check("harness off, weapon back in his hands", j._kit.is_empty() and j._gun.visible)


func _together() -> bool:
	return _spread() < 30.0


func _spread() -> float:
	var fit := _mine().filter(func(s: SoldierBrain) -> bool: return s.alive())
	var mid := Vector3.ZERO
	for s: SoldierBrain in fit:
		mid += s.pos / fit.size()
	var far := 0.0
	for s: SoldierBrain in fit:
		far = maxf(far, Vector2(s.pos.x - mid.x, s.pos.z - mid.z).length())
	return far


func _limits() -> void:
	_up(100.0, 130.0)
	_steps(0.5)
	para.press()
	_steps(15.0, 130.0, func() -> bool: return para.phase == "ready")
	fm.pos.y = world.ground_height(fm.pos) + 100.0
	para.press()
	_check("too low: " + controls.message, para.phase == "ready" and controls.message.begins_with("TOO LOW"))
	_up(260.0, 190.0)
	para.press()
	_check("too fast: " + controls.message, para.phase == "ready" and controls.message.begins_with("TOO FAST"))
	_up(260.0, 130.0)
	para.press()
	_steps(1.3)
	para.press()
	var left := para.men.size()
	_check("red light stops them, %d still aboard" % left, para.phase == "ready" and left > 0 and left < 8)
	_steps(3.0)
	_check("nobody else went", para.men.size() == left or para.men.size() == left - 1)
	left = para.men.size()
	para.jump_light(true)
	_check("the cockpit's jump light lets the rest go", para.phase == "go")
	_steps(0.7)
	para.jump_light(false)
	_steps(1.0)
	left = para.men.size()
	_check("and stops them", para.phase == "ready" and left > 0)
	heli._reset()
	heli.global_transform = Transform3D(fm.basis, fm.pos)
	para.step(DT)
	_check("back at the base the others are ordinary passengers, doors shut", para.men.is_empty() and para.phase == "" \
		and battle.aboard() == left and _mine().filter(func(s: SoldierBrain) -> bool: return s.jump != null).size() == para.out.size())
	for i in int(70.0 / DT):
		para.step(DT)
	_check("those in the air came down all the same", para.out.is_empty())


## The jump light switch in the cockpit works for the men too.
func _cockpit_light() -> void:
	var pit := heli.find_children("*", "FullPit", true, false)
	if pit.is_empty():
		pit = world.find_children("*", "FullPit", true, false)
	_check("the C-130 has its cockpit", not pit.is_empty())
	if pit.is_empty():
		return
	var p := pit[0] as FullPit
	_check("its jump light reaches the paratroopers", p._para() == para)


func _call_one() -> void:
	var air: Airlift = world.get_node("Airlift")
	controls.action.emit("dropzone")
	for i in CargoOps.MANIFESTS.size() + 1:
		controls.action.emit("airlift")
	_check("after the cargo come the paratroopers: " + controls.labels["airlift"], air.chosen == Airlift.TROOPS and "PARATROOPERS" in controls.labels["airlift"])
	air.step(3.0)
	_check("one is on its way", air.flights.size() == 1)
	if air.flights.is_empty():
		return
	var f := air.flights[0]
	var c: Vector2 = f.zone["center"]
	world.settle_map(Vector3(c.x, 0, c.y))
	var t := 0.0
	var seen := ""
	while t < 300.0 and not air.flights.is_empty():
		air.step(DT)
		f.heli._animate(DT)
		if is_instance_valid(f.para):
			f.para.step(DT)
			if f.para.phase != seen:
				print("     %.0f s %s, %.0f m to go, %.0f m high, %.0f kt" % [t, f.para.phase, f.heli.fm.pos.distance_to(f.to), f.para.height(), f.heli.fm.airspeed_kt()])
				seen = f.para.phase
		battle._physics_process(DT)
		t += DT
	var men := battle.soldiers.filter(func(s: SoldierBrain) -> bool: return battle.squad_of.get(s.id, 0) == Airlift.FIRST_SQUAD)
	_check("gone again after %.0f s, 16 men brought" % t, air.flights.is_empty() and men.size() == 16)
	var mid := Vector2.ZERO
	for s: SoldierBrain in men:
		mid += Vector2(s.pos.x, s.pos.z) / men.size()
	_check("all on the ground, %.0f m from the smoke" % mid.distance_to(c), men.all(func(s: SoldierBrain) -> bool: return s.on_ground() and not s.is_dead()) and mid.distance_to(c) < 120.0)
	_check("their squad can be picked up by the player: %s" % men[0].callsign, battle.squads[Airlift.FIRST_SQUAD].heli == heli and men[0].callsign == "Airborne 1")
	heli.fm.pos = Vector3(mid.x, world.ground_height(Vector3(mid.x, 0, mid.y)) + 1.0, mid.y)
	heli.global_position = heli.fm.pos
	_check("PICK UP reaches them: %s" % [battle.in_pickup_range()], battle.in_pickup_range()[0] > 10)


## Everything that moves while he is the paratrooper.
func _ride_on(md: MarineDirector, seconds: float, until: Callable) -> float:
	var air := world.get_node("Airlift") as Airlift
	var t := 0.0
	while t < seconds and not until.call():
		heli._physics_process(DT)
		battle._physics_process(DT)
		air.step(DT)
		if is_instance_valid(md.para.drop):
			md.para.drop.step(DT)
			md.para.flight.heli._animate(DT)
		md.step(DT)
		if md.cam:
			md.cam._process(DT)
		if md.battle._label and not said.has(md.battle._label.text):
			said.append(md.battle._label.text)
		t += DT
	return t


func _player(marines: bool) -> void:
	var md := world.get_node("Marine") as MarineDirector
	if not marines:
		_check("PLAY AS PARATROOPER is in the menu", not controls.hidden_buttons.has("jump"))
		for i in 60:
			heli._physics_process(DT)
		controls.action.emit("jump")
	_check("he is on his way in the C-130", md.active and md.jumping())
	if not md.jumping():
		return
	var pp := md.para
	var m := md.marine
	_check("not aboard his own aircraft", not md.aboard())
	_ride_on(md, 0.5, func() -> bool: return false)
	_check("with a stick (%d)" % pp.drop.men.size(), pp.drop.men.size() >= 6)
	print("  drop zone %s, %.0f m from the aircraft" % [pp.zone, pp.zone.distance_to(heli.global_position)])
	var z := pp.zone
	var bumps := 0.0
	for k: Vector3 in [Vector3(60, 0, 0), Vector3(-60, 0, 0), Vector3(0, 0, 60), Vector3(0, 0, -60)]:
		bumps = maxf(bumps, absf(battle.ground_y(z + k) - battle.ground_y(z)))
	_check("the drop zone is fairly level (%.1f m)" % bumps, bumps < 12.0)
	var t := _ride_on(md, 90.0, func() -> bool: return pp.drop.phase == "hook" and m.jump.stage >= ParaJump.UP)
	print("  sat for %.0f s" % t)
	_check("he sits first, then stands up and hooks up", t > 5.0 and m.jump.stage in [ParaJump.UP, ParaJump.STAND])
	t += _ride_on(md, 40.0, func() -> bool: return pp.drop.phase == "ready")
	if m.jump == null or pp.drop.phase != "ready":
		_check("ready to jump", false)
		return
	_check("first man in the right door", m.jump.stage == ParaJump.DOOR and m.jump.side > 0.0)
	pp._touches[0] = "jump"
	_ride_on(md, 1.0, func() -> bool: return pp.drop.phase == "go")
	_check("JUMP does nothing at the red light", m.jump.stage == ParaJump.DOOR)
	pp._touches.clear()
	t += _ride_on(md, 60.0, func() -> bool: return pp.drop.phase == "go")
	_check("green light (%.0f s)" % t, pp.drop.phase == "go")
	_ride_on(md, 1.0, func() -> bool: return false)
	_check("he waits for JUMP", m.jump.stage == ParaJump.DOOR)
	pp._touches[0] = "jump"
	_ride_on(md, 3.0, func() -> bool: return m.jump.in_air())
	pp._touches.clear()
	_check("out of the door", m.jump.in_air())
	_ride_on(md, 6.0, func() -> bool: return m.jump.fall.stage == ParachuteFall.OPEN)
	_check("his canopy is the steerable one and open", m.jump.fall.glide > 3.0 and m.jump.fall.hanging())
	# LEFT turns him left; then steer for the smoke
	var h0 := m.jump.fall.heading
	pp._touches[0] = "left"
	_ride_on(md, 2.0, func() -> bool: return false)
	pp._touches.clear()
	_check("LEFT turns him left", wrapf(m.jump.fall.heading - h0, -PI, PI) > 0.3)
	var air := 0.0
	while m.jump and m.jump.in_air() and air < 90.0:
		var f := m.jump.fall
		var to := pp.zone - (f.pos + heli.fm.wind * (pp.height() / f.sink))
		var want := atan2(-to.x, -to.z)
		var e := wrapf(want - f.heading, -PI, PI)
		pp._touches.clear()
		if absf(e) > 0.15:
			pp._touches[0] = "left" if e > 0.0 else "right"
		air += _ride_on(md, 0.1, func() -> bool: return false)
	pp._touches.clear()
	_check("down after %.0f s, %.0f m from the smoke" % [air, pp.miss], air > 15.0 and pp.miss < 120.0)
	_ride_on(md, 10.0, func() -> bool: return not md.jumping())
	_check("out of his harness, on foot (%s)" % m.state_text() if m.has_method("state_text") else "out of his harness", not md.jumping() and m.on_ground() and m.jump == null)
	_check("unhurt or nearly (%d)" % int(m.health), m.health > 40.0)
	_check("stands on the ground", absf(m.pos.y - float(md.ground.call(m.pos))) < 0.3)
	_ride_on(md, 30.0, func() -> bool: return md.squad_follow)
	_check("the stick is his squad now", md._on_ground_count() >= 5)
	var far := 0.0
	_ride_on(md, 60.0, func() -> bool: return false)
	for s: SoldierBrain in battle.soldiers:
		if s != m and s.team == SoldierBrain.FRIENDLY and s.on_ground() and s.alive() and battle.squad_of.get(s.id, -1) == 0 and not s.wounded:
			far = maxf(far, s.pos.distance_to(m.pos))
	print("  farthest man after a minute: %.0f m; health %d" % [far, int(m.health)])
	m.move = Vector2(0, 1)
	var was := m.pos
	_ride_on(md, 2.0, func() -> bool: return false)
	_check("he walks", m.alive() and m.pos.distance_to(was) > 1.0 or not m.alive())
	if marines:
		print("  helicopter: ", md.state)
		_check("the helicopter comes after them", md.state in ["overwatch", "gun_run", "rtb", "repair", "down", "wreck"])
	else:
		md.radio("pilot")
		_check("back in the pilot's seat", not md.active and not controls.on_foot)
	for l in said:
		print("  ", l)
