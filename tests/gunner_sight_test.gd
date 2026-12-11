extends SceneTree
## The gunner sight camera: godot --headless --path . --script res://tests/gunner_sight_test.gd
## The laser dot lands where the crosshair points (ground, wall, vehicle), the missile flies to
## the dot and follows it when it moves, and the AI pilot stops, hovers and faces the sight.

var fails := 0


class FakeVehicle:
	var pos := Vector3.ZERO
	var destroyed := false


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


## A test "vehicle": a 3 x 2.5 x 6 m box standing on flat ground at `at`.
func _box(at: Vector3) -> AABB:
	return AABB(at + Vector3(-1.5, 0.0, -3.0), Vector3(3.0, 2.5, 6.0))


func _look_at(s: GunnerSight, p: Vector3) -> void:
	s.look_at_point(p)


func _fly_missile(h: Helicopter, hits: Array, max_t: float, each: Callable = Callable()) -> float:
	var t := 0.0
	while hits.is_empty() and t < max_t:
		if each.is_valid():
			each.call(t)
		h.sight.update()
		h.missiles.step(1.0 / 60.0)
		t += 1.0 / 60.0
	return t


func _run() -> void:
	_check("Gazelle has a sight eye", AircraftDef.by_id("gazelle").sight_eye != Vector3.INF)
	_check("door-gun Gazelle has it too", AircraftDef.by_id("gazelle_dg").sight_eye != Vector3.INF)
	_check("Black Hawk has none", AircraftDef.by_id("uh60").sight_eye == Vector3.INF)

	var h := Helicopter.new()
	h.def = AircraftDef.by_id("gazelle")
	h.spawn = Vector3(0, 60, 0)
	root.add_child(h)
	var flat := func(_p: Vector3) -> float: return 0.0
	h.fm.ground_height = flat
	h.fm.reset(Vector3(0, 60, 0))
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	_check("sight made for the Gazelle", h.sight != null)
	var s := h.sight
	s.ground_height = flat
	var vehicles: Array[AABB] = [_box(Vector3(250, 0, -1200))]
	var walls: Array[AABB] = [AABB(Vector3(-400, 0, -820), Vector3(30, 8, 20))]
	var fakes := {}
	s.ray = func(a: Vector3, b: Vector3) -> Array:
		var best := INF
		var out := [Vector3.INF, 0, null]
		for i in vehicles.size() + walls.size():
			var box: AABB = vehicles[i] if i < vehicles.size() else walls[i - vehicles.size()]
			var hit = box.intersects_segment(a, b)
			if hit != null and a.distance_to(hit) < best:
				best = a.distance_to(hit)
				var fv = null
				if i < vehicles.size():
					if not fakes.has(box):
						fakes[box] = FakeVehicle.new()
						fakes[box].pos = box.get_center() * Vector3(1, 0, 1)
					fv = fakes[box]
				out = [hit, 2 if i < vehicles.size() else 1, fv]
		return out
	s.enter()
	_check("sight looks where the nose points", absf(wrapf(s.yaw - s.heli_heading(), -PI, PI)) < 0.01)

	# laser dot on flat ground
	var g := Vector3(-100, 0, -700)
	_look_at(s, g)
	s.update()
	print("ground dot at %s (wanted %s), range %d m" % [s.point, g, int(s.range_m)])
	_check("dot on the ground where the crosshair points (within 0.5 m)", s.point.distance_to(g) < 0.5 and not s.on_vehicle)
	# on a wall in the way
	_look_at(s, Vector3(-428, 0, -900))
	s.update()
	_check("dot stops on a wall in front (%s)" % s.point, s.point != Vector3.INF and walls[0].grow(0.05).has_point(s.point) and not s.on_vehicle)
	# on the vehicle
	var v := Vector3(250, 1.2, -1200)
	_look_at(s, v)
	s.update()
	_check("dot on the vehicle, marked as one", s.on_vehicle and s.point.distance_to(v) < 4.0)
	_check("the view follows that vehicle", s.tracking())
	# at the sky
	s.aim(Vector2(0, -2000))
	s.update()
	_check("no dot when aimed at the sky", s.point == Vector3.INF and s.range_m == 0.0)
	# zoom
	_check("zoom steps 40 -> 14 -> 5 -> 40 deg", s.fov() == 40.0 and s.cycle_zoom() == "3x" and s.fov() == 14.0 \
		and s.cycle_zoom() == "8x" and s.cycle_zoom() == "1x")
	# can't swing behind the tail
	s.yaw = s.heli_heading() + PI
	s.update()
	_check("sight swing limited to 110 deg off the nose", absf(wrapf(s.yaw - s.heli_heading(), -PI, PI)) <= deg_to_rad(110.5))

	# the missile flies to the dot on the vehicle (25 deg right of the nose)
	var hits: Array = []
	h.missiles.ground_height = flat
	h.missiles.blast = func(at: Vector3, _r: float, _dmg: float, _from: Vector3) -> void: hits.append(at)
	h.missiles.hit_test = func(a: Vector3, b: Vector3) -> bool: return (s.ray.call(a, b) as Array)[0] != Vector3.INF
	_look_at(s, v)
	s.update()
	_check("missile fires", h.missiles.fire() == "")
	var t := _fly_missile(h, hits, 20.0)
	print("missile hit after %.1f s at %s" % [t, hits[0] if not hits.is_empty() else "nothing"])
	_check("missile hits the vehicle (within 4 m of the dot)", not hits.is_empty() and (hits[0] as Vector3).distance_to(v) < 4.0)

	# moving the crosshair in flight: it follows the dot to a new spot on the ground
	hits.clear()
	h.missiles._cooldown = 0.0
	var first := Vector3(-300, 0, -1500)
	var second := Vector3(150, 0, -1700)
	_look_at(s, first)
	s.update()
	h.missiles.fire()
	t = _fly_missile(h, hits, 20.0, func(tt: float) -> void:
		if tt > 2.0:
			_look_at(s, second))
	print("moved dot: hit after %.1f s at %s (second spot %s)" % [t, hits[0] if not hits.is_empty() else "nothing", second])
	_check("missile follows the moved dot (within 5 m)", not hits.is_empty() and (hits[0] as Vector3).distance_to(second) < 5.0)

	# a target 80 deg off the nose: it turns and still hits
	hits.clear()
	h.missiles._cooldown = 0.0
	var side := Vector3(-900, 0, -160)
	_look_at(s, side)
	s.update()
	h.missiles.fire()
	t = _fly_missile(h, hits, 20.0)
	_check("hits a target 80 deg off the nose (within 5 m)", not hits.is_empty() and (hits[0] as Vector3).distance_to(side) < 5.0)

	# leaving the sight mid-flight: it carries on to the last dot
	hits.clear()
	h.missiles._cooldown = 0.0
	var last := Vector3(0, 0, -1300)
	_look_at(s, last)
	s.update()
	h.missiles.fire()
	t = _fly_missile(h, hits, 20.0, func(tt: float) -> void:
		if tt > 1.0 and s.active:
			s.leave())
	_check("after leaving the sight it still hits the last dot (within 5 m)", not hits.is_empty() and (hits[0] as Vector3).distance_to(last) < 5.0)

	# the AI pilot: SIGHT at 60 kt, it stops, hovers and turns to face where the sight looks
	var h2 := Helicopter.new()
	h2.def = AircraftDef.by_id("gazelle")
	h2.spawn = Vector3(0, 40, 0)
	root.add_child(h2)
	var tc := TouchControls.new()
	root.add_child(tc)
	h2.attach_controls(tc)
	h2.fm.ground_height = flat
	h2.fm.reset(Vector3(0, 40, 0))
	h2.fm.engine_on = true
	h2.fm.rpm = 1.0
	h2.fm.on_ground = false
	h2.fm.collective = 0.5
	h2.fm._thrust_frac = 0.5
	h2.fm.vel = Vector3(0, 0, -31)
	h2.global_transform = Transform3D(h2.fm.basis, h2.fm.pos)
	h2.sight.ground_height = flat
	h2.set_sight(true)
	tc.gunner_mode = true            # GunControls does this in the game
	var turn_to := h2.sight.heli_heading() + deg_to_rad(70.0)
	for i in 60 * 45:
		if i == 60 * 15:
			# a spot 70 deg left, 1.5 km out (the sight locks on it while the pilot turns)
			h2.sight.look_at_point(h2.fm.pos + Vector3(-sin(turn_to), 0, -cos(turn_to)) * 1500.0 - Vector3(0, h2.fm.pos.y, 0))
		h2._physics_process(1.0 / 60.0)
	turn_to = h2.sight.yaw
	var hdg_err := rad_to_deg(wrapf(turn_to - h2.sight.heli_heading(), -PI, PI))
	print("pilot: engaged %s, speed %.1f m/s, height %.1f m, heading off the sight %.1f deg" % [h2.hover.engaged, h2.fm.vel.length(), h2.fm.pos.y, hdg_err])
	_check("the AI pilot hovers in the sight", h2.hover.engaged and not h2.fm.crashed)
	_check("it stopped from 60 kt", h2.fm.vel.length() < 1.5)
	_check("it turned the nose to the sight (within 6 deg)", absf(hdg_err) < 6.0)
	_check("in the sight the flight controls are off", tc.sight_mode and tc.cyclic_input() == Vector2.ZERO)
	# stand-off: a dot 200 m away makes it back off to ~600 m
	var near_pt := h2.fm.pos + (-h2.global_transform.basis.z) * 200.0
	near_pt.y = 0.0
	# make it a vehicle so the pilot keeps the full 600 m
	vehicles.clear()
	vehicles.append(_box(near_pt))
	h2.sight.ray = s.ray
	_look_at(h2.sight, near_pt + Vector3(0, 1.2, 0))
	for i in 60 * 60:
		h2._physics_process(1.0 / 60.0)
	_check("the view stayed locked on the spot while backing off", h2.sight.on_vehicle and h2.sight.point.distance_to(near_pt) < 4.0)
	var flat_d := Vector2(h2.fm.pos.x - near_pt.x, h2.fm.pos.z - near_pt.z).length()
	print("stand-off: %.0f m from the dot" % flat_d)
	_check("it backs off from a close dot to about 600 m", flat_d > 520.0 and flat_d < 680.0)
	h2.set_sight(false)
	_check("SIGHT again goes back to the pilot", not tc.sight_mode and not h2.sight.active and h2.hover.face_yaw == INF)
	print("gunner sight test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
