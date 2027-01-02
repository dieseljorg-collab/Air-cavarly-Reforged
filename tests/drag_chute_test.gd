extends SceneTree
## The brake parachute on the runway: how far the F-104G rolls with and without it, armed in the air, torn off when opened too
## fast, let go, packed again, and how another player's game shows it.
## godot --headless --path . --script res://tests/drag_chute_test.gd

const DT := 1.0 / 60.0
var fails := 0


func ok(cond: bool, what: String) -> void:
	print(("ok   " if cond else "FAIL ") + what)
	if not cond: fails += 1


func _init() -> void:
	_go.call_deferred()


func jet() -> Helicopter:
	var h := Helicopter.new()
	h.def = AircraftDef.by_id("f104")
	root.add_child(h)
	h.set_physics_process(false)
	h.set_process(false)
	h.drag_chute.set_physics_process(false)
	return h


func rolling(h: Helicopter, kt: float) -> PlaneFlightModel:
	var w := h.wings()

	w.reset(Vector3.ZERO, 0.0)
	h.drag_chute.repack()
	w.engine_on = true
	w.rpm = 1.0
	w.on_ground = true
	w.flap = 1.0
	w.flap_target = 1.0
	w.collective = 0.0
	w.vel = -w.basis.z * kt / 1.94384
	return w


## Until it stands, or `secs`. Returns the metres rolled.
func run(h: Helicopter, secs := 90.0) -> float:
	var w := h.wings()
	var from := w.pos
	for i in int(secs / DT):
		w.step(DT)
		h.global_position = w.pos
		h.drag_chute.step(DT)
		h.drag_chute._process(DT)
		if w.vel.length() < 0.5: break
	return w.pos.distance_to(from)


func _go() -> void:
	var h := jet()
	await process_frame
	var c := h.drag_chute
	ok(c.fitted() and c.state == DragChute.PACKED, "the F-104G has one, packed")
	var w := rolling(h, 150.0)
	var bare := run(h)
	w = rolling(h, 150.0)
	c.pull()
	run(h, 0.4)
	ok(w.chute_cds < 0.1, "nothing pulls while the line runs out")
	run(h, 2.0)
	ok(w.chute_cds > 9.0 and w.chute_cds < 13.0, "full after two seconds: %.1f m2" % w.chute_cds)
	var with := run(h) + 150.0 / 1.94384 * 2.4
	ok(with < bare * 0.92, "it stops sooner: %.0f m, without it %.0f m" % [with, bare])
	ok(w.chute_cds < 0.1 and c.state == DragChute.OUT, "standing still it lies on the runway and pulls no more")
	c.release()
	ok(c.state == DragChute.GONE and w.chute_cds == 0.0 and c.canopy == null, "let go")
	c.pull()
	ok(c.state == DragChute.GONE, "one pack, one parachute")
	# no wheel brakes at all
	w = rolling(h, 150.0)
	w.wheel_brakes = 0.0
	bare = run(h, 20.0)
	var fast := w.vel.length()
	w = rolling(h, 150.0)
	c.pull()
	run(h, 20.0)
	ok(w.vel.length() < fast * 0.65, "brakes failed: %d kt after 20 s, without it %d kt" % [w.vel.length() * 1.94384, fast * 1.94384])
	w.wheel_brakes = 0.42
	# too fast
	w = rolling(h, 260.0)
	w.flap = 0.0
	w.flap_target = 0.0
	c.pull()
	run(h, 2.5)
	ok(c.state == DragChute.GONE, "opened at 260 knots it tears off")
	# armed
	w = rolling(h, 190.0)
	w.on_ground = false
	c.armed = true
	c.step(DT)
	ok(c.state == DragChute.PACKED, "armed, it waits for the wheels")
	w.on_ground = true
	c.step(DT)
	ok(c.state == DragChute.OUT and not c.armed, "and opens on the runway")
	ok(h.door_bits() & Helicopter.CHUTE_BIT != 0, "the network's bits tell it")
	h._reset()
	ok(c.state == DragChute.PACKED, "a new flight, a new one")
	# another player's
	h.remote = true
	h.set_door_bits(Helicopter.CHUTE_BIT)
	c.step(DT)
	c._process(DT)
	ok(c.state == DragChute.OUT and c.canopy != null, "another player's jet shows it")
	h.set_door_bits(0)
	ok(c.state == DragChute.GONE and c.canopy == null, "and that it is let go")
	h.set_door_bits(Helicopter.CHUTE_BIT)
	ok(c.state == DragChute.OUT, "and the next one")
	var other := Helicopter.new()
	other.def = AircraftDef.by_id("f16")
	root.add_child(other)
	other._work_drag_chute()
	ok(not other.drag_chute.fitted() and other.drag_chute.state == DragChute.PACKED, "the F-16C has none")
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
