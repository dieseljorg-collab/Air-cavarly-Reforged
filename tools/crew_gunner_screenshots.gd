extends SceneTree
## The AI door gunners in the real game: hovering ~250 m from an enemy position with it off the
## right door, the crew engaging while nobody touches the guns. Writes /tmp/shots/crew_*.png.
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/crew_gunner_screenshots.gd
var world: Node3D


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = OS.get_environment("CREW_AIRCRAFT") if OS.get_environment("CREW_AIRCRAFT") != "" else "uh60"
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String, frames := 4) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/crew_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	for i in 10:
		await process_frame
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	var battle: Battlefield = world.find_children("*", "Battlefield", true, false)[0]
	var target: SoldierBrain = null
	var best := INF
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s.alive():
			var d := Vector2(s.pos.x, s.pos.z).length()
			if d < best:
				best = d
				target = s
	if target == null:
		print("no enemy found")
		quit(1)
		return
	print("enemy at ", target.pos)
	world.settle_map(target.pos)
	# 250 m off, 45 m up, on a bearing with a clear line to him; nose 90 deg left of him
	var at := Vector3.INF
	for k in 24:
		var a := TAU * k / 24.0
		var p := target.pos + Vector3(sin(a), 0, cos(a)) * 250.0
		world.settle_map(p)
		p.y = world.ground_height(p) + 45.0
		if CombatMath.has_los(p, target.pos + Vector3.UP, battle.all_obstacles):
			at = p
			break
	if at == Vector3.INF:
		print("no clear bearing")
		quit(1)
		return
	var to := target.pos - at
	var hdg := rad_to_deg(atan2(to.x, -to.z)) - 90.0
	heli.fm.reset(at, hdg)
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.fm.on_ground = false
	heli.fm.collective = 0.55
	heli.fm._thrust_frac = 0.55
	heli.controls.collective = 0.55
	heli.global_transform = Transform3D(heli.fm.basis, heli.fm.pos)
	heli._hover_on()
	var g: DoorGunner = heli.guns.guns["R"]
	var start := g.shots_fired
	var shot := false
	var t := 0.0
	var next := 5.0
	for i in 3000:
		await process_frame
		t += get_root().get_process_delta_time()
		if t > 30.0:
			break
		if t >= next:
			next += 5.0
			var dn := 0
			var sp := 0.0
			for s in battle.soldiers:
				if s.team == SoldierBrain.ENEMY and s.pos.distance_to(target.pos) < 80.0:
					sp += s.suppression
					if not s.alive():
						dn += 1
			print("t=%4.1fs fired %4d down %d suppression sum %.1f" % [t, g.shots_fired - start, dn, sp])
		if not shot and g.firing and g.shots_fired - start > 20:
			await _save("chase_firing", 2)
			# above and behind the right door, looking down the line of fire
			var cam := Camera3D.new()
			world.add_child(cam)
			var side := heli.global_basis.x.normalized()
			cam.global_position = heli.global_position + side * 3.0 + Vector3.UP * 3.5 + heli.global_basis.z * 9.0
			cam.look_at(target.pos, Vector3.UP)
			cam.fov = 60.0
			cam.make_current()
			for k in 400:
				await process_frame
				if g.firing and g.spin > 0.98 and k > 20:
					break
			await _save("side_firing", 6)
			cam.queue_free()
			shot = true
	print("crew fired R %d, L %d rounds in 30 s; right gun ammo %d" % [g.shots_fired - start, heli.guns.guns["L"].shots_fired, g.ammo])
	var sup := 0.0
	var n := 0
	var down := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s.pos.distance_to(target.pos) < 80.0:
			n += 1
			sup += s.suppression
			if not s.alive():
				down += 1
	print("enemies near: %d, down %d, mean suppression %.2f" % [n, down, sup / maxf(1, n)])
	await _save("after_30s", 2)
	quit()
