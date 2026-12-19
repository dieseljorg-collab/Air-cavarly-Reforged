class_name EvadeDirector
extends Node3D
## Shot down and alive: survive on foot until the rescue comes.
##
## When the aircraft crashes, how hard it hit decides whether the pilot lived (and whether he is
## hurt), with the same odds as the troops in the back (Battlefield.crash_severity). Once the
## wreck lies still, the crash panel offers BAIL OUT next to OK, RESTART. Bailing out puts the
## pilot (PilotBrain) on the ground by the cockpit door with a carbine, and the camera over his
## shoulder (EvadeCamera, EvadeControls):
##   - an enemy search party comes for the wreck from the nearest enemy position, then fans out
##     looking for him; a second, smaller one follows later. Shooting, running and standing in
##     the open give him away; crouched still in the bushes, or at night, they walk past.
##   - a rescue helicopter (JOLLY 1-1, a UH-60 flown by WingmanPilot) launches from the base after
##     a minute and a half or so. Close in, it asks for smoke: SMOKE marks the pickup spot. It won't land
##     with the enemy right by the pickup point: it holds off for a while ("LZ HOT"), then comes
##     in anyway. Reach the open door and you're aboard; it flies you home.
## The view is first person (EvadeCamera); VIEW switches to over the shoulder.
##   - the squad that got out of the wreck follows him, and boards the rescue too if close.
## The end: RESCUED, CAPTURED (down and the enemy reach him) or KILLED IN ACTION, on the crash
## panel; OK starts a new aircraft at the base. Not in co-op or training.

signal ended(result: String)

const BAIL_STILL := 1.0                     # s the wreck must lie still before anyone gets out
const LAUNCH_AFTER := Vector2(70.0, 110.0)  # s from bailing out to the rescue launching
const CRUISE_AGL := 70.0
const SMOKE_CALL := 1300.0                  # m: the rescue asks for smoke
const SMOKE_USE := 160.0                    # m: smoke this close to the pilot marks the pickup
const COMMIT := 650.0                       # m out it decides where to land
const HOT_RADIUS := 110.0                   # an enemy fighter this close to the LZ makes it hot
const HOT_WAIT := 45.0                      # s it holds off before coming in anyway
const BOARD_RADIUS := 9.0
const CARRY_RADIUS := 70.0                  # a pilot down this close: the crew fetch him
const SQUAD_RADIUS := 140.0                 # squad survivors this close board too
const SEARCH_GAP := 3.5
const SECOND_WAVE := Vector2(75.0, 110.0)
const INBOUND_SPEED := 0.75                 # of top speed: low and careful into enemy ground
const RESCUE_CALLSIGN := "JOLLY 1-1"
const SMOKES := 2

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var layer: CanvasLayer
var heli_cam: Camera3D
var night: NightWorld
var audio: GameAudio
var obstacle_index: ObstacleIndex
var ground: Callable

var active := false
var result := ""                            # "", "rescued", "captured", "kia"
var pilot: PilotBrain
var cam: EvadeCamera
var ui: EvadeControls
var hunters: Array[SoldierBrain] = []
var smokes_left := SMOKES
var smoke_at := Vector3.INF
var smoke_t := -1e9
## The rescue: "wait" (not launched), "inbound", "orbit" (LZ hot), "land", "ground", "outbound", "home"
var rescue_state := "wait"
var rescue: Helicopter
var rescue_pilot := WingmanPilot.new()
var lz := Vector3.INF
var launch_t := 0.0
var time := 0.0
var rescued_squad := 0

# the crash
var _rolled := false
var pilot_alive := true
var pilot_hurt := false
var _still_t := 0.0
var _state_t := 0.0
var _search_t := 0.0
var _second_t := INF
var _said := {}
var _orbit_a := 0.0
var _hidden_ui: Array[CanvasItem] = []
var _rng := RandomNumberGenerator.new()
var _carry_t := 0.0
var _contact_t := 0.0                       # when the enemy last knew where he was


