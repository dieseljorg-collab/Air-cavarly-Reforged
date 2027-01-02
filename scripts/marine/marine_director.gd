class_name MarineDirector
extends Node3D
## MARINE: play as one of the squad, not the pilot. An AI crew flies the transport (the player's
## own aircraft, its controls handed to a WingmanPilot through Helicopter.autopilot) and the
## player rides in the back with the squad:
##   - at the base the squad is aboard; the transport lifts, flies low to a landing zone short of
##     the nearest enemy position and either lands (LZ picked on open, level, dry ground, the trees
##     cleared) or holds a steady hover for a fast-rope insertion (INSERT on the radio picks which),
##   - everyone gets out (the squad's own exit drill: doors, ropes); with STAY ABOARD on, the
##     player stays in the door instead and shoots from the aircraft (his own weapon, or the
##     door gun on his side),
##   - the transport then flies overwatch: a wide orbit round the squad, door gunners free,
##   - the radio (RADIO): MARK TARGET (smoke on what you look at; the squad engages it), DOOR GUN
##     RUN (the transport circles the mark with its gunners on it), GUNSHIP STRIKE (the escort
##     gunship works over the mark with rockets and guns), REQUEST PICKUP (it lands by you and the
##     squad runs for it), DROP ME (from the door: put down by the squad), NEXT OBJECTIVE, RTB,
##     SQUAD FOLLOW ME / ASSAULT, INSERT LAND / FAST-ROPE.
## The crew answer on the radio and won't land in the middle of the enemy (a hot LZ moves back).
## Hit hard, the transport goes home for repairs; shot down, it comes down where it is and a new
## one comes from the base when called. Killed, the panel offers a restart.
## On foot he can get into the ground vehicles of his side: drive them, man the gun, or ride on top
## (VehicleRide; the GET IN button beside one).
## Not in co-op, missions or training.
## FREE FLIGHT: the same, as a swap the pilot makes in game (MENU > CREW > PLAY AS MARINE, on the
## ground): `free_flight` is set, the director stays asleep until resume(), and the radio's TAKE
## THE CONTROLS (or getting killed) hands the aircraft back to the player: release(). The Marine
## stays aboard as a passenger in between, and comes back with the next swap.
## GET OUT ON FOOT (MENU > CREW, any landed aircraft): `walking`: nobody flies, the aircraft stays
## parked where it is and he climbs down beside the cockpit; TO THE AIRCRAFT's door and he flies on.

signal ended(result: String)

## Chosen on the MARINE screen (TitleScreen / MarineMenu) before the world loads.
static var on := false
static var class_id := "rifleman"
static var transport_id := "uh60"
static var insert_mode := "land"            # "land" | "rope" | "para" (the MARINE screen only)
const TRANSPORTS := ["uh60", "uh1y", "uh1b", "mi8"]

const CALLSIGN := "RAVEN 1-1"
const CRUISE_AGL := 55.0
const LZ_STANDOFF := 380.0                  # m short of the enemy position
const ROPE_AGL := 12.0
const ORBIT_RADIUS := 450.0
const ORBIT_AGL := 95.0
const ORBIT_SPEED := 26.0
const GUN_RUN_RADIUS := 280.0
const GUN_RUN_AGL := 75.0
const GUN_RUN_TIME := 50.0
const HOT_RADIUS := 100.0                   # enemy fighters this close make an LZ hot
const BOARD_REACH := 6.0                    # m from the door: in
const CARRY_REACH := 70.0                   # the Marine down this close: the crew fetch him
const LAUNCH_AFTER := 14.0                  # s at the base before the first lift
const DAMAGED_RTB := 0.5
const MARK_REACH := 1500.0
const SMOKES := 6
const KIA_BACK := 4.0                       # free flight: s after a KIA before the pilot's seat

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var layer: CanvasLayer
var heli_cam: Camera3D
var audio: GameAudio
var night: NightWorld
var obstacle_index: ObstacleIndex
var wingmen: Wingmen
var ground: Callable

var pilot := WingmanPilot.new()
var marine: MarineBrain
var cam: MarineCamera
var ui: MarineControls
## The transport: base, inbound, approach, unload, rope_in, roping, overwatch, gun_run,
## pickup_in, pickup_wait, rtb, repair, down, wreck.
var state := "base"
var state_t := 0.0
var time := 0.0
var result := ""                            # "" while playing, "kia"
var objective := -1                         # site index the squad is sent against
var lz := Vector3.INF
var stay_aboard := false
var on_gun := ""                            # "", "L", "R": the Marine is on that door gun
var door_side := 1.0                        # +1 right door, -1 left
var mark := Vector3.INF
var mark_t := -1e9
var squad_follow := false
var squad_holding := false
var smokes_left := SMOKES
var after_pickup := "ask"                   # "ask" | "next" | "rtb"
var captured := 0
var _drop_marine_only := false
var _orbit_center := Vector3.ZERO
var _home := Vector3.ZERO
var _home_yaw := 0.0
var _said := {}
var _rng := RandomNumberGenerator.new()
var _hidden_ui: Array[CanvasItem] = []
var _hover_ok := 0.0
var _follow_t := 0.0
var _carry_t := 0.0
var _seat := 0
var _lz_moved := false
var _ask_t := 0.0
var _repaired := false
## Free flight: a swap the pilot makes, not the whole game (see the top).
var free_flight := false
## Free flight: the Marine has the game now (false: the player flies, the Marine sleeps).
var active := true
var _hidden_tops := {}
var _kia_t := -1.0
var _hud: RadioMarkHud
## Climbed out of the parked aircraft (walk): no AI crew, no missions for it.
var walking := false
var ride: VehicleRide
## Jumping from a C-130 (ParaPlayer): its `active` is true from the seat until he is out of his harness.
var para: ParaPlayer
## Free flight: the practice enemies, which the radio reaches too.
var practice: PracticeDirector


func setup(h: Helicopter, b: Battlefield, c: TouchControls, p_layer: CanvasLayer, p_cam: Camera3D,
		p_wingmen: Wingmen = null, p_audio: GameAudio = null, p_night: NightWorld = null, hud: RadioMarkHud = null) -> void:
	heli = h
	battle = b
	controls = c
	layer = p_layer
	heli_cam = p_cam
	wingmen = p_wingmen
	audio = p_audio
	night = p_night
	ground = heli.fm.ground_height
	_rng.randomize()
	_home = heli.global_position
	_home.y = float(ground.call(_home))
	var f := -heli.global_transform.basis.z
	_home_yaw = atan2(-f.x, -f.z)
	controls.action.connect(_on_action)
	battle.site_captured.connect(_on_site_captured)
	_hud = hud
	ride = VehicleRide.new()
	ride.name = "Ride"
	add_child(ride)
	ride.setup(self)
	para = ParaPlayer.new()
	para.name = "Para"
	add_child(para)
	para.setup(self)
	para.finished.connect(_jumped)
	if free_flight:
		active = false                       # asleep until the pilot swaps (resume)
		return
	_begin()
	if insert_mode == "para" and jump_in() == "":
		return
	var site := battle.site_name(objective).to_upper() if objective >= 0 else "THE ENEMY"
	_say("%s: MARINES, WE LIFT IN %d SECONDS FOR %s" % [CALLSIGN, int(LAUNCH_AFTER), site], 6.0)


## The AI crew take the aircraft where it is, the Marine gets his view and buttons.
func _begin() -> void:
	active = true
	door_side = -1.0 if heli.def.id == "mi8" else 1.0
	pilot.configure(heli.def.flight)
	var f := -heli.global_transform.basis.z
	pilot.reset(heli.global_position if free_flight else _home, atan2(-f.x, -f.z) if free_flight else _home_yaw)
	if free_flight:
		pilot.pos.y = float(ground.call(pilot.pos))
		pilot.rpm = heli.fm.rpm
	pilot.engine_on = true
	_crew_start()
	_set_state("base")
	heli.autopilot = _autopilot
	if _hud and not _hud.sources.has(hud_marks):
		_hud.sources.append(hud_marks)
	if marine == null or marine.is_dead():
		_make_marine()
	else:
		battle.keep_aboard.erase(marine.id)
		if stay_aboard:
			battle.keep_aboard[marine.id] = true
		if not aboard():                     # he has been out on foot
			_seat_marine()
		_place_marine_in_cabin()
	_take_view()
	_pick_objective(heli.global_position)


## The crew start the engines themselves: the cockpit's switches (FullPit) sleep while they fly, and a cold
## one had left the power levers shut.
func _crew_start() -> void:
	heli.damage.throttles.clear()
	heli.damage.pit_boost = 1.0
	heli.fm.governor = 1.0


