extends Node3D
## The area of operations: the Fulda Gap of 1988 round Sickels Army Airfield (see scripts/world/ and MapLayout
## for where things are), streamed in sections round the camera (MapStreamer). Builds the helicopter,
## camera, touch controls, the squad and the enemy.

var terrain: Terrain
var settlements: Settlements
## What an aircraft can fly into: buildings, walls and the loaded trees.
var obstacle_index := ObstacleIndex.new()
var weather: Weather
var night: NightWorld
var streamer: MapStreamer


func _ready() -> void:
	var t0 := Time.get_ticks_msec()
	var env := _environment()
	# SETTINGS > GRAPHICS: shadows, MSAA, 3D resolution, frame cap (before anything is drawn)
	GameSettings.ensure_loaded()
	GraphicsQuality.apply(GameSettings.graphics(), get_viewport(), get_node("Sun") as DirectionalLight3D, env)
	BatterySaver.game_scene = self       # frame cap / sim rate while flying (SETTINGS > BATTERY SAVER)
	var sky := Weather.choose()          # before the map: in winter the land is made with snow on it
	Winter.begin(WeatherDef.winter(sky))
	MapLayout.use(MapLayout.choose())    # do the Soviets hold the villages round the base in this game?
	var coop := NetSession.session().active and NetSession.session().in_game
	# DEFENSE: hold Fulda against the Soviet Army (single player)
	var defense := DefenseDirector.on and not coop and not MissionDirector.active()
	DefenseDirector.on = defense
	if defense:
		MarineDirector.on = false
		CampaignDirector.on = false
		DefenseDirector.prepare_map()
	MissionDirector.prepare_map()
	terrain = Terrain.new()
	MapLayout.apply(terrain)
	terrain.prepare()                    # sections are made as they are needed
	CombatMath.ground = terrain          # hills block sight and fire for the infantry too
	# MARINE: the player rides in the back; an AI crew flies (single player, free play only)
	var marine := MarineDirector.on and not coop and not MissionDirector.active()
	if not marine:
		MarineDirector.on = false
	var start := Vector3.ZERO
	var rides_with := NetSession.session().pilot_of(NetSession.session().my_id()) if coop else 0     # another player flies us
	if coop:
		start = NetSession.session().spawn_point(int(NetSession.session().players.get(rides_with, {}).get("slot", NetSession.session().my_slot())))
	var home := MissionDirector.home()        # a mission may start somewhere else than at the base
	if home != Vector2.INF:
		start = Vector3(home.x, 0.0, home.y)
	var t1 := Time.get_ticks_msec()
	settlements = Settlements.new()
	settlements.name = "Settlements"
	add_child(settlements)
	settlements.build(terrain)
	var t2 := Time.get_ticks_msec()
	var view := TerrainView.new()
	view.name = "Terrain"
	add_child(view)
	view.setup(terrain)
	var veg := Vegetation.new()
	veg.name = "Vegetation"
	add_child(veg)
	for box in settlements.obstacles:
		obstacle_index.add(box, "solid")
	# walls and buildings knocked down: the aircraft no longer hits them, but their rubble
	settlements.destructibles.obstacles_changed.connect(func(removed: Array, added: Array) -> void:
		for b: AABB in removed:
			obstacle_index.remove_box(b)
		for b: AABB in added:
			obstacle_index.add(b, "solid"))
	HeliRockets.hit_world = settlements.destructibles.segment_hit   # rockets burst on walls
	veg.index = obstacle_index
	veg.setup(terrain, MapLayout.clearings())
	var grass := GrassField.new()          # tufts round the camera, close up
	add_child(grass)
	grass.setup(terrain, view, veg)
	streamer = MapStreamer.new()
	streamer.name = "MapStreamer"
	add_child(streamer)
	var towns := GermanyTowns.new()
	towns.name = "Towns"
	add_child(towns)
	towns.setup(terrain, obstacle_index)
	var damage := TownDamage.new()          # before the houses come: shot to pieces, they fall
	damage.name = "TownDamage"
	add_child(damage)
	damage.setup(terrain, towns, obstacle_index, settlements.destructibles)
	streamer.towns = towns
	streamer.setup(terrain, view, veg, start)
	_helipad()
	# wind, sky, fog, cloud and dust (co-op: the host's weather)
	weather = Weather.new()
	weather.name = "Weather"
	add_child(weather)
	weather.setup(sky, env, get_node("Sun") as DirectionalLight3D, terrain, ground_height)
	# day, dusk or night (co-op: the host's; a mission may fix its own) over the weather's sky
	night = NightWorld.new()
	night.name = "Night"
	add_child(night)
	night.setup(NightWorld.choose(), env, get_node("Sun") as DirectionalLight3D, weather, settlements)
	Fx.begin(self, get_node("Sun") as DirectionalLight3D, env)
	Sight.begin(weather, night)
	towns.set_dark(float(night.t["dark"]) if night.is_dark() else 0.0)     # lit windows
	print("World built in %d ms (setup %d, settlements %d, near map %d): %d of %d sections, %d trees, %d bushes, %d rocks, %d obstacles" % [
		Time.get_ticks_msec() - t0, t1 - t0, t2 - t1, Time.get_ticks_msec() - t2,
		terrain.ready_count(), terrain.sections * terrain.sections,
		veg.tree_count, veg.bush_count, veg.rock_count, settlements.obstacles.size()])

	GameSettings.apply_fuel()             # how fast the engines drink (SETTINGS > FUEL USE)
	var heli := Helicopter.new()
	heli.name = "BlackHawk"
	if coop:
		# co-op: our own pad, and the helicopter we picked in the lobby
		heli.spawn = start
		heli.def = AircraftDef.by_id(NetSession.session().aircraft_of(NetSession.session().my_id()))
		heli.riding = rides_with != 0
		heli.remote = heli.riding
	elif marine:
		var tdef := AircraftDef.by_id(MarineDirector.transport_id)
		heli.def = tdef if tdef.available() and not tdef.seats.is_empty() else AircraftDef.by_id(AircraftDef.DEFAULT)
	else:
		heli.def = AircraftDef.by_id(GameSettings.aircraft())
		if defense and heli.def.id in DefenseDirector.NOT_HERE:
			heli.def = AircraftDef.by_id("uh60")
		if MissionDirector.active():
			heli.def = AircraftDef.by_id(MissionDirector.aircraft_for(MissionDefs.find(MissionDirector.selected), heli.def.id))
		if home != Vector2.INF:
			heli.spawn = Vector3(home.x, ground_height(start), home.y)
	# the player's own aircraft keeps its patches and wear from flight to flight (AirframeKeeper)
	var keeps_log := not coop and not marine and not MissionDirector.training()
	var in_shop := ""
	if keeps_log:
		var ready_id := AirframeLog.current().ready_or_other(heli.def.id, DefenseDirector.NOT_HERE if defense else [])
		if ready_id != heli.def.id:
			var wanted := heli.def
			heli.def = AircraftDef.by_id(ready_id)
			if MissionDirector.active():
				heli.def = AircraftDef.by_id(MissionDirector.aircraft_for(MissionDefs.find(MissionDirector.selected), ready_id))
			# (a mission may need just that one: then he is lent another of the type)
			in_shop = wanted.display_name if heli.def.id != wanted.id else ""
	if heli.def.plane:
		if coop:
			heli.def = AircraftDef.by_id(AircraftDef.DEFAULT)      # everyone starts from a pad
		else:
			var rw: Array = MapLayout.runway_start()
			heli.spawn = rw[0]
			heli.spawn_heading = rw[1]
	add_child(heli)
	heli.fm.ground_height = ground_height
	wire_crash_world(heli.fm)

	var layer := CanvasLayer.new()
	add_child(layer)
	var controls := TouchControls.new()
	# the ATGM sight picture sits under the buttons (drawn first, takes no touches); always there,
	# since the pilot can change to a missile-armed aircraft at the base (shows only with missiles)
	var atgm := AtgmSight.new()
	atgm.heli = heli
	atgm.controls = controls
	atgm.ground_height = ground_height
	var g_view := GView.new()
	g_view.setup(heli)
	layer.add_child(g_view)
	layer.add_child(atgm)
	layer.add_child(controls)
	controls.crew_seat = heli.riding
	heli.attach_controls(controls)
	var haptics := Haptics.new()
	haptics.name = "Haptics"
	add_child(haptics)
	haptics.setup(heli)

	var bullets := Bullets.new()
	bullets.name = "Bullets"
	bullets.ground_height = ground_height
	add_child(bullets)
	heli.guns.bullets = bullets
	heli.cannon.bullets = bullets
	var gun_controls := GunControls.new()
	gun_controls.guns = heli.guns
	gun_controls.controls = controls
	if not heli.guns.available():
		controls.hidden_buttons["gunner"] = true
	controls.action.connect(func(id: String) -> void:
		if id == "gunner":
			gun_controls.cycle())
	layer.add_child(gun_controls)     # after the flight controls, so it sees touches first
	gun_controls.station_changed.connect(func(s: String) -> void:
		var names := {"": "PILOT", "L": "LEFT DOOR GUN: swipe to aim, hold FIRE", "R": "RIGHT DOOR GUN: swipe to aim, hold FIRE"}
		controls.show_message(names[s], 2.0))

	var sight_controls := SightControls.new()  # idle unless the aircraft has a gunner sight
	sight_controls.heli = heli
	sight_controls.controls = controls
	layer.add_child(sight_controls)     # on top: FIRE / ZOOM see touches before the flight controls
	if heli.sight == null:
		controls.hidden_buttons["sight"] = true

	var cam := HeliCamera.new()
	add_child(cam)
	cam.gun_controls = gun_controls
	cam.setup(heli, controls)
	if not marine and rides_with == 0:
		_full_cockpit(heli, cam, controls, layer)
	weather.attach(heli, cam, layer)
	night.attach(heli, controls, self)

	# the squad in the cabin and the enemy position they get dropped against
	var battle := Battlefield.new()
	battle.name = "Battlefield"
	battle.sites = MapLayout.SITES.duplicate(true)
	battle.regulars = true                 # the Soviet Army
	if MapLayout.fighting:
		battle.friendly_vehicles = GermanyBattle.FRIENDLY_VEHICLES
	else:                                  # VehicleDrill, DEFENSE and the missions add what they need
		battle.peaceful = true
		battle.default_enemies = false
		battle.friendly_vehicles = []
	battle.world_obstacles = settlements.obstacles.duplicate()
	if MapLayout.fighting:
		battle.world_obstacles.append_array(GermanyBattle.houses(terrain))
	battle.destructibles = settlements.destructibles
	battle.roofs = settlements.roofs_near      # where enemy snipers climb up
	if defense:
		DefenseDirector.configure_battle(battle)
	MissionDirector.configure_battle(battle)  # the chosen mission decides who is where
	# the dynamic campaign (single player, not in a mission): who holds which position, from the save
	var campaign := CampaignDirector.on and not coop and not MissionDirector.active() and not marine
	if campaign:
		if CampaignDirector.state == null:
			CampaignDirector.state = CampaignDirector.load_or_new()
		CampaignDirector.configure_battle(battle)
	else:
		CampaignDirector.on = false
	battle.mirror = coop and not NetSession.session().is_host   # co-op: the host's game runs the battle
	if rides_with != 0:
		battle.squad_size = 0      # our pilot has the squad
	if marine:
		battle.squad_size = Battlefield.SQUAD_SIZE - 1   # the player takes the last place
	add_child(battle)
	battle.setup(heli, controls, layer, self)
	bullets.hit_test = battle.bullet_step     # door-gun rounds hit soldiers and stop on cover
	if not battle.mirror:
		# the squad (and campaign garrisons) radio targets and mark them with smoke
		var radio_calls := RadioCalls.new()
		radio_calls.name = "RadioCalls"
		add_child(radio_calls)
		radio_calls.setup(battle, heli, controls, layer)
		if not coop and not MissionDirector.active() and not marine and not MapLayout.peaceful():
			# now and then a friendly helicopter goes down and its crew need picking up
			var csar := CsarDirector.new()
			csar.name = "CSAR"
			add_child(csar)
			csar.setup(battle, heli, controls, radio_calls.hud)
			# units calling for a medevac: ambushed patrols, convoys hit by IEDs, garrisons
			var medevac := MedevacDirector.new()
			medevac.name = "Medevac"
			add_child(medevac)
			medevac.setup(battle, heli, radio_calls.hud, campaign)
	bullets.explode = battle.small_blast      # 20 mm shells burst where they strike
	bullets.impact = battle.round_impact      # rounds kicking up dirt round a man pin him
	# the AI crew on the door guns the player isn't on (co-op: each player's own aircraft)
	if rides_with == 0:
		heli.guns.crew = CrewGunners.for_battle(battle)
	if heli.missiles:
		heli.missiles.ground_height = ground_height
		heli.missiles.blast = battle.blast_at
		heli.missiles.hit_test = battle.bullet_step
		heli.missiles.air_hit = battle.missile_air_step
	var wire_sight := func() -> void:
		if heli.sight:
			heli.sight.ground_height = ground_height
			heli.sight.ray = battle.sight_ray
		heli.set_contact_source(battle.radar_contacts)
	wire_sight.call()
	# a jet's missiles, against whoever is on the other side
	var rails := EnemyMissiles.new()
	rails.name = "JetMissiles"
	rails.battle = battle
	rails.side = -1
	add_child(rails)
	heli.weapons.air = rails
	heli.weapons.prey = func() -> Array: return battle.air_targets
	heli.weapons.vehicles = func() -> Array:
		return battle.motor_pool.vehicles.filter(func(v: VehicleBrain) -> bool: return v.team == SoldierBrain.ENEMY) if battle.motor_pool else []
	if heli.rockets:
		heli.rockets.ground_height = ground_height
		heli.rockets.blast = battle.blast_at
	heli.bombs.blast = func(at: Vector3, radius: float, damage: float, from: Vector3) -> void:
		battle.blast_at(at, radius, damage, from)
		AirStrike.show_bomb(battle, at)

	# enemies shoot back at the aircraft; where they hit decides the damage
	var air_defense: AirDefense = null
	if not battle.mirror:
		air_defense = AirDefense.new()
		air_defense.name = "AirDefense"
		add_child(air_defense)
		air_defense.setup(heli, battle)
		air_defense.weather = weather
		air_defense.night = night

	# the ground crew at the base: repair, fuel, ammunition and replacements for the squad
	var fob := FobService.new()
	fob.name = "FobService"
	add_child(fob)
	fob.setup(heli, battle, controls, layer)
	if defense:
		fob.not_here = DefenseDirector.NOT_HERE
		fob.team_size = 8
	fob.rearmed.connect(night.rearm)
	if rides_with != 0:
		fob.process_mode = Node.PROCESS_MODE_DISABLED     # the pilot's game has the ground crew
	if keeps_log:
		var keeper := AirframeKeeper.new()
		keeper.name = "Airframe"
		add_child(keeper)
		keeper.setup(heli, AirframeLog.current(), controls)
		fob.keeper = keeper
		fob.hangar = keeper.airframes.hangar
	if not coop:
		# the hangar: take another aircraft at the base (co-op: everyone keeps the one they picked)
		fob.swap_to = func(id: String) -> void:
			gun_controls.to_pilot()
			battle.unload_for_swap()
			var was_plane := heli.def.plane
			heli.change_aircraft(AircraftDef.by_id(id))
			if heli.def.plane or was_plane:
				# aeroplanes stand at the end of the runway, helicopters on the pad
				var rw: Array = MapLayout.runway_start() if heli.def.plane else [Vector3.ZERO, 0.0]
				heli.spawn = rw[0]
				heli.spawn_heading = rw[1]
				heli.fm.reset(heli.spawn, heli.spawn_heading)
				controls.collective = 0.0
			wire_sight.call()
			gun_controls.guns = heli.guns
			if heli.guns.available():
				controls.hidden_buttons.erase("gunner")
			else:
				controls.hidden_buttons["gunner"] = true
			cam.apply_aircraft()

	# sound: listens to the aircraft and the battle, nothing calls into it
	var audio := GameAudio.new()
	audio.name = "GameAudio"
	add_child(audio)
	heli.weapons.photo_taken.connect(func() -> void: audio.play_ui("a10_click", 4.0))
	heli.weapons.photos_home.connect(func(at: Vector3, seen: Array) -> void: _photos_home(at, seen, controls))
	audio.setup(heli, battle)
	# the enemy's Mi-8s at their capitals (single player for now; never in training)
	if not coop and not MissionDirector.training() and not MapLayout.peaceful():
		var wing := EnemyAirWing.new()
		wing.name = "EnemyAir"
		add_child(wing)
		add_child(AirDefense.for_side(battle, wing.live))      # Stinger teams, Vulcans and Bradleys
		wing.on_spawn = func(h: Helicopter) -> void:
			audio.add_remote_aircraft(h)
			var keys: Array = h.def.sounds.get("rocket", [])
			h.rockets.fired.connect(func(at: Vector3) -> void:
				if not keys.is_empty():
					audio.play_at(keys[randi() % keys.size()], at, 0.0, randf_range(0.95, 1.05), false))
		# enemy Hueys fly fighters in to take captured positions back (free flight and the
		# campaign; a mission's positions stay taken)
		wing.troop_lifts = not MissionDirector.active()
		if wing.troop_lifts:
			battle.can_retake = true
		wing.setup(battle, heli, controls, ground_height)
		var air_hud := EnemyAirHud.new()
		air_hud.wing = wing
		air_hud.camera = cam
		air_hud.heli = heli
		layer.add_child(air_hud)
		layer.move_child(air_hud, 0)
	var scope := RadarScope.new()             # what points a radar at us, and from where
	scope.heli = heli
	scope.controls = controls
	layer.add_child(scope)
	layer.move_child(scope, 0)
	var dmg_hud := DamageHud.new()
	dmg_hud.heli = heli
	layer.add_child(dmg_hud)
	layer.move_child(dmg_hud, 0)              # under the buttons
	heli.damage_event.connect(func(e: Dictionary) -> void:
		if e["type"] == "passenger_hit":
			battle.hit_passenger())     # one of the troops riding in the cabin (co-op: the host's game)
	if rides_with == 0:
		controls.show_message("MENU > ENGINE and FLAPS half, then POWER up and tilt back at the speed it says" if heli.def.plane
			else "Tap ENGINE, wait for the rotor, then raise the collective", 6.0)
	if in_shop != "":
		controls.show_message("%s STILL IN THE WORKSHOP: TODAY YOU FLY THE %s" % [in_shop.to_upper(), heli.def.display_name.to_upper()], 6.0)
	if GameSettings.show_fps:
		var fps := FpsCounter.new()
		layer.add_child(fps)

	# replay: records the last minute of flight; REPLAY plays it back from outside
	var replay := ReplayDirector.new()
	add_child(replay)
	replay.setup(self, heli, controls, layer)

	# missions: objectives, the beacon, the debrief (free flight: just the pause button)
	var director := MissionDirector.new()
	director.name = "Mission"
	director.replay = replay
	add_child(director)
	director.setup(heli, battle, controls, layer)
	if not marine and rides_with == 0:
		_own_crew(heli, battle, controls, layer, audio, director)
	if director.recon:
		sight_controls.fire_support = director.recon.fire
	if campaign:
		var cd := CampaignDirector.new()
		cd.name = "Campaign"
		add_child(cd)
		cd.setup(heli, battle, controls)

	# AI wingmen: friendly helicopters flying with us (free flight and the campaign, not in
	# missions or co-op); MENU > WINGMEN gives them their orders
	GameSettings.ensure_loaded()
	var marine_wing: Wingmen = null
	if marine:
		# MARINE: one escort gunship, which the radio can call onto targets
		marine_wing = Wingmen.new()
		marine_wing.name = "Wingmen"
		var gs := "ah6" if AircraftDef.by_id("ah6").available() else "uh1b"
		marine_wing.fleet_override = [[gs, "gunship", "VIPER 2"]]
		add_child(marine_wing)
		marine_wing.setup(battle, heli, controls, bullets, air_defense, audio, 1)
		controls.hidden_buttons["wingmen"] = true
	elif not coop and not MissionDirector.active() and GameSettings.wingmen > 0:
		var wingmen_node := Wingmen.new()
		wingmen_node.name = "Wingmen"
		add_child(wingmen_node)
		wingmen_node.csar = get_node_or_null("CSAR")
		wingmen_node.setup(battle, heli, controls, bullets, air_defense, audio, GameSettings.wingmen)
	else:
		controls.hidden_buttons["wingmen"] = true

	# shot down and alive: bail out and evade on foot until a rescue comes (not co-op or training)
	if marine:
		var md := MarineDirector.new()
		md.name = "Marine"
		add_child(md)
		md.obstacle_index = obstacle_index
		var mrc := get_node_or_null("RadioCalls") as RadioCalls
		md.setup(heli, battle, controls, layer, cam, marine_wing, audio, night, mrc.hud if mrc else null)
	elif not coop and not MissionDirector.training():
		if not MissionDirector.active() and not campaign:
			_free_flight_marine(heli, battle, controls, layer, cam, audio, night, not defense)
			if defense:
				_defense(heli, battle, controls, layer, audio, air_defense, replay, director)
			elif MapLayout.peaceful():
				# the Cold War vehicles in a line at the airfield: MENU > CREW > VEHICLE DRILL
				var drill := VehicleDrill.new()
				drill.name = "VehicleDrill"
				add_child(drill)
				drill.setup(battle, controls)
				# guns, ammunition and fuel to carry on the hook: MENU > CREW > SLING LOAD
				var sling := SlingOps.new()
				sling.name = "SlingOps"
				add_child(sling)
				sling.setup(heli, battle, controls, drill, audio, obstacle_index.near)
				replay.sling = sling
				# the C-130's hold: MENU > CREW > CARGO
				var cargo := CargoOps.new()
				cargo.name = "CargoOps"
				add_child(cargo)
				cargo.setup(heli, battle, controls, drill, audio, obstacle_index.near)
				replay.cargo = cargo
				# an AI Hercules brings more: MENU > CREW > CALL C-130
				var airlift := Airlift.new()
				airlift.name = "Airlift"
				add_child(airlift)
				airlift.setup(heli, battle, controls, drill, audio, cargo)
				# and behind the border the other side's Mi-6s: MENU > CREW > WATCH THE MI-6
				var lift := SovietLift.new()
				lift.name = "SovietLift"
				add_child(lift)
				lift.setup(heli, battle, controls, audio)
				# both sides' attack aircraft practise on the hulks: MENU > CREW > SOVIET / NATO AIR STRIKE
				var strike := AirStrike.new()
				strike.name = "AirStrike"
				add_child(strike)
				strike.setup_practice(heli, battle, controls, audio, drill)
				var nato := AirStrike.new()
				nato.name = "NatoStrike"
				add_child(nato)
				nato.setup_practice(heli, battle, controls, audio, drill, SoldierBrain.FRIENDLY)
				# three Shilkas that fire blanks: MENU > CREW > RADAR PRACTICE
				var radars := RadarPractice.new()
				radars.name = "RadarPractice"
				add_child(radars)
				radars.setup(heli, battle, controls)
				strike.other = nato
				nato.other = strike
			if not defense:
				_practice(heli, battle, controls, layer, audio)
			if TankDirector.available() and not MapLayout.peaceful():
				# FREE FLIGHT: MENU > CREW > DRIVE THE ABRAMS, parked at the base
				var td := TankDirector.new()
				td.name = "Tank"
				add_child(td)
				td.setup(heli, battle, controls, layer, cam, audio)
				controls.hidden_buttons.erase("tank")
		if rides_with == 0:
			# paratroopers out of the player's own C-130
			var para := ParaDrop.new()
			para.name = "ParaDrop"
			add_child(para)
			para.setup(heli, battle, controls, audio, battle.local_squad(), get_node_or_null("CargoOps") as CargoOps, obstacle_index.near)
		var evade := EvadeDirector.new()
		evade.name = "Evade"
		add_child(evade)
		evade.obstacle_index = obstacle_index
		var rc := get_node_or_null("RadioCalls") as RadioCalls
		evade.setup(heli, battle, controls, layer, cam, night, audio, rc.hud if rc else null)
		var seats := Ejection.new()
		seats.name = "Ejection"
		add_child(seats)
		seats.setup(heli, battle, controls, evade, layer, cam, audio)

	# co-op: the other players' aircraft, and the battle shared between everyone
	if coop:
		var net := CoopWorld.new()
		net.name = "Coop"
		add_child(net)
		net.make_pilot = func() -> void:
			heli.guns.crew = CrewGunners.for_battle(battle)
			_full_cockpit(heli, cam, controls, layer)
			fob.process_mode = Node.PROCESS_MODE_INHERIT
			_own_crew(heli, battle, controls, layer, audio, director)
		net.setup(self, heli, battle, bullets, air_defense, audio, controls)


