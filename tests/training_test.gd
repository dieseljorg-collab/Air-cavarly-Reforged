extends SceneTree
## Headless check of TRAINING and the new tilt settings:
## godot --headless --path . --script res://tests/training_test.gd
## 1. Tilt RESPONSE / SMOOTHING settings and the softer pedal centre.
## 2. MissionLogic's training objectives against a fake world (hard landing, hover faults).
## 3. Lessons in the real battlefield (flat ground), flown by a scripted "student" that uses
##    its own AutoHover: Hover (start to finish), Gunnery (range boards), Troop drop-off.

const DT := 1.0 / 60.0

var fails := 0


class FakeWorld:
	var pos := Vector3.ZERO
	var vel := Vector3.ZERO
	var agl := 0.0
	var landed := true
	var engine := false
	var heading := 0.0
	var auto := false
	var down := 0
	func heli_position() -> Vector3: return pos
	func heli_landed() -> bool: return landed
	func heli_lost() -> bool: return false
	func doors_open() -> bool: return false
	func fit_near(_g: String, _at: Vector2, _r: float) -> int: return 0
	func group_status(_g: String) -> Dictionary: return {"fit": 0, "wounded": 0, "dead": 0, "aboard": 0, "on_ground": 0}
	func enemies_left(_s: String) -> int: return 0
	func flag_progress(_s: String) -> float: return 1.0
	func enemies_killed() -> int: return 0
	func treated(_g: String) -> int: return 0
	func aircraft_damage() -> float: return 0.0
	func heli_engine_ready() -> bool: return engine
	func heli_agl() -> float: return agl
	func heli_velocity() -> Vector3: return vel
	func heli_heading() -> float: return heading
	func auto_hover_on() -> bool: return auto
	func range_down() -> int: return down


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	await process_frame
	_controls_tests()
	_assist_tests()
	_logic_tests()
	await _hover_lesson()
	await _gunnery_lesson()
	await _drop_lesson()
	MissionDirector.selected = ""
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _controls_tests() -> void:
	var c := TouchControls.new()
	c.size = Vector2(1600, 720)
	_check("default response is the old fixed curve (0.35 lin + 0.65 sq)", is_equal_approx(c.response(0.5), 0.35 * 0.5 + 0.65 * 0.25))
	c._calib_action("cal_curve_down")
	c._calib_action("cal_curve_down")
	c._calib_action("cal_curve_down")
	_check("LINEAR response is a straight line", is_equal_approx(c.response(0.3), 0.3) and c.tilt_curve == 0)
	c._calib_action("cal_curve_up")
	c._calib_action("cal_curve_up")
	c._calib_action("cal_curve_up")
	c._calib_action("cal_curve_up")
	_check("EXTRA SOFT: softer round the centre, still full at the end",
		c.response(0.3) < 0.15 and is_equal_approx(c.response(1.0), 1.0) and c.tilt_curve == TouchControls.CURVES.size() - 1)
	c._calib_action("cal_smooth_up")
	_check("smoothing goes up to HIGH", c.tilt_smoothing == 2)
	var path := "user://training_test_controls.cfg"
	c.save_settings(path)
	var c2 := TouchControls.new()
	c2.load_settings(path)
	_check("response and smoothing saved", c2.tilt_curve == c.tilt_curve and c2.tilt_smoothing == 2)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	c.open_calibration(true)
	var ids := {}
	for b in c._buttons():
		ids[b[0]] = b[2]
		if not c.calib_rect().encloses(b[2]):
			_check("button %s inside the panel" % b[0], false)
	_check("panel has every button", ids.size() == TouchControls.CAL_ITEMS.size())
	var overlap := false
	var keys := ids.keys()
	for i in keys.size():
		for j in range(i + 1, keys.size()):
			if (ids[keys[i]] as Rect2).intersects(ids[keys[j]]):
				overlap = true
	_check("no two setup buttons overlap", not overlap)
	c.open_calibration(false)
	# pedals: half the bar gives less than half the pedal now, the end still full
	c._pedal_touch = 5
	c._touch_move(5, c._pedal_center() + Vector2(c._pedal_half() * 0.5, 0))
	var half := c.pedals
	c._touch_move(5, c._pedal_center() + Vector2(c._pedal_half() * 1.2, 0))
	_check("pedal centre softer (half bar = %.2f), full at the end" % half, half < 0.45 and half > 0.25 and is_equal_approx(c.pedals, 1.0))
	c.free()
	c2.free()


