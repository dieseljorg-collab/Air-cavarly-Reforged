extends SceneTree
## Enemy air defence and flares: godot --headless --path . --script res://tests/air_defence_test.gd
## ZU-23-2 guns dug in at their positions shoot 23 mm at aircraft far out; MANPADS teams lock on
## and fire homing missiles; flares pull few off an aircraft that flies straight on (turning: flare_break_test); the aircraft that have
## dispensers get a FLARE button, a missile warner and AUTO, the FOB refills them.

const DT := 1.0 / 30.0

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _main() -> void:
	_missile_rules()
	await _in_world()
	print("air_defence_test: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


## The missile rules on their own: a gunner, a target crossing at 1,500 m, with and without flares.
func _missile_rules() -> void:
	for kind in ["strela", "igla"]:
		var hits_clean := 0
		var hits_flared := 0
		var n := 40
		for trial in n * 2:
			var flared := trial >= n
			var mp := Manpads.new(1000 + trial)
			var b := SoldierBrain.new(1, SoldierBrain.ENEMY, Vector3.ZERO)
			b.manpads = kind
			var tp := Vector3(-700, 120, -1300)
			var tv := Vector3(45, 0, 0)
			var see := func(_e: Vector3, _p: Vector3) -> bool: return true
			var launched := false
			var result := ""
			var salvo_t := -1.0
			for i in int(30.0 / DT):
				tp += tv * DT
				var st := [{"key": 7, "pos": tp, "vel": tv, "height": 120.0, "heat": 1.0}]
				if not launched:
					launched = not mp.update_gunners(DT, [b], st, see).is_empty()
					continue
				# the pilot throws a salvo a second after the launch call, then two more
				var t := i * DT
				if salvo_t < 0.0:
					salvo_t = t
				var flares := []
				if flared:
					for k in 3:
						var s0 := salvo_t + 1.0 + k * 0.45
						if t > s0 and t < s0 + Flares.DECOY_WINDOW:
							flares.append(k + 1)
				var ev := mp.update_missiles(DT, {7: {"pos": tp, "vel": tv, "flares": flares}}, func(_p: Vector3) -> float: return -1000.0)
				for e in ev:
					result = e["type"]
				if result != "":
					break
			if result == "hit":
				if flared:
					hits_flared += 1
				else:
					hits_clean += 1
		var clean := float(hits_clean) / n
		var flared_rate := float(hits_flared) / n
		print("%s: %d%% hit without flares, %d%% with a flare salvo" % [kind, roundi(clean * 100), roundi(flared_rate * 100)])
		_check("%s mostly hits an aircraft that throws no flares (%d%%)" % [kind, roundi(clean * 100)], clean >= 0.75)
		_check("%s: flares alone are not enough flying straight on (%d%% still hit)" % [kind, roundi(flared_rate * 100)], flared_rate >= clean - 0.3)
	# a salvo thrown the moment it is fired, 1.5 km out, burns out before the missile is close
	var early_hits := 0
	for trial in 20:
		var mp := Manpads.new(3000 + trial)
		var b := SoldierBrain.new(1, SoldierBrain.ENEMY, Vector3.ZERO)
		b.manpads = "strela"
		var tp := Vector3(-700, 120, -1300)
		var tv := Vector3(45, 0, 0)
		var launched_at := -1.0
		for i in int(30.0 / DT):
			tp += tv * DT
			var st := [{"key": 7, "pos": tp, "vel": tv, "height": 120.0, "heat": 1.0}]
			if launched_at < 0.0:
				if not mp.update_gunners(DT, [b], st, func(_e: Vector3, _p: Vector3) -> bool: return true).is_empty():
					launched_at = i * DT
				continue
			var fl := [1] if i * DT - launched_at < Flares.DECOY_WINDOW else []
			var ev := mp.update_missiles(DT, {7: {"pos": tp, "vel": tv, "flares": fl}}, func(_p: Vector3) -> float: return -1000.0)
			if not ev.is_empty():
				if ev[0]["type"] == "hit":
					early_hits += 1
				break
	_check("flares thrown as soon as it is fired, far out, do nothing (%d of 20 hit)" % early_hits, early_hits >= 15)
	# too low to lock: hugging the ground
	var mp2 := Manpads.new(5)
	var g := SoldierBrain.new(2, SoldierBrain.ENEMY, Vector3.ZERO)
	g.manpads = "strela"
	var fired := false
	for i in int(10.0 / DT):
		var st := [{"key": 1, "pos": Vector3(0, 8, -900), "vel": Vector3.ZERO, "height": 8.0, "heat": 1.0}]
		fired = fired or not mp2.update_gunners(DT, [g], st, func(_e: Vector3, _p: Vector3) -> bool: return true).is_empty()
	_check("no lock on an aircraft 8 m off the ground", not fired)


func _in_world() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var air: AirDefense = world.get_node("AirDefense")
	var pool: MotorPool = battle.motor_pool if "motor_pool" in battle else null
	for n in [heli, battle, world.get_node("FobService"), world.get_node("RadioCalls")]:
		n.set_process(false)
		n.set_physics_process(false)
	air.set_physics_process(false)
	air.rounds.set_physics_process(false)

	# --- ZU-23s at their positions --------------------------------------------------------
	var zus: Array = []
	for v in _vehicles(world):
		if v.kind == "zu23":
			zus.append(v)
	_check("ZU-23-2 guns dug in at the positions (%d)" % zus.size(), zus.size() >= 5)
	var kotal := battle.site_position(_site(battle, "Hill 355"))
	var zu: VehicleBrain = null
	for v in zus:
		if v.pos.distance_to(kotal) < 150.0:
			zu = v
	_check("Hill 355 has one, crewed", zu != null and zu.gunner() != null and zu.occupant(VehicleBrain.DRIVER) != null)
	_check("it never drives", zu != null and not zu.can_drive())
	if zu:
		# hover 900 m off: out of every rifle's reach, not the ZU's
		var out := (Vector3(0, 0, 0) - zu.pos)
		out.y = 0
		out = out.normalized()
		var at := zu.pos + out * 900.0
		at.y = CombatMath.ground_y(at.x, at.z) + 160.0      # clear of the wood in front of the gun
		heli.global_transform = Transform3D(Basis.IDENTITY, at)
		heli.fm.pos = at
		heli.fm.on_ground = false
		heli.fm.vel = Vector3.ZERO
		var hp0 := heli.damage.integrity()
		var rounds_before := air.rounds.hits
		for i in int(25.0 / DT):
			heli.global_transform = Transform3D(Basis.IDENTITY, at)
			air._physics_process(DT)
			air.rounds.step(DT)
		print("ZU-23 at 900 m, 25 s: %d hits, integrity %.2f -> %.2f" % [air.rounds.hits - rounds_before, hp0, heli.damage.integrity()])
		_check("the ZU-23 hits an aircraft hovering 900 m out", air.rounds.hits - rounds_before > 3)
		heli.damage.reset()

	# --- MANPADS teams --------------------------------------------------------------------
	var nawabad := _site(battle, "Bimbach")
	var gunner: SoldierBrain = null
	for s in battle.soldiers:
		if s.manpads != "" and s.callsign.begins_with("Bimbach"):
			gunner = s
	if gunner == null:
		battle._spawn_manpads(nawabad, battle.sites[nawabad - 1])
		for s in battle.soldiers:
			if s.manpads != "" and s.callsign.begins_with("Bimbach"):
				gunner = s
	_check("Bimbach has a MANPADS team with the newer missile", gunner != null and gunner.manpads == "igla" and gunner.buddy != null)
	var qalat_has := false
	for s in battle.soldiers:
		if s.manpads != "" and s.callsign.begins_with("Haimbach"):
			qalat_has = true
	_check("none at Haimbach next to the base", not qalat_has)

	# --- flares on the aircraft -----------------------------------------------------------
	_check("the Black Hawk has 30 flares, a warner and AUTO on", heli.flares.capacity == 30 and heli.def.missile_warner and heli.flares.auto)
	var controls: TouchControls = heli.controls
	if controls:
		_check("FLARE button on the HUD", controls.weapon_buttons.has("flare"))
	heli.flares.fire()
	_check("a FLARE press throws a salvo of 2 (%d left)" % heli.flares.left, heli.flares.left == 28 and heli.flares.active_salvos().size() == 1)
	heli.flares.step(Flares.COOLDOWN + 0.01)
	heli.missile_launched(heli.global_position + Vector3(500, 0, 300))
	heli.flares.threat_m = 1500.0
	for i in int(1.0 / DT):
		heli.flares.step(DT)
	_check("AUTO waits while the missile is still far out (%d left)" % heli.flares.left, heli.flares.left == 28)
	heli.flares.threat_m = 450.0
	for i in int(2.0 / DT):
		heli.flares.step(DT)
	_check("then throws salvos as it closes in (%d left)" % heli.flares.left, heli.flares.left <= 24)
	heli.flares.threat_m = INF
	var huey := AircraftDef.by_id("uh1b")
	_check("the UH-1B has no dispensers", huey.flares == 0 and not huey.missile_warner)
	var hind := AircraftDef.by_id("mi35")
	_check("the Mi-35 has flares but no warner", hind.flares > 0 and not hind.missile_warner)
	var fob: FobService = world.get_node("FobService")
	_check("the FOB sees the flares need refilling", fob._ammo_low())
	world.queue_free()
	await process_frame


func _vehicles(world: Node) -> Array:
	var out := []
	for n in world.find_children("*", "VehicleView", true, false):
		out.append((n as VehicleView).v)
	return out


func _site(battle: Battlefield, name: String) -> int:
	for i in battle.site_count():
		if battle.site_name(i) == name:
			return i
	return -1