func setup(h: Helicopter, b: Battlefield, c: TouchControls, p_layer: CanvasLayer, p_cam: Camera3D,
		p_night: NightWorld = null, p_audio: GameAudio = null, hud: RadioMarkHud = null) -> void:
	heli = h
	battle = b
	controls = c
	layer = p_layer
	heli_cam = p_cam
	night = p_night
	audio = p_audio
	ground = heli.fm.ground_height
	_rng.randomize()
	controls.action.connect(_on_action)
	if hud:
		hud.sources.append(hud_marks)


func _on_action(id: String) -> void:
	match id:
		"crash_bail":
			bail_out()
		"crash_ok", "reset":
			finish_and_clean()
		"evade_smoke":
			pop_smoke()


func _physics_process(dt: float) -> void:
	if heli == null or get_tree().paused:
		return
	step(dt)


## One step (tests call this directly).
func step(dt: float) -> void:
	time += dt
	if not active:
		_watch_crash(dt)
		if rescue and is_instance_valid(rescue):
			_fly_rescue(dt)       # after the end: still flying home
		return
	_update_pilot(dt)
	_update_search(dt)
	_fly_rescue(dt)
	_check_end()


# --- the crash -----------------------------------------------------------------------------------
func _watch_crash(dt: float) -> void:
	var fm := heli.fm
	if not fm.crashed:
		if _rolled and result == "":
			_rolled = false
		_still_t = 0.0
		return
	if result != "":
		return
	if not _rolled:
		_rolled = true
		var hit := Battlefield.crash_severity(fm.worst_impact, fm.ditched, fm.main_rotor_struck)
		var roll := _rng.randf()
		pilot_alive = roll >= hit.x
		pilot_hurt = pilot_alive and roll < hit.x + hit.y
	if controls.crash_dialog.is_empty():
		return
	if not pilot_alive:
		if not str(controls.crash_dialog.get("title", "")).contains("PILOT"):
			var dk := controls.crash_dialog.duplicate()
			dk["title"] = "CRASHED: PILOT KILLED"
			controls.crash_dialog = dk
		return
	if fm.vel.length() < 0.7 and fm.ang_vel.length() < 0.3:
		_still_t += dt
	else:
		_still_t = 0.0
	if _still_t >= BAIL_STILL and not controls.crash_dialog.get("bail", false):
		var d := controls.crash_dialog.duplicate()
		d["bail"] = true
		controls.crash_dialog = d


## BAIL OUT: out of the wreck, on foot.
func bail_out() -> void:
	if active or not heli.fm.crashed or not pilot_alive:
		return
	active = true
	result = ""
	time = 0.0
	_state_t = 0.0
	smokes_left = SMOKES
	smoke_at = Vector3.INF
	rescued_squad = 0
	_contact_t = 0.0
	controls.crash_dialog = {}
	controls.menu_open = false
	controls.on_foot = true
	if battle._label:
		battle._label.visible = false        # the squad/enemy summary would sit under ours
	var x := heli.global_transform
	var side := x.basis.x
	side.y = 0.0
	side = side.normalized() if side.length() > 0.1 else Vector3.RIGHT
	var fwd := -x.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	# the pilot's door (right seat), a few steps clear of the wreck
	var at := battle._dry_spot(Vector3(x.origin.x, 0.0, x.origin.z) + side * 3.6 + fwd * 1.5)
	pilot = PilotBrain.new(battle.soldiers.size(), at)
	pilot.facing = atan2(-side.x, -side.z)
	pilot.view_yaw = pilot.facing
	if pilot_hurt:
		pilot.health = pilot.max_health() * 0.45
	battle.squad_of[pilot.id] = -99         # nobody's squad: PICK UP and orders leave him alone
	battle.group_of[pilot.id] = "Pilot"
	battle._add(pilot)
	_spawn_search(x.origin, 4 + _rng.randi_range(0, 2), "Search")
	_second_t = _rng.randf_range(SECOND_WAVE.x, SECOND_WAVE.y)
	launch_t = _rng.randf_range(LAUNCH_AFTER.x, LAUNCH_AFTER.y)
	rescue_state = "wait"
	# the view: through his eyes (VIEW: over his shoulder); the flight HUD goes
	cam = EvadeCamera.new()
	cam.name = "EvadeCamera"
	cam.controls = controls
	cam.ground = ground
	cam.obstacle_index = obstacle_index
	add_child(cam)
	cam.follow(pilot, battle.nodes.get(pilot.id))
	heli_cam.set_process(false)
	cam.current = true
	ui = EvadeControls.new()
	ui.name = "EvadeControls"
	ui.director = self
	layer.add_child(ui)
	_hidden_ui.clear()
	for n in layer.get_children():
		if n is DamageHud or n is GunControls or n is AtgmSight:
			if (n as CanvasItem).visible:
				_hidden_ui.append(n)
				(n as CanvasItem).visible = false
	var hurt := " YOU ARE HURT." if pilot_hurt else ""
	_say("BAILED OUT.%s EVADE THE ENEMY: STAY LOW, KEEP TO COVER. %s IS COMING" % [hurt, RESCUE_CALLSIGN], 6.0)