## ASSIST: AGILE reaches each aircraft's own steeper angles; ASSIST OFF no longer rolls over
## and spins into the ground after a tilt held a few seconds too long.
func _assist_tests() -> void:
	for id in ["ah6", "mi8"]:
		var fm := HeliFlightModel.new()
		fm.configure(AircraftDef.by_id(id).flight)
		fm.turbulence = 0.0
		fm.reset(Vector3(0, 300, 0))
		fm.on_ground = false
		fm.engine_on = true
		fm.rpm = 1.0
		fm.agile = true
		fm.collective = 1.0 / fm.max_thrust_ratio
		var nose := 0.0
		for i in 180:
			fm.cyclic = Vector2(0, 1)
			fm.step(DT)
			nose = maxf(nose, -rad_to_deg(asin((-fm.basis.z).y)))
		var want: float = AircraftDef.by_id(id).flight["agile_pitch"]
		_check("%s AGILE: nose %.0f deg down (its limit %.0f)" % [id, nose, want], absf(nose - want) < want * 0.15)
	var lb := HeliFlightModel.new()
	lb.configure(AircraftDef.by_id("ah6").flight)
	lb.turbulence = 0.0
	lb.reset(Vector3(0, 160, 0))   # (75 degrees of bank costs a real one this much height)
	lb.on_ground = false
	lb.engine_on = true
	lb.rpm = 1.0
	lb.assist = false
	var lowest := 160.0
	var spin := 0.0
	for i in int(12.0 / DT):
		var t := i * DT
		lb.cyclic = Vector2(0.3 if t >= 1.0 and t < 4.0 else 0.0, 0.0)
		lb.collective = clampf(1.0 / lb.max_thrust_ratio / maxf(lb.basis.y.y, 0.5) - lb.vel.y * 0.05, 0, 1)
		lb.step(DT)
		lowest = minf(lowest, lb.pos.y)
		if t > 9.0:     # (the tail weathervanes it into the airflow on the way out: fine)
			spin = maxf(spin, absf(rad_to_deg(lb.ang_vel.y)))
	var bank := rad_to_deg(-asin(lb.basis.x.y))
	_check("ASSIST OFF: 3 s of tilt, then it rights itself (lowest %.0f m, bank %.0f, still yawing %.0f deg/s after 9 s)" % [lowest, bank, spin],
		lowest > 60.0 and absf(bank) < 10.0 and not lb.crashed and spin < 10.0)


func _logic_tests() -> void:
	var w := FakeWorld.new()
	var m := MissionLogic.new(MissionDefs.find("train_hover"))
	_check("lesson found and first step is the engine", m.active()["type"] == "engine")
	m.update(DT, w)
	_check("engine not ready yet", m.active()["type"] == "engine")
	w.engine = true
	m.update(DT, w)
	_check("then climb", m.active()["type"] == "climb")
	w.landed = false
	w.agl = 3.5
	m.update(DT, w)
	_check("then hover", m.active()["type"] == "hover")
	w.auto = true
	for i in 700:
		m.update(DT, w)
	_check("AUTO HOVER doesn't count", m.active()["type"] == "hover" and m.active()["note"].contains("AUTO HOVER"))
	w.auto = false
	w.vel = Vector3(3, 0, 0)
	m.update(DT, w)
	_check("drifting is called out", m.active()["note"].contains("drifting"))
	w.vel = Vector3.ZERO
	for i in 610:
		m.update(DT, w)
	_check("10 s steady hover done, now turn", m.active()["type"] == "turn")
	for i in 200:
		w.heading = fposmod(w.heading + 1.0, 360.0)
		m.update(DT, w)
	_check("180 degree turn done, now land", m.active()["type"] == "land")
	# hard landing: 4 m/s at touchdown
	w.agl = 2.0
	w.vel = Vector3(0, -4.0, 0)
	m.update(DT, w)
	w.agl = 0.0
	w.landed = true
	w.vel = Vector3.ZERO
	m.update(DT, w)
	_check("hard landing not accepted (%.1f m/s)" % m.touchdown_sink, m.active()["type"] == "land" and m.active()["note"].contains("hard"))
	# lift off and land again gently
	w.landed = false
	w.agl = 4.0
	m.update(DT, w)
	w.agl = 1.0
	w.vel = Vector3(0, -0.8, 0)
	m.update(DT, w)
	w.agl = 0.0
	w.landed = true
	w.vel = Vector3.ZERO
	m.update(DT, w)
	_check("soft landing completes the lesson", m.result == MissionLogic.Result.SUCCESS)
	# landing outside the zone
	var m2 := MissionLogic.new(MissionDefs.find("train_landing"))
	var w2 := FakeWorld.new()
	w2.engine = true
	m2.update(DT, w2)
	w2.landed = false
	w2.agl = 40.0
	w2.pos = Vector3(-100, 40, -850)
	m2.update(DT, w2)
	_check("near LZ VIPER: now land there", m2.active()["type"] == "land")
	m2.update(DT, w2)      # still flying a moment
	w2.pos = Vector3(-100, 0, -850)
	w2.agl = 0.0
	w2.landed = true
	m2.update(DT, w2)
	_check("landing 180 m short doesn't count", m2.active()["type"] == "land" and m2.active()["note"].contains("outside"))


