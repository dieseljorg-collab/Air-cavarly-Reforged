extends SceneTree
## Screenshots of houses shot to pieces in a village (writes /tmp/shots/town_*.png):
## xvfb-run -a -s "-screen 0 1600x720x24" VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json godot --rendering-method mobile --path . --resolution 1600x720 --fixed-fps 60 --script res://tools/town_damage_screenshots.gd
var world: Node3D
var cam: Camera3D


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = true      # not saved
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	RenderingServer.render_loop_enabled = true
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/town_%s.png" % name)
	print("saved ", name)
	RenderingServer.render_loop_enabled = false      # quicker waits; needs --fixed-fps 60


func _look(from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)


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
	var battle: Battlefield = world.get_node("Battlefield")
	battle.set_physics_process(false)
	var dmg: TownDamage = battle.destructibles.towns
	var t: Terrain = world.terrain
	var c := Vector2(17600, -19300)         # a village near the border
	# its thickest part
	var most := 0
	var about := c
	for id in dmg._ids_in(about - Vector2.ONE * 500.0, about + Vector2.ONE * 500.0):
		var q := Vector2(dmg.info(id)["x"], dmg.info(id)["z"])
		var n := dmg._ids_in(q - Vector2.ONE * 30.0, q + Vector2.ONE * 30.0).filter(func(a: int) -> bool: return dmg.info(a)["kind"] == GermanyData.House.HOUSE).size()
		if n > most:
			most = n
			c = q
	var ids := dmg._ids_in(c - Vector2.ONE * 110.0, c + Vector2.ONE * 110.0)
	ids.sort_custom(func(a: int, b: int) -> bool:
		return Vector2(dmg.info(a)["x"], dmg.info(a)["z"]).distance_to(c) < Vector2(dmg.info(b)["x"], dmg.info(b)["z"]).distance_to(c))
	ids = ids.filter(func(a: int) -> bool: return dmg.info(a)["kind"] != GermanyData.House.SHED).slice(0, 9)
	var mid := Vector3.ZERO
	print(ids.size(), " houses")
	for id in ids:
		mid += Vector3(dmg.info(id)["x"], dmg.info(id)["y"], dmg.info(id)["z"]) / ids.size()
	var eye := mid + Vector3(-32, 24, 42)
	_look(eye, mid)
	world.settle_map(eye)
	for i in 8:
		await process_frame
	await _save("before")
	# a third hurt, a third wrecked, the rest brought down
	for i in ids.size():
		var d := dmg.info(ids[i])
		var at := Vector3(d["x"], d["y"] + 2.0, d["z"]) + Vector3(-4, 0, 5)
		dmg._set_hp(ids[i], dmg.max_hp(d) * [0.7, 0.3, -1.0][i % 3], at)
	dmg.finish_now()
	RenderingServer.render_loop_enabled = true       # the dust moves only on drawn frames
	for k in 3:
		RenderingServer.render_loop_enabled = true
		for i in 18:
			await process_frame
		await _save("fall_%d" % k)
	RenderingServer.render_loop_enabled = false
	for i in 480:
		await process_frame
	await _save("after")
	_look(mid + Vector3(0, 75, 60), mid)
	await _save("after_air")
	for k in 3:
		var d := dmg.info(ids[k])
		var to := Vector3(d["x"], d["y"] + 1.5, d["z"])
		var best := to + Vector3(9, 19, 13)
		for a in 12:                         # from where no other house is in the way
			var p := to + Vector3(17, 0, 0).rotated(Vector3.UP, a * TAU / 12.0)
			p.y = t.height(p.x, p.z) + 5.0
			if dmg.segment_hit(p, to).distance_to(to) < maxf(d["l"], d["b"]):
				best = p
		_look(best, to)
		await _save(["hurt", "wrecked", "ruin"][k])
	quit()
