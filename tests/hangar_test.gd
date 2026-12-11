extends SceneTree
## Changing aircraft at the base: godot --headless --path . --script res://tests/hangar_test.gd
## The Black Hawk lands at the FOB with a fuel cell torn open (a heavy leak) and the squad aboard.
## The pilot takes the Mi-8: the squad gets out and boards the Mi-8, the Black Hawk goes into the
## hangar for about 2 minutes and can't be taken until then; after that the pilot takes it back
## and it flies like a Black Hawk again.

const DT := 1.0 / 30.0

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	# repair times on their own
	var clean := HeliDamageModel.from_file(AircraftDef.by_id("uh60").damage_path)
	_check("an untouched aircraft needs no repair (%d s)" % Hangar.repair_seconds(clean), Hangar.repair_seconds(clean) == 0.0)
	var leak := HeliDamageModel.from_file(AircraftDef.by_id("uh60").damage_path)
	leak.damage_zone(leak.zone("fuel"), 99999.0)
	var t_leak := Hangar.repair_seconds(leak)
	_check("a fuel cell torn open (heavy leak %.1f kg/s) takes about 2 min (%d s)" % [leak.fuel_leak, int(t_leak)],
		t_leak >= 100.0 and t_leak <= 140.0)
	var wreck := HeliDamageModel.from_file(AircraftDef.by_id("uh60").damage_path)
	for z in wreck.zones:
		z.hp = z.max_hp * 0.2
	wreck.tail_separated = true
	_check("a shot-up aircraft takes longer, up to %d s (%d s)" % [int(Hangar.MAX_TIME), int(Hangar.repair_seconds(wreck))],
		Hangar.repair_seconds(wreck) > t_leak and Hangar.repair_seconds(wreck) <= Hangar.MAX_TIME)

	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	heli.def = AircraftDef.by_id("uh60")
	world.add_child(heli)
	var battle := Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)     # nobody fighting
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	var fob := FobService.new()
	world.add_child(fob)
	fob.setup(heli, battle, null)
	var changed := [0]
	heli.aircraft_changed.connect(func() -> void: changed[0] += 1)
	fob.swap_to = func(id: String) -> void:
		battle.unload_for_swap()
		heli.change_aircraft(AircraftDef.by_id(id))
	for n in [heli, battle, fob]:
		n.set_process(false)
		n.set_physics_process(false)
	_run(heli, battle, fob, 3.0)
	_check("8 aboard the Black Hawk", battle.aboard() == 8)
	_check("SWAP is possible landed at the base", fob.can_swap())

	heli.damage.damage_zone(heli.damage.zone("fuel"), 99999.0)
	var uh60_mass := float(heli.fm.mass)
	_check("the Mi-8 is ready in the hangar", fob.hangar.is_ready("mi8"))
	var why := fob.swap("mi8")
	_check("swapped to the Mi-8 (%s)" % why, why == "" and heli.def.id == "mi8" and changed[0] == 1)
	_check("the new model is the Mi-8's (%s)" % heli.model.scene_file_path, heli.model.scene_file_path == AircraftDef.by_id("mi8").model_path)
	_check("the Mi-8 flies with its own numbers (mass %d kg, was %d)" % [heli.fm.mass, uh60_mass],
		heli.fm.mass == float(AircraftDef.by_id("mi8").flight.get("mass", heli.fm.mass)) and heli.fm.mass != uh60_mass)
	_check("the Mi-8 is whole (%.2f) and its guns are its own" % heli.damage.integrity(),
		heli.damage.integrity() >= 0.999 and heli.damage.fuel_leak == 0.0 and heli.guns.guns.size() > 0)
	var left := fob.hangar.seconds_left("uh60")
	_check("the Black Hawk is in the hangar for about 2 min (%d s)" % int(left), left >= 100.0 and left <= 140.0)
	_check("and can't be taken back yet (%s)" % fob.swap("uh60"), fob.swap("uh60") != "" and heli.def.id == "mi8")
	_check("the squad got out (%d aboard)" % battle.aboard(), battle.aboard() == 0)
	_run(heli, battle, fob, 40.0)
	var seats := AircraftDef.by_id("mi8").seats.size()
	_check("the squad boarded the Mi-8 (%d of %d)" % [battle.aboard(), mini(8, seats)], battle.aboard() == mini(8, seats))

	_run(heli, battle, fob, left - 40.0 + 2.0)
	_check("the Black Hawk is out of the hangar after %d s" % int(left), fob.hangar.is_ready("uh60"))
	why = fob.swap("uh60")
	_check("swapped back to the Black Hawk (%s)" % why, why == "" and heli.def.id == "uh60")
	_check("the Mi-8 needed no repair (%d s)" % int(fob.hangar.seconds_left("mi8")), fob.hangar.is_ready("mi8"))
	_check("Black Hawk numbers again (mass %d kg)" % heli.fm.mass, heli.fm.mass == uh60_mass)
	_run(heli, battle, fob, 40.0)
	_check("squad back aboard the Black Hawk (%d)" % battle.aboard(), battle.aboard() == 8)

	# every other aircraft in turn: its own weapons, sight and seats, nothing left over
	for id: String in AircraftDef.ORDER:
		var d := AircraftDef.by_id(id)
		if not d.available() or id == heli.def.id:
			continue
		why = fob.swap(id)
		var sights := 0
		var missile_nodes := 0
		for c in heli.get_children():
			if c is GunnerSight:
				sights += 1
			if c is HeliMissiles:
				missile_nodes += 1
		_run(heli, battle, fob, 40.0)
		var want := mini(8, d.seats.size())
		_check("%s: swapped (%s), sight %s, one missile launcher, %d of %d aboard, %s" % [
			d.display_name, why, heli.sight != null, battle.aboard(), want, d.role_text()],
			why == "" and heli.def.id == id and (heli.sight != null) == (sights == 1) and sights <= 1
			and missile_nodes == 1 and heli.missiles.has_missiles() == not d.missile_muzzles.is_empty()
			and heli.cannon.fitted() == not d.fixed_gun.is_empty() and battle.aboard() == want)
	why = fob.swap("uh60")
	_run(heli, battle, fob, 40.0)
	_check("back in the Black Hawk with the squad (%s, %d aboard)" % [why, battle.aboard()], heli.def.id == "uh60" and battle.aboard() == 8)

	# and it flies: engine on, collective up, it leaves the ground
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	for i in int(6.0 / DT):
		heli.fm.collective = 0.85
		heli.fm.step(DT)
	_check("the Black Hawk lifts off after the swaps (%.1f m)" % heli.fm.pos.y, heli.fm.pos.y > 2.0)
	_check("no SWAP in the air", not fob.can_swap())

	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _run(heli: Helicopter, battle: Battlefield, fob: FobService, seconds: float) -> void:
	for i in int(seconds / DT):
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)
		fob.step(DT)


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1
