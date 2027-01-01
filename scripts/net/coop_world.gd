class_name CoopWorld
extends Node
## Co-op in the game world: everyone flies their own helicopter; the host's game runs the battle.
##
## Each player's game flies its own aircraft (so it answers the controls with no network delay)
## and sends its state 20 times a second. The others draw it as a remote Helicopter, played back
## a little in the past through a SnapshotBuffer so it moves smoothly.
##
## The host's game is the only one that runs the soldiers, vehicles and enemy fire. It sends a
## battle snapshot 10 times a second (changed soldiers, every vehicle, enemies left per site) and
## the events in between (shots, tracers, blasts, radio calls). Clients run a mirror Battlefield
## that only draws and plays these.
##
## A player may also ride as another's gunner: CoopCrew. His `heli` is then that pilot's aircraft.
##
## Weapons: every game fires its own door-gun rounds and rockets for real on its screen and sends
## them on. The host fires a copy of each in its world, and those copies do the damage. Enemy
## rounds aimed at another player's aircraft are traced on the host and sent to that player,
## whose own damage model works out what they hit.
##
## Homing missiles: flown by the host. The player one is fired at gets the launch warning and its
## distance, so their warner and AUTO flares work as in single player; flares thrown by anyone are
## thrown from their aircraft in every game, and the host's copies are the ones that draw missiles
## off. Clients draw the host's missiles.

const SEND_HZ := 20.0
const WORLD_HZ := 10.0
const FULL_EVERY := 20               # world snapshots between full ones (the rest: only changes)
const MAX_FIRE_PER_MSG := 64
const FIRE_TRUST_RADIUS := 40.0      # a round must start this close to the shooter's aircraft

var world: Node3D
var heli: Helicopter
var battle: Battlefield
var bullets: Bullets                 # our door-gun rounds
var remote_bullets: Bullets          # the other players' rounds (on the host they do damage)
var air_defense: AirDefense
var audio: GameAudio
var controls: TouchControls

var puppets := {}                    # peer id -> Helicopter (remote); our pilot's is `heli` itself
var crew: CoopCrew
## Give this game's player what a pilot has (world.gd), when he takes over from his pilot.
var make_pilot: Callable
var buffers := {}                    # peer id -> SnapshotBuffer
var _send_t := 0.0
var _world_t := 0.0
var _world_tick := 0
var _fire_out := PackedVector3Array()   # at, dir, carrier vel per round
var _fire_tracer := PackedByteArray()
var _rockets_out := false
var _events: Array = []              # host: unreliable events for the clients
var _events_rel: Array = []          # host: reliable ones
var _houses := {}                    # host: the same for the towns' houses
var _buildings := {}                 # host: structure ids hit since the last events went out
var _sent_sig := {}                  # host: soldier id -> what we last sent
var _blast_origin := 0               # host: whose rocket made the blast being applied
var _hud_t := 0.0
var _seen_rounds: EnemyRounds        # client: the host's enemy tracer rounds, drawn here
var _seen_missiles: EnemyMissiles    # client: the host's homing missiles, drawn here
var _threat_t := 0.0                 # client: seconds until a missile we hear no more of counts as gone
var _threatened := {}                # host: peer id -> true while a missile is homing on them
var _missiles_out := false           # host: the clients have missiles to draw
const THREAT_TIMEOUT := 1.0
var _radars_out := {}                # host: peer id -> true while they have radars on their scope
var _radar_t := 0.0                  # client: the same time-out for the radars
var _bent_sent := 0                  # blows on our airframe the others know of
var _jam_sent := [false, false]      # radar jammer, infrared jammer as the others know them


