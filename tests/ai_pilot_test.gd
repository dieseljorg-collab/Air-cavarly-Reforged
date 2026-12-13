extends SceneTree
## The computer pilot flies a real flight model: godot --headless --path . --script res://tests/ai_pilot_test.gd
## Mi-8: starts up, takes off to a hover, flies 2.5 km over a hill at its height, stops over the
## point, and lands on a pad. Also checks it never touches the ground on the way.

const DT := 1.0 / 60.0
var fails := 0


func _check(name: String, ok: bool) -> void:
	print(("PASS " if ok else "FAIL ") + name)
	if not ok:
		fails += 1


func _init() -> void:
	for id in ["mi8", "uh60"]:
		_fly(AircraftDef.by_id(id))
	print("ai pilot test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _fly(d: AircraftDef) -> void:
	print("== ", d.display_name)
	var fm := HeliFlightModel.new()
	fm.configure(d.flight)
	fm.turbulence = 0.0
	# a 180 m hill half way to the target
	fm.ground_height = func(p: Vector3) -> float:
		return 180.0 * exp(-(pow(p.x - 1200.0, 2) + pow(p.z + 1200.0, 2)) / (300.0 * 300.0))
	fm.reset(Vector3.ZERO)
	var ai := AiPilot.new()
	fm.engine_on = true
	var t := 0.0
	while fm.rpm < 0.95 and t < 30.0:
		ai.step(fm, DT)
		fm.step(DT)
		t += DT
	ai.hover_at(Vector3.ZERO, 30.0)
	for i in 60 * 20:
		ai.step(fm, DT)
		fm.step(DT)
	var agl := fm.pos.y
	print("hover: agl %.1f drift %.1f speed %.2f" % [agl, ai.distance_to_target(fm), fm.vel.length()])
	_check(d.id + " takes off to a steady hover", not fm.crashed and absf(agl - 30.0) < 4.0 and fm.vel.length() < 1.5)
	var goal := Vector3(1800, 0, -1800)
	ai.fly_to(goal, 45.0, 50.0)
	var low := INF
	var top := 0.0
	t = 0.0
	while not ai.arrived(fm) and t < 200.0 and not fm.crashed:
		ai.step(fm, DT)
		fm.step(DT)
		t += DT
		low = minf(low, fm.pos.y - float(fm.ground_height.call(fm.pos)))
		top = maxf(top, Vector2(fm.vel.x, fm.vel.z).length())
	print("fly: %.0f s, lowest %.1f m over ground, top speed %.1f m/s, crashed %s" % [t, low, top, fm.crashed])
	_check(d.id + " flies 2.5 km over the hill", not fm.crashed and ai.arrived(fm) and t < 120.0)
	_check(d.id + " keeps clear of the ground", low > 15.0)
	_check(d.id + " cruises near the speed asked", top > 38.0 and top < 52.0)
	ai.hover_at(goal, 40.0)
	for i in 60 * 15:
		ai.step(fm, DT)
		fm.step(DT)
	_check(d.id + " stops over the point", ai.distance_to_target(fm) < 15.0 and fm.vel.length() < 2.0)
	var pad := Vector3(1900, 0, -1700)
	ai.land_at(pad)
	t = 0.0
	while not ai.arrived(fm) and t < 90.0 and not fm.crashed:
		ai.step(fm, DT)
		fm.step(DT)
		t += DT
	print("land: %.0f s, %.1f m from the pad, crashed %s, impacts %s" % [t, ai.distance_to_target(fm), fm.crashed, fm.pop_impacts()])
	_check(d.id + " lands on the pad", not fm.crashed and fm.on_ground and ai.distance_to_target(fm) < 6.0)