## The player's own aircraft, and only that, gets its full cockpit.
func _full_cockpit(heli: Helicopter, cam: HeliCamera, controls: TouchControls, layer: CanvasLayer) -> void:
	var pit := FullPit.new()
	pit.name = "FullPit"
	add_child(pit)
	pit.setup(heli, cam, controls, night, layer)


## The player's own crew: names, voices, experience, and they can be lost for good.
func _own_crew(heli: Helicopter, battle: Battlefield, controls: TouchControls, layer: CanvasLayer, audio: GameAudio,
		mission: MissionDirector) -> void:
	var my_crew := CrewDirector.new()
	my_crew.name = "MyCrew"
	my_crew.mission = mission
	my_crew.counts = not MissionDirector.training()
	my_crew.pause_in_panel = not NetSession.session().active
	add_child(my_crew)
	my_crew.setup(heli, battle, controls, layer, audio)


## DEFENSE: the director with its map and HUD, and what the free flight has for carrying things.
func _defense(heli: Helicopter, battle: Battlefield, controls: TouchControls, layer: CanvasLayer, audio: GameAudio,
		air_defense: AirDefense, replay: ReplayDirector, mission: MissionDirector) -> void:
	var dd := DefenseDirector.new()
	dd.name = "Defense"
	add_child(dd)
	dd.setup(heli, battle, controls, layer, audio, air_defense)
	var sling := SlingOps.new()
	sling.name = "SlingOps"
	add_child(sling)
	sling.setup(heli, battle, controls, null, audio, obstacle_index.near)
	replay.sling = sling
	var cargo := CargoOps.new()
	cargo.name = "CargoOps"
	add_child(cargo)
	cargo.setup(heli, battle, controls, null, audio, obstacle_index.near)
	replay.cargo = cargo
	var airlift := Airlift.new()
	airlift.name = "Airlift"
	add_child(airlift)
	airlift.setup(heli, battle, controls, null, audio, cargo)
	controls.hidden_buttons["airlift"] = true      # ordered on the map here
	dd.attach(sling, cargo, airlift)
	var hud := DefenseHud.new()
	hud.name = "DefenseHud"
	hud.director = dd
	hud.heli = heli
	hud.controls = controls
	layer.add_child(hud)
	layer.move_child(hud, 0)
	dd.over.connect(func(won: bool) -> void:
		var end := DefenseEnd.new()
		end.director = dd
		end.won = won
		layer.add_child(end)
		end.again.connect(mission._retry)
		end.to_menu.connect(mission._to_menu)
		controls.menu_open = false
		get_tree().paused = true)
	dd.open_map.call_deferred()


