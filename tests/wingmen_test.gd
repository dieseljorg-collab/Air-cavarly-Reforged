extends SceneTree
## AI wingmen: godot --headless --path . --script res://tests/wingmen_test.gd
## 1. Free flight with 3 wingmen: AH-6, UH-60 (with its own squad aboard) and UH-1B parked on
##    the pads beside the player's, out of missions and co-op only.
## 2. They start up when the player does, lift off with them and hold formation on a cross
##    country flight (never into the ground), then land beside the player.
## 3. Escort: insurgents near the player get rocket and gun runs and door-gun fire.
## 3b. An enemy Mi-8 near the player gets a minigun run from VIPER 2.
## 4. ATTACK: the lift lands its squad short of the nearest enemy position and goes back to base;
##    once the position falls it picks them up and takes them on to the next one.
## 5. A wingman shot down comes down, its crew start a CSAR call, a replacement is on its way.
## 6. The dynamic campaign has them; missions don't.
## 7. The setting: 0 wingmen = none, and no WINGMEN menu button.

const DT := 1.0 / 30.0

var fails := 0
var heli: Helicopter
var battle: Battlefield
var wing: Wingmen
var bullets: Bullets
var min_agl := INF
var csar: CsarDirector
var _states := {}
var _trace: Array[String] = []


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


## The player's aircraft flies along at `vel` (or sits still), everything else runs.
func _run(seconds: float, vel := Vector3.ZERO, until: Callable = Callable()) -> float:
	var t := 0.0
	while t < seconds:
		if not heli.fm.on_ground:
			var v := vel
			if vel.length() > 1.0:
				# terrain following like a pilot would: towards 70 m up, at most 8 m/s up or down
				var ahead: float = heli.fm.ground_height.call(heli.fm.pos + vel * 3.0)
				var gy: float = maxf(heli.fm.ground_height.call(heli.fm.pos), ahead)
				v.y = clampf((gy + 70.0 - heli.fm.pos.y) * 0.5, -8.0, 8.0)
			heli.fm.pos += v * DT
			heli.fm.vel = v
			if vel.length() > 1.0:
				heli.fm.basis = Basis(Vector3.UP, atan2(-vel.x, -vel.z))
			heli.global_transform = Transform3D(heli.fm.basis, heli.fm.pos)
		battle._physics_process(DT)
		wing.step(DT)
		bullets._physics_process(DT)
		if csar:
			csar._physics_process(DT)
			if csar.site:
				csar.site._physics_process(DT)
		for w: Wingmen.Wingman in wing.wingmen:
			var h := w.heli
			h._physics_process(DT)
			h._process(DT)
			h.rockets._physics_process(DT)
			if not w.pilot.on_ground and w.pilot.ready_to_fly() and not w.down and w.state in ["form", "run", "attack_site"] \
					and Vector2(w.pilot.vel.x, w.pilot.vel.z).length() > 10.0:
				min_agl = minf(min_agl, w.pilot.agl(heli.fm.ground_height))
		for w: Wingmen.Wingman in wing.wingmen:
			if _states.get(w.callsign, "") != w.state:
				_states[w.callsign] = w.state
				_trace.append("%s %s" % [w.callsign, w.state])
		t += DT
		if until.is_valid() and until.call():
			break
	return t


