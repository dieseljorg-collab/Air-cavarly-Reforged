extends SceneTree
## The parachutes: godot --headless --path . --script res://tests/parachute_test.gd
## How fast men fall and sink, how hard canopies open, steering, and the meshes that draw them.

const DT := 1.0 / 60.0
var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


## Steps until the ground or `seconds`; returns [time, hardest pull].
func _fly(f: ParachuteFall, seconds: float, wind := Vector3.ZERO, ground := -INF, dt := DT) -> Array:
	var t := 0.0
	var g := 0.0
	while t < seconds and f.pos.y > ground:
		f.step(dt, wind)
		if f.stage >= ParachuteFall.STREAM:
			g = maxf(g, f.load_g)
		t += dt
	return [t, g]


func _run() -> void:
	var f := ParachuteFall.make("t10", Vector3(0, 3000, 0), Vector3.ZERO)
	_fly(f, 20.0)
	_check("a body falls at %.0f m/s" % -f.vel.y, absf(f.vel.y + 53.0) < 2.0)

	# a static line jump: 130 knots, 800 ft
	f = ParachuteFall.make("t10", Vector3(0, 244, 0), Vector3(0, 0, -67))
	f.open(0.9)
	var r := _fly(f, 4.0)
	_check("static line: open after 4 s, %.0f m lower, pull %.1f g" % [244 - f.pos.y, r[1]], f.stage == ParachuteFall.OPEN and f.pos.y > 175 and r[1] < 5.6)
	_fly(f, 8.0)
	_check("sinks at %.1f m/s" % -f.vel.y, absf(-f.vel.y - 6.9) < 0.5)
	r = _fly(f, 90.0, Vector3.ZERO, 1.4)
	_check("on the ground after %.0f s more" % r[0], r[0] > 12 and r[0] < 40)
	f = ParachuteFall.make("t10", Vector3(0, 244, 0), Vector3(0, 0, -67))
	f.open(0.9)
	_fly(f, 14.0, Vector3(6, 0, 0))
	_check("drifts with the wind, %.1f m/s" % f.vel.x, absf(f.vel.x - 6.0) < 0.7)

	# the steerable one
	f = ParachuteFall.make("mc1", Vector3(0, 400, 0), Vector3(0, 0, -60))
	f.open(0.9)
	_fly(f, 14.0)
	_check("steerable: %.1f m/s forward, sinks %.1f" % [-f.vel.z, -f.vel.y], absf(-f.vel.z - 4.1) < 0.6 and absf(-f.vel.y - 6.1) < 0.5)
	var t := 0.0
	var turned := 0.0
	var was := f.heading
	f.left = 1.0
	while turned < TAU and t < 20.0:
		f.step(DT)
		turned += wrapf(f.heading - was, -PI, PI)
		was = f.heading
		t += DT
	_check("a full turn to the left in %.1f s" % t, t > 7.5 and t < 10.5)
	f.right = 1.0
	_fly(f, 6.0)
	_check("both lines pulled stop it: %.1f m/s" % Vector2(f.vel.x, f.vel.z).length(), Vector2(f.vel.x, f.vel.z).length() < 0.8)

	# ejection seats
	f = ParachuteFall.make("pilot", Vector3(0, 60, 0), Vector3.ZERO)
	f.open()
	_fly(f, 20.0, Vector3.ZERO, 1.4)
	_check("from a shot 60 m up he lands at %.1f m/s" % -f.vel.y, -f.vel.y < 7.5 and f.stage == ParachuteFall.OPEN)
	f = ParachuteFall.make("pilot", Vector3(0, 3000, 0), Vector3(0, 0, -300))
	f.open()
	f.step(DT)
	_check("too fast to open at 300 m/s", f.stage == ParachuteFall.FALL)
	r = _fly(f, 40.0)
	_check("opens once he is slower, pull %.0f g" % r[1], f.stage == ParachuteFall.OPEN and r[1] < 15.0)
	for dt: float in [1.0 / 20.0, 1.0 / 120.0]:
		f = ParachuteFall.make("pilot", Vector3(0, 3000, 0), Vector3(200, 40, -200))
		f.open(1.0)
		_fly(f, 30.0, Vector3(5, 0, 2), -INF, dt)
		_check("steady at %d steps a second (%.1f m/s)" % [roundi(1.0 / dt), -f.vel.y], absf(-f.vel.y - 6.4) < 0.7 and f.up.y > 0.9)

	# drawing
	for look: String in ["t10", "mc1", "pilot"]:
		var p := Parachute.new(look)
		root.add_child(p)
		f = ParachuteFall.make(look, Vector3(0, 300, 0), Vector3(0, 0, -60))
		f.open(0.5)
		var seen := {}
		for i in 600:
			f.step(DT)
			p.show_fall(f)
			if p.visible:
				seen[p._shape] = true
		_check("%s: blends, then a plain mesh" % look, seen.has("blend") and p._shape == "Basis")
		_check("%s: the lines end at his shoulders" % look, p.global_position.distance_to(f.pos) < 0.01)
		p.touch_down(Vector3(3, 2, 1), Vector3(5, 0, 0))
		p.sink_to(Parachute.COLLAPSE + 0.1)
		var box: AABB = p.global_transform * p._near.transform * p._near.mesh.get_aabb()
		_check("%s: lies flat, down the wind (%.1f m high, to %.0f m)" % [look, box.end.y - 2.0, box.end.x - 3.0], box.end.y - 2.0 < 1.5 and box.position.y > 1.9 and box.end.x > 12.0 and box.position.x > 2.0)
		p.free()
	print("parachute: %s" % ("all ok" if fails == 0 else "%d FAILED" % fails))
	quit(fails)