## FREE FLIGHT: PLAY AS MARINE. Only on the ground, in an aircraft with a cabin. Returns why not
## ("" when it worked).
func resume() -> String:
	if active:
		return ""
	if heli.def.seats.is_empty():
		return "NO CABIN: TAKE A TRANSPORT FROM THE HANGAR"
	if heli.fm.crashed:
		return ""
	if not heli.is_landed():
		return "LAND FIRST, THEN THE CREW TAKE OVER"
	result = ""
	_kia_t = -1.0
	_said.clear()
	_begin()
	time = 0.0
	var site := battle.site_name(objective).to_upper() if objective >= 0 else "THE ENEMY"
	_say("%s: WE HAVE THE CONTROLS. MARINE, WE LIFT IN %d SECONDS FOR %s" % [CALLSIGN, int(LAUNCH_AFTER), site], 5.0)
	return ""


const WALK_BOARD := 5.0                    # m from the cockpit door: in

## GET OUT ON FOOT: down from the cockpit of the landed aircraft, which stays where it is. Returns
## why not ("" when it worked).
func walk() -> String:
	if active or heli.fm.crashed:
		return ""
	if not heli.is_landed():
		return "LAND AND STOP FIRST"
	result = ""
	_kia_t = -1.0
	_said.clear()
	active = true
	walking = true
	time = 0.0
	squad_follow = false
	squad_holding = false
	objective = -1
	lz = Vector3.INF
	_set_state("walk")
	controls.collective = 0.0
	if marine == null or marine.is_dead():
		_make_marine(false)
	battle.keep_aboard.erase(marine.id)
	battle._seat_of.erase(marine.id)
	marine.leave_vehicle(battle.motor_pool._ground_at(_cockpit_door()))
	marine.state = SoldierBrain.State.GUARD
	marine.resupply()
	marine.heal()
	marine.facing = _heli_yaw()
	if _hud and not _hud.sources.has(hud_marks):
		_hud.sources.append(hud_marks)
	_take_view()
	heli.set_crew_out(["pilot"])             # his own seat is empty while he walks
	cam.rel_yaw = 0.0
	var near := ride.at_hand()
	_say("ON FOOT. WALK UP TO A VEHICLE TO GET IN%s" % (": THE %s IS RIGHT HERE" % near.display_name() if near else ", OR CALL ONE ON THE RADIO"), 4.0)
	return ""


# --- by parachute ------------------------------------------------------------------------------
const JUMP_STANDOFF := 900.0               # m short of the enemy he jumps


func jumping() -> bool:
	return para != null and para.active


## PLAY AS PARATROOPER (free flight, the aircraft landed): out of the parked aircraft and into a C-130
## with a stick of his own. Returns why not ("" when it worked).
func jump_from_walk() -> String:
	var why := walk()
	if why != "" or not walking:
		return why
	var zone := Vector3.INF
	var cargo := get_parent().get_node_or_null("CargoOps") as CargoOps
	if cargo and not cargo.zone.is_empty():
		var c: Vector2 = cargo.zone["center"]
		zone = Vector3(c.x, 0.0, c.y)
	else:
		zone = drop_spot(heli.global_position, 700.0, 1500.0)
	why = para.start(zone, Vector2(1, 0), false)
	if why != "":
		release()
	return why


## MARINE, INSERT: PARACHUTE, or the radio at the base: the squad jumps short of the objective, RAVEN
## stays at the base until they are down.
func jump_in() -> String:
	if objective < 0:
		return "NO OBJECTIVE"
	leave_gun()
	var site := battle.site_position(objective)
	var at := drop_spot(site, JUMP_STANDOFF * 0.8, JUMP_STANDOFF * 1.25, _home)
	# past the enemy, not over him
	var d := Vector2(at.x - site.x, at.z - site.z).normalized()
	var dir := Vector2(-d.y, d.x)
	if dir.x < 0.0:
		dir = -dir
	return para.start(at, dir, true)


## An open, level place for a whole stick, `from` to `reach` m away from `near` and not on top of the base.
func drop_spot(near: Vector3, from: float, reach: float, base := Vector3.INF) -> Vector3:
	var best := near
	var best_score := INF
	for i in 60:
		var a := TAU * float(i) * 0.381966
		var p := near + Vector3(cos(a), 0.0, sin(a)) * lerpf(from, reach, float(i % 6) / 5.0)
		if base != Vector3.INF and Vector2(p.x - base.x, p.z - base.z).length() < 600.0:
			continue
		var score := 0.0
		for q: Vector3 in [Vector3.ZERO, Vector3(-90, 0, 0), Vector3(90, 0, 0), Vector3(-180, 0, 0), Vector3(180, 0, 0), Vector3(0, 0, 70), Vector3(0, 0, -70)]:
			var s := minf(_spot_score(p + q), 200.0)
			if obstacle_index:
				s += minf(obstacle_index.near(p + q, 45.0).size() * 4.0, 80.0)
			score += s
			if score > best_score:
				break
		if score < best_score:
			best_score = score
			best = p
	best = battle._dry_spot(best)
	best.y = float(ground.call(best))
	return best


## He is out of his harness (or came home with the aeroplane).
func _jumped(ok: bool) -> void:
	marine.resupply()
	if walking:
		if not ok:
			radio("pilot")
		return
	if ok:
		_set_state("overwatch")
		_say("%s: I SEE YOUR CANOPIES. LIFTING TO COVER YOU" % CALLSIGN, 3.0)
	else:
		_seat_marine()
		_place_marine_in_cabin()
		if cam:
			cam.rel_yaw = -PI * 0.5 * door_side
		_set_state("base")


## ParaPlayer: the whole stick is on the ground and his.
func stick_down(count: int, hurt: int) -> void:
	_say("%d OF YOU JUMPED%s. THEY COME TO YOU" % [count, ", %d HURT" % hurt if hurt > 0 else ""], 3.5)
	squad_follow = true
	squad_holding = false
	_follow_t = 0.0


func _heli_yaw() -> float:
	var f := -heli.global_transform.basis.z
	return atan2(-f.x, -f.z)


## Beside the cockpit, on the pilot's side.
func _cockpit_door() -> Vector3:
	var e := heli.def.cockpit_eye
	var side := 1.0 if e.x >= 0.0 else -1.0
	var p := heli.global_transform * Vector3(side * (maxf(heli.def.cabin_half_width, absf(e.x)) + 1.5), 0.0, e.z)
	return p


func _cockpit_distance() -> float:
	var a := heli.global_transform * Vector3(0, 0, heli.def.cockpit_eye.z)
	return Vector2(a.x - marine.pos.x, a.z - marine.pos.z).length() - maxf(heli.def.cabin_half_width, 0.8)


## Where the aircraft is, flown by its AI crew or parked.
func transport_at() -> Vector3:
	return heli.global_position if walking else pilot.pos


## FREE FLIGHT: TAKE THE CONTROLS (or killed): the player is the pilot again, where the aircraft
## is. In the air the hover hold catches it; the Marine stays aboard as a passenger.
func release() -> void:
	if not active:
		return
	if para:
		para.cancel()
	if ride:
		ride.stand_down()
	active = false
	leave_gun()
	heli.autopilot = Callable()
	heli.guns.trigger = false
	controls.crash_dialog = {}
	controls.hidden_buttons.erase("replay")
	controls.collective = clampf(heli.fm.collective, 0.0, 1.0)
	_give_back_view()
	heli.set_crew_back()
	if _hud:
		_hud.sources.erase(hud_marks)
	if marine and aboard():
		battle.keep_aboard[marine.id] = true      # rides along until the next swap
	elif marine and not marine.is_dead():
		# he is the pilot again: nobody on the ground until the next time he gets out
		marine.state = SoldierBrain.State.IN_VEHICLE
		marine.vehicle = null
		marine.vehicle_seat = -1
		marine.trigger = false
		marine.pos = Vector3(0, -500, 0)
	if walking and squad_follow:
		_stay_here()
	walking = false
	if heli.fm.crashed:
		heli._show_crash("SHOT DOWN", "Your transport went down", false)
	elif not heli.fm.on_ground:
		heli._hover_on()
	controls.show_message("YOU HAVE THE CONTROLS", 2.5)


## The flying camera, buttons and HUD as they were before _take_view.
func _give_back_view() -> void:
	controls.on_foot = false
	for b in TouchControls.TOP_BUTTONS:
		if _hidden_tops.get(b[0], false):
			controls.hidden_buttons[b[0]] = true
		else:
			controls.hidden_buttons.erase(b[0])
	_hidden_tops.clear()
	if ui:
		ui.queue_free()
		ui = null
	if cam:
		cam.current = false
		cam.queue_free()
		cam = null
	heli_cam.set_process(true)
	heli_cam.current = true
	for n in _hidden_ui:
		if is_instance_valid(n):
			n.visible = true
			n.set_process_input(true)
			n.set_process(true)
	_hidden_ui.clear()
	if battle._label:
		battle._label.visible = true


