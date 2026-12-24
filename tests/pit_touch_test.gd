extends SceneTree
## The full cockpit in the real world scene: who has one, fingers on switches, MENU and switches
## agreeing, a cold start with the checklist's DO IT, and an aircraft swap.
## godot --headless --path . --script res://tests/pit_touch_test.gd

var fails := 0
var full: FullPit
var c: TouchControls


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func wait(seconds: float) -> void:
	var t := 0.0
	while t < seconds:
		await physics_frame
		t += 1.0 / Engine.physics_ticks_per_second


func at(id: String, off := Vector3.ZERO) -> Vector2:
	var it := full.pit.item(id)
	return full.cam.unproject_position(full.pit.global_transform * (full.pit.grab_point(it) + off))


func tap(p: Vector2) -> void:
	c._touch_down(3, p)
	c._touch_up(3)


func _go() -> void:
	GameSettings.ensure_loaded()
	GameSettings.aircraft_id = "uh60"
	Engine.time_scale = 1.0
	change_scene_to_file("res://scenes/main.tscn")
	for i in 5: await process_frame
	full = current_scene.get_node("FullPit")
	c = full.controls
	var h := full.heli
	ok(full.id == "uh60" and full.pit == null, "no model is loaded while you look from outside")
	ok(full.cam._pages != null and not full.shown, "the plain panel stands")
	full.cam.cycle_view()
	for i in 200:
		await process_frame
		if full.shown: break
	ok(full.shown and full.pit.visible, "it opens in the cockpit view")
	ok(not (h.model.find_child("UH60_PitPanel", true, false) as Node3D).visible, "the plain panel makes room")
	ok(root.find_children("*", "PitModel", true, false).size() == 1, "one in the whole world")
	ok(full.touch.card, "the start-up card is open on a cold aircraft")
	full.touch.card = false
	print("fingers")
	full.cam.look_to(deg_to_rad(6), deg_to_rad(62), 40.0, Vector3(-0.45, -0.2, 0.1))
	for i in 90: await process_frame
	for k: String in ["batt", "apu_contr", "gen_apu", "air_src", "lt_upper", "fsel1"]:
		var p := at(k)
		ok(full.touch.find(p) == k, "%s is found under the finger at %s (%s)" % [k, p.round(), full.touch.find(p)])
	tap(at("batt"))
	await wait(0.3)
	ok(full.sys.at("batt") == 1 and full.sys.dc, "a tap switches the battery on")
	var from := full.sys.knob("lt_upper")
	c._touch_down(3, at("lt_upper"))
	c._touch_move(3, at("lt_upper") + Vector2(60, 0))
	c._touch_move(3, at("lt_upper") + Vector2(170, 0))
	c._touch_up(3)
	ok(full.sys.knob("lt_upper") > from + 0.3, "a drag turns a knob")
	var yaw := full.cam._yaw
	c._touch_down(3, at("apu_contr"))
	c._touch_move(3, at("apu_contr") + Vector2(-40, 0))
	c._touch_move(3, at("apu_contr") + Vector2(-140, 0))
	await process_frame
	await process_frame
	c._touch_up(3)
	ok(full.sys.at("apu_contr") == 0 and absf(full.cam._yaw - yaw) > 0.05, "a drag that starts on a switch looks round instead")
	print("start by the checklist's DO IT")
	full.touch.card = true
	full._start_over()
	var spent := 0.0
	var last := -1
	while not full.steps.over() and spent < 150.0:
		if full.steps.at != last:
			last = full.steps.at
			full.touch._do_step()
		await wait(0.25)
		spent += 0.25
	ok(full.steps.over(), "done in %d s (at %d: %s)" % [spent, full.steps.at, full.steps.words()])
	ok(h.fm.engine_on and h.fm.rpm > 0.97, "the rotor turns at %d %%" % roundi(h.fm.rpm * 100.0))
	print("MENU and switches agree")
	c.action.emit("engine")
	await wait(0.3)
	ok(not h.fm.engine_on and full.sys.at("pcl1") == 0 and full.sys.at("pcl2") == 0, "ENGINE off pulls the levers back")
	c.action.emit("engine")
	await wait(0.5)
	ok(h.fm.engine_on and full.sys.at("pcl1") == 2, "ENGINE on starts it the quick way")
	await wait(9.0)
	ok(h.fm.rpm > 0.97, "rotor back at %d %%" % roundi(h.fm.rpm * 100.0))
	var was := h.lights_on
	c.action.emit("lights")
	await wait(0.3)
	ok(h.lights_on != was and full.sys.nav_lights == h.lights_on, "LIGHTS moves the switch")
	full.sys.put("lt_anti2", 1 if h.lights_on else 0)
	await wait(0.3)
	ok(h.lights_on == was, "the switch moves LIGHTS")
	full.sys.put("fire_t1", 1)
	await wait(0.5)
	ok(h.damage.zone("engine_1").shut_down and h.fm.engine_on and h.fm.power_available < 0.6, "fire handle stops engine 1, engine 2 pulls on")
	full.sys.put("fire_t1", 0)
	await wait(0.2)
	ok(not h.damage.zone("engine_1").shut_down, "handle back in")
	full.cam.cycle_view()
	await process_frame
	await process_frame
	ok(not full.shown and not full.pit.visible and (h.model.find_child("UH60_PitPanel", true, false) as Node3D).visible, "outside: the plain panel is back")
	print("another aircraft")
	c.action.emit("reset")
	await wait(0.2)
	ok(not h.fm.engine_on and full.sys.at("batt") == 0 and full.steps.at < 4, "RESET: cold and dark")
	h.change_aircraft(AircraftDef.by_id("uh1b"))
	full.cam.gun_controls.guns = h.guns
	full.cam.apply_aircraft()
	await wait(0.3)
	ok(full.id == "uh1b" and full.sys is Uh1bSystems and h.fm.governor == 1.0, "the Huey has its own cockpit")
	var rockets := h.rockets.left
	c.action.emit("rockets")
	await wait(0.2)
	ok(h.rockets.left == rockets and h.guns_safe != "", "no power: the weapons are safe")
	c.action.emit("engine")
	await wait(1.0)
	full.sys.put("rkt_pair", 2)
	await wait(0.2)
	c.action.emit("rockets")
	await wait(1.0)
	ok(h.rockets.left == rockets - 4 and h.guns_safe == "", "armed: one press sends two pairs (%d of %d left)" % [h.rockets.left, rockets])
	await wait(9.0)
	full.sys.put("throttle", 2)
	full.sys.set("_thr_was", 2)
	await wait(4.0)
	ok(h.fm.engine_on and h.fm.rpm < 0.92, "throttle at IDLE: the rotor coasts down (%d %%)" % roundi(h.fm.rpm * 100.0))
	h.damage.zone("engine_1").shut_down = true
	await wait(0.5)
	ok(not h.fm.engine_on, "an engine shut down by the damage drill stays shut down")
	h.change_aircraft(AircraftDef.by_id("uh1y"))
	full.cam.gun_controls.guns = h.guns
	full.cam.apply_aircraft()
	while not full.cam.pilot_view(): full.cam.cycle_view()
	for i in 300:
		await process_frame
		if full.shown: break
	ok(full.id == "uh1y" and full.shown and full.screens != null and full.screens.size == Vector2i(1024, 512), "the Venom's cockpit opens, with its wide sheet of displays")
	c.action.emit("engine")
	await wait(11.0)
	ok(full.sys.call("displays") and h.fm.engine_on, "running: the displays are alive")
	full.cam.look_to(deg_to_rad(22), deg_to_rad(-37), 45.0, Vector3(-0.22, -0.14, 0.02))
	for i in 90: await process_frame
	tap(at("m3_sys"))
	await wait(0.3)
	ok(full.sys.get("page")["m3"] == "sys", "a finger on a key changes the page")
	h.change_aircraft(AircraftDef.by_id("ch47"))
	full.cam.gun_controls.guns = h.guns
	full.cam.apply_aircraft()
	await wait(0.3)
	ok(FullPit.fitted(h.def) or (full.sys == null and full.pit == null and h.fm.governor == 1.0), "the Huey's cockpit is gone")
	ok(FullPit.fitted(h.def) or (h.guns_safe == "" and h.rocket_salvo == 1), "and so is its armament panel")
	h.fm.engine_on = true
	await wait(0.5)
	ok(h.fm.engine_on and h.fm.rpm > 0.02, "and the Chinook starts")
	print("%d failed" % fails)
	quit(1 if fails else 0)
