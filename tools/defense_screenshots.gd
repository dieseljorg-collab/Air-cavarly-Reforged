extends SceneTree
## Pictures of the Defense mode: xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path .
## --resolution 1600x720 --script res://tools/defense_screenshots.gd -- <folder> [title|map|post|ambush|attack|town|escort|bradley|end ...]

var out := "/tmp/defense"
var want: Array = []
var w: Node3D
var dd: DefenseDirector
var heli: Helicopter
var cam: Camera3D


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
	GameSettings.aircraft_id = "uh60"
	GameSettings.wingmen = 0
	if _wants("title"):
		TitleScreen.start_at_menu = true
		var t := (load(TitleScreen.SCENE) as PackedScene).instantiate()
		root.add_child(t)
		for i in 60:
			await process_frame
		await _shot("title")
		t.queue_free()
		await process_frame
	if want.size() == 1 and want[0] == "title":
		quit()
		return
	DefenseDirector.on = true
	w = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	for i in 6:
		await process_frame
	dd = w.get_node("Defense")
	heli = w.get_node("BlackHawk")
	dd._wake_t = INF                   # the men are made for the camera (_look), not for the player at the base
	if _wants("map"):
		await _shot("map_start")
	_close()
	var p: DefensePost = dd.posts[0]
	for what in ["tow", "tow"]:
		p.add_gun(what)
	p.add_gun("m102")
	p.add_gun("m2")
	p.add_men(12, p.spot(Vector2.ZERO))
	p.add_stinger()
	for s in p.men:
		s.pos = s.guard_post
		s._has_goal = false
		s.facing = s.guard_facing
	cam = Camera3D.new()
	cam.far = 9000.0
	cam.fov = 60.0
	if _wants("post"):
		await _look(p.spot(Vector2(40, -45)) + Vector3(0, 16, 0), p.spot(Vector2(0, 12)))
		await _shot("post_behind")
		await _look(p.spot(Vector2(14, 34)) + Vector3(0, 2.4, 0), p.spot(Vector2(0, 20)) + Vector3(0, 0.8, 0))
		await _shot("post_front")
	if _wants("ambush"):
		await _ambush()
	if _wants("attack"):
		dd.next_road = "north"
		dd.order("squad", p)
		for f in dd.lift.flights:
			f.pilot.reset(p.spot(Vector2(0, -330)) + Vector3(0, 60, 0), p.yaw())
			f.pilot.on_ground = false
			f.pilot.rpm = 1.0
			f.pilot.engine_on = true
			f.pilot.vel = p.toward * 40.0
		await _look(p.spot(Vector2(45, -75)) + Vector3(0, 9, 0), p.spot(Vector2(0, -30)) + Vector3(0, 5, 0))
		await _run(11.0)
		await _shot("lift")
		dd.wave = 1                    # the main attack
		dd.start_now()
		dd.time_left = 0.1
		await _run(1.0)
		await _look(DefensePost._on_ground(dd.columns[0].position()) + Vector3(20, 9, 22), dd.columns[0].position())
		await _shot("column")
		for c in dd.columns:
			if c.road == "north":
				c.head = p.along - 480.0
		await _run(26.0)
		await _look(p.spot(Vector2(30, -30)) + Vector3(0, 14, 0), p.spot(Vector2(0, 200)))
		await _shot("attack")
		await _look(p.spot(Vector2(-40, 300)) + Vector3(0, 8, 0), p.spot(Vector2(0, 230)))
		await _shot("attack_soviet")
		# as the player sees it
		_look_back()
		heli.fm.reset(p.spot(Vector2(-60, -420)), rad_to_deg(-p.yaw()))
		heli.fm.pos.y += 90.0
		heli.fm.on_ground = false
		heli.fm.engine_on = true
		heli.fm.rpm = 1.0
		heli.fm.collective = 0.6
		w.settle_map(heli.fm.pos)
		await _run(1.0)
		await _shot("hud")
		dd.open_map()
		await _run_paused()
		await _shot("map_attack")
		_close()
	if _wants("town"):
		for id in ["NUST", "RUCKERS", "MARGRETENHAUN", "DIRLOS"]:
			var t := _town(id)
			var at: Vector3 = t.hole_at(0)
			await _look(at - t.toward * 9.0 + t.across * 5.0 + Vector3(0, 3.2, 0), at + t.toward * 8.0 + Vector3(0, 0.5, 0))
			await _shot("town_%s" % id.to_lower())
	if _wants("bradley"):
		var q: DefensePost = dd.posts[1]
		dd.order("bradley", q)
		dd._road_jobs[0]["t"] = 0.1
		await _look(q.spot(Vector2(-60, -60)) + Vector3(0, 8, 0), q.center)
		while not dd._road_jobs.is_empty() and not dd._road_jobs[0].has("out"):
			await process_frame
		await _run(9.0)
		var car: VehicleBrain = dd._road_jobs[0]["v"] if not dd._road_jobs.is_empty() else q.guns[-1]
		await _look(car.pos + car.forward() * 13.0 + car.right() * 9.0 + Vector3(0, 3.5, 0), car.pos + Vector3(0, 1, 0))
		await _shot("bradley")
	if _wants("escort"):
		var t := _town("NUST")
		dd.posts[0].fall()
		dd.wave = 0
		dd.next_road = "north"
		dd.start_now()
		dd.time_left = 0.1
		await _run(1.0)
		var c := dd.columns[0]
		c.held_up = 0.0
		c.head = t.along - 500.0
		await _look(t.center + t.toward * 280.0 + t.across * 40.0 + Vector3(0, 10, 0), t.center + t.toward * 340.0)
		while not c._out and c.state in ["march", "fight"]:
			await process_frame
		await _run(26.0)
		var v: VehicleBrain = c.living()[0]
		for i in 120:                  # until the riflemen have caught up with the first tank
			if c.men.filter(func(m: SoldierBrain) -> bool: return m.on_ground() and m.pos.distance_to(v.pos) < 11.0).size() >= 3:
				break
			await _run(0.5)
		await _look(v.pos + t.across * 12.0 - t.toward * 13.0 + Vector3(0, 4.5, 0), v.pos + t.toward * 6.0 + Vector3(0, 1, 0))
		await _shot("escort_tank")
		await _look(v.pos - t.toward * 45.0 + t.across * 20.0 + Vector3(0, 13, 0), v.pos + t.toward * 20.0)
		await _shot("escort_line")
		_look_back()
		heli.fm.reset(t.center - t.toward * 260.0, rad_to_deg(atan2(t.toward.x, -t.toward.z)))
		heli.fm.pos.y = t.center.y + 70.0
		heli.fm.on_ground = false
		heli.fm.engine_on = true
		heli.fm.rpm = 1.0
		heli.fm.collective = 0.6
		w.settle_map(heli.fm.pos)
		await _run(1.0)
		await _shot("escort_hud")
		dd.open_map()
		await _run_paused()
		await _shot("map_towns")
		_close()
	if _wants("end"):
		dd._finish(true)
		await _run(5.0)
		await _run_paused()
		await _shot("end")
	quit()