## The Marine: one of squad 0, in the seat by his door (or, on foot, nowhere yet).
func _make_marine(seated := true) -> void:
	var sq := battle.local_squad()
	marine = MarineBrain.new(battle.soldiers.size(), _home, class_id)
	marine.slot = battle.squad_size
	battle.squad_of[marine.id] = sq.id
	battle.group_of[marine.id] = "marine"   # never "replaced" by the base's replacements
	battle._add(marine)
	if seated:
		_seat_marine()
		_place_marine_in_cabin()


func _seat_marine() -> void:
	var sq := battle.local_squad()
	var d := heli.def
	marine.set_riding()
	# the seat nearest his door; whoever sat there moves to a free one
	var best := 0
	var bd := INF
	for i in d.seats.size():
		var s: Vector3 = d.seats[i]
		if signf(s.x) != door_side:
			continue
		var dd := absf(s.z - d.door_z)
		if dd < bd:
			bd = dd
			best = i
	_seat = best
	for s: SoldierBrain in battle.soldiers:
		if s != marine and battle._seat_of.get(s.id, -1) == best:
			battle._seat_of.erase(s.id)
			battle._take_seat(s, sq)
	battle._seat_of[marine.id] = best


## Camera and controls: his eyes and the on-foot buttons; the flight controls go.
func _take_view() -> void:
	controls.on_foot = true
	controls.menu_open = false
	_hidden_tops.clear()
	for b in TouchControls.TOP_BUTTONS:
		_hidden_tops[b[0]] = controls.hidden_buttons.get(b[0], false)
		controls.hidden_buttons[b[0]] = true
	cam = MarineCamera.new()
	cam.name = "MarineCamera"
	cam.controls = controls
	cam.ground = ground
	cam.obstacle_index = obstacle_index
	cam.director = self
	add_child(cam)
	cam.follow(marine, battle.nodes.get(marine.id))
	cam.rel_yaw = -PI * 0.5 * door_side
	heli_cam.set_process(false)
	cam.current = true
	ui = MarineControls.new()
	ui.name = "MarineControls"
	ui.director = self
	layer.add_child(ui)
	for n in layer.get_children():
		if n is DamageHud or n is GunControls or n is AtgmSight or n is SightControls:
			(n as CanvasItem).visible = false
			n.set_process_input(false)
			n.set_process(false)
			_hidden_ui.append(n)
	if battle._label:
		battle._label.visible = false


func _on_action(id: String) -> void:
	if not active:
		return
	match id:
		"crash_ok", "reset":
			if result != "":
				get_tree().reload_current_scene()


func _physics_process(dt: float) -> void:
	if heli == null or get_tree().paused or not active:
		return
	step(dt)


## One step (tests call this directly). The flying itself happens in _autopilot, which the
## helicopter calls from its own physics step.
func step(dt: float) -> void:
	time += dt
	if marine == null:
		return
	ride.trigger = ui != null and ui.fire_held()
	ride.coax = ui != null and ui.coax_held()
	ride.step(dt)
	if walking and heli.fm.crashed:
		# shot up or run over where he left it: he is not in it, so no crash panel
		controls.crash_dialog = {}
		_say_once("lost", "YOUR AIRCRAFT IS GONE. RADIO FOR A NEW ONE AT THE BASE", 5.0)
	if _kia_t >= 0.0:
		_kia_t += dt
		if _kia_t > KIA_BACK:
			radio("pilot") if walking else release()
		return
	if jumping():
		para.step(dt)
		if cam:
			marine.view_yaw = cam.yaw
		_check_marine()
		return
	if aboard():
		_place_marine_in_cabin()
		if heli.cabin_doors_open() < 0.5 and not heli.def.cabin_doors.is_empty():
			heli.set_cabin_doors(true)        # he sits in the doorway: it stays open
		marine.door_open = heli.cabin_doors_open() > 0.6 or not heli.def.gun_needs_door and _door_always_open()
		marine.aboard_moving = heli.fm.vel.length() > 3.0
		if on_gun != "":
			heli.guns.trigger = ui != null and ui.fire_held()
	else:
		if on_gun != "":
			leave_gun()
		_update_on_foot(dt)
	if cam:
		marine.view_yaw = cam.yaw
		marine.view_pitch = cam.pitch if not aboard() else cam.rel_pitch
	_check_marine()


# --- what the bailed-out pilot (DownedMarine) has on his screen besides ---------------------------
## Round buttons: [id, label, colour].
func extra_buttons() -> Array:
	return []


## Buttons in the top row: [id, label, lit].
func extra_top() -> Array:
	return []


func extra_press(_id: String) -> void:
	pass


## The first line of the status, top left.
func title_line() -> String:
	return "MARINE: %s%s" % [MarineClass.get_class_def(marine.class_id)["name"], "  (IN THE DOOR)" if aboard() else ""]


## How hard he is to spot: [text, colour, 0..1], or [] where it doesn't matter.
func hidden_line() -> Array:
	return []


## The camera stays on the aircraft it was told to follow.
func watches_aircraft() -> bool:
	return false


func _door_always_open() -> bool:
	return heli.def.cabin_doors.is_empty()


func aboard() -> bool:
	return marine != null and marine.state == SoldierBrain.State.RIDING and not jumping()


func on_ground_marine() -> bool:
	return marine != null and marine.on_ground() and marine.alive()


## Where his eye is, in the aircraft's frame: sitting in the doorway on the sill, legs out,
## clear of the seats and the men inside (the troop door's middle, just in from the sill).
# per aircraft nudge of the cabin eye: x = further in from the sill, y = up, z = aft.
# The Mi-8's door is a deep tunnel with the rocket pylon just aft of it. The Huey sits between its door gun (fwd) and door post (aft).
const EYE_TWEAK := {"uh1b": Vector3(0.0, 0.0, 0.12)}


func door_eye() -> Vector3:
	var d := heli.def
	var t: Vector3 = EYE_TWEAK.get(d.id, Vector3.ZERO)
	return Vector3(door_side * maxf(d.cabin_half_width - 0.12 - t.x, 0.3), d.cabin_floor + 0.88 + t.y, d.door_z + t.z)


func _place_marine_in_cabin() -> void:
	var p := heli.global_transform * door_eye()
	marine.pos = p - Vector3(0, CombatMath.EYE_CROUCHED, 0)


func _update_on_foot(_dt: float) -> void:
	marine.dark = night != null and night.is_dark()
	marine.blocks.clear()
	if obstacle_index:
		for e: Array in obstacle_index.near(marine.pos, 6.0):
			if e[1] != "foliage":
				marine.blocks.append(e[0])
	# the squad on FOLLOW ME gathers on him
	if squad_follow and marine.alive():
		_follow_t -= _dt
		if _follow_t <= 0.0:
			_follow_t = 2.0
			var sq := battle.local_squad()
			if Vector2(sq.rally.x - marine.pos.x, sq.rally.z - marine.pos.z).length() > 10.0:
				sq.rally = CombatMath.clear_spot(marine.pos, battle.obstacles, 1.0)
				sq.rally.y = battle.ground_y(sq.rally)
				sq.order = "regroup"
				sq.has_objective = false
	if walking or ride.riding():
		return
	# a landed transport waiting: walk up to the door and you're in
	if marine.alive() and marine.state != SoldierBrain.State.WOUNDED and heli.is_landed() \
			and state in ["pickup_wait", "base", "unload"] and marine.state != SoldierBrain.State.BOARD:
		if _door_distance() < BOARD_REACH and state != "unload":
			board_marine()


func _door_distance() -> float:
	if walking:
		return maxf(_cockpit_distance(), 0.0)
	var dp := heli.global_transform * Vector3(door_side * (heli.def.cabin_half_width + 1.2), 0.0, heli.def.door_z)
	var dist := Vector2(marine.pos.x - dp.x, marine.pos.z - dp.z).length()
	if heli.def.rear_jump:
		dp = heli.global_transform * Vector3(0.0, 0.0, heli.def.ramp_exit.z)
		dist = minf(dist, Vector2(marine.pos.x - dp.x, marine.pos.z - dp.z).length())
	return dist


## In through the door (or carried in by the crew): back in his seat. On foot from the cockpit: he flies on.
func board_marine() -> void:
	if aboard() or marine.is_dead() or not ride.leave():
		return
	if walking:
		release()
		return
	marine.set_riding()
	marine.heal_left = 0.0
	marine.aiming = false
	battle._seat_of[marine.id] = _seat
	battle.keep_aboard.erase(marine.id)
	if stay_aboard:
		battle.keep_aboard[marine.id] = true
	if cam:
		cam.rel_yaw = -PI * 0.5 * door_side
		cam.rel_pitch = -0.12
	_say("YOU'RE ABOARD %s" % CALLSIGN, 2.0)


