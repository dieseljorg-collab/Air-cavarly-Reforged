extends SceneTree
## Screenshots of the dynamic campaign (writes /tmp/shots/campaign_*.png): the main menu with
## CAMPAIGN, and the campaign map with a few positions held and a counterattack coming.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/campaign_screenshots.gd

func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 10) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/campaign_%s.png" % name)
	print("saved ", name)


func _main() -> void:
	var st := CampaignState.fresh(MapLayout.SITES)
	st.clock = 2400.0
	for n in ["Haimbach", "Niederrode", "Hill 300"]:
		st.clock += 300.0
		st.capture(n)
	st.set_garrison("Niederrode", 2)
	st.set_fighters("Maberzell", 3)
	st.set_fighters("Bimbach", 5)
	st.attack = {"target": "Haimbach", "from": "Oberrode", "fighters": 6, "eta": 64.0, "left": 75.0, "live": false}
	st.add_news("Soviet troops massing near Oberrode to hit Haimbach.")
	st.save()
	var scene: Node = load("res://scenes/title.tscn").instantiate()
	root.add_child(scene)
	var ui: TitleScreen = scene.get_node("UI/TitleScreen")
	await process_frame
	ui._on_pressed("start")
	await _shot("menu", 40)
	ui._on_pressed("campaign")
	await _shot("map", 20)
	CampaignState.erase_save()
	quit()