## A search party from the nearest enemy position (or the side away from the base).
func _spawn_search(near: Vector3, n: int, tag: String) -> void:
	var from := Vector3.INF
	var best := 2600.0
	for i in battle.site_count():
		var sp := battle.site_position(i)
		var d := Vector2(sp.x - near.x, sp.z - near.z).length()
		if d < best and not battle.site_taken(i):
			best = d
			from = sp
	var dir: Vector3
	if from != Vector3.INF:
		dir = from - near
	else:
		dir = near - Vector3(MapLayout.FOB.x, 0, MapLayout.FOB.y)
		dir = dir.rotated(Vector3.UP, _rng.randf_range(-0.7, 0.7))
	dir.y = 0.0
	dir = dir.normalized() if dir.length() > 1.0 else Vector3.FORWARD
	var start := near + dir * minf(_rng.randf_range(350.0, 500.0), best if from != Vector3.INF else 1e9)
	start.y = battle.ground_y(start)
	var roles := []
	for i in n:
		roles.append(CsarSite.HUNTER_ROLES[i % CsarSite.HUNTER_ROLES.size()])
	var got := battle.spawn_hunters(near, roles, start, tag)
	hunters.append_array(got)
	if not got.is_empty():
		_say("ENEMY SEARCH PARTY COMING FROM THE %s" % RadioCalls._compass_word(dir), 4.0)


# --- the pilot -----------------------------------------------------------------------------------
func _update_pilot(_dt: float) -> void:
	if pilot.state == SoldierBrain.State.IN_VEHICLE:
		return
	pilot.view_yaw = cam.yaw if cam else pilot.facing
	pilot.view_pitch = cam.pitch if cam else 0.0
	pilot.dark = night != null and night.is_dark()
	pilot.in_vegetation = _in_cover(pilot.pos)
	# tree trunks and walls stop him (the battle's own boxes are only the ones near the fight)
	pilot.blocks.clear()
	if obstacle_index:
		for e: Array in obstacle_index.near(pilot.pos, 6.0):
			if e[1] != "foliage":
				pilot.blocks.append(e[0])
	# the squad from the wreck stays with him
	var sq := battle.local_squad()
	if sq and Vector2(sq.rally.x - pilot.pos.x, sq.rally.z - pilot.pos.z).length() > 18.0 and int(time * 2.0) % 6 == 0:
		sq.rally = CombatMath.push_out(pilot.pos, battle.obstacles, 1.0)
		sq.rally.y = battle.ground_y(sq.rally)
		sq.order = "regroup"
		sq.has_objective = false


## Something to hide in within a few metres: a tree crown or trunk, or a wall/building.
func _in_cover(p: Vector3) -> bool:
	if obstacle_index:
		for e: Array in obstacle_index.near(p, 4.0):
			var box: AABB = e[0]
			if box.grow(2.5).has_point(Vector3(p.x, box.get_center().y, p.z)):
				return true
	for box in battle.obstacles:
		if box.grow(1.2).has_point(Vector3(p.x, box.position.y + 0.3, p.z)):
			return true
	return false


