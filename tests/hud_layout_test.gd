extends SceneTree
## The flying screen's layout: one WEAPON button, jet and helicopter pages, cockpit switches instead of buttons, and
## the BUTTON LAYOUT editor. godot --headless --path . --script res://tests/hud_layout_test.gd

const S := Vector2(1600, 720)
var fails := 0
var sent: Array = []


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func controls() -> TouchControls:
	var c := TouchControls.new()
	root.add_child(c)
	c.set_process(false)
	c.size = S
	c.action.connect(func(id: String) -> void: sent.append(id))
	return c


func tap(c: TouchControls, p: Vector2) -> void:
	c._touch_down(4, p)
	c._touch_up(4)


func finger(e: LayoutEditor, at: Vector2, down: bool) -> void:
	var t := InputEventScreenTouch.new()
	t.position = at
	t.pressed = down
	e._input(t)


func drag(e: LayoutEditor, from: Vector2, to: Vector2) -> void:
	finger(e, from, true)
	for k in 4:
		var d := InputEventScreenDrag.new()
		d.position = from.lerp(to, (k + 1) / 4.0)
		e._input(d)
	finger(e, to, false)


func press(e: LayoutEditor, id: String) -> void:
	e.buttons.clear()
	e._layout()
	for b: Array in e.buttons:
		if b[0] == id:
			finger(e, (b[2] as Rect2).get_center(), true)
			finger(e, (b[2] as Rect2).get_center(), false)
			return
	ok(false, "the editor has " + id)


func _go() -> void:
	HudLayout.file = "user://layout_test.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(HudLayout.file))
	HudLayout.load_layout()
	_weapons()
	_pages()
	_cockpit()
	await _editor()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(HudLayout.file))
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)


func _weapons() -> void:
	print("one weapon button")
	var c := controls()
	c.rockets_fitted = true
	c.rockets_left = 38
	c.weapon_buttons = {"missile": {"label": "HELLFIRE", "count": 8}, "cannon": {"label": "GUN", "count": 300}, "flare": {"label": "FLARE", "count": 60}}
	ok(c.arms().size() == 3 and c.weapon_button_shown("weapon"), "three weapons, one WEAPON button")
	var up := func() -> int: return int(c.rocket_button_shown()) + int(c.weapon_button_shown("missile")) + int(c.weapon_button_shown("cannon"))
	var seen := {}
	for i in 3:
		ok(up.call() == 1, "only %s has the FIRE button" % c.arm_now())
		seen[c.arm_now()] = true
		tap(c, c.weapon_center("weapon"))
	ok(seen.size() == 3, "a tap each goes through them all")
	var first := c.arm_now()
	c._touch_down(4, c.weapon_center("weapon"))
	c._process(0.2)
	c.size = S
	ok(not c.arms_open, "a short hold is not yet the list")
	c._process(0.2)
	c.size = S
	ok(c.arms_open and c.arm_now() == first, "held: the list opens")
	c._touch_up(4)
	ok(c.arms_open, "it stays when the finger leaves")
	var want: String = c.arms()[2][0]
	tap(c, c._arms_rect(2).get_center())
	ok(not c.arms_open and c.arm_now() == want, "a tap on a line picks %s" % want)
	for i in 3:
		ok(Rect2(Vector2.ZERO, S).encloses(c._arms_rect(i)), "line %d is on the screen" % i)
	c._touch_down(4, c.weapon_center("weapon"))
	c._process(0.4)
	c.size = S
	c._notification(Node.NOTIFICATION_APPLICATION_FOCUS_OUT)
	ok(not c.arms_open and c._arms_touch == -1, "another app in front: it lets go")
	c.pick_arm("cannon")
	c._touch_down(5, c.weapon_center("cannon"))
	ok(c.weapon_trigger.get("cannon", false), "FIRE held: the gun fires")
	c.pick_arm("rockets")
	ok(not c.weapon_trigger.get("cannon", false), "switched while firing: the gun stops")
	c._touch_up(5)
	c.weapon_buttons = {"flare": {"label": "FLARE", "count": 60}}
	ok(not c.weapon_button_shown("weapon") and c.rocket_button_shown(), "only rockets: no WEAPON button")
	sent.clear()
	c.craft = "jet"
	c.rockets_fitted = false
	c.jet_arms = [["gun", "GUN", 500], ["aim9", "AIM-9", 2]]
	c.jet_arm = "gun"
	c.weapon_buttons = {"jet_fire": {"label": "GUN", "count": 500}}
	tap(c, c.weapon_center("weapon"))
	c.pick_arm("aim9")
	ok(sent == ["jet_weapon", "pick_aim9"], "a jet's own list: %s" % [sent])
	c.free()


