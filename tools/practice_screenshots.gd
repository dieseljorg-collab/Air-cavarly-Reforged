extends SceneTree
## Pictures of the practice enemies: xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path .
## --resolution 1600x720 --fixed-fps 60 --script res://tools/practice_screenshots.gd -- <folder> [title | panel | armour | flak | infantry |
## convoy | gunships | fighters | bombers | duel ...]

var out := "/tmp/practice"
var w: Node3D
var heli: Helicopter
var practice: PracticeDirector
var cam: Camera3D


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	var want := Array(args).slice(1)
	DirAccess.make_dir_recursive_absolute(out)
	Engine.max_physics_steps_per_frame = 30
	GameSettings.ensure_loaded()
	GameSettings.file = "user://practice_shots.cfg"
	GameSettings.practice = ["gunships", "armour"]
	GameSettings.aircraft_id = "uh60"
	GameSettings.wingmen = 0
	if "title" in want:
		var t: Node = load("res://scenes/title.tscn").instantiate()
		root.add_child(t)
		current_scene = t
		await _frames(20)
		await _shot("title")
		var ui: Node = t.find_children("*", "TitleScreen", true, false)[0] if not t is TitleScreen else t
		ui._on_pressed("enemies")
		await _frames(5)
		await _shot("title_panel")
		t.queue_free()
		await _frames(3)
	want.erase("title")
	if want.is_empty():
		quit()
		return
	GameSettings.practice = []
	w = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	await _frames(8)
	heli = w.get_node("BlackHawk")
	practice = w.get_node("Practice")
	for id: String in want:
		await _one(id)
		practice.stop(true)
		await _frames(3)
	quit()


func _one(id: String) -> void:
	if id == "panel":
		practice.start(["duel"])
		await _frames(3)
		practice.open_panel()
		await _frames(5)
		await _shot("panel")
		practice.close_panel()
		return
	if id == "duel":
		practice.start([id])
		_draw(false)
		await _frames(2000)
		await _shot("duel")
		return
	var at := Vector3(2200, CombatMath.ground_y(2200, -1200) + 120.0, -1200)
	if id in ["fighters", "bombers", "gunships"]:
		_hang(at, at + Vector3(1000, 0, 0))
		practice.start([id])
		var g: PracticeDirector.Group = practice.groups[id]
		_draw(false)
		for i in 7200:
			_hang(at, g.air.live()[0].global_position if g.air and not g.air.live().is_empty() else at + Vector3(1000, 0, 0))
			await physics_frame
			if g.air and not g.air.live().is_empty() and (g.air.live()[0] as Helicopter).global_position.distance_to(at) < 420.0:
				break
		await _shot(id)
		if g.air and not g.air.live().is_empty():
			await _look((g.air.live()[0] as Helicopter).global_position + Vector3(18, 6, 18), g.air.live()[0].global_position, id + "_near")
		return
	practice.start([id])
	var g: PracticeDirector.Group = practice.groups[id]
	var p := g.place
	w.settle_map(p)
	var from := p + (Vector3(-p.x, 0, -p.z).normalized() * 300.0) + Vector3(0, 90, 0)
	for i in 60:
		_hang(from, p)
		await physics_frame
	await _shot(id)
	p = g.place
	await _look(p + Vector3(-p.x, 0, -p.z).normalized().rotated(Vector3.UP, 0.5) * 45.0 + Vector3(0, 16, 0), p, id + "_near")


func _hang(at: Vector3, look: Vector3) -> void:
	var d := look - at
	heli.fm.engine_on = true
	heli.fm.on_ground = false
	heli.fm.rpm = 1.0
	heli.fm.pos = at
	heli.fm.vel = Vector3.ZERO
	heli.fm.ang_vel = Vector3.ZERO
	heli.fm.basis = Basis(Vector3.UP, atan2(-d.x, -d.z))
	heli.damage.reset()


func _look(from: Vector3, to: Vector3, name_: String) -> void:
	if cam == null:
		cam = Camera3D.new()
		cam.far = 20000.0
		w.add_child(cam)
	var before := root.get_camera_3d()
	cam.look_at_from_position(from, to)
	cam.make_current()
	await process_frame
	cam.look_at_from_position(from, to)
	cam.make_current()
	await _shot(name_)
	if before:
		before.make_current()


## Nothing is drawn while it waits: far quicker without a graphics card. Needs --fixed-fps; take it out if the game gets
## GPU particles.
func _draw(yes: bool) -> void:
	RenderingServer.render_loop_enabled = yes


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(name_: String) -> void:
	_draw(true)
	await _frames(5)
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name_ + ".png"))
	print("shot ", name_)
