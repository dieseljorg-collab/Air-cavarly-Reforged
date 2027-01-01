extends SceneTree
## Headless check of the weather: godot --headless --path . --script res://tests/weather_test.gd

func _init() -> void:
	var fails := 0
	# presets and the menu cycle
	for id in WeatherDef.ORDER:
		var w := WeatherDef.resolve(id, 42)
		fails += _check("%s resolves to a real preset (%s)" % [id, w["id"]], WeatherDef.PRESETS.has(w["id"]))
	fails += _check("menu cycles through every setting and back", _cycle_ok())
	# co-op: the same id and seed give every phone the same weather
	var a := WeatherDef.resolve("random", 1234)
	var b := WeatherDef.resolve("random", 1234)
	fails += _check("same id and seed: same weather", a["id"] == b["id"] and is_equal_approx(a["wind_from"], b["wind_from"]) and is_equal_approx(a["wind"], b["wind"]))
	var seen := {}
	for s in 40:
		seen[WeatherDef.pick("random", s)] = true
	fails += _check("RANDOM rolls every preset (%d)" % seen.size(), seen.size() == WeatherDef.PRESETS.size())
	# wind direction: a north-west wind blows towards the south-east (+X east, +Z south)
	var nw := WeatherDef.wind_vector({"wind_from": 315.0, "wind": 10.0})
	fails += _check("wind from 315 blows south-east (%s)" % nw, nw.x > 6.0 and nw.z > 6.0)
	fails += _check("report says where it comes from (%s)" % WeatherDef.report(nw), WeatherDef.report(nw) == "320/19" or WeatherDef.report(nw) == "310/19")
	fails += _check("north wind reports 360", WeatherDef.report(WeatherDef.wind_vector({"wind_from": 0.0, "wind": 5.0})).begins_with("360/"))
	fails += _check("calm", WeatherDef.report(Vector3.ZERO) == "CALM")
	# brownout: low, slow and on power over dirt; nothing high up, fast, on water or idle
	var d := 16.4
	var hover := WeatherDef.brownout(4.0, d, 0.5, 0.0, 1.0, 1.0)
	fails += _check("hovering at 4 m over dirt in a dust storm browns out (%.2f)" % hover, hover > 0.9)
	fails += _check("none at 40 m", WeatherDef.brownout(40.0, d, 0.5, 0.0, 1.0, 1.0) == 0.0)
	fails += _check("none over water", WeatherDef.brownout(4.0, d, 0.5, 0.0, 0.0, 1.0) == 0.0)
	fails += _check("none with the collective down", WeatherDef.brownout(4.0, d, 0.05, 0.0, 1.0, 1.0) == 0.0)
	fails += _check("less when passing fast", WeatherDef.brownout(4.0, d, 0.5, 30.0, 1.0, 1.0) < hover * 0.5)
	fails += _check("less on a clear day than in a storm", WeatherDef.brownout(4.0, d, 0.5, 0.0, 1.0, 0.55) < hover)
	fails += _check("visibility sets fog: 900 m is thicker than 9 km", WeatherDef.fog_density(900.0) > WeatherDef.fog_density(9000.0) * 5.0)

	# winter: three weathers with snow on the ground, and what the land is made of then
	var snowy := WeatherDef.PRESETS.keys().filter(func(id: String) -> bool: return WeatherDef.winter(WeatherDef.resolve(id, 1)))
	fails += _check("WINTER, SNOWFALL and BLIZZARD have snow on the ground %s" % [snowy], snowy == ["winter", "snow", "blizzard"])
	var code := "shader_type spatial;\n#ifdef SNOW\n#endif"
	Winter.on = false
	var bare := MeshBatch.new()
	bare.box(Vector3.ZERO, Vector3.ONE, Color.BLACK)
	fails += _check("no winter: shaders and roofs as they were", Winter.shader(code) == code and bare.cols[0] == Color.BLACK)
	Winter.on = true
	var white := MeshBatch.new()
	white.box(Vector3.ZERO, Vector3.ONE, Color.BLACK)
	fails += _check("winter: snow on top of a box, not on its sides", white.cols[0].r > 0.6 and white.cols[6].r < 0.1)
	var swept := MeshBatch.new()
	swept.snow = false
	swept.box(Vector3.ZERO, Vector3.ONE, Color.BLACK)
	fails += _check("a swept pad stays bare", swept.cols[0] == Color.BLACK)
	fails += _check("winter: the shaders draw snow", Winter.shader(code).contains("#define SNOW"))
	Winter.on = false
	# falling snow stays still in the world while the camera moves, and keeps out of the aircraft
	var eye := Transform3D(Basis.IDENTITY, Vector3(14000, 300, -9000))
	var fall := Snowfall.new()
	fall.setup(1.0, Vector3.ZERO)
	var flake := Vector3(0.3, 0.6, 0.2)
	var where := func() -> Vector3:
		var s: Vector3 = fall._mat.get_shader_parameter("shift")
		var f := (flake + s).posmod(1.0) - Vector3.ONE * 0.5
		return fall.position + f * Snowfall.BOX
	fall.follow(eye, 0.0)
	var f0: Vector3 = where.call()
	eye.origin += Vector3(0.5, 0.0, 0.5)
	fall.follow(eye, 0.0)
	fails += _check("a flake stays where it is as the camera moves (%.3f m)" % f0.distance_to(where.call()), f0.distance_to(where.call()) < 0.02)
	fall.follow(eye, 0.1)
	fails += _check("and falls", absf(f0.y - (where.call() as Vector3).y - Snowfall.FALL * 0.1) < 0.02)
	for id: String in ["uh60", "ch47", "c130"]:
		var c := Snowfall.cabin(AircraftDef.by_id(id))
		fails += _check("no snow inside the %s (%.1f x %.1f x %.1f m)" % [id, c.x * 2, c.y, c.z * 2], c.x >= 1.1 and c.x < 25.0 and c.z >= 4.0)
	fall.free()

	# the wind moves the aircraft: hands off in a hover, it drifts downwind
	var storm := WeatherDef.resolve("dust", 7)
	var wv := WeatherDef.wind_vector(storm)
	var fm := _flying(Vector3(0, 80, 0))
	fm.wind = wv
	fm.turbulence = 0.0
	for i in 60 * 20:
		fm.step(1.0 / 60.0)
	var drift := Vector3(fm.pos.x, 0, fm.pos.z)
	fails += _check("hands off, it drifts downwind (%.0f m, %.0f deg off the wind)" % [drift.length(), rad_to_deg(drift.angle_to(wv))],
		drift.length() > 40.0 and drift.angle_to(wv) < deg_to_rad(45.0))
	fails += _check("carried along, its airspeed is less than the wind (%.0f kt air, %.0f kt wind)" % [fm.airspeed_kt(), wv.length() * HeliFlightModel.KT],
		fm.airspeed_kt() < wv.length() * HeliFlightModel.KT * 0.8)
	# auto hover still holds its spot in the storm with gusts
	var fm2 := _flying(Vector3(0, 40, 0))
	fm2.wind = wv
	fm2.turbulence = float(storm["turbulence"])
	var ap := AutoHover.new()
	fails += _check("auto hover engages in the storm", ap.engage(fm2) == "")
	var worst := 0.0
	for i in 60 * 40:
		ap.step(fm2, 1.0 / 60.0)
		fm2.step(1.0 / 60.0)
		if i > 60 * 15:
			worst = maxf(worst, ap.drift(fm2))
	fails += _check("auto hover holds within 6 m in a %.0f kt dust storm (worst %.1f m)" % [wv.length() * HeliFlightModel.KT, worst],
		ap.engaged and not fm2.crashed and worst < 6.0)

	# door-gun rounds drift with the wind
	var calm := _shoot(Vector3.ZERO)
	var windy := _shoot(Vector3(10, 0, 0))
	fails += _check("rounds drift downwind (%.1f m at 600 m)" % (windy.x - calm.x), windy.x - calm.x > 1.0)
	Bullets.wind = Vector3.ZERO

	# settings remember the choice
	GameSettings.file = "user://weather_test_settings.cfg"
	GameSettings.set_weather("low_cloud")
	GameSettings.weather_id = ""
	GameSettings.load_settings()
	fails += _check("setting is saved", GameSettings.weather() == "low_cloud")
	GameSettings.weather_id = "nonsense"
	fails += _check("unknown setting falls back to clear", GameSettings.weather() == "clear")
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://weather_test_settings.cfg"))

	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _cycle_ok() -> bool:
	var id: String = WeatherDef.ORDER[0]
	var seen := []
	for i in WeatherDef.ORDER.size():
		seen.append(id)
		id = WeatherDef.next(id)
	return id == WeatherDef.ORDER[0] and seen.size() == WeatherDef.ORDER.size()


## Where a 7.62 round fired level to the north is after flying 600 m, in `wind`.
func _shoot(wind: Vector3) -> Vector3:
	Bullets.wind = wind
	var b := Bullets.new()
	b.ground_height = func(_p: Vector3) -> float: return -1000.0
	b.fire(Vector3(0, 100, 0), Vector3.FORWARD, Vector3.ZERO, false, "762x51")
	var p := Vector3.ZERO
	for i in 400:
		b.step(1.0 / 120.0)
		if b.count() == 0:
			break
		p = b._pos[0]
		if -p.z > 600.0:
			break
	b.free()
	return p


func _flying(at: Vector3) -> HeliFlightModel:
	var fm := HeliFlightModel.new()
	fm.ground_height = func(_p: Vector3) -> float: return 0.0
	fm.reset(at)
	fm.engine_on = true
	fm.rpm = 1.0
	fm.on_ground = false
	fm.collective = 0.5
	fm._thrust_frac = 0.5
	return fm


func _check(what: String, ok: bool) -> int:
	print(("ok   " if ok else "FAIL ") + what)
	return 0 if ok else 1
