extends SceneTree
## Bullet physics checks: godot --headless --path . --script res://tests/ballistics_test.gd
## 1. Each cartridge slows and takes the time to range of its published ball-ammo tables
##    (within ~10 %); the drop is then a little under g t^2 / 2 (drag slows the fall too).
## 2. aim_dir holds over so a round lands on a target 50-800 m away.
## 3. A round fired sideways from a fast helicopter keeps the helicopter's speed.
## 4. Tracers burn out at their range; door-gun rounds of each gun fly with their own numbers.
## 5. Enemy fire takes time to arrive: a fast aircraft flies out of rounds aimed without lead.
## 6. Infantry: hits get harder with range and against moving targets, slow rounds more so.

const DT := 1.0 / 60.0
var fails := 0


func _initialize() -> void:
	# 1. speed and drop at range, fired level
	for row in [
		# round, range m, speed m/s and time of flight s (published ball tables, approx)
		["762x51", 500.0, 550.0, 0.72],
		["762x39", 300.0, 480.0, 0.51],
		["556x45", 300.0, 625.0, 0.40],
		["127x108", 1000.0, 500.0, 1.55],
		["127x99", 1000.0, 560.0, 1.45],
	]:
		var rid: String = row[0]
		var r := _fly_to_range(rid, row[1])
		print("%-8s at %4.0f m: %3.0f m/s (table ~%3.0f), %.2f s (~%.2f), drop %.2f m" % [rid, row[1], r[1], row[2], r[2], row[3], r[0]])
		fails += _check("%s speed at %.0f m" % [rid, row[1]], absf(r[1] - row[2]) < row[2] * 0.1)
		fails += _check("%s time of flight to %.0f m" % [rid, row[1]], absf(r[2] - row[3]) < row[3] * 0.1)
		var g: float = 0.5 * 9.81 * r[2] * r[2]
		fails += _check("%s drop a little under g t^2 / 2 (%.0f %%)" % [rid, r[0] / g * 100.0], r[0] < g and r[0] > g * 0.8)
		var ta := Ballistics.time_to(row[1], Ballistics.velocity(rid), Ballistics.drag(rid))
		fails += _check("%s time formula matches the flight (%.3f vs %.3f s)" % [rid, ta, r[2]], absf(ta - r[2]) < 0.02 * r[2] + 0.01)

	# RPG: slow off the launcher, then the motor
	var pg := Ballistics.fly(Vector3.ZERO, Vector3(0, 0, -115.0), "pg7v", 0.6)
	print("PG-7V after 0.6 s: %.0f m/s, %.0f m" % [(pg[1] as Vector3).length(), -(pg[0] as Vector3).z])
	fails += _check("RPG motor speeds the rocket up to ~295 m/s", absf((pg[1] as Vector3).length() - 295.0) < 30.0)
	var t920 := Ballistics.flight_time("pg7v", 920.0)
	fails += _check("RPG reaches ~920 m about when it self-destructs (%.1f s)" % t920, absf(t920 - 4.3) < 0.6)

	# 2. holding over
	for rid in ["762x51", "762x39", "127x108", "pg7v"]:
		for dist in [50.0, 300.0, 600.0]:
			var from := Vector3(0, 2, 0)
			var to := Vector3(dist * 0.8, 2.0 + dist * 0.1, -dist * 0.6)
			var dir := Ballistics.aim_dir(from, to, rid)
			var miss := _closest(from, dir * Ballistics.velocity(rid), rid, to)
			fails += _check("%s lands on a target %.0f m away (%.2f m off)" % [rid, dist, miss], miss < 0.25 + dist * (0.0015 if rid == "pg7v" else 0.0005))

	# 3. carrier velocity
	var b := Bullets.new()
	b._ready()
	b.fire(Vector3(0, 300, 0), Vector3.RIGHT, Vector3(0, 0, -60.0), false)
	for i in 30:
		b.step(DT)
	var p: Vector3 = b._pos[0]
	print("sideways from a heli at 60 m/s, after 0.5 s: %.0f m out, %.1f m forward" % [p.x, -p.z])
	fails += _check("the round keeps the helicopter's forward speed", -p.z > 25.0 and -p.z < 31.0)
	b.free()

	# 4. tracer burn-out and per-gun numbers
	b = Bullets.new()
	b._ready()
	b.fire(Vector3(0, 600, 0), Vector3.FORWARD, Vector3.ZERO, true, "762x51", 869.0)
	b.fire(Vector3(0, 600, 0), Vector3.FORWARD, Vector3.ZERO, true, "127x108", 840.0)
	var lit_at := [-1.0, -1.0]
	for i in 240:
		b.step(DT)
		for k in 2:
			if lit_at[k] < 0.0 and b._tracer[k] == null:
				lit_at[k] = -(b._pos[k] as Vector3).z
	print("tracer burn-out: 7.62 at %.0f m, 12.7 at %.0f m" % [lit_at[0], lit_at[1]])
	fails += _check("7.62 tracer burns out near 900 m", absf(lit_at[0] - 900.0) < 40.0)
	fails += _check("12.7 tracer burns out near 1500 m", absf(lit_at[1] - 1500.0) < 60.0)
	print("  speeds after 4 s: %s" % [b._vel])
	fails += _check("12.7 keeps its speed better than 7.62", b.count() == 2 and (b._vel[1] as Vector3).length() > (b._vel[0] as Vector3).length() + 60.0)
	b.free()

	# 5. enemy fire at a fast aircraft: shots aimed with full lead arrive, unled ones fall behind
	var aa := EnemyAntiAir.new(5)
	aa.spread_deg = 0.0
	aa.range_error = 0.0
	var s := SoldierBrain.new(1, SoldierBrain.ENEMY, Vector3(0, 0, 0))
	var heli0 := Vector3(-150, 120, -250)
	var vel := Vector3(50, 0, 0)
	var led := 0.0
	var n := 0
	for i in 600:
		for shot: Dictionary in aa.update(DT, [s], heli0, vel, true, [] as Array[AABB]):
			var miss := _closest_moving(shot["from"], shot["vel"], shot["round"], heli0, vel)
			led += miss
			n += 1
	print("enemy AK at a heli 310 m away doing 50 m/s: %d rounds, average miss %.1f m" % [n, led / maxf(n, 1)])
	fails += _check("enemy rounds arrive near the aircraft when led", n > 0 and led / n < 25.0)
	var no_lead := _closest_moving(Vector3(0, 1.6, 0), (heli0 - Vector3(0, 1.6, 0)).normalized() * 715.0, "762x39", heli0, vel)
	print("  a round aimed straight at it misses by %.1f m (it flew on)" % no_lead)
	fails += _check("an unled round misses a fast aircraft", no_lead > 10.0)

	# 6. infantry hit factor
	var f100 := CombatMath.ballistic_factor(100.0, "762x39", 1.0)
	var f300 := CombatMath.ballistic_factor(300.0, "762x39", 1.0)
	var f300m := CombatMath.ballistic_factor(300.0, "762x39", 1.0, 3.0)
	var f300n := CombatMath.ballistic_factor(300.0, "556x45", 1.0, 3.0)
	print("AK hit factor: 100 m %.2f, 300 m %.2f, 300 m moving %.2f (M4: %.2f)" % [f100, f300, f300m, f300n])
	fails += _check("close shots barely change", f100 > 0.95)
	fails += _check("long shots are harder", f300 < f100)
	fails += _check("moving targets harder still", f300m < f300)
	fails += _check("the faster round does better", f300n > f300m)

	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


