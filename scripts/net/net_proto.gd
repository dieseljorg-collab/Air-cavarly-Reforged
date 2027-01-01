class_name NetProto
extends RefCounted
## What goes over the wire in co-op, and how it is packed. Plain data in, plain data out: no scene
## nodes, so it ports to Unity (StreamPeerBuffer is a little-endian BinaryWriter / BinaryReader).
##
## Every message is an Array whose first entry is its type (one of the constants below). The
## big, frequent ones (aircraft state, the battle snapshot) carry their payload as packed bytes;
## the rest are short Arrays of numbers, vectors and strings.

## Bump when a message changes: a host and a client with different numbers refuse each other.
const VERSION := 18

# lobby (NetSession)
const HELLO := "hello"           # client -> host: [HELLO, VERSION, aircraft id, name]
const REJECT := "reject"         # host -> client: [REJECT, reason]
const PLAYERS := "players"       # host -> all: [PLAYERS, {peer id: {name, aircraft, slot, crew (the pilot they ride with, 0 = flies), took (whose aircraft they took over)}}]
const START := "start"           # host -> all: [START, weather id, weather seed, time of day]
const AIRCRAFT := "aircraft"     # client -> host: [AIRCRAFT, id] (changed in the lobby)
const CREW := "crew"             # client -> host: [CREW, pilot's peer id] be that pilot's gunner (0 = fly my own)
# in the game (CoopWorld)
const AC := "ac"                 # anyone: [AC, peer id, sender time, bytes] an aircraft's state
const WORLD := "world"           # host -> clients: [WORLD, time, soldier bytes, vehicle bytes, site counts]
const EVENTS := "ev"             # host -> clients: [EVENTS, [event, ...]] (see the E_ constants)
const FIRE := "fire"             # anyone: [FIRE, peer id, [at, muzzle vel, carrier vel, ...], [tracer | round << 1, ...]] door-gun rounds
const ROCKETS := "rk"            # anyone: [ROCKETS, peer id] one pair of rockets fired
const ROUND := "round"           # host -> owner: [ROUND, local from, local dir, damage, round index, speed] an enemy round hit you
# each pilot's squad (the host runs them all)
const ORDER := "order"           # client -> host: [ORDER, "drop"] DROP / PICK UP pressed
const SAY := "say"               # host -> owner: [SAY, text, seconds] a message about your squad
const DOORS := "doors"           # host -> owner: [DOORS, open] open / close your cabin doors for the troops
const REPLENISH := "replenish"   # client -> host: [REPLENISH, base, radius] landed at the FOB
const PAX_HIT := "pax"           # client -> host: [PAX_HIT] a round came through your cabin
# homing missiles and flares
const FLARES := "flares"         # anyone: [FLARES, peer id] one flare salvo thrown
const LAUNCH := "launch"         # host -> owner: [LAUNCH, from, metres, led by a radar] a missile was fired at you
const THREAT := "threat"         # host -> owner: [THREAT, metres, where] the nearest one still homing on you (-1 = none)
# radars, jammers and chaff
const RADARS := "radars"         # host -> owner: [RADARS, [vehicle id, ...], [pos, ...], [level, ...]] the radars your receiver hears
const JAMMERS := "jam"           # anyone: [JAMMERS, peer id, radar jammer on, infrared jammer on]
const CHAFF := "chaff"           # anyone: [CHAFF, peer id] one bundle thrown
const BENT := "bent"             # anyone: [BENT, peer id, [blow, ...]] what has bent their airframe so far (AirframeWreck)
# two or more players in one aircraft (CoopCrew)
const GUNNER := "gunner"         # gunner -> their pilot: [GUNNER, peer id, station, yaw, pitch, firing, [rounds fired L, R], missiles fired]
const SEATS := "seats"           # pilot -> their gunners: [SEATS, peer id, {seat: peer id}, [ammo L, R], missiles left, {gunner: [L, R, missiles] counted}, health bytes]
const CALL := "call"             # pilot -> their gunners: [CALL, peer id, text] a warning in the cockpit
# guided missiles (whoever fires one flies it; the others draw a copy)
const ATGM := "atgm"             # anyone: [ATGM, peer id, aim point] one fired
const ATGM_AT := "atgmat"        # anyone: [ATGM_AT, peer id, aim point] where it is being guided to
const BURST := "burst"           # client -> host: [BURST, peer id, at] it went off there: the host does the damage
const MISSILES := "mis"          # host -> clients: [MISSILES, [id, ...], [pos, velocity, ...]] all in the air (empty: none left)

