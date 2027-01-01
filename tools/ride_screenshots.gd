extends SceneTree
## Pictures of riding in ground vehicles, every seat: xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3
## --path . --resolution 1600x720 --script res://tools/ride_screenshots.gd -- <folder> [walk | <kind> ...]

var out := "/tmp/ride"
var want: Array = []
var w: Node3D
var md: MarineDirector
var battle: Battlefield


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		out = args[0]
		want = Array(args).slice(1)
	DirAccess.make_dir_recursive_absolute(out)
	Engine.max_physics_steps_per_frame = 30
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false
	GameSettings.aircraft_id = "uh60"
	GameSettings.wingmen = 0
	w = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	for i in 6:
		await process_frame
	md = w.get_node("Marine")
	battle = w.get_node("Battlefield")
	md.controls.action.emit("walk")
	await _frames(30)
	if want.is_empty() or "walk" in want:
		await _shot("walk_aircraft")
		for v in battle.motor_pool.vehicles:
			if v.kind == "m2":
				md.marine.pos = v.pos + v.right() * 2.8 + v.forward() * 2.0
				md.cam.yaw = v.heading + 1.1
		await _frames(20)
		await _shot("walk_get_in")
		md.ui._press("radio")
		await _frames(3)
		await _shot("walk_radio")
		md.ui._press("radio")
	var at := Vector3(-60, 0, -40)
	for kind: String in want if not want.is_empty() else ["m2", "m113", "bmp2", "btr70", "brdm2", "t80bv", "m35", "ural", "humvee", "bm21", "m49", "tow", "d30", "m167"]:
		if not VehicleBrain.KINDS.has(kind):
			continue
		at.y = battle.ground_y(at)
		var v := VehicleBrain.new(battle.motor_pool.vehicles.size(), SoldierBrain.FRIENDLY, kind, at, 0.7)
		battle.motor_pool._add(v)
		md.marine.pos = at + v.right() * 3.0
		await _frames(3)
		md.ride.enter(v)
		for post: String in RideSpots.posts(v):
			while md.ride.post != post:
				md.ride.next_post()
			await _frames(25)
			await _shot("%s_%s" % [kind, post])
			md.ride.toggle_view()
			if post == "rider":
				md.ride.squad_mount()
				md.ride.look_yaw += 1.2
				md.ride.look_pitch = -0.25
			await _frames(5)
			await _shot("%s_%s_out" % [kind, post])
			md.ride.toggle_view()
		md.ride.leave()
		battle.motor_pool.put_away(v)
	quit()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(shot: String) -> void:
	await RenderingServer.frame_post_draw
	root.get_viewport().get_texture().get_image().save_jpg("%s/%s.jpg" % [out, shot], 0.85)
	print(shot)
