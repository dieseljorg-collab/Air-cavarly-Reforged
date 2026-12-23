extends SceneTree
## Screenshots of the 12 x 12 km map (writes /tmp/shots/map_*.png) and a top-down map image:
## VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a godot --path . --resolution 1600x720 --script res://tools/map_screenshots.gd
## With "gulf" among the arguments: the Gulf War map and its own views (map_gulf_*.png).
## Each view moves the camera, lets MapStreamer load what it wants (settle) and saves.
var world: Node3D
var cam: Camera3D


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.map_id = "gulf" if "gulf" in OS.get_cmdline_user_args() else ""     # not saved
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/map_%s.png" % name)
	print("saved ", name)


func _view(name: String, from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	var t0 := Time.get_ticks_msec()
	world.settle_map(from)
	print("%s: settled in %d ms, %d sections of heights made" % [name, Time.get_ticks_msec() - t0, world.terrain.ready_count()])
	for i in 6:
		await process_frame
	await _save(name)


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
	var only := Array(OS.get_cmdline_user_args())
	only.erase("gulf")
	var views := [
		["overview_north", Vector3(0, 900, 2600), Vector3(0, 0, -2500)],
		["basin_to_mountains", Vector3(-300, 260, 600), Vector3(2500, 120, -2600)],
		["nawabad", Vector3(3050, t.height(3050, -2700) + 130, -2700), Vector3(3500, t.height(3500, -3300), -3300)],
		["valley_road_north", Vector3(1700, t.height(1700, -1700) + 90, -1700), Vector3(2900, 60, -3000)],
		["sarband_river", Vector3(3800, 160, 1100), Vector3(4300, 40, 150)],
		["kandow_pass", Vector3(-1200, t.height(-1200, -2300) + 140, -2300), Vector3(-1700, t.height(-1700, -3400), -3400)],
		["chinar_south", Vector3(2000, 300, 3800), Vector3(2600, 40, 3000)],
		["edge_mountains", Vector3(-3600, 420, 1800), Vector3(-5800, 300, 4200)],
		["ground_qalat", Vector3(1000, t.height(1000, -200) + 1.7, -200), Vector3(1150, t.height(1150, -420) + 3.0, -420)],
		["ground_river", Vector3(600, t.height(600, 520) + 1.7, 520), Vector3(1100, t.height(1100, 760) + 2.0, 760)],
	]
	if t.desert:
		views = [
			["gulf_overview", Vector3(-1200, 900, 3600), Vector3(2300, 0, -700)],
			["gulf_base", Vector3(-260, 70, 330), Vector3(300, 5, -400)],
			["gulf_burgan", Vector3(1500, 130, 1100), Vector3(2700, 60, 2500)],
			["gulf_burgan_low", Vector3(2130, t.height(2130, 2200) + 9, 2200), Vector3(2050, 25, 1500)],
			["gulf_kuwait_city", Vector3(3900, 120, 330), Vector3(4450, 20, -400)],
			["gulf_kuwait_towers", Vector3(4290, 45, -540), Vector3(4480, 50, -735)],
			["gulf_city_street", Vector3(4337, t.height(4337, 60) + 2.4, 60), Vector3(4352, t.height(4350, -100) + 8, -120)],
			["gulf_jahra", Vector3(1750, 150, -1500), Vector3(2300, 10, -2100)],
			["gulf_highway", Vector3(2080, 60, -2480), Vector3(1500, 25, -3200)],
			["gulf_highway_low", Vector3(1690, t.height(1690, -2960) + 6, -2960), Vector3(1450, t.height(1450, -3280) + 4, -3280)],
			["gulf_mutla", Vector3(700, 70, -2500), Vector3(1330, 60, -3420)],
			["gulf_airbase", Vector3(-1850, 110, -2250), Vector3(-2500, 10, -2560)],
			["gulf_fort", Vector3(-1250, 150, 3750), Vector3(-1500, 5, 3450)],
			["gulf_berm", Vector3(-450, 60, 4950), Vector3(-1700, 5, 4150)],
			["gulf_dunes", Vector3(-3300, 75, 5300), Vector3(-2300, 10, 4500)],
			["gulf_battery", Vector3(-450, 90, -1180), Vector3(-660, 5, -1400)],
			["gulf_pump", Vector3(2338, t.height(2338, 2312) + 5, 2312), Vector3(2310, t.height(2310, 2290) + 4, 2290)],
			["gulf_centre", Vector3(2480, 40, 2460), Vector3(2550, 6, 2395)],
			["gulf_tanks", Vector3(3930, 60, 2950), Vector3(4070, 8, 2850)],
			["gulf_farm", Vector3(900, 60, -150), Vector3(1200, 5, -420)],
			["gulf_wafra_ground", Vector3(1330, t.height(1330, 4150) + 2.0, 4150), Vector3(1500, t.height(1500, 4350) + 4, 4350)],
		]
	if t.desert:
		for v: VehicleBrain in (world.get_node("Battlefield") as Battlefield).motor_pool.vehicles:
			if v.kind in ["t72", "scud", "humvee"]:
				var eye := v.pos + v.forward() * 13.0 + v.right() * 11.0
				views.append(["gulf_%s_%d" % [v.kind, v.id], Vector3(eye.x, t.height(eye.x, eye.z) + 3.5, eye.z), v.pos + Vector3(0, 1.2, 0)])
				print("vehicle view ", views[-1][0])
	for v in views:
		if only.is_empty() or v[0] in only:
			await _view(v[0], v[1], v[2])
	if only.is_empty() or "topdown" in only:
		_topdown(t)
	quit()


## A 1024 px map of the whole province: shaded relief, river, roads, villages, outposts, LZs.
func _topdown(t: Terrain) -> void:
	t.build()
	var px := 1024
	var m := t.size / px
	var img := Image.create(px, px, false, Image.FORMAT_RGB8)
	var sun := Vector3(-1, 1.2, -1).normalized()
	for j in px:
		for i in px:
			var x := t.origin.x + (i + 0.5) * m
			var z := t.origin.y + (j + 0.5) * m
			var h := t.height(x, z)
			var nrm := t.normal(x, z)
			var shade := clampf(nrm.dot(sun) * 1.1, 0.35, 1.15)
			var c := Color(0.36, 0.45, 0.24).lerp(Color(0.66, 0.6, 0.45), smoothstep(40.0, 260.0, h))
			c = c.lerp(Color(0.85, 0.85, 0.86), smoothstep(380.0, 520.0, h))
			if t.desert:
				c = world.get_node("Terrain")._desert_color(x, z, h, nrm.y, PackedInt32Array())
			c = c * shade
			if h < Terrain.WATER_LEVEL:
				c = Color(0.22, 0.38, 0.55)
			img.set_pixel(i, j, c)
	for road: PackedVector2Array in t.roads:
		for p in road:
			var q := Vector2i(int((p.x - t.origin.x) / m), int((p.y - t.origin.y) / m))
			img.fill_rect(Rect2i(q.x - 1, q.y - 1, 2, 2), Color(0.93, 0.86, 0.62))
	var mark := func(p: Vector2, r: int, col: Color) -> void:
		var q := Vector2i(int((p.x - t.origin.x) / m), int((p.y - t.origin.y) / m))
		img.fill_rect(Rect2i(q.x - r, q.y - r, r * 2 + 1, r * 2 + 1), col)
	# the FOB's enemy-free zone
	for k in 720:
		var p := MapLayout.FOB + Vector2.from_angle(TAU * k / 720.0) * MapLayout.SAFE_RADIUS
		mark.call(p, 0, Color(0.3, 0.6, 1.0))
	for s in MapLayout.SITES:
		mark.call(s["center"], 5 if s["kind"] == "village" else 4, Color(0.85, 0.15, 0.1) if s["kind"] == "village" else Color(0.95, 0.5, 0.1))
	for lz in MapLayout.LANDING_ZONES:
		mark.call(lz["center"], 3, Color(0.2, 0.9, 0.3))
	mark.call(MapLayout.FOB, 6, Color(0.2, 0.45, 1.0))
	img.save_png("/tmp/shots/map_%stopdown.png" % ("gulf_" if t.desert else ""))
	print("saved topdown")
