class_name CoopCrew
extends RefCounted
## Two or more players in one helicopter: one flies, the others are its gunners.
##
## The pilot's game owns the aircraft as always (CoopWorld). In a gunner's game our `heli` is that
## same aircraft, drawn from the pilot's states (Helicopter.riding), and he works one gun or the
## sight in it with no network delay: his rounds and missiles are fired in his own game and sent
## on like any player's. Where he points his gun goes to the pilot's game, which moves the gun
## there, so every other game sees it in the aircraft's state.
##
## The pilot's game decides who has which seat ("L", "R" gun, "S" sight; first come), counts the
## ammunition, and tells its gunners all that and the aircraft's damage a few times a second.
##
## Also here, for everybody: guided missiles. Whoever fires one flies it; the others draw a copy
## flying to the same point, and the host does the damage where the real one goes off.

const GUN_HZ := 20.0
const SEATS_HZ := 5.0
const AIM_HZ := 10.0
const SILENT := 2.0                  # s without word from a gunner before his gun is free again
const MAX_ATGM := 16

var coop: CoopWorld
var heli: Helicopter
var controls: TouchControls
## The pilot we ride with (peer id), 0 = we fly.
var pilot := 0

# pilot's side
var _holders := {}                   # seat -> the gunner's peer id
var _counted := {}                   # gunner -> [rounds L, R, missiles] taken off our load so far
var _heard := {}                     # gunner -> seconds since his last word
var _aboard: Array = []              # our gunners
var _seats_t := 0.0
# gunner's side
var _missiles_fired := 0
var _gun_t := 0.0
var _was_crashed := false
var _seated := false
# missiles
var _aim_t := 0.0
var _aim := {}                       # peer id -> where his missiles are being guided to
var _live := {}                      # host: peer id -> missiles of his that have not gone off yet


func _init(c: CoopWorld) -> void:
	coop = c
	heli = c.heli
	controls = c.controls
	pilot = _net().pilot_of(_net().my_id())
	heli.missiles.fired.connect(func(_at: Vector3) -> void:
		if heli.missiles.copying:
			return
		_missiles_fired += 1
		_aim_t = 1.0 / AIM_HZ
		_tell([NetProto.ATGM, _net().my_id(), heli.missiles.aim_at()]))
	heli.missiles.exploded.connect(func(at: Vector3) -> void:
		if not _net().is_host:
			_tell([NetProto.BURST, _net().my_id(), at]))
	heli.damage_event.connect(func(e: Dictionary) -> void:
		if pilot == 0 and int(e.get("level", 0)) >= 2:
			_to_gunners([NetProto.CALL, _net().my_id(), str(e["text"])], true))
	heli.missile_warned.connect(func() -> void:
		if pilot == 0:
			_to_gunners([NetProto.CALL, _net().my_id(), "MISSILE LAUNCH"], true))
	controls.action.connect(func(id: String) -> void:
		if id == "seat":
			change_seat())
	var copies := TracersOnly.new()
	copies.name = "CrewTracers"
	copies.ground_height = Callable(coop.world, "ground_height")
	coop.world.add_child(copies)
	if pilot == 0:
		heli.guns.copies = copies


func _net() -> NetSession:
	return NetSession.session()


func _tell(msg: Array, reliable := true) -> void:
	_net().send(0 if _net().is_host else 1, msg, reliable)


## To the players riding with us (a client's words go through the host).
func _to_gunners(msg: Array, reliable: bool) -> void:
	if not _net().is_host:
		if not _aboard.is_empty():
			_net().send(1, msg, reliable)
		return
	for id: int in _aboard:
		_net().send(id, msg, reliable)


## The seats that go with a station: a gunship's sight and the gun it lays are one man's.
func _seats_of(station: String) -> Array:
	var laid := heli.guns.sight_side
	if laid != "" and station in ["S", laid]:
		return ["S", laid]
	return [] if station == "" else [station]


## Where we are ourselves: "L", "R", "S" (the sight) or "".
func my_station() -> String:
	return "S" if controls.sight_mode else heli.guns.station


## "P2" for PILOT 2.
func _short(id: int) -> String:
	return "P%d " % (int(_net().players.get(id, {}).get("slot", 0)) + 1)


# --- who is aboard ---------------------------------------------------------------------------
## The players changed (CoopWorld has sorted out the aircraft already).
func sync() -> void:
	var now := _net().crew_of(_net().my_id())
	for id: int in now:
		if id not in _aboard:
			controls.show_message("%s IS YOUR GUNNER" % _net().name_of(id), 3.0)
	for id: int in _aboard:
		if id not in now:
			_release(id)
			_counted.erase(id)
			_heard.erase(id)
	_aboard = now
	_seat_button()


func _release(id: int) -> void:
	for seat: String in _holders.keys():
		if _holders[seat] == id:
			_holders.erase(seat)
			heli.guns.taken.erase(seat)
			heli.guns.feeds.erase(seat)


## Our pilot has left and the host gave us the aircraft.
func take_over() -> void:
	pilot = 0
	_holders.clear()
	_counted.clear()
	heli.guns.copies = coop.world.get_node_or_null("CrewTracers") as Bullets