# events inside EVENTS
const E_SHOT := 0                # [E_SHOT, at, role index, team]
const E_ROCKET := 1              # [E_ROCKET, at, team]
const E_BLAST := 2               # [E_BLAST, at, origin peer]
const E_SAID := 3                # [E_SAID, text]
const E_TRACER := 4              # [E_TRACER, from, to, round index] an infantry round's arc
const E_ROUND := 5               # [E_ROUND, from, launch vel, round index] an enemy round fired at an aircraft
const E_BUILDING := 6            # [E_BUILDING, structure id, hit points per bay] a wall or building hit (Destructibles)
const E_HOUSE := 7               # [E_HOUSE, house id, hit points] a house of a town hit (TownDamage)

# what a soldier is doing on his way out of an aircraft (SoldierBrain.exit_act), for the clip to play
const ACT_NONE := 0
const ACT_SEAT := 1              # waiting in his seat: `act_a` = seconds until he gets up
const ACT_HOP := 2               # jumping out: `act_a` = seconds in the air so far, `act_b` = the whole jump
const ACT_LAND := 3              # landing: `act_a` = seconds left
const ACT_GRAB := 4              # swinging out onto the rope: `act_a` = how far (0..1)
const ACT_ROPE := 5              # sliding down it

const ROLES := ["rifleman", "machine_gunner", "rpg", "sniper", "medic", "cannon", "grad"]     # "cannon": a tank gun, "grad": a rocket leaving a launcher, for E_SHOT only
const KINDS := ["gun_truck", "technical", "matv", "brdm2", "btr70", "zu23", "humvee", "t72", "scud", "m1a1", "zsu234",
	"t80bv", "bmp2", "bm21", "d30", "ural", "uralfuel",
	"m2", "m113", "m35", "m49", "m102", "m198", "m167", "tow", "stores", "bladder",
	"leo2", "marder", "gepard", "sa8", "m109", "akatsiya", "t64b", "bmp1", "leo1", "t62"]   # only ever append (64 fit)

# aircraft flag bits
const F_ENGINE := 1
const F_GROUND := 2
const F_CRASHED := 4
const F_LIGHTS := 8
const F_GUN_L := 16
const F_GUN_R := 32
const F_MAIN_BROKEN := 64
const F_TAIL_BROKEN := 128


static func role_index(role: String) -> int:
	return maxi(ROLES.find(role), 0)


# --- aircraft state ------------------------------------------------------------------------
## One aircraft's state, 20 times a second. `s`: pos, rot (Quaternion), vel, rpm, collective,
## cyclic (Vector2), pedals, flags (F_ bits), doors (bits), gun_l / gun_r (Vector2 yaw, pitch).
static func write_aircraft(s: Dictionary) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	_v3(b, s["pos"])
	var q: Quaternion = s["rot"]
	b.put_float(q.x); b.put_float(q.y); b.put_float(q.z); b.put_float(q.w)
	_v3(b, s["vel"])
	b.put_u8(_unit(s["rpm"] / 1.25))
	b.put_u8(_unit(s["collective"]))
	var c: Vector2 = s["cyclic"]
	b.put_u8(_unit(c.x * 0.5 + 0.5)); b.put_u8(_unit(c.y * 0.5 + 0.5))
	b.put_u8(_unit(float(s["pedals"]) * 0.5 + 0.5))
	b.put_u8(int(s["flags"]) & 0xff)
	b.put_u8(int(s["doors"]) & 0xff)
	for k in ["gun_l", "gun_r"]:
		var g: Vector2 = s.get(k, Vector2.ZERO)
		b.put_16(int(clampf(g.x, -PI, PI) * 10000.0))
		b.put_16(int(clampf(g.y, -PI, PI) * 10000.0))
	b.put_u8((int(s["doors"]) >> 8) & 0xff)        # the crew's wounds; older games don't read it
	return b.data_array


