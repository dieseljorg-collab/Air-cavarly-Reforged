class_name EvadeDirector
extends Node3D
## Shot down and alive: survive on foot until the rescue comes.
##
## When the aircraft crashes, how hard it hit decides whether the pilot lived (and whether he is
## hurt), with the same odds as the troops in the back (Battlefield.crash_severity). Once the
## wreck lies still, the crash panel offers BAIL OUT next to OK, RESTART. Bailing out empties the
## aircraft: exactly the people who were in it are outside afterwards. The pilot (DownedMarine: a
## Marine's controls and kit) is by the cockpit, the co-pilot and the door gunners climb out with
## carbines, the troops in the cabin with their own weapons, and whoever the crash killed is laid
## beside the wreck. They stay round the pilot and fight (squad 0) until they are picked up:
##   - an enemy search party comes for the wreck from the nearest enemy position, then fans out
##     looking for him; a second, smaller one follows later. The more of you got out, the more
##     come. Shooting, running and standing in the open give him away; crouched still in the
##     bushes, or at night, they walk past.
##   - a rescue helicopter (JOLLY 1-1, a UH-60, or a Chinook when there are more people than a
##     UH-60 seats, flown by WingmanPilot) launches from the base after a minute and a half or so.
##     Close in, it asks for smoke: SMOKE marks the pickup spot. It won't land with the enemy right
##     by the pickup point: it holds off for a while ("LZ HOT"), then comes in anyway. On the ground
##     everyone runs for it and carries the wounded in; it lifts when all are aboard.
## The end: RESCUED, CAPTURED (down and the enemy reach him) or KILLED IN ACTION, on the crash
## panel; OK starts a new aircraft at the base, the rescued soldiers back in its cabin. Not in
## co-op or training.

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
const LEAVE_AFTER := 90.0                   # s it waits for the rest once the pilot is aboard
const FAR_OFF := 180.0                      # the pilot this far from the landed rescue: it comes to him
const HOME_RADIUS := 220.0                  # back at the base on his own (in a vehicle, say)
const MEDICS := 4                           # aboard the rescue, for the men who are down
const MAX_SEARCH := 11
const SEARCH_GAP := 3.5
const SECOND_WAVE := Vector2(75.0, 110.0)
const INBOUND_SPEED := 0.75                 # of top speed: low and careful into enemy ground
const RESCUE_CALLSIGN := "JOLLY 1-1"
const SMOKES := 2
const SEAT_NAMES := {"copilot": "Co-pilot", "gunner_l": "Left gunner", "gunner_r": "Right gunner"}
const CREW_SKILL := 0.7                     # airmen, not infantry
const SURRENDER_REACH := 60.0                # m: down with the enemy this near, GIVE UP is a surrender
const CARRIED_BELOW := 0.35                 # share of his health: worse than this he can't walk out

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var layer: CanvasLayer
var heli_cam: Camera3D
var night: NightWorld
var audio: GameAudio
var obstacle_index: ObstacleIndex
var ground: Callable

## A jet's ejection seats, when there is one (World).
var ejection: Ejection

var active := false
var result := ""                            # "", "rescued", "captured", "kia"
var kit: DownedMarine
var pilot: MarineBrain
var cam: MarineCamera
var ui: MarineControls
## The aircraft's crew outside with him: [{seat, name, brain, lost}].
var crew: Array[Dictionary] = []
## Everybody who got out alive besides the pilot, crew and soldiers.
var party: Array[SoldierBrain] = []
## The rescue's medics who are out fetching the wounded.
var medics: Array[SoldierBrain] = []
## While they have him: the march to their command post and the questions.
var captivity: Captivity
var _medics_sent := 0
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
var rescued_crew := 0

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
var _rng := RandomNumberGenerator.new()
var _carry_t := 0.0
var _aboard_t := -1.0                      # s since the pilot got into the rescue
var _call_t := 0.0
var _last_known := Vector3.ZERO             # where they last saw or heard him, or the aircraft come down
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
	kit.step(dt)
	_update_pilot()
	_update_party()
	_update_search(dt)
	_fly_rescue(dt)
	_check_end()


