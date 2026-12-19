extends SceneTree
## Screenshots of a Qalat compound before and after a rocket attack (writes /tmp/shots/ruin_*.png):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/destruction_screenshots.gd
var world: Node3D
var cam: Camera3D


func _initialize() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	await process_frame
	await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/ruin_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	for c in world.get_children():
		if c is Camera3D:
			cam = c
			c.set_process(false)
			c.set_physics_process(false)
		if c is CanvasLayer:
			c.visible = false
	var battle: Battlefield = world.get_node("Battlefield")
	battle.set_physics_process(false)
	var d: Destructibles = battle.destructibles
	var qalat: Vector2 = MapLayout.VILLAGES[0]["center"]
	# the house nearest the middle of Qalat, and the walls round it
	var house: Destructibles.Structure = null
	var best := INF
	for i in d.count():
		var st := d.structure(i)
		var c := st.box.get_center()
		var dist := Vector2(c.x, c.z).distance_to(qalat)
		if st.kind == "house" and dist < best and _walled(d, st):
			best = dist
			house = st
	var hc := house.box.get_center()
	var walls: Array[Destructibles.Structure] = []
	for i in d.count():
		var st := d.structure(i)
		var c := st.box.get_center()
		if st.kind == "wall" and st.bays() >= 3 and Vector2(c.x, c.z).distance_to(Vector2(hc.x, hc.z)) < 22.0:
			walls.append(st)
	var look := Vector3(hc.x, house.floor_y + 1.5, hc.z)
	var eye := look + Vector3(-18, 12, 22)
	cam.global_position = eye
	cam.look_at(look, Vector3.UP)
	world.settle_map(eye)
	for i in 8:
		await process_frame
	await _save("before")
	# a pair of rockets into the house, one more onto its roof; a pair into each wall nearby
	var top := Vector3(hc.x, house.box.end.y, hc.z)
	for k in 3:
		battle.blast_at(top + Vector3(k - 1.0, 0, 0), 9.0, 160.0, top + Vector3(0, 50, 300), "rockets")
	for w in walls:
		var bb := w.bay_box(w.bays() / 2)
		var at := bb.get_center()
		at.y = w.floor_y + 1.0
		battle.blast_at(at, 9.0, 160.0, at + Vector3(0, 50, 300), "rockets")
	# a .50 cal burst along another wall: holes but standing
	print("house fallen: %s, walls hit: %d" % [house.fallen(), walls.size()])
	d.redraw_now()
	for bl in battle._blasts:
		(bl[0] as Node).queue_free()   # the fireballs (their fading runs in the paused battle)
	battle._blasts.clear()
	Engine.time_scale = 0.4          # llvmpipe frames are slow: keep the dust in view
	for i in 6:
		await process_frame
	await _save("dust")
	Engine.time_scale = 1.0
	for i in 300:
		await process_frame
	await _save("after")
	cam.global_position = look + Vector3(10, 70, 75)
	cam.look_at(look, Vector3.UP)
	for i in 4:
		await process_frame
	await _save("after_air")
	cam.global_position = look + Vector3(-9, 2.2, 13)
	cam.look_at(look + Vector3(0, 0.5, 0), Vector3.UP)
	for i in 4:
		await process_frame
	await _save("after_ground")
	quit()


## A house inside a compound (walls within 12 m of it).
func _walled(d: Destructibles, h: Destructibles.Structure) -> bool:
	var hc := h.box.get_center()
	var n := 0
	for i in d.count():
		var st := d.structure(i)
		var c := st.box.get_center()
		if st.kind == "wall" and Vector2(c.x, c.z).distance_to(Vector2(hc.x, hc.z)) < 14.0:
			n += 1
	return n >= 2
