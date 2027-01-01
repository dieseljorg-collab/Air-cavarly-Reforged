extends SceneTree
## Cargo in the C-130H on the Germany map: godot --headless --path . --script res://tests/cargo_test.gd
## Loaded at the base, dropped under parachutes, pulled out in a low pass, rolled off on the ground, and
## the ways it is refused.

const DT := 1.0 / 60.0
const KT := HeliFlightModel.KT
var fails := 0
var world: Node3D
var heli: Helicopter
var ops: CargoOps
var controls: TouchControls
var fm: PlaneFlightModel
var got: Array = []                  # [vehicle, place, intact]


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false          # neither is saved
	GameSettings.aircraft_id = "c130"
	MissionDirector.selected = ""
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _steps(seconds: float, each := Callable()) -> void:
	for i in int(seconds / DT):
		if each.is_valid():
			each.call()
		fm.step(DT)
		heli.global_transform = Transform3D(fm.basis, fm.pos)
		heli._animate(DT)
		ops._physics_process(DT)
		if i % 6 == 0:
			ops.note(ops._tracks.size() + i * DT)
			ops._process(DT)


func _h() -> float:
	return fm.pos.y - world.ground_height(fm.pos)


## In the air at `kt` with half flaps, `high` over `over`.
func _fly_at(over: Vector2, high: float, kt: float, hdg := 90.0) -> void:
	var p := Vector3(over.x, 0, over.y)
	world.settle_map(p)
	p.y = world.ground_height(p) + high
	fm.start_flying(p, hdg, kt / KT)
	fm.flap = 0.5
	fm.flap_target = 0.5
	fm.collective = 0.4


## Hands off, power for `kt`.
func _hold_speed(kt: float) -> void:
	fm.cyclic = Vector2.ZERO
	fm.collective = clampf(fm.collective + (kt - fm.airspeed_kt()) * 0.002 - 0.0, 0.1, 1.0)


func _base() -> void:
	heli._reset()
	fm.engine_on = true
	fm.rpm = 1.0
	fm.collective = 0.0
	_steps(0.5)


func _run() -> void:
	for i in 3:
		await process_frame
	paused = true
	heli = world.get_node("BlackHawk")
	ops = world.get_node("CargoOps")
	controls = heli.controls
	fm = heli.wings()
	fm.turbulence = 0.0
	fm.wind = Vector3.ZERO
	ops.delivered.connect(func(v: VehicleBrain, at: Vector3, intact: bool) -> void: got.append([v, at, intact]))
	_load()
	_parachutes()
	_vehicles()
	_low_pass()
	_ground()
	_other_aircraft()
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _load() -> void:
	_base()
	_check("the menu has CARGO and DROP ZONE", not controls.hidden_buttons.has("cargo") and not controls.hidden_buttons.has("dropzone"))
	for m in CargoOps.MANIFESTS.size():
		var length := 0.0
		for part: Array in CargoOps.MANIFESTS[m][1]:
			length += (2.0 * (SlingGear.LOADS[part[0]]["half"] as Vector2).y + CargoOps.GAP) * int(part[1])
			var there := ops.pool.vehicles.filter(func(v: VehicleBrain) -> bool: return v.kind == part[0] and v.team == SoldierBrain.FRIENDLY).size()
			_check("%s: %d x %s stand at the base" % [CargoOps.describe(m), part[1], part[0]], there >= int(part[1]))
		_check("  and %.1f m of it fit in the hold" % length, length < CargoOps.HOLD_BACK - CargoOps.HOLD_FRONT + 0.1)
	if ops.battle.fit_aboard() > 0:
		controls.action.emit("cargo")
		_steps(3.0)
		_check("no cargo while the troops sit in the hold", ops.chosen == -1 and ops.hold.is_empty())
		for s in ops.battle.soldiers:
			if s.state == SoldierBrain.State.RIDING:
				s.state = SoldierBrain.State.GUARD
	controls.action.emit("cargo")
	_steps(30.0)
	_check("six pallets of ammunition are loaded (%d, %.1f t)" % [ops.hold.size(), heli.cargo_kg / 1000.0], ops.hold.size() == 6 and is_equal_approx(heli.cargo_kg, 6000.0))
	var seats := heli.model.find_child("C130_Seats", true, false) as Node3D
	_check("the seats are folded away, no troops can board", not seats.visible and heli.hold_full)
	var apart := true
	for i in range(1, ops.hold.size()):
		var a: CargoLoad = ops.hold[i - 1]["load"]
		var b: CargoLoad = ops.hold[i]["load"]
		apart = apart and b.z - a.z >= a.half.y + b.half.y
	_check("they stand one behind the other", apart and ops.hold[0]["load"].z > CargoOps.HOLD_FRONT and ops.hold[-1]["load"].z + 0.62 < CargoOps.HOLD_BACK)
	var view := ops.pool.views[ops.hold[0]["v"].id] as Node3D
	var at := heli.global_transform.affine_inverse() * view.global_position
	_check("on the floor of the hold (%.2f m)" % at.y, absf(at.y - heli.def.cabin_floor - CargoLoad.PALLET) < 0.05 and absf(at.x) < 0.01)
	heli.set_ramp(false)
	_steps(6.0)
	controls.action.emit("cargo_drop")
	_check("the button opens a shut ramp first", not ops.dropping and heli._door_target["Ramp_Open"] == 1.0)