# --- the crash -----------------------------------------------------------------------------------
func _watch_crash(dt: float) -> void:
	var fm := heli.fm
	if ejection and ejection.left():
		return                       # nobody is in it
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
	var x := heli.global_transform
	var side := x.basis.x
	side.y = 0.0
	side = side.normalized() if side.length() > 0.1 else Vector3.RIGHT
	var fwd := -x.basis.z
	fwd.y = 0.0
	fwd = fwd.normalized() if fwd.length() > 0.1 else Vector3.FORWARD
	# the pilot's door, a few steps clear of the wreck
	var s0 := 1.0 if heli.def.cockpit_eye.x >= 0.0 else -1.0
	var at := battle._dry_spot(Vector3(x.origin.x, 0.0, x.origin.z) + side * s0 * (heli.def.cabin_half_width + 2.4) + fwd * 1.5)
	var way := side * s0
	_on_foot(at, atan2(-way.x, -way.z))
	_empty_aircraft()
	_hunted(x.origin)
	_say("BAILED OUT.%s %s. %s IS COMING" % [" YOU ARE HURT." if pilot_hurt else "", with_you_line(), RESCUE_CALLSIGN], 6.0)


## Down by parachute and on his feet at `at` (Ejection).
func eject_landed(at: Vector3, yaw: float, hurt: bool) -> void:
	if active:
		return
	pilot_alive = true
	pilot_hurt = hurt
	_on_foot(at, yaw)
	crew.clear()
	party.clear()
	for c: Array in _early:
		_add_crewman(c[0], c[1], c[2], c[3])
	_early.clear()
	_rally()
	_hunted(at)
	_say("YOU ARE DOWN.%s %s IS COMING" % [" YOU ARE HURT." if hurt else "", RESCUE_CALLSIGN], 6.0)


## The man from the other seat has landed too, before or after the pilot.
func crew_landed(seat: String, at: Vector3, yaw: float, hurt: bool) -> void:
	if active:
		_add_crewman(seat, at, yaw, hurt)
		_rally()
	elif ejection and ejection.busy:
		_early.append([seat, at, yaw, hurt])


var _early: Array[Array] = []


func _add_crewman(seat: String, at: Vector3, yaw: float, hurt: bool) -> void:
	var b := _crewman(seat, battle._dry_spot(at), crew.size())
	b.facing = yaw
	if hurt:
		b.health = b.max_health() * 0.5
	crew.append({"seat": seat, "name": b.callsign, "brain": b, "lost": false})
	party.append(b)


## The pilot on foot, the clocks of the search and the rescue at nought.
func _on_foot(at: Vector3, yaw: float) -> void:
	active = true
	result = ""
	time = 0.0
	_state_t = 0.0
	smokes_left = SMOKES
	smoke_at = Vector3.INF
	rescued_squad = 0
	rescued_crew = 0
	_contact_t = 0.0
	_carry_t = 0.0
	_aboard_t = -1.0
	_medics_sent = 0
	controls.crash_dialog = {}
	controls.menu_open = false
	kit = DownedMarine.new()
	kit.name = "DownedMarine"
	add_child(kit)
	kit.take_over(self, at, yaw)
	pilot = kit.marine
	cam = kit.cam
	ui = kit.ui
	if pilot_hurt:
		pilot.health = pilot.max_health() * 0.45


func _hunted(near: Vector3) -> void:
	_last_known = near
	_spawn_search(near, mini(4 + _rng.randi_range(0, 2) + party.size() / 2, MAX_SEARCH), "Search")
	_second_t = _rng.randf_range(SECOND_WAVE.x, SECOND_WAVE.y)
	launch_t = _rng.randf_range(LAUNCH_AFTER.x, LAUNCH_AFTER.y)
	_set_rescue("wait")


## Nobody stays in the wreck: the crew climb out (or are carried out), then the soldiers, if they
## are not out already. Everyone alive is in `party`.
func _empty_aircraft() -> void:
	crew.clear()
	party.clear()
	var x := heli.global_transform
	var k := 0
	for seat: String in heli.people():
		if seat == "pilot":
			continue
		var place := heli.seat_place(seat)
		var exit := battle.wreck_side(heli, place)
		var b := _crewman(seat, exit, k)
		var z := heli.damage.zone(seat)
		var fit := z.hp / z.max_hp if z else 1.0
		var dead := fit <= 0.0
		if dead:
			b._die()                              # he is carried out and laid beside the wreck
		elif fit <= CARRIED_BELOW:
			b.wound(PilotBrain.DOWN_BLEED)        # pulled clear by the others
		else:
			b.health = b.max_health() * maxf(fit, 0.45)
			b.pos = x * place
			var path: Array[Vector3] = [exit]
			b.start_dismount(path, 0.2 + 0.5 * k)
		crew.append({"seat": seat, "name": b.callsign, "brain": b, "lost": dead})
		k += 1
	heli.set_crew_out(heli.people())
	battle.leave_wreck()
	_rally()


