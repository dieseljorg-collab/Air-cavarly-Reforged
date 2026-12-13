extends SceneTree
## Screenshot of a radio target call (writes /tmp/shots/radio_*.png): the squad on the ground
## south of the free-flight objective, green smoke on them, red smoke on the target, the
## diamond on the screen, seen from the aircraft hovering behind them.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/radio_screenshots.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 10) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/radio_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var radio: RadioCalls = world.get_node("RadioCalls")
	for n in [world.get_node("AirDefense"), battle]:
		n.set_physics_process(false)
	var obj := battle.site_position(0)
	var squad_at := obj + Vector3(10, 0, 170)
	squad_at.y = battle.ground_y(squad_at)
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY:
			battle._put_down(s, squad_at + Vector3(randf_range(-5, 5), 0, randf_range(-3, 3)))
			s.pos.y = battle.ground_y(s.pos)
			s.state = SoldierBrain.State.GUARD
			s.crouched = true
		elif s.team == SoldierBrain.ENEMY:
			battle.report_contact(SoldierBrain.FRIENDLY, s)
	var at := squad_at + Vector3(70, 30, 110)
	heli.fm.reset(at)
	heli.fm.on_ground = false
	heli.set_physics_process(false)
	heli.global_position = at
	heli.rotation = Vector3(0, deg_to_rad(25), 0)
	world.settle_map(at)
	radio._physics_process(1.5)
	for i in 30:
		await process_frame
	await _shot("call", 120)
	quit()
