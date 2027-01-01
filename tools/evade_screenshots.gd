extends SceneTree
## Downed pilot on foot, in the real scene: the crash panel with BAIL OUT, the over-the-shoulder
## view with the on-foot controls, hiding while the search party walks past, the rescue coming
## in on violet smoke, and RESCUED. Writes /tmp/shots/evade_<what>.png. After `--`: an aircraft's id
## (uh60), and `short` to stop after the pictures of the empty aircraft and the sights.
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --fixed-fps 60 --script res://tools/evade_screenshots.gd
var world: Node3D
var heli: Helicopter
var controls: TouchControls
var evade: EvadeDirector
var battle: Battlefield


func _initialize() -> void:
	GameSettings.ensure_loaded()
	var args := OS.get_cmdline_user_args()
	GameSettings.aircraft_id = args[0] if args.size() > 0 else "uh60"
	GameSettings.wingmen = 0
	MissionDirector.selected = ""
	CampaignDirector.on = false
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


## Waits without drawing (run with --fixed-fps 60): quicker where there is no graphics card. _shot draws again.
func _phys(seconds: float) -> void:
	RenderingServer.render_loop_enabled = false
	for i in int(seconds * 60.0):
		await physics_frame


func _shot(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	await _wait(5)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/shots/evade_%s.png" % name)
	print("saved /tmp/shots/evade_%s.png" % name)


func _main() -> void:
	await _wait(10)
	heli = world.get_node("BlackHawk")
	controls = heli.controls
	evade = world.get_node("Evade")
	battle = world.get_node("Battlefield")
	for n in ["AirDefense", "FobService", "CSAR", "Medevac", "EnemyAir", "RadioCalls"]:
		var nd := world.get_node_or_null(n)
		if nd:
			nd.process_mode = Node.PROCESS_MODE_DISABLED
	var csar: CsarDirector = world.get_node("CSAR")
	# open ground 1.6+ km out with some trees near
	var spot := csar.pick_spot()
	var at := Vector3(spot.x, 0, spot.y)
	world.settle_map(at)
	at.y = float(heli.fm.ground_height.call(at))
	heli._reset()
	heli.fm.reset(at + Vector3(0, 7, 0), 40.0)
	heli.fm.on_ground = false
	heli.fm.vel = Vector3(1.5, -8.5, -3.0)
	heli.fm.rpm = 0.3
	await _phys(8.0)
	evade.pilot_alive = true
	evade.pilot_hurt = false
	await _phys(2.0)
	print("crash: %s, %.1f m/s, panel %s" % [heli.fm.crash_reason, heli.fm.worst_impact, controls.crash_dialog])
	await _shot("1_bail_out_panel")

	controls.action.emit("crash_bail")
	var p := evade.pilot
	await _phys(6.0)
	# from outside: the empty seats, and who is standing round it
	var out := Camera3D.new()
	out.fov = 50.0
	world.add_child(out)
	var hx := heli.global_transform
	var eye: Vector3 = hx * heli.def.cockpit_eye
	out.global_position = eye + (hx.basis * Vector3(signf(heli.def.cockpit_eye.x + 0.01) * 3.6, 1.0, -3.4))
	out.look_at(eye - Vector3(0, 0.3, 0))
	out.current = true
	await _shot("2_empty_cockpit")
	out.global_position = heli.global_position + hx.basis * Vector3(13.0, 5.5, -9.0)
	out.global_position.y = maxf(out.global_position.y, battle.ground_y(out.global_position) + 3.0)
	out.look_at(heli.global_position + Vector3(0, 0.8, 0))
	await _shot("2_everyone_out")
	out.queue_free()
	evade.cam.current = true
	print(evade.with_you_line(), " crew ", evade.crew.size())
	# first person: walk a few steps off and look back at the wreck
	evade.cam.yaw = p.facing
	evade.ui._stick = Vector2(0, 1)
	await _phys(3.0)
	evade.ui._stick = Vector2.ZERO
	var tw := heli.global_position - p.pos
	evade.cam.yaw = atan2(-tw.x, -tw.z) + 0.25
	evade.cam.pitch = -0.08
	await _phys(1.5)
	await _shot("2_first_person")
	evade.cam.toggle_view()
	await _phys(1.0)
	await _shot("2b_over_shoulder")
	evade.cam.toggle_view()
	evade.ui._press("aim")
	await _phys(1.0)
	await _shot("2c_aim")
	evade.ui._press("aim")
	evade.ui.radio_open = true
	await _shot("2d_radio")
	evade.ui.radio_open = false
	if "short" in OS.get_cmdline_user_args():
		quit()
		return

	# walk away from the wreck a little, then hide while the search party comes past
	evade.cam.yaw = p.facing
	evade.ui._stick = Vector2(0, 1)
	await _phys(4.0)
	evade.ui._stick = Vector2.ZERO
	evade.ui._crouch = true
	for i in evade.hunters.size():
		var h: SoldierBrain = evade.hunters[i]
		h.pos = p.pos + Vector3(-60.0 + 12.0 * i, 0, -110.0 + 4.0 * i)
		h.pos.y = battle.ground_y(h.pos)
		h.state = SoldierBrain.State.GUARD
		h._go(p.pos + Vector3(-60.0 + 9.0 * i, 0, 35.0), SoldierBrain.WALK)
	evade.cam.yaw = atan2(-(evade.hunters[0].pos - p.pos).x, -(evade.hunters[0].pos - p.pos).z) - 0.25
	evade.cam.pitch = 0.0
	await _phys(3.0)
	await _shot("3_hiding")

	# the rescue: clear the enemy, launch it now and pop smoke
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s.pos.distance_to(p.pos) < 1500.0:
			s._die()
	evade.launch_t = evade.time
	var t := 0.0
	while evade.rescue_state != "land" and t < 120.0:
		await _phys(1.0)
		t += 1.0
	evade.pop_smoke()
	while evade.rescue_state == "land" and evade.rescue_pilot.agl(heli.fm.ground_height) > 14.0 and t < 220.0:
		await _phys(0.5)
		t += 0.5
	var to := evade.rescue_pilot.pos - p.pos
	evade.cam.yaw = atan2(-to.x, -to.z)
	evade.cam.pitch = 0.12
	await _shot("4_rescue_smoke")
	while evade.rescue_state != "ground" and t < 260.0:
		await _phys(0.5)
		t += 0.5
	if evade.ui:
		evade.ui._crouch = false
		evade.ui._running = true
	var seen_in := false
	while evade.result == "" and t < 320.0:
		to = battle.door_point(p) - p.pos
		if p.state != SoldierBrain.State.RIDING:
			evade.cam.yaw = atan2(-to.x, -to.z)
		elif not seen_in:
			seen_in = true
			await _phys(3.0)
			await _shot("5_boarding")
		if evade.ui:
			evade.ui._stick = Vector2(0, 1)
		await _phys(0.2)
		t += 0.2
	await _phys(4.0)
	await _shot("5_rescued")
	quit()