## GET OUT: through his door, while the transport sits on the ground.
func get_out() -> void:
	if not aboard() or not heli.is_landed():
		return
	leave_gun()
	var d := heli.def
	var x := heli.global_transform
	var s := door_side
	if d.rear_jump:
		# the gun fills his door: out over the rear sill like the others
		heli.set_cabin_doors(true)
		battle.send_out_back(marine, battle.local_squad(), 0.2)
		battle.keep_aboard.erase(marine.id)
		if cam:
			cam.leave_aircraft()
		return
	var path: Array[Vector3] = [
		x * Vector3(s * d.cabin_half_width, d.cabin_floor, d.door_z),
		x * Vector3(s * (d.cabin_half_width + 1.6), 0.0, d.door_z + 0.1),
	]
	path[1].y = battle.ground_y(path[1])
	heli.set_cabin_doors(true)
	marine.start_dismount(path, 0.2, d.ramp_exit == Vector3.ZERO)
	battle.keep_aboard.erase(marine.id)
	if cam:
		cam.leave_aircraft()


## STAY ABOARD: when the squad gets out, he stays in the door.
func set_stay_aboard(on_: bool) -> void:
	stay_aboard = on_
	if on_:
		battle.keep_aboard[marine.id] = true
	else:
		battle.keep_aboard.erase(marine.id)
	_say("STAY ABOARD: you'll fight from the door" if on_ else "STAY ABOARD OFF: you'll go with the squad", 2.5)


## DOOR GUN: take the gun on his side (the crewman moves aside), or leave it.
func can_take_gun() -> bool:
	var side := "R" if door_side > 0.0 else "L"
	if not aboard() or heli.guns == null or not heli.guns.guns.has(side):
		return false
	return not (heli.guns.guns[side] as DoorGunner).stowed


func take_gun() -> void:
	if not can_take_gun():
		_say("NO DOOR GUN ON YOUR SIDE" if aboard() else "", 1.5)
		return
	var side := "R" if door_side > 0.0 else "L"
	heli.guns.set_station(side)
	on_gun = heli.guns.station
	if on_gun != "":
		_say("ON THE DOOR GUN: drag to aim, hold FIRE", 2.5)


func leave_gun() -> void:
	if on_gun == "":
		return
	heli.guns.trigger = false
	heli.guns.set_station("")
	on_gun = ""


func _check_marine() -> void:
	if result != "":
		return
	if marine.is_dead():
		_end("kia")
	elif marine.state == SoldierBrain.State.WOUNDED:
		_say_once("down", "YOU'RE HIT AND DOWN. CRAWL TO COVER: A CORPSMAN OR A PICKUP CAN SAVE YOU", 5.0)
	elif _said.has("down") and marine.state != SoldierBrain.State.WOUNDED:
		_said.erase("down")


func _end(r: String) -> void:
	result = r
	leave_gun()
	if free_flight:
		# free flight: the pilot's seat again in a moment (the crew fly on till then)
		_kia_t = 0.0
		_say("KILLED IN ACTION. %d ENEMY DOWN BY YOU. BACK IN THE PILOT'S SEAT" % _kills(), KIA_BACK)
		return
	controls.on_foot = false
	if ui:
		ui.queue_free()
		ui = null
	if cam and not aboard():
		cam.follow_aircraft(heli)
	controls.crash_dialog = {"title": "KILLED IN ACTION",
		"text": "%s, %d:%02d in action, %d enemy down by you, %d positions taken" % [
			String(MarineClass.get_class_def(class_id)["name"]), int(time) / 60, int(time) % 60, _kills(), captured],
		"continue": false}
	controls.hidden_buttons["replay"] = true
	ended.emit(r)


func _kills() -> int:
	var n := marine.kills
	for k: String in battle.tally:
		if k.begins_with("E down by marine"):
			n += int(battle.tally[k])
	return n


# --- the transport: flying ---------------------------------------------------------------------
## The helicopter's physics step calls this (Helicopter.autopilot).
func _autopilot(dt: float) -> void:
	state_t += dt
	_fly(dt)
	_apply()


func _set_state(s: String) -> void:
	state = s
	state_t = 0.0
	pilot.aim_at = Vector3.INF
	pilot.land_face = Vector3.ZERO
	_hover_ok = 0.0


func _apply() -> void:
	var fm := heli.fm
	var p := pilot
	fm.pos = p.pos
	fm.basis = p.basis()
	fm.vel = p.vel
	fm.rpm = p.rpm
	fm.engine_on = p.engine_on
	fm.on_ground = p.on_ground
	fm.crashed = p.crashed
	fm.collective = p.collective
	fm.cyclic = p.cyclic
	fm.pedals = p.pedals


func _fly(dt: float) -> void:
	var p := pilot
	p.missile = heli.break_from()
	if state not in ["down", "wreck"]:
		_check_damage()
	if state not in ["base", "repair", "down", "wreck"] and not p.on_ground:
		if heli.cabin_doors_open() < 0.5 and p.agl(ground) > 8.0:
			heli.set_cabin_doors(true)        # doors open in flight: gunners and the Marine can shoot
	match state:
		"base":
			p.park(dt, ground, true)
			_at_base(dt)
		"repair":
			if p.land(dt, _home, ground, CRUISE_AGL):
				p.park(dt, ground, true)
				if not _repaired:
					_repaired = true
					_rearm()
					_say("%s: REPAIRED AND REARMED, BACK ON STATION" % CALLSIGN, 3.0)
				if state_t > 20.0:
					_set_state("overwatch")
		"inbound":
			var to := Vector3(lz.x - p.pos.x, 0.0, lz.z - p.pos.z)
			var d := to.length()
			var want := to.normalized() * p.max_speed * 0.85
			var gy := float(ground.call(p.pos))
			want.y = clampf((gy + CRUISE_AGL - p.pos.y) * 0.4, -p.sink, p.climb)
			p.steer(dt, want, ground, Vector3.ZERO, 30.0)
			if d < 3000.0 and d > 2000.0:
				_say_once("2min", "%s: ONE MINUTE OUT" % CALLSIGN, 3.0)
			if d < 900.0:
				_check_hot_lz()
				_say_once("lz_" + str(int(lz.x)), "%s: %s" % [CALLSIGN, "THIRTY SECONDS, STAND BY TO FAST-ROPE" if insert_mode == "rope" else "THIRTY SECONDS, GET READY TO GO"], 3.0)
				_set_state("rope_in" if insert_mode == "rope" else "approach")
				_face_objective()
		"approach":
			if p.land(dt, lz, ground, CRUISE_AGL):
				heli.set_cabin_doors(true)
				_apply()
				battle.request_drop()
				_say("%s: ON THE GROUND, GO GO GO!" % CALLSIGN, 3.0)
				_set_state("unload")
			elif state_t > 90.0:
				_set_state("overwatch")
		"unload":
			p.park(dt, ground, true)
			if battle.fit_aboard() > 0 and not battle.local_squad().drop_pending and state_t > 2.5 and _count_exiting() == 0:
				battle.request_drop()             # someone still sat in (doors were slow): again
			if (battle.fit_aboard() == 0 and _count_exiting() == 0 and state_t > 4.0) or state_t > 40.0:
				_say("%s: LIFTING. WE'LL BE OVERHEAD, CALL IF YOU NEED US" % CALLSIGN, 3.5)
				_drop_marine_only = false
				_set_state("overwatch")
		"rope_in":
			_face_objective()
			var steady := p.hover_at(dt, lz, ground, ROPE_AGL, CRUISE_AGL)
			_hover_ok = _hover_ok + dt if steady else 0.0
			if _hover_ok > 1.2:
				_apply()
				battle.request_drop()
				_say("%s: ROPES OUT, HOLDING THE HOVER" % CALLSIGN, 3.0)
				_set_state("roping")
			elif state_t > 90.0:
				_set_state("overwatch")
		"roping":
			p.hover_at(dt, lz, ground, ROPE_AGL, CRUISE_AGL)
			var sq := battle.local_squad()
			if sq.rope_pending == false and not sq.roping and battle.fit_aboard() > 0 and state_t > 3.0 and _count_exiting() == 0:
				_apply()
				battle.request_drop()             # hover slipped and they sat back down: again
			if (battle.fit_aboard() == 0 and not sq.roping and not sq.rope_pending and state_t > 3.0) or state_t > 60.0:
				_say("%s: ALL OFF THE ROPES, CLIMBING TO OVERWATCH" % CALLSIGN, 3.0)
				_drop_marine_only = false
				_set_state("overwatch")
		"overwatch":
			_orbit(dt, _overwatch_point(), ORBIT_RADIUS, ORBIT_AGL, ORBIT_SPEED)
			_maybe_ask_next(dt)
		"gun_run":
			_orbit(dt, mark, GUN_RUN_RADIUS, GUN_RUN_AGL, 20.0)
			if state_t > GUN_RUN_TIME:
				_say("%s: COMING OFF THE TARGET" % CALLSIGN, 2.5)
				_set_state("overwatch")
		"pickup_in":
			if p.land(dt, lz, ground, CRUISE_AGL):
				_apply()
				heli.set_cabin_doors(true)
				var who: Array = []
				for s: SoldierBrain in battle.soldiers:
					if s != marine and s.team == SoldierBrain.FRIENDLY and s.on_ground():
						who.append(s)
				var n := battle.call_aboard(who)
				_say("%s: ON THE GROUND. %s" % [CALLSIGN, "GET IN!" if n == 0 else "%d COMING, GET TO THE DOOR" % n], 3.5)
				_carry_t = 0.0
				_set_state("pickup_wait")
			elif state_t > 120.0:
				_set_state("overwatch")
		"pickup_wait":
			p.park(dt, ground, true)
			_pickup_wait(dt)
		"rtb":
			if p.land(dt, _home, ground, CRUISE_AGL):
				_apply()
				heli.set_cabin_doors(true)
				_say("%s: HOME. WOUNDED TO THE AID STATION, REPLACEMENTS COMING OUT" % CALLSIGN, 4.0)
				_set_state("base")
		"down":
			if p.fall(dt, ground):
				_apply()
				heli.fm.worst_impact = 9.0
				_say("%s IS DOWN!" % CALLSIGN, 4.0)
				_set_state("wreck")
		"wreck":
			pass


