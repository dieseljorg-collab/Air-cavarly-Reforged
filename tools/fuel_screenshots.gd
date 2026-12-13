extends SceneTree
## Screenshots of the fuel gauge, BINGO / FUEL LOW / flame-out and the FUEL LOAD menu item
## (writes /tmp/shots/fuel_*.png):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/fuel_screenshots.gd
var world: Node3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String, frames := 30) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/fuel_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	for i in 5:
		await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var controls := heli.controls
	var t: Terrain = world.terrain
	var at := Vector3(900, 0, -2600)
	at.y = t.height(at.x, at.z) + 90.0
	world.settle_map(at)
	var fly := func(fuel_frac: float) -> void:
		heli.fm.reset(at, 200.0)
		heli.fm.on_ground = false
		heli.fm.engine_on = true
		heli.fm.rpm = 1.0
		heli.fm.vel = Vector3.ZERO
		controls.collective = 0.55
		heli.damage.fuel = heli.damage.fuel_capacity * fuel_frac
	# 3 km out, 60 % left: the gauge with its bingo tick and the time left
	fly.call(0.6)
	await _save("gauge")
	# just under bingo
	fly.call(0.6)
	for i in 3:
		await physics_frame
	heli.damage.fuel = heli.damage.bingo - 3.0
	await _save("bingo", 20)
	# just under FUEL LOW
	fly.call(HeliDamageModel.LOW_FUEL + 0.002)
	await _save("low", 40)
	# dry: both engines flame out
	fly.call(0.0003)
	await _save("flameout", 50)
	# the FUEL LOAD item in the menu, set to 75 %
	heli.damage.fuel = heli.damage.fuel_capacity
	heli.fm.engine_on = true
	heli.set_fuel_load(0.75)
	heli.fm.reset(Vector3.ZERO)
	controls.collective = 0.0
	world.settle_map(Vector3.ZERO)
	controls.menu_open = true
	await _save("menu_load", 40)
	quit()
