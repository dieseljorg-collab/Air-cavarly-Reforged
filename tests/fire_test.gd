extends SceneTree
## Engine fires and fire bottles, per aircraft:
## godot --headless --path . --script res://tests/fire_test.gd
## UH-60: MAIN then RESERVE, fired by the crew; pulling the handle shuts that engine down.
## Mi-8: the 1ST SHOT goes by itself on the fire signal, the 2ND by the crew.
## UH-1B: no bottles; the fire only burns out once the engine is shut off.
## A fire left alone spreads heat into the transmission and keeps burning after the engine quits.

const DT := 1.0 / 30.0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var fails := 0
	fails += _uh60()
	fails += _mi8()
	fails += _uh1b()
	fails += _left_alone()
	fails += _success_rate()
	fails += await _helicopter_menu()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _model(id: String, seed_value: int = 7) -> HeliDamageModel:
	var def := AircraftDef.by_id(id)
	var d := HeliDamageModel.from_file(def.damage_path, seed_value)
	d.set_extinguishers(def.fire_bottles, def.fire_auto_first, def.fire_bottle_success)
	return d


func _fm() -> HeliFlightModel:
	var fm := HeliFlightModel.new()
	fm.engine_on = true
	fm.rpm = 1.0
	return fm


func _ignite(d: HeliDamageModel, id: String) -> void:
	var z := d.zone(id)
	z.hp = z.max_hp * 0.4
	z.on_fire = true
	d.pop_events()


func _run(d: HeliDamageModel, fm: HeliFlightModel, seconds: float) -> Array:
	var ev := []
	for i in int(seconds / DT):
		d.update(DT, fm)
		ev.append_array(d.pop_events())
	return ev


func _uh60() -> int:
	print("== UH-60")
	var fails := 0
	var d := _model("uh60")
	var fm := _fm()
	fails += _check("two bottles, MAIN first", d.bottles_left == 2 and d.next_bottle() == "MAIN")
	fails += _check("no fire: nothing fired", d.discharge() == "no_fire" and d.bottles_left == 2)
	_ignite(d, "engine_1")
	_run(d, fm, 3.0)
	fails += _check("no automatic shot on the Black Hawk", d.bottles_left == 2 and d.zone("engine_1").on_fire)
	d.bottle_success = 0.0          # the main bottle fails
	var r := d.discharge()
	fails += _check("MAIN fired, still burning (%s)" % r, r == "still_burning" and d.bottles_left == 1 and d.next_bottle() == "RESERVE")
	fails += _check("handle pulled: no 1 engine shut down", d.zone("engine_1").shut_down)
	d.update(DT, fm)
	fails += _check("power from no 2 only (%.2f)" % fm.power_available, is_equal_approx(fm.power_available, 0.5))
	d.bottle_success = 1.0
	r = d.discharge()
	var ev := d.pop_events()
	fails += _check("RESERVE puts it out (%s)" % r, r == "out" and not d.any_fire() and d.bottles_left == 0)
	fails += _check("bottle and fire-out events", ev.any(func(e): return e["type"] == "fire_bottle" and e["text"] == "RESERVE") \
		and ev.any(func(e): return e["type"] == "fire_out"))
	_ignite(d, "engine_2")
	fails += _check("second fire with empty bottles", d.discharge() == "empty")
	fails += _check("caution panel says bottles empty", d.warnings(fm).any(func(w): return w[0] == "FIRE BOTTLES EMPTY"))
	d.repair_step(30.0, 1.0, 1.0)
	d.refill_extinguishers()
	fails += _check("FOB: bottles full, engines back", d.bottles_left == 2 and not d.zone("engine_1").shut_down)
	return fails