func _parachutes() -> void:
	got.clear()
	_fly_at(Vector2(-3000, 2500), 60.0, 130.0)
	_steps(6.0, _hold_speed.bind(130.0))
	_check("in the air the ramp stops level (%.2f)" % heli.ramp_open(), absf(heli.ramp_open() - heli.def.ramp_level) < 0.01)
	controls.action.emit("cargo_drop")
	_check("60 m is too low for parachutes", not ops.dropping and ops.problem().begins_with("TOO LOW"))
	_fly_at(Vector2(-3000, 2500), 180.0, 130.0)
	_steps(1.0, _hold_speed.bind(130.0))
	ops.zone = {"name": "TEST", "center": Vector2(ops._where().x + 300.0, ops._where().z)}
	_check("counts down to the drop zone: %s" % ops.cue(), ops.cue().begins_with("DROP IN"))
	while not ops.cue().begins_with("DROP NOW") and fm.pos.x < 0.0:
		_steps(0.1, _hold_speed.bind(130.0))
	controls.action.emit("cargo_drop")
	var t := 0.0
	while not ops.hold.is_empty() and t < 30.0:
		_steps(0.25, _hold_speed.bind(130.0))
		t += 0.25
	_check("all six are out in %.1f s, and the aeroplane is lighter" % t, ops.hold.is_empty() and t < 12.0 and heli.cargo_kg == 0.0)
	_steps(4.0, _hold_speed.bind(130.0))
	var l: CargoLoad = ops.out[0]["load"]
	_check("under a round canopy (%.2f) it comes down at %.1f m/s" % [l.fill, -l.vel.y], l.fill > 0.99 and l.airborne() and absf(-l.vel.y - CargoLoad.SINK) < 0.6)
	_steps(35.0, _hold_speed.bind(130.0))
	var intact := got.filter(func(g: Array) -> bool: return g[2]).size()
	var miss := 0.0
	var wide := 0.0
	for g in got:
		var d := Vector2(g[1].x, g[1].z) - (ops.zone["center"] as Vector2)
		miss += d.x / maxf(got.size(), 1.0)
		wide = maxf(wide, d.length())
	_check("six delivered, %d intact, the middle of them %d m from the smoke, all within %d m" % [intact, int(miss), int(wide)], got.size() == 6 and intact == 6 and absf(miss) < 45.0 and wide < 170.0)
	var stand := true
	for g in got:
		var v: VehicleBrain = g[0]
		stand = stand and not v.slung and absf(v.pos.y - world.ground_height(v.pos)) < 0.3
	_check("they stand on the ground", stand)
	_check("nothing is left in the air", ops.out.all(func(c: Dictionary) -> bool: return c["load"].state == CargoLoad.DOWN))
	ops.zone = {}


func _vehicles() -> void:
	got.clear()
	_base()
	ops.load_now(3)
	_check("two Humvees aboard (%.1f t)" % (heli.cargo_kg / 1000.0), ops.hold.size() == 2)
	heli.set_ramp(true)
	_fly_at(Vector2(-3000, 2500), 110.0, 130.0)
	_steps(6.0, _hold_speed.bind(130.0))
	_check("110 m is too low for a vehicle", ops.problem().begins_with("TOO LOW"))
	_fly_at(Vector2(-3000, 2500), 230.0, 130.0)
	_steps(0.5, _hold_speed.bind(130.0))
	var y0 := fm.pos.y
	controls.action.emit("cargo_drop")
	_steps(8.0, _hold_speed.bind(130.0))
	_check("both pulled out by their parachutes, the aeroplane kept its height (%+.0f m)" % (fm.pos.y - y0), ops.hold.is_empty() and absf(fm.pos.y - y0) < 40.0 and not fm.crashed)
	_steps(45.0, _hold_speed.bind(130.0))
	_check("both land whole on their wheels", got.size() == 2 and got.all(func(g: Array) -> bool: return g[2]))


