extends SceneTree
## Fuel management: godot --headless --path . --script res://tests/fuel_test.gd
## 1. FuelPlan maths: burn by power drawn, endurance, bingo, fuel loads, the settings switch.
## 2. Every aircraft's endurance at the GAME scale is long enough to fight and short enough to
##    need a trip home (about 10-30 minutes at cruise power).
## 3. In flight: the tanks go down with the power pulled, the aircraft gets lighter, BINGO and
##    FUEL LOW come on, the tanks run dry, both engines flame out, the auto hover lets go and
##    the rotor keeps turning in an autorotation with the lever down.
## 4. At the FOB the crew fills to the chosen fuel load (or drains down to it).

const DT := 1.0 / 30.0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var fails := 0
	fails += _maths()
	fails += _endurance()
	fails += _settings()
	fails += _flight()
	fails += _fob_loads()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


# --- 1 -------------------------------------------------------------------------------------
func _maths() -> int:
	var fails := 0
	fails += _check("idle burn is a quarter of cruise", is_equal_approx(FuelPlan.burn_factor(0.0, 1.0, 1.0), FuelPlan.IDLE))
	fails += _check("cruise collective burns 1x", is_equal_approx(FuelPlan.burn_factor(FuelPlan.CRUISE_COLLECTIVE, 1.0, 1.0), 1.0))
	fails += _check("full collective burns 1.6x", is_equal_approx(FuelPlan.burn_factor(1.0, 1.0, 1.0), FuelPlan.MAX))
	fails += _check("dead engines burn nothing", FuelPlan.burn_factor(0.7, 1.0, 0.0) == 0.0)
	fails += _check("one engine out burns about half", absf(FuelPlan.burn_factor(0.55, 1.0, 0.5) - 0.5) < 0.01)
	fails += _check("endurance 1000 kg at 0.5 kg/s = 2000 s", is_equal_approx(FuelPlan.endurance_s(1000.0, 0.5), 2000.0))
	fails += _check("endurance with nothing burning is endless", FuelPlan.endurance_s(100.0, 0.0) == INF)
	var near := FuelPlan.bingo_kg(500.0, 60.0, 0.8, 1100.0)
	var far := FuelPlan.bingo_kg(6000.0, 60.0, 0.8, 1100.0)
	fails += _check("bingo grows with the way home (%d kg at 0.5 km, %d kg at 6 km)" % [int(near), int(far)], far > near + 50.0)
	fails += _check("bingo keeps a reserve above FUEL LOW (>= 15 %% of the tanks)", FuelPlan.bingo_kg(0.0, 60.0, 0.8, 1100.0) >= 165.0)
	fails += _check("no bingo with fuel use off", FuelPlan.bingo_kg(6000.0, 60.0, 0.0, 1100.0) == 0.0)
	fails += _check("loads cycle 100 -> 75 -> 50 -> 100", FuelPlan.next_load(1.0) == 0.75 and FuelPlan.next_load(0.75) == 0.5 and FuelPlan.next_load(0.5) == 1.0)
	fails += _check("clock 754 s = 12:34 (%s)" % FuelPlan.clock(754.0), FuelPlan.clock(754.0) == "12:34")
	return fails


# --- 2 -------------------------------------------------------------------------------------
func _endurance() -> int:
	var fails := 0
	print("aircraft        fuel kg  burn kg/s  game cruise  realistic")
	for id in AircraftDef.ORDER:
		var d := AircraftDef.by_id(id)
		var dm := HeliDamageModel.from_file(d.damage_path)
		var game := FuelPlan.endurance_s(dm.fuel_capacity, dm.fuel_burn * FuelPlan.SCALES["game"])
		var real := FuelPlan.endurance_s(dm.fuel_capacity, dm.fuel_burn)
		print("%-15s %7d  %9.3f  %11s  %9s" % [id, int(dm.fuel_capacity), dm.fuel_burn, FuelPlan.clock(game), FuelPlan.clock(real)])
		fails += _check("%s lasts 8-35 min at cruise in GAME" % id, game > 8.0 * 60.0 and game < 35.0 * 60.0)
	return fails


