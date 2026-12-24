extends SceneTree
## The gunner's sight picture on his cockpit screen (SightDisplay):
##   godot --headless --path . --script res://tests/sight_display_test.gd
## Apache, Viper, Mi-35 and Gazelle have one; the screen
## shows only while the station is in use (also at the nose gun beside it); DISPLAY puts the eye square in front of the screen;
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


## The part of the model standing in front of the sight picture, "" when it is clear.
func _covers(d: AircraftDef) -> String:
	var m: Node3D = (load(d.model_path) as PackedScene).instantiate()
	root.add_child(m)
	var c: Vector3 = d.sight_display["center"]
	var n := (d.sight_display["normal"] as Vector3).normalized()
	var u: Vector3 = d.sight_display["up"]
	var r := u.cross(n)
	var out := ""
	for mi: MeshInstance3D in m.find_children("*", "MeshInstance3D", true, false):
		var inv := (m.global_transform.affine_inverse() * mi.global_transform).affine_inverse()
		for at: Vector2 in [Vector2(0.0, 0.0), Vector2(0.03, 0.03), Vector2(-0.04, 0.02), Vector2(0.03, -0.04)]:
			var on := c + r * at.x + u * at.y
			var tm := mi.mesh.generate_triangle_mesh()
			var hit := tm.intersect_segment(inv * (on + n * 0.10), inv * (on + n * 0.0025)) if tm else {}
			if not hit.is_empty():
				out = mi.name
	m.free()
	return out


func _run() -> void:
	for id in ["ah64", "ah1z", "mi35", "gazelle", "gazelle_dg"]:
		_check(id + " has a gunner's sight screen", not AircraftDef.by_id(id).sight_display.is_empty())
	_check("no radar on the A model Apache", not AircraftDef.by_id("ah64").sight_radar and not AircraftDef.by_id("ah1z").sight_radar)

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

	# nothing of the cockpit stands in front of the picture (the Hind's own screen glass once did)
	for id in ["ah64", "ah1z", "mi35", "gazelle"]:
		var d := AircraftDef.by_id(id)
		if d.available():
			var over := _covers(d)
			_check("%s: the picture lies on the screen's glass%s" % [id, "" if over == "" else ", covered by " + over], over == "")

	# the Hind's nose gun: the picture beside it follows the gun
	var hind := _heli("mi35")
	hind.guns.set_station(hind.def.sight_gun)
	hind._sight_pilot()
	_check("nose gun: the camera picture is on", hind.sight_display.screen.visible and not hind.sight.active)
	hind.guns.aim(Vector2(-220, 60))
	hind.guns.update(0.5, Vector3.ZERO)
	hind._sight_pilot()
	var off := (-hind.sight.eye_transform().basis.z).angle_to(hind.sight_gun.barrel_dir())
	_check("it looks where the gun points (%.1f deg off)" % rad_to_deg(off), off < deg_to_rad(2.0))
	hind.guns.set_station("")
	hind._sight_pilot()
	_check("off when he leaves the gun", not hind.sight_display.screen.visible)

	print("sight display test: ", "all passed" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