## One of the aircraft's own crew, outside.
func _crewman(seat: String, at: Vector3, k: int) -> SoldierBrain:
	var mine := get_parent().get_node_or_null("MyCrew") as CrewDirector
	var b := SoldierBrain.new(battle.soldiers.size(), SoldierBrain.FRIENDLY, at)
	var who := mine.member(seat) if mine else null
	b.callsign = who.title() if who else String(SEAT_NAMES[seat])
	b.set_role("rifleman")
	b.airman = airman()
	b.skill *= CREW_SKILL
	b.slot = battle.squad_size + k
	battle.squad_of[b.id] = battle.local_squad().id
	battle.group_of[b.id] = "aircrew"
	battle._add(b)
	return b


## They wear their flying suits out here too (Airman's tone).
func airman() -> String:
	return heli.def.ejection.get("tone", "crew_east" if CrewMan.soviet(heli.def.id) else "crew_west")


## Everybody of ours who is out here comes to the pilot.
func _rally() -> void:
	var sq := battle.local_squad()
	for s in battle.soldiers:
		if s != pilot and battle._in_squad(s, sq) and not s.is_dead() and not s.garrison and s.state != SoldierBrain.State.IN_VEHICLE \
				and not party.has(s) and minf(s.pos.distance_to(heli.global_position), s.pos.distance_to(pilot.pos)) < battle.PICKUP_RANGE:
			party.append(s)
	sq.rally = battle._dry_spot(pilot.pos)
	sq.order = "regroup"
	sq.has_objective = false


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
func _update_pilot() -> void:
	if pilot.state != SoldierBrain.State.IN_VEHICLE:
		pilot.in_vegetation = _in_cover(pilot.pos)


## A crewman killed out here is lost to the player's own crew for good.
func _update_party() -> void:
	for c: Dictionary in crew:
		if not c["lost"] and (c["brain"] as SoldierBrain).is_dead():
			c["lost"] = true
			var mine := get_parent().get_node_or_null("MyCrew") as CrewDirector
			if mine:
				mine.killed_on_foot(c["seat"])
			_say("%s IS DEAD" % String(c["name"]).to_upper(), 3.0)


## How many others are alive outside (or already in the rescue).
func out_there() -> int:
	return party.filter(func(s: SoldierBrain) -> bool: return not s.is_dead()).size()


## "WITH YOU: 3 CREW, 8 SOLDIERS (2 DOWN)".
func with_you_line() -> String:
	var c := 0
	var n := 0
	var down := 0
	for s in party:
		if s.is_dead():
			continue
		if _is_crew(s):
			c += 1
		else:
			n += 1
		if s.state == SoldierBrain.State.WOUNDED or s.wounded:
			down += 1
	if c + n == 0:
		return "YOU ARE ALONE"
	var parts := PackedStringArray()
	if c > 0:
		parts.append("%d CREW" % c)
	if n > 0:
		parts.append("%d SOLDIER%s" % [n, "" if n == 1 else "S"])
	return "WITH YOU: %s%s" % [", ".join(parts), " (%d DOWN)" % down if down > 0 else ""]