func _main() -> void:
	preload("res://tests/sample_missions.gd").add()
	MissionDirector.selected = ""
	CampaignDirector.on = false
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 3
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	wing = world.get_node_or_null("Wingmen")
	bullets = world.get_node("Bullets")
	csar = world.get_node_or_null("CSAR")
	_check("free flight has the Wingmen", wing != null)
	if wing == null:
		quit(1)
		return
	var enemy_air: EnemyAirWing = world.get_node_or_null("EnemyAir")
	for n in [heli, battle, world.get_node("AirDefense"), world.get_node("FobService"), csar, world.get_node("RadioCalls"), wing, bullets, enemy_air, world.get_node_or_null("Medevac")]:
		if n:
			n.set_process(false)
			n.set_physics_process(false)
	var said: Array[String] = []
	battle.said.connect(func(t: String) -> void: said.append(t))
	var controls: TouchControls = heli.controls

	# 1. on the pads
	var ids := []
	for w: Wingmen.Wingman in wing.wingmen:
		ids.append(w.heli.def.id)
	_check("three wingmen: %s" % ", ".join(ids), ids == ["ah6", "uh60", "uh1b"])
	var parked := true
	for w: Wingmen.Wingman in wing.wingmen:
		parked = parked and w.state == "parked" and w.pilot.on_ground and w.pilot.pos.distance_to(w.home) < 1.0
	_check("parked on the pads beside the player's", parked)
	var lift: Wingmen.Wingman = wing.wingmen[1]
	_check("the UH-60 has its own squad of 8 aboard", lift.squad != null and battle.aboard(lift.squad) == 8)
	_check("the player's squad still 8 aboard", battle.aboard() == 8)
	_check("enemies shoot at wingmen too", (world.get_node("AirDefense") as AirDefense).targets.size() == 4)
	_check("WINGMEN button in the menu says ESCORT", str(controls.labels.get("wingmen", "")) == "WINGMEN: ESCORT" and not controls.hidden_buttons.has("wingmen"))

	# 2. start up, lift off, formation
	heli.fm.engine_on = true
	_run(5.0)
	_check("engines starting with the player's", wing.wingmen.all(func(w): return w.pilot.engine_on and w.pilot.rpm > 0.2))
	heli.fm.on_ground = false
	heli.fm.pos = Vector3(0, 40, 0)
	_run(16.0)
	var t := _run(60.0, Vector3.ZERO, func() -> bool: return wing.wingmen.all(func(w): return not w.pilot.on_ground))
	_check("all three airborne after the player lifts off (%.0f s)" % (t + 16.0), wing.wingmen.all(func(w): return not w.pilot.on_ground))
	# cross country, heading north-west over the hills at 45 m/s (no stopping to fight)
	wing.engage_radius = 0.0
	var vel := Vector3(-30, 0, -34)
	_run(70.0, vel)
	wing.engage_radius = Wingmen.ENGAGE_NEAR_PLAYER
	var worst := 0.0
	for w: Wingmen.Wingman in wing.wingmen:
		var d := w.pilot.pos.distance_to(wing._slot_point(w))
		worst = maxf(worst, d)
		print("  %s %s: %.0f m off its slot, %.0f m up, %s" % [w.callsign, w.heli.def.id, d, w.pilot.agl(heli.fm.ground_height), w.state])
	_check("holding formation after 70 s of cross country flight (worst %.0f m)" % worst, worst < 150.0)
	_check("never lower than 8 m over the ground in flight (lowest %.1f m)" % min_agl, min_agl > 8.0)
	# land: they put down beside us
	var spot := heli.fm.pos
	spot.y = heli.fm.ground_height.call(spot)
	heli.fm.pos = spot
	heli.fm.vel = Vector3.ZERO
	heli.fm.on_ground = true
	heli.global_transform = Transform3D(heli.fm.basis, heli.fm.pos)
	t = _run(150.0, Vector3.ZERO, func() -> bool: return wing.wingmen.all(func(w): return w.pilot.on_ground))
	var near := 0.0
	for w: Wingmen.Wingman in wing.wingmen:
		near = maxf(near, Vector2(w.pilot.pos.x - spot.x, w.pilot.pos.z - spot.z).length())
	_check("landed beside the player in %.0f s (furthest %.0f m)" % [t, near], wing.wingmen.all(func(w): return w.pilot.on_ground) and near < 120.0)

	# 3. escort: insurgents near the player
	heli.fm.on_ground = false
	heli.fm.pos = Vector3(2400, 0, 1200)
	heli.fm.pos.y = heli.fm.ground_height.call(heli.fm.pos) + 80.0
	for w: Wingmen.Wingman in wing.wingmen:
		w.pilot.reset(heli.fm.pos + Vector3(40 * (w.index + 1), 0, 60), 0.0)
		w.pilot.pos.y = heli.fm.pos.y
		w.pilot.on_ground = false
		w.pilot.rpm = 1.0
		w.pilot.engine_on = true
		wing._set_state(w, "form")
	var hp := heli.fm.pos
	var hunters := battle.spawn_hunters(hp + Vector3(-300, 0, -500), ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman"], hp + Vector3(-250, 0, -700), "Test")
	print("  %d insurgents 600-700 m away" % hunters.size())
	var before_rockets: int = wing.wingmen[0].heli.rockets.left
	var before_gun: int = wing.wingmen[0].heli.cannon.ammo
	var seen := {"runs": false, "door": false}
	var dead := func() -> int:
		var n := 0
		for s in hunters:
			if not s.alive():
				n += 1
		return n
	t = _run(150.0, Vector3.ZERO, func() -> bool:
		for w: Wingmen.Wingman in wing.wingmen:
			if w.state == "run":
				seen["runs"] = true
			for side in w.heli.remote_guns:
				if bool(w.heli.remote_guns[side][2]):
					seen["door"] = true
		return dead.call() >= hunters.size())
	var fired_r: int = before_rockets - wing.wingmen[0].heli.rockets.left
	var fired_g: int = before_gun - wing.wingmen[0].heli.cannon.ammo
	_check("escorts make attack runs (VIPER 2: %d rockets, %d minigun rounds)" % [fired_r, fired_g], seen["runs"] and fired_r > 0 and fired_g > 0)
	_check("door gunners open up", seen["door"])
	_check("%d of %d insurgents down in %.0f s" % [dead.call(), hunters.size(), t], dead.call() >= 3)

	# 3b. an enemy Mi-8 near the player: VIPER 2 goes for it with its miniguns, the door guns too
	_check("enemy Mi-8s on the map", enemy_air != null and not enemy_air.crews.is_empty())
	if enemy_air and not enemy_air.crews.is_empty():
		var hip: Helicopter = enemy_air.crews[0].heli
		hip.set_physics_process(false)
		hip.visible = true              # (parked, far from the player, it is not drawn)
		hip.fm.pos = heli.fm.pos + Vector3(350, 20, -450)
		hip.fm.on_ground = false
		hip.fm.vel = Vector3.ZERO
		hip.global_transform = Transform3D(hip.fm.basis, hip.fm.pos)
		for w: Wingmen.Wingman in wing.wingmen:
			wing._set_state(w, "form")
		var hits0: int = hip.damage.rounds_hit
		wing.wingmen[0].heli.rockets.left = before_rockets       # as if he had just been home to rearm
		wing.wingmen[0].heli.cannon.ammo = before_gun
		var seen_air := {"run": false}
		t = _run(60.0, Vector3.ZERO, func() -> bool:
			if wing.wingmen[0].state == "run" and wing.wingmen[0].target == hip:
				seen_air["run"] = true
			return hip.fm.crashed or (seen_air["run"] and hip.damage.rounds_hit - hits0 > 40))
		print("  viper: ", wing.wingmen[0].state, " target ", wing.wingmen[0].target, " hip at ", hip.global_position.distance_to(heli.fm.pos))
		_check("VIPER 2 and the door gunners attack the enemy Mi-8 (%d hits in %.0f s%s)" % [hip.damage.rounds_hit - hits0, t, ", down" if hip.fm.crashed else ""],
			(seen_air["run"] or hip.fm.crashed or hip.damage.rounds_hit - hits0 >= 20) and hip.damage.rounds_hit - hits0 > 0)
		hip.fm.pos = Vector3(-5000, 3000, -5000)       # out of the way
		hip.global_transform = Transform3D(hip.fm.basis, hip.fm.pos)
		battle.air_targets.erase(hip)

	# 4. ATTACK: air assault with the lift
	_trace.clear()
	heli.fm.pos = Vector3(300, 0, 200)
	heli.fm.pos.y = heli.fm.ground_height.call(heli.fm.pos) + 100.0
	var s0 := wing._site_near(heli.fm.pos)
	print("  nearest enemy position: %s" % battle.site_name(s0))
	wing.set_order("attack")
	_check("MENU label ATTACK", str(controls.labels["wingmen"]) == "WINGMEN: ATTACK")
	t = _run(400.0, Vector3.ZERO, func() -> bool: return lift.state == "to_base" and lift.state_t > 2.0)
	var out := 0
	var near_site := 0
	for s in wing._squad_on_ground(lift):
		out += 1
		if s.pos.distance_to(battle.site_position(s0)) < Wingmen.LZ_STANDOFF + 120.0:
			near_site += 1
	_check("HAWK 3 put its squad down short of %s and is heading back (%.0f s, %d out, %d near)" % [battle.site_name(s0), t, out, near_site],
		lift.state == "to_base" and out >= 6 and near_site >= 6 and battle.aboard(lift.squad) == 0)
	print("  ", ", ".join(_trace))
	_check("the squad goes for the position", lift.squad.site == s0 or lift.squad.has_objective)
	var gun: Wingmen.Wingman = wing.wingmen[0]
	_check("VIPER 2 works over the position (%s)" % gun.state, gun.state in ["attack_site", "run", "to_base", "rearm"])

	# 4b. the position falls: the lift fetches its squad and takes them on (via the base)
	for e in battle.soldiers:
		if e.team == SoldierBrain.ENEMY and e.pos.distance_to(battle.site_position(s0)) < 400.0:
			e.health = 0.0
			e._die()
	battle.captured[s0] = true
	var fit := wing._squad_on_ground(lift).filter(func(x): return x.alive()).size()
	_trace.clear()
	t = _run(400.0, Vector3.ZERO, func() -> bool: return lift.state == "to_base" and battle.aboard(lift.squad) > 0)
	print("  ", ", ".join(_trace))
	_check("%s taken: HAWK 3 lands by its squad and picks them up (%.0f s, %d of %d aboard)" % [battle.site_name(s0), t, battle.aboard(lift.squad), fit],
		battle.aboard(lift.squad) >= fit - 1 and fit > 0)
	t = _run(400.0, Vector3.ZERO, func() -> bool: return lift.state == "lz_in" and lift.site != s0)
	_check("then on to the next position, %s (%.0f s)" % [battle.site_name(lift.site) if lift.site >= 0 else "?", t], lift.state == "lz_in" and lift.site != s0)

	# 5. shot down
	csar.site = null                  # no random crash running just now
	csar.next_t = 1e9
	var sabre: Wingmen.Wingman = wing.wingmen[2]
	sabre.pilot.pos = Vector3(1800, 0, 1400)
	sabre.pilot.pos.y = heli.fm.ground_height.call(sabre.pilot.pos) + 60.0
	for z in sabre.heli.damage.zones:
		if z.system == "engine":
			sabre.heli.damage.damage_zone(z, z.max_hp * 2.0)
	t = _run(30.0, Vector3.ZERO, func() -> bool: return not sabre in wing.wingmen)
	_check("SABRE 4 shot down comes down and crashes (%.0f s)" % t, sabre.down and sabre.pilot.crashed and not sabre in wing.wingmen)
	print("  csar site: ", csar.site, " ", csar.site.callsign if csar.site else "")
	_check("its crew make a MAYDAY: CSAR as SABRE 4", csar.site != null and csar.site.callsign == "SABRE 4")
	_check("a replacement is on its way", wing._pending.size() == 1)
	_run(Wingmen.REPLACE_AFTER + 1.0)
	var back := false
	for w: Wingmen.Wingman in wing.wingmen:
		back = back or w.callsign == "SABRE 4"
	print("  after: ", wing.status().map(func(x): return "%s %s" % [x["callsign"], x["state"]]), " pending ", wing._pending)
	_check("the replacement SABRE 4 launches from the base", back)
	world.queue_free()
	await process_frame

	# 6. the campaign has them too; a mission doesn't
	CampaignDirector.on = true
	CampaignDirector.state = CampaignState.fresh(MapLayout.SITES)
	GameSettings.wingmen = 2
	var w3: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(w3)
	await process_frame
	var cw: Wingmen = w3.get_node_or_null("Wingmen")
	_check("the campaign has 2 wingmen", w3.get_node_or_null("Campaign") != null and cw != null and cw.wingmen.size() == 2)
	w3.queue_free()
	CampaignDirector.on = false
	CampaignDirector.state = null
	await process_frame
	MissionDirector.selected = "t_crash"
	var w4: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(w4)
	await process_frame
	_check("no wingmen in a mission", w4.get_node_or_null("Wingmen") == null)
	w4.queue_free()
	MissionDirector.selected = ""
	await process_frame

	# 7. none
	GameSettings.wingmen = 0
	var w2: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(w2)
	await process_frame
	var c2: TouchControls = (w2.get_node("BlackHawk") as Helicopter).controls
	_check("0 wingmen: none, and no WINGMEN button", w2.get_node_or_null("Wingmen") == null and c2.hidden_buttons.has("wingmen"))
	w2.queue_free()
	GameSettings.wingmen = 2
	await process_frame
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
