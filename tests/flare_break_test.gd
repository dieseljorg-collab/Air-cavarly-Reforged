extends SceneTree
## Flares and hard turns against heat seeking missiles: godot --headless --path . --script res://tests/flare_break_test.gd
## Two flares alone hardly ever help, many flares alone not much more, a hard turn alone not at all, a hard turn with
## flares a lot but never for certain. AI crews know it too.

const DT := 1.0 / 30.0
const N := 200

var fails := 0


func _initialize() -> void:
	_rules()
	_turns()
	_ai()
	print("flare_break_test: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


## Share of N missiles that hit an aircraft at `speed` that turns with `g` m/s^2 and throws `salvos` from 550 m on.
func _hits(kind: String, salvos: int, turn: float, speed := 50.0, plane := false) -> float:
	var hits := 0
	for trial in N:
		var mp := Manpads.new(7000 + trial)
		var tp := Vector3(-100, 150, -1500)
		var tv := Vector3(speed, 0, 0)
		# a soldier's leaves the tube, a fighter's has the speed of the fighter
		mp.launch(Vector3.ZERO, Vector3(0, 20, -230) if plane else Vector3(0, 30, -300), kind, 7)
		var thrown: Array[float] = []
		for i in 500:
			tv = tv.rotated(Vector3.UP, turn / speed * DT)
			tp += tv * DT
			var now := i * DT
			if mp.incoming(7, tp) < 550.0 and thrown.size() < salvos and (thrown.is_empty() or now - thrown[-1] >= Flares.COOLDOWN):
				thrown.append(now)
			var burning := []
			for k in thrown.size():
				if now - thrown[k] < Flares.DECOY_WINDOW:
					burning.append(k + 1)
			var ev := mp.update_missiles(DT, {7: {"pos": tp, "vel": tv, "flares": burning, "plane": plane}}, func(_p: Vector3) -> float: return -1000.0)
			if not ev.is_empty():
				hits += int(ev[0]["type"] == "hit")
				break
	return float(hits) / N


func _rules() -> void:
	for kind: String in ["strela", "igla", "stinger", "aim9", "r60"]:
		var plane := kind in ["aim9", "r60"]
		var speed := 200.0 if plane else 50.0
		var hard := 28.0 if plane else 7.0
		var none := _hits(kind, 0, 0.0, speed, plane)
		var two := _hits(kind, 1, 0.0, speed, plane)
		var many := _hits(kind, 6, 0.0, speed, plane)
		var turn := _hits(kind, 0, hard, speed, plane)
		var both := _hits(kind, 3, hard, speed, plane)
		print("%s hits: %d%% nothing, %d%% 2 flares, %d%% 12 flares, %d%% hard turn, %d%% both" % [kind, roundi(none * 100), roundi(two * 100),
			roundi(many * 100), roundi(turn * 100), roundi(both * 100)])
		_check("%s: two flares alone do next to nothing" % kind, two >= none - 0.15 and two >= 0.8)
		_check("%s: nor do twelve" % kind, many >= none - 0.25)
		_check("%s: flares and a hard turn halve the hits or better, never all" % kind, both < none * 0.62 and both > 0.15)


func _turns() -> void:
	var mp := Manpads.new(1)
	mp.launch(Vector3(0, 0, 9000), Vector3(0, 50, 1), "strela", 99)
	var v := Vector3(50, 0, 0)
	var at := func(vel: Vector3) -> void: mp.update_missiles(DT, {7: {"pos": Vector3.ZERO, "vel": vel}}, func(_p: Vector3) -> float: return -1000.0)
	for i in 60:
		at.call(v + Vector3(randfn(0.0, 0.03), randfn(0.0, 0.03), 0))
	_check("flying straight in rough air is no break (%.2f)" % mp.break_of(7), mp.break_of(7) < 0.1)
	for i in 30:
		v = v.rotated(Vector3.UP, 7.0 / 50.0 * DT)
		at.call(v)
	_check("a 35 degree bank is a full one for a helicopter (%.2f)" % mp.break_of(7), mp.break_of(7) > 0.9)
	_check("and nothing much for a jet (%.2f)" % mp.break_of(7, true), mp.break_of(7, true) < 0.15)


func _ai() -> void:
	var flat := func(_p: Vector3) -> float: return 0.0
	var p := WingmanPilot.new()
	p.reset(Vector3(0, 60, 0), 0.0)
	p.on_ground = false
	p.engine_on = true
	p.rpm = 1.0
	p.vel = Vector3(0, 0, -45)
	p.missile = Vector3(800, 0, 0)
	var mp := Manpads.new(1)
	mp.launch(Vector3(0, 0, 9000), Vector3(0, 50, 1), "strela", 99)
	var least := 1.0
	for i in 120:
		p.steer(DT, Vector3(0, 0, -45), flat)
		mp.update_missiles(DT, {7: {"pos": p.pos, "vel": p.vel}}, func(_p: Vector3) -> float: return -1000.0)
		if i > 40:
			least = minf(least, mp.break_of(7))
	_check("a wingman keeps turning hard for four seconds (at least %.2f)" % least, least > 0.8 and p.pos.y > 30.0)
	p.missile = Vector3.INF
	for i in 300:
		p.steer(DT, Vector3(0, 0, -45), flat)
	_check("then goes on where he was going", p.vel.normalized().dot(Vector3(0, 0, -1)) > 0.98)
	# the real flight model, flown by the enemy crews' pilot
	var fm := HeliFlightModel.new()
	fm.configure(AircraftDef.by_id("mi24v").flight)
	fm.ground_height = flat
	fm.pos = Vector3(0, 80, 0)
	fm.vel = Vector3(0, 0, -50)
	fm.on_ground = false
	fm.engine_on = true
	fm.rpm = 1.0
	var ai := AiPilot.new()
	ai.fly_to(Vector3(0, 0, -5000), 50.0, 80.0)
	for i in 240:
		ai.step(fm, DT)
		fm.step(DT)
	ai.missile = fm.pos + Vector3(900, 0, 0)
	var most := 0.0
	var low := INF
	for i in 120:
		ai.step(fm, DT)
		fm.step(DT)
		mp.update_missiles(DT, {7: {"pos": fm.pos, "vel": fm.vel}}, func(_p: Vector3) -> float: return -1000.0)
		most = maxf(most, mp.break_of(7))
		low = minf(low, fm.pos.y)
	_check("an enemy crew breaks as well (%.2f), without hitting the ground (%.0f m)" % [most, low], most > 0.7 and low > 30.0 and not fm.crashed)