## Level shot from 2 m up, flown until it has gone `dist` metres: [drop, speed, time].
func _fly_to_range(rid: String, dist: float) -> Array:
	var p := Vector3(0, 100, 0)
	var v := Vector3(0, 0, -Ballistics.velocity(rid))
	var t := 0.0
	while -p.z < dist:
		var nv := Ballistics.step_velocity(v, Ballistics.drag(rid), DT / 4.0, Ballistics.thrust_at(rid, t))
		var np := p + (v + nv) * 0.5 * DT / 4.0
		if -np.z >= dist:
			var f := (dist + p.z) / (p.z - np.z)
			return [100.0 - lerpf(p.y, np.y, f), v.lerp(nv, f).length(), t + f * DT / 4.0]
		p = np
		v = nv
		t += DT / 4.0
	return [0.0, 0.0, 0.0]


## How close a round passes to a fixed point.
func _closest(from: Vector3, v0: Vector3, rid: String, to: Vector3) -> float:
	return _closest_moving(from, v0, rid, to, Vector3.ZERO)


## How close a round passes to a point moving at `vel` (from where it is at the shot).
func _closest_moving(from: Vector3, v0: Vector3, rid: String, at: Vector3, vel: Vector3) -> float:
	var p := from
	var v := v0
	var best := INF
	var t := 0.0
	var h := DT / 4.0
	while t < 6.0:
		var nv := Ballistics.step_velocity(v, Ballistics.drag(rid), h, Ballistics.thrust_at(rid, t))
		var np := p + (v + nv) * 0.5 * h
		# both relative to the target: the closest point of this step's segment
		var a := p - (at + vel * t)
		var b := np - (at + vel * (t + h))
		var ab := b - a
		var k := clampf(-a.dot(ab) / maxf(ab.length_squared(), 1e-9), 0.0, 1.0)
		best = minf(best, (a + ab * k).length())
		t += h
		p = np
		v = nv
	return best


func _check(what: String, ok: bool) -> int:
	print(("  ok   " if ok else "  FAIL ") + what)
	return 0 if ok else 1