func _is_crew(s: SoldierBrain) -> bool:
	return battle.group_of.get(s.id, "") == "aircrew"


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
	if pilot.state == SoldierBrain.State.RIDING:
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
		_spawn_search(_last_known, 3, "Tracker")
	_search_t -= dt
	if _search_t > 0.0:
		return
	_search_t = SEARCH_GAP
	var known: Dictionary = battle.contacts(SoldierBrain.ENEMY)
	var seen: Variant = known.get(pilot.id)
	if seen != null:
		_contact_t = time
		_last_known = seen
	# the longer since they last had him, the wider (and vaguer) the sweep
	var spread := clampf(60.0 + (time - _contact_t) * 1.1, 60.0, 380.0)
	for h: SoldierBrain in hunters:
		if not h.fighting() or h.state != SoldierBrain.State.GUARD:
			continue
		var p: Vector3
		var speed := SoldierBrain.WALK
		if seen != null:
			p = (seen as Vector3) + Vector3(_rng.randf_range(-12, 12), 0, _rng.randf_range(-12, 12))
			speed = SoldierBrain.SPRINT
		elif not h._has_goal:
			# sweep the ground round where they last knew of him
			var a := _rng.randf() * TAU
			var r := _rng.randf_range(spread * 0.35, spread)
			p = _last_known + Vector3(cos(a), 0, sin(a)) * r
		else:
			continue
		p = CombatMath.clear_spot(p, battle.obstacles, 0.8)
		p.y = battle.ground_y(p)
		h.guard_post = p
		h._go(p, speed)


# --- the rescue -----------------------------------------------------------------------------------
func _launch() -> void:
	var def := AircraftDef.by_id("uh60")
	var need := out_there() + 1
	for id: String in ["uh60", "ch47"]:
		if AircraftDef.by_id(id).available():
			def = AircraftDef.by_id(id)
			if def.seats.size() >= need:
				break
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
	_say("%s: AIRBORNE FROM THE BASE, %.1f KM OUT, ROOM FOR ALL %d OF YOU" % [RESCUE_CALLSIGN, d / 1000.0, need]
		if need > 1 else "%s: AIRBORNE FROM THE BASE, %.1f KM OUT. STAY HIDDEN" % [RESCUE_CALLSIGN, d / 1000.0], 5.0)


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
				_apply_rescue()
				rescue.set_cabin_doors(true)
				battle.local_squad().heli = rescue       # it is their aircraft now
				_call_t = 0.0
				_set_rescue("ground")
				_call_party()
				_say("%s: ON THE GROUND. GET TO THE DOOR!" % RESCUE_CALLSIGN, 4.0)
		"ground":
			p.park(dt, ground, true)
			_apply_rescue()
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
	var clear := 36.0 if rescue and rescue.def.ramp_exit != Vector3.ZERO else 25.0      # a Chinook is twice as long
	if off.length() < clear:
		off = off.normalized() if off.length() > 0.5 else Vector3(sin(pilot.facing), 0.0, cos(pilot.facing)) * -1.0
		at = pilot.pos + off * clear
	var wreck := heli.global_position
	if Vector2(at.x - wreck.x, at.z - wreck.z).length() < 18.0:
		var away := Vector3(at.x - wreck.x, 0, at.z - wreck.z)
		away = away.normalized() if away.length() > 0.5 else Vector3.RIGHT
		at = Vector3(wreck.x, 0, wreck.z) + away * 20.0
	at = battle._dry_spot(at)
	at = CombatMath.clear_spot(at, battle.all_obstacles, 9.0 if clear < 30.0 else 14.0)
	at.y = battle.ground_y(at)
	if lz == Vector3.INF or lz.distance_to(at) > 25.0:
		lz = at
		Vegetation.clear_spot(battle, lz, 22.0 if clear < 30.0 else 30.0)


func _lz_hot() -> bool:
	for e: SoldierBrain in battle.enemies_of(SoldierBrain.FRIENDLY):
		if e.fighting() and Vector2(e.pos.x - lz.x, e.pos.z - lz.z).length() < HOT_RADIUS:
			return true
	return false


## Everyone outside who can runs for the landed rescue, carrying the wounded.
func _call_party() -> void:
	var who: Array = []
	for s in party:
		if s.state == SoldierBrain.State.IN_VEHICLE and s.vehicle and s.vehicle.pos.distance_to(rescue_pilot.pos) < battle.PICKUP_RANGE:
			s.leave_vehicle(battle.motor_pool._ground_at(s.vehicle.pos + Vector3(2.5, 0, 0)))
		if not s.is_dead() and s.on_ground() and s.state != SoldierBrain.State.BOARD and s.state != SoldierBrain.State.DISMOUNT:
			s.holds_post = false
			who.append(s)
	if pilot.state == SoldierBrain.State.WOUNDED and not pilot.carried_by:
		who.append(pilot)
	if not who.is_empty():
		battle.call_aboard(who)