func pop_smoke() -> void:
	if not active or pilot == null or not pilot.alive() or smokes_left <= 0:
		return
	if pilot.state == SoldierBrain.State.IN_VEHICLE:
		return
	smokes_left -= 1
	smoke_at = pilot.pos + Basis(Vector3.UP, pilot.facing) * Vector3(0, 0, -9.0)   # thrown ahead
	smoke_at.y = battle.ground_y(smoke_at)
	smoke_t = time
	SmokeMarker.pop(self, smoke_at, SmokeMarker.VIOLET, 60.0)
	battle.report_contact(SoldierBrain.ENEMY, pilot)    # they can see it too
	if rescue_state in ["inbound", "orbit"]:
		_say("%s: I SEE VIOLET SMOKE" % RESCUE_CALLSIGN, 3.0)
	else:
		_say("SMOKE OUT (%d LEFT)" % smokes_left, 2.0)


# --- the search -----------------------------------------------------------------------------------
func _update_search(dt: float) -> void:
	_second_t -= dt
	if _second_t <= 0.0:
		_second_t = INF
		_spawn_search(pilot.pos, 3, "Tracker")
	_search_t -= dt
	if _search_t > 0.0:
		return
	_search_t = SEARCH_GAP
	var known: Dictionary = battle.contacts(SoldierBrain.ENEMY)
	var seen: Variant = known.get(pilot.id)
	if seen != null:
		_contact_t = time
	# the longer since they last had him, the wider (and vaguer) the sweep
	var spread := clampf(60.0 + (time - _contact_t) * 1.1, 60.0, 260.0)
	for h: SoldierBrain in hunters:
		if not h.fighting() or h.state != SoldierBrain.State.GUARD:
			continue
		var p: Vector3
		var speed := SoldierBrain.WALK
		if seen != null:
			p = (seen as Vector3) + Vector3(_rng.randf_range(-12, 12), 0, _rng.randf_range(-12, 12))
			speed = SoldierBrain.SPRINT
		elif not h._has_goal:
			# sweep the ground round where he must be, by the tracks; not right on him
			var a := _rng.randf() * TAU
			var r := _rng.randf_range(spread * 0.35, spread)
			p = pilot.pos + Vector3(cos(a), 0, sin(a)) * r
		else:
			continue
		p = CombatMath.push_out(p, battle.obstacles, 0.8)
		p.y = battle.ground_y(p)
		h.guard_post = p
		h._go(p, speed)


# --- the rescue -----------------------------------------------------------------------------------
func _launch() -> void:
	var def := AircraftDef.by_id("uh60")
	if not def.available():
		def = AircraftDef.by_id(AircraftDef.DEFAULT)
	var home := Vector3(MapLayout.FOB.x - 45.0, 0.0, MapLayout.FOB.y + 35.0)
	home.y = float(ground.call(home)) + 25.0
	rescue = Helicopter.new()
	rescue.remote = true
	rescue.def = def
	rescue.spawn = home
	rescue.name = "Rescue"
	get_parent().add_child(rescue)
	rescue.fm.ground_height = ground
	rescue_pilot = WingmanPilot.new()
	rescue_pilot.configure(def.flight)
	var to := pilot.pos - home
	rescue_pilot.reset(home, atan2(-to.x, -to.z))
	rescue_pilot.on_ground = false
	rescue_pilot.engine_on = true
	rescue_pilot.rpm = 1.0
	var tag := Label3D.new()
	tag.name = "Callsign"
	tag.text = RESCUE_CALLSIGN
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.fixed_size = true
	tag.pixel_size = 0.0011
	tag.font_size = 26
	tag.outline_size = 8
	tag.no_depth_test = true
	tag.modulate = Color(0.55, 1.0, 0.6)
	tag.position = Vector3(0, 5.0, 0)
	rescue.add_child(tag)
	if audio:
		audio.add_remote_aircraft(rescue)
	_apply_rescue()
	var d := Vector2(to.x, to.z).length()
	_say("%s: AIRBORNE FROM THE BASE, %.1f KM OUT. STAY HIDDEN" % [RESCUE_CALLSIGN, d / 1000.0], 5.0)


func _set_rescue(s: String) -> void:
	rescue_state = s
	_state_t = 0.0