# --- settings ------------------------------------------------------------------------------
func _settings() -> int:
	var fails := 0
	var path := "user://fuel_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var old_file := GameSettings.file
	GameSettings.file = path
	GameSettings.load_settings()
	GameSettings.fuel_id = ""
	fails += _check("GAME fuel use by default", GameSettings.fuel() == "game")
	GameSettings.set_fuel("realistic")
	GameSettings.fuel_id = ""
	GameSettings.load_settings()
	fails += _check("REALISTIC kept in the settings file", GameSettings.fuel() == "realistic")
	GameSettings.apply_fuel()
	fails += _check("REALISTIC burns at the real rate", FuelPlan.scale == 1.0)
	GameSettings.set_fuel("off")
	GameSettings.apply_fuel()
	fails += _check("OFF burns nothing", FuelPlan.scale == 0.0)
	GameSettings.set_fuel("game")
	GameSettings.apply_fuel()
	fails += _check("GAME burns 6x", FuelPlan.scale == 6.0)
	GameSettings.file = old_file
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	return fails


# --- 3 -------------------------------------------------------------------------------------
func _flight() -> int:
	var fails := 0
	FuelPlan.scale = FuelPlan.SCALES["game"]
	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	heli.def = AircraftDef.by_id("uh60")
	world.add_child(heli)
	var fob := FobService.new()
	world.add_child(fob)
	fob.setup(heli, null, null)
	for n in [heli, fob]:
		n.set_process(false)
		n.set_physics_process(false)
	var fm := heli.fm
	var dm := heli.damage
	var full_mass := heli.fuel_mass()
	# 4 km out, flying level at hover power
	_airborne(heli, Vector3(0, 150, -4000))
	fm.collective = 0.55
	var f0 := dm.fuel
	_run(heli, fob, 10.0)
	var used := f0 - dm.fuel
	var want := dm.fuel_burn * FuelPlan.scale * 10.0
	fails += _check("10 s at cruise power burns %.1f kg (expected about %.1f)" % [used, want], absf(used - want) < want * 0.2)
	fails += _check("lighter by what it burnt (%.0f -> %.0f kg)" % [full_mass, fm.mass], absf((full_mass - fm.mass) - used) < 1.0)
	fails += _check("bingo set from 4 km out (%d kg)" % int(dm.bingo), dm.bingo > dm.fuel_capacity * HeliDamageModel.LOW_FUEL)
	# more power, more burn
	_airborne(heli, Vector3(0, 150, -4000))
	fm.collective = 0.9
	f0 = dm.fuel
	_run(heli, fob, 10.0)
	fails += _check("pulling 0.9 collective burns more (%.1f kg vs %.1f)" % [f0 - dm.fuel, used], f0 - dm.fuel > used * 1.2)

	# just above bingo: BINGO FUEL once, the caution on the panel
	_airborne(heli, Vector3(0, 150, -4000))
	fm.collective = 0.55
	fob.step(DT)
	dm.fuel = dm.bingo + 2.0
	var events := _run(heli, fob, 6.0)
	fails += _check("BINGO FUEL called", _types(events).count("bingo") == 1)
	fails += _check("BINGO FUEL on the caution panel", _warn(dm, fm, "BINGO FUEL"))
	# just above FUEL LOW
	dm.fuel = dm.fuel_capacity * HeliDamageModel.LOW_FUEL + 2.0
	events = _run(heli, fob, 6.0)
	fails += _check("FUEL LOW called", _types(events).has("fuel_low"))
	fails += _check("FUEL LOW (red) on the caution panel", _warn(dm, fm, "FUEL LOW"))

	# dry tanks with the auto hover on: flame-out, hover lets go, the rotor runs down
	_airborne(heli, Vector3(0, 60, -4000))
	fm.vel = Vector3.ZERO
	fm.collective = 0.55
	fails += _check("auto hover engages for the test", heli.hover.engage(fm) == "")
	dm.fuel = 1.0
	events = _run(heli, fob, 2.0)
	fails += _check("FUEL EXHAUSTED called", _types(events).has("fuel_out"))
	fails += _check("engines flamed out", not fm.engine_on and fm.power_available == 0.0)
	fails += _check("auto hover let go", not heli.hover.engaged)
	# lever down: the air coming up through the disc keeps the rotor turning
	fm.pos.y = 600.0
	fm.collective = 0.1
	var lowest := 9.0
	for i in int(20.0 / DT):
		heli._physics_process(DT)
		if i > int(6.0 / DT) and not fm.on_ground:
			lowest = minf(lowest, fm.rpm)
	fails += _check("autorotation holds the rotor up (lowest %d %%, sinking %d ft/min)" % [int(lowest * 100), int(-fm.vertical_speed_fpm())],
		lowest > 0.75 or fm.on_ground)
	# no fuel: the engines won't come back
	fm.engine_on = true
	_run(heli, fob, 1.0)
	fails += _check("no power with empty tanks", fm.power_available == 0.0)
	world.queue_free()
	return fails


