extends SceneTree
## More troops from the FOB, and choosing the wingmen's aircraft:
## godot --headless --path . --script res://tests/troops_test.gd
## 1. Chinook landed at the FOB with its squad of 8: REQUEST TROOPS sends fire teams of 4 from
##    the barracks until all 28 seats are filled, then says the cabin is full. The newcomers have
##    their own callsigns (Fox 1-4, Golf 1-4...) and weapons, and they all walk aboard.
##    Away from the base the menu item is hidden.
## 2. Black Hawk: full with 8, nothing sent; two killed, two fresh soldiers fill their seats.
## 3. Wingman aircraft: the setting picks each wingman's aircraft and role; one that can't fly
##    the role falls back to the default. A Chinook lift wingman takes off with 16 troops.

const DT := 1.0 / 30.0
var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _main() -> void:
	GameSettings.file = "user://troops_test_settings.cfg"
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.file))
	GameSettings.load_settings()
	_chinook()
	_blackhawk()
	await _wingmen()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _make(id: String) -> Array:
	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	heli.def = AircraftDef.by_id(id)
	world.add_child(heli)
	var battle := Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)     # nobody fighting
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	var controls := TouchControls.new()
	world.add_child(controls)
	var fob := FobService.new()
	world.add_child(fob)
	fob.setup(heli, battle, controls)
	for n in [heli, battle, fob, controls]:
		n.set_process(false)
		n.set_physics_process(false)
	_run(heli, battle, fob, 3.0)
	return [world, heli, battle, fob, controls]


func _run(heli: Helicopter, battle: Battlefield, fob: FobService, seconds: float, until := Callable()) -> void:
	for i in int(seconds / DT):
		heli._physics_process(DT)
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)
		fob.step(DT)
		if until.is_valid() and until.call():
			return


# --- 1. Chinook ------------------------------------------------------------------------------
func _chinook() -> void:
	print("== CH-47 at the FOB")
	var m := _make("ch47")
	var heli: Helicopter = m[1]
	var battle: Battlefield = m[2]
	var fob: FobService = m[3]
	var controls: TouchControls = m[4]
	var seats := heli.def.seats.size()
	_check("the Chinook seats 28 (%d) and starts with 8 aboard (%d)" % [seats, battle.aboard()], seats == 28 and battle.aboard() == 8)
	_check("seat yaws for every seat", heli.def.seat_yaws.size() == seats)
	_check("REQUEST TROOPS in the menu: %s" % controls.labels.get("troops", ""),
		not controls.hidden_buttons.has("troops") and controls.labels.get("troops", "") == "REQUEST TROOPS 8/28")
	var sent := []
	for i in 6:
		controls.action.emit("troops")
		sent.append(battle.free_seats())
	_check("five requests fill the seats, the sixth finds none (free after each: %s)" % str(sent), sent == [16, 12, 8, 4, 0, 0])
	_run(heli, battle, fob, 90.0, func() -> bool: return battle.aboard() == seats)
	_check("all 28 aboard after walking out of the barracks (%d)" % battle.aboard(), battle.aboard() == seats)
	fob.step(DT)
	_check("label says 28/28 (%s)" % controls.labels.get("troops", ""), controls.labels.get("troops", "") == "REQUEST TROOPS 28/28")
	var names := {}
	var roles := {}
	var seat_ids := {}
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY:
			names[s.callsign] = true
			roles[s.role] = int(roles.get(s.role, 0)) + 1
			seat_ids[battle._seat_of.get(s.id, -1)] = true
	_check("28 different callsigns (%d), e.g. Fox 1 and Kilo 4" % names.size(), names.size() == 28 and names.has("Fox 1") and names.has("Kilo 4"))
	_check("one soldier per seat (%d seats used)" % seat_ids.size(), seat_ids.size() == 28)
	_check("weapons spread over the teams: %s" % str(roles), int(roles.get("medic", 0)) == 4 and int(roles.get("rpg", 0)) == 3)
	# off the base: hidden
	heli.fm.pos = Vector3(500, heli.fm.pos.y, 500)
	heli.global_position = heli.fm.pos
	fob.step(DT)
	_check("hidden away from the base", controls.hidden_buttons.has("troops"))
	_check("asking anyway sends nobody", fob.request_troops() == 0)
	(m[0] as Node).free()


