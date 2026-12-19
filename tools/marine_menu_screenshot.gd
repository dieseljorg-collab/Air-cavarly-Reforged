extends SceneTree
## The MARINE screen on the main menu. Writes /tmp/shots/marine_menu.png.
func _initialize() -> void:
	TitleScreen.start_at_menu = true
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	var s: Node = load(TitleScreen.SCENE).instantiate()
	root.add_child(s)
	_main.call_deferred()

func _main() -> void:
	for i in 20:
		await process_frame
	var ts: TitleScreen = root.find_children("*", "TitleScreen", true, false)[0]
	await _snap("main")
	ts._on_pressed("marine")
	for i in 10:
		await process_frame
	await _snap("menu")
	quit()

func _snap(n: String) -> void:
	for i in 4:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/marine_title_%s.png" % n)
	print("saved ", n)
