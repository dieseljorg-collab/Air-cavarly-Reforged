extends SceneTree
## Downed pilot on foot: godot --headless --path . --script res://tests/evade_test.gd
## 1. A survivable crash: once the wreck lies still the crash panel offers BAIL OUT.
## 2. BAIL OUT: the pilot is on the ground by the wreck, the flight controls hide, the camera is
##    over his shoulder, and a search party is on its way.
## 3. The move stick walks him the way the camera looks; HIDE makes him slow and hard to spot,
##    and an insurgent who would see him standing doesn't see him crouched in the open at
##    80 m; a shot gives him away.
## 4. The search party sweeps the ground round him.
## 5. The rescue launches, asks for smoke, lands at the smoke, and he boards: RESCUED, the
##    squad comes too, and the rescue flies home. OK puts everything back for flying.
## 6. Shot dead on foot: KILLED IN ACTION. Down and reached by the enemy: CAPTURED.
## 7. A very hard crash can kill the pilot: no BAIL OUT then.

const DT := 1.0 / 30.0

var fails := 0
var heli: Helicopter
var battle: Battlefield
var evade: EvadeDirector
var controls: TouchControls
var csar: CsarDirector


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run(seconds: float, until: Callable = Callable()) -> float:
	var t := 0.0
	while t < seconds:
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)
		evade.step(DT)
		if evade.cam:
			evade.cam._process(DT)
		t += DT
		if until.is_valid() and until.call():
			break
	return t


