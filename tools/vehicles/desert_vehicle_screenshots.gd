extends SceneTree
## In-game screenshots of the 1991 desert vehicles (writes /tmp/shots/desert_*.png). They stand on
## open ground on whatever map loads:
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/vehicles/desert_vehicle_screenshots.gd
var world: Node3D
var cam: Camera3D


func _initialize() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/desert_%s.png" % name)
	print("saved ", name, "  draw calls ", RenderingServer.get_rendering_info(RenderingServer.RENDERING_INFO_TOTAL_DRAW_CALLS_IN_FRAME))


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
	# side by side on the flat ground by the truck park
	var at := mp._friendly_trucks()[2].pos as Vector3 + Vector3(0, 0, 14)
	var put := {}
	for kind in ["t72", "scud", "humvee"]:
		var v := VehicleBrain.new(mp.vehicles.size(), SoldierBrain.ENEMY, kind, at, 0.9)
		v.pos.y = CombatMath.ground_y(at.x, at.z)
		mp._add(v)
		put[kind] = v
		at += Vector3(0, 0, 13)
	await process_frame
	var tank: VehicleView = mp.views[put["t72"].id]
	tank._turret.rotation.y = 0.5
	tank._gun.rotation.x = 0.1
	for kind in put:
		var v: VehicleBrain = put[kind]
		var d := float(v.stat("length")) * 0.95 + 2.0
		_look(v.pos + v.forward() * d * 0.8 + v.right() * d * 0.7 + Vector3(0, d * 0.35, 0), v.pos + Vector3(0, 1.2, 0))
		await _save(kind)
	var mid: Vector3 = put["scud"].pos
	_look(mid + Vector3(-34, 14, -10), mid + Vector3(0, 0, 0))
	await _save("lineup")
	put["t72"].take_damage(9999.0, true, true)
	_look(put["t72"].pos + Vector3(-9, 5, -7), put["t72"].pos + Vector3(0, 1, 0))
	await _save("t72_wreck")
	quit()
