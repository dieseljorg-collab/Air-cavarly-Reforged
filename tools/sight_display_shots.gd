extends SceneTree
## The gunner station with the sight picture on the gunner's screen (SightDisplay): writes
## /tmp/shots/<id>_station.png (in the seat), <id>_display.png (DISPLAY: up close) and
## <id>_radar.png (NEXT: the sight on the first radar contact, Apache), <id>_nose_gun.png (at the gun beside the screen).
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --resolution 1280x720 --script res://tools/sight_display_shots.gd -- ah64
var world: Node3D
var id := "ah64"


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		id = args[0]
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = id
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	for i in 3:
		await process_frame
	var img := root.get_viewport().get_texture().get_image()
	img.save_png("/tmp/shots/%s_%s.png" % [id, name])
	print("saved ", name)


func _main() -> void:
	for i in 5:
		await process_frame
	var heli: Helicopter = world.find_children("*", "Helicopter", true, false)[0]
	world.settle_map(heli.model.global_transform.origin)
	print("flying ", heli.def.id, " display ", heli.sight_display != null)
	heli.set_sight(true)
	for i in 30:
		await process_frame
	heli.sight.pitch = -0.15
	await _save("station")
	heli.sight_display.zoomed = true
	for i in 40:
		await process_frame
	await _save("display")
	if heli.sight_display.radar:
		for i in 80:
			await process_frame
		print("contacts ", heli.sight_display.contacts.size())
		if heli.sight_display.next_target():
			for i in 20:
				await process_frame
			await _save("radar")
	heli.sight.flir = true
	heli.sight.cycle_zoom()
	for i in 10:
		await process_frame
	await _save("flir")
	heli.set_sight(false)
	if heli.sight_gun:
		heli.fm.pos.y += 40.0
		heli.guns.set_station(heli.def.sight_gun)
		for i in 20:
			await process_frame
		print("nose gun: picture on ", heli.sight_display.screen.visible)
		await _save("nose_gun")
	quit()