## The training world: flat ground, the lesson's battlefield and director (as in mission_test).
func _world(lesson: String) -> Array:
	paused = false          # (the debrief of the lesson before may be up already)
	MissionDirector.selected = lesson
	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	world.add_child(heli)
	var battle := Battlefield.new()
	MapLayout.use(MapLayout.choose())
	battle.sites = MapLayout.SITES.duplicate(true)
	MissionDirector.configure_battle(battle)
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	var layer := CanvasLayer.new()
	world.add_child(layer)
	var dir := MissionDirector.new()
	world.add_child(dir)
	dir.setup(heli, battle, null, layer)
	for n in [heli, battle, dir]:
		n.set_process(false)
		n.set_physics_process(false)
	await process_frame
	return [heli, battle, dir, world]


func _run(parts: Array, seconds: float, ap: AutoHover = null, until := Callable()) -> void:
	var heli: Helicopter = parts[0]
	var battle: Battlefield = parts[1]
	var dir: MissionDirector = parts[2]
	for i in int(seconds / DT):
		if ap and ap.engaged:
			ap.step(heli.fm, DT)
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)
		dir._physics_process(DT)
		if until.is_valid() and until.call():
			return


## The student: engine on, lift off on the collective, then hold a hover at `height` m.
func _take_off(parts: Array, ap: AutoHover, height: float) -> void:
	var heli: Helicopter = parts[0]
	heli.fm.engine_on = true
	_run(parts, 30.0, null, func() -> bool: return heli.fm.rpm >= 0.97)
	for i in 600:
		heli.fm.collective = minf(heli.fm.collective + DT * 0.25, 0.62)
		_run(parts, DT)
		if (parts[2] as MissionDirector).heli_agl() > 2.0:
			break
	var why := ap.engage(heli.fm)
	ap.target_height = height
	_check("student engages the hover (%s)" % why, why == "")


func _land(parts: Array, ap: AutoHover) -> void:
	var heli: Helicopter = parts[0]
	ap.target_height = -1.0      # sink gently (the hold limits it to 1.5 m/s)
	_run(parts, 30.0, ap, func() -> bool: return not ap.engaged)
	heli.fm.collective = 0.0
	_run(parts, 3.0)


func _hover_lesson() -> void:
	var parts := await _world("train_hover")
	var heli: Helicopter = parts[0]
	var battle: Battlefield = parts[1]
	var dir: MissionDirector = parts[2]
	_check("no soldiers at all in the hover lesson (%d)" % battle.soldiers.size(), battle.soldiers.filter(func(s): return s.team == SoldierBrain.ENEMY).is_empty())
	print("      agl on the pad: %.2f m" % dir.heli_agl())
	var ap := AutoHover.new()
	_take_off(parts, ap, 5.0)
	_run(parts, 3.0, ap)
	_check("engine and lift-off done, now: %s" % dir.logic.active().get("text", "?"), dir.logic.active().get("type", "") == "hover")
	_run(parts, 14.0, ap)
	_check("hover held, now: %s (%s)" % [dir.logic.active().get("text", "?"), dir.logic.active().get("note", "")], dir.logic.active().get("type", "") == "turn")
	for i in 40:
		var f := -heli.fm.basis.z
		ap.face_yaw = atan2(-f.x, -f.z) + 0.8
		_run(parts, 0.5, ap)
		if dir.logic.active().get("type", "") != "turn":
			break
	_check("turned on the spot, now: %s (%s)" % [dir.logic.active().get("text", "?"), dir.logic.active().get("note", "")], dir.logic.active().get("type", "") == "land")
	ap.face_yaw = INF
	_land(parts, ap)
	print("      touchdown %.2f m/s" % dir.logic.touchdown_sink)
	_check("lesson 1 complete (%s)" % dir.logic.active().get("note", ""), dir.logic.result == MissionLogic.Result.SUCCESS)
	(parts[3] as Node).queue_free()
	await process_frame