# --- changing seats in flight (clients) ----------------------------------------------------------
## Who we could be the gunner of now, 0 = nobody.
func _opening() -> int:
	var me := _net().my_id()
	var ids := _net().players.keys().filter(func(p: int) -> bool: return _net().can_join_crew(me, p))
	ids.sort_custom(func(a: int, b: int) -> bool: return int(_net().players[a]["slot"]) < int(_net().players[b]["slot"]))
	return 0 if ids.is_empty() else ids[0]


## MENU > CREW: GUN FOR another player, or FLY MY OWN. Not on the host's phone, which runs the battle.
func _seat_button() -> void:
	var to := _opening() if pilot == 0 else 0
	if _net().is_host or not _aboard.is_empty() or (pilot == 0 and to == 0):
		controls.hidden_buttons["seat"] = true
		return
	controls.hidden_buttons.erase("seat")
	controls.labels["seat"] = "FLY MY OWN" if pilot != 0 else "GUN FOR: %s" % _net().name_of(to)


func change_seat() -> void:
	if controls.hidden_buttons.has("seat"):
		return
	if not heli.is_landed() and not heli.fm.crashed:
		controls.show_message("LAND FIRST TO CHANGE SEATS", 2.0)
		return
	controls.menu_open = false
	_net().set_crew(0 if pilot != 0 else _opening())


# --- every step ----------------------------------------------------------------------------------
func step(dt: float) -> void:
	if pilot != 0:
		_gunner_step(dt)
	else:
		_pilot_step(dt)
	if heli.missiles.guided() > 0:
		_aim_t -= dt
		if _aim_t <= 0.0:
			_aim_t = 1.0 / AIM_HZ
			_tell([NetProto.ATGM_AT, _net().my_id(), heli.missiles.aim_at()], false)


func _pilot_step(dt: float) -> void:
	for id: int in _heard.keys():
		_heard[id] = float(_heard[id]) + dt
		if _heard[id] > SILENT:
			_release(id)                 # the crew's own gunner takes the gun back
	_seats_t -= dt
	if _seats_t > 0.0 or _aboard.is_empty():
		return
	_seats_t = 1.0 / SEATS_HZ
	var who := _holders.duplicate()
	for seat: String in _seats_of(my_station()):
		who[seat] = _net().my_id()
	var ammo := []
	for side: String in DoorGuns.SIDES:
		ammo.append((heli.guns.guns[side] as DoorGunner).ammo if heli.guns.guns.has(side) else 0)
	_to_gunners([NetProto.SEATS, _net().my_id(), who, ammo, heli.missiles.left, _counted, NetProto.write_health(heli.damage)], false)


func _gunner_step(dt: float) -> void:
	if heli.fm.crashed:
		if not _was_crashed:
			heli.guns.set_station("")
			heli.set_sight(false)
			controls.show_message("CRASHED: %s starts again" % _net().name_of(pilot), 5.0)
		_was_crashed = true
	elif not _seated or _was_crashed:
		_was_crashed = false
		_seated = true
		_take_seat()
	_gun_t -= dt
	if _gun_t > 0.0:
		return
	_gun_t = 1.0 / GUN_HZ
	var station := my_station()
	var side := heli.guns.sight_side if station == "S" else station
	var g: DoorGunner = heli.guns.guns.get(side)
	var msg := [NetProto.GUNNER, _net().my_id(), station, g.yaw if g else 0.0, g.pitch if g else 0.0,
		g != null and g.firing, [int(heli.guns.spent["L"]), int(heli.guns.spent["R"])], _missiles_fired]
	_net().send(pilot if _net().is_host else 1, msg, false)


## Into the first free seat: the sight where there is one, else a door gun.
func _take_seat() -> void:
	if heli.sight and not heli.guns.taken.has("S"):
		heli.set_sight(true)
	elif heli.guns.available():
		heli.guns.next_station()
	if my_station() != "":
		controls.show_message("YOU ARE THE GUNNER, %s FLIES. %s" % [_net().name_of(pilot),
			"SIGHT and GUNNER change seats" if my_station() == "S" else "GUNNER changes guns"], 5.0)


# --- messages --------------------------------------------------------------------------------------
## Whether `m` was one of ours (the host has passed it on by then).
func receive(from: int, m: Array) -> bool:
	var host := _net().is_host
	match String(m[0]):
		NetProto.GUNNER:
			if m.size() >= 8 and (m[1] is int):
				var id := from if host else int(m[1])
				var p := _net().pilot_of(id)
				if p == _net().my_id():
					_from_gunner(id, m)
				elif host and p != 0:
					_net().send(p, [m[0], id] + m.slice(2), false)
			return true
		NetProto.SEATS, NetProto.CALL:
			if m.size() < 3 or not (m[1] is int):
				return true
			var who := from if host else int(m[1])
			if host:
				for id: int in _net().crew_of(who):
					if id != 1:
						_net().send(id, [m[0], who] + m.slice(2), m[0] == NetProto.CALL)
			if who == pilot and pilot != 0:
				if m[0] == NetProto.CALL:
					controls.show_message(str(m[2]).left(80), 2.5)
				else:
					_from_pilot(m)
			return true
		NetProto.ATGM, NetProto.ATGM_AT, NetProto.BURST:
			if m.size() < 3 or not (m[1] is int) or not (m[2] is Vector3) or not (m[2] as Vector3).is_finite():
				return true
			var id := from if host else int(m[1])
			if id != _net().my_id():
				_missile(id, String(m[0]), m[2])
				if host and m[0] != NetProto.BURST:      # that one goes out as a blast
					_net().send_all_but(from, [m[0], id, m[2]], m[0] == NetProto.ATGM)
			return true
	return false