func _fly_rescue(dt: float) -> void:
	_state_t += dt
	if rescue_state == "wait":
		if active and time >= launch_t:
			_launch()
			_set_rescue("inbound")
		return
	if rescue == null or not is_instance_valid(rescue):
		return
	var p := rescue_pilot
	var here := pilot.pos if pilot else p.pos
	var flat := Vector2(here.x - p.pos.x, here.z - p.pos.z)
	match rescue_state:
		"inbound":
			var want := Vector3(flat.x, 0.0, flat.y).normalized() * p.max_speed * INBOUND_SPEED
			var gy := float(ground.call(p.pos))
			want.y = clampf((gy + CRUISE_AGL - p.pos.y) * 0.4, -p.sink, p.climb)
			p.steer(dt, want, ground, Vector3.ZERO, 40.0)
			if flat.length() < SMOKE_CALL:
				_say_once("smoke", "%s: %d SECONDS OUT. POP SMOKE WHEN YOU HEAR US" % [RESCUE_CALLSIGN, int(round(flat.length() / (p.max_speed * INBOUND_SPEED) / 10.0)) * 10], 5.0)
			if flat.length() < COMMIT:
				_pick_lz()
				if _lz_hot():
					_say_once("hot", "%s: LZ IS HOT, HOLDING OFF. GET AWAY FROM THEM" % RESCUE_CALLSIGN, 5.0)
					_orbit_a = atan2(p.pos.z - lz.z, p.pos.x - lz.x)
					_set_rescue("orbit")
				else:
					_say_once("in", "%s: COMING IN, BE READY TO RUN FOR THE DOOR" % RESCUE_CALLSIGN, 4.0)
					_set_rescue("land")
		"orbit":
			_orbit_a += dt * 0.09
			var c := Vector3(lz.x, 0.0, lz.z) + Vector3(cos(_orbit_a), 0.0, sin(_orbit_a)) * 550.0
			var to := c - p.pos
			var want := Vector3(to.x, 0.0, to.z).limit_length(p.max_speed * 0.55)
			var gy := float(ground.call(p.pos))
			want.y = clampf((gy + CRUISE_AGL - p.pos.y) * 0.4, -p.sink, p.climb)
			p.steer(dt, want, ground, Vector3.ZERO, 40.0)
			if int(_state_t / 5.0) != int((_state_t - dt) / 5.0):
				_pick_lz()
				if not _lz_hot() or _state_t > HOT_WAIT:
					_say("%s: %s" % [RESCUE_CALLSIGN, "LZ LOOKS CLEAR, COMING IN" if not _lz_hot() else "COMING IN HOT, RUN FOR IT"], 4.0)
					_set_rescue("land")
		"land":
			if p.land(dt, lz, ground, 35.0):
				rescue.set_cabin_doors(true)
				_say("%s: ON THE GROUND. GET TO THE DOOR!" % RESCUE_CALLSIGN, 4.0)
				_set_rescue("ground")
		"ground":
			p.park(dt, ground, true)
			_board_check(dt)
		"outbound":
			var home := Vector3(MapLayout.FOB.x - 45.0, 0.0, MapLayout.FOB.y + 35.0)
			home.y = float(ground.call(home))
			if _state_t < 7.0:
				# up and away first, nose for home
				var dir := Vector3(home.x - p.pos.x, 0.0, home.z - p.pos.z).normalized()
				p.steer(dt, dir * p.max_speed * 0.5 + Vector3(0, p.climb, 0), ground, dir, 30.0)
			elif p.land(dt, home, ground, CRUISE_AGL):
				rescue.set_cabin_doors(true)
				_set_rescue("home")
				_say("%s: HOME. WELCOME BACK" % RESCUE_CALLSIGN, 4.0)
		"home":
			p.park(dt, ground, _state_t < 20.0)
	_apply_rescue()


func _apply_rescue() -> void:
	var fm := rescue.fm
	var p := rescue_pilot
	fm.pos = p.pos
	fm.basis = p.basis()
	fm.vel = p.vel
	fm.rpm = p.rpm
	fm.engine_on = p.engine_on
	fm.on_ground = p.on_ground
	fm.collective = p.collective
	fm.cyclic = p.cyclic
	fm.pedals = p.pedals
	rescue.global_transform = Transform3D(fm.basis, fm.pos)