# --- 2. Black Hawk ------------------------------------------------------------------------
func _blackhawk() -> void:
	print("== UH-60 at the FOB")
	var m := _make("uh60")
	var heli: Helicopter = m[1]
	var battle: Battlefield = m[2]
	var fob: FobService = m[3]
	_check("full with 8: nobody sent", battle.request_troops() == 0)
	var killed := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and killed < 2:
			s.state = SoldierBrain.State.DEAD
			s.health = 0.0
			killed += 1
	var n := fob.request_troops()
	_check("two killed: two fresh soldiers sent (%d)" % n, n == 2)
	_run(heli, battle, fob, 60.0, func() -> bool: return battle.aboard() == 8)
	_check("8 aboard again (%d)" % battle.aboard(), battle.aboard() == 8)
	(m[0] as Node).free()


# --- 3. wingmen ------------------------------------------------------------------------------
func _wingmen() -> void:
	print("== wingman aircraft")
	var f := Wingmen.fleet()
	_check("defaults: AH-6 gunship, UH-60 lift, UH-1B gunship", f[0][0] == "ah6" and f[1][0] == "uh60" and f[1][1] == "lift" and f[2][0] == "uh1b")
	_check("Chinook flies lift only (%s)" % str(Wingmen.roles_for(AircraftDef.by_id("ch47"))), Wingmen.roles_for(AircraftDef.by_id("ch47")) == ["lift"])
	_check("Mi-8 can do both (%s)" % str(Wingmen.roles_for(AircraftDef.by_id("mi8"))), Wingmen.roles_for(AircraftDef.by_id("mi8")).size() == 2)
	GameSettings.set_wingman(1, "ch47", "lift")
	GameSettings.set_wingman(2, "mi35", "gunship")
	GameSettings.set_wingman(0, "ch47", "gunship")        # can't: stays the AH-6
	GameSettings.load_settings()                          # saved and read back
	f = Wingmen.fleet()
	_check("saved: %s" % str(f), f[0][0] == "ah6" and f[1] == ["ch47", "lift", "HAWK 3"] and f[2] == ["mi35", "gunship", "SABRE 4"])
	# the picker lists the Mi-8 twice and the Chinook once
	var picker := WingmanPicker.new()
	root.add_child(picker)
	picker.open()
	_check("picker: three wingmen", picker.rows().size() == 3)
	picker._on_pressed("pick:slot1")
	var ids := picker.rows().map(func(r): return String(r["id"]))
	_check("the NATO list first, without the Mi-8", not ids.has("mi8:lift"))
	picker._on_pressed("side:russian")
	ids.append_array(picker.rows().map(func(r): return String(r["id"])))
	picker._on_pressed("side:nato")
	_check("aircraft lists for HAWK 3: ch47:lift and mi8 both ways, no ch47:gunship",
		ids.has("ch47:lift") and ids.has("mi8:lift") and ids.has("mi8:gunship") and not ids.has("ch47:gunship"))
	_check("current one marked", picker.rows().any(func(r): return r["id"] == "ch47:lift" and r["current"]))
	picker._on_pressed("pick:mi8:lift")
	_check("picked: HAWK 3 flies the Mi-8 now, back on the wingmen list", Wingmen.fleet()[1][0] == "mi8" and picker.slot == -1)
	GameSettings.set_wingman(1, "ch47", "lift")
	picker.free()

	MissionDirector.selected = ""
	CampaignDirector.on = false
	GameSettings.wingmen = 3
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var wing: Wingmen = world.get_node_or_null("Wingmen")
	var battle: Battlefield = world.get_node("Battlefield")
	var got := []
	for w: Wingmen.Wingman in wing.wingmen:
		got.append("%s %s %s" % [w.callsign, w.heli.def.id, w.role])
	_check("in the game: %s" % ", ".join(got), got == ["VIPER 2 ah6 gunship", "HAWK 3 ch47 lift", "SABRE 4 mi35 gunship"])
	var lift: Wingmen.Wingman = wing.wingmen[1]
	_check("the Chinook wingman carries 16 of its own (%d)" % (battle.aboard(lift.squad) if lift.squad else -1),
		lift.squad != null and battle.aboard(lift.squad) == 16)
	world.queue_free()
	await process_frame
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.file))