func _low_pass() -> void:
	got.clear()
	_base()
	ops.load_now(4)
	heli.set_ramp(true)
	var s: Dictionary = GermanyLayout.strip
	var a: Vector2 = s["a"]
	var b: Vector2 = s["b"]
	var hdg := float(CargoOps._bearing(b - a))
	_fly_at(a + (b - a).normalized() * 60.0, 3.0, 125.0, hdg)
	_check("3 m over the strip is a low pass", ops.skimming())
	heli.anim.set_value("Ramp_Open", heli.def.ramp_level)
	_steps(0.05)
	controls.action.emit("cargo_drop")
	_check("green light: " + ops.problem(), ops.dropping)
	var keep := func() -> void:
		_hold_speed(125.0)
		var over: float = _h() - 3.0
		fm.cyclic.y = clampf(over * 0.12 + fm.vel.y * 0.08, -1.0, 1.0)
	_steps(9.0, keep)
	_check("everything is pulled out one after the other (%d left, %.1f m up)" % [ops.hold.size(), _h()], ops.hold.is_empty() and not fm.crashed)
	fm.cyclic.y = -0.5
	fm.collective = 1.0
	_steps(14.0)
	var good := got.filter(func(g: Array) -> bool: return g[2]).size()
	_check("%d loads slid to a stop, %d whole" % [got.size(), good], got.size() == 5 and good == 5)
	var way := (b - a).normalized()
	var off := 0.0
	for g in got:
		off = maxf(off, absf((Vector2(g[1].x, g[1].z) - a).cross(way)))
	_check("still on the concrete (%.1f m off the middle)" % off, off < 15.0)


func _ground() -> void:
	got.clear()
	_base()
	ops.load_now(2)
	heli.set_ramp(true)
	_steps(7.0)
	_check("standing, the ramp is on the ground", heli.ramp_open() > 0.99)
	controls.action.emit("cargo_drop")
	_steps(12.0)
	_check("standing still only one load comes off (%d left)" % ops.hold.size(), ops.hold.size() == 5)
	_check("and it is whole", got.size() == 1 and got[0][2])
	var view := ops.pool.views[got[0][0].id] as Node3D
	var where := heli.global_transform.affine_inverse() * view.global_position
	_check("clear of the ramp (%.1f m aft)" % where.z, where.z - 0.62 > ops.ramp_end() - 0.3)
	# taxi ahead
	_steps(16.0, func() -> void: fm.collective = 0.35 if fm.vel.length() < 7.0 else 0.06)
	_check("rolling, the rest follow (%d left)" % ops.hold.size(), ops.hold.is_empty())
	fm.collective = 0.0
	_steps(6.0)
	var whole := got.filter(func(g: Array) -> bool: return g[2]).size()
	_check("six loads in a row down the runway, %d whole" % whole, got.size() == 6 and whole == 6)
	var close := INF
	for i in got.size():
		for k in i:
			close = minf(close, (got[i][1] as Vector3).distance_to(got[k][1]))
	_check("none on top of another (%.1f m apart)" % close, close > 1.3)
	# they go back into the hold from where they were left
	_base()
	ops.load_now(0)
	_check("delivered loads are fetched back when the next are wanted", ops.hold.size() == 6)
	heli._reset()
	_check("RESET puts the cargo back at the base", ops.hold.is_empty() and heli.cargo_kg == 0.0 and not heli.hold_full
		and ops.pool.vehicles.all(func(v: VehicleBrain) -> bool: return not v.slung))


func _other_aircraft() -> void:
	ops.load_now(0)
	heli.change_aircraft(AircraftDef.by_id("ch53"))
	_check("another aircraft has no such cargo menu, and the cargo is home", controls.hidden_buttons.has("cargo") and ops.hold.is_empty()
		and not controls.weapon_buttons.has("cargo_drop") and ops.pool.vehicles.all(func(v: VehicleBrain) -> bool: return not v.slung))
