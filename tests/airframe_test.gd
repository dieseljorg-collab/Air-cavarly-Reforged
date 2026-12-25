extends SceneTree
## Headless check that the player's aircraft keeps its damage between flights: wear and patches, the
## save file, the ground crew's field repair, the workshop, a crash, and the question before a flight:
## godot --headless --path . --script res://tests/airframe_test.gd

const SAVE := "user://airframe_test.json"
const DT := 1.0 / 30.0

var _fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(text: String, ok: bool) -> void:
	print(("ok    " if ok else "FAIL  ") + text)
	if not ok:
		_fails += 1


func _wipe() -> void:
	DirAccess.remove_absolute(ProjectSettings.globalize_path(SAVE))


func _main() -> void:
	AirframeLog.save_path = SAVE
	_wipe()
	AirframeLog.use(AirframeLog.new())
	_wear()
	_gives_way()
	_file()
	await _all_fly()
	await _game()
	await _menus()
	_wipe()
	print("ALL OK" if _fails == 0 else "%d FAILED" % _fails)
	quit(1 if _fails else 0)


func _model(id := "uh60") -> HeliDamageModel:
	var d := HeliDamageModel.from_file(AircraftDef.by_id(id).damage_path, 3)
	d.keep_wear = true
	return d


func _wear() -> void:
	var plain := HeliDamageModel.from_file(AircraftDef.by_id("uh60").damage_path, 3)
	plain.damage_zone(plain.zone("engine_1"), 70.0)
	while not plain.repair_step(1.0, 0.1, 1.0):
		pass
	_check("without a log a repair makes everything new", plain.wear.is_empty() and plain.integrity() == 1.0)
	var bad := []
	for id: String in AircraftDef.ORDER:
		var d := _model(id)
		for z in d.zones:
			d.damage_zone(z, z.max_hp * 5.0)
		while not d.repair_step(1.0, 0.1, 1.0):
			pass
		d.update(0.1, HeliFlightModel.new())
		for z in d.zones:
			var crew := z.system in ["crew", "cabin"]
			if z.part_of != "":
				continue
			if crew != (z.hp == z.max_hp) or z.hp < z.max_hp * 0.69 or z.status() > HeliDamageModel.Status.DAMAGED or z.leak_t > 0.0:
				bad.append("%s %s %.2f" % [id, z.id, z.fraction()])
		if d.needs_repair() or d.seized or d.flying == "" or d.tail_separated:
			bad.append(id)
	_check("shot to pieces and patched up: every aircraft flies again, all but the crew worn, nothing leaking %s" % [bad], bad.is_empty())
	var d := _model()
	var e := d.zone("engine_1")
	d.damage_zone(e, e.max_hp * 0.5)
	var once := float(d.wear["engine_1"])
	while not d.repair_step(1.0, 0.1, 1.0):
		pass
	_check("half shot away: %.2f of it stays lost" % once, is_equal_approx(once, 0.15) and is_equal_approx(e.fraction(), 0.85))
	_check("the caution panel doesn't nag about old wear", d.warnings().is_empty())
	d.damage_zone(e, e.max_hp * 0.4)
	_check("hit again it wears further (%.2f)" % d.wear["engine_1"], d.wear["engine_1"] > once + 0.1)