# --- 4 -------------------------------------------------------------------------------------
func _fob_loads() -> int:
	var fails := 0
	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	heli.def = AircraftDef.by_id("uh60")
	world.add_child(heli)
	var fob := FobService.new()
	world.add_child(fob)
	fob.setup(heli, null, null)
	for n in [heli, fob]:
		n.set_process(false)
		n.set_physics_process(false)
	var dm := heli.damage
	var c := dm.fuel_capacity
	# a 50 % load: the crew drains the full tanks down to half
	heli.set_fuel_load(0.5)
	_run(heli, fob, 20.0)
	fails += _check("50 %% load: drained to %d / %d kg" % [int(dm.fuel), int(c)], absf(dm.fuel - c * 0.5) < 1.0)
	fails += _check("lighter on a 50 %% load (%d kg)" % int(heli.fuel_mass()), heli.fuel_mass() < float(heli.def.flight["mass"]) - c * 0.45)
	# back to full: an almost dry aircraft fills up in the refuel time
	heli.set_fuel_load(1.0)
	heli.fm.on_ground = false
	fob.step(DT)
	heli.fm.on_ground = true
	dm.fuel = c * 0.05
	_run(heli, fob, FobService.SETTLE + FobService.REFUEL_TIME + 1.0)
	fails += _check("refilled to full in %d s (%d / %d kg)" % [int(FobService.REFUEL_TIME), int(dm.fuel), int(c)], dm.fuel >= c - 0.5)
	# the load carries over to another aircraft and to a restart
	heli.set_fuel_load(0.75)
	heli.change_aircraft(AircraftDef.by_id("uh1b"))
	fails += _check("swapped aircraft starts on the 75 %% load (%d / %d kg)" % [int(heli.damage.fuel), int(heli.damage.fuel_capacity)],
		absf(heli.damage.fuel - heli.damage.fuel_capacity * 0.75) < 1.0)
	world.queue_free()
	return fails


func _airborne(heli: Helicopter, at: Vector3) -> void:
	heli.fm.reset(at)
	heli.fm.on_ground = false
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.hover.disengage()


func _run(heli: Helicopter, fob: FobService, seconds: float) -> Array:
	var events := []
	var got := func(e: Dictionary) -> void: events.append(e)
	heli.damage_event.connect(got)
	for i in int(seconds / DT):
		# hold height so the test stays in the air
		heli.fm.pos.y = maxf(heli.fm.pos.y, 50.0) if heli.fm.engine_on else heli.fm.pos.y
		heli._physics_process(DT)
		fob.step(DT)
	heli.damage_event.disconnect(got)
	return events


func _types(events: Array) -> Array:
	return events.map(func(e: Dictionary) -> String: return e["type"])


func _warn(dm: HeliDamageModel, fm: HeliFlightModel, text: String) -> bool:
	for w in dm.warnings(fm):
		if String(w[0]) == text:
			return true
	return false


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
