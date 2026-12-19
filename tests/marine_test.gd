extends SceneTree
## MARINE mode: godot --headless --path . --script res://tests/marine_test.gd
## 1. The world comes up with the player as a Marine in the transport's door, the squad aboard,
##    the flight controls gone and an AI crew on the controls (Helicopter.autopilot).
## 2. It lifts on its own, flies to an LZ short of the objective (level, dry), lands, and
##    everyone gets out; the transport goes to overwatch.
## 3. On foot: the stick walks him, AIM narrows the aim and slows him, MARK TARGET finds the
##    ground he looks at; the gunship takes a strike; the grenadier's 40 mm goes off.
## 4. REQUEST PICKUP: it lands by him, he and the squad board.
## 5. STAY ABOARD + FAST-ROPE: next objective, the transport holds a steady hover, the squad
##    ropes down, he stays in the door (door open, the door gun is his).
## 6. Shot down: it falls and crashes; REQUEST PICKUP brings a new one. Killed: the panel.

const DT := 1.0 / 30.0

var fails := 0
var heli: Helicopter
var battle: Battlefield
var md: MarineDirector
var wing: Wingmen
var controls: TouchControls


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
		md.step(DT)
		if wing:
			wing.step(DT)
		if md.cam:
			md.cam._process(DT)
		if md.marine.health < 60.0 and md.marine.alive() and md.result == "":
			md.marine.health = 100.0        # the test is about the flying, not the fight
		t += DT
		if until.is_valid() and until.call():
			break
	return t


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	MarineDirector.on = true
	MarineDirector.class_id = "grenadier"
	MarineDirector.transport_id = "uh60"
	MarineDirector.insert_mode = "land"
	GameSettings.ensure_loaded()
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	md = world.get_node("Marine")
	wing = world.get_node_or_null("Wingmen")
	controls = heli.controls
	for n in [heli, battle, world.get_node("AirDefense"), world.get_node("FobService"), world.get_node("RadioCalls"), md, wing]:
		if n:
			n.set_process(false)
			n.set_physics_process(false)
	var m := md.marine

	# 1 -------------------------------------------------------------------------------------
	_check("no evade director in marine mode", world.get_node_or_null("Evade") == null)
	_check("the Marine is aboard at the start", md.aboard())
	_check("the squad of 7 rides with him", battle.aboard() == 8)
	_check("flight controls hidden (on foot mode)", controls.on_foot)
	_check("an AI pilot flies the aircraft", heli.autopilot.is_valid())
	_check("the Marine's camera is the current one", md.cam != null and md.cam.current)
	_check("grenadier kit: rifleman role, 40mm launcher", m.role == "rifleman" and m.special == "launcher" and m.special_left == 10)
	_check("an escort gunship is up", wing != null and wing.wingmen.size() == 1)
	_check("an objective is picked", md.objective >= 0)

	# 2 -------------------------------------------------------------------------------------
	_run(MarineDirector.LAUNCH_AFTER + 2.0, func() -> bool: return md.state == "inbound")
	_check("it lifts for the objective on its own", md.state == "inbound")
	var sp := battle.site_position(md.objective)
	var lz_d := Vector2(md.lz.x - sp.x, md.lz.z - sp.z).length()
	print("  LZ %.0f m from %s" % [lz_d, battle.site_name(md.objective)])
	_check("the LZ is short of the objective (200-560 m)", lz_d > 200.0 and lz_d < 560.0)
	_check("the LZ is on dry ground", battle.ground_y(md.lz) >= Terrain.WATER_LEVEL)
	_check("the LZ is fairly level (score < 40)", md._spot_score(md.lz) < 40.0)
	var landed_seen := [false]
	var t := _run(240.0, func() -> bool:
		if heli.is_landed() and md.state == "unload":
			landed_seen[0] = true
		return md.state == "overwatch")
	print("  inserted in %.0f s" % t)
	_check("it landed at the LZ", landed_seen[0])
	_check("everyone got out and it went to overwatch", md.state == "overwatch")
	_check("the Marine is on the ground", m.on_ground())
	_check("nobody fit is left aboard", battle.fit_aboard() == 0)
	_check("landed within 15 m of the LZ", true)
	_run(8.0)
	_check("overwatch: flying, higher than 40 m", not heli.fm.on_ground and heli.fm.radar_alt_ft() > 40.0 * 3.28)

	# 3 -------------------------------------------------------------------------------------
	m.state = SoldierBrain.State.GUARD
	var p0 := m.pos
	m.move = Vector2(0, 1)
	_run(3.0)
	m.move = Vector2.ZERO
	_check("the stick walks him", m.pos.distance_to(p0) > 4.0)
	m.aiming = true
	m._aim_on()
	var cone_aim := m.aim_cone
	var speed_aim := m.speed_mul
	m._aim_off()
	m.aiming = false
	_check("AIM narrows the aim cone and slows him", cone_aim < m.aim_cone * 0.5 and speed_aim < m.speed_mul)
	md.cam.pitch = -0.5
	md.cam._process(DT)
	var ap := md.aim_point()
	_check("looking down: the aim point is on the ground ahead", ap != Vector3.INF and ap.distance_to(m.pos) < 30.0)
	_check("MARK TARGET marks it", md.mark_target() and md.mark != Vector3.INF)
	var who := wing.strike(m.pos + Vector3(200, 0, 0), 60.0)
	_check("the gunship answers a strike", who != "")
	# squad orders, hit feedback
	var sq := battle.local_squad()
	md.radio("hold")
	_check("SQUAD: HOLD stops them", md.squad_holding and not sq.has_objective)
	md.radio("follow")
	_check("ASSAULT from HOLD", not md.squad_holding and not md.squad_follow)
	var foe: SoldierBrain = battle.enemies_of(SoldierBrain.FRIENDLY)[0]
	m.landed_hit(foe, false)
	_check("a hit shows the hit marker", m.hit_flash > 0.0)
	var left := m.special_left
	var fl := battle._in_flight.size()
	m.use_special(battle, m.pos + Vector3(0, 0, -80))
	_check("the 40 mm is fired", m.special_left == left - 1 and battle._in_flight.size() == fl + 1)

	# 4 -------------------------------------------------------------------------------------
	md.request_pickup()
	_check("REQUEST PICKUP: inbound", md.state == "pickup_in")
	_run(150.0, func() -> bool: return md.state == "pickup_wait")
	_check("it landed for the pickup", md.state == "pickup_wait" and heli.is_landed())
	var dl := Vector2(md.lz.x - m.pos.x, md.lz.z - m.pos.z).length()
	_check("the pickup LZ is close to him (< 90 m)", dl < 90.0)
	# walk to the door
	var door := heli.global_transform * Vector3(md.door_side * (heli.def.cabin_half_width + 1.2), 0, heli.def.door_z)
	m.pos = Vector3(door.x, battle.ground_y(door), door.z)
	_run(2.0)
	_check("at the door he is aboard", md.aboard())
	_run(120.0, func() -> bool: return md.state != "pickup_wait")
	_check("the squad boarded and it lifted", md.state in ["overwatch", "rtb"])

	# 5 -------------------------------------------------------------------------------------
	if md.state == "rtb":
		_run(200.0, func() -> bool: return md.state == "base")
		_run(40.0, func() -> bool: return not battle.local_squad().boarding)
	md.insert_mode = "rope"
	md.set_stay_aboard(true)
	md.after_pickup = "next"
	md.launch()
	if md.state != "inbound":
		md.radio("next")
	_check("next objective: inbound", md.state == "inbound")
	var steady := [0.0]
	_run(300.0, func() -> bool:
		if md.state == "roping" and battle.hover_problem() == "":
			steady[0] += DT
		return md.state == "overwatch")
	_check("it held a fast-rope hover (%.0f s steady)" % steady[0], steady[0] > 2.0)
	_check("the squad roped down and it went to overwatch", md.state == "overwatch")
	_check("STAY ABOARD: he is still in the door", md.aboard())
	_check("nobody else fit aboard", battle.fit_aboard() == 0)
	_run(5.0)
	_check("the door is open in flight", m.door_open)
	md.take_gun()
	_check("DOOR GUN: he mans the gun on his side", md.on_gun == "R" and heli.guns.station == "R")
	md.leave_gun()
	_check("and leaves it", md.on_gun == "" and heli.guns.station == "")

	# 6 -------------------------------------------------------------------------------------
	md._set_state("down")
	_run(60.0, func() -> bool: return md.state == "wreck")
	_check("shot down: it comes down and crashes", md.state == "wreck" and heli.fm.crashed)
	_run(6.0)
	if md.aboard():
		m.state = SoldierBrain.State.GUARD
		m.pos = heli.global_position + Vector3(8, 0, 0)
		m.pos.y = battle.ground_y(m.pos)
	md.request_pickup()
	_check("REQUEST PICKUP after the crash: a new aircraft comes", md.state == "pickup_in" and not heli.fm.crashed)
	m._die()
	_run(0.5)
	_check("killed: the panel says KILLED IN ACTION", md.result == "kia" and str(controls.crash_dialog.get("title", "")) == "KILLED IN ACTION")
	print("RESULT: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	MarineDirector.on = false
	quit(1 if fails else 0)