func _gives_way() -> void:
	var d := _model()
	d.wear = {"engine_1": 0.3, "hyd_1": 0.2, "fuel": 0.2, "tail_rotor": 0.3, "fuselage": 0.3}
	var gone := 0
	var worst := 0
	var fm := HeliFlightModel.new()
	fm.on_ground = false
	for i in 200:
		d.reset()
		for s in 600:
			d._hold_together(1.0)              # ten minutes in the air
		var ev := d.pop_events().filter(func(x: Dictionary) -> bool: return x["type"] == "gave_way")
		gone += int(ev.size() > 0)
		worst = maxi(worst, ev.size())
	_check("very worn: a repair gives way in %d of 200 ten-minute flights, never two" % gone, gone > 50 and gone < 130 and worst == 1)
	d.reset()
	for id in ["engine_1", "hyd_1", "fuel", "tail_rotor"]:
		d.give_way(d.zone(id))
	_check("what gave way still works badly, it isn't lost", d.zone("engine_1").hp > 0.0 and d.zone("hyd_1").leak_t > 0.0 and d.fuel_leak > 0.0 \
		and d.zone("tail_rotor").hp > 0.0 and d.zone("tail_rotor").leak_t == 0.0)
	d.wear = {"engine_1": 0.1, "fuselage": 0.3}
	d.reset()
	for s in 60000:
		d._hold_together(1.0)
	_check("light wear holds", d.pop_events().is_empty())


func _file() -> void:
	var l := AirframeLog.new()
	var f := l.frame("uh1b")
	f.wear = {"engine_1": 0.2, "main_rotor": 0.1}
	f.patches = [["Body", "plate", [1, 2, 3], [0, 1, 0], [1, 0, 0], 0.15]]
	f.hits = 9
	f.flights = 2
	l.hangar.park("uh60", 200.0)
	l.save()
	var a := AirframeLog.load_or_new()
	_check("the save keeps wear, patches and counts", a.frame("uh1b").wear == f.wear and a.frame("uh1b").patches.size() == 1 and a.frame("uh1b").hits == 9)
	_check("and the time left in the workshop (%.0f s)" % a.hangar.seconds_left("uh60"), absf(a.hangar.seconds_left("uh60") - 200.0) < 3.0)
	_check("in words: %s" % a.summary("uh1b"), a.summary("uh1b") == "1 PATCH, 2 WORN PARTS" and a.summary("uh60").begins_with("IN THE WORKSHOP 3:"))
	var d := l.to_dict()
	d["saved_at"] = float(d["saved_at"]) - 150.0
	_write(JSON.stringify(d))
	_check("it goes on working while the game is closed", absf(AirframeLog.load_or_new().hangar.seconds_left("uh60") - 50.0) < 3.0)
	d["saved_at"] = float(d["saved_at"]) - 150.0
	_write(JSON.stringify(d))
	_check("and is done after that", AirframeLog.load_or_new().hangar.is_ready("uh60"))
	for t in ["{broken", "[]", '{"frames":{"uh60":{"wear":5,"patches":[1,["a"],["a","plate",1,2,3,4]]},"nope":{}},"repair_left":[]}']:
		_write(t)
		_check("a broken save starts clean", AirframeLog.load_or_new().frame("uh60").is_new())
	var t := a.repair_seconds("uh1b")
	_check("proper repair of worn engine and rotor: %.0f s" % t, t > 40.0 and t < 200.0)
	a.repair("uh1b")
	_check("in the workshop, and as good as new after it", not a.hangar.is_ready("uh1b") and a.frame("uh1b").is_new())
	_check("meanwhile something else has to do (%s)" % a.ready_or_other("uh1b"), a.ready_or_other("uh1b") != "uh1b" and a.ready_or_other("gazelle") == "gazelle")
	_wipe()


func _write(s: String) -> void:
	var f := FileAccess.open(SAVE, FileAccess.WRITE)
	f.store_string(s)


## Every helicopter, as worn as it gets, still takes off fully loaded.
func _all_fly() -> void:
	var weak := []
	for id: String in AircraftDef.ORDER:
		var def := AircraftDef.by_id(id)
		if not def.available() or def.plane:
			continue
		var h := Helicopter.new()
		h.def = def
		root.add_child(h)
		h.set_physics_process(false)
		h.damage.keep_wear = true
		for z in h.damage.zones:
			h.damage.wear[z.id] = HeliDamageModel.max_wear(z)
		h.damage.reset()
		h.damage._gave_way = true
		var fm := h.fm
		fm.engine_on = true
		fm.rpm = 1.0
		var top := 0.0
		for i in 600:
			fm.collective = minf(1.0, i / 90.0)
			h.damage.update(DT, fm)
			fm.step(DT)
			top = maxf(top, fm.pos.y)
			if top > 25.0:
				break
		if top < 25.0:
			weak.append("%s %.0f m" % [id, top])
		h.queue_free()
		await process_frame
	_check("as worn as it gets, every helicopter still takes off with full tanks %s" % [weak], weak.is_empty())


