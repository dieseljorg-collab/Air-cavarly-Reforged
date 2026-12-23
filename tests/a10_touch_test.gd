extends SceneTree
## Fingers on the A-10's cockpit: every control can be found and worked by touch, and the whole
## cold start can be done with taps alone.
## xvfb-run godot --path . --rendering-driver opengl3 --script res://tests/a10_touch_test.gd

var sc: A10Scene
var fails := 0


func _initialize() -> void:
	_go.call_deferred()


func _check(what: String, ok: bool) -> void:
	print("  %s  %s" % ["ok  " if ok else "FAIL", what])
	if not ok: fails += 1


## Look straight at a control and settle.
func _face(id: String) -> void:
	sc.pit.pose(sc.s.sw, sc.s.val, sc.s.lit, 0.0)
	for k in 2:
		sc.show_control(id)
		sc.fov = 24.0
		sc.look.y = clampf(sc.look.y, -84.0, 60.0)
		sc._look_now = sc.look
		sc._fov_now = sc.fov
		sc._view(0.0)


func _at(id: String) -> Vector2:
	return sc.cam.unproject_position(sc.pit.grab_point(sc.touch._item(id)))


func _go() -> void:
	await process_frame
	sc = (load(A10Scene.SCENE) as PackedScene).instantiate()
	root.add_child(sc)
	await process_frame
	sc.set_process(false)
	sc.touch.set_process(false)
	sc.touch.size = sc.touch.get_viewport_rect().size
	print("Every control under a finger")
	var missed: Array[String] = []
	var n := 0
	for it: Dictionary in sc.pit.items:
		if not it.has("reach") or it["kind"] in ["lamp", "needle", "drum", "flag", "canopy"]: continue
		n += 1
		var id: String = it["id"]
		sc.touch.show_stick = it.get("on", "") == "stick" or id == "stick"
		# the throttles pulled right back to OFF lie over the TV monitor's controls, as in the real one
		for lever: String in ["thr_l", "thr_r"]: sc.s.sw[lever] = 0.5 if id.begins_with("tv_") else -0.2
		sc.pit.pose(sc.s.sw, sc.s.val, sc.s.lit, 0.0)
		_face(id)
		# the jettison button is in the middle of the RELEASE knob: that one is touched at its edge
		# (the intercom behind the throttles and the grip behind its own buttons may be covered)
		var got := sc.touch.find(_at(id) + (Vector2(0, 0.0118 * sc.touch.size.y / (2.0 * tan(deg_to_rad(sc.cam.fov) * 0.5)) / sc.pit.grab_point(it).distance_to(sc.cam.position)) if id == "release" else Vector2.ZERO))
		if got != id and not (id.begins_with("ic_") and sc.touch._item(got).has("on")) and not (id == "stick" and got in ["nws", "pickle", "trim_hat", "trigger"]): missed.append("%s->%s" % [id, got])
	_check("%d of %d found where they stand %s" % [n - missed.size(), n, ", ".join(missed)], missed.is_empty())
	sc.touch.show_stick = true

	print("Every control works from a tap")
	var stuck: Array[String] = []
	for it: Dictionary in sc.pit.items:
		if not it["kind"] in ["toggle", "rotary", "lever", "breaker", "pull", "knob", "knob_pull", "wheel", "button", "hat", "spot"] or it["id"].begins_with("eject") or it["id"] == "canopy_jett": continue
		var id: String = it["id"]
		_face(id)
		var moved := false
		for off: Vector2 in [Vector2(0, -9), Vector2(0, 9), Vector2(9, 0), Vector2(-9, 0)]:
			var was: float = sc.s.sw.get(id, 0.0)
			if not is_equal_approx(sc.touch._goal(it, _at(id) + off), was): moved = true
		if not moved: stuck.append(id)
	_check("none stuck: %s" % ", ".join(stuck), stuck.is_empty())

	print("The cold start, by touch")
	sc.reset()
	var t := 0.0
	var idle := 0.0
	var log_at := -1
	while not sc.steps.over() and t < 420.0:
		var st: Array = A10Checklist.STEPS[sc.steps.at]
		if log_at != sc.steps.at or idle > 12.0 and st[3] == "" or idle > 6.0 and st[3] == "caution":
			log_at = sc.steps.at
			idle = 0.0
			_finger(st)
		for k in 6:
			sc.s.step(A10Scene.TICK)
			sc.steps.update(sc.s)
			sc.touch._process(A10Scene.TICK)
		sc.s.events.clear()
		t += 6 * A10Scene.TICK
		idle += 6 * A10Scene.TICK
	_check("ready to taxi after %.0f s (stopped at: %s)" % [t, sc.steps.words(sc.s)], sc.steps.over())
	var cautions: Array[String] = []
	for k: String in sc.s.lit:
		if k.begins_with("C_") and sc.s.lit[k] > 0.0: cautions.append(k)
	_check("caution panel dark %s" % [cautions], cautions.is_empty())
	var t0 := Time.get_ticks_usec()
	for k in 60: sc.s.step(A10Scene.TICK)
	var t1 := Time.get_ticks_usec()
	for k in 60: sc.pit.pose(sc.s.sw, sc.s.val, sc.s.lit, A10Scene.TICK)
	var t2 := Time.get_ticks_usec()
	print("  cost of one tick (30 a second): systems %.2f ms, parts %.2f ms" % [(t1 - t0) / 60000.0, (t2 - t1) / 60000.0])
	print("A-10 touch: %s" % ("ALL OK" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)


## Touch the control of this step, the way its kind is worked, until it stands right.
func _finger(st: Array) -> void:
	var id: String = st[1]
	var it := sc.touch._item(id)
	for k in 14:
		_face(id)
		var c := _at(id)
		if it["kind"] == "knob":
			sc.touch._press(0, c)
			sc.touch._drag(0, c + Vector2((float(st[2]) - sc.s.knob(id)) * 340.0, 0), Vector2.ZERO)
			sc.touch._release(0, c)
			return
		if A10Touch._springy(it, int(st[2])):
			sc.touch._press(0, c)
			sc.touch._process(0.2)
			var t := 0.0
			while t < (5.0 if id == "to_trim" else 0.5):
				sc.s.step(A10Scene.TICK); sc.steps.update(sc.s)
				t += A10Scene.TICK
			sc.touch._release(0, c)
			return
		if is_equal_approx(sc.s.sw[id], float(st[2])): return
		var best := Vector2.ZERO
		for off: Vector2 in [Vector2(0, -8), Vector2(0, 8), Vector2(8, 0), Vector2(-8, 0)]:
			if absf(sc.touch._goal(it, c + off) - float(st[2])) < absf(sc.s.sw[id] - float(st[2])): best = off
		sc.touch._press(0, c + best)
		sc.touch._release(0, c + best)