## Where to put down: the smoke if he threw it near himself, else by him; open, dry ground.
func _pick_lz() -> void:
	var at := pilot.pos
	if smoke_at != Vector3.INF and time - smoke_t < 150.0 and smoke_at.distance_to(pilot.pos) < SMOKE_USE:
		at = smoke_at
	# not on top of him: the downwash and the skids; he runs the last bit
	var off := Vector3(at.x - pilot.pos.x, 0.0, at.z - pilot.pos.z)
	if off.length() < 25.0:
		off = off.normalized() if off.length() > 0.5 else Vector3(sin(pilot.facing), 0.0, cos(pilot.facing)) * -1.0
		at = pilot.pos + off * 25.0
	var wreck := heli.global_position
	if Vector2(at.x - wreck.x, at.z - wreck.z).length() < 18.0:
		var away := Vector3(at.x - wreck.x, 0, at.z - wreck.z)
		away = away.normalized() if away.length() > 0.5 else Vector3.RIGHT
		at = Vector3(wreck.x, 0, wreck.z) + away * 20.0
	at = battle._dry_spot(at)
	at = CombatMath.push_out(at, battle.all_obstacles, 9.0)
	at.y = battle.ground_y(at)
	if lz == Vector3.INF or lz.distance_to(at) > 25.0:
		lz = at
		Vegetation.clear_spot(battle, lz, 22.0)


func _lz_hot() -> bool:
	for e: SoldierBrain in battle.enemies_of(SoldierBrain.FRIENDLY):
		if e.fighting() and Vector2(e.pos.x - lz.x, e.pos.z - lz.z).length() < HOT_RADIUS:
			return true
	return false


## On the ground: in through the door (and the squad with him); a pilot down close by is
## fetched by the crew.
func _board_check(dt: float) -> void:
	if pilot == null or pilot.state == SoldierBrain.State.DEAD:
		return
	var d := Vector2(pilot.pos.x - rescue_pilot.pos.x, pilot.pos.z - rescue_pilot.pos.z).length()
	var aboard := d < BOARD_RADIUS and pilot.alive()
	if pilot.state == SoldierBrain.State.WOUNDED and d < CARRY_RADIUS:
		_carry_t += dt
		_say_once("carry", "%s: CREW GOING OUT FOR YOU" % RESCUE_CALLSIGN, 3.0)
		aboard = _carry_t > 4.0 + d / 3.0
	if not aboard:
		return
	pilot.state = SoldierBrain.State.IN_VEHICLE
	pilot.vehicle_seat = -1
	pilot.moving = false
	pilot.concealment = 0.0
	if battle.nodes.has(pilot.id):
		(battle.nodes[pilot.id] as Node3D).visible = false
	for s: SoldierBrain in battle.soldiers:
		if s == pilot or s.team != SoldierBrain.FRIENDLY or s.is_dead() or not s.on_ground():
			continue
		if battle.squad_of.get(s.id, 0) != 0 or s.garrison:
			continue
		if s.pos.distance_to(rescue_pilot.pos) < SQUAD_RADIUS:
			battle.retire(s, battle.barracks + Vector3(-6.0 + 1.6 * rescued_squad, 0, 8.0))
			rescued_squad += 1
	rescue.set_cabin_doors(false)
	_set_rescue("outbound")
	_end("rescued")


# --- the end -------------------------------------------------------------------------------------
func _check_end() -> void:
	if pilot == null or result != "":
		return
	if pilot.is_dead():
		_end("kia")
		return
	if pilot.state == SoldierBrain.State.WOUNDED:
		_say_once("down", "YOU'RE HIT AND DOWN. CRAWL TO COVER, %s IS ON THE WAY" % RESCUE_CALLSIGN, 5.0)
		for e: SoldierBrain in battle.enemies_of(SoldierBrain.FRIENDLY):
			if e.fighting() and e.pos.distance_to(pilot.pos) < 4.0:
				_end("captured")
				return