func _world() -> Node3D:
	var w: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(w)
	await process_frame
	for n in ["Battlefield", "AirDefense", "EnemyAir", "Wingmen", "CSAR", "Medevac"]:
		var x := w.get_node_or_null(n)
		if x:
			x.process_mode = Node.PROCESS_MODE_DISABLED
	return w


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shoot(h: Helicopter, n: int) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	for i in n:
		var from := h.global_transform * Vector3(60, 2, rng.randf_range(-3, 5))
		var to := h.global_transform * Vector3(0, rng.randf_range(0.8, 2.6), rng.randf_range(-3, 5))
		h.take_round(from, (to - from).normalized(), 20.0, INF, "762x39", 600.0)


func _game() -> void:
	GameSettings.aircraft_id = "uh60"
	var l := AirframeLog.new()
	AirframeLog.use(l)
	var w: Node3D = await _world()
	var h: Helicopter = w.get_node("BlackHawk")
	var fob: FobService = w.get_node("FobService")
	var keeper: AirframeKeeper = w.get_node("Airframe")
	h.set_physics_process(false)
	_check("a new aircraft: nothing on it", h.fx.marks.count() == 0 and h.damage.wear.is_empty())
	_shoot(h, 40)
	await _frames(30)
	keeper.step(DT)
	var holes := h.fx.marks.count()
	_check("shot at: %d marks, %d hits in its log" % [holes, l.frame("uh60").hits], holes > 15 and l.frame("uh60").hits == h.damage.rounds_hit and h.damage.rounds_hit > 15)
	h.fm.on_ground = true
	h.fm.vel = Vector3.ZERO
	fob.center = h.global_position
	for i in int(40.0 / DT):
		fob.step(DT)
	await _frames(90)
	var patches := h.fx.marks.count("patch")
	_check("the ground crew patches it: %d patches, no holes, still worn %s" % [patches, h.damage.worn_parts().map(func(p: Array) -> String: return p[0])],
		patches > 10 and h.fx.marks.count("hole") == 0 and not h.damage.wear.is_empty() and not h.damage.needs_repair() and h.fm.on_ground)
	_check("  and it doesn't start over", fob._repaired and not h.damage.needs_repair())
	_shoot(h, 12)
	await _frames(20)
	w.queue_free()                                # to the menu with fresh holes in it
	await _frames(3)
	var f := AirframeLog.load_or_new().frame("uh60")
	_check("the save has it: %d patches, %d worn" % [f.patches.size(), f.wear.size()], f.patches.size() > patches and not f.wear.is_empty())

	AirframeLog.use(AirframeLog.load_or_new())
	l = AirframeLog.current()
	w = await _world()
	h = w.get_node("BlackHawk")
	fob = w.get_node("FobService")
	keeper = w.get_node("Airframe")
	h.set_physics_process(false)
	await _frames(100)
	_check("next flight: all %d patches back, the holes are patched" % f.patches.size(), h.fx.marks.count() == f.patches.size() and h.fx.marks.count("hole") == 0)
	_check("  worn, but nothing broken", h.damage.integrity() < 0.999 and not h.damage.needs_repair() and h.damage.warnings().is_empty())
	var again := h.fx.marks.patches()
	_check("  nothing creeps from flight to flight", again.size() == f.patches.size() and again[0][1] == f.patches[0][1] and absf(float(again[0][5]) - float(f.patches[0][5])) < 0.002)
	keeper._was_air = false
	h.fm.on_ground = false
	keeper.step(DT)
	_check("  %d flight in the log" % l.frame("uh60").flights, l.frame("uh60").flights == 1)
	h.fm.on_ground = true
	fob.center = h.global_position
	var why := fob.swap("uh1b")
	_check("left in the hangar for another: a proper repair of %.0f s %s" % [l.hangar.seconds_left("uh60"), why], why == "" and l.hangar.seconds_left("uh60") > 30.0 and l.frame("uh60").is_new())
	_check("  the other one is as its own log says", h.damage.keep_wear and h.damage.wear.is_empty() and keeper.id == "uh1b")
	fob.hangar.update(500.0)
	_shoot(h, 25)
	await _frames(20)
	fob.swap("uh60")
	await _frames(5)
	_check("back from the workshop as new", h.def.id == "uh60" and h.damage.wear.is_empty() and h.fx.marks.count() == 0)
	_shoot(h, 25)
	await _frames(20)
	h.fm.crashed = true
	keeper.step(DT)
	_check("a crash writes it off at once", AirframeLog.load_or_new().frame("uh60").is_new())
	h._reset()
	await _frames(5)
	_check("a new one stands there after it", h.damage.wear.is_empty() and h.fx.marks.count() == 0 and not h.damage.needs_repair() and keeper.id == "uh60")
	_shoot(h, 25)
	await _frames(20)
	h._reset()
	await _frames(60)
	_check("RESET without a crash only patches it up", not h.damage.wear.is_empty() and h.fx.marks.count("patch") > 5)
	w.queue_free()
	await _frames(3)
	l.repair("uh60")
	w = await _world()
	h = w.get_node("BlackHawk")
	_check("still in the workshop: another one flies (%s)" % h.def.id, h.def.id != "uh60" and h.def.id != "")
	w.queue_free()
	await _frames(3)