func _gunnery_lesson() -> void:
	var parts := await _world("train_gunnery")
	var battle: Battlefield = parts[1]
	var dir: MissionDirector = parts[2]
	var rg := dir.range_targets
	_check("8 target boards on the range", rg != null and rg.targets.size() == 8 and battle.range_targets == rg)
	# a burst from 200 m south-west through the first board: 3 hits put it down
	var t0: Dictionary = rg.targets[0]
	var aim: Vector3 = (t0["box"] as AABB).get_center()
	var from := aim + Vector3(-140, 60, 140)
	var hits := 0
	for i in 3:
		var a := from.lerp(aim, 0.95)
		if battle.bullet_step(a, aim + (aim - a) * 0.1):
			hits += 1
	_check("rounds stop on the board (%d / 3)" % hits, hits == 3)
	_check("3 hits knock a board down", rg.down_count() == 1)
	_check("a miss above the boards doesn't count", not rg.bullet_step(aim + Vector3(0, 6, 5), aim + Vector3(0, 6, -5)))
	# a rocket bursting between two boards gets both
	var c1: Vector3 = (rg.targets[1]["box"] as AABB).get_center()
	var c2: Vector3 = (rg.targets[2]["box"] as AABB).get_center()
	battle.blast_at((c1 + c2) * 0.5, 8.0, 50.0, from)
	_check("rocket topples the boards next to it (%d down)" % rg.down_count(), rg.down_count() == 3)
	for i in range(3, 6):
		var c: Vector3 = (rg.targets[i]["box"] as AABB).get_center()
		battle.blast_at(c, 3.0, 50.0, from)
	(parts[0] as Helicopter).fm.engine_on = true
	_run(parts, 15.0)
	_check("first steps done by now? (%s)" % dir.logic.active().get("type", "?"), dir.logic.active().get("type", "") == "fly_to")
	(parts[0] as Helicopter).fm.reset(Vector3(rg.targets[0]["pos"].x + 200, 0, rg.targets[0]["pos"].z))
	(parts[0] as Helicopter).fm.engine_on = true
	(parts[0] as Helicopter).fm.rpm = 1.0
	_run(parts, 0.5)
	_check("6 down: on to the RTB (%s)" % dir.logic.active().get("text", "?"), dir.logic.active().get("type", "") == "rtb")
	(parts[3] as Node).queue_free()
	await process_frame


func _drop_lesson() -> void:
	var parts := await _world("train_drop")
	var heli: Helicopter = parts[0]
	var battle: Battlefield = parts[1]
	var dir: MissionDirector = parts[2]
	_check("4 aboard for the drop lesson", battle.aboard() == 4)
	var falcon: Vector2 = GermanyBattle.TRAINING_ZONES[1]["center"]
	var ap := AutoHover.new()
	_take_off(parts, ap, 6.0)
	# skip the flight: put her in a hover over the LZ
	heli.fm.pos = Vector3(falcon.x, heli.fm.pos.y, falcon.y)
	heli.fm.vel = Vector3.ZERO
	ap.engage(heli.fm)
	_run(parts, 2.0, ap)
	_land(parts, ap)
	_check("landed at LZ FALCON, now: %s (%s)" % [dir.logic.active().get("text", "?"), dir.logic.active().get("note", "")], dir.logic.active().get("type", "") == "insert")
	battle.request_drop()
	_run(parts, 15.0)
	_check("squad dropped, now: %s" % dir.logic.active().get("text", "?"), dir.logic.active().get("type", "") == "pickup")
	_run(parts, 10.0)
	battle.request_drop()     # PICK UP
	_run(parts, 40.0, null, func() -> bool: return battle.aboard() == 4)
	_run(parts, 0.5)
	_check("all 4 back aboard, now: %s" % dir.logic.active().get("text", "?"), dir.logic.active().get("type", "") == "extract")
	heli.fm.reset(Vector3.ZERO)
	_run(parts, 1.0)
	_check("lesson 4 complete", dir.logic.result == MissionLogic.Result.SUCCESS)
	(parts[3] as Node).queue_free()
	await process_frame


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1