## The base: repairs, ammunition, the wounded treated, replacements walk out; then the next lift.
func _at_base(_dt: float) -> void:
	# free flight: the swap can happen out in the field; only the base repairs and rearms
	var home := not free_flight or Vector2(heli.global_position.x - _home.x, heli.global_position.z - _home.z).length() < 200.0
	if state_t < 0.05 and home:
		_rearm()
	if home and not jumping() and state_t > 3.0 and state_t - _dt <= 3.0:
		battle.replenish_squad(_home, 200.0)
		if aboard():
			marine.resupply()
			marine.heal()
	if heli.cabin_doors_open() < 0.5:
		heli.set_cabin_doors(true)            # doors open on the pad: look out, walk out
	if not aboard() or battle.local_squad().boarding:
		return
	var first := time < LAUNCH_AFTER + 5.0
	if (first and state_t > LAUNCH_AFTER) or (not first and state_t > 25.0 and after_pickup != "hold"):
		launch()


func _rearm() -> void:
	_said.erase("rtb_dmg")          # hit again: home for repairs again
	heli.damage.reset()
	heli.guns.rearm()
	heli.mended()
	if aboard() and marine:
		marine.resupply()


## Lift for the next objective.
func launch() -> void:
	if state not in ["base", "overwatch", "pickup_wait"]:
		return
	var from := heli.global_position
	_pick_objective(from)
	if objective < 0:
		_say("%s: NO ENEMY POSITIONS LEFT. NICE WORK, MARINE" % CALLSIGN, 5.0)
		after_pickup = "hold"
		return
	var sp := battle.site_position(objective)
	_pick_lz(sp, from)
	after_pickup = "ask"
	_said.erase("2min")
	_lz_moved = false
	squad_holding = false
	heli.set_cabin_doors(true)               # doors stay open: he sits in one
	var d := Vector2(lz.x - from.x, lz.z - from.z).length()
	_say("%s: LIFTING FOR %s, LZ %.1f KM. %s" % [CALLSIGN, battle.site_name(objective).to_upper(), d / 1000.0,
		"FAST-ROPE INSERTION" if insert_mode == "rope" else "WE'LL PUT DOWN"], 4.0)
	_set_state("inbound")


func _count_exiting() -> int:
	var n := 0
	for s: SoldierBrain in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state == SoldierBrain.State.DISMOUNT and battle.squad_of.get(s.id, -1) == 0:
			n += 1
	return n


## Wide circles round the squad, a door towards it; height over the ground under us.
func _orbit(dt: float, c: Vector3, radius: float, agl: float, speed: float) -> void:
	var p := pilot
	var off := Vector3(p.pos.x - c.x, 0, p.pos.z - c.z)
	if off.length() < 1.0:
		off = Vector3(1, 0, 0)
	var r := off.normalized()
	var tangent := Vector3(-r.z, 0, r.x) * door_side
	var want := tangent * speed + r * (radius - off.length()) * 0.25
	if off.length() > radius * 2.5:
		want = -r * p.max_speed * 0.85
	var gy := maxf(float(ground.call(p.pos)), float(ground.call(c)))
	want.y = clampf((gy + agl - p.pos.y) * 0.4, -p.sink, p.climb)
	# the side with the Marine's door looks in at the middle while it circles
	var face := Vector3.ZERO
	if off.length() < radius * 1.6:
		face = Vector3(-r.z, 0, r.x) * door_side      # flying along the tangent = door inward
	p.steer(dt, want, ground, face, 35.0)


func _overwatch_point() -> Vector3:
	if on_ground_marine():
		return marine.pos
	var lead := battle.leader_of(battle.local_squad())
	if lead:
		return lead.pos
	return lz if lz != Vector3.INF else heli.global_position


## Picked up with nobody left out there: ask what next; on our own after a while.
func _maybe_ask_next(dt: float) -> void:
	if not aboard() or _on_ground_count() > 0:
		return
	_ask_t += dt
	if after_pickup == "next":
		launch()
	elif after_pickup == "rtb":
		go_home()
	elif _ask_t > 1.0:
		_say_once("ask", "%s: EVERYONE ABOARD. RADIO: NEXT OBJECTIVE OR RTB" % CALLSIGN, 4.0)
		if _ask_t > 25.0:
			if battle.fit_aboard() >= 4 and heli.damage.integrity() > 0.7:
				launch()
			else:
				go_home()


func _on_ground_count() -> int:
	var n := 0
	for s: SoldierBrain in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and battle.squad_of.get(s.id, -1) == 0 and s.on_ground() and not s.is_dead() and s != marine:
			n += 1
	return n


func go_home() -> void:
	if state in ["down", "wreck", "base"]:
		return
	_said.erase("ask")
	_ask_t = 0.0
	after_pickup = "ask"
	_say("%s: RTB" % CALLSIGN, 2.5)
	_set_state("rtb")


## On the ground for a pickup: everyone in, the Marine too (carried if he is down close by).
func _pickup_wait(dt: float) -> void:
	var sq := battle.local_squad()
	if marine.state == SoldierBrain.State.WOUNDED:
		var d := Vector2(marine.pos.x - pilot.pos.x, marine.pos.z - pilot.pos.z).length()
		if d < CARRY_REACH:
			_carry_t += dt
			_say_once("carry", "%s: CREW GOING OUT FOR YOU" % CALLSIGN, 3.0)
			if _carry_t > 4.0 + d / 3.0:
				board_marine()
	var everyone := aboard() and not sq.boarding
	if everyone and state_t > 2.0:
		_said.erase("ask")
		_said.erase("carry")
		_ask_t = 0.0
		_say("%s: %d ABOARD, LIFTING" % [CALLSIGN, battle.aboard()], 2.5)
		if after_pickup == "rtb" or battle.fit_aboard() < 3:
			after_pickup = "ask"
			_set_state("rtb")
		else:
			_orbit_center = pilot.pos
			_set_state("overwatch")
	elif not aboard() and state_t > 20.0 and int(state_t) % 20 == 0 and int(state_t - dt) % 20 != 0:
		_say("%s: WAITING FOR YOU, %d M" % [CALLSIGN, int(_door_distance())], 2.5)


func _check_damage() -> void:
	var d := heli.damage
	if pilot.on_ground and not pilot.engine_on:
		return
	var dead := not d.can_fly() or d.seized or d.tail_separated or d.integrity() < 0.22 or heli.fm.power_available <= 0.05
	if dead and not pilot.on_ground:
		leave_gun()
		_say("%s: WE'RE HIT, GOING DOWN! BRACE!" % CALLSIGN, 4.0)
		_set_state("down")
	elif d.integrity() < DAMAGED_RTB and state in ["overwatch", "gun_run"] and not _said.has("rtb_dmg"):
		_said["rtb_dmg"] = true
		_repaired = false
		_say("%s: BADLY HIT, RTB FOR REPAIRS. BACK IN A FEW MINUTES" % CALLSIGN, 4.0)
		_set_state("repair")