## Pilot: where our gunner is and what he does.
func _from_gunner(id: int, m: Array) -> void:
	if not (m[3] is float and m[4] is float and m[6] is Array) or (m[6] as Array).size() < 2:
		return
	_heard[id] = 0.0
	var station := str(m[2])
	var want := _seats_of(station) if station in ["", "L", "R", "S"] else []
	var mine := _seats_of(my_station())
	var free := want.all(func(s: String) -> bool: return s not in mine and int(_holders.get(s, id)) == id)
	_release(id)
	if free:
		for s: String in want:
			_holders[s] = id
			heli.guns.taken[s] = _short(id)
			if heli.guns.guns.has(s):
				heli.guns.feeds[s] = [clampf(m[3], -PI, PI), clampf(m[4], -PI, PI), bool(m[5])]
	# what he has fired since comes off our load (since his first word, when we took over the aircraft)
	var now := [int(m[6][0]), int(m[6][1]), int(m[7])]
	var before: Array = _counted.get(id, now)
	for i in 2:
		var g: DoorGunner = heli.guns.guns.get(DoorGuns.SIDES[i])
		if g:
			g.ammo = maxi(g.ammo - maxi(now[i] - int(before[i]), 0), 0)
	heli.missiles.left = maxi(heli.missiles.left - maxi(now[2] - int(before[2]), 0), 0)
	_counted[id] = now


## Gunner: what the aircraft's owner says about it.
func _from_pilot(m: Array) -> void:
	if m.size() < 7 or not (m[2] is Dictionary and m[3] is Array and m[5] is Dictionary and m[6] is PackedByteArray) \
			or (m[3] as Array).size() < 2:
		return
	var me := _net().my_id()
	var who: Dictionary = m[2]
	var taken := {}
	for seat in who:
		if int(who[seat]) != me:
			taken[str(seat)] = _short(int(who[seat]))
	heli.guns.taken = taken
	for seat: String in _seats_of(my_station()):
		if taken.has(seat):              # he was there first
			controls.show_message("%s HAS THAT SEAT" % _net().name_of(int(who[seat])), 2.0)
			heli.guns.set_station("")
			heli.set_sight(false)
			break
	var counted: Array = m[5].get(me, [0, 0, 0])
	for i in 2:
		var side: String = DoorGuns.SIDES[i]
		var g: DoorGunner = heli.guns.guns.get(side)
		if g:
			g.ammo = clampi(int(m[3][i]) - (int(heli.guns.spent[side]) - int(counted[i])), 0, g.rounds_per_gun)
	if heli.missiles.has_missiles():
		heli.missiles.set_left(int(m[4]) - (_missiles_fired - int(counted[2])))
	NetProto.read_health(m[6], heli.damage)


# --- guided missiles ---------------------------------------------------------------------------------
func _missile(id: int, what: String, at: Vector3) -> void:
	var h := coop.aircraft_of(id)
	if h == null or not h.missiles.has_missiles():
		return
	match what:
		NetProto.ATGM:
			_aim[id] = at
			_live[id] = mini(int(_live.get(id, 0)) + 1, MAX_ATGM)
			h.missiles.fire_copy(func() -> Vector3: return _aim.get(id, Vector3.INF))
		NetProto.ATGM_AT:
			_aim[id] = at
		NetProto.BURST:
			if not _net().is_host or int(_live.get(id, 0)) <= 0 or at.distance_to(h.global_position) > h.missiles.max_range + 1500.0:
				return
			_live[id] -= 1
			coop.blast_for(id, at, h.missiles.blast_radius, h.missiles.blast_damage, h.global_position)
			end_copies(at)


## Something went off at `at`: if that was a missile we draw a copy of, the copy goes.
func end_copies(at: Vector3) -> void:
	heli.missiles.end_copy(at)
	for h: Helicopter in coop.puppets.values():
		if h != heli:
			h.missiles.end_copy(at)


## What our gunner's gun is seen to fire on our screen: the tracers, leaving the muzzle where we see
## it. The rounds that count are the ones he sent.
class TracersOnly extends Bullets:
	func fire(at: Vector3, dir: Vector3, carrier_vel: Vector3, tracer: bool, round_id := "762x51", muzzle_velocity := -1.0) -> void:
		if tracer:
			super(at, dir, carrier_vel, true, round_id, muzzle_velocity)