func setup(w: Node3D, h: Helicopter, b: Battlefield, local_bullets: Bullets, ad: AirDefense, au: GameAudio, c: TouchControls) -> void:
	world = w
	heli = h
	battle = b
	bullets = local_bullets
	air_defense = ad
	audio = au
	controls = c

	process_priority = -10       # the aircraft are where they are before anything looks at or out of them
	remote_bullets = Bullets.new()
	remote_bullets.name = "RemoteBullets"
	remote_bullets.ground_height = Callable(world, "ground_height")
	remote_bullets.hit_test = func(a: Vector3, to: Vector3) -> bool:
		# the round came from back along its path (another player's door gun)
		var back := a - (to - a).normalized() * 150.0 if a.distance_squared_to(to) > 1e-6 else a
		return battle.bullet_step(a, to, back)
	remote_bullets.explode = battle.small_blast     # another Gazelle's 20 mm shells (host: the damage)
	remote_bullets.impact = battle.round_impact
	world.add_child(remote_bullets)

	bullets.fired.connect(_on_local_round)
	heli.rockets.fired.connect(func(_at: Vector3) -> void: _rockets_out = true)
	heli.flares.dispensed.connect(func(_at: Vector3) -> void:
		NetSession.session().send(0 if NetSession.session().is_host else 1, [NetProto.FLARES, NetSession.session().my_id()]))
	heli.radar.chaff_thrown.connect(func() -> void:
		NetSession.session().send(0 if NetSession.session().is_host else 1, [NetProto.CHAFF, NetSession.session().my_id()]))
	if battle.mirror:
		_seen_missiles = EnemyMissiles.new()
		_seen_missiles.name = "MirrorMissiles"
		world.add_child(_seen_missiles)
		heli.rockets.blast = battle.blast_at       # our rockets' fireballs; the host does the damage
		battle.mirror_aircraft = _heli_of_slot
		var flies := NetSession.session().pilot_of(NetSession.session().my_id())
		battle.mirror_slot = _slot_of(flies) if flies != 0 else NetSession.session().my_slot()
		# our squad lives in the host's game: DROP / PICK UP, the FOB and cabin hits go there
		battle.order_requested.connect(func(what: String) -> void:
			NetSession.session().send(1, [NetProto.ORDER, what]))
		battle.replenish_requested.connect(func(base: Vector3, radius: float) -> void:
			NetSession.session().send(1, [NetProto.REPLENISH, base, radius]))
		battle.passenger_hit_requested.connect(func() -> void:
			NetSession.session().send(1, [NetProto.PAX_HIT]))
	else:
		battle.shot.connect(func(at: Vector3, role: String, team: int) -> void:
			_events.append([NetProto.E_SHOT, at, NetProto.role_index(role), team]))
		battle.rocket.connect(func(at: Vector3, team: int) -> void:
			_events.append([NetProto.E_ROCKET, at, team]))
		battle.tracer.connect(func(from: Vector3, to: Vector3, round_id: String) -> void:
			_events.append([NetProto.E_TRACER, from, to, Ballistics.index_of(round_id)]))
		if air_defense:
			air_defense.rounds.fired.connect(func(from: Vector3, vel: Vector3, round_id: String) -> void:
				_events.append([NetProto.E_ROUND, from, vel, Ballistics.index_of(round_id)]))
		battle.blast.connect(func(at: Vector3) -> void:
			_events_rel.append([NetProto.E_BLAST, at, _blast_origin]))
		battle.announced.connect(func(text: String) -> void:
			_events_rel.append([NetProto.E_SAID, text]))
		if battle.destructibles:
			# walls and buildings hit: their hit points go out with the next events
			battle.destructibles.state_changed.connect(func(sid: int) -> void:
				_buildings[sid] = true)
			if battle.destructibles.towns:
				battle.destructibles.towns.house_hit.connect(func(id: int) -> void:
					_houses[id] = true)
		# each pilot hears about their own squad only
		battle.squad_said.connect(func(peer: int, text: String, seconds: float) -> void:
			NetSession.session().send(peer, [NetProto.SAY, text, seconds]))
		battle.aid_stations.clear()
		for p: Vector3 in NetSession.SPAWNS:
			battle.aid_stations.append(p)
		if air_defense:
			air_defense.targets = [heli]

	crew = CoopCrew.new(self)
	NetSession.session().message.connect(_on_message)
	NetSession.session().players_changed.connect(_sync_players)
	_sync_players()
	var others := NetSession.session().players.size() - 1
	controls.show_message("CO-OP: %s, %d other pilot%s" % [_my_name(), others, "" if others == 1 else "s"], 4.0)


func _exit_tree() -> void:
	if NetSession.session().message.is_connected(_on_message):
		NetSession.session().message.disconnect(_on_message)
	if NetSession.session().players_changed.is_connected(_sync_players):
		NetSession.session().players_changed.disconnect(_sync_players)


func _my_name() -> String:
	return str(NetSession.session().players.get(NetSession.session().my_id(), {}).get("name", "PILOT"))


# --- players come and go -------------------------------------------------------------------------
func _sync_players() -> void:
	if not NetSession.session().active:
		return
	var net := NetSession.session()
	var me := net.my_id()
	if net.players.has(me) and net.pilot_of(me) != crew.pilot and _heir_of(crew.pilot) == 0:
		_change_seat()
		return
	# a pilot who left: his gunner flies on in the same aircraft
	for id in puppets.keys():
		if not net.players.has(id):
			var heir := _heir_of(id)
			if heir == me and id == crew.pilot:
				_take_over(id)
			elif heir != 0 and heir != me:
				_hand_on(id, heir)
	for id in net.players:
		if id != me and net.pilot_of(id) == 0 and not puppets.has(id):
			_add_puppet(id, net.players[id])
	for id in puppets.keys():
		if not net.players.has(id) or net.pilot_of(id) != 0:
			_remove_puppet(id)
	crew.sync()


## Who took over the aircraft of the player `id`, who left (0 = nobody).
func _heir_of(id: int) -> int:
	var net := NetSession.session()
	if id == 0 or net.players.has(id):
		return 0
	for p in net.players:
		if int(net.players[p].get("took", 0)) == id:
			return p
	return 0


func _slot_of(id: int) -> int:
	return int(NetSession.session().players.get(id, {}).get("slot", 0))


