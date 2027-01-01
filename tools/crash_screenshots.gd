extends SceneTree
## Crash physics in the real scene: flying into a village house, the blades into a tree,
## ditching in the river, and the squad climbing out of a burning wreck.
## Writes /tmp/shots/crash_<what>.png.
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/crash_screenshots.gd
var world: Node3D
var heli: Helicopter
var cam: Camera3D
var controls: TouchControls


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "uh60"
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _wait(frames: int) -> void:
	for i in frames:
		await process_frame


func _phys(seconds: float) -> void:
	for i in int(seconds * 60.0):
		await physics_frame


func _shot(name: String) -> void:
	await _wait(4)
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/shots/crash_%s.png" % name)
	print("saved /tmp/shots/crash_%s.png" % name)


func _look(from: Vector3, at: Vector3, fov := 55.0) -> void:
	cam.set_process(false)
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at)


## Put the aircraft at `at`, heading `hdg` (degrees, 0 = -Z), flying `vel`, rotor turning.
func _place(at: Vector3, hdg: float, vel: Vector3, collective := 0.5) -> void:
	heli._reset()
	var fm := heli.fm
	fm.reset(at, hdg)
	fm.engine_on = true
	fm.rpm = 1.0
	fm.on_ground = false
	fm.vel = vel
	fm.collective = collective
	fm._thrust_frac = collective
	controls.collective = collective
	controls.crash_dialog = {}


func _main() -> void:
	await _wait(10)
	heli = world.find_children("*", "Helicopter", true, false)[0]
	cam = world.find_children("*", "HeliCamera", true, false)[0]
	controls = world.find_children("*", "TouchControls", true, false)[0]
	for n in ["AirDefense", "FobService"]:
		var nd := world.get_node_or_null(n)
		if nd:
			nd.process_mode = Node.PROCESS_MODE_DISABLED
	var t: Terrain = world.terrain
	var idx: ObstacleIndex = world.obstacle_index

	# 4. a hard crash in the open with the squad aboard: they climb out of the burning wreck
	var battle: Battlefield = world.get_node("Battlefield")
	var open := Vector3(220, 0, -260)
	world.settle_map(open)
	open.y = t.height(open.x, open.z)
	_place(open + Vector3(0, 1.5, 0), 20.0, Vector3(-4, -12.5, -6), 0.25)
	await _phys(1.0)
	heli.set_wreck_burning()
	print("squad crash: worst %.1f m/s, aboard %d" % [heli.fm.worst_impact, battle.aboard()])
	await _phys(12.0)
	var hp := heli.global_position
	_look(hp + Vector3(-14, 5, 13), hp + Vector3(0, 1, 0))
	await _shot("squad_out")
	print("crash panel: %s" % controls.crash_dialog)

	# 1. into a house in Haimbach at 40 kt, 4 m up
	var q := Vector3(-1187, 0, -731)
	world.settle_map(q)
	var house: AABB
	var best := INF
	for o: Array in idx.near(Vector3(q.x, t.height(q.x, q.z), q.z), 80.0):
		var b: AABB = o[0]
		if o[1] == "solid" and b.size.y > 3.3 and b.size.x > 5.0 and b.size.z > 5.0:
			var d := Vector2(b.get_center().x - q.x, b.get_center().z - q.z).length()
			if d < best:
				best = d
				house = b
	var face := Vector3(house.get_center().x, 0, house.end.z)
	var start := face + Vector3(0, 0, 45)
	start.y = maxf(t.height(start.x, start.z), house.position.y + 0.4) + 1.2
	_place(start, 0.0, Vector3(0, 0, -20), 0.36)
	await _phys(4.0)
	print("house: crashed %s (%s), worst %.1f" % [heli.fm.crashed, heli.fm.crash_reason, heli.fm.worst_impact])
	hp = heli.global_position
	_look(hp + Vector3(16, 7, 16), hp + Vector3(0, 1.5, -2))
	await _shot("house")

	# 2. settling into a tree: the crown under the rotor disc
	var tree := AABB()
	var spot := Vector3(-300, 0, 600)
	for r in [0.0, 300.0, 600.0, 900.0, 1500.0]:
		for a in 8:
			var c := Vector3(cos(a * TAU / 8.0) * r, 0, sin(a * TAU / 8.0) * r)
			world.settle_map(c)
			for o: Array in idx.near(Vector3(c.x, t.height(c.x, c.z), c.z), 150.0):
				if o[1] == "foliage":
					var b: AABB = o[0]
					# a lone tree with open ground on one side to sit in
					var side := b.get_center() + Vector3(7.5, 0, 0)
					var clear := true
					for o2: Array in idx.near(side, 9.0):
						if o2[0] != b and (o2[1] == "foliage" or o2[1] == "solid") and (o2[0] as AABB).get_center().distance_to(b.get_center()) > 1.0:
							clear = false
					if clear and absf(t.height(side.x, side.z) - t.height(b.get_center().x, b.get_center().z)) < 1.0:
						tree = b
						spot = side
						break
			if tree.size != Vector3.ZERO:
				break
		if tree.size != Vector3.ZERO:
			break
	print("tree at %s" % tree)
	_place(Vector3(spot.x, t.height(spot.x, spot.z) + 13.0, spot.z), 0.0, Vector3(0, -1.0, 0), 0.38)
	for i in 6:
		await _phys(1.0)
		print("  tree t%d y %.1f above ground %.1f struck %s" % [i, heli.fm.pos.y, heli.fm.pos.y - t.height(spot.x, spot.z), heli.fm.main_rotor_struck])
	print("tree: crashed %s (%s)" % [heli.fm.crashed, heli.fm.crash_reason])
	hp = heli.global_position
	_look(hp + Vector3(-6, 9, 22), hp + Vector3(2, 2, 0))
	await _shot("tree")

	# 3. ditching in the river
	var wet := Vector3.ZERO
	for r in range(100, 3000, 40):
		for a in 16:
			var c := Vector3(cos(a * TAU / 16.0) * r, 0, sin(a * TAU / 16.0) * r)
			if t.height(c.x, c.z) < Terrain.WATER_LEVEL - 3.0:
				wet = c
				break
		if wet != Vector3.ZERO:
			break
	world.settle_map(wet)
	_place(Vector3(wet.x, Terrain.WATER_LEVEL + 2.0, wet.z), 30.0, Vector3(0, -1.0, 0), 0.35)
	await _phys(3.0)
	hp = heli.global_position
	_look(Vector3(hp.x + 18, Terrain.WATER_LEVEL + 6, hp.z + 14), hp + Vector3(0, 1, 0))
	await _shot("ditched_settling")
	await _phys(6.0)
	print("water: ditched %s crashed %s (%s)" % [heli.fm.ditched, heli.fm.crashed, heli.fm.crash_reason])
	hp = heli.global_position
	_look(Vector3(hp.x + 18, Terrain.WATER_LEVEL + 6, hp.z + 14), hp + Vector3(0, 1, 0))
	await _shot("ditched")

	quit()
