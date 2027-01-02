extends SceneTree
## Sits in the real world's cockpit, in the air, and works every switch that takes a button off the screen
## (PitSwitches): each has to do what the button did. Names of aircraft after --, otherwise all.
## godot --headless --path . --script res://tests/hud_switches_test.gd -- f16 uh60

const ALL := ["uh60", "uh1b", "uh1y", "ch47", "ah64", "mi8", "bo105", "ch53", "c130", "a10", "f16", "f15", "mig29", "tornado", "su24", "rf4", "su17", "f104", "mig21", "mig23"]
var fails := 0
var full: FullPit
var heli: Helicopter
var flying := false


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	_go.call_deferred()


func state(id: String) -> Variant:
	match id:
		"lights": return heli.lights_on
		"landing_light": return full.sys.landing_light
		"flares_auto": return heli.flares.auto
		"ir_jam": return heli.radar.ir_on
		"jam_auto": return heli.radar.jam_mode
		"gear": return heli.gear_target
		"flaps": return heli.wings().flap_target
		"air_brake": return heli.wings().air_brake_target
		"hover": return heli.hover.engaged
		"drag_chute": return heli.drag_chute.state
		"fire_ext": return heli.damage.bottles_left
		"door_cockpit_l": return heli.canopy_wanted()
		"door_rear": return heli._door_target.get(heli.DOORS.get("door_rear", ""), 0.0)
	return null


## Other switches of the same lights: these go off first, the button did them all.
const ALONGSIDE := {"ch47": {"anti_bot": 0, "lt_pos": "OFF"}, "mi8": {"ano": "OFF"}, "tornado": {"acoll": "OFF"}}


func wait(n: int) -> void:
	for i in n:
		if flying:                       # low and slow enough for a hover, a flap setting, a gear
			if heli.def.plane:
				if heli.fm.pos.y < 400.0: heli.fm.pos.y += 300.0
				heli.fm.vel = heli.fm.vel.normalized() * 62.0
			elif not heli.hover.engaged:
				heli.fm.vel = Vector3.ZERO
				if heli.fm.radar_alt_ft() < 150.0: heli.fm.pos.y += 30.0
		await physics_frame


## Every place the control has, one after the other, until the aircraft answers. Returns the places it took.
func work(id: String, control: String) -> bool:
	var it: Dictionary = full.sys.items[control]
	var was: Variant = state(id)
	if id == "lights":
		for k: String in ALONGSIDE.get(full.id, {}): full.sys.put(k, ALONGSIDE[full.id][k])
	var n: int = maxi((it.get("pos", []) as Array).size(), 2)
	for k in n + 1:
		full.touch._work(it, float(k % n))
		await wait(12)
		full.touch._let_go(it) if it["kind"] in ["button", "spot"] else null
		await wait(50)
		if state(id) != was: return true
	return false


## The firing handle: you look down at it, a finger finds it, and two pulls with the seat armed throw him out.
func eject(control: String) -> void:
	var it: Dictionary = full.pit.items.filter(func(i: Dictionary) -> bool: return i["id"] == control)[0]
	var at: Vector3 = full.pit.grab_point(it) - heli.def.cockpit_eye
	full.cam.look_to(atan2(-at.x, -at.z), atan2(at.y, Vector2(at.x, at.z).length()), 50.0)
	await wait(90)
	full.cam._process(0.0)               # as when a real finger comes: without it the jet can be some steps ahead of the camera
	var spot := full.cam.unproject_position(full.pit.global_transform * full.pit.grab_point(it))
	var hit := full.touch.find(spot)
	ok(hit == control, "eject: a finger on the handle finds %s (%s)" % [control, hit])
	full.sys.put("seat_arm", 0 if full.id == "a10" else 1)
	await wait(3)
	for k in 2:
		full.touch._work(it, 1.0)
		await wait(4)
		full.touch._let_go(it)
		await wait(4)
	ok(heli.crew_out.has("pilot"), "eject: two pulls and he is out")
	await wait(60)
	heli.controls.action.emit("crash_ok")
	await wait(30)


func _go() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false
	var ids := Array(OS.get_cmdline_user_args())
	GameSettings.aircraft_id = ids[0] if not ids.is_empty() else "uh60"
	if ids.is_empty(): ids = ALL
	change_scene_to_file("res://scenes/main.tscn")
	for i in 5: await process_frame
	full = current_scene.get_node("FullPit")
	heli = full.heli
	for id: String in ids:
		print(id)
		if heli.def.id != id:
			(current_scene.find_children("*", "FobService", true, false)[0] as FobService).swap_to.call(id)
			for i in 5: await process_frame
		ok(heli.def.full_pit == id, "has its full cockpit")
		ok(heli.controls.craft == ("jet" if heli.def.plane else "heli"), "has the %s layout" % heli.controls.craft)
		flying = false
		ok(heli.controls.in_pit.is_empty(), "from outside every button is there")
		full.cam.mode = HeliCamera.Mode.COCKPIT
		for i in 400:
			await physics_frame
			if full.shown: break
		await wait(120)
		ok(full.shown and heli.controls.gone("engine"), "in the cockpit ENGINE leaves the menu")
		var table: Dictionary = PitSwitches.TABLE[id]
		if table.has("door_cockpit_l"):
			full.sys.quick_start(0.0)
			await wait(200)
			full.sys.put("can_lock", "UNLOCK")       # the F-16's lock comes first
			ok(await work("door_cockpit_l", table["door_cockpit_l"]), "door_cockpit_l: %s does it" % table["door_cockpit_l"])
		var fm := heli.fm
		if heli.def.plane:
			heli.wings().start_flying(fm.pos + Vector3(900, 1200, 200), 40.0, 150.0)
			heli.gear_target = 1.0
		else:
			fm.pos.y += 60.0 - fm.radar_alt_ft() / HeliFlightModel.FT      # not 60 m more with every swap: auto hover has a ceiling
			fm.on_ground = false
		fm.engine_on = true
		fm.rpm = 1.0
		heli.controls.collective = 0.6
		flying = true
		await wait(120)
		for b: String in table:
			if not full.sys.items.has(table[b]):
				ok(false, "%s: no control %s" % [b, table[b]])
				continue
			if heli.controls.hidden_buttons.has(b):
				continue
			if b in ["fire_ext", "door_cockpit_l", "eject"]:
				continue
			ok(await work(b, table[b]), "%s: %s does it" % [b, table[b]])
		if table.has("fire_ext") and heli.damage.bottles_left > 0:
			heli.damage.zone(FullPit.ENGINES[0]).on_fire = true
			ok(full.touch.fire_control() != "", "an engine burns: LOOK becomes FIRE")
			var bottles: int = heli.damage.bottles_left
			for k in 3:
				var next := full.touch.fire_control()
				if next == "" or heli.damage.bottles_left < bottles: break
				if next == table["fire_ext"]:
					await work("fire_ext", next)
					break
				full.touch._work(full.sys.items[next], -0.2 if full.sys.items[next]["kind"] == "throttle" else 1.0 - full.sys.at(next))
				await wait(30)
			ok(heli.damage.bottles_left < bottles, "fire_ext: the handle, then %s empties a bottle" % table["fire_ext"])
		if table.has("eject"):
			await eject(table["eject"])
		full.cam.mode = HeliCamera.Mode.CHASE
		for i in 200:
			await physics_frame
			if not full.shown: break
		ok(heli.controls.in_pit.is_empty(), "outside again the buttons are back")
	print("FAILS: %d" % fails)
	quit(1 if fails > 0 else 0)