## Fly it into the ground at `sink` m/s at `at`, engine off, and wait for the wreck to settle.
func _crash(at: Vector2, sink: float) -> void:
	controls.crash_dialog = {}
	heli._reset()
	var p := Vector3(at.x, 0, at.y)
	p.y = float(heli.fm.ground_height.call(p)) + 6.0
	heli.fm.reset(p, 30.0)
	heli.fm.on_ground = false
	heli.fm.vel = Vector3(0, -sink, 3.0)
	heli.fm.engine_on = false
	heli.fm.rpm = 0.2
	_run(20.0, func() -> bool: return heli.fm.crashed and controls.crash_dialog.get("bail", false))


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	evade = world.get_node("Evade")
	csar = world.get_node("CSAR")
	controls = heli.controls
	for n in [heli, battle, world.get_node("AirDefense"), world.get_node("FobService"), csar, world.get_node("RadioCalls"), evade]:
		n.set_process(false)
		n.set_physics_process(false)
	var said: Array[String] = []
	battle.said.connect(func(t: String) -> void: said.append(t))
	var spot := csar.pick_spot()
	print("  crash spot ", spot, " ", spot.distance_to(MapLayout.FOB), " m from the base")

	# 1. a survivable crash
	_crash(spot, 9.0)
	_check("the aircraft crashed (%s, %.1f m/s)" % [heli.fm.crash_reason, heli.fm.worst_impact], heli.fm.crashed)
	if not evade.pilot_alive:
		print("  (the dice killed the pilot at %.1f m/s; trying again)" % heli.fm.worst_impact)
		evade.pilot_alive = true
		_run(2.0)
	_check("the crash panel offers BAIL OUT once the wreck is still", controls.crash_dialog.get("bail", false))
	var labels := []
	for b in controls._buttons():
		labels.append(b[1])
	_check("BAIL OUT button next to OK, RESTART (%s)" % ", ".join(PackedStringArray(labels)), labels.has("BAIL OUT") and labels.has("OK, RESTART"))

	# 2. bail out
	var n_before := battle.soldiers.size()
	controls.action.emit("crash_bail")
	var p := evade.pilot
	_check("bailed out: pilot on the ground", evade.active and p != null and p.alive() and p.on_ground())
	_check("pilot a few metres from the wreck (%.1f m)" % p.pos.distance_to(heli.global_position),
		Vector2(p.pos.x - heli.global_position.x, p.pos.z - heli.global_position.z).length() < 8.0)
	_check("flight controls hidden, crash panel gone", controls.on_foot and controls.crash_dialog.is_empty() and controls._buttons().is_empty())
	_check("camera current, first person by default", evade.cam != null and evade.cam.current and evade.cam.first_person)
	evade.cam._place(0.0)
	var eye_h := evade.cam.global_position.y - p.pos.y
	_check("eye at standing height (%.2f m)" % eye_h, eye_h > 1.45 and eye_h < 1.75)
	var body: Node3D = battle.nodes[p.id]
	var hidden_ok := true
	for g: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		if g.layers & evade.cam.cull_mask:
			hidden_ok = false
	_check("his own body is hidden from the first-person camera", hidden_ok)
	_check("carbine held in view", evade.cam._gun != null and evade.cam._gun.visible)
	evade.cam.toggle_view()
	evade.cam._place(0.0)
	var back_d := Vector2(evade.cam.global_position.x - p.pos.x, evade.cam.global_position.z - p.pos.z).length()
	var shown := false
	for g: GeometryInstance3D in body.find_children("*", "GeometryInstance3D", true, false):
		if g.layers & evade.cam.cull_mask:
			shown = true
	_check("VIEW: over the shoulder (%.1f m back), body drawn again" % back_d, not evade.cam.first_person and back_d > 1.5 and shown and not evade.cam._gun.visible)
	evade.cam.toggle_view()
	_check("a search party of %d is coming" % evade.hunters.size(), evade.hunters.size() >= 4 and battle.soldiers.size() > n_before)
	_check("pilot is nobody's squad (PICK UP leaves him alone)", battle.squad_of.get(p.id) == -99)

	# 3. walking, hiding, being seen
	for h in evade.hunters:
		h.pos = Vector3(4000, 0, 4000)        # out of the way for now
		h.guard_post = h.pos
		h._has_goal = false
	evade.cam.yaw = 0.0
	p.health = p.max_health()
	var start := p.pos
	p.move = Vector2(0, 1)
	_run(2.0)
	var moved := p.pos - start
	_check("stick forward walks him the way the camera looks (%.1f m, dir %s)" % [Vector2(moved.x, moved.z).length(), moved.normalized()],
		Vector2(moved.x, moved.z).length() > 3.5 and moved.z < -3.0)
	p.running = true
	start = p.pos
	_run(2.0)
	var run_d := Vector2(p.pos.x - start.x, p.pos.z - start.z).length()
	_check("RUN is about twice as fast (%.1f m in 2 s)" % run_d, run_d > 7.5)
	p.running = false
	p.move = Vector2.ZERO
	p.hiding = true
	evade.night = null
	_run(0.5)
	var crouch_h := evade.cam.global_position.y - p.pos.y
	_check("crouched: eye lower (%.2f m)" % crouch_h, crouch_h < 1.2)
	p.in_vegetation = false
	var c_hide := p.conceal()
	p.hiding = false
	_run(0.3)
	var c_stand := p.conceal()
	_check("crouched still is hidden (%.2f), standing much less (%.2f)" % [c_hide, c_stand], c_hide >= 0.5 and c_stand < 0.3)
	var spotter: SoldierBrain = evade.hunters[0]
	var nothing: Array[AABB] = []
	p.concealment = c_stand
	var sees_standing := false
	for k in 12:
		# somewhere 80 m off with a clear line over the hills
		spotter.pos = p.pos + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * 80.0
		spotter.pos.y = battle.ground_y(spotter.pos)
		if spotter.can_see(p, nothing):
			sees_standing = true
			break
	p.concealment = c_hide
	var sees_hiding := spotter.can_see(p, nothing)
	_check("an insurgent 80 m off sees him standing, not hiding", sees_standing and not sees_hiding)
	p.hiding = true
	p.trigger = true
	_run(0.25)
	p.trigger = false
	_check("a shot gives him away (concealment %.2f, %d shots)" % [p.concealment, p.shots], p.concealment == 0.0 and p.shots >= 1)
	_check("...and the enemy know where he is", battle.contacts(SoldierBrain.ENEMY).has(p.id))
	_run(6.0)
	_check("lying low again after the noise (%.2f)" % p.concealment, p.concealment >= 0.5)

	# 4. the search: the hunters sweep round him
	for h in evade.hunters:
		var a := randf() * TAU
		h.pos = p.pos + Vector3(cos(a), 0, sin(a)) * 300.0
		h.pos.y = battle.ground_y(h.pos)
		h.state = SoldierBrain.State.GUARD
		h._has_goal = false
	battle._contacts[SoldierBrain.ENEMY].clear()
	evade._search_t = 0.0
	_run(0.2)
	var sweeping := 0
	for h in evade.hunters:
		if h._has_goal and h._goal.distance_to(p.pos) < 160.0:
			sweeping += 1
	_check("the search party sweeps the ground within 160 m of him (%d of %d)" % [sweeping, evade.hunters.size()], sweeping >= evade.hunters.size() - 1)

	# 5. the rescue: clear the enemy away so the LZ is cold
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s.pos.distance_to(p.pos) < 1500.0:
			s._die()
	evade._second_t = INF
	evade.launch_t = evade.time + 0.5
	_run(1.0)
	_check("the rescue launched", evade.rescue != null and evade.rescue_state == "inbound")
	var launched := evade.rescue_pilot.pos
	var smoke_asked := func() -> bool: return said.any(func(t: String) -> bool: return t.contains("POP SMOKE"))
	var tt := _run(240.0, smoke_asked)
	_check("asks for smoke on the way in (%.0f s)" % tt, smoke_asked.call())
	evade.pop_smoke()
	_check("SMOKE pops violet smoke beside him (%d left)" % evade.smokes_left, evade.smokes_left == EvadeDirector.SMOKES - 1 and evade.smoke_at.distance_to(p.pos) < 11.0)
	tt = _run(240.0, func() -> bool: return evade.rescue_state == "ground")
	_check("lands at the smoke (%.0f s, %.0f m from it, %.0f m from him)" % [tt, Vector2(evade.lz.x - evade.smoke_at.x, evade.lz.z - evade.smoke_at.z).length(),
		Vector2(evade.rescue_pilot.pos.x - p.pos.x, evade.rescue_pilot.pos.z - p.pos.z).length()],
		evade.rescue_state == "ground" and Vector2(evade.rescue_pilot.pos.x - evade.smoke_at.x, evade.rescue_pilot.pos.z - evade.smoke_at.z).length() < 30.0)
	# walk to the door
	var walk := func() -> bool:
		var to := evade.rescue_pilot.pos - p.pos
		evade.cam.yaw = atan2(-to.x, -to.z)
		p.move = Vector2(0, 1)
		return evade.result != ""
	p.hiding = false
	p.running = true
	tt = _run(60.0, walk)
	_check("ran to the door and boarded: RESCUED (%.0f s)" % tt, evade.result == "rescued" and controls.crash_dialog.get("title", "") == "RESCUED")
	print("  ", controls.crash_dialog.get("text", ""))
	_check("flight controls back for the panel, on-foot controls gone", not controls.on_foot and evade.ui == null)
	_check("the rescue flies off home", evade.rescue_state == "outbound")
	_run(5.0)
	_check("...climbing away (%.0f m up)" % evade.rescue_pilot.agl(heli.fm.ground_height), evade.rescue_pilot.agl(heli.fm.ground_height) > 10.0)
	controls.action.emit("crash_ok")
	_check("OK: a new aircraft at the base, the flying camera back", not heli.fm.crashed and evade.cam == null and (world.get_node("HeliCamera") if world.has_node("HeliCamera") else null) == null)
	var hc: Camera3D = null
	for c in world.get_children():
		if c is HeliCamera:
			hc = c
	_check("heli camera current again", hc != null and hc.current and hc.is_processing())
	_check("rescue aircraft gone, ready for the next crash", evade.rescue == null and evade.pilot == null and not evade.active)

	# 6a. killed on foot
	_crash(spot + Vector2(60, 40), 13.0)
	evade.pilot_alive = true
	evade.pilot_hurt = false
	_run(1.5)
	controls.action.emit("crash_bail")
	_check("bailed out again", evade.active)
	evade.pilot.on_shot_at(evade.pilot.pos + Vector3(50, 0, 0), true, 999.0)
	_run(0.2)
	_check("shot dead: KILLED IN ACTION", evade.result == "kia" and controls.crash_dialog.get("title", "") == "KILLED IN ACTION")
	controls.action.emit("crash_ok")

	# 6b. down, and the enemy reach him
	_crash(spot + Vector2(-60, 40), 13.0)
	evade.pilot_alive = true
	evade.pilot_hurt = false
	_run(1.5)
	controls.action.emit("crash_bail")
	p = evade.pilot
	p.on_shot_at(p.pos + Vector3(50, 0, 0), true, 150.0)
	_check("badly hit: down and bleeding, not dead (%s)" % p.state_name(), p.state == SoldierBrain.State.WOUNDED)
	p.move = Vector2(0, 1)
	start = p.pos
	_run(2.0)
	_check("crawls slowly (%.2f m in 2 s)" % Vector2(p.pos.x - start.x, p.pos.z - start.z).length(),
		Vector2(p.pos.x - start.x, p.pos.z - start.z).length() < 1.5)
	var h: SoldierBrain = evade.hunters[0]
	h.pos = p.pos + Vector3(2.5, 0, 0)
	h.state = SoldierBrain.State.GUARD
	_run(0.2)
	_check("reached by the enemy: CAPTURED", evade.result == "captured" and controls.crash_dialog.get("title", "") == "CAPTURED")
	controls.action.emit("crash_ok")

	# 7. a crash nobody walks away from
	var hit := Battlefield.crash_severity(30.0)
	_check("a 30 m/s impact kills the crew %.0f%% of the time" % (hit.x * 100.0), hit.x > 0.9)
	_crash(spot + Vector2(0, -80), 9.0)
	heli.fm.crashed = true
	evade._rolled = true
	evade.pilot_alive = false
	controls.crash_dialog = {"title": "CRASHED", "text": "test"}
	_run(1.5)
	_check("pilot killed: no BAIL OUT, the panel says so", not controls.crash_dialog.get("bail", false) and str(controls.crash_dialog.get("title")).contains("PILOT KILLED"))
	controls.action.emit("crash_bail")
	_check("BAIL OUT does nothing then", not evade.active)

	print("\n%s: %d failed" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