func _end(r: String) -> void:
	result = r
	active = false
	controls.on_foot = false
	if battle._label:
		battle._label.visible = true
	if ui:
		ui.queue_free()
		ui = null
	battle._count("pilot " + r)
	var squad := " and %d of the squad" % rescued_squad if rescued_squad > 0 else ""
	match r:
		"rescued":
			controls.crash_dialog = {"title": "RESCUED", "text": "%s picked you up%s after %d:%02d on the ground" % [RESCUE_CALLSIGN, squad, int(time) / 60, int(time) % 60], "continue": false, "evade": true}
			if cam:
				cam.follow_aircraft(rescue)
		"captured":
			controls.crash_dialog = {"title": "CAPTURED", "text": "The enemy reached you before the rescue did", "continue": false, "evade": true}
		_:
			controls.crash_dialog = {"title": "KILLED IN ACTION", "text": "You were killed evading the enemy after %d:%02d on the ground" % [int(time) / 60, int(time) % 60], "continue": false, "evade": true}
	ended.emit(r)


## OK, RESTART (or RESET): back to flying, the camera and the HUD as they were.
func finish_and_clean() -> void:
	if pilot == null and rescue == null:
		_rolled = false
		return
	active = false
	controls.on_foot = false
	if battle._label:
		battle._label.visible = true
	if ui:
		ui.queue_free()
		ui = null
	if cam:
		cam.queue_free()
		cam = null
	if heli_cam:
		heli_cam.set_process(true)
		heli_cam.current = true
	for n in _hidden_ui:
		if is_instance_valid(n):
			n.visible = true
	_hidden_ui.clear()
	if pilot:
		if pilot.state != SoldierBrain.State.DEAD:
			# home (or gone): off the map with the others at the barracks
			pilot.state = SoldierBrain.State.IN_VEHICLE
			pilot.concealment = 0.0
		if battle.nodes.has(pilot.id):
			(battle.nodes[pilot.id] as Node3D).visible = false
		pilot = null
	if rescue and is_instance_valid(rescue):
		rescue.queue_free()
	rescue = null
	rescue_state = "wait"
	lz = Vector3.INF
	hunters.clear()
	result = ""
	_rolled = false
	_said.clear()


# --- HUD -----------------------------------------------------------------------------------------
## Marks for RadioMarkHud: the rescue aircraft and where it will land.
func hud_marks() -> Array:
	if not active:
		return []
	var out := []
	if rescue and is_instance_valid(rescue):
		out.append({"at": rescue_pilot.pos, "label": RESCUE_CALLSIGN, "colour": Color(0.55, 1.0, 0.6)})
		if lz != Vector3.INF and rescue_state in ["land", "ground", "orbit"]:
			out.append({"at": lz, "label": "PICKUP", "colour": SmokeMarker.VIOLET})
	return out


## One line about the rescue for the on-foot HUD.
func rescue_line() -> String:
	match rescue_state:
		"wait":
			return "%s: LAUNCHING IN %d S" % [RESCUE_CALLSIGN, maxi(0, int(launch_t - time))]
		"inbound":
			var d := Vector2(pilot.pos.x - rescue_pilot.pos.x, pilot.pos.z - rescue_pilot.pos.z).length()
			return "%s: INBOUND %s, %d S" % [RESCUE_CALLSIGN, RadioMarkHud._dist(d), int(d / maxf(rescue_pilot.max_speed * INBOUND_SPEED, 1.0))]
		"orbit":
			return "%s: HOLDING, LZ HOT" % RESCUE_CALLSIGN
		"land":
			return "%s: LANDING" % RESCUE_CALLSIGN
		"ground":
			var d2 := Vector2(pilot.pos.x - rescue_pilot.pos.x, pilot.pos.z - rescue_pilot.pos.z).length()
			return "%s ON THE GROUND, %d M: RUN!" % [RESCUE_CALLSIGN, int(d2)]
	return RESCUE_CALLSIGN


## Enemies still hunting him that can see him right now.
func seen_by() -> int:
	var n := 0
	for e: SoldierBrain in battle.enemies_of(SoldierBrain.FRIENDLY):
		if e.target == pilot:
			n += 1
	return n


func _say(text: String, seconds: float) -> void:
	battle._say(text, seconds)


func _say_once(key: String, text: String, seconds: float) -> void:
	if _said.has(key):
		return
	_said[key] = true
	_say(text, seconds)