## We are to sit somewhere else: the world loads again round our new seat (clients only).
func _change_seat() -> void:
	NetSession.session().players_changed.disconnect(_sync_players)
	if NetSession.session().change_scenes:
		get_tree().change_scene_to_file.call_deferred(NetSession.GAME_SCENE)


## Our pilot left: we fly now, from where the aircraft is.
func _take_over(old: int) -> void:
	var net := NetSession.session()
	puppets.erase(old)
	buffers.erase(old)
	_threatened.erase(old)
	_radars_out.erase(old)
	for c: Dictionary in heli.remote_round.get_connections() + heli.remote_missile.get_connections() + heli.cabin_doors_requested.get_connections():
		(c["signal"] as Signal).disconnect(c["callable"])
	heli.spawn = net.spawn_point(net.my_slot())
	heli.take_controls()
	_bent_sent = -1
	if battle.mirror:
		battle.mirror_slot = net.my_slot()
		heli.rockets.blast = battle.blast_at
	else:
		battle.hand_squad(int(heli.get_meta("slot", -1)), 0, 0)
	crew.take_over()
	if make_pilot.is_valid():
		make_pilot.call()
	controls.show_message("YOUR PILOT LEFT: YOU HAVE THE CONTROLS", 5.0)


## Another pilot left and his gunner `heir` flies on: the same aircraft, another owner.
func _hand_on(old: int, heir: int) -> void:
	var h: Helicopter = puppets[old]
	puppets.erase(old)
	buffers.erase(old)
	puppets[heir] = h
	buffers[heir] = SnapshotBuffer.new()
	_threatened.erase(old)
	_radars_out.erase(old)
	if not battle.mirror:
		battle.hand_squad(int(h.get_meta("slot", -1)), _slot_of(heir), heir)
	h.set_meta("slot", _slot_of(heir))
	h.set_meta("peer", heir)
	if h.has_node("NameTag"):
		(h.get_node("NameTag") as Label3D).text = NetSession.session().name_of(heir)
	if h == heli:
		crew.pilot = heir
		battle.mirror_slot = _slot_of(heir)
	controls.show_message("%s FLIES ON FOR THE PILOT WHO LEFT" % NetSession.session().name_of(heir), 3.0)


func _add_puppet(id: int, info: Dictionary) -> void:
	if id == crew.pilot:
		_board(id, info)
		return
	var h := Helicopter.new()
	h.remote = true
	h.def = AircraftDef.by_id(str(info.get("aircraft", AircraftDef.DEFAULT)))
	h.spawn = NetSession.session().spawn_point(int(info.get("slot", 1)))
	h.name = "Pilot_%d" % id
	h.visible = false                # until its first state arrives
	world.add_child(h)
	h.fm.ground_height = Callable(world, "ground_height")
	h.rockets.ground_height = Callable(world, "ground_height")
	if not battle.mirror:
		battle.other_aircraft.append(h)
		if air_defense:
			air_defense.targets.append(h)
	_wire(h, id, info)
	var tag := Label3D.new()
	tag.name = "NameTag"
	tag.text = str(info.get("name", "PILOT"))
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.fixed_size = true
	tag.pixel_size = 0.0012
	tag.font_size = 28
	tag.outline_size = 8
	tag.no_depth_test = true
	tag.modulate = Color(0.55, 0.85, 1.0)
	tag.position = Vector3(0, 5.5, 0)
	h.add_child(tag)
	if audio:
		audio.add_remote_aircraft(h)
	puppets[id] = h
	buffers[id] = SnapshotBuffer.new()
	if controls:
		controls.show_message("%s JOINED (%s)" % [tag.text, h.def.display_name.to_upper()], 3.0)


## What another player's aircraft means to this game: whose rockets it fires, and on the host its
## squad and who hears about the rounds and missiles at it (the peer in its meta: it can change hands).
func _wire(h: Helicopter, id: int, info: Dictionary) -> void:
	h.set_meta("slot", int(info.get("slot", 1)))
	h.set_meta("peer", id)
	if battle.mirror:
		h.rockets.blast = Callable()    # the host sends the blast
		return
	h.rockets.blast = func(at: Vector3, r: float, dmg: float, from: Vector3) -> void:
		if h.remote:
			blast_for(int(h.get_meta("peer")), at, r, dmg, from)
		else:
			battle.blast_at(at, r, dmg, from)
	# their own squad, riding in their cabin; the doors open on their screen when it gets out
	h.cabin_doors_requested.connect(func(open: bool) -> void:
		NetSession.session().send(int(h.get_meta("peer")), [NetProto.DOORS, open]))
	battle.add_squad(int(info.get("slot", 1)), h, id)
	h.remote_round.connect(func(lf: Vector3, ld: Vector3, dmg: float, rid: String, speed: float) -> void:
		NetSession.session().send(int(h.get_meta("peer")), [NetProto.ROUND, lf, ld, dmg, Ballistics.index_of(rid), speed]))
	h.remote_missile.connect(func(from: Vector3, radar_led: bool) -> void:
		NetSession.session().send(int(h.get_meta("peer")), [NetProto.LAUNCH, from, from.distance_to(h.global_position), radar_led]))