## A new aircraft from the base after the last one was lost.
func _replacement() -> void:
	heli.set_wreck_burning() if false else null
	heli._reset()
	heli.mended()
	pilot.reset(_home, _home_yaw)
	pilot.engine_on = true
	pilot.rpm = 1.0
	_said.erase("rtb_dmg")
	_crew_start()
	_apply()
	heli.global_transform = Transform3D(heli.fm.basis, heli.fm.pos)
	_say("%s: A NEW AIRCRAFT IS LIFTING FROM THE BASE" % CALLSIGN, 4.0)


# --- landing zones ---------------------------------------------------------------------------
func _pick_objective(from: Vector3) -> void:
	objective = -1
	var bd := INF
	for i in battle.site_count():
		if not battle.site_open(i):
			continue
		var sp := battle.site_position(i)
		if Vector2(sp.x - _home.x, sp.z - _home.z).length() < battle.safe_radius:
			continue
		var d := from.distance_to(sp)
		if d < bd:
			bd = d
			objective = i


## Short of `target` on the side we come from: the most level, dry, open spot round there.
func _pick_lz(target: Vector3, from: Vector3) -> void:
	var dir := Vector3(from.x - target.x, 0.0, from.z - target.z)
	dir = dir.normalized() if dir.length() > 1.0 else Vector3(0, 0, 1)
	var base := target + dir * LZ_STANDOFF
	lz = best_spot(base, 140.0)
	_open_lz()


## The best landing spot within `reach` of `near`: level, dry, clear of buildings and walls.
func best_spot(near: Vector3, reach: float) -> Vector3:
	var best := near
	var best_score := INF
	for ring in [0.0, reach * 0.25, reach * 0.5, reach * 0.75, reach]:
		var n := 1 if ring == 0.0 else 10
		for i in n:
			var a := TAU * float(i) / float(n)
			var p: Vector3 = near + Vector3(cos(a), 0.0, sin(a)) * ring
			var score: float = _spot_score(p) + float(ring) * 0.04
			if score < best_score:
				best_score = score
				best = p
	best = CombatMath.clear_spot(best, battle.all_obstacles, 12.0)
	best = battle._dry_spot(best)
	best.y = float(ground.call(best))
	return best


func _spot_score(p: Vector3) -> float:
	var h0 := battle.ground_y(p)
	if h0 < Terrain.WATER_LEVEL + 0.3:
		return INF
	var slope := 0.0
	for i in 8:
		var a := TAU * float(i) / 8.0
		var q := p + Vector3(cos(a), 0.0, sin(a)) * 9.0
		slope = maxf(slope, absf(battle.ground_y(q) - h0))
	var s := slope * 6.0
	for box: AABB in battle.all_obstacles:
		if box.grow(14.0).has_point(Vector3(p.x, box.get_center().y, p.z)):
			s += 40.0
			break
	if float(ground.call(p)) > h0 + 0.5:
		s += 100.0       # a roof
	return s


func _open_lz() -> void:
	Vegetation.clear_spot(battle, lz, 24.0)


func _check_hot_lz() -> void:
	if _lz_moved or objective < 0:
		return
	var hot := 0
	for e: SoldierBrain in battle.enemies_of(SoldierBrain.FRIENDLY):
		if e.fighting() and Vector2(e.pos.x - lz.x, e.pos.z - lz.z).length() < HOT_RADIUS:
			hot += 1
	if hot == 0:
		return
	_lz_moved = true
	var sp := battle.site_position(objective)
	var dir := Vector3(lz.x - sp.x, 0.0, lz.z - sp.z).normalized()
	lz = best_spot(lz + dir * 200.0, 100.0)
	_open_lz()
	_say("%s: LZ IS HOT, %d ENEMY. MOVING IT BACK 200 M" % [CALLSIGN, hot], 4.0)


## The door side towards the objective for the last bit of the approach.
func _face_objective() -> void:
	if objective < 0:
		return
	var sp := battle.site_position(objective)
	var d := Vector3(sp.x - lz.x, 0.0, sp.z - lz.z)
	if _drop_marine_only:
		var lead := battle.leader_of(battle.local_squad())
		if lead:
			d = Vector3(lead.pos.x - lz.x, 0.0, lead.pos.z - lz.z)
	if d.length() < 1.0:
		return
	d = d.normalized() * door_side
	pilot.land_face = Vector3(d.z, 0.0, -d.x)


# --- the radio -----------------------------------------------------------------------------------
## What the radio offers right now: [id, label].
func radio_items() -> Array:
	var out := []
	var flying := state in ["inbound", "overwatch", "gun_run", "approach", "rope_in", "roping", "pickup_in", "rtb", "repair"]
	var down := state in ["down", "wreck"]
	if free_flight and aboard() and state not in ["down", "wreck"]:
		out.append(["pilot", "TAKE THE CONTROLS"])
	if free_flight and aboard() and state == "base":
		out.append(["class", "CLASS: %s" % String(MarineClass.get_class_def(class_id)["name"])])
	if practice and (walking or ride.riding()):
		out.append(["practice", "PRACTICE ENEMIES"])
	if ride and ride.riding():
		return out + _ride_items()
	if walking:
		out.append(["pilot", "NEW AIRCRAFT AT THE BASE" if heli.fm.crashed else "BACK IN THE PILOT'S SEAT"])
		out.append(["call_vehicle", "CALL A VEHICLE"])
		if battle.fit_aboard() > 0 and heli.is_landed():
			out.append(["squad_out", "SQUAD: GET OUT OF THE AIRCRAFT"])
		if _on_ground_count() > 0:
			if not squad_follow:
				out.append(["follow_me", "SQUAD: FOLLOW ME"])
			else:
				out.append(["stay_here", "SQUAD: HOLD HERE"])
			if heli.is_landed() and not heli.def.seats.is_empty():
				out.append(["squad_in", "SQUAD: BACK IN THE AIRCRAFT"])
		out.append(["mark", "MARK TARGET (SMOKE %d)" % smokes_left])
		if _gunship_up():
			out.append(["gunship", "GUNSHIP STRIKE ON MY AIM"])
		out.append(["class", "CLASS: %s" % String(MarineClass.get_class_def(class_id)["name"])])
		return out
	if aboard():
		out.append(["stay", "STAY ABOARD: %s" % ("ON" if stay_aboard else "OFF")])
		out.append(["insert", "INSERT: %s" % ("FAST-ROPE" if insert_mode == "rope" else "LAND")])
		if state in ["overwatch", "gun_run"] and _on_ground_count() > 0:
			out.append(["drop_me", "DROP ME BY THE SQUAD"])
		if state in ["overwatch", "gun_run", "base"]:
			out.append(["next", "NEXT OBJECTIVE"])
		if state not in ["base", "rtb", "down", "wreck"]:
			out.append(["rtb", "RTB"])
		if state in ["base"]:
			out.append(["launch", "LAUNCH NOW"])
			if objective >= 0:
				out.append(["jump_in", "JUMP IN FROM A C-130"])
		if state in ["overwatch", "gun_run", "inbound"]:
			out.append(["gun_run", "DOOR GUN RUN ON MY AIM"])
		if _gunship_up():
			out.append(["gunship", "GUNSHIP STRIKE ON MY AIM"])
		if state in ["overwatch"] and _on_ground_count() > 0:
			out.append(["pickup_squad", "PICK UP THE SQUAD"])
		return out
	out.append(["call_vehicle", "CALL A VEHICLE"])
	out.append(["mark", "MARK TARGET (SMOKE %d)" % smokes_left])
	if flying or state == "base" or down:
		out.append(["pickup", "REQUEST PICKUP"])
	if flying and state not in ["rtb", "repair"]:
		out.append(["gun_run", "DOOR GUN RUN ON MY AIM"])
	if _gunship_up():
		out.append(["gunship", "GUNSHIP STRIKE ON MY AIM"])
	out.append(["follow", "SQUAD: ASSAULT" if squad_follow or squad_holding else "SQUAD: FOLLOW ME"])
	if not squad_holding:
		out.append(["hold", "SQUAD: HOLD"])
	out.append(["insert", "NEXT INSERT: %s" % ("FAST-ROPE" if insert_mode == "rope" else "LAND")])
	if state == "pickup_wait" or after_pickup != "ask":
		out.append(["after", "AFTER PICKUP: %s" % ("RTB" if after_pickup == "rtb" else "NEXT OBJECTIVE")])
	return out


