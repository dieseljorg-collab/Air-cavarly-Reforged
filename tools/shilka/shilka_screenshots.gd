extends SceneTree
## In-game pictures of the ZSU-23-4 (writes /tmp/shots/shilka_*.png). It stands on open ground by the
## base; the last one is at its post on the Gulf War map if that is the chosen map:
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/shilka/shilka_screenshots.gd
var world: Node3D
var cam: Camera3D


func _initialize() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/shilka_%s.png" % name)
	print("saved ", name, "  draw calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME),
		"  primitives ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_PRIMITIVES_IN_FRAME))


func _look(from: Vector3, at: Vector3) -> void:
	cam.global_position = from
	cam.look_at(at, Vector3.UP)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	var mp: MotorPool = (world.get_node("Battlefield") as Battlefield).motor_pool
	for c in world.get_children():
		if c is CanvasLayer:
			c.visible = false
		if c is Camera3D:
			cam = c
	cam.set_process(false)
	cam.set_physics_process(false)
	cam.fov = 45
	var at := mp._friendly_trucks()[2].pos as Vector3 + Vector3(0, 0, 16)
	var v := VehicleBrain.new(mp.vehicles.size(), SoldierBrain.ENEMY, "zsu234", at, 0.9)
	v.pos.y = CombatMath.ground_y(at.x, at.z)
	mp._add(v)
	await process_frame
	var view: VehicleView = mp.views[v.id]
	var f := v.forward()
	var r := v.right()
	var mid := v.pos + Vector3(0, 1.5, 0)
	_look(v.pos + f * 6.5 + r * 5.0 + Vector3(0, 2.6, 0), mid)
	await _save("front")
	view._turret.rotation.y = 0.7
	view._gun.rotation.x = 0.75
	view._radar.rotation.y = 0.0
	view._dish.rotation.x = 0.75
	_look(v.pos + f * 5.5 - r * 6.0 + Vector3(0, 2.4, 0), mid + Vector3(0, .5, 0))
	await _save("aiming")
	_look(v.pos - f * 7.0 + r * 5.0 + Vector3(0, 4.2, 0), mid)
	await _save("rear")
	_look(v.pos + f * 3.6 + r * 3.2 + Vector3(0, 1.3, 0), v.pos + f * 1.0 + r * 1.2 + Vector3(0, .9, 0))
	await _save("wheels")
	for d in [60.0, 250.0]:
		_look(v.pos + f * d + Vector3(0, d * 0.3, 0), mid)
		await _save("%d_m" % int(d))
		view.visible = false
		await _save("%d_m_without" % int(d))
		view.visible = true
	v.take_damage(9999.0, true, true)
	_look(v.pos + f * 6.5 + r * 5.0 + Vector3(0, 2.6, 0), mid)
	await _save("wreck")
	for o: VehicleBrain in mp.vehicles:
		if o.kind == "zsu234" and o != v:
			_look(o.pos + o.forward() * 10.0 + o.right() * 9.0 + Vector3(0, 5.0, 0), o.pos + Vector3(0, 1.5, 0))
			await create_timer(1.5).timeout
			await _save("post_%d" % o.id)
	quit()
