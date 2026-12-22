extends SceneTree
## The gunner's sight picture on his cockpit screen (SightDisplay):
##   godot --headless --path . --script res://tests/sight_display_test.gd
## Apache, Viper and Mi-35 have one, the Gazelle keeps its full-screen periscope; the screen
## shows only while the station is in use; DISPLAY puts the eye square in front of the screen;
## the Apache's radar finds an enemy truck ahead and NEXT swings the sight onto it.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _heli(id: String) -> Helicopter:
	var flat := func(_p: Vector3) -> float: return 0.0
	var h := Helicopter.new()
	h.def = AircraftDef.by_id(id)
	h.spawn = Vector3(0, 60, 0)
	root.add_child(h)
	var tc := TouchControls.new()
	root.add_child(tc)
	h.attach_controls(tc)
	h.fm.ground_height = flat
	h.fm.reset(Vector3(0, 60, 0))
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	if h.sight:
		h.sight.ground_height = flat
		h.sight.ray = func(_a: Vector3, _b: Vector3) -> Array: return [Vector3.INF, 0, null]
	return h


func _run() -> void:
	for id in ["ah64", "ah1z", "mi35"]:
		_check(id + " has a gunner's sight screen", not AircraftDef.by_id(id).sight_display.is_empty())
	_check("gazelle keeps the full-screen sight", AircraftDef.by_id("gazelle").sight_display.is_empty())
	_check("only the Apache has the radar", AircraftDef.by_id("ah64").sight_radar and not AircraftDef.by_id("ah1z").sight_radar)

	var h := _heli("ah64")
	var sd := h.sight_display
	_check("display made", sd != null and sd.screen != null and sd.screen.get_parent() == h.model)
	_check("screen hidden while the pilot flies", not sd.screen.visible)
	h.set_sight(true)
	_check("screen on in the gunner station", sd.screen.visible and sd.viewport.render_target_update_mode == SubViewport.UPDATE_ALWAYS)
	_check("TADS fields of view W M N Z", h.sight.zoom_names == ["W", "M", "N", "Z"] and is_equal_approx(h.sight.fov(), 50.0))

	# DISPLAY: the eye in front of the screen, looking straight at it
	var m := h.model.global_transform
	var c := m * sd.center
	var n := (m.basis * sd.normal).normalized()
	var close := sd.view_pose(1.0, 60.0, 1.0)
	var look := -close.basis.z
	_check("DISPLAY looks square onto the screen", look.dot(-n) > 0.999)
	_check("DISPLAY eye sits in front of the screen", (close.origin - c).dot(n) > 0.05 and close.origin.distance_to(c) < 0.4)
	var seat := sd.view_pose(0.0, 60.0, 16.0 / 9.0)
	_check("in the seat the eye is the gunner's", seat.origin.distance_to(m * sd.eye) < 0.01)
	var to_c := (c - seat.origin).normalized()
	_check("in the seat the screen is in view", (-seat.basis.z).angle_to(to_c) < deg_to_rad(28.0))

	# radar: an enemy truck 2 km ahead, one behind (out of the scan), an aircraft behind (seen)
	var ahead := h.global_transform * Vector3(0, -60, -2000)
	var behind := h.global_transform * Vector3(0, -60, 2000)
	var truck := VehicleBrain.new(1, SoldierBrain.ENEMY, "technical", ahead, 0.0)
	var truck2 := VehicleBrain.new(2, SoldierBrain.ENEMY, "technical", behind, 0.0)
	sd.contact_source = func(_from: Vector3, _r: float) -> Array:
		return [{"pos": truck.pos, "air": false, "node": truck}, {"pos": truck2.pos, "air": false, "node": truck2},
			{"pos": behind + Vector3(0, 100, 0), "air": true, "node": null}]
	sd._sweep()
	_check("radar: truck ahead and aircraft seen, truck behind not", sd.contacts.size() == 2)
	_check("NEXT finds a target", sd.next_target())
	h.sight.update()
	var aim := -h.sight.eye_transform().basis.z
	var tp: Vector3 = sd.contacts[sd.selected]["pos"]
	var want := (tp + Vector3(0, 1, 0) - h.global_transform * h.sight.eye).normalized()
	_check("NEXT swings the sight onto it", aim.angle_to(want) < deg_to_rad(1.0))

	h.set_sight(false)
	_check("screen off again when the pilot flies", not sd.screen.visible)

	var g := _heli("gazelle")
	_check("gazelle has no sight screen", g.sight != null and g.sight_display == null)

	print("sight display test: ", "all passed" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
