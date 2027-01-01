extends SceneTree
## Bugs found in the 2026-12-23 pass, kept from coming back:
##   godot --headless --path . --script res://tests/regressions_test.gd
## 1. DROP, then lifting off before the doors are open: nobody jumps out in the air.
## 2. A crew that spots a missile by eye calls it and throws flares with an AI pilot too.
## 3. An enemy aircraft due back while a wreck is on its pad waits for it instead of never coming.
## 4. The hoist is in again after a change of aircraft; ropes reach the ground where it is not at 0.
## 5. A finger lifted while the game is paused doesn't leave a pedal or a trigger held.
## 6. A hidden door gunner freed by a change of aircraft doesn't stop the Marine's camera.
## Second pass, 2027-01-01:
## 7. Every door gun starts pointing out of its door (the Venom's pointed at the nose).
## 8. A replay never shows the old aircraft's flight on a new one; crew wounds of an aircraft with guns on one without.
## 9. A torn-off part still finds the ground after its aircraft is gone.
## 10. The title screen shows aircraft without a rotor too, wheels up.
## 11. "DO IT" after the last step of a cockpit's checklist.

const DT := 1.0 / 60.0

var fails := 0


func _initialize() -> void:
	GameSettings.file = "user://regressions_test_settings.cfg"
	GameSettings.set_aircraft("uh60")
	GameSettings.wingmen = 1
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _main() -> void:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 30:
		await physics_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")

	# 1. the squad stays in
	var aboard := battle.aboard()
	heli.set_cabin_doors(false)
	for i in 180:
		await physics_frame
	battle.request_drop()
	_check("DROP on the pad: waiting for the doors", battle.local_squad().drop_pending)
	for i in 240:
		_hover(heli, 60.0)
		await physics_frame
	_check("lifted off first: the squad stays aboard (%d of %d)" % [battle.aboard(), aboard],
		battle.aboard() == aboard and not battle.local_squad().drop_pending)

	# 4a. ropes down to the ground (a spot well above or below sea level)
	var spot := heli.fm.pos
	for r in 40:
		var q := Vector3(600.0 + 60.0 * r, 0, 900.0)
		if absf(battle.ground_y(q)) > 15.0:
			spot = Vector3(q.x, battle.ground_y(q), q.z)
			break
	heli.global_position = spot + Vector3(0, 12, 0)
	var ropes: Array = []
	battle._draw_ropes(ropes, heli, true)
	var foot: Vector3 = (ropes[0] as Node3D).global_transform * Vector3(0, -0.5, 0)
	_check("the rope ends on the ground at %.0f m (%.2f m off)" % [spot.y, foot.y - battle.ground_y(foot)],
		absf(foot.y - battle.ground_y(foot)) < 0.3)
	for r: Node in ropes:
		r.queue_free()

	# 2. the wingman's crew: no missile warner, they saw the smoke
	var wing: Wingmen = world.get_node("Wingmen")
	var w: Helicopter = wing.wingmen[0].heli
	w.def.missile_warner = false
	w._launch_call = {}
	for i in 40:
		w.missile_launched(w.global_position + Vector3(300, -50, 0))
		if not w._launch_call.is_empty():
			break
	for i in 120:
		w._physics_process(DT)
	_check("the wingman's crew call the missile and get the flares ready", w._launch_call.is_empty() and w.flares._auto_armed)

	# 3. a replacement for a capital whose pad has a wreck on it
	var air: EnemyAirWing = null
	for n in world.find_children("*", "", true, false):
		if n is EnemyAirWing:
			air = n
	var cap: Dictionary = air.crews[0].capital
	var wreck := Helicopter.new()
	world.add_child(wreck)
	wreck.global_position = air._pad_point(cap, 0)
	air.wrecks.append([wreck, Time.get_ticks_msec() / 1000.0 + 1e6])
	air._respawn = [[cap, 0, 0.01]]
	var before := air.crews.size()
	air._physics_process(DT)
	_check("pad blocked by a wreck: the replacement waits", air._respawn.size() == 1 and air.crews.size() == before)
	air.wrecks.pop_back()
	wreck.queue_free()
	air._respawn[0][2] = 0.01
	air._physics_process(DT)
	_check("pad clear: it comes", air._respawn.is_empty() and air.crews.size() == before + 1)

	# 5. pedals and rockets held, the pause menu, fingers off, and on
	var c := heli.controls
	c.rockets_fitted = true
	c._touch_down(1, c._pedal_center() + Vector2(c._pedal_half() * 0.9, 0))
	c._touch_down(2, c.rocket_center())
	_check("pedal and ROCKETS held (%.1f)" % c.pedals, c.pedals > 0.5 and c.rocket_trigger)
	paused = true
	await process_frame
	paused = false
	await process_frame
	_check("after a pause: let go", c.pedals == 0.0 and not c.rocket_trigger and c._pedal_touch == -1 and c._rocket_touch == -1)

	# 4b. hoist
	heli.hoist_target = 1.0
	(world.get_node("FobService") as FobService).swap_to.call("ah6")
	_check("the hoist is in after a change of aircraft", heli.hoist_target == 0.0)

	# 6. the Marine's camera hides the gunner next to it; the hangar then frees him
	var cam := MarineCamera.new()
	var gone := Node3D.new()
	cam._hidden_mates[gone] = true
	gone.free()
	cam._hide_neighbours(false)
	_check("the Marine's camera forgets a freed gunner", cam._hidden_mates.is_empty())
	cam.free()

	# 7. door guns
	for id in ["uh60", "uh1b", "uh1y", "ch47", "mi8", "mi17", "gazelle_dg"]:
		var a := Helicopter.new()
		a.def = AircraftDef.by_id(id)
		root.add_child(a)
		await process_frame
		for side: String in a.guns.guns:
			var d: Vector3 = a.global_transform.basis.inverse() * (a.guns.guns[side] as DoorGunner).barrel_dir()
			_check("%s: gun %s points out of the door" % [id, side], d.x * (1.0 if side == "R" else -1.0) > 0.9)
		a.queue_free()

	# 8. replay and crew bits
	var rep: ReplayDirector = get_nodes_in_group("replay")[0]
	for i in 60:
		await physics_frame
	_check("something recorded (%.1f s)" % rep.recorder.duration(), rep.recorder.duration() > 0.5)
	(world.get_node("FobService") as FobService).swap_to.call("gazelle")
	_check("the recording starts again with another aircraft", rep.recorder.duration() == 0.0)
	heli.remote_crew = 2 << (HeliDamageModel.CREW_SEATS.find("gunner_r") * 2)
	heli._crew_before()
	_check("a wounded gunner on an aircraft without guns", heli._crew_was == heli.remote_crew)
	heli.remote_crew = -1

	# 9. torn-off parts
	var gone_heli := Helicopter.new()
	gone_heli.def = AircraftDef.by_id("uh60")
	root.add_child(gone_heli)
	await process_frame
	var grounds := [gone_heli.fx.ground, gone_heli.fx.wreck.ground]
	gone_heli.free()
	_check("the ground is still there without the aircraft",
		grounds.all(func(g: Callable) -> bool: return g.is_valid() and g.get_object() == null or g.call(Vector3.ZERO) is float))

	# 11. checklist
	var full: FullPit = null
	for n in world.find_children("*", "", true, false):
		if n is FullPit:
			full = n
	(world.get_node("FobService") as FobService).swap_to.call("uh60")
	for i in 400:
		if full.pit:
			break
		await process_frame
	full.steps.finish()
	full.touch._do_step()
	_check("DO IT on a finished checklist does nothing", full.steps.over())

	# 10. title screen
	world.queue_free()
	await process_frame
	GameSettings.aircraft_id = "f15"
	var title: TitleBackdrop = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	for i in 5:
		await process_frame
	_check("an F-15 in the title picture, wheels up", title._anim != null and title._anim.get_value("Gear_Up") == 1.0)
	title.queue_free()

	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.file))
	print("regressions test: %s" % ("PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails else 0)


func _hover(heli: Helicopter, up: float) -> void:
	heli.fm.pos = Vector3(0, up, 0)
	heli.fm.vel = Vector3.ZERO
	heli.fm.basis = Basis.IDENTITY
	heli.fm.on_ground = false
	heli.global_transform = Transform3D(heli.fm.basis, heli.fm.pos)