func _mi8() -> int:
	print("== Mi-8")
	var fails := 0
	var d := _model("mi8")
	var fm := _fm()
	d.bottle_success = 0.0
	_ignite(d, "engine_2")
	var ev := _run(d, fm, 1.0)
	fails += _check("not yet after 1 s", d.bottles_left == 2)
	ev = _run(d, fm, 1.0)
	fails += _check("1ST SHOT fired by itself", d.bottles_left == 1 and ev.any(func(e): return e["type"] == "fire_bottle" and e["text"] == "1ST SHOT"))
	fails += _check("automatic shot leaves the engine running", not d.zone("engine_2").shut_down)
	_run(d, fm, 5.0)
	fails += _check("the 2ND is left to the crew", d.bottles_left == 1)
	d.bottle_success = 1.0
	fails += _check("2ND SHOT puts it out", d.discharge() == "out" and not d.any_fire() and d.bottles_left == 0)
	return fails


func _uh1b() -> int:
	print("== UH-1B")
	var fails := 0
	var d := _model("uh1b")
	var fm := _fm()
	fails += _check("no fire bottles fitted", d.bottle_names.is_empty() and d.bottles_left == 0)
	_ignite(d, "engine_1")
	fails += _check("FIRE EXT does nothing", d.discharge() == "none_fitted")
	var tx := d.zone("transmission").hp
	_run(d, fm, 10.0)
	fails += _check("engine running: still burning, transmission heating (%d -> %d)" % [int(tx), int(d.zone("transmission").hp)],
		d.any_fire() and d.zone("transmission").hp < tx)
	fm.engine_on = false
	var ev := _run(d, fm, 25.0)
	fails += _check("engine off: burns out", not d.any_fire() and ev.any(func(e): return e["type"] == "fire_out"))
	return fails


func _left_alone() -> int:
	print("== fire left alone (UH-60)")
	var fails := 0
	var d := _model("uh60")
	var fm := _fm()
	_ignite(d, "engine_1")
	var ev := _run(d, fm, 40.0)
	var eng := d.zone("engine_1")
	var tx := d.zone("transmission")
	fails += _check("engine burnt out of the sky (%s)" % HeliDamageModel.STATUS_NAMES[eng.status()], eng.hp <= 0.0)
	fails += _check("still burning after the engine quit", d.any_fire())
	fails += _check("transmission cooking (%d%%)" % int(tx.fraction() * 100), tx.fraction() < 0.8)
	d.bottle_success = 1.0
	fails += _check("a bottle still puts it out", d.discharge() == "out")
	return fails


func _success_rate() -> int:
	var hits := 0
	for i in 400:
		var d := _model("uh60", 1000 + i)
		_ignite(d, "engine_1")
		if d.discharge() == "out":
			hits += 1
	return _check("one shot puts out ~80%% of fires (%d/400)" % hits, hits > 290 and hits < 350)


## The MENU button: FIRE EXT shown on the Black Hawk, hidden on the Huey, flashing during a fire.
func _helicopter_menu() -> int:
	print("== menu")
	var fails := 0
	for id in ["uh60", "uh1b"]:
		var d := AircraftDef.by_id(id)
		if not d.available():
			continue
		var heli := Helicopter.new()
		heli.def = d
		root.add_child(heli)
		var tc := TouchControls.new()
		root.add_child(tc)
		await process_frame
		heli.attach_controls(tc)
		heli.set_physics_process(false)
		heli.fm.engine_on = true
		heli.fm.rpm = 1.0
		_ignite(heli.damage, "engine_1")
		heli._physics_process(DT)
		heli._update_hud()
		if id == "uh60":
			fails += _check("UH-60: FIRE EXT in the menu, flashing (%s)" % tc.labels.get("fire_ext", ""),
				not tc.hidden_buttons.has("fire_ext") and tc.alert.get("fire_ext", false) and tc.alert.get("menu", false))
			heli.damage.bottle_success = 1.0
			tc.action.emit("fire_ext")
			heli._update_hud()
			fails += _check("pressed: out, %s" % tc.labels["fire_ext"], not heli.damage.any_fire() and tc.labels["fire_ext"] == "FIRE EXT 1/2")
		else:
			fails += _check("UH-1B: no FIRE EXT button, ENGINE flashing", tc.hidden_buttons.has("fire_ext") and tc.alert.get("engine", false))
		heli.queue_free()
		tc.queue_free()
	return fails


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
