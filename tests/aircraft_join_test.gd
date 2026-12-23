extends SceneTree
## AircraftJoin: every aircraft's parts are drawn joined, nothing that moves was joined to the
## airframe, the tail break takes them apart again, and the limit readout's verdicts.
##   godot --headless --path . --script res://tests/aircraft_join_test.gd

var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("ok    " if cond else "FAIL  ") + what)
	if not cond:
		fails += 1


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var cam := Camera3D.new()
	root.add_child(cam)
	cam.position = Vector3(0, 5, 20)
	cam.current = true
	for id: String in AircraftDef.ORDER:
		var h := Helicopter.new()
		h.def = AircraftDef.by_id(id)
		if not h.def.available():
			h.free()
			continue
		root.add_child(h)
		var j := AircraftJoin.of(h.model)
		var n := 0
		while not j.joined() and n < 2000:
			await process_frame
			n += 1
		# doors open, rotor and controls moving: the check must not find a part it joined wrongly
		h.fm.rpm = 1.0
		for a in h._door_target:
			h._door_target[a] = 1.0
		for i in 240:
			h.fm.collective = 0.5 + 0.5 * sin(i * 0.1)
			h.fm.cyclic = Vector2(sin(i * 0.13), cos(i * 0.17))
			h.fm.pedals = sin(i * 0.09)
			await process_frame
		var learnt: Array = (AircraftJoin._learned.get(j.key, {}) as Dictionary).keys()
		ok(j.joined() and learnt.is_empty(), "%s: joined %d parts into %d, none of them moves on its own %s" % [
			id, j._joined.size(), j._proxies.size(), learnt])
		var hidden := true
		for r: Array in j._joined:
			hidden = hidden and (r[0] as MeshInstance3D).layers == 0
		ok(hidden, "%s: the separate parts are not drawn as well" % id)
		if h.fx and h.fx.tail:
			var parts: Array = j._joined.map(func(r: Array) -> MeshInstance3D: return r[0])
			h.fx.tail.tear(root, Vector3.ZERO, func(_p: Vector3) -> float: return 0.0)
			var back := j._proxies.is_empty() and not j.joined()
			for mi: MeshInstance3D in parts:
				back = back and mi.layers == 1
			ok(back, "%s: taken apart when the tail breaks off" % id)
			h.fx.tail.restore()
			n = 0
			while not j.joined() and n < 2000:
				await process_frame
				n += 1
			ok(j.joined(), "%s: joined again once repaired" % id)
		h.free()
	ok(FpsCounter.verdict(20.0, 8.0, 30.0, 60) == "PROCESSOR LIMITS", "slow scripts: the processor limits")
	ok(FpsCounter.verdict(8.0, 25.0, 30.0, 60) == "GRAPHICS CHIP LIMITS", "slow picture: the graphics chip limits")
	ok(FpsCounter.verdict(8.0, 9.0, 59.0, 60) == "KEEPS UP", "at the cap: keeps up")
	print("aircraft join test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)