## We ride with this pilot: their aircraft is our own `heli`, moved by their states.
func _board(id: int, info: Dictionary) -> void:
	_wire(heli, id, info)
	puppets[id] = heli
	buffers[id] = SnapshotBuffer.new()


## Host: a blast that is `id`'s doing (his own game shows it already).
func blast_for(id: int, at: Vector3, r: float, dmg: float, from: Vector3) -> void:
	_blast_origin = id
	battle.blast_at(at, r, dmg, from)
	_blast_origin = 0


## The aircraft the player `id` is in: his own, or the one he is a gunner in. Null if there is none.
func aircraft_of(id: int) -> Helicopter:
	var net := NetSession.session()
	var who := net.pilot_of(id) if net.pilot_of(id) != 0 else id
	return heli if who == net.my_id() else puppets.get(who)


func _remove_puppet(id: int) -> void:
	var h: Helicopter = puppets[id]
	puppets.erase(id)
	buffers.erase(id)
	_threatened.erase(id)
	_radars_out.erase(id)
	battle.other_aircraft.erase(h)
	if not battle.mirror:
		battle.remove_squad(int(h.get_meta("slot", -1)))
	if air_defense:
		air_defense.targets.erase(h)
	if controls:
		controls.show_message("%s LEFT" % h.get_node("NameTag").text if h.has_node("NameTag") else "A PILOT LEFT", 3.0)
	h.queue_free()


## The aircraft flown by the player in `slot` (riders in its cabin sit there), or null.
func _heli_of_slot(slot: int) -> Helicopter:
	if slot == NetSession.session().my_slot():
		return heli
	for h: Helicopter in puppets.values():
		if int(h.get_meta("slot", -1)) == slot:
			return h
	return null


# --- every frame ---------------------------------------------------------------------------------
func _now() -> float:
	return Time.get_ticks_usec() / 1000000.0


func _process(_dt: float) -> void:
	var now := _now()
	for id in puppets:
		var st: Dictionary = (buffers[id] as SnapshotBuffer).sample(now)
		if not st.is_empty():
			_apply_state(puppets[id], st)


func _physics_process(dt: float) -> void:
	if not NetSession.session().active:
		return
	crew.step(dt)
	_send_t -= dt
	if _send_t <= 0.0:
		_send_t += 1.0 / SEND_HZ
		if not heli.riding:
			_send_own_state()
			_send_jammers()
		_flush_fire()
		if NetSession.session().is_host:
			_flush_events()
	if NetSession.session().is_host:
		_world_t -= dt
		if _world_t <= 0.0:
			_world_t += 1.0 / WORLD_HZ
			_send_world()
			_send_missiles()
			_send_radars()
	else:
		if _radar_t > 0.0:
			_radar_t -= dt
			if _radar_t <= 0.0:
				heli.radar.hear("battle", [])
		if _threat_t > 0.0:
			_threat_t -= dt
			if _threat_t <= 0.0:
				_set_threat(INF)
		if _seen_missiles:
			_seen_missiles.mirror_step(dt)


func _send_own_state() -> void:
	var fm := heli.fm
	var bent: Array = heli.fx.wreck.blows if heli.fx and heli.fx.wreck else []
	if bent.size() != _bent_sent:
		_bent_sent = bent.size()
		NetSession.session().send(0 if NetSession.session().is_host else 1, [NetProto.BENT, NetSession.session().my_id(), bent.duplicate()])
	var flags := 0
	if fm.engine_on: flags |= NetProto.F_ENGINE
	if fm.on_ground: flags |= NetProto.F_GROUND
	if fm.crashed: flags |= NetProto.F_CRASHED
	if heli.lights_on: flags |= NetProto.F_LIGHTS
	var guns := {"L": Vector2.ZERO, "R": Vector2.ZERO}
	for side in heli.guns.guns:
		var g: DoorGunner = heli.guns.guns[side]
		guns[side] = Vector2(g.yaw, g.pitch)
		if g.firing:
			flags |= NetProto.F_GUN_L if side == "L" else NetProto.F_GUN_R
	var broken := heli.blades_broken()
	if broken.x: flags |= NetProto.F_MAIN_BROKEN
	if broken.y: flags |= NetProto.F_TAIL_BROKEN
	var bytes := NetProto.write_aircraft({"pos": fm.pos, "rot": fm.basis.get_rotation_quaternion(), "vel": fm.vel,
		"rpm": fm.rpm, "collective": fm.collective, "cyclic": fm.cyclic, "pedals": fm.pedals,
		"flags": flags, "doors": heli.door_bits(), "gun_l": guns["L"], "gun_r": guns["R"]})
	NetSession.session().send(0 if NetSession.session().is_host else 1, [NetProto.AC, NetSession.session().my_id(), _now(), bytes], false)