## The radio while he rides in a vehicle: its AI driver, the squad, the mark.
func _ride_items() -> Array:
	var out := []
	if ride.can_order():
		out.append(["v_look", "DRIVER: GO WHERE I LOOK"])
		if ride.order != "":
			out.append(["v_stop", "DRIVER: STOP"])
		var to := ride.places()
		for i in mini(3, to.size()):
			out.append(["v_to:%s" % to[i][0], "DRIVER: %s, %s" % [to[i][0], RadioMarkHud._dist(ride.v.pos.distance_to(to[i][1]))]])
	if ride.squad_can_mount():
		out.append(["v_mount", "SQUAD: GET ON"])
	if ride.squad_aboard() > 0:
		out.append(["v_unmount", "SQUAD: GET OFF"])
	out.append(["mark", "MARK TARGET (SMOKE %d)" % smokes_left])
	if _gunship_up():
		out.append(["gunship", "GUNSHIP STRIKE ON MY AIM"])
	return out


## Orders from the vehicle or on foot from the parked aircraft. False: not one of those.
func _ground_order(id: String) -> bool:
	if id.begins_with("v_to:"):
		for p: Array in ride.places():
			if p[0] == id.substr(5):
				ride.drive_to(p[1], p[0])
				break
		return true
	match id:
		"call_vehicle":
			ride.call_vehicle()
		"v_look":
			var at := ride.aim_point if ride.post == "gunner" else aim_point()
			if at == Vector3.INF:
				_say("LOOK AT THE GROUND WHERE HE SHOULD GO", 2.0)
			else:
				ride.drive_to(at)
		"v_stop":
			ride.halt()
		"v_mount":
			var n := ride.squad_mount()
			_say("SQUAD: %d CLIMBING ON" % n, 2.5)
		"v_unmount":
			ride.squad_out()
			_say("SQUAD: EVERYBODY OFF", 2.0)
		"squad_out":
			battle.request_drop()
			squad_follow = true
			squad_holding = false
			_say("SQUAD: OUT, ON ME", 2.5)
		"squad_in":
			var who := battle.soldiers.filter(func(s: SoldierBrain) -> bool: return s != marine and battle._in_squad(s, battle.local_squad()) and s.on_ground())
			squad_follow = false
			_say("SQUAD: %d BACK TO THE AIRCRAFT" % battle.call_aboard(who), 2.5)
		"follow_me":
			squad_follow = true
			squad_holding = false
			_follow_t = 0.0
			_say("SQUAD: ON ME, FOLLOW ME", 2.0)
		"stay_here":
			_stay_here()
			_say("SQUAD: HOLDING HERE", 2.0)
		_:
			return false
	return true


## The squad stops round him (on foot from the parked aircraft: there may be no position to fight for).
func _stay_here() -> void:
	squad_follow = false
	squad_holding = true
	var sq := battle.local_squad()
	sq.rally = CombatMath.clear_spot(marine.pos, battle.obstacles, 1.0)
	sq.rally.y = battle.ground_y(sq.rally)
	sq.order = "regroup"
	sq.has_objective = false


func _gunship_up() -> bool:
	if wingmen == null:
		return false
	for w in wingmen.wingmen:
		if not w.down and w.role == "gunship":
			return true
	return false


func radio(id: String) -> void:
	if _ground_order(id):
		return
	match id:
		"practice":
			practice.open_panel()
		"pilot":
			if walking and heli.fm.crashed:
				heli._reset()
				heli.restore_blades()
			release()
		"class":
			# free flight has no MARINE screen: change kit on the pad
			class_id = MarineClass.ORDER[(MarineClass.ORDER.find(class_id) + 1) % MarineClass.ORDER.size()]
			marine.set_class(class_id)
			marine.resupply()
			var old: Node = battle.nodes.get(marine.id)
			var body := Soldier.new(marine)      # his kit is built with the body
			battle.add_child(body)
			battle.nodes[marine.id] = body
			if old:
				old.queue_free()
			if cam:
				cam.follow(marine, body)
				cam.rel_yaw = -PI * 0.5 * door_side
			_say("YOU'RE THE %s NOW" % String(MarineClass.get_class_def(class_id)["name"]), 2.0)
		"stay":
			set_stay_aboard(not stay_aboard)
		"insert":
			insert_mode = "land" if insert_mode == "rope" else "rope"
			_say("%s: NEXT INSERTION %s" % [CALLSIGN, "BY FAST-ROPE" if insert_mode == "rope" else "ON THE GROUND"], 2.5)
		"jump_in":
			var why := jump_in()
			if why != "":
				_say(why, 2.5)
		"launch", "next":
			if _on_ground_count() > 0 and aboard() and state != "base":
				_pickup_squad("next")
			elif state == "base" and battle.local_squad().boarding:
				_say("%s: WAITING FOR THE REPLACEMENTS TO BOARD" % CALLSIGN, 2.5)
				after_pickup = "next"
			else:
				launch()
		"rtb":
			if _on_ground_count() > 0 and aboard():
				_pickup_squad("rtb")
			else:
				go_home()
		"drop_me":
			_drop_me()
		"pickup_squad":
			_pickup_squad("ask")
		"pickup":
			request_pickup()
		"mark":
			mark_target()
		"gun_run":
			gun_run()
		"gunship":
			gunship_strike()
		"hold":
			squad_hold()
		"follow":
			if squad_holding:
				squad_follow = true     # from HOLD the button reads ASSAULT
			squad_holding = false
			squad_follow = not squad_follow
			if squad_follow:
				_follow_t = 0.0
				_say("SQUAD: ON ME, FOLLOW ME", 2.0)
			else:
				var lead := battle.leader_of(battle.local_squad())
				battle.move_squad_to(lead.pos if lead else marine.pos)
				_say("SQUAD: ASSAULT %s" % battle.site_name(battle.local_squad().site).to_upper(), 2.5)
		"after":
			after_pickup = "rtb" if after_pickup != "rtb" else "next"
			_say("AFTER PICKUP: %s" % ("RTB" if after_pickup == "rtb" else "ON TO THE NEXT OBJECTIVE"), 2.0)


## Where he aims: the enemy his weapon is on, else the ground under the middle of the view.
func aim_point() -> Vector3:
	if marine.target and marine.target.alive():
		return marine.target.pos
	if ride and ride.post == "gunner":
		return ride.aim_point
	var c := get_viewport().get_camera_3d() if is_inside_tree() else null
	if c == null:
		return Vector3.INF
	var o := c.global_position
	var dir := -c.global_basis.z
	var t := 2.0
	var prev := o
	while t < MARK_REACH:
		var p := o + dir * t
		if p.y <= battle.ground_y(p):
			# refine between the last point above and this one
			var a := prev
			var b := p
			for i in 6:
				var m := (a + b) * 0.5
				if m.y <= battle.ground_y(m):
					b = m
				else:
					a = m
			b.y = battle.ground_y(b)
			return b
		prev = p
		t += 3.0 + t * 0.02
	return Vector3.INF


## MARK TARGET: smoke on it, and the squad knows who is there.
func mark_target(quiet := false) -> bool:
	var at := aim_point()
	if at == Vector3.INF:
		if not quiet:
			_say("AIM AT THE GROUND TO MARK A TARGET", 2.0)
		return false
	if smokes_left > 0 and not aboard():
		smokes_left -= 1
		SmokeMarker.pop(self, at, SmokeMarker.RED, 50.0)
	var n := _mark_at(at)
	var from := marine.pos
	var d := Vector3(at.x - from.x, 0, at.z - from.z)
	if not quiet:
		_say("TARGET MARKED: %s, %d M %s" % ["%d ENEMY" % n if n > 0 else "ENEMY POSITION", int(d.length()), RadioCalls._compass_word(d)], 3.0)
	return true


## The mark goes on `at`; the squad learns who is round it. Returns how many enemy.
func _mark_at(at: Vector3) -> int:
	mark = at
	mark_t = time
	var n := 0
	for e: SoldierBrain in battle.enemies_of(SoldierBrain.FRIENDLY):
		if e.alive() and e.pos.distance_to(at) < 45.0:
			battle.report_contact(SoldierBrain.FRIENDLY, e)
			n += 1
	return n


## DOOR GUN RUN: the transport circles the mark, door gunners on it.
func gun_run() -> void:
	if state in ["base", "rtb", "repair", "down", "wreck", "pickup_wait", "unload", "roping"]:
		_say("%s: UNABLE, %s" % [CALLSIGN, _state_word()], 2.5)
		return
	if not mark_target(true):
		_say("AIM AT THE TARGET TO CALL A GUN RUN", 2.0)
		return
	_say("%s: COPY, ROLLING IN WITH THE DOOR GUNS" % CALLSIGN, 3.0)
	if heli.guns.crew:
		heli.guns.crew.weapons_free = true
	_set_state("gun_run")


