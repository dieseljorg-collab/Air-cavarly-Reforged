extends SceneTree
## Battle damage you can see: holes on the skin, cracked glass, soot, and the tail tearing off.
##   godot --headless --path . --script res://tests/damage_visuals_test.gd
## Runs every aircraft whose model is in models/ (the Gazelle too, once it is there).

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	for id: String in AircraftDef.ORDER:
		var def := AircraftDef.by_id(id)
		if not def.available():
			continue
		await _aircraft(def)
	# the damage model on its own: rifle rounds shoot the boom through but never tear it off
	var dm := HeliDamageModel.from_file("res://data/damage/uh1b.json")
	var boom := dm.zone("tail_boom")
	for i in 60:
		dm.damage_zone(boom, 20.0, false, 7.62)
	_check("7.62 fire: boom destroyed (%d hp) but still on" % int(boom.hp), boom.hp <= 0.0 and not dm.tail_separated)
	dm.damage_zone(boom, 60.0, false, 12.7)
	_check("then a 12.7 round: boom tears off", dm.tail_separated)
	var fm := HeliFlightModel.new()
	dm._apply(fm)
	_check("flight model: tail_off, tail rotor lost", fm.tail_off and fm.tail_rotor_lost)
	dm.reset()
	_check("reset puts it back", not dm.tail_separated)
	# the Black Hawk's boom is built to take 23 mm: a 12.7 doesn't tear it off, a 30 mm or a warhead does
	var bh := HeliDamageModel.from_file("res://data/damage/blackhawk.json")
	var bb := bh.zone("tail_boom")
	bh.damage_zone(bb, 400.0, false, 12.7)
	_check("UH-60: 12.7 wrecks the boom but leaves it on", bb.hp <= 0.0 and not bh.tail_separated)
	bh.damage_zone(bb, 100.0, false, 85.0)
	_check("UH-60: an RPG then tears it off", bh.tail_separated)
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)


func _aircraft(def: AircraftDef) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var h := Helicopter.new()
	h.def = def
	world.add_child(h)
	await process_frame
	var fx := h.fx
	var has_boom := h.damage.zone("tail_boom") != null      # the Chinook has no tail boom
	_check("%s: marks and tail cut set up" % def.id, fx.marks != null and (fx.tail != null or not has_boom))
	# rifle rounds into the cabin side from the left, doors shut (an open door lets them through)
	h.set_door_bits(0)
	for a in h.def.doors.values():
		if h.anim.has(a):
			h.anim.set_value(a, 0.0)
	await process_frame
	await process_frame
	var marked := 0
	for i in 8:
		var from := h.global_transform * Vector3(-60.0, 1.4 + 0.1 * i, -1.0 + 0.3 * i)
		var dir := (h.global_transform * Vector3(0.0, 1.4 + 0.1 * i, -1.0 + 0.3 * i) - from).normalized()
		var r := h.take_round(from, dir, 20.0, INF, "762x54r", 700.0)
		if r["hit"]:
			marked += 1
	var holes := fx.marks.count()
	# (the Little Birds fly with all four doors off: most rounds go through the doorways and leave no mark)
	var through := marked - 2 if def.id in ["ah6", "mh6"] else 2
	_check("%s: %d rifle hits left %d holes / cracks" % [def.id, marked, holes], marked > 0 and holes >= marked - through)
	# every hole sits on the skin: within a few cm of the mesh it hangs on
	var off := 0.0
	for m in fx.marks.marks:
		var mi := m.mi
		var local := m.at
		off = maxf(off, _dist_out(mi.get_aabb(), local))
	_check("%s: holes on the skin (worst %.3f m outside its mesh)" % [def.id, off], off < 0.05)
	# one round through the windscreen, straight at the pilot
	var pilot := h.damage.zone("pilot")
	if pilot:
		# (then a little to the side: a canopy may have a frame down the middle)
		for off_centre: Vector2 in [Vector2(0, 0.25), Vector2(0, 0.5), Vector2(0, 0.7), Vector2(0.15, 0.25), Vector2(0.15, 0.4), Vector2(0.15, 0.55)]:
			var tgt := h.global_transform * (pilot.center + Vector3(off_centre.x, off_centre.y, 0))
			var from2 := tgt + h.global_basis * Vector3(0, 0.6, -80.0)
			h.take_round(from2, (tgt - from2).normalized(), 30.0, INF, "762x54r", 700.0)
			if fx.marks.count("crack") > 0:
				break
		_check("%s: windscreen hit cracked the glass (%d cracks)" % [def.id, fx.marks.count("crack")], fx.marks.count("crack") >= 1)
	if not has_boom:
		world.queue_free()
		await process_frame
		return
	# an RPG on the tail boom: it breaks off and falls away
	var boom := h.damage.zone("tail_boom")
	# (on these two the fins or the gap between the engines are in the way further back: hit ahead of them)
	var at := h.global_transform * (boom.center + Vector3(0, 0, boom.size.z * float({"a10": -0.3, "mig29": -0.3}.get(def.id, 0.25))))
	var from3 := at + h.global_basis * Vector3(-50.0, 0, 0)
	var burst := false
	for i in 4:
		h.take_round(from3, (at - from3).normalized(), 150.0, INF, "pg7v", 120.0)
		burst = burst or fx.marks.count("blast") >= 1
		if h.damage.tail_separated:
			break
	_check("%s: RPG tore the tail off" % def.id, h.damage.tail_separated)
	_check("%s: blast left a scorched hole" % def.id, burst)
	h.fm.pos.y = 30.0
	h.global_position.y = 30.0
	await process_frame
	await process_frame
	var wreck := fx.tail.debris
	_check("%s: tail wreck made" % def.id, wreck != null and wreck.get_child_count() >= 2)
	var y0 := wreck.global_position.y if wreck else 0.0
	for i in 40:
		await physics_frame
	_check("%s: wreck falls (%.1f m)" % [def.id, y0 - (wreck.global_position.y if wreck else y0)], wreck != null and wreck.global_position.y < y0 - 1.0)
	# nothing of the tail is left drawn behind the cut on the aircraft
	var behind := 0
	var to_model := h.model.global_transform.affine_inverse()
	for mi: MeshInstance3D in h.model.find_children("*", "MeshInstance3D", true, false):
		if not mi.is_visible_in_tree() or mi.has_meta("damage_mark") or mi.mesh == null:
			continue
		var box := (to_model * mi.global_transform) * mi.get_aabb()
		if box.position.z > fx.tail.cut_z + 0.5:
			behind += 1
	_check("%s: no tail parts left on the aircraft (%d)" % [def.id, behind], behind == 0)
	h._reset()
	await process_frame
	await process_frame
	_check("%s: repaired: holes gone, tail back (%d marks)" % [def.id, fx.marks.count()], fx.marks.count() == 0 and not fx.tail.is_broken())
	world.queue_free()
	await process_frame


static func _dist_out(b: AABB, p: Vector3) -> float:
	return p.distance_to(p.clamp(b.position, b.end))


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1