func _apply_state(h: Helicopter, st: Dictionary) -> void:
	var fm := h.fm
	fm.pos = st["pos"]
	fm.basis = Basis(st["rot"] as Quaternion)
	fm.vel = st["vel"]
	fm.rpm = st["rpm"]
	fm.collective = st["collective"]
	fm.cyclic = st["cyclic"]
	fm.pedals = st["pedals"]
	var f: int = st["flags"]
	fm.engine_on = f & NetProto.F_ENGINE != 0
	fm.on_ground = f & NetProto.F_GROUND != 0
	fm.torque = fm.steady_torque()
	fm.crashed = f & NetProto.F_CRASHED != 0
	h.lights_on = f & NetProto.F_LIGHTS != 0
	h.set_door_bits(st["doors"])
	var gl: Vector2 = st["gun_l"]
	var gr: Vector2 = st["gun_r"]
	h.remote_guns = {"L": [gl.x, gl.y, f & NetProto.F_GUN_L != 0], "R": [gr.x, gr.y, f & NetProto.F_GUN_R != 0]}
	h.set_blades_broken(f & NetProto.F_MAIN_BROKEN != 0, f & NetProto.F_TAIL_BROKEN != 0)
	h.global_transform = Transform3D(fm.basis, fm.pos)
	h.visible = true


# --- weapons -------------------------------------------------------------------------------------
## Each round goes out as at, muzzle velocity vector (dir * speed), carrier velocity, and one
## byte: bit 0 tracer, the rest the cartridge (Ballistics.ORDER index).
func _on_local_round(at: Vector3, dir: Vector3, carrier_vel: Vector3, tracer: bool, round_id: String, muzzle_velocity: float) -> void:
	if _fire_tracer.size() >= MAX_FIRE_PER_MSG * 4:
		return
	_fire_out.append(at)
	_fire_out.append(dir * muzzle_velocity)
	_fire_out.append(carrier_vel)
	_fire_tracer.append((1 if tracer else 0) | (Ballistics.index_of(round_id) << 1))


func _flush_fire() -> void:
	if not _fire_tracer.is_empty():
		NetSession.session().send(0 if NetSession.session().is_host else 1, [NetProto.FIRE, NetSession.session().my_id(), _fire_out, _fire_tracer], false)
		_fire_out = PackedVector3Array()
		_fire_tracer = PackedByteArray()
	if _rockets_out:
		_rockets_out = false
		NetSession.session().send(0 if NetSession.session().is_host else 1, [NetProto.ROCKETS, NetSession.session().my_id()])


## Another player's rounds: fly them here too. On the host these hit soldiers and vehicles.
func _fire_remote(shooter: int, pts: PackedVector3Array, tracers: PackedByteArray) -> void:
	var net := NetSession.session()
	var h := aircraft_of(shooter)
	var gunner := net.pilot_of(shooter) == net.my_id()      # ours: we see his tracers leave our own gun already
	if gunner and not net.is_host:
		return
	# in a gunner's game the aircraft is drawn a moment in the past: his pilot's rounds leave it there
	var back := (buffers[shooter] as SnapshotBuffer).delay if h == heli and heli.riding and not net.is_host and buffers.has(shooter) else 0.0
	var n := mini(tracers.size(), pts.size() / 3)
	n = mini(n, MAX_FIRE_PER_MSG)
	for i in n:
		var at := pts[i * 3]
		# on the host, rounds that start far from the shooter's aircraft are ignored
		if NetSession.session().is_host and h and at.distance_to(h.global_position) > FIRE_TRUST_RADIUS + h.fm.vel.length() * 0.3:
			continue
		var mv := pts[i * 3 + 1]
		var speed := clampf(mv.length(), 50.0, 1200.0)
		remote_bullets.fire(at - pts[i * 3 + 2] * back, mv.normalized(), pts[i * 3 + 2], tracers[i] & 1 != 0 and not gunner, Ballistics.id_at(tracers[i] >> 1), speed)


func _rockets_remote(shooter: int) -> void:
	var h: Helicopter = puppets.get(shooter)
	if h == null or not h.rockets.has_rockets():
		return
	h.rockets.rearm()
	h.rockets.fire_pair()


## Host: every missile in the air for the clients to draw, and to each player one is homing on,
## how far off it is.
func _send_missiles() -> void:
	if air_defense == null or NetSession.session().players.size() < 2:
		return
	var logic := air_defense.missiles.logic
	for id: int in puppets:
		var h: Helicopter = puppets[id]
		var m := INF if h.fm.crashed else logic.incoming(h.get_instance_id(), h.global_position)
		if m != INF:
			_threatened[id] = true
			NetSession.session().send(id, [NetProto.THREAT, m, logic.incoming_at(h.get_instance_id(), h.global_position)], false)
		elif _threatened.erase(id):
			NetSession.session().send(id, [NetProto.THREAT, -1.0])
	if logic.missiles.is_empty() and not _missiles_out:
		return
	_missiles_out = not logic.missiles.is_empty()
	var ids := PackedInt32Array()
	var pts := PackedVector3Array()
	for m in logic.missiles:
		ids.append(int(m["id"]))
		pts.append(m["pos"])
		pts.append(m["vel"])
	NetSession.session().send(0, [NetProto.MISSILES, ids, pts], not _missiles_out)


