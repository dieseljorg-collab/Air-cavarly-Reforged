extends SceneTree
## Screenshots of the enemy air defence (writes /tmp/shots/aa_*.png): a ZU-23-2 dug in at Kandow
## Pass with its barrels up at a Black Hawk, then a MANPADS launch at the Black Hawk from the
## chase camera: the smoke trail, the launch call, AUTO flares going out and the flashing FLARE button.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/air_defence_screenshots.gd

const DT := 1.0 / 30.0


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 10) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/aa_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var air: AirDefense = world.get_node("AirDefense")
	for n in [air, battle, heli, world.get_node("RadioCalls"), world.get_node("FobService")]:
		n.set_physics_process(false)
	var site := -1
	for i in battle.site_count():
		if battle.site_name(i) == "Kandow Pass":
			site = i
	var c := battle.site_position(site)
	var zu: VehicleBrain = null
	for n in world.find_children("*", "VehicleView", true, false):
		if (n as VehicleView).v.kind == "zu23" and (n as VehicleView).v.pos.distance_to(c) < 200.0:
			zu = (n as VehicleView).v
	battle._spawn_manpads(site, battle.sites[site - 1])
	var gunner: SoldierBrain = null
	for s in battle.soldiers:
		if s.manpads != "" and s.callsign.begins_with("Kandow Pass"):
			gunner = s
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s != gunner and s.vehicle != zu and battle.nodes.has(s.id):
			s.state = SoldierBrain.State.DEAD
			battle.nodes[s.id].visible = false

	# 1. the ZU-23 with its barrels up at a Black Hawk 700 m out
	var out := Vector3(-c.x, 0, -c.z).normalized()
	var at := zu.pos + out * 700.0
	at.y = CombatMath.ground_y(at.x, at.z) + 120.0
	heli.fm.reset(at)
	heli.fm.on_ground = false
	heli.global_transform = Transform3D(Basis(Vector3.UP, atan2(out.x, out.z)), at)
	world.settle_map(zu.pos)
	for i in 120:
		air._physics_process(DT)
		air.rounds._physics_process(DT)
		await process_frame
	var cam := Camera3D.new()
	cam.fov = 50.0
	world.add_child(cam)
	var side := out.cross(Vector3.UP)
	cam.global_position = zu.pos - out * 7.0 + side * 5.0 + Vector3(0, 2.2, 0)
	cam.look_at(zu.pos + out * 3.0 + Vector3(0, 1.5, 0))
	cam.make_current()
	await _shot("zu23", 30)

	# 2. a MANPADS launch at the Black Hawk flying past 1.4 km from the team
	var away := (gunner.pos - c)
	away.y = 0
	away = away.normalized() if away.length() > 1.0 else out
	at = gunner.pos + away * 1400.0
	at.y = CombatMath.ground_y(at.x, at.z) + 150.0
	heli.fm.reset(at)
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	var heading := atan2(away.z, -away.x)
	heli.global_transform = Transform3D(Basis(Vector3.UP, heading), at)
	world.settle_map(at)
	cam.clear_current()
	cam.queue_free()
	heli.flares.set_physics_process(false)
	air.missiles.set_physics_process(false)
	var launched := false
	var shot_trail := false
	for i in int(25.0 / DT):
		air._physics_process(DT)
		heli.flares.step(DT)
		heli.global_transform = Transform3D(Basis(Vector3.UP, heading), at)
		if air.missiles.launches > 0 and not launched:
			launched = true
			for k in int(6.0 / DT):
				air._physics_process(DT)
				heli.flares.step(DT)
				heli.global_transform = Transform3D(Basis(Vector3.UP, heading), at)
				heli.controls.weapon_buttons["flare"]["count"] = heli.flares.left
				heli.controls.alert = {"flare": true}
				await process_frame
				if heli.incoming_missile_m < 750.0 and not shot_trail:
					shot_trail = true
					var mpos: Vector3 = air.missiles.logic.missiles[0]["pos"]
					var mid := (gunner.pos + mpos) * 0.5
					var span := mpos - gunner.pos
					var sidev := span.cross(Vector3.UP).normalized()
					var cam2 := Camera3D.new()
					cam2.fov = 55.0
					cam2.far = 6000.0
					world.add_child(cam2)
					var pp: Vector3 = air.missiles._puffs[air.missiles._puffs.size() / 3]["pos"]
					cam2.global_position = pp + sidev * 60.0 + Vector3(0, 10, 0) - span.normalized() * 40.0
					cam2.look_at(pp + span.normalized() * 60.0)
					cam2.make_current()
					await _shot("missile_trail", 2)
					cam2.clear_current()
					cam2.queue_free()
				if heli.incoming_missile_m < 300.0 or heli.incoming_missile_m == INF:
					break
			break
	print("launches %d, flares left %d" % [air.missiles.launches, heli.flares.left])
	await _shot("manpads_flares", 2)
	quit()
