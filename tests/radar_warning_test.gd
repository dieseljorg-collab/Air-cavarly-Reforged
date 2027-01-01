extends SceneTree
## Radar warning, jamming and the radar practice:
## godot --headless --path . --script res://tests/radar_warning_test.gd
## Part 1: the rules on their own (a Shilka's radar against an aircraft with and without a jammer or
## chaff, the infrared jammer against missiles, the scope). Part 2: in the game on the Germany map.

const DT := 1.0 / 30.0

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	fails += int(not ok)


func _main() -> void:
	_scope()
	_jammer()
	_chaff()
	_infrared()
	await _in_game()
	print("radar_warning_test: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _scope() -> void:
	var east := Basis(Vector3.UP, -PI * 0.5)       # nose to the east
	_check("ahead is 12 o'clock and up", RadarDefence.clock(Vector3.ZERO, east, Vector3(900, 0, 0)) == "12 O'CLOCK"
		and RadarDefence.on_scope(Vector3.ZERO, east, Vector3(900, 0, 0)).y < -0.2)
	_check("south of a nose to the east is 3 o'clock", RadarDefence.clock(Vector3.ZERO, east, Vector3(0, 0, 900)) == "3 O'CLOCK")
	_check("behind is 6, left is 9", RadarDefence.clock(Vector3.ZERO, Basis.IDENTITY, Vector3(0, 0, 500)) == "6 O'CLOCK"
		and RadarDefence.clock(Vector3.ZERO, Basis.IDENTITY, Vector3(-500, 0, 0)) == "9 O'CLOCK")
	var r := RadarDefence.new()
	r.setup("uh60")
	var got := [0]
	r.new_radar.connect(func() -> void: got[0] += 1)
	for i in 5:
		r.hear("battle", [{"id": 1, "pos": Vector3.ONE, "tag": "23", "level": 0}])
	_check("a new radar is called once", got[0] == 1 and r.level() == 0)
	r.powered = false
	_check("switched off it hears nothing", r.level() == -1)
	r.setup("bo105")
	r.hear("battle", [{"id": 1, "pos": Vector3.ONE, "tag": "23", "level": 2}])
	_check("no receiver, no warning", r.level() == -1)


## Seconds of `total` a Shilka may fire at an aircraft hovering `dist` m off; [seconds, locks].
func _under_fire(ecm: RadarDefence, dist: float, total: float, chaff_every := 0.0) -> float:
	var logic := EnemyAntiAir.new(7)
	var v := VehicleBrain.new(0, SoldierBrain.ENEMY, "zsu234", Vector3.ZERO, 0.0)
	var b := SoldierBrain.new(5, SoldierBrain.ENEMY, Vector3.ZERO)
	b.vehicle = v
	b.vehicle_seat = VehicleBrain.GUNNER
	v.seats[VehicleBrain.GUNNER] = b
	b.enter_vehicle()
	var at := Vector3(0, 200, -dist)
	var none: Array[AABB] = []
	var open := 0.0
	var next := chaff_every
	for i in int(total / DT):
		logic.update(DT, [b], at, Vector3.ZERO, true, none, Vector3.INF, 0.0, ecm)
		if logic.locked(b.id):
			open += DT
		if ecm:
			var lv := RadarDefence.Level.LOCK if logic.locked(b.id) else RadarDefence.Level.TRACK if logic.tracking.has(b.id) else RadarDefence.Level.SEARCH
			ecm.hear("battle", [{"id": 0, "pos": Vector3.ZERO, "tag": "23", "level": lv}])
			if chaff_every > 0.0 and i * DT > next:
				next += chaff_every
				ecm.throw_chaff()
			ecm.step(DT)
	return open


func _jammer() -> void:
	var bare := _under_fire(null, 1200.0, 20.0)
	var ah64 := RadarDefence.new()
	ah64.setup("ah64")
	var jammed := _under_fire(ah64, 1200.0, 20.0)
	_check("AUTO jams by itself when a radar tracks it", ah64.jam_left < RadarDefence.JAM_TIME * 0.4)
	_check("locked %.1f s of 20 without, %.1f s with the jammer" % [bare, jammed], bare > 15.0 and jammed < bare * 0.4 and jammed > 0.0)
	ah64.setup("ah64")
	var close := _under_fire(ah64, 500.0, 20.0)
	_check("close in the radar sees through it (%.1f s)" % close, close > 15.0)
	ah64.setup("ah64")
	_under_fire(ah64, 1200.0, 26.5)
	_check("after %d s it is too hot" % int(RadarDefence.JAM_TIME), ah64.too_hot() and not ah64.jamming() and ah64.press_jam() != "")
	for i in int(20.0 / DT):
		ah64.step(DT)
	_check("it cools and works again", not ah64.too_hot())
	ah64.hear("battle", [])
	ah64.jam_mode = "manual"
	ah64.jam_on = false
	ah64.step(DT)
	_check("MANUAL waits for JAM", not ah64.jamming() and ah64.press_jam() == "" and ah64.jamming())
	var hawk := RadarDefence.new()
	hawk.setup("uh60")
	_check("the Black Hawk has no radar jammer", hawk.press_jam() != "" and not hawk.jamming())


func _chaff() -> void:
	var r := RadarDefence.new()
	r.setup("uh60")
	var bare := _under_fire(null, 1200.0, 30.0)
	var open := _under_fire(r, 1200.0, 30.0, 3.0)
	_check("a bundle every 3 s: locked %.1f s of 30, not %.1f" % [open, bare], open < bare * 0.5)
	_check("they are counted (%d left)" % r.chaff_left, r.chaff_left == 21 or r.chaff_left == 20)


func _infrared() -> void:
	var hits := {false: 0, true: 0}
	for jam: bool in hits:
		for trial in 60:
			var mp := Manpads.new(500 + trial)
			var tp := Vector3(-300, 120, -1300)
			mp.missiles.append({"pos": Vector3(0, 2, 0), "vel": Vector3(0, 5, -30), "age": 0.0, "kind": "strela", "target": 7,
				"decoyed": false, "tried": {}, "from": Vector3.ZERO, "shooter": 1, "id": 1})
			for i in 400:
				tp += Vector3(45, 0, 0) * DT
				var ev := mp.update_missiles(DT, {7: {"pos": tp, "vel": Vector3(45, 0, 0), "flares": [], "ir_jam": jam}},
					func(_p: Vector3) -> float: return -1000.0)
				if not ev.is_empty():
					hits[jam] += int(ev[0]["type"] == "hit")
					break
	_check("infrared jammer: %d of 60 missiles hit, %d without" % [hits[true], hits[false]],
		hits[false] > 50 and hits[true] < hits[false] * 0.8 and hits[true] > hits[false] * 0.35)


func _in_game() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false      # neither is saved
	GameSettings.aircraft_id = "uh60"
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var practice: RadarPractice = world.get_node("RadarPractice")
	var pool: MotorPool = (world.get_node("Battlefield") as Battlefield).motor_pool
	var controls := heli.controls
	for n: Node in world.get_children():
		n.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	_check("the button is in the menu", not controls.hidden_buttons.has("radar_drill"))
	_check("no radar about before you start it", heli.radar.level() == -1 and practice.radars.is_empty())
	controls.action.emit("radar_drill")
	_check("three manned Shilkas", practice.radars.size() == 3 and practice.radars.all(func(v: VehicleBrain) -> bool: return v.gunner() != null))
	for v in practice.radars:
		var free := true
		for b: AABB in world.obstacle_index.near(v.pos, 8.0) if world.obstacle_index.has_method("near") else []:
			free = free and not b.grow(3.0).has_point(v.pos + Vector3(0, 1, 0))
		_check("one stands clear at %s" % v.pos.round(), free and v.pos.y > Terrain.WATER_LEVEL + 0.5)

	heli.radar.powered = true
	_put(heli, practice.radars[0].pos + Vector3(2600, 0, 0), 260.0)
	_fly(heli, practice, 2.0)
	_check("heard 2.6 km out, only searching", heli.radar.level() == RadarDefence.Level.SEARCH)
	_put(heli, practice.radars[0].pos + Vector3(-1000, 0, 0), 120.0)
	_fly(heli, practice, 1.5)
	_check("at 1 km it tracks", heli.radar.level() == RadarDefence.Level.TRACK)
	var hp := heli.damage.integrity()
	_fly(heli, practice, 8.0)
	_check("then locks and fires blanks (%d bursts)" % practice.bursts, heli.radar.level() == RadarDefence.Level.LOCK and practice.bursts > 0)
	_check("nothing hits us", heli.damage.integrity() == hp)
	_check("CHAFF is on the screen, JAM is not (none fitted)", controls.weapon_buttons.has("chaff") and not controls.weapon_buttons.has("jam"))
	var left := heli.radar.chaff_left
	controls.action.emit("chaff")
	_check("CHAFF throws one", heli.radar.chaff_left == left - 1)
	_put(heli, practice.radars[0].pos + Vector3(-1000, 0, 0), 8.0)
	_fly(heli, practice, 4.0)
	_check("down low it loses us", heli.radar.level() <= RadarDefence.Level.SEARCH)
	pool.blast(practice.radars[1].pos, 8.0, 900.0)
	_check("they can be destroyed", practice.radars[1].destroyed)
	controls.action.emit("radar_drill")
	_check("ended: quiet, nothing left standing about", not practice.on and heli.radar.level() == -1 and practice.radars.all(func(v: VehicleBrain) -> bool: return v.destroyed))
	controls.action.emit("radar_drill")
	_check("again: three, all in order", practice.radars.size() == 3 and practice.radars.all(func(v: VehicleBrain) -> bool:
		return not v.destroyed and v.gunner() != null and pool.views[v.id].visible))
	for v in practice.radars.duplicate():
		pool.blast(v.pos, 8.0, 900.0)
	_fly(heli, practice, 0.1)
	_check("all three shot: it is over", not practice.on)
	world.queue_free()
	await process_frame


func _put(heli: Helicopter, at: Vector3, up: float) -> void:
	at.y = CombatMath.ground_y(at.x, at.z) + up
	heli.fm.pos = at
	heli.fm.vel = Vector3.ZERO
	heli.fm.on_ground = false
	heli.global_transform = Transform3D(Basis.IDENTITY, at)


func _fly(heli: Helicopter, practice: RadarPractice, seconds: float) -> void:
	for i in int(seconds / DT):
		practice._physics_process(DT)
		heli._radar_watch(DT)
