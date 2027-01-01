extends SceneTree
## Screenshots of the snipers and RPG teams that hunt helicopters (writes /tmp/shots/hunter_*.png):
## the Haimbach sniper up on his roof, the crew's warning while hovering in front of him, and the
## Haimbach RPG team running out after a hovering Black Hawk.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/hunter_screenshots.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 10) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/hunter_%s.png" % name)
	print("saved ", name)


func _find(battle: Battlefield, callsign: String) -> SoldierBrain:
	for s in battle.soldiers:
		if s.callsign == callsign:
			return s
	return null


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var air: AirDefense = world.get_node("AirDefense")
	for n in [air, battle, heli, world.get_node("RadioCalls")]:
		n.set_physics_process(false)
	var sniper := _find(battle, "Haimbach sniper")
	var rpg := _find(battle, "Haimbach RPG team")
	var loader := _find(battle, "Haimbach RPG loader")
	var out := Vector3(-sin(sniper.facing), 0, -cos(sniper.facing))

	# 1. the sniper on his roof, seen from close by
	world.settle_map(sniper.pos)
	sniper.state = SoldierBrain.State.ENGAGE
	sniper.crouched = false
	var cam := Camera3D.new()
	cam.fov = 50.0
	world.add_child(cam)
	var side := out.cross(Vector3.UP)
	cam.global_position = sniper.pos + out * 9.0 + side * 6.0 + Vector3(0, 2.5, 0)
	cam.look_at(sniper.pos + Vector3(0, 1.0, 0))
	cam.make_current()
	await _shot("sniper_roof", 90)

	# 2. hovering 300 m in front of him: he shoots, the crew call it
	var at := sniper.pos + out * 300.0
	at.y = CombatMath.ground_y(at.x, at.z) + 35.0
	heli.fm.reset(at)
	heli.fm.on_ground = false
	heli.global_transform = Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)), at)
	cam.clear_current()
	cam.queue_free()
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s != sniper:
			s.state = SoldierBrain.State.DEAD
			battle.nodes[s.id].visible = false
	world.settle_map(at)
	for i in 300:
		air._physics_process(1.0 / 30.0)
		air.rounds._physics_process(1.0 / 30.0)
	await _shot("sniper_warning", 20)

	# 3. the RPG team running out after a Black Hawk hovering 550 m from them
	for b in [rpg, loader]:
		b.state = SoldierBrain.State.GUARD
		b.health = 100.0
		battle.nodes[b.id].visible = true
	sniper.state = SoldierBrain.State.DEAD
	var away := Vector3(rpg.pos.x - 1150, 0, rpg.pos.z + 420).normalized()
	var hover := rpg.pos + away * 550.0
	hover.y = CombatMath.ground_y(hover.x, hover.z) + 30.0
	heli.fm.reset(hover)
	heli.fm.on_ground = false
	heli.global_transform = Transform3D(Basis(Vector3.UP, atan2(away.x, away.z)), hover)
	for i in 400:
		battle.hunters.track(heli.get_instance_id(), Vector3.ZERO, false, 1.0 / 30.0)
		battle.hunters.update(1.0 / 30.0, [{"key": heli.get_instance_id(), "pos": hover, "vel": Vector3.ZERO, "on_ground": false}], battle)
		for b in [rpg, loader]:
			b.update(1.0 / 30.0, battle)
	world.settle_map(rpg.pos)
	var cam2 := Camera3D.new()
	cam2.fov = 55.0
	world.add_child(cam2)
	var run := (hover - rpg.pos)
	run.y = 0
	run = run.normalized()
	cam2.global_position = rpg.pos - run * 12.0 + run.cross(Vector3.UP) * 3.0 + Vector3(0, 3.5, 0)
	cam2.look_at(hover)
	cam2.make_current()
	for i in 20:
		for b in [rpg, loader]:
			b.update(1.0 / 30.0, battle)
		await process_frame
	await _shot("rpg_team", 30)
	quit()