func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The pilot is at the door (or the tail ramp) of the rescue.
func _at_door() -> bool:
	return _flat(pilot.pos, rescue_pilot.pos) < BOARD_RADIUS or _flat(pilot.pos, battle.door_point(pilot)) < 5.0


## In the back of the rescue, in a free seat.
func _take_aboard(s: SoldierBrain) -> void:
	var sq := battle.local_squad()
	if s.carried_by:
		s.carried_by.carrying = null
	s.set_riding()
	battle.squad_of[s.id] = sq.id
	battle._take_seat(s, sq)


## On the ground: who is in, who is still coming, and up it goes when nobody is missing.
func _board_check(dt: float) -> void:
	if pilot == null or pilot.is_dead():
		return
	_call_t += dt
	if _call_t > 3.0:
		_call_t = 0.0
		_call_party()               # patched up meanwhile, or their carrier was hit
	_send_medics(dt)
	if _aboard_t < 0.0:
		if pilot.state != SoldierBrain.State.RIDING:
			if pilot.alive() and pilot.state != SoldierBrain.State.WOUNDED and _at_door() and kit.ride.leave():
				_take_aboard(pilot)
			elif _flat(pilot.pos, rescue_pilot.pos) > FAR_OFF and _still_coming() == 0:
				# he went somewhere else (drove off, say): it lifts and lands by him
				_call_off()
				lz = Vector3.INF
				_pick_lz()
				_say("%s: COMING TO YOU" % RESCUE_CALLSIGN, 3.0)
				_set_rescue("land")
				return
		if pilot.state != SoldierBrain.State.RIDING:
			return
		_aboard_t = 0.0
		pilot.concealment = 0.0
		if ui:
			ui.visible = false
			ui.set_process_input(false)
		cam.follow_aircraft(rescue)
		if _still_coming() > 0:
			_say("YOU'RE IN. WAITING FOR %d MORE" % _still_coming(), 3.0)
	_aboard_t += dt
	if int(_aboard_t / 10.0) != int((_aboard_t - dt) / 10.0) and _still_coming() > 0:
		_say("%s: WAITING FOR %d MORE" % [RESCUE_CALLSIGN, _still_coming()], 3.0)
	if _still_coming() > 0 and _aboard_t < LEAVE_AFTER:
		return
	if battle.local_squad().climbing > 0.0 and _aboard_t < LEAVE_AFTER + 5.0:
		return                      # the last man is still on his way through the door
	_call_off()
	for m in medics:
		battle.dismiss(m)
	medics.clear()
	for s in party:
		if s.state == SoldierBrain.State.RIDING:
			if _is_crew(s):
				rescued_crew += 1
			else:
				rescued_squad += 1
	rescue.set_cabin_doors(false)
	_set_rescue("outbound")
	_end("rescued")


## Men down with nobody to carry them: the rescue's own medics run out for them, one each. Should
## they be hit too, the man nearest the door is dragged in by the crew.
func _send_medics(dt: float) -> void:
	for m: SoldierBrain in medics.duplicate():
		if m.state == SoldierBrain.State.RIDING:
			battle.dismiss(m)                     # back at his place in the rescue
		if m.is_dead():
			medics.erase(m)
	var lone: Array = (party + [pilot]).filter(func(s: SoldierBrain) -> bool:
		return s.state == SoldierBrain.State.WOUNDED and not s.carried_by and not _is_claimed(s) and _flat(s.pos, rescue_pilot.pos) < CARRY_RADIUS)
	if lone.is_empty() or rescue.cabin_doors_open() < 0.85:
		_carry_t = 0.0
		return
	lone.sort_custom(func(a: SoldierBrain, b: SoldierBrain) -> bool:
		return a == pilot or b != pilot and _flat(a.pos, rescue_pilot.pos) < _flat(b.pos, rescue_pilot.pos))
	if lone[0] == pilot:
		_say_once("carry", "%s: CREW GOING OUT FOR YOU" % RESCUE_CALLSIGN, 3.0)
	while _medics_sent < MEDICS and not lone.is_empty():
		var sq := battle.local_squad()
		var m := SoldierBrain.new(battle.soldiers.size(), SoldierBrain.FRIENDLY, rescue_pilot.pos)
		m.callsign = "%s medic %d" % [RESCUE_CALLSIGN, _medics_sent + 1]
		m.set_role("medic")
		m.slot = _medics_sent
		battle.squad_of[m.id] = sq.id
		battle.group_of[m.id] = "rescue"
		battle._add(m)
		m.pos = battle.door_point(m)
		m.state = SoldierBrain.State.REGROUP
		m.start_board()
		m.carry(lone.pop_front())
		sq.boarding = true
		medics.append(m)
		_medics_sent += 1
	if lone.is_empty() or not medics.is_empty():
		_carry_t = 0.0                            # whoever is left gets the next free pair of hands
		return
	_carry_t += dt
	if _carry_t > 4.0 + _flat(lone[0].pos, rescue_pilot.pos) / 3.0:
		_carry_t = 0.0
		_take_aboard(lone[0])