## What our receiver calls the radar of vehicle `id`.
func _radar_tag(id: int) -> String:
	for v: VehicleBrain in battle.motor_pool.vehicles if battle and battle.motor_pool else []:
		if v.id == id:
			return v.radar_tag()
	return "23"


## Host: to each player with a warning receiver, the radars it hears (AirDefense worked them out).
func _send_radars() -> void:
	for id: int in puppets:
		var ids := PackedInt32Array()
		var pts := PackedVector3Array()
		var levels := PackedByteArray()
		for r: Dictionary in (puppets[id] as Helicopter).radar.contacts():
			ids.append(int(r["id"]))
			pts.append(r["pos"])
			levels.append(int(r["level"]))
		if not ids.is_empty():
			_radars_out[id] = true
			NetSession.session().send(id, [NetProto.RADARS, ids, pts, levels], false)
		elif _radars_out.erase(id):
			NetSession.session().send(id, [NetProto.RADARS, ids, pts, levels])


## Everyone's game hears when our jammers go on or off: the host's radars and missiles heed them.
func _send_jammers() -> void:
	var now := [heli.radar.jamming(), heli.radar.ir_jamming()]
	if now != _jam_sent:
		_jam_sent = now
		NetSession.session().send(0 if NetSession.session().is_host else 1, [NetProto.JAMMERS, NetSession.session().my_id(), now[0], now[1]])


## Client: the nearest missile homing on us is `metres` away, at `where` (INF = none).
func _set_threat(metres: float, where := Vector3.INF) -> void:
	heli.incoming_missile_at = where
	heli.incoming_missile_m = metres
	heli.flares.threat_m = metres
	_threat_t = THREAT_TIMEOUT if metres != INF else 0.0


# --- the battle (host) ---------------------------------------------------------------------------
func _send_world() -> void:
	if NetSession.session().players.size() < 2:
		return
	_world_tick += 1
	var full := _world_tick % FULL_EVERY == 1
	var list := []
	for s in battle.soldiers:
		var d := _soldier_record(s)
		var sig := [Vector3i((d["pos"] as Vector3) * 20.0), d["state"], int(float(d["facing"]) * 20.0),
			d["crouched"], d["moving"], d["firing"], d["wounded"], d["carried"], d["vehicle"], d["seat"], d["squad"], d["replaced"], d["act"]]
		if full or _sent_sig.get(s.id) != sig:
			_sent_sig[s.id] = sig
			list.append(d)
	var vehicles := []
	if battle.motor_pool:
		for v in battle.motor_pool.vehicles:
			vehicles.append({"id": v.id, "team": v.team, "kind": v.kind, "pos": v.pos, "heading": v.heading,
				"speed": v.speed, "destroyed": v.destroyed})
	var left := []
	for i in battle.site_count():
		left.append(battle._enemies_left(i))
	NetSession.session().send(0, [NetProto.WORLD, _now(), NetProto.write_soldiers(list), NetProto.write_vehicles(vehicles), left], false)


func _soldier_record(s: SoldierBrain) -> Dictionary:
	var act := s.exit_act()
	var d := {"id": s.id, "team": s.team, "role": s.role, "state": s.state, "pos": s.pos, "facing": s.facing,
		"crouched": s.crouched, "moving": s.moving, "firing": s.firing, "wounded": s.wounded,
		"carried": s.carried_by != null, "vehicle": -1, "seat": -1,
		"squad": int(battle.squad_of.get(s.id, -1)) if s.team == SoldierBrain.FRIENDLY else -1,
		"replaced": battle._replaced.has(s.id), "low_seat": s.low_seat, "low_roof": s.low_roof, "act": act[0], "act_a": act[1], "act_b": act[2]}
	if s.state == SoldierBrain.State.RIDING and battle._seat_of.has(s.id):
		# riders: the seat in their pilot's cabin, in that aircraft's frame (`seat` = its slot)
		var sq := battle.squad_for(s)
		var seats := sq.def().seats
		var si := int(battle._seat_of[s.id]) % maxi(seats.size(), 1)
		var seat: Vector3 = Vector3(0, 1.0, 0) if seats.is_empty() else seats[si]
		var yaws := sq.def().seat_yaws
		d["pos"] = seat
		d["facing"] = yaws[si] if si < yaws.size() else (PI * 0.5 if seat.x < 0 else -PI * 0.5)
		d["seat"] = sq.id
	elif s.vehicle:
		d["vehicle"] = s.vehicle.id
		d["seat"] = s.vehicle_seat
	return d


func _flush_events() -> void:
	if not _buildings.is_empty():
		for sid: int in _buildings:
			_events_rel.append([NetProto.E_BUILDING, sid, battle.destructibles.structure(sid).hp])
		_buildings.clear()
	if not _houses.is_empty():
		for id: int in _houses:
			_events_rel.append([NetProto.E_HOUSE, id, battle.destructibles.towns.hp(id)])
		_houses.clear()
	if not _events.is_empty():
		NetSession.session().send(0, [NetProto.EVENTS, _events], false)
		_events = []
	if not _events_rel.is_empty():
		NetSession.session().send(0, [NetProto.EVENTS, _events_rel])
		_events_rel = []


