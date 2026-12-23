extends SceneTree
## Driving, turret, loading and armour of the player's tank (TankBrain), no scene needed:
## godot --headless --path . --script res://tests/tank_brain_test.gd

const DT := 1.0 / 60.0


func _initialize() -> void:
	var fails := 0
	var flat := func(_x: float, _z: float) -> float: return 0.0
	var none: Array[AABB] = []

	# --- driving -------------------------------------------------------------------------------
	var t := _tank()
	t.throttle = 1.0
	var t32 := -1.0
	for k in 60 * 40:
		t.update(DT, none, flat)
		if t32 < 0.0 and t.speed >= 8.94:
			t32 = k * DT
	fails += _check("0-32 km/h in %.1f s (4-11 s)" % t32, t32 > 4.0 and t32 < 11.0)
	fails += _check("tops out at %.1f km/h" % (t.speed * 3.6), t.speed > 17.0 and t.speed <= 18.6)
	fails += _check("drives where the nose points", t.pos.z < -300.0 and absf(t.pos.x) < 0.1)
	var from := t.pos
	t.throttle = -1.0
	var stop_at := Vector3.INF
	for k in 60 * 12:
		t.update(DT, none, flat)
		if stop_at == Vector3.INF and t.speed <= 0.0:
			stop_at = t.pos
	fails += _check("brakes to a stop in %.0f m" % from.distance_to(stop_at), from.distance_to(stop_at) < 45.0)
	fails += _check("then backs up at %.1f m/s" % t.speed, t.speed < -6.0 and t.speed >= -8.6)

	t = _tank()
	t.steer = 1.0
	_run(t, 2.0, none, flat)
	fails += _check("pivots to the right on the spot", t.heading < -1.0 and t.pos.length() < 0.1)
	fails += _check("the tracks run against each other", t.track_l * t.track_r < 0.0)
	t = _tank()
	t.throttle = 1.0
	_run(t, 5.0, none, flat)
	t.throttle = 0.0
	t.seats.fill(null)
	_run(t, 6.0, none, flat)
	fails += _check("with nobody in it, it rolls to a stop", absf(t.speed) < 0.01)

	# --- what stops it ---------------------------------------------------------------------------
	t = _tank()
	var wall: Array[AABB] = [AABB(Vector3(-20, 0, -30), Vector3(40, 4, 2))]
	var hits := []
	t.crush = func(at: Vector3, _along: Vector3) -> void: hits.append(at)
	t.throttle = 1.0
	_run(t, 12.0, wall, flat)
	fails += _check("a wall stops it (z %.1f)" % t.pos.z, t.pos.z > -28.0 + 3.0 and t.pos.z < -20.0)
	fails += _check("and it pushes into the wall's face", not hits.is_empty() and absf(hits[0].z + 28.0) < 1.0)
	t = _tank()
	t.water_level = -0.5
	var river := func(_x: float, z: float) -> float: return minf(0.0, (z + 20.0) * 0.2)
	t.throttle = 1.0
	_run(t, 15.0, none, river)
	fails += _check("it doesn't drive into deep water (%.1f m deep)" % (-0.5 - t.pos.y),
		t.blocked == "water" and -0.5 - t.pos.y < 1.4)
	t = _tank()
	var hill := func(_x: float, z: float) -> float: return maxf(0.0, -z - 20.0) * 0.36
	t.throttle = 1.0
	_run(t, 25.0, none, hill)
	fails += _check("it climbs a 20 degree hill slowly (%.0f km/h)" % (t.speed * 3.6), t.speed > 2.0 and t.speed < 6.0)
	fails += _check("nose up on it", t.slope() > 0.3 and t.hull_xf().basis.z.y < -0.3)
	t = _tank()
	var cliff := func(_x: float, z: float) -> float: return maxf(0.0, -z - 20.0) * 1.2
	t.throttle = 1.0
	_run(t, 12.0, none, cliff)
	fails += _check("a cliff stops it", t.pos.y < 3.0)

	# --- the gun --------------------------------------------------------------------------------
	t = _tank()
	var mark := Vector3(800, 12, 300)
	t.aim_at(mark)
	_run(t, 1.0, none, flat)
	fails += _check("the turret takes time to come round", t.lay_error() > 0.5)
	_run(t, 5.0, none, flat)
	t.aim_at(mark)
	_run(t, 0.5, none, flat)
	fails += _check("and lays on the target (%.2f mrad off)" % (t.lay_error() * 1000.0), t.lay_error() < 0.0005)
	t.throttle = 0.5
	t.steer = 0.5
	var worst := 0.0
	for k in 60 * 4:
		t.aim_at(mark)
		t.update(DT, none, flat)
		worst = maxf(worst, t.lay_error())
	fails += _check("stays on it while the hull turns under it (%.2f mrad)" % (worst * 1000.0), worst < 0.004)
	t.aim_at(t.pos + Vector3(0, 200, -20))
	_run(t, 8.0, none, flat)
	fails += _check("elevation stops at 20 degrees", is_equal_approx(t.gun, TankBrain.GUN_UP))

	# --- loading --------------------------------------------------------------------------------
	t = _tank()
	fails += _check("HEAT is loaded to begin with", t.fire_main() == "120heat")
	fails += _check("no second shot while it is being loaded", t.fire_main() == "")
	_run(t, TankBrain.LOAD_TIME + 0.2, none, flat)
	fails += _check("loaded again after %.1f s" % TankBrain.LOAD_TIME, t.loaded == "heat")
	var heat := int(t.shells["heat"])
	t.choose("sabot")
	fails += _check("changing puts the HEAT round back", t.loaded == "" and int(t.shells["heat"]) == heat + 1)
	_run(t, TankBrain.LOAD_TIME + 0.2, none, flat)
	fails += _check("then SABOT leaves the gun", t.fire_main() == "120x570")
	var shots := 0
	for k in 60 * 400:
		t.update(DT, none, flat)
		if t.fire_main() != "":
			shots += 1
	fails += _check("40 rounds in all, plus the first in the breech (%d)" % (shots + 2), shots + 2 == 41)
	t.rearm()
	fails += _check("rearms", t.rearmed())

	# --- armour ---------------------------------------------------------------------------------
	fails += _check("an RPG on the front does little", _rpg(Vector3(0, 1.2, -4)) < 60.0)
	fails += _check("on the side it hurts", _rpg(Vector3(2, 1.2, 0)) > 100.0)
	fails += _check("on the engine it hurts most", _rpg(Vector3(0, 1.2, 4)) > _rpg(Vector3(2, 1.2, 0)))

	print("tank brain test: %s" % ("ok" if fails == 0 else "%d failed" % fails))
	quit(1 if fails else 0)


func _tank() -> TankBrain:
	var t := TankBrain.new(1, SoldierBrain.FRIENDLY, Vector3.ZERO, 0.0)
	for i in t.seats.size():
		var c := TankBrain.Crew.new(900 + i, SoldierBrain.FRIENDLY, Vector3.ZERO)
		c.state = SoldierBrain.State.IN_VEHICLE
		c.vehicle = t
		t.seats[i] = c
	return t


func _run(t: TankBrain, seconds: float, obstacles: Array[AABB], ground: Callable) -> void:
	for k in int(seconds / DT):
		t.update(DT, obstacles, ground)


## Health lost to a direct RPG hit there.
func _rpg(at: Vector3) -> float:
	var t := _tank()
	var full := t.health
	t.last_blast_at = at
	t.take_damage(130.0 * 2.5 * 1.6, true, true)
	return full - t.health


func _check(what: String, ok: bool) -> int:
	print(("  ok    " if ok else "  FAIL  ") + what)
	return 0 if ok else 1