func _is_claimed(w: SoldierBrain) -> bool:
	return battle.soldiers.any(func(s: SoldierBrain) -> bool: return s.carrying == w)


## Alive, near enough, and not in yet.
func _still_coming() -> int:
	var n := 0
	for s in party:
		if not s.is_dead() and s.state != SoldierBrain.State.RIDING and _flat(s.pos, rescue_pilot.pos) < battle.PICKUP_RANGE:
			if s.state != SoldierBrain.State.WOUNDED or s.carried_by or _is_claimed(s) or _flat(s.pos, rescue_pilot.pos) < CARRY_RADIUS:
				n += 1
	return n


## Whoever has not made it to the door stays and fights on.
func _call_off() -> void:
	battle.local_squad().boarding = false
	for s in party:
		if s.state == SoldierBrain.State.BOARD:
			s.abort_board()


# --- the end -------------------------------------------------------------------------------------
func _check_end() -> void:
	if pilot == null or result != "" or pilot.state == SoldierBrain.State.RIDING:
		return
	if pilot.alive() and pilot.state != SoldierBrain.State.WOUNDED and time > 5.0 \
			and _flat(pilot.pos, Vector3(MapLayout.FOB.x, 0.0, MapLayout.FOB.y)) < HOME_RADIUS \
			and _flat(heli.global_position, Vector3(MapLayout.FOB.x, 0.0, MapLayout.FOB.y)) > HOME_RADIUS * 2.0:
		_end("home")
		return
	if pilot.is_dead():
		_end("kia")
		return
	if pilot.state == SoldierBrain.State.WOUNDED:
		if not _said.has("down"):
			Captivity.make_ready()
		_say_once("down", "YOU'RE HIT AND DOWN. CRAWL TO COVER, %s IS ON THE WAY" % RESCUE_CALLSIGN, 5.0)
		var e := _nearest_enemy(4.0)
		if e:
			_taken(e)


func _nearest_enemy(reach: float) -> SoldierBrain:
	var best: SoldierBrain = null
	for e: SoldierBrain in battle.enemies_of(SoldierBrain.FRIENDLY):
		if e.fighting() and e.state != SoldierBrain.State.IN_VEHICLE and e.pos.distance_to(pilot.pos) < reach:
			reach = e.pos.distance_to(pilot.pos)
			best = e
	return best


## Down with the enemy close by, giving up means they take him.
func give_up() -> void:
	var e := _nearest_enemy(SURRENDER_REACH) if active and pilot and pilot.state == SoldierBrain.State.WOUNDED and Captivity.possible() else null
	if e:
		_taken(e)
	else:
		controls.action.emit("crash_ok")


## They have him. On the Germany map he is taken to their command post and questioned (Captivity); what he gives away
## helps them in the next attack.
func _taken(by: SoldierBrain) -> void:
	_end("captured")
	if not Captivity.possible():
		return
	controls.crash_dialog = {}
	captivity = Captivity.new()
	captivity.name = "Captivity"
	captivity.evade = self
	captivity.captor = by
	captivity.facts = _captive_facts()
	captivity.done.connect(func(_know: Dictionary) -> void:
		captivity = null
		controls.action.emit("crash_ok"))
	var over := CanvasLayer.new()
	over.name = "CaptivityLayer"
	over.layer = 50
	add_child(over)
	captivity.tree_exited.connect(over.queue_free)
	over.add_child(captivity)