# --- receiving -----------------------------------------------------------------------------------
func _on_message(from: int, m: Array) -> void:
	if crew.receive(from, m):
		return
	match String(m[0]):
		NetProto.AC:
			if m.size() < 4:
				return
			var who := int(m[1]) if not NetSession.session().is_host else from     # the host knows who sent it
			if who == NetSession.session().my_id() or not buffers.has(who):
				return
			var st := NetProto.read_aircraft(m[3])
			if st.is_empty():
				return
			(buffers[who] as SnapshotBuffer).push(float(m[2]), _now(), st)
			if NetSession.session().is_host:
				NetSession.session().send_all_but(from, [NetProto.AC, from, m[2], m[3]], false)
		NetProto.FIRE:
			if m.size() < 4 or not (m[2] is PackedVector3Array) or not (m[3] is PackedByteArray):
				return
			var who := int(m[1]) if not NetSession.session().is_host else from
			if who == NetSession.session().my_id():
				return
			_fire_remote(who, m[2], m[3])
			if NetSession.session().is_host:
				NetSession.session().send_all_but(from, [NetProto.FIRE, from, m[2], m[3]], false)
		NetProto.ROCKETS:
			var who := int(m[1]) if not NetSession.session().is_host and m.size() > 1 else from
			if who == NetSession.session().my_id():
				return
			_rockets_remote(who)
			if NetSession.session().is_host:
				NetSession.session().send_all_but(from, [NetProto.ROCKETS, from])
		NetProto.FLARES:
			var who := int(m[1]) if not NetSession.session().is_host and m.size() > 1 else from
			if who == NetSession.session().my_id() or not puppets.has(who):
				return
			(puppets[who] as Helicopter).flares.throw_copy()
			if NetSession.session().is_host:
				NetSession.session().send_all_but(from, [NetProto.FLARES, from])
		NetProto.BENT:
			var who := int(m[1]) if not NetSession.session().is_host and m.size() > 1 else from
			if m.size() < 3 or not (m[2] is Array) or who == NetSession.session().my_id() or not puppets.has(who):
				return
			var blows := NetProto.clean_blows(m[2])
			var theirs := (puppets[who] as Helicopter).fx
			if theirs:
				theirs.show_blows(blows)
			if NetSession.session().is_host:
				NetSession.session().send_all_but(from, [NetProto.BENT, from, blows])
		NetProto.LAUNCH:
			if not NetSession.session().is_host and m.size() >= 3 and m[1] is Vector3:
				_set_threat(float(m[2]), m[1])           # first, or AUTO thinks it is over already
				heli.missile_launched(m[1], m.size() > 3 and m[3] is bool and m[3])
		NetProto.THREAT:
			if not NetSession.session().is_host and m.size() >= 2:
				_set_threat(float(m[1]) if float(m[1]) >= 0.0 else INF, m[2] if m.size() > 2 and m[2] is Vector3 else Vector3.INF)
		NetProto.RADARS:
			if not NetSession.session().is_host and m.size() >= 4 and m[1] is PackedInt32Array and m[2] is PackedVector3Array and m[3] is PackedByteArray:
				var list := []
				for i in mini(m[1].size(), mini(m[2].size(), m[3].size())):
					list.append({"id": m[1][i], "pos": m[2][i], "tag": _radar_tag(m[1][i]), "level": clampi(m[3][i], 0, 2)})
				heli.radar.hear("battle", list)
				_radar_t = THREAT_TIMEOUT if not list.is_empty() else 0.0
		NetProto.JAMMERS, NetProto.CHAFF:
			var who := int(m[1]) if not NetSession.session().is_host and m.size() > 1 else from
			if who == NetSession.session().my_id() or not puppets.has(who):
				return
			var theirs := (puppets[who] as Helicopter).radar
			if m[0] == NetProto.CHAFF:
				theirs.copy_chaff()
			elif m.size() >= 4:
				theirs.jam_on = bool(m[2])
				theirs.ir_on = bool(m[3])
			if NetSession.session().is_host:
				var on := m.duplicate()
				on[1] = from
				NetSession.session().send_all_but(from, on)
		NetProto.MISSILES:
			if _seen_missiles and m.size() >= 3 and m[1] is PackedInt32Array and m[2] is PackedVector3Array:
				_seen_missiles.mirror(m[1], m[2])
		NetProto.WORLD:
			if not NetSession.session().is_host and m.size() >= 5:
				_apply_world(m)
		NetProto.EVENTS:
			if not NetSession.session().is_host and m.size() >= 2 and m[1] is Array:
				_apply_events(m[1])
		NetProto.ROUND:
			if not NetSession.session().is_host and m.size() >= 4:
				# round kind and speed (armour) came later: an older host sends neither
				_take_round(m[1], m[2], float(m[3]), Ballistics.id_at(int(m[4])) if m.size() >= 6 else "",
					float(m[5]) if m.size() >= 6 else 0.0)
		# squads: the pilots ask, the host's game does it
		NetProto.ORDER:
			var sq := battle.squad_of_peer(from) if NetSession.session().is_host else null
			if sq and m.size() >= 2 and str(m[1]) == "drop":
				battle.request_drop(sq)
			elif sq and m.size() >= 2 and str(m[1]) == "troops":
				# more troops from the FOB's barracks (the client checked it is landed there)
				var n := battle.request_troops(Battlefield.TROOP_REQUEST, sq)
				NetSession.session().send(from, [NetProto.SAY, FobService.troops_message(n, battle.free_seats(sq),
					sq.def().seats.size()), 3.0])
		NetProto.REPLENISH:
			var sq := battle.squad_of_peer(from) if NetSession.session().is_host else null
			if sq and m.size() >= 3 and m[1] is Vector3:
				var sent: Array = battle.replenish_squad(m[1], clampf(float(m[2]), 0.0, 300.0), sq)
				var parts := PackedStringArray()
				if sent[0] > 0:
					parts.append("%d REPLACEMENT%s" % [sent[0], "" if sent[0] == 1 else "S"])
				if sent[1] > 0:
					parts.append("%d BOARDING" % sent[1])
				if not parts.is_empty():
					NetSession.session().send(from, [NetProto.SAY, "FOB: " + ", ".join(parts), 3.0])
		NetProto.PAX_HIT:
			var sq := battle.squad_of_peer(from) if NetSession.session().is_host else null
			if sq:
				battle.hit_passenger(sq)
		NetProto.SAY:
			if not NetSession.session().is_host and m.size() >= 3:
				battle.said.emit(str(m[1]))         # the radio
				controls.show_message(str(m[1]), clampf(float(m[2]), 0.5, 8.0))
		NetProto.DOORS:
			if not NetSession.session().is_host and m.size() >= 2:
				heli.set_cabin_doors(bool(m[1]))


