extends SceneTree
## Flying the jets hard, on the flight model alone: hard turns by tilting, g limits, the pilot's blackout, missiles that
## can be out-turned, the computer's pilot in a dogfight. godot --headless --path . --script res://tests/jet_fight_test.gd

const Probe := preload("res://tools/plane_probe.gd")
const DT := 1.0 / 60.0
const JETS := ["f16", "f15", "mig29", "tornado", "su24", "rf4", "su17", "f104", "mig21", "mig23", "a10"]
var fails := 0


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: fails += 1


func _init() -> void:
	_body()
	for id: String in JETS: _hard_turn(id)
	_limits()
	_missiles()
	_duels()
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _jet(id: String, speed: float, high := 1500.0) -> PlaneFlightModel:
	var fm := PlaneFlightModel.new()
	fm.configure(AircraftDef.by_id(id).flight)
	fm.ground_height = func(_p: Vector3) -> float: return 0.0
	fm.turbulence = 0.0
	fm.wind = Vector3.ZERO
	fm.start_flying(Vector3(0, high, 0), 0.0, speed)
	fm.gear = 0.0
	fm.collective = 1.0
	fm._thr = 1.0
	fm.free_roll = true
	fm.assist = true
	return fm


## Seconds until he faints at `g`.
func _holds(g: float) -> float:
	var p := PilotG.new()
	for i in int(90.0 / DT):
		p.step(g, DT)
		if not p.awake(): return i * DT
	return 90.0


func _body() -> void:
	var t := [6.5, 8.0, 9.0, 11.0].map(_holds)
	_check("the pilot holds 6.5 g for a minute and more, 8 for %.0f s, 9 for %.0f s, 11 for %.0f s" % [t[1], t[2], t[3]], t[0] > 60.0 and t[1] > 15.0 and t[2] > 8.0 and t[2] < 15.0 and t[3] < 6.0)
	var p := PilotG.new()
	for i in int(1.0 / DT): p.step(11.0, DT)
	_check("a second at 11 g does nothing to him (%.2f)" % p.tunnel(), p.tunnel() < 0.1)
	while p.awake(): p.step(9.0, DT)
	_check("out: everything is dark and his hands are off", p.tunnel() == 1.0 and p.hands() == 0.0)
	for i in int(20.0 / DT): p.step(1.0, DT)
	_check("he comes round", p.awake() and p.hands() == 1.0 and p.tunnel() == 0.0)
	for i in int(10.0 / DT): p.step(-3.0, DT)
	_check("pushing 3 g makes it red", p.red > 0.5 or p.faints > 1)


## Phone over to the side and back towards you.
func _hard_turn(id: String) -> void:
	var fm := _jet(id, 130.0 if id == "a10" else 230.0)
	var peak := 0.0
	var lowest := 1500.0
	var highest := 1500.0
	var way := Vector2(fm.vel.x, fm.vel.z)
	var turned := 0.0
	var most := 0.0
	for i in int(12.0 / DT):
		fm.cyclic = Vector2(0.7, -0.7)
		fm.step(DT)
		peak = maxf(peak, fm.load_g)
		most = maxf(most, fm.load_g / fm.g_limit())
		lowest = minf(lowest, fm.pos.y)
		highest = maxf(highest, fm.pos.y)
		var now := Vector2(fm.vel.x, fm.vel.z)
		turned += rad_to_deg(way.angle_to(now))
		way = now
	_check("%s, ASSIST ON, over and back: %.1f g, round %.0f degrees in 12 s, height %+.0f to %+.0f m, %.0f kt left, bank %.0f" % [id, peak, turned, lowest - 1500.0, highest - 1500.0, fm.airspeed_kt(), fm.bank_deg()],
		turned > (85.0 if id in ["su24", "tornado", "f104", "su17"] else 110.0) and lowest > 1350.0 and highest < 1700.0 and most < 1.08 and not fm.stalled)
	for i in int(4.0 / DT):
		fm.cyclic = Vector2.ZERO
		fm.step(DT)
	_check("    let go: wings level (%.1f), %.1f g" % [fm.bank_deg(), fm.load_g], absf(fm.bank_deg()) < 5.0 and absf(fm.load_g - 1.0) < 0.4)


func _limits() -> void:
	for id: String in ["f16", "f15", "mig21"]:
		var fm := _jet(id, 290.0, 3000.0)
		fm.assist = false
		var most := 0.0
		for i in int(1.5 / DT):
			fm.cyclic = Vector2(0.0, -1.0)
			fm.step(DT)
			most = maxf(most, fm.load_g / fm.g_limit())
		_check("%s, ASSIST OFF, the whole yoke back: %.2f of what it is built for" % [id, most], most < 1.06 if id == "f16" else most > 1.08 and most < 1.45)


