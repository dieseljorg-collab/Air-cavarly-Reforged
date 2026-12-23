extends SceneTree
## The A-10 from outside: every moving part is there and follows the cockpit's switches.
## godot --headless --path . --script res://tests/a10_outside_test.gd

var fails := 0
var s: A10Systems
var o: A10Outside


func _initialize() -> void:
	o = A10Outside.new()
	root.add_child(o)
	await process_frame
	s = A10Systems.new()
	s.setup(JSON.parse_string(FileAccess.get_file_as_string(A10Cockpit.DATA))["items"])
	s.warm_start()
	o.view(false)
	_run(60)
	_check("engines and hydraulics running", s.hyd[0] > 900.0 and s.fan[0] > 5.0)
	var down := Vector3(0, -1, 0)
	_moves("stick right: left aileron down", "A10_Aileron_up_L", Vector2(1, 0), 0, down)
	_moves("stick right: right aileron up", "A10_Aileron_low_R", Vector2(1, 0), 0, -down)
	_moves("stick back: left elevator up", "A10_Elevator_L", Vector2(0, 1), 0, -down)
	_moves("stick back: right elevator up", "A10_Elevator_R", Vector2(0, 1), 0, -down)
	_moves("right pedal: left rudder goes right", "A10_Rudder_L", Vector2.ZERO, 1, Vector3.RIGHT)
	_moves("right pedal: right rudder goes right", "A10_Rudder_R", Vector2.ZERO, 1, Vector3.RIGHT)
	s.sw["canopy"] = 0
	_run(12)
	_check("canopy switch OPEN lifts the canopy", s.canopy > 0.99)
	var was := {}
	for id: String in ["A10_Flap1_L", "A10_Flap2_R", "A10_Aileron_up_L", "A10_Aileron_low_L", "A10_Canopy"]: was[id] = _trail(id)
	s.sw["flap_lever"] = 2
	s.sw["speedbrake"] = 2
	s.sw["canopy"] = 2
	_run(15)
	_check("flap lever DN lowers the flaps", _trail("A10_Flap1_L").y < was["A10_Flap1_L"].y - 0.1 and _trail("A10_Flap2_R").y < was["A10_Flap2_R"].y - 0.1)
	_check("speed brakes split the ailerons", _trail("A10_Aileron_up_L").y > was["A10_Aileron_up_L"].y + 0.3 and _trail("A10_Aileron_low_L").y < was["A10_Aileron_low_L"].y - 0.3)
	_check("canopy switch CLOSE shuts the canopy", s.canopy < 0.01 and _trail("A10_Canopy").distance_to(was["A10_Canopy"]) > 0.5)
	var fan: Basis = o._n["A10_Fan_L"].basis
	_run(0.1)
	_check("the fans turn", not fan.is_equal_approx(o._n["A10_Fan_L"].basis))
	var gun: Basis = o._n["A10_Gun"].basis
	_run(0.2)
	_check("the gun stands still", gun.is_equal_approx(o._n["A10_Gun"].basis))
	s.firing = true
	o.step(s, Vector2.ZERO, 0, {}, 1.0 / 30.0)
	s.firing = false
	_check("the barrels turn when it fires", not gun.is_equal_approx(o._n["A10_Gun"].basis))
	for n in range(1, 12):
		if o._n.has("A10_Store_%d" % n):
			var c: Node3D = o._n["A10_Store_%d" % n]
			var y := c.position
			s.fired_off[n] = true
			for k in 20: o._loads(s, 1.0 / 30.0)
			_check("station %d lets its load go" % n, c.position.distance_to(y) > 0.3 or not c.visible)
	o.view(true)
	_check("from the seat the nose is hidden, the wings are not", not o._n["A10_Front"].visible and o._n["A10_Body"].visible)
	print("A-10 outside: %s" % ("ALL OK" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)


func _run(secs: float, stick := Vector2.ZERO, pedals := 0.0) -> void:
	for k in int(secs * 30.0):
		s.step(1.0 / 30.0)
		o.step(s, stick, pedals, {}, 1.0 / 30.0)


## Where the rearmost point of a part has gone (for the canopy: the foremost). The point is picked once, at rest.
var _point := {}
func _trail(id: String) -> Vector3:
	var m: MeshInstance3D = (o._n[id] as Node3D).find_children("*", "MeshInstance3D", true, false)[0]
	if not _point.has(id):
		var way := -1.0 if id == "A10_Canopy" else 1.0
		var best := m.mesh.get_faces()[0]
		for v: Vector3 in m.mesh.get_faces():
			if v.z * way > best.z * way: best = v
		_point[id] = best
	return m.global_transform * (_point[id] as Vector3)


func _moves(what: String, id: String, stick: Vector2, pedals: float, way: Vector3) -> void:
	_run(1.0)
	var a := _trail(id)
	_run(1.0, stick, pedals)
	_check(what, (_trail(id) - a).dot(way) > 0.05)


func _check(what: String, ok: bool) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok: fails += 1