func _button(p: MenuCanvas, id: String) -> bool:
	return p.buttons.any(func(b: Array) -> bool: return b[0] == id)


func _tap(p: MenuCanvas, id: String) -> void:
	p.pressed.emit(id)
	p._on_pressed(id)


func _menus() -> void:
	var l := AirframeLog.new()
	AirframeLog.use(l)
	var on := Control.new()
	root.add_child(on)
	var did := {"go": 0, "other": 0}
	var go := func() -> void: did["go"] += 1
	var other := func() -> void: did["other"] += 1
	_check("a whole aircraft: no question", not AirframePanel.ask(on, "uh60", go, other))
	l.frame("uh60").wear = {"engine_1": 0.02}
	_check("nor for a scratch", not AirframePanel.ask(on, "uh60", go, other))
	l.frame("uh60").wear = {"engine_1": 0.3}
	_check("a worn one asks", AirframePanel.ask(on, "uh60", go, other) and AirframePanel.is_over(on))
	var p: AirframePanel = on.get_child(0)
	await _frames(2)
	_check("  repair or fly it once more", _button(p, "repair") and _button(p, "fly") and not _button(p, "other"))
	_tap(p, "repair")
	await _frames(2)
	_check("  repair: in the workshop, another aircraft offered, no flying it", _button(p, "other") and not _button(p, "fly") and not l.hangar.is_ready("uh60") and did["go"] == 0)
	l.hangar.update(1000.0)
	await _frames(2)
	_check("  done while he waits: it can fly", _button(p, "fly") and not _button(p, "repair"))
	_tap(p, "fly")
	await _frames(2)
	_check("  and does", did["go"] == 1 and not AirframePanel.is_over(on))
	l.frame("uh60").wear = {"engine_1": 0.3}
	AirframePanel.ask(on, "uh60", go, other)
	_tap(on.get_child(0), "fly")
	_check("damaged once more: flies and stays worn", did["go"] == 2 and l.worth_asking("uh60"))
	on.queue_free()
	await _frames(2)