## The map with what they have noticed, a team that waits, and the moment it opens fire.
func _ambush() -> void:
	var learn := dd.learning
	learn.habits.legs.clear()
	learn.habits.places.clear()
	learn._rng.seed = 3
	var goal := Vector2(dd.posts[4].center.x, dd.posts[4].center.z)
	var pts := PackedVector2Array()
	for i in 28:
		pts.append(Vector2(2600, -400).lerp(goal, i / 27.0))
	var up := PackedFloat32Array()
	up.resize(pts.size())
	up.fill(60.0)
	var n := up.duplicate()
	n.fill(4.0)
	learn.habits.legs.append({"w": 1.0, "pts": pts, "up": up, "n": n})
	learn.habits.places.append({"at": goal, "n": 2.6})
	learn._review()
	learn._review()
	_look_back()
	dd.open_map()
	await _run_paused()
	await _shot("map_known")
	_close()
	learn.send(learn.targets().filter(func(h: Dictionary) -> bool: return h["kind"] == "route")[0])
	var t: Dictionary = learn.teams[-1]
	var at: Vector3 = t["at"]
	var way := (Vector3(t["place"].x, at.y, t["place"].y) - at).normalized()
	await _look(at + way * 9.0 + way.cross(Vector3.UP) * 5.0 + Vector3(0, 2.2, 0), at + Vector3(0, 1.0, 0))
	await _run(1.0)
	await _shot("ambush_waits")
	_look_back()
	heli.fm.reset(at + way * 240.0, rad_to_deg(atan2(-way.x, way.z)))
	heli.fm.pos.y = CombatMath.ground_y(heli.fm.pos.x, heli.fm.pos.z) + 45.0
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.fm.collective = 0.6
	w.settle_map(heli.fm.pos)
	var hover := heli.fm.pos
	for i in 40:
		heli.fm.pos = hover
		heli.fm.vel = Vector3.ZERO
		await process_frame
	await _shot("ambush")


func _town(id: String) -> TownPost:
	return dd.towns.filter(func(t: TownPost) -> bool: return t.name == id)[0]


func _wants(what: String) -> bool:
	return want.is_empty() or what in want


func _close() -> void:
	paused = false
	for c in dd.layer.get_children():
		if c is DefenseMap:
			(c as DefenseMap).closed.emit()


var _hidden := {}

func _look(from: Vector3, at: Vector3) -> void:
	if not cam.is_inside_tree():
		w.add_child(cam)
	cam.current = true
	dd.layer.visible = false
	cam.global_position = from
	cam.look_at(at)
	w.settle_map(from)
	for p: DefensePost in dd.posts + dd.towns:       # nobody flies here: the men are made for the camera
		while p.center.distance_to(from) < 900.0 and not p.waiting.is_empty() and not p.lost:
			p.wake()
	for i in 4:
		await process_frame


func _look_back() -> void:
	dd.layer.visible = true
	cam.current = false
	(root.get_viewport() as Viewport).get_camera_3d()
	for c in w.get_children():
		if c is HeliCamera:
			(c as Camera3D).current = true


func _run(seconds: float) -> void:
	var t := dd.time
	while dd.time - t < seconds and not paused:
		await process_frame


func _run_paused() -> void:
	for i in 5:
		await process_frame


func _shot(title: String) -> void:
	await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_jpg("%s/%s.jpg" % [out, title], 0.9)
	print("shot ", title)