static func read_aircraft(bytes: PackedByteArray) -> Dictionary:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	if bytes.size() < 55:
		return {}
	var s := {}
	s["pos"] = _rv3(b)
	var q := Quaternion(b.get_float(), b.get_float(), b.get_float(), b.get_float())
	s["rot"] = q.normalized() if q.length_squared() > 1e-6 else Quaternion.IDENTITY
	s["vel"] = _rv3(b)
	s["rpm"] = b.get_u8() / 255.0 * 1.25
	s["collective"] = b.get_u8() / 255.0
	s["cyclic"] = Vector2(b.get_u8() / 255.0 * 2.0 - 1.0, b.get_u8() / 255.0 * 2.0 - 1.0)
	s["pedals"] = b.get_u8() / 255.0 * 2.0 - 1.0
	s["flags"] = b.get_u8()
	s["doors"] = b.get_u8()
	s["gun_l"] = Vector2(b.get_16() / 10000.0, b.get_16() / 10000.0)
	s["gun_r"] = Vector2(b.get_16() / 10000.0, b.get_16() / 10000.0)
	if b.get_available_bytes() > 0:
		s["doors"] = int(s["doors"]) | (b.get_u8() << 8)
	return s


# --- damage, for the others in the same aircraft -----------------------------------------------
## Fuel, who flies, and every hit zone's state: one byte each, bit 7 = on fire.
static func write_health(d: HeliDamageModel) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_float(d.fuel)
	b.put_float(d.fuel_leak)
	b.put_u8(["", "pilot", "copilot"].find(d.flying) + 1)
	b.put_u8(d.bottles_left)
	b.put_u8(int(d.pedals_jammed) | int(d.bent) << 1)
	b.put_u8(d.zones.size())
	for z: HeliDamageModel.Zone in d.zones:
		var hp := clampi(ceili(z.hp / maxf(z.max_hp, 0.001) * 127.0), 0, 127)
		b.put_u8(hp | (128 if z.on_fire else 0))
	return b.data_array


## Onto our picture of the same aircraft. False when it is not that aircraft's.
static func read_health(bytes: PackedByteArray, d: HeliDamageModel) -> bool:
	if bytes.size() != 12 + d.zones.size() or bytes[11] != d.zones.size():
		return false
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	var fuel := b.get_float()
	var leak := b.get_float()
	if not is_finite(fuel) or not is_finite(leak):
		return false
	d.fuel = clampf(fuel, 0.0, d.fuel_capacity)
	d.fuel_leak = maxf(leak, 0.0)
	d.flying = ["", "", "pilot", "copilot"][clampi(b.get_u8(), 0, 3)]
	d.bottles_left = b.get_u8()
	var f := b.get_u8()
	d.pedals_jammed = f & 1 != 0
	d.bent = f & 2 != 0
	b.get_u8()
	for z: HeliDamageModel.Zone in d.zones:
		var v := b.get_u8()
		z.hp = z.max_hp * (v & 127) / 127.0
		z.on_fire = v & 128 != 0
	return true


# --- soldiers --------------------------------------------------------------------------------
const SOLDIER_BYTES := 24

## Soldiers, 24 bytes each: id, team, role, state, pos, facing, flags, vehicle, seat, squad and act.
## `list`: Dictionaries {id, team, role, state, pos, facing, crouched, moving, firing, wounded,
## carried, replaced, low_seat, vehicle (-1 none), seat, squad (the owning pilot's slot, -1 none),
## act (ACT_), act_a, act_b (seconds, up to 12.7)}.
static func write_soldiers(list: Array) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u16(list.size())
	for d: Dictionary in list:
		b.put_u16(d["id"])
		b.put_u8((int(d["team"]) & 1) | (role_index(d["role"]) << 1))
		b.put_u8(d["state"])
		_v3(b, d["pos"])
		b.put_u8(int(round(fposmod(float(d["facing"]), TAU) / TAU * 256.0)) % 256)
		var f := int(d["crouched"]) | int(d["moving"]) << 1 | int(d["firing"]) << 2 | int(d["wounded"]) << 3 | int(d["carried"]) << 4 \
			| int(d.get("replaced", false)) << 5 | int(d.get("low_seat", false)) << 6 \
			| int(d.get("low_roof", false)) << 7
		b.put_u8(f)
		b.put_u8(int(d["vehicle"]) + 1)
		b.put_u8(int(d["seat"]) + 1)
		b.put_u8(int(d.get("squad", -1)) + 1)
		b.put_u8(int(d.get("act", ACT_NONE)))
		b.put_u8(clampi(roundi(float(d.get("act_a", 0.0)) * 20.0), 0, 255))
		b.put_u8(clampi(roundi(float(d.get("act_b", 0.0)) * 20.0), 0, 255))
	return b.data_array