## FREE FLIGHT: what the player picked to practise against (PracticePanel), now and from MENU > GAME > PRACTICE ENEMIES.
func _practice(heli: Helicopter, battle: Battlefield, controls: TouchControls, layer: CanvasLayer, audio: GameAudio) -> void:
	var practice := PracticeDirector.new()
	practice.name = "Practice"
	add_child(practice)
	var rc := get_node_or_null("RadioCalls") as RadioCalls
	practice.setup(heli, battle, controls, layer, audio, get_node_or_null("Marine") as MarineDirector, rc.hud if rc else null)
	practice.settle = settle_map
	if not GameSettings.practice.is_empty():
		practice.start.call_deferred(GameSettings.practice)


## FREE FLIGHT: MENU > CREW > PLAY AS MARINE hands the aircraft to an AI crew and puts the
## player in the back as a Marine (MarineDirector asleep until then); the radio's TAKE THE
## CONTROLS hands it back. GET OUT ON FOOT (any aircraft, Defense mode too) leaves it parked and puts
## him on the ground beside it, where he can take a vehicle (VehicleRide).
func _free_flight_marine(heli: Helicopter, battle: Battlefield, controls: TouchControls, layer: CanvasLayer,
		heli_cam: Camera3D, game_audio: GameAudio, night_world: NightWorld, with_crew: bool) -> void:
	var md := MarineDirector.new()
	md.name = "Marine"
	md.free_flight = true
	add_child(md)
	md.obstacle_index = obstacle_index
	var rc := get_node_or_null("RadioCalls") as RadioCalls
	md.setup(heli, battle, controls, layer, heli_cam, get_node_or_null("Wingmen") as Wingmen, game_audio, night_world, rc.hud if rc else null)
	var show := func() -> void:
		if heli.def.seats.is_empty() or heli.def.plane or not with_crew:
			controls.hidden_buttons["marine"] = true
		else:
			controls.hidden_buttons.erase("marine")
	show.call()
	controls.hidden_buttons.erase("walk")
	if with_crew:
		controls.hidden_buttons.erase("jump")
	heli.aircraft_changed.connect(show)
	controls.action.connect(func(id: String) -> void:
		if id not in ["marine", "walk", "jump"] or md.active:
			return
		var why := md.resume() if id == "marine" else (md.walk() if id == "walk" else md.jump_from_walk())
		if why != "":
			controls.show_message(why, 2.5))