func _missiles() -> void:
	for kind: String in ["aim9", "r60", "aim7", "r27", "r23"]:
		var far := kind in ["aim7", "r27", "r23"]
		var hit := [0, 0]
		var when := 0.0
		for how in 2:
			for k in 8:
				var fm := _jet("f16", 250.0, 2000.0)
				var logic := Manpads.new(k)
				# from behind and to the side
				var a := TAU * k / 8.0
				var from := fm.pos + Vector3(sin(a), 0.0, cos(a)) * ((3200.0 if far else 1900.0) if cos(a) > -0.2 else (5500.0 if far else 3200.0))
				logic.launch(from, (fm.pos - from).normalized() * 250.0, kind, 1)
				var t := 0.0
				while not logic.missiles.is_empty() and t < 30.0:
					t += DT
					var d := (logic.missiles[0]["pos"] as Vector3).distance_to(fm.pos)
					# a break into it in the last seconds: on its side, all it has
					var near := d < (1500.0 if far else 1000.0)
					fm.cyclic = Vector2(0.7, -0.7) if how == 1 and near else Vector2.ZERO
					fm.step(DT)
					for e: Dictionary in logic.update_missiles(DT, {1: {"pos": fm.pos, "vel": fm.vel, "plane": true}}, func(_p: Vector3) -> float: return 0.0):
						if e["type"] == "hit":
							hit[how] += 1
							when = t
		_check("%s: %d of 8 hit a jet that flies on, %d one that breaks hard; %.1f s to the last" % [kind, hit[0], hit[1], when], hit[0] >= 7 and hit[1] <= hit[0])
	var zone_tail := Manpads.launch_zone("aim9", Vector3.ZERO, Vector3(0, 0, -250), Vector3(0, 0, -2000), Vector3(0, 0, -250))
	var zone_head := Manpads.launch_zone("aim9", Vector3.ZERO, Vector3(0, 0, -250), Vector3(0, 0, -2000), Vector3(0, 0, 250))
	_check("the Sidewinder reaches %.0f m from behind and %.0f m head on" % [zone_tail.y, zone_head.y], zone_tail.y < zone_head.y and zone_tail.y > 1200.0)


## The computer's pilot against one that flies circles, and two of them against each other.
func _duels() -> void:
	for pair: Array in [["mig29", "f16"], ["f15", "mig23"], ["mig21", "su17"]]:
		var me := _jet(pair[0], 230.0, 2000.0)
		var he := _jet(pair[1], 220.0, 2300.0)
		me.pos = Vector3(0, 2000, 4000)
		var pilot := JetPilot.new()
		pilot.body = PilotG.new()
		var sights := 0.0
		var behind := 0.0
		var low := INF
		var peak := 0.0
		var t := 0.0
		var slow := INF
		while t < 100.0:
			t += DT
			he.cyclic = Vector2(0.6, -0.5)
			he.collective = 1.0
			he.step(DT)
			var to := he.pos - me.pos
			pilot.fight(he.pos + he.vel * 0.2, FighterJet.speed_behind(me, he, to.length(), (-me.basis.z).angle_to(to), 235.0), 160.0, 0.85, he.vel.length())
			pilot.step(me, DT)
			me.step(DT)
			low = minf(low, me.pos.y)
			peak = maxf(peak, me.load_g / me.g_limit())
			slow = minf(slow, me.airspeed_kt())
			if to.length() < 2500.0 and (-me.basis.z).angle_to(to) < 0.35:
				sights += DT
				if (-he.basis.z).dot(to.normalized()) > 0.4: behind += DT
		_check("%s after a turning %s: nose on it %.0f s of 100, %.0f s from behind, lowest %.0f m, slowest %.0f kt, %.2f of its g" % [pair[0], pair[1], sights, behind, low, slow, peak],
			# the 1960s pair hold nearly the same g: he gets his nose on it, but not round behind it
			sights > 25.0 and (behind > 20.0 or pair[0] == "mig21") and low > 120.0 and peak < 1.1 and slow > 110.0 and not me.crashed)
	for k in 3:
		var two: Array = [_jet("mig29", 230.0, 900.0), _jet("f16", 230.0, 1000.0)]
		two[1].start_flying(Vector3(300.0 * k, 1000, -5000), 180.0, 230.0)
		two[1].gear = 0.0
		var pilots: Array = [JetPilot.new(), JetPilot.new()]
		var low := INF
		for p: JetPilot in pilots: p.body = PilotG.new()
		for i in int(90.0 / DT):
			for n in 2:
				var o: PlaneFlightModel = two[1 - n]
				pilots[n].fight(o.pos + o.vel * 0.2, 250.0, 160.0, 0.8 + 0.05 * k, o.vel.length())
				pilots[n].step(two[n], DT)
				two[n].step(DT)
				low = minf(low, two[n].pos.y)
		_check("two of them round each other for 90 s: lowest %.0f m, %.0f and %.0f kt, %d and %d blackouts" % [low, two[0].airspeed_kt(), two[1].airspeed_kt(), pilots[0].body.faints, pilots[1].body.faints],
			low > 40.0 and not two[0].crashed and not two[1].crashed and pilots[0].body.faints + pilots[1].body.faints == 0)
