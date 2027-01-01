extends SceneTree
## Screenshots of the aircraft menu (writes /tmp/shots/picker_*.png): the main menu's
## CHOOSE AIRCRAFT with several aircraft looked at, then the base hangar's.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/picker_screenshots.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 10) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/picker_%s.png" % name)
	print("saved ", name)


func _to_bottom(c: MenuCanvas) -> void:
	c.scroll = c.max_scroll()


func _main() -> void:
	var scene: Node = load("res://scenes/title.tscn").instantiate()
	root.add_child(scene)
	var ui: TitleScreen = scene.get_node("UI/TitleScreen")
	await process_frame
	GameSettings.set_aircraft("uh60")
	ui._on_pressed("start")
	await _shot("menu", 40)
	ui._on_pressed("aircraft")
	await _shot("menu_list_top")
	_to_bottom(ui.picker)
	ui.picker.look_at_aircraft("ah6")
	await _shot("menu_list_bottom", 60)
	ui.picker._on_pressed("kind:plane")
	await _shot("menu_planes", 60)
	ui.picker._on_pressed("side:russian")
	ui.picker._on_pressed("show:mi35")
	await _shot("menu_russian", 60)
	ui.go_back()
	scene.queue_free()
	await process_frame

	var world: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 5:
		await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var fob: FobService = world.get_node("FobService")
	for i in 150:
		await physics_frame
	heli.damage.damage_zone(heli.damage.zone("fuel"), 99999.0)
	fob.open_hangar()
	await _shot("hangar_top")
	fob.hangar.park("ah64", 143.0)
	fob._panel._on_pressed("show:ah64")
	await _shot("hangar_repair")
	quit()