## Load everything the current camera wants now (screenshots, tests, after jumping somewhere).
func settle_map(at: Variant = null) -> void:
	streamer.settle(at)


## What the helicopter (and its rounds) stand on: the ground, flat roofs, or the river's surface.
func ground_height(p: Vector3) -> float:
	var h := maxf(terrain.height(p.x, p.z), Terrain.WATER_LEVEL)
	return maxf(h, settlements.roof_height(p.x, p.z))


## Solid ground: the river bed under the water, and flat roofs.
func solid_height(p: Vector3) -> float:
	return maxf(terrain.height(p.x, p.z), settlements.roof_height(p.x, p.z))


## What a flight model can crash into besides the terrain: the river (it can ditch), buildings,
## walls and trees.
func wire_crash_world(fm: HeliFlightModel) -> void:
	fm.bed_height = solid_height
	fm.water_level = Terrain.WATER_LEVEL
	fm.obstacles = obstacle_index.near


func _environment() -> Environment:
	var env := Environment.new()
	var sky := Sky.new()
	var mat := ProceduralSkyMaterial.new()
	mat.sky_top_color = Color(0.25, 0.45, 0.78)
	mat.sky_horizon_color = Color(0.70, 0.76, 0.82)
	mat.sky_curve = 0.12
	# below the horizon (past the far plane) the sky fades into the haze, no grey band
	mat.ground_horizon_color = Color(0.70, 0.76, 0.82)
	mat.ground_bottom_color = Color(0.66, 0.71, 0.76)
	mat.sun_angle_max = 25.0
	mat.sun_curve = 0.1
	# drifting fair-weather cumulus painted on the sky dome
	var clouds := NoiseTexture2D.new()
	clouds.width = 1024
	clouds.height = 512
	clouds.seamless = true
	var cn := FastNoiseLite.new()
	cn.seed = 9
	cn.frequency = 0.006
	cn.fractal_octaves = 5
	cn.fractal_gain = 0.55
	clouds.noise = cn
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.52, 0.7, 1.0])
	ramp.colors = PackedColorArray([Color(1, 1, 1, 0), Color(1, 1, 1, 0), Color(0.97, 0.97, 1.0, 0.85), Color(1, 1, 1, 1)])
	clouds.color_ramp = ramp
	mat.sky_cover = clouds
	mat.sky_cover_modulate = Color(1, 1, 1, 0.9)
	sky.sky_material = mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_color = Color(0.78, 0.74, 0.66)
	env.ambient_light_sky_contribution = 0.55
	env.ambient_light_energy = 0.95
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.05
	# haze that thickens with distance and lies in the valleys
	env.fog_enabled = true
	env.fog_light_color = Color(0.68, 0.74, 0.82)
	env.fog_sun_scatter = 0.25
	env.fog_density = 0.00017
	env.fog_aerial_perspective = 0.18
	env.fog_sky_affect = 0.15
	env.fog_height = -20.0
	env.fog_height_density = 0.004
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.name = "Sun"
	sun.add_to_group("sun")                       # SunGlint looks for it
	sun.rotation_degrees = Vector3(-38, -150, 0)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.15
	sun.shadow_enabled = true
	sun.shadow_normal_bias = 4.0                  # less draws stripes on glare shields and noses
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	sun.directional_shadow_max_distance = 220.0
	add_child(sun)
	return env


