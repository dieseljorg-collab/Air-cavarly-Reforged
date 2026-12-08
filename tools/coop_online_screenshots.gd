extends SceneTree
## Screenshots of the internet co-op menus (writes /tmp/shots/online_*.png). Needs a relay:
##   node relay/node_server.js 8799 &
##   AA_RELAY_URL=ws://127.0.0.1:8799 VK_ICD_FILENAMES=/opt/lavapipe/lvp_icd.json xvfb-run -a \
##     godot --path . --resolution 1600x720 --script res://tools/coop_online_screenshots.gd


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 20) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/online_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	var net := root.get_node("Net") as NetSession
	net.change_scenes = false
	var title: Node = load("res://scenes/title.tscn").instantiate()
	root.add_child(title)
	var ui: TitleScreen = title.get_node("UI/TitleScreen")
	await process_frame
	ui._on_pressed("start")
	await _shot("main_menu", 40)
	ui._on_pressed("coop")
	await _shot("choose")
	ui.coop._on_pressed("join_online")
	for k in "48291":
		ui.coop._on_pressed("digit:" + k)
	await _shot("code")
	ui.coop.go_back()
	ui.coop._on_pressed("host_online")
	var t := 0.0
	while net.game_code() == "" and t < 10.0:
		await create_timer(0.1).timeout
		t += 0.1
	await _shot("host_lobby", 30)
	net.leave()
	quit()