func _pages() -> void:
	print("pages")
	for z: Vector2 in [S, Vector2(1280, 720), Vector2(1680, 720)]:
		for page: String in HudLayout.ITEMS:
			for it: Array in HudLayout.ITEMS[page]:
				if not Rect2(Vector2.ZERO, z).grow(0.5).encloses(HudLayout.base(page, it[0], z)):
					ok(false, "%s %s is off a screen of %s" % [page, it[0], z])
	var jet: Array = HudLayout.ITEMS["jet"].map(func(i: Array) -> String: return i[0])
	ok(not jet.has("gunner") and not jet.has("sight") and not jet.has("release"), "no GUNNER, SIGHT or RELEASE on the jets' page")
	var was := HudLayout.place("heli", "fire", S)
	HudLayout.put("jet", "fire", Vector2(0.5, 0.5), 1.4)
	ok(HudLayout.place("heli", "fire", S) == was and HudLayout.place("jet", "fire", S) != was, "a jet's FIRE moves alone")
	HudLayout.put("jet", "menu", Vector2(5, -3), 99.0, true)
	ok(Rect2(Vector2.ZERO, S).encloses(HudLayout.place("jet", "menu", S)) and not HudLayout.hidden("jet", "menu"), "MENU stays on the screen and cannot be hidden")
	HudLayout.save_layout()
	var kept := HudLayout.place("jet", "fire", S)
	HudLayout.load_layout()
	ok(HudLayout.place("jet", "fire", S).is_equal_approx(kept), "it is kept")
	var f := FileAccess.open(HudLayout.file, FileAccess.WRITE)
	f.store_string("[jet]\nfire=[1,\"x\"]\nmenu=\"no\"\nflare=[nan, 0.5, 1.0, false]\n")
	f.close()
	HudLayout.load_layout()
	ok(not HudLayout.changed("jet"), "a broken file changes nothing")


func _cockpit() -> void:
	print("cockpit")
	var c := controls()
	c.weapon_buttons = {"jam": {"label": "JAM", "count": -1}, "flare": {"label": "FLARE", "count": 9}}
	ok(c.weapon_button_shown("jam") and not c.gone("engine"), "from outside JAM and ENGINE are there")
	c.in_pit = PitSwitches.of("f15")
	ok(not c.weapon_button_shown("jam") and c.weapon_button_shown("flare") and c.gone("engine") and c.gone("gear"), "in the F-15 they go, FLARE stays")
	ok(not c._tab_items("fly").any(func(i: Array) -> bool: return i[0] == "gear"), "the menu is without GEAR")
	for id: String in FullPit.SYSTEMS:
		var have := PitModel.table(id).map(func(i: Dictionary) -> String: return i["id"])
		ok(PitSwitches.TABLE.has(id) and PitSwitches.TABLE[id].values().all(func(k: String) -> bool: return have.has(k)), "%s: %d switches, all in the cockpit" % [id, PitSwitches.TABLE.get(id, {}).size()])
	c.free()


func _editor() -> void:
	print("editor")
	var e := LayoutEditor.new()
	root.add_child(e)
	await process_frame
	e.set_process(false)
	e.size = S
	var c := controls()
	var flare := HudLayout.place("heli", "flare", S).get_center()
	drag(e, flare, Vector2(700, 600))
	ok(HudLayout.place("heli", "flare", S).get_center().distance_to(Vector2(700, 600)) < 2.0 and e.chosen == "flare", "FLARE dragged to a new place")
	c.weapon_buttons = {"flare": {"label": "FLARE", "count": 9}}
	c._touch_down(4, Vector2(700, 600))
	ok(c._weapon_touch.has("flare") or c.weapon_trigger.get("flare", false) or sent.has("flare"), "and it works there in flight")
	c._touch_up(4)
	var r := c.weapon_radius("flare")
	press(e, "bigger")
	press(e, "bigger")
	ok(is_equal_approx(c.weapon_radius("flare"), r * 1.2), "BIGGER twice: 120 %")
	press(e, "hide")
	ok(not c.weapon_button_shown("flare"), "HIDE takes it off the screen")
	press(e, "hide")
	ok(c.weapon_button_shown("flare"), "SHOW brings it back")
	drag(e, Vector2(700, 600), HudLayout.place("heli", "fire", S).get_center())
	ok(e.clashes("flare"), "on top of FIRE it is marked")
	e.buttons.clear()
	e._layout()
	var bar: Rect2 = e.buttons[1][2]
	drag(e, HudLayout.place("heli", "flare", S).get_center(), bar.get_center())
	ok(e.page == "heli" and HudLayout.place("heli", "flare", S).get_center().distance_to(bar.get_center()) < 2.0, "dropped under the bar")
	drag(e, bar.get_center(), Vector2(700, 600))
	ok(e.page == "heli" and HudLayout.place("heli", "flare", S).get_center().distance_to(Vector2(700, 600)) < 2.0, "and dragged out again")
	finger(e, HudLayout.place("heli", "menu", S).get_center(), true)
	finger(e, HudLayout.place("heli", "menu", S).get_center(), false)
	e.buttons.clear()
	e._layout()
	ok(e.chosen == "menu" and not e.buttons.any(func(b: Array) -> bool: return b[0] == "hide"), "MENU has no HIDE")
	HudLayout.load_layout()
	ok(HudLayout.changed("heli"), "all of it was kept without a SAVE")
	press(e, "reset")
	ok(HudLayout.changed("heli"), "RESET ALL asks first")
	press(e, "reset")
	ok(not HudLayout.changed("heli") and HudLayout.place("heli", "flare", S).get_center().is_equal_approx(flare), "then everything is back")
	press(e, "page_gun")
	ok(e.page == "gun", "the gunner's page")
	var shut := [false]
	e.closed.connect(func() -> void: shut[0] = true)
	press(e, "done")
	ok(shut[0], "DONE closes it")
	e.free()
	c.free()
