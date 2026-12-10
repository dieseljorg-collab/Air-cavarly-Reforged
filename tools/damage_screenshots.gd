extends SceneTree
## Battle damage in the real scene: bullet holes down the side, a cracked windscreen from inside
## and outside, soot over a burning engine, then an RPG tears the tail off in the hover.
## Writes /tmp/shots/damage_<id>_<what>.png and a 2x2 sheet /tmp/shots/damage_<id>.png.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/damage_screenshots.gd -- uh60
var world: Node3D
var id := "uh60"
var heli: Helicopter
var cam: HeliCamera


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		id = args[0]
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = id
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _shot(name: String) -> Image:
	await _wait(3)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/shots/damage_%s_%s.png" % [id, name])
	print("saved /tmp/shots/damage_%s_%s.png" % [id, name])
	return img


func _fire(local_target: Vector3, from_offset: Vector3, round_id: String, dmg: float) -> void:
	var x := heli.global_transform
	var tgt := x * local_target
	var from := tgt + x.basis * from_offset
	heli.take_round(from, (tgt - from).normalized(), dmg, INF, round_id, Ballistics.velocity(round_id) * 0.8)


func _look(from_local: Vector3, at_local: Vector3, fov := 50.0) -> void:
	cam.set_process(false)
	cam.fov = fov
	var x := heli.global_transform
	cam.global_position = x * from_local
	cam.look_at(x * at_local)


func _main() -> void:
	await _wait(10)
	heli = world.find_children("*", "Helicopter", true, false)[0]
	cam = world.find_children("*", "HeliCamera", true, false)[0]
	var fob := world.get_node_or_null("FobService")
	if fob:
		fob.set_physics_process(false)    # the ground crew would patch it up
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	await _wait(20)
	var cab: HeliDamageModel.Zone = heli.damage.zone("cabin")
	var c := cab.center
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	# a burst of rifle fire down the left side, a few 12.7 rounds lower down
	for i in 22:
		var t := c + Vector3(0, rng.randf_range(-0.5, 0.7), rng.randf_range(-cab.size.z * 0.6, cab.size.z * 0.8))
		_fire(t, Vector3(-120, rng.randf_range(-10, 20), rng.randf_range(-20, 20)), "762x39", 14.0)
	for i in 4:
		var t := c + Vector3(0, rng.randf_range(-0.4, 0.2), rng.randf_range(-1.0, 1.5))
		_fire(t, Vector3(-200, -30, 10), "127x108", 40.0)
	# rounds through the windscreen from ahead
	var pilot := heli.damage.zone("pilot")
	for dy in [0.5, 0.7, 0.3]:
		for side in [1.0, -1.0]:
			_fire(Vector3(pilot.center.x * side, pilot.center.y + dy, pilot.center.z), Vector3(10 * side, 15, -150), "762x39", 5.0)
	# an engine that has been burning a while
	var eng := heli.damage.zone("engine_1")
	eng.hp = eng.max_hp * 0.3
	eng.on_fire = true
	eng.fire_t = 3.0
	heli.damage.fuel_leak = 0.8
	await _wait(40)
	var imgs := []
	var len := cab.size.z
	imgs.append(await _shot("side"))
	var half := heli.damage.zone("fuselage").size.x * 0.5
	_look(c + Vector3(-half - 5.0, 0.4, -len * 0.1), c + Vector3(0, -0.1, 0), 55.0)
	imgs[0] = await _shot("side")
	_look(pilot.center + Vector3(-2.2, 0.9, -3.6), pilot.center + Vector3(0.2, 0.5, 0), 50.0)
	imgs.append(await _shot("windscreen"))
	# from the pilot's seat
	cam.set_process(true)
	cam.fov = 70.0
	cam.cycle_view()
	await _wait(10)
	imgs.append(await _shot("cockpit"))
	cam.cycle_view()
	cam.cycle_view()
	# up into the hover, then an RPG into the tail boom
	heli.fm.pos.y += 40.0
	heli.fm.on_ground = false
	heli.fm.vel = Vector3.ZERO
	heli.fm.collective = 0.55
	heli.global_position = heli.fm.pos
	await _wait(2)
	heli.set_physics_process(false)        # hang it there so the tail is seen leaving
	var boom := heli.damage.zone("tail_boom")
	for i in 3:
		_fire(boom.center + Vector3(0, 0, boom.size.z * 0.2), Vector3(-80, -10, 0), "pg7v", 150.0)
		if heli.damage.tail_separated:
			break
	print("tail separated: ", heli.damage.tail_separated)
	_look(Vector3(-22, 4, 8), Vector3(0, 0, 6), 55.0)
	await _wait(3)
	var d := heli.fx.tail.debris
	if d:
		print("wreck at ", heli.global_transform.affine_inverse() * d.global_position, " pieces ", d.get_child_count())
		for ch in d.get_children():
			if ch is MeshInstance3D:
				print("  ", ch.mesh, " ", ch.position, " aabb ", (ch as MeshInstance3D).get_aabb().size, " vis ", ch.is_visible_in_tree())
	imgs.append(await _shot("tail_off"))
	var w: int = imgs[0].get_width() / 2
	var h: int = imgs[0].get_height() / 2
	var sheet := Image.create(w * 2, h * 2, false, imgs[0].get_format())
	for i in imgs.size():
		var im: Image = imgs[i].duplicate()
		im.resize(w, h)
		sheet.blit_rect(im, Rect2i(0, 0, w, h), Vector2i((i % 2) * w, (i / 2) * h))
	sheet.save_png("/tmp/shots/damage_%s.png" % id)
	print("saved sheet, marks ", heli.fx.marks.count(), " holes ", heli.fx.marks.count("hole"), " cracks ", heli.fx.marks.count("crack"))
	quit()