static func read_soldiers(bytes: PackedByteArray) -> Array:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	var out := []
	if bytes.size() < 2:
		return out
	var n := b.get_u16()
	if bytes.size() < 2 + n * SOLDIER_BYTES:
		return out
	for i in n:
		var d := {}
		d["id"] = b.get_u16()
		var tr := b.get_u8()
		d["team"] = tr & 1
		d["role"] = ROLES[clampi(tr >> 1, 0, ROLES.size() - 1)]
		d["state"] = b.get_u8()
		d["pos"] = _rv3(b)
		d["facing"] = b.get_u8() / 256.0 * TAU
		var f := b.get_u8()
		d["crouched"] = f & 1 != 0
		d["moving"] = f & 2 != 0
		d["firing"] = f & 4 != 0
		d["wounded"] = f & 8 != 0
		d["carried"] = f & 16 != 0
		d["replaced"] = f & 32 != 0
		d["low_seat"] = f & 64 != 0
		d["low_roof"] = f & 128 != 0
		d["vehicle"] = b.get_u8() - 1
		d["seat"] = b.get_u8() - 1
		d["squad"] = b.get_u8() - 1
		d["act"] = b.get_u8()
		d["act_a"] = b.get_u8() / 20.0
		d["act_b"] = b.get_u8() / 20.0
		out.append(d)
	return out


# --- vehicles --------------------------------------------------------------------------------
## `list`: Dictionaries {id, team, kind, pos, heading, speed, destroyed}.
static func write_vehicles(list: Array) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_u8(list.size())
	for d: Dictionary in list:
		b.put_u8(d["id"])
		b.put_u8((int(d["team"]) & 1) | (int(d["destroyed"]) << 1) | (maxi(KINDS.find(d["kind"]), 0) << 2))
		_v3(b, d["pos"])
		b.put_float(d["heading"])
		b.put_float(d["speed"])
	return b.data_array


static func read_vehicles(bytes: PackedByteArray) -> Array:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	var out := []
	if bytes.size() < 1:
		return out
	var n := b.get_u8()
	if bytes.size() < 1 + n * 22:
		return out
	for i in n:
		var d := {}
		d["id"] = b.get_u8()
		var f := b.get_u8()
		d["team"] = f & 1
		d["kind"] = KINDS[clampi(f >> 2, 0, KINDS.size() - 1)]
		d["destroyed"] = f & 2 != 0
		d["pos"] = _rv3(b)
		d["heading"] = b.get_float()
		d["speed"] = b.get_float()
		out.append(d)
	return out


# --- helpers ---------------------------------------------------------------------------------
static func _v3(b: StreamPeerBuffer, v: Vector3) -> void:
	b.put_float(v.x); b.put_float(v.y); b.put_float(v.z)


static func _rv3(b: StreamPeerBuffer) -> Vector3:
	return Vector3(b.get_float(), b.get_float(), b.get_float())


static func _unit(x: float) -> int:
	return clampi(int(round(clampf(x, 0.0, 1.0) * 255.0)), 0, 255)


## A message from the network: an Array starting with a String type. Anything else is dropped.
static func valid(msg: Variant) -> bool:
	return msg is Array and not (msg as Array).is_empty() and (msg as Array)[0] is String


## The blows of a BENT message, without anything that isn't one.
static func clean_blows(list: Array) -> Array:
	var out := []
	for b: Variant in list.slice(0, AirframeWreck.MAX_BLOWS):
		if b is Array and b.size() >= 5 and b[0] is Vector3 and b[1] is Vector3 and b[3] is Vector3 \
				and (b[2] is float or b[2] is int) and b[4] is int:
			if (b[0] as Vector3).is_finite() and (b[1] as Vector3).is_finite() and (b[3] as Vector3).is_finite() \
					and (b[1] as Vector3).length() > 0.5:
				out.append([b[0], (b[1] as Vector3).normalized(), clampf(float(b[2]), 0.0, 60.0), b[3], b[4]])
	return out
