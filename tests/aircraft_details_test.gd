extends SceneTree
## AircraftDetails and SunGlint: every aircraft has its screws, signs and glint places, all of them sit on parts the model
## has, lie near the metal's box and cost little; and the sun flashes only where a surface mirrors it.
##   godot --headless --path . --script res://tests/aircraft_details_test.gd

const MOST := 25000                  # triangles, drawn only from close by

var fails := 0


func ok(cond: bool, what: String) -> void:
	if not cond:
		fails += 1
	print(("ok    " if cond else "FAIL  ") + what)


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var done := {}
	for id: String in AircraftDef.ORDER:
		var def := AircraftDef.by_id(id)
		if not def.available() or done.has(def.model_path):
			continue
		done[def.model_path] = true
		var m := (load(def.model_path) as PackedScene).instantiate() as Node3D
		root.add_child(m)
		var d := AircraftDetails.fit(m, def.model_path)
		ok(d != null, id + " has details")
		if d == null:
			continue
		d.finish()
		var want := 0
		var screws := 0
		var tris := 0
		var bad := ""
		for part: String in AircraftDetails.data_of(def.model_path)["parts"]:
			var p: Dictionary = AircraftDetails.data_of(def.model_path)["parts"][part]
			if part != "." and m.find_child(part, true, false) == null:
				bad = part
			for what: String in ["out", "in", "marks"]:
				want += int(p.has(what))
				screws += int(p[what]["n"]) if p.has(what) and what != "marks" else 0
		ok(bad == "" and d.shown.size() == want, "%s: all %d meshes found their part %s" % [id, want, bad])
		var size := 0.0
		for mi in m.find_children("*", "MeshInstance3D", true, false):
			if not mi.has_meta("details"):
				size = maxf(size, (mi as MeshInstance3D).get_aabb().get_longest_axis_size())
		var close := true
		for mi in d.shown:
			tris += (mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_INDEX] as PackedInt32Array).size() / 3
			close = close and mi.get_aabb().get_longest_axis_size() <= size + 0.5 and mi.visibility_range_end > 0.0
		ok(screws > 100 and tris < MOST and close, "%s: %d screws, %d triangles, none astray" % [id, screws, tris])
		m.free()
	# a pane looking up, the sun 45 degrees to one side: it flashes from the other side only
	var at := PackedVector3Array([Vector3.ZERO])
	var up := PackedVector3Array([Vector3.UP])
	var turn := PackedFloat32Array([0.05])
	var pane := PackedInt32Array([0])
	var sun := Vector3(1, 1, 0).normalized()
	ok(SunGlint.mirrored(at, up, turn, pane, sun, Vector3(-5, 5, 0))[0] > 0.9, "the sun flashes where the pane mirrors it")
	ok(SunGlint.mirrored(at, up, turn, pane, sun, Vector3(5, 5, 0))[0] == 0.0, "and not from the sun's own side")
	var light := DirectionalLight3D.new()
	root.add_child(light)
	light.light_energy = 1.2
	ok(SunGlint.sunshine(light) == 1.0, "full sun on a clear day")
	light.light_energy = 0.3
	ok(SunGlint.sunshine(light) == 0.0 and SunGlint.sunshine(null) == 0.0, "no flash under cloud or at night")
	print("aircraft_details_test: %s" % ("ALL OK" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)