func _captive_facts() -> Dictionary:
	var mine := get_parent().get_node_or_null("MyCrew") as CrewDirector
	var dd := get_parent().get_node_or_null("Defense") as DefenseDirector
	var out: Dictionary
	if dd:
		out = dd.captive_facts()
	else:                                    # a mission on the same map: only his ways and landing places matter
		var learning := get_tree().root.find_child("EnemyLearning", true, false) as EnemyLearning
		out = {"truth": {"tank": "A few TOW teams near Hunfeld.", "air": "Stingers at the airfield.", "fly": "Always along the same valley."},
			"lies": {"tank": "A dozen of them, in every wood.", "air": "None. We have only machine guns.", "fly": "Far in the south, along the Rhon hills."},
			"results": func(know: Dictionary) -> Array:
				if know.get("fly", false) and learning:
					learning.betray()
					return ["An ambush waits where you land or fly most."]
				return ["Nothing that helps them today."]}
	if mine and mine.member("pilot"):
		out["name"] = "%s %s. That is all." % [mine.member("pilot").rank(), mine.member("pilot").last]
	return out


func _end(r: String) -> void:
	result = r
	active = false
	controls.on_foot = false
	kit.ride.leave(true)
	kit._on_screen(false)
	ui = null
	battle._count("pilot " + r)
	var clock := "%d:%02d" % [int(time) / 60, int(time) % 60]
	match r:
		"rescued":
			var left := out_there() - rescued_crew - rescued_squad
			controls.crash_dialog = {"title": "RESCUED", "text": "%s picked up %s after %s on the ground%s" % [
				RESCUE_CALLSIGN, _who(rescued_crew, rescued_squad), clock, ". %d still out there" % left if left > 0 else ""],
				"continue": false, "evade": true}
		"home":
			controls.crash_dialog = {"title": "BACK AT THE BASE", "text": "You made it home on your own after %s" % clock, "continue": false, "evade": true}
		"captured":
			controls.crash_dialog = {"title": "CAPTURED", "text": "The enemy reached you before the rescue did", "continue": false, "evade": true}
		_:
			controls.crash_dialog = {"title": "KILLED IN ACTION", "text": "You were killed evading the enemy after %s on the ground" % clock, "continue": false, "evade": true}
	ended.emit(r)


## "you, 3 crew and 8 soldiers".
static func _who(c: int, n: int) -> String:
	var parts := ["you"]
	if c > 0:
		parts.append("%d crew" % c)
	if n > 0:
		parts.append("%d soldier%s" % [n, "" if n == 1 else "s"])
	if parts.size() == 1:
		return "you"
	return ", ".join(PackedStringArray(parts.slice(0, -1))) + " and " + String(parts[-1])


## OK, RESTART (or RESET): back to flying, the camera and the HUD as they were.
func finish_and_clean() -> void:
	if pilot == null and rescue == null:
		_rolled = false
		return
	active = false
	# the soldiers the rescue brought home ride in the new aircraft; the crew are in their seats again
	var sq := battle.local_squad()
	if sq.heli != heli:
		sq.heli = heli
		sq.boarding = false
		sq.climbing = 0.0
		sq.close_doors = false
	var home := party.filter(func(s: SoldierBrain) -> bool: return s.state == SoldierBrain.State.RIDING and not _is_crew(s))
	for c: Dictionary in crew:
		battle.dismiss(c["brain"])
	for m in medics:
		battle.dismiss(m)
	medics.clear()
	if kit:
		kit.stand_down()
	if pilot:
		battle.dismiss(pilot)
	for s: SoldierBrain in home:
		battle._seat_of.erase(s.id)
	for s: SoldierBrain in home:
		s.heal()
		if battle.aboard() > heli.def.seats.size():
			battle.retire(s, battle.barracks + Vector3(-6.0, 0, 8.0))      # (a smaller aircraft now)
		else:
			battle._take_seat(s)
	if kit:
		kit.queue_free()
	kit = null
	cam = null
	ui = null
	pilot = null
	crew.clear()
	party.clear()
	if rescue and is_instance_valid(rescue):
		rescue.queue_free()
	rescue = null
	rescue_state = "wait"
	lz = Vector3.INF
	hunters.clear()
	_early.clear()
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
		if lz != Vector3.INF and rescue_state in ["land", "orbit"]:
			out.append({"at": lz, "label": "PICKUP", "colour": SmokeMarker.VIOLET})
	out.append_array(kit.hud_marks())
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