## GUNSHIP STRIKE: the escort gunship works over the mark.
func gunship_strike() -> void:
	if wingmen == null:
		return
	if not mark_target(true):
		_say("AIM AT THE TARGET TO CALL THE GUNSHIP", 2.0)
		return
	var who := wingmen.strike(mark, 100.0)
	if who == "":
		_say("NO GUNSHIP AVAILABLE", 2.0)
	else:
		_say("%s: COPY YOUR MARK, INBOUND HOT" % who, 3.0)


## REQUEST PICKUP: it comes and lands by him (on the yellow smoke he throws).
func request_pickup() -> void:
	if aboard():
		return
	if state == "wreck":
		_replacement()
		_set_state("base")
	if state == "down":
		_say("%s IS GOING DOWN" % CALLSIGN, 2.0)
		return
	var at := marine.pos + Basis(Vector3.UP, marine.view_yaw) * Vector3(0, 0, -30.0)
	at = best_spot(at, 80.0)
	lz = at
	_open_lz()
	if smokes_left > 0:
		smokes_left -= 1
		SmokeMarker.pop(self, marine.pos + Basis(Vector3.UP, marine.view_yaw) * Vector3(0, 0, -6.0), SmokeMarker.YELLOW, 70.0)
	var d := Vector2(lz.x - pilot.pos.x, lz.z - pilot.pos.z).length()
	var eta := int(d / maxf(pilot.max_speed * 0.8, 1.0)) + 10
	_say("%s: COPY PICKUP, I SEE YOUR SMOKE. %d SECONDS" % [CALLSIGN, eta], 3.5)
	_set_state("pickup_in")


## SQUAD: HOLD (radio): they stop where the leader stands and fight from there.
func squad_hold() -> void:
	squad_follow = false
	var lead := battle.leader_of(battle.local_squad())
	var at := lead.pos if lead else marine.pos
	battle.move_squad_to(at)
	battle.local_squad().has_objective = false
	squad_holding = true
	_say("SQUAD: HOLDING HERE", 2.0)


## From the door: land (or rope) him by the squad.
func _drop_me() -> void:
	var lead := battle.leader_of(battle.local_squad())
	var near := lead.pos if lead else _overwatch_point()
	lz = best_spot(near + (heli.global_position - near).normalized() * 60.0, 70.0)
	_open_lz()
	battle.keep_aboard.erase(marine.id)
	stay_aboard = false
	_drop_marine_only = true
	_say("%s: COPY, PUTTING YOU DOWN BY THE SQUAD" % CALLSIGN, 3.0)
	_set_state("rope_in" if insert_mode == "rope" else "approach")


## From the door: go and land for the squad.
func _pickup_squad(after: String) -> void:
	var lead := battle.leader_of(battle.local_squad())
	if lead == null:
		launch() if after == "next" else go_home()
		return
	after_pickup = after
	lz = best_spot(lead.pos + (heli.global_position - lead.pos).normalized() * 50.0, 80.0)
	_open_lz()
	_say("%s: GOING IN FOR THE SQUAD" % CALLSIGN, 3.0)
	_set_state("pickup_in")


func _on_site_captured(i: int) -> void:
	if not active:
		return
	captured += 1
	_say("%s SECURED. RADIO FOR A PICKUP AND THE NEXT OBJECTIVE" % battle.site_name(i).to_upper(), 5.0)


func _state_word() -> String:
	match state:
		"base": return "AT THE BASE"
		"rtb": return "RETURNING TO BASE"
		"repair": return "REPAIRING"
		"down", "wreck": return "SHOT DOWN"
		"pickup_wait", "unload": return "ON THE GROUND"
		"roping": return "HOLDING FOR THE ROPES"
	return "BUSY"


## One line about the transport for the HUD.
func transport_line() -> String:
	if walking and heli.fm.crashed:
		return "YOUR AIRCRAFT: DESTROYED"
	if walking:
		return "YOUR AIRCRAFT: PARKED, %s" % RadioMarkHud._dist(_cockpit_distance())
	var here := marine.pos
	var d := Vector2(here.x - pilot.pos.x, here.z - pilot.pos.z).length()
	match state:
		"base":
			if aboard() and time < LAUNCH_AFTER + 5.0:
				return "%s: LIFTING IN %d S" % [CALLSIGN, maxi(0, int(LAUNCH_AFTER - state_t))]
			return "%s: AT THE BASE" % CALLSIGN
		"inbound":
			var dl := Vector2(lz.x - pilot.pos.x, lz.z - pilot.pos.z).length()
			return "%s: INBOUND, LZ %s" % [CALLSIGN, RadioMarkHud._dist(dl)]
		"approach": return "%s: LANDING" % CALLSIGN
		"rope_in": return "%s: COMING TO THE HOVER" % CALLSIGN
		"roping": return "%s: FAST-ROPING" % CALLSIGN
		"unload": return "%s: ON THE GROUND, TROOPS OUT" % CALLSIGN
		"overwatch": return "%s: OVERWATCH%s" % [CALLSIGN, "" if aboard() else ", " + RadioMarkHud._dist(d)]
		"gun_run": return "%s: GUN RUN ON THE MARK" % CALLSIGN
		"pickup_in": return "%s: INBOUND FOR PICKUP, %s" % [CALLSIGN, RadioMarkHud._dist(d)]
		"pickup_wait": return "%s: ON THE GROUND %d M, GET IN" % [CALLSIGN, int(_door_distance())] if not aboard() else "%s: BOARDING" % CALLSIGN
		"rtb": return "%s: RTB" % CALLSIGN
		"repair": return "%s: REPAIRING AT THE BASE" % CALLSIGN
		"down": return "%s: GOING DOWN" % CALLSIGN
		"wreck": return "%s: DOWN. REQUEST PICKUP FOR A NEW ONE" % CALLSIGN
	return CALLSIGN


func objective_line() -> String:
	if objective < 0:
		return "" if walking else "NO OBJECTIVE"
	var sp := battle.site_position(objective)
	var d := Vector3(sp.x - marine.pos.x, 0, sp.z - marine.pos.z)
	var left := battle._enemies_left(objective)
	var nm := battle.site_name(objective).to_upper()
	if nm != "OBJECTIVE":
		nm = "OBJECTIVE " + nm
	if not battle.site_open(objective):
		return "%s: SECURED" % nm
	return "%s: %s %s, %d ENEMY" % [nm, RadioMarkHud._dist(d.length()), RadioCalls._compass_word(d), left]


func squad_line() -> String:
	var up := 0
	var hurt := 0
	var dead := 0
	for s: SoldierBrain in battle.soldiers:
		if s == marine or s.team != SoldierBrain.FRIENDLY or battle.squad_of.get(s.id, -1) != 0 or battle.group_of.get(s.id, "") != "squad":
			continue
		if s.is_dead():
			dead += 1
		elif s.state == SoldierBrain.State.WOUNDED or s.wounded:
			hurt += 1
		else:
			up += 1
	return "SQUAD %d FIT%s%s%s" % [up, ", %d HURT" % hurt if hurt else "", ", %d KIA" % dead if dead else "",
		"  (FOLLOWING YOU)" if squad_follow else ("  (HOLDING)" if squad_holding else "")]


## Marks for RadioMarkHud: the transport, the LZ, the objective, the mark.
func hud_marks() -> Array:
	var out := []
	if marine == null or result != "":
		return out
	if jumping():
		return para.marks()
	if not aboard():
		out.append({"at": transport_at(), "label": "YOUR AIRCRAFT" if walking else CALLSIGN, "colour": Color(0.55, 1.0, 0.6)})
	if ride and ride.called:
		out.append({"at": ride.called.pos, "label": ride.called.display_name(), "colour": Color(0.55, 0.85, 1.0)})
	if lz != Vector3.INF and state in ["inbound", "approach", "rope_in", "pickup_in", "pickup_wait"]:
		out.append({"at": lz, "label": "LZ" if state != "pickup_in" and state != "pickup_wait" else "PICKUP", "colour": SmokeMarker.YELLOW})
	if objective >= 0 and battle.site_open(objective):
		out.append({"at": battle.site_position(objective), "label": battle.site_name(objective).to_upper(), "colour": Color(1.0, 0.55, 0.3)})
	if mark != Vector3.INF and time - mark_t < 90.0:
		out.append({"at": mark, "label": "MARK", "colour": SmokeMarker.RED})
	return out


func _say(text: String, seconds: float) -> void:
	if text != "":
		battle._say(text, seconds)


func _say_once(key: String, text: String, seconds: float) -> void:
	if _said.has(key):
		return
	_said[key] = true
	_say(text, seconds)
