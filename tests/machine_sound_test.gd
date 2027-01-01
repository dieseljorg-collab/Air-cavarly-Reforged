extends SceneTree
## The machines' sounds: every aircraft and vehicle has all its parts, a jet is heard where it was, its note drops as it
## goes by, the far ones keep to their share of the voices, and vehicles pull away, change up and fall silent.
## godot --headless --path . --script res://tests/machine_sound_test.gd

const DT := 1.0 / 60.0
var fails := 0


func _init() -> void:
	var world: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var audio: GameAudio = world.get_node("GameAudio")
	audio.set_process(false)
	var missing := []
	for id in ["uh60", "uh1b", "uh1y", "ch47", "ch53", "c130", "ah64", "ah1z", "bo105", "mi8", "mi17", "gazelle", "gazelle_dg", "mi35", "ah6", "mh6", "mi2", "mi6",
			"mi24v", "su25", "ah1f", "f16", "a10", "f15", "tornado", "rf4", "mig29", "su24", "su17", "f104", "mig21", "mig23"]:
		var h := _stand_in(id)
		root.add_child(h)
		var a := AircraftSound.new()
		audio.add_child(a)
		a.setup(h, audio, false)
		var want := 3
		if h.def.plane:
			want = 2 + (1 if SoundTable.JETS.get(id, {}).get("burner", false) else 0) + (1 if SoundTable.JETS.get(id, {}).get("gun", "") != "" else 0)
		elif not SoundTable.heli(id).has("no_tail"):
			want = 4
		if not h.def.plane and not a.layers.is_empty():
			var who := SoundTable.heli_id(id)
			if (a.layers["rotor"] as AudioStreamPlayer3D).stream != null and not audio.has_sound("rotor_" + who): missing.append(id + " rotor")
		if a.layers.size() != want or not (SoundTable.JETS.has(id) or id == "c130" or SoundTable.HELIS.has(id) or id in ["gazelle_dg", "ah6"]):
			missing.append("%s %s" % [id, a.layers.keys()])
		a.free()
		h.free()
	_check("every aircraft has all its parts %s" % [missing], missing.is_empty())
	missing.clear()
	for k: String in VehicleBrain.KINDS:
		if float(VehicleBrain.KINDS[k]["max_speed"]) > 0.0:
			var t: Array = SoundTable.VEHICLES.get(k, [])
			if t.is_empty() or not audio.has_sound("engine_" + t[0]) or not audio.has_sound(t[1]) or not SoundTable.ENGINES.has(t[0]):
				missing.append(k)
	for g: String in SoundTable.GUNS:
		for key: String in SoundTable.GUNS[g][0]:
			if not audio.has_sound(key): missing.append(key)
	_check("every vehicle and gun has its sounds %s" % [missing], missing.is_empty())

	# a jet at 200 m/s, 100 m to the side of the ear
	var jet := _stand_in("f16")
	root.add_child(jet)
	jet.fm.engine_on = true
	jet.fm.rpm = 1.0
	jet.fm.collective = 1.0
	jet.fm.vel = Vector3(0, 0, -200)
	var s := AircraftSound.new()
	audio.add_child(s)
	s.setup(jet, audio, false)
	var ear := Vector3(100, 0, 0)
	var coming := 0.0
	var going := 0.0
	var lag := 0.0
	var z := 3500.0
	while z > -1500.0:
		z -= 200.0 * DT
		jet.global_position = Vector3(0, 0, z)
		s.step(DT, ear, Vector3.ZERO, false)
		if z > 650.0: coming = s.doppler
		if absf(z) < 2.0: lag = s.heard_from.z - z
		going = s.doppler
	_check("it comes in high (%.2f) and leaves low (%.2f)" % [coming, going], coming > 1.8 and coming < 2.6 and absf(going - 343.0 / 543.0) < 0.04)
	_check("heard %.0f m behind where it is as it goes by" % lag, lag > 55.0 and lag < 110.0)
	_check("the afterburner is lit at full power", (s.layers["burner"] as AudioStreamPlayer3D).playing)
	jet.fm.collective = PlaneFlightModel.MIL
	for i in 180: s.step(DT, jet.global_position + Vector3(20, 0, 0), Vector3.ZERO, false)
	_check("at full dry power the engine is flat out and the afterburner out", s.state["power"] > 0.95 and not (s.layers["burner"] as AudioStreamPlayer3D).playing)
	jet.fm.collective = 0.85
	for i in 180: s.step(DT, jet.global_position + Vector3(20, 0, 0), Vector3.ZERO, false)
	_check("a little past it the afterburner lights", (s.layers["burner"] as AudioStreamPlayer3D).playing)
	s.detail = 0
	s.step(DT, ear, Vector3.ZERO, false)
	_check("silent when it is not its turn", s.layers.values().all(func(p: AudioStreamPlayer3D) -> bool: return not p.playing))

	# blades slap in a descent, not in a hover
	var huey := _stand_in("uh60")
	root.add_child(huey)
	huey.fm.engine_on = true
	huey.fm.rpm = 1.0
	huey.fm.collective = 0.5
	var r := AircraftSound.new()
	audio.add_child(r)
	r.setup(huey, audio, false)
	for i in 120: r.step(DT, Vector3(30, 0, 0), Vector3.ZERO, false)
	var hover := r.slap
	huey.fm.vel = Vector3(0, -4, -35)
	for i in 120: r.step(DT, Vector3(30, 0, 0), Vector3.ZERO, false)
	_check("blade slap in a descent (%.2f), none in a hover (%.2f)" % [r.slap, hover], r.slap > 0.4 and hover < 0.05)

	# the engines are heard to work by the torque, not by the lever
	huey.fm.vel = Vector3.ZERO
	huey.fm.torque = 0.1
	for i in 120: r.step(DT, Vector3(30, 0, 0), Vector3.ZERO, false)
	var easy := (r.layers["rotor"] as AudioStreamPlayer3D).volume_db
	huey.fm.torque = 1.0
	for i in 120: r.step(DT, Vector3(30, 0, 0), Vector3.ZERO, false)
	var hard := (r.layers["rotor"] as AudioStreamPlayer3D).volume_db
	_check("the rotor is louder at full torque (%.1f dB) than unloaded (%.1f dB)" % [hard, easy], hard > easy + 1.5)

	# vehicles
	var v := VehicleBrain.new(0, SoldierBrain.FRIENDLY, "m35", Vector3(20, 0, 0), 0.0)
	v.marching = true
	var g := VehicleSounds.new()
	audio.add_child(g)
	g.setup(audio)
	for i in 30: g.step(DT, [v], Vector3.ZERO, Vector3.ZERO, null)
	var slot: Dictionary = g.slots[0]
	var idle: float = slot["rpm"]
	var changes := 0
	var gear := 0
	var most := 0.0
	for i in 600:
		v.speed = minf(v.speed + 2.0 * DT, 14.0)
		g.step(DT, [v], Vector3.ZERO, Vector3.ZERO, null)
		most = maxf(most, slot["rpm"])
		if slot["gear"] != gear:
			gear = slot["gear"]
			changes += 1
	_check("a truck idles at %.0f rpm, revs to %.0f and changes up %d times" % [idle, most, changes], absf(idle - 700.0) < 80.0 and most > 1700.0 and changes >= 3)
	v.destroyed = true
	for i in 30: g.step(DT, [v], Vector3.ZERO, Vector3.ZERO, null)
	_check("a wreck is silent", slot["v"] == null and not (slot["engine"] as AudioStreamPlayer3D).playing)
	var crowd := []
	for i in 20:
		var x := VehicleBrain.new(i, SoldierBrain.ENEMY, "t72", Vector3(30 + i * 20, 0, 0), 0.0)
		x.marching = true
		crowd.append(x)
	g._look = 0.0
	g.step(DT, crowd, Vector3.ZERO, Vector3.ZERO, null)
	_check("of twenty tanks the nearest %d sound" % VehicleSounds.SLOTS, g.slots.all(func(q: Dictionary) -> bool: return q["v"] != null and q["v"].pos.x < 30 + 20 * VehicleSounds.SLOTS))
	print("machine_sound_test: ", "PASS" if fails == 0 else "%d FAILED" % fails)
	quit(fails)


## Enough of an aircraft to be heard: no model, nothing that flies it.
func _stand_in(id: String) -> Helicopter:
	var h := Helicopter.new()
	h.def = AircraftDef.by_id(id)
	h.set_script(load("res://tests/fixtures/silent_aircraft.gd"))
	h.def = AircraftDef.by_id(id)
	h.fm = HeliFlightModel.new()
	return h


func _check(what: String, ok: bool) -> void:
	print(("  ok   " if ok else "  FAIL ") + what)
	if not ok:
		fails += 1