func _apply_world(m: Array) -> void:
	if battle.motor_pool and m[3] is PackedByteArray:
		for d in NetProto.read_vehicles(m[3]):
			battle.motor_pool.mirror_vehicle(d)
	if m[2] is PackedByteArray:
		for d in NetProto.read_soldiers(m[2]):
			battle.mirror_soldier(d)
	if m[4] is Array:
		battle.mirror_sites(m[4])


func _apply_events(list: Array) -> void:
	for e in list:
		if not (e is Array) or (e as Array).is_empty():
			continue
		match int(e[0]):
			NetProto.E_SHOT:
				battle.mirror_shot(e[1], NetProto.ROLES[clampi(int(e[2]), 0, NetProto.ROLES.size() - 1)], int(e[3]))
			NetProto.E_ROCKET:
				battle.mirror_rocket(e[1], int(e[2]))
			NetProto.E_TRACER:
				battle.mirror_tracer(e[1], e[2], Ballistics.id_at(int(e[3]) if e.size() > 3 else 0))
			NetProto.E_ROUND:
				if e.size() > 3 and e[1] is Vector3 and e[2] is Vector3:
					_mirror_rounds().fire(e[1], e[2], Ballistics.id_at(int(e[3])), 0.0, true, true)
			NetProto.E_BLAST:
				if int(e[2]) != NetSession.session().my_id():   # our own rockets' blasts are already on screen
					battle.blast_at(e[1], 0.0, 0.0, e[1])
					crew.end_copies(e[1])
			NetProto.E_SAID:
				battle.mirror_said(str(e[1]))
			NetProto.E_BUILDING:
				if battle.destructibles and e.size() > 2 and e[2] is PackedFloat32Array:
					battle.destructibles.apply_hp(int(e[1]), e[2])
			NetProto.E_HOUSE:
				if battle.destructibles and battle.destructibles.towns and e.size() > 2:
					battle.destructibles.towns.apply_hp(int(e[1]), float(e[2]))


## Client: the host's enemy tracer rounds fly here too, only to be seen (the host does the damage).
func _mirror_rounds() -> EnemyRounds:
	if _seen_rounds == null:
		_seen_rounds = EnemyRounds.new()
		_seen_rounds.name = "MirrorEnemyRounds"
		world.add_child(_seen_rounds)
		_seen_rounds.ground_height = func(p: Vector3) -> float: return CombatMath.ground_y(p.x, p.z)
		_seen_rounds.aircraft = func() -> Array:
			var out: Array = [heli]
			out.append_array(puppets.values())
			return out
	return _seen_rounds


## An enemy round the host saw cross our aircraft (in its frame): trace it through our damage model.
func _take_round(local_from: Variant, local_dir: Variant, dmg: float, round_id := "", speed := 0.0) -> void:
	if not (local_from is Vector3 and local_dir is Vector3):
		return
	var xf := heli.global_transform
	var r := heli.take_round(xf * (local_from as Vector3), xf.basis * (local_dir as Vector3), clampf(dmg, 0.0, 200.0), INF,
		round_id, clampf(speed, 0.0, 2000.0))
	if r["hit"] and heli.fx:
		heli.fx.spark(r["point"])
