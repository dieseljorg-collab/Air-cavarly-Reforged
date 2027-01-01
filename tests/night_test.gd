extends SceneTree
## Headless check of dusk and night: godot --headless --path . --script res://tests/night_test.gd

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	preload("res://tests/sample_missions.gd").add()
	# presets and the menu cycle
	for id in TimeOfDay.ORDER:
		var t := TimeOfDay.resolve(id, 7)
		_check("%s resolves to a real preset (%s)" % [id, t["id"]], TimeOfDay.PRESETS.has(t["id"]))
	var id := TimeOfDay.DEFAULT
	for i in TimeOfDay.ORDER.size():
		id = TimeOfDay.next(id)
	_check("TIME cycles through every setting and back", id == TimeOfDay.DEFAULT)
	var seen := {}
	for s in 20:
		seen[TimeOfDay.pick("random", s)] = true
	_check("RANDOM rolls day, dusk and night (%d)" % seen.size(), seen.size() == 3)
	_check("unknown id falls back to day", TimeOfDay.pick("noon") == "day")

	# how far the enemy sees you
	var day := TimeOfDay.resolve("day")
	var dusk := TimeOfDay.resolve("dusk")
	var night := TimeOfDay.resolve("night")
	_check("day: full range", TimeOfDay.enemy_range(day, false, false, false) == 1.0)
	var dark := TimeOfDay.enemy_range(night, false, false, false)
	var nav := TimeOfDay.enemy_range(night, true, false, false)
	_check("night, lights off: under half (%.2f)" % dark, dark < 0.5)
	_check("night, nav lights give you away a bit (%.2f)" % nav, nav > dark and nav < 1.0)
	_check("night, landing light: seen like by day", TimeOfDay.enemy_range(night, false, true, false) == 1.0)
	_check("night, under a flare: seen like by day", TimeOfDay.enemy_range(night, false, false, true) == 1.0)
	_check("dusk is between (%.2f)" % TimeOfDay.enemy_range(dusk, false, false, false),
		TimeOfDay.enemy_range(dusk, false, false, false) > dark and TimeOfDay.enemy_range(dusk, false, false, false) < 1.0)
	_check("flare dark before it pops", TimeOfDay.flare_strength(-1.0) == 0.0)
	_check("flare full in the middle", TimeOfDay.flare_strength(TimeOfDay.FLARE_BURN * 0.5) == 1.0)
	_check("flare out after it burns", TimeOfDay.flare_strength(TimeOfDay.FLARE_BURN + 1.0) == 0.0)

	# missions: one is always flown at night, the others at the player's setting
	MissionDirector.selected = "t_night"
	_check("a mission can be a night mission", MissionDirector.mission_time() == "night")
	GameSettings.time_id = "day"
	_check("the mission's time beats the setting", NightWorld.choose()["id"] == "night")
	MissionDirector.selected = "t_assault"
	_check("other missions: the player's setting", MissionDirector.mission_time() == "" and NightWorld.choose()["id"] == "day")
	MissionDirector.selected = ""

	# the setting is saved
	var path := "user://night_test_settings.cfg"
	GameSettings.time_id = "dusk"
	GameSettings.save_settings(path)
	GameSettings.time_id = ""
	GameSettings.load_settings(path)
	_check("TIME saved and loaded", GameSettings.time_of_day() == "dusk")
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))

	# the node: day changes nothing
	var env := _env()
	var sun := DirectionalLight3D.new()
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	root.add_child(sun)
	var nd := NightWorld.new()
	root.add_child(nd)
	nd.setup(TimeOfDay.resolve("day"), env, sun, null, null)
	_check("day: sun and sky as they were", is_equal_approx(sun.light_energy, 1.15) and sun.shadow_enabled and not env.glow_enabled)
	nd.queue_free()

	# night: dark sky, the moon without shadows, glowing tracers
	var top_before := (env.sky.sky_material as ProceduralSkyMaterial).sky_top_color
	var nw := NightWorld.new()
	nw.name = "Night"
	root.add_child(nw)
	nw.setup(night, env, sun, null, null)
	var top := (env.sky.sky_material as ProceduralSkyMaterial).sky_top_color
	_check("night sky is dark (%s)" % top, top.get_luminance() < top_before.get_luminance() * 0.2)
	_check("moon: weak, no shadow pass", sun.light_energy < 0.3 and not sun.shadow_enabled)
	_check("tracers drawn thicker", Bullets.night_glow > 1.5)

	# the aircraft: menu items, flares, landing light and what the enemy sees
	var heli := Helicopter.new()
	root.add_child(heli)
	var controls := TouchControls.new()
	root.add_child(controls)
	heli.attach_controls(controls)
	_check("night items hidden by day", controls.hidden_buttons.has("nvg") and controls.hidden_buttons.has("illum"))
	nw.attach(heli, controls, root)
	await process_frame
	_check("night items shown at night", not controls.hidden_buttons.has("nvg") and not controls.hidden_buttons.has("landing_light") and not controls.hidden_buttons.has("illum"))
	heli.lights_on = false
	heli.fm.reset(Vector3(0, 100, 0))
	heli.global_position = Vector3(0, 100, 0)
	var r_dark := nw.enemy_range(heli)
	controls.action.emit("landing_light")
	_check("landing light on", nw.landing_light_on and nw.enemy_range(heli) == 1.0 and r_dark < 0.5)
	controls.action.emit("landing_light")
	controls.action.emit("nvg")
	_check("NVG on: picture brightened and the goggle pass shown", nw.nvg_on and env.tonemap_exposure > 4.0 and nw._nvg_rect.visible)
	await process_frame
	var strobe: Node3D = heli.get_node_or_null("IRStrobe")
	_check("our aircraft has an IR strobe", strobe != null)
	controls.action.emit("nvg")
	_check("NVG off: exposure back", not nw.nvg_on and absf(env.tonemap_exposure - 1.05) < 0.01 and not nw._nvg_rect.visible)
	for i in TimeOfDay.FLARES:
		controls.action.emit("illum")
	_check("four flares fired", nw.flares.size() == TimeOfDay.FLARES and nw.flares_left == 0)
	_check("no fifth flare", not nw.fire_flare())
	_check("label says none left", controls.labels.get("illum", "") == "NO FLARES")
	# the oldest is cut short so only a few flare lights burn at once (phones)
	_check("oldest flare cut short", float(nw.flares[0]["age"]) > TimeOfDay.FLARE_BURN - 2.0)
	# let them pop and hang over us
	for f in nw.flares:
		f["pos"] = Vector3(0, 250, 0)
		f["age"] = 5.0
	_check("under the flare the enemy sees us", nw.under_flare(heli.global_position) and nw.enemy_range(heli) == 1.0)
	nw.rearm()
	_check("FOB reloads the flares", nw.flares_left == TimeOfDay.FLARES)

	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _env() -> Environment:
	var env := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.25, 0.45, 0.78)
	sky.sky_material = mat
	env.sky = sky
	env.tonemap_exposure = 1.05
	env.fog_light_color = Color(0.68, 0.74, 0.82)
	return env


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1
