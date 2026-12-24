extends SceneTree
## The vehicle drill on the Germany map: godot --headless --path . --script res://tests/vehicle_drill_test.gd
## The line at the airfield is there and nobody mans it; the drill drives the four vehicles out and
## home again, the tank and the BMP hit the hulks, the rockets and shells land on the empty fields.

const DT := 1.0 / 30.0
var fails := 0


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.map_id = "germany"      # not saved
	MissionDirector.selected = ""
	_main.call_deferred()


func _main() -> void:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 3:
		await process_frame
	var drill: VehicleDrill = world.get_node("VehicleDrill")
	var battle: Battlefield = world.get_node("Battlefield")
	var pool := battle.motor_pool
	for n in [drill, battle, pool, pool.ground_fire]:
		n.set_process(false)
		n.set_physics_process(false)
	_check("six vehicles in line, three hulks, no crews", drill.line.size() == 6 and drill.hulks.size() == 3
		and pool.vehicles.all(func(v: VehicleBrain) -> bool: return v.drill and v.occupants().is_empty()))
	var controls: TouchControls = battle.controls
	_check("the menu offers it", not controls.hidden_buttons.has("drill"))
	var blasts := []
	battle.blast.connect(func(at: Vector3) -> void: blasts.append(at))
	for go in 2:
		blasts.clear()
		controls.action.emit("drill")
		_check("it starts", drill.running())
		var t := 0.0
		var closest := INF
		var far := 0.0
		while drill.running() and t < 260.0:
			t += DT
			drill._physics_process(DT)
			pool.update(DT)
			battle._update_in_flight(DT)
			if int(t / DT) % 10 == 0:
				for v in pool.vehicles:
					pool.views[v.id].sync(DT * 10)
				for a: VehicleBrain in drill.line.values():
					far = maxf(far, Vector2(a.pos.x, a.pos.z).length())
					for b: VehicleBrain in drill.line.values():
						if a.id < b.id:
							closest = minf(closest, a.pos.distance_to(b.pos))
		_check("round %d: over in %.0f s" % [go + 1, t], not drill.running() and t < 200.0)
		for i in int(30.0 / DT):
			pool.update(DT)
			battle._update_in_flight(DT)
		_check("they went round the airfield (%.0f m) without touching (%.1f m)" % [far, closest], far > 180.0 and far < 320.0 and closest > 6.0)
		for kind: String in drill.line:
			var v: VehicleBrain = drill.line[kind]
			_check("%s is home (%.1f m, %.0f deg off)" % [kind, v.pos.distance_to(v.home), rad_to_deg(absf(angle_difference(v.heading, VehicleDrill.WEST)))],
				v.pos.distance_to(v.home) < 4.5 and absf(angle_difference(v.heading, VehicleDrill.WEST)) < 0.5)
		_check("the hulks are hit %s" % [drill.hulks.map(func(v: VehicleBrain) -> bool: return v.destroyed)], drill.hulks.all(func(v: VehicleBrain) -> bool: return v.destroyed))
		var there := blasts.filter(func(p: Vector3) -> bool: return Vector2(p.x, p.z).distance_to(VehicleDrill.IMPACT) < 160.0)
		_check("45 rounds on the fields (%d), nothing near the base" % there.size(), there.size() == 45
			and blasts.all(func(p: Vector3) -> bool: return Vector2(p.x, p.z).length() > 800.0))
	print("vehicle_drill_test: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	fails += int(not ok)
