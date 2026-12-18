extends SceneTree
## Headless check of the helicopter MENU: tabs, big buttons inside the panel, alert jumps to its tab:
## godot --headless --path . --script res://tests/heli_menu_test.gd

func _init() -> void:
	var fails := 0
	for sz: Vector2 in [Vector2(1600, 720), Vector2(2400, 1080), Vector2(1280, 720)]:
		var c := TouchControls.new()
		c.size = sz
		c.hidden_buttons.erase("nvg")
		c.hidden_buttons.erase("landing_light")
		c.hidden_buttons.erase("illum")
		c._open_menu()
		var panel := c.menu_rect()
		var seen := {}
		for t in c.menu_tabs():
			c.set_menu_tab(t[0])
			var items := 0
			for b in c._buttons():
				var id: String = b[0]
				var r: Rect2 = b[2]
				if id.begins_with("tab_") or c._is_menu_item(id):
					if not panel.encloses(r):
						fails += _check("%s inside the panel at %s" % [id, sz], false)
					if r.size.y < 40.0:
						fails += _check("%s big enough to tap at %s" % [id, sz], false)
					if panel.end.y > sz.y:
						fails += _check("panel fits on screen at %s" % sz, false)
				if c._is_menu_item(id):
					items += 1
					seen[id] = true
			fails += _check("tab %s shows its functions at %s" % [t[0], sz], items > 0 and items <= 10)
		var all := true
		for it in TouchControls.MENU_ITEMS:
			if not c.hidden_buttons.has(it[0]) and not seen.has(it[0]):
				all = false
				print("  not reachable: ", it[0])
		fails += _check("every function reachable from a tab at %s" % sz, all)
		c.free()

	# a tab with nothing to show is left out; an engine fire opens the menu on FIRE EXT's tab
	var c := TouchControls.new()
	c.size = Vector2(1600, 720)
	c.hidden_buttons["replay"] = true
	c.hidden_buttons["reset"] = true
	fails += _check("empty GAME tab hidden", not c.menu_tabs().any(func(t): return t[0] == "game"))
	c.set_menu_tab("game")
	fails += _check("asking for a hidden tab falls back", c.menu_tab == "fly")
	c.set_menu_tab("doors")
	c.alert = {"fire_ext": true}
	c._open_menu()
	fails += _check("engine fire opens the FLIGHT tab", c.menu_tab == "fly")
	fails += _check("labels split into name and value", c._split_label("FUEL LOAD 100%") == ["FUEL LOAD", "100%"]
		and c._split_label("WINGMEN: ESCORT") == ["WINGMEN", "ESCORT"] and c._split_label("TILT SETUP") == ["TILT SETUP", ""])
	c.free()
	print("FAILED: %d" % fails if fails else "ALL PASSED")
	quit(1 if fails else 0)


func _check(what: String, ok: bool) -> int:
	print(("ok   " if ok else "FAIL ") + what)
	return 0 if ok else 1
