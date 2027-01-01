extends SceneTree
## Screenshots of the Germany map (writes /tmp/shots/de_*.png):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/germany_screenshots.gd -- [view names]
var world: Node3D
var cam: Camera3D


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false      # not saved
	GameSettings.weather_id = OS.get_environment("WEATHER") if OS.has_environment("WEATHER") else GameSettings.weather_id      # WEATHER=winter ...
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	for c in world.get_children():
		if c is Camera3D:
			cam = c
			c.set_process(false)
			c.set_physics_process(false)
		if c is CanvasLayer:
			c.visible = false
	var t: Terrain = world.terrain
	var a: Vector2 = GermanyLayout.strip["a"]
	var b: Vector2 = GermanyLayout.strip["b"]
	var al := GermanyLayout.alpha
	var on := func(side: String, u: float, v: float, up: float) -> Vector3:
		var p := GermanyLayout.runway_spot(side, u, v)
		return Vector3(p.x, up, p.y)
	# name, eye (x, height over the ground, z), target the same way
	var views := {
		"base": [Vector3(-330, 90, 260), Vector3(40, 0, -30)],
		"base_high": [Vector3(500, 700, 1500), Vector3(0, 0, -200)],
		"tower": [Vector3(-120, 14, -60), Vector3(-190, 10, -143)],
		"pad": [Vector3(30, 3, 40), Vector3(-60, 6, -92)],
		"fulda": [Vector3(1300, 260, 700), Vector3(2700, 0, -700)],
		"fulda_street": [Vector3(2420, 70, -700), Vector3(2650, 5, -1000)],
		"strip": [Vector3(a.x - 120, 130, a.y - 350), Vector3(lerpf(a.x, b.x, 0.4), 0, lerpf(a.y, b.y, 0.4))],
		"strip_low": [Vector3(b.x + 25, 12, b.y + 60), Vector3(lerpf(a.x, b.x, 0.7), 0, lerpf(a.y, b.y, 0.7))],
		"autobahn": [Vector3(2600, 60, -6900), Vector3(2650, 0, -7400)],
		"alpha": [Vector3(al.x - 160, 60, al.y + 140), Vector3(al.x + 60, 0, al.y - 60)],
		"fence": [Vector3(al.x + 95, 7, al.y - 60), Vector3(al.x + 160, 1, al.y + 160)],
		"fence_top": [Vector3(al.x + 100, 25, al.y - 40), Vector3(al.x + 110, 0, al.y - 5)],
		"bridge": [Vector3(3500, 60, -6200), Vector3(3150, 0, -6450)],
		"border": [Vector3(al.x + 40, 45, al.y - 250), Vector3(al.x + 150, 0, al.y + 500)],
		"geisa": [Vector3(20900, 330, -18000), Vector3(22000, 0, -18300)],
		"hunfeld": [Vector3(8300, 420, -10000), Vector3(9500, 0, -11500)],
		"kuppe": [Vector3(20900, 120, 5300), Vector3(21620, 0, 4700)],
		"village": [Vector3(17300, 60, -18900), Vector3(17600, 0, -19300)],
		"wood": [Vector3(4300, 40, -13000), Vector3(4800, 0, -13600)],
		"strip_west": [Vector3(b.x + 10, 6, b.y - 110), Vector3(b.x - 80, 0, b.y - 130)],
		"strip_top": [Vector3(b.x + 60, 160, b.y - 20), Vector3(b.x - 40, 0, b.y - 130)],
		"sign": [Vector3(4420, 1.8, -3822), Vector3(4414.6, 1.9, -3831.8)],
		"sign_far": [Vector3(3937, 1.8, -19890), Vector3(3939, 1.5, -19909)],
		"runway": [on.call("nato", -1000, 0, 25), on.call("nato", -600, 0, 0)],
		"runway_final": [on.call("nato", -1900, 0, 75), on.call("nato", -600, 0, 0)],
		"runway_start": [on.call("nato", -886, 0, 3), on.call("nato", 0, 0, 2)],
		"shelters": [on.call("nato", -520, -20, 14), on.call("nato", -640, -110, 3)],
		"airfield_west": [on.call("nato", -1150, 260, 190), on.call("nato", -250, -80, 0)],
		"soviet": [on.call("soviet", -1150, 160, 230), on.call("soviet", -300, -200, 0)],
		"soviet_final": [on.call("soviet", -2000, 0, 72), on.call("soviet", -700, 0, 0)],
		"soviet_base": [on.call("soviet", -250, -170, 28), on.call("soviet", -470, -350, 2)],
		"soviet_shelters": [on.call("soviet", -1000, -40, 8), on.call("soviet", -850, -120, 4)],
		"soviet_high": [on.call("soviet", 0, 1300, 900), on.call("soviet", 0, 0, 0)],
		"river": [Vector3(-2600, 50, -9000), Vector3(-2900, 0, -9500)],
	}
	# from a man's (and a low hover's) height on the nearest road of each kind: road_autobahn, road_track, low_track...
	for kind: Array in [["autobahn", 0, Vector2(2500, -7000)], ["primary", 2, Vector2(3000, -2500)], ["secondary", 3, Vector2(17300, -18900)],
			["tertiary", 4, Vector2(9500, -11500)], ["lane", 5, Vector2(4300, -13000)], ["street", 6, Vector2(2500, -800)], ["service", 7, Vector2(17600, -19300)],
			["track", 8, Vector2(17300, -18900)], ["rail", 10, Vector2(3000, -3000)], ["patrol", 32, al]]:
		var way := _road_near(t, kind[1], kind[2])
		if not way.is_empty():
			views["road_" + kind[0]] = [Vector3(way[0].x + way[1].y * 1.5, 1.7, way[0].y - way[1].x * 1.5), Vector3(way[0].x + way[1].x * 14.0, 0, way[0].y + way[1].y * 14.0)]
			views["low_" + kind[0]] = [Vector3(way[0].x + way[1].y * 14.0, 11.0, way[0].y - way[1].x * 14.0), Vector3(way[0].x + way[1].x * 30.0, 0, way[0].y + way[1].y * 30.0)]
	var only := OS.get_cmdline_user_args()
	for id: String in views:
		if not only.is_empty() and id not in only:
			continue
		var from: Vector3 = views[id][0]
		var to: Vector3 = views[id][1]
		from.y += t.height(from.x, from.z)
		to.y += t.height(to.x, to.z)
		cam.global_position = from
		cam.look_at(to, Vector3.UP)
		var t0 := Time.get_ticks_msec()
		world.settle_map(from)
		for c in world.get_children():
			if c is GrassField:
				c.rebuild(from)
		var ms := Time.get_ticks_msec() - t0
		for i in 3:
			await process_frame
		root.get_viewport().get_texture().get_image().save_jpg("/tmp/shots/de_%s.jpg" % id, 0.9)
		print("%s: settled in %d ms, %d draws, %d k triangles, %d trees, %d houses" % [id, ms, RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
			RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME) / 1000, world.get_node("Vegetation").tree_count, world.get_node("Towns").house_count])
	quit()


## A place on the nearest road of class `cls` to p and its direction there: [Vector2, Vector2], off bridges.
func _road_near(t: Terrain, cls: int, p: Vector2) -> Array:
	var best := INF
	var out := []
	var s := t.section_of(p.x, p.y)
	for dz in range(-2, 3):
		for dx in range(-2, 3):
			var q := s + Vector2i(dx, dz)
			if not Rect2i(0, 0, t.sections, t.sections).has_point(q):
				continue
			var o := t.section_center(q) - Vector2.ONE * 384.0
			for r: Dictionary in t.germany.section(q.x, q.y)["roads"]:
				if r["cls"] != cls or (r["bridge"] as PackedByteArray).has(1):
					continue
				var pts: PackedVector3Array = r["pts"]
				for i in range(maxi(1, r["from"]), int(r["to"]) - 1):
					var a := o + Vector2(pts[i].x, pts[i].z)
					var d := a.distance_to(p)
					if d < best:
						best = d
						out = [a, (Vector2(pts[i + 1].x, pts[i + 1].z) - Vector2(pts[i].x, pts[i].z)).normalized()]
	return out
