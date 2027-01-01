extends SceneTree
## The player as a paratrooper, as he sees it:
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/para_player_shots.gd -- [outside]
## Pictures go to /tmp/shots/pp_*.jpg.

const DT := 1.0 / 30.0
var world: Node3D
var heli: Helicopter
var battle: Battlefield
var md: MarineDirector
var tag := ""


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false          # neither is saved
	GameSettings.aircraft_id = "uh60"
	MissionDirector.selected = ""
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_run.call_deferred()


func _go(seconds: float, until := func() -> bool: return false) -> void:
	var air := world.get_node("Airlift") as Airlift
	var t := 0.0
	while t < seconds and not until.call():
		battle._physics_process(DT)
		air.step(DT)
		if is_instance_valid(md.para.drop):
			md.para.drop.step(DT)
			md.para.flight.heli._animate(DT)
		md.step(DT)
		battle._process(DT)
		if md.cam:
			md.cam._process(DT)
		t += DT


func _snap(id: String, look := Vector2.INF) -> void:
	var pp := md.para
	if look != Vector2.INF:
		pp._rel = look
	_still()
	await process_frame
	world.settle_map(md.cam.global_position)
	for i in 4:
		_still()
		await process_frame
	await RenderingServer.frame_post_draw
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	root.get_texture().get_image().save_jpg("/tmp/shots/pp_%s%s.jpg" % [tag, id], 0.9)
	print(id, "  ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME), " draws")


func _still() -> void:
	battle._process(0.001)
	if is_instance_valid(md.para.drop):
		md.para.drop._process(0.001)
	md.cam._process(0.0)
	if md.ui:
		md.ui._process(0.0)


func _run() -> void:
	for i in 3:
		await process_frame
	paused = true
	world.get_node("BlackHawk").controls.process_mode = Node.PROCESS_MODE_ALWAYS
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	md = world.get_node("Marine")
	for i in 30:
		heli._physics_process(DT)
	heli.controls.action.emit("jump")
	var pp := md.para
	var m := md.marine
	if "outside" in OS.get_cmdline_user_args():
		pp.outside = true
		tag = "out_"
	_go(6.0)
	await _snap("sit", Vector2(0.9, -0.1))
	_go(60.0, func() -> bool: return m.jump.stage == ParaJump.UP and m.jump.t > m.jump.wait + 0.7)
	await _snap("up")
	_go(40.0, func() -> bool: return pp.drop.phase == "ready")
	_go(1.5)
	await _snap("door", Vector2(0.0, -0.25))
	await _snap("door_down", Vector2(0.3, -1.0))
	_go(60.0, func() -> bool: return pp.drop.phase == "go")
	_go(0.6)
	pp._touches[0] = "jump"
	_go(3.0, func() -> bool: return m.jump.in_air())
	pp._touches.clear()
	_go(0.35)
	await _snap("fall")
	_go(6.0, func() -> bool: return m.jump.fall.stage == ParachuteFall.OPEN)
	_go(2.0)
	await _snap("canopy_up", Vector2(0.0, 1.1))
	await _snap("hang", Vector2(0.0, -0.25))
	await _snap("hang_down", Vector2(0.0, -1.25))
	_go(40.0, func() -> bool: return pp.height() < 15.0)
	await _snap("low", Vector2(0.0, -0.35))
	_go(5.0, func() -> bool: return m.jump.stage == ParaJump.ROLL)
	_go(0.6)
	await _snap("roll")
	_go(3.0, func() -> bool: return m.jump.stage == ParaJump.GET_UP)
	_go(1.4)
	await _snap("get_up")
	_go(5.0, func() -> bool: return not md.jumping())
	_go(0.5)
	await _snap("foot")
	quit()
