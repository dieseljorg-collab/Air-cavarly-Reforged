extends SceneTree
## What a hard crash does to the model (AirframeWreck): metal bent, blades snapped, pieces on the ground,
## and everything back as it was after repairs; a replay that jumps to and fro shows the same wreck.
##   godot --headless --path . --script res://tests/crash_damage_test.gd [-- uh60 mi8 ...]
## Runs every aircraft in the picker and the ones only the computer flies.

const AI_ONLY := ["mi2", "mi24v", "mi6", "ah1f", "su25", "f15", "tornado", "rf4", "mig29", "su24", "su17", "f104", "mig21", "mig23"]
var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var ids: Array = Array(OS.get_cmdline_user_args())
	if ids.is_empty():
		ids = AircraftDef.ORDER + AI_ONLY
	for id: String in ids:
		var def := AircraftDef.by_id(id)
		if def and def.available():
			await _aircraft(def)
	_messages()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)


func _shapes(h: Helicopter) -> Dictionary:
	var out := {}
	for mi: MeshInstance3D in h.model.find_children("*", "MeshInstance3D", true, false):
		# (propellers are hidden while they are a blur)
		if not mi.has_meta("joined") and not mi.has_meta("damage_mark") and not mi.name.contains("_Prop") and not mi.name.begins_with("@"):
			out[mi] = [mi.mesh, mi.visible]
	return out


func _settle(h: Helicopter) -> void:
	for i in 400:
		await process_frame
		if h.fx.wreck.settled() and i > 3:
			return
		OS.delay_msec(2)                      # the metal is bent on a worker thread, in its own time


func _crash(h: Helicopter, vel: Vector3, from := 3.0) -> void:
	h._reset()
	h.fm.reset(Vector3(0, from, 0), 0.0)
	h.fm.vel = vel
	h.fm.on_ground = false
	h.fm.engine_on = true
	h.fm.rpm = 1.0
	for i in 150:
		h._physics_process(1.0 / 60.0)
		if i % 10 == 0:
			await process_frame
	await _settle(h)


func _aircraft(def: AircraftDef) -> void:
	var world := Node3D.new()
	root.add_child(world)
	var h := Helicopter.new()
	h.def = def
	world.add_child(h)
	await process_frame
	h.set_physics_process(false)
	h.fx.world_parent = world
	var w := h.fx.wreck
	var before := _shapes(h)
	# a normal landing bends nothing
	await _crash(h, Vector3(0, -1.5, 0), 0.1)
	_check("%s: a gentle landing leaves it whole (%d blows)" % [def.id, w.blows.size()], w.blows.is_empty() and not h.damage.bent)
	await _crash(h, Vector3(-2, -14, -9))
	var bent := 0
	var worst := 0.0
	var bad := 0
	for mi: MeshInstance3D in before:
		if mi.mesh != before[mi][0]:
			bent += 1
			var grew := mi.mesh.get_aabb().size.length() - (before[mi][0] as Mesh).get_aabb().size.length()
			worst = maxf(worst, grew)
			for s in mi.mesh.get_surface_count():
				for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
					if not v.is_finite():
						bad += 1
	_check("%s: crashed (%s), %d blows, %d meshes bent" % [def.id, h.fm.crash_reason, w.blows.size(), bent], h.fm.crashed and w.blows.size() > 0 and bent > 0)
	_check("%s: nothing stretched out of shape (%.2f m, %d bad points)" % [def.id, worst, bad], worst < 1.5 and bad == 0)
	_check("%s: pieces lie about (%d)" % [def.id, w.debris.size()], w.debris.size() > 0)
	if not def.plane:
		_check("%s: rotor blades snapped" % def.id, h.blades_broken().x == 1)
		var r := 0.0
		for mi: MeshInstance3D in w._cut["main"]:
			r = maxf(r, mi.get_aabb().get_longest_axis_size() * 0.5)
		_check("%s: only stubs left (%.1f of %.1f m)" % [def.id, r, h.fm.MAIN_ROTOR_RADIUS], r > 0.0 and r < h.fm.MAIN_ROTOR_RADIUS * 0.8)
	var blows := w.blows.duplicate()
	# the ground crew: all as it was
	while not h.damage.repair_step(1.0, 1.0, 1.0):
		pass
	h.mended()
	await process_frame
	await process_frame
	await _settle(h)
	# (the crew take a moment to sit up straight again)
	for i in 400:
		if _changed(h, before).is_empty():
			break
		await process_frame
	var wrong := _changed(h, before)
	_check("%s: repaired, every part as before %s" % [def.id, wrong], wrong.is_empty() and w.blows.is_empty() and h.fx.marks.count() == 0 and not h.fm.gear_collapsed)
	# a replay jumping about
	h.damage.bent = true
	h.fx.show_blows(blows)
	await _settle(h)
	_check("%s: replay shows the wreck" % def.id, w.blows.size() == blows.size() and not _changed(h, before).is_empty())
	h.fx.show_blows([])
	await _settle(h)
	wrong = _changed(h, before)
	_check("%s: and rewound, the whole aircraft %s" % [def.id, wrong], wrong.is_empty())
	world.queue_free()
	await process_frame


func _changed(_h: Helicopter, before: Dictionary) -> Array:
	var out := []
	for mi: MeshInstance3D in before:
		if mi.mesh != before[mi][0] or mi.visible != before[mi][1]:
			out.append(String(mi.name))
	return out


## Co-op: what comes in is checked.
func _messages() -> void:
	var good := [Vector3(0, 1, 2), Vector3.UP, 12.0, Vector3.ZERO, 77]
	var list := NetProto.clean_blows([good, "x", [1, 2], [Vector3(NAN, 0, 0), Vector3.UP, 9.0, Vector3.ZERO, 1], [Vector3.ZERO, Vector3.ZERO, 9.0, Vector3.ZERO, 1]])
	_check("co-op: only real blows get through (%d)" % list.size(), list.size() == 1 and list[0] == good)


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1
