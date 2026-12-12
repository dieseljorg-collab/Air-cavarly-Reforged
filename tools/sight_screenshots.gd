extends SceneTree
## The Gazelle's gunner sight in the real game: hovering ~1.2 km from an enemy vehicle, the
## sight at 1x and 8x on it, a missile on the way, and the hit. Writes /tmp/shots/sight_*.png.
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/sight_screenshots.gd
var world: Node3D


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = OS.get_environment("SIGHT_AIRCRAFT") if OS.get_environment("SIGHT_AIRCRAFT") != "" else "gazelle"
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String, frames := 4) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/sight_%s%s.png" % [OS.get_environment("SIGHT_AIRCRAFT") + "_" if OS.get_environment("SIGHT_AIRCRAFT") != "" else "", name])
	print("saved ", name)


func _main() -> void:
	for i in 10:
		await process_frame
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	var battle: Battlefield = world.find_children("*", "Battlefield", true, false)[0]
	var cam: HeliCamera = world.find_children("*", "HeliCamera", true, false)[0]
	var target: VehicleBrain = null
	var best := INF
	for v in battle.motor_pool.vehicles:
		if v.team != SoldierBrain.FRIENDLY and not v.destroyed:
			var d := Vector2(v.pos.x, v.pos.z).length()
			if d < best:
				best = d
				target = v
	if target == null:
		print("no enemy vehicle found")
		quit(1)
		return
	print("target: %s at %s" % [target.kind, target.pos])
	# hover 1200 m from it, 45 m up, on a bearing where nothing hides it from the sight
	world.settle_map(target.pos)
	var at := Vector3.INF
	for k in 24:
		var a := TAU * k / 24.0
		var p := target.pos + Vector3(sin(a), 0, cos(a)) * 1200.0
		world.settle_map(p)
		p.y = world.ground_height(p) + 45.0
		var aim := target.pos + Vector3(0, 1.0, 0)
		var hit: Array = heli.sight.cast(p, aim - p)
		if hit[1]:
			at = p
			print("clear sight from bearing %d deg" % int(rad_to_deg(a)))
			break
	if at == Vector3.INF:
		print("no clear bearing")
		quit(1)
		return
	var to := target.pos - at
	var hdg := rad_to_deg(atan2(to.x, -to.z))
	heli.fm.reset(at, hdg)
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.fm.on_ground = false
	heli.fm.collective = 0.55
	heli.fm._thrust_frac = 0.55
	heli.controls.collective = 0.55
	heli.global_transform = Transform3D(heli.fm.basis, heli.fm.pos)
	target.set("speed", 0.0)
	for i in 30:
		await process_frame
	heli.set_sight(true)
	await _save("1x_sight", 30)
	heli.sight.look_at_point(target.pos + Vector3(0, 1.0, 0))
	heli.sight.cycle_zoom()
	heli.sight.cycle_zoom()
	await _save("8x_on_vehicle", 20)
	print("target now %s, dot %s, on vehicle %s, tracking %s" % [target.pos, heli.sight.point, heli.sight.on_vehicle, heli.sight.tracking()])
	var sc: SightControls = world.find_children("*", "SightControls", true, false)[0]
	heli.missiles.exploded.connect(func(at: Vector3) -> void:
		print("missile burst at %s, %.1f m from the target (%s)" % [at, at.distance_to(target.pos), target.pos]))
	sc._fire()
	await _save("missile_away", 12)
	# outside: the chase camera watching the missile go
	heli.set_sight(false)
	await _save("chase_missile", 20)
	heli.set_sight(true)
	heli.sight.look_at_point(target.pos + Vector3(0, 1.0, 0))
	var t := 0
	while heli.missiles.in_flight() > 0 and t < 900:
		await process_frame
		t += 1
	await _save("hit", 6)
	print("target destroyed: ", target.destroyed)
	if heli.sight_gun:
		# the Hind's nose gun, laid by the sight: GUN held on a spot by the wreck
		var spot := target.pos + Vector3(12.0, 0.0, 0.0)
		spot.y = world.ground_height(spot)
		heli.sight.look_at_point(spot)
		heli.sight.zoom = 1
		for i in 40:
			await process_frame
		print("gun in arc %s, on target %s" % [heli.sight_gun_in_arc, heli.sight_gun_on_target])
		await _save("gun_laid", 2)
		sc._gun_touch = 99
		await _save("gun_firing", 50)
		heli.set_sight(false)
		await _save("gun_chase", 8)
		sc._gun_touch = -1
		print("gun rounds left %d" % heli.sight_gun.ammo)
	quit()