## The main helipad at the origin (the aid station).
func _helipad() -> void:
	var pad := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 12.0
	cm.bottom_radius = 12.0
	cm.height = 0.04
	pad.mesh = cm
	var pm2 := StandardMaterial3D.new()
	pm2.albedo_color = Color(0.2, 0.2, 0.22)
	pad.material_override = pm2
	pad.position.y = 0.02
	add_child(pad)
	var white := StandardMaterial3D.new()
	white.albedo_color = Color(0.9, 0.9, 0.9)
	for b in [Vector3(-2.5, 0, 0), Vector3(2.5, 0, 0)]:
		_box(b + Vector3(0, 0.04, 0), Vector3(1.0, 0.02, 8.0), white)
	_box(Vector3(0, 0.04, 0), Vector3(4.0, 0.02, 1.0), white)


func _box(at: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = at
	add_child(mi)


## The player's reconnaissance pictures are safe: what they show, and what comes of it.
func _photos_home(at: Vector3, seen: Array, controls: TouchControls) -> void:
	var defense := get_node_or_null("Defense") as DefenseDirector
	if defense and not seen.is_empty():
		defense.player_photos(at)
		return
	var count := {}
	for v: VehicleBrain in seen:
		var n := v.display_name()
		count[n] = int(count.get(n, 0)) + 1
	var parts := PackedStringArray()
	for n: String in count:
		parts.append("%d %s" % [count[n], n])
	controls.show_message("PHOTOS: " + (", ".join(parts) if not parts.is_empty() else "NOTHING THERE"), 4.0)
	var found := get_tree().root.find_children("*", "ReconDirector", true, false)
	if not found.is_empty():
		(found[0] as ReconDirector).photographed(seen)
