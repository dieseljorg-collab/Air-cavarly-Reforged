class_name HeliDamageModel
extends RefCounted
## Where a helicopter was hit and what that does to it. Plain data and math with no scene nodes,
## so it ports to Unity as a plain C# class (Vector3, a JSON file and a random generator).
##
## The aircraft is described by a JSON file of hit zones (see data/damage/blackhawk.json): boxes
## and discs in the model's frame, each with hit points, armour, how much of a round gets through
## to whatever is behind it, and a `system` that says what losing it does:
##
##   structure     airframe skin: soaks hits; only when it is shot to pieces does it matter
##   crew          pilot or copilot: wounded shakes the controls, killed hands over or, with
##                 nobody left, lets the aircraft fly itself into the ground
##   engine        each gives its share of power; damaged gives less (and surges), may catch
##                 fire or flame out (params.flameout_chance per hit once critical). A fire
##                 eats its engine and spreads heat into the transmission and the airframe
##                 for as long as fuel reaches it, even once the engine has quit. Fire
##                 bottles (see `set_extinguishers`) put it out; cutting the engine's fuel
##                 (ENGINE off, or the bottle's T-handle) lets it burn out on its own.
##   transmission  oil leaks below a threshold, then it runs dry and seizes: no power, rotor stops
##   main_rotor    lift falls with damage and the airframe shakes; destroyed means no lift
##   tail_rotor    pedal authority falls; destroyed lets the main rotor torque spin the aircraft.
##                 Shot below params.gearbox_leak_below its gearbox loses oil and the drive
##                 fails after gearbox_run_dry_s. A hit may jam the pitch control (jam_chance):
##                 the pedals stop working and the yaw follows the collective instead.
##   tail_boom     takes the tail rotor drive shaft with it when destroyed; the pedal cables run
##                 through it (jam_chance)
##   hydraulics    one hydraulic system (pump, lines, servos). Shot below params.leak_below it
##                 leaks and loses pressure after leak_s; destroyed loses it at once. While any
##                 system has pressure the controls work as normal. With all of them gone the
##                 controls are heavy (`boost_off` at the top of the JSON): slow, weaker, the
##                 stick and lever lag the hands. An aircraft with no hydraulic zones has
##                 plain mechanical controls (Little Bird) and can't lose them.
##   fuel          hits may leak (self-sealing cells often close up); empty tanks stop the engines
##   cabin         rounds through the cabin may hit passengers (reported as an event)
##
## Armour (per zone, from the JSON), so each aircraft is as tough as the real one:
##   plate_mm      armour plate (mm of steel, RHA) in front of the zone: crew seats, cockpit tub,
##                 engine plates. A round whose penetration (Ballistics.pen_at) is no more than
##                 that is stopped: the zone takes only `plate_spall` of it. Harder rounds go
##                 through, losing the plate's thickness of penetration and some of their punch.
##   plate_faces   which sides the plate covers: "below", "above", "left", "right", "front",
##                 "rear" (a round is judged by the side it comes in from); all if left out.
##   plate_cover   how much of the zone the plate shields from those sides (seat wings leave arms
##                 and heads out): the chance a round meets the plate.
##   tolerant_mm   ballistic tolerance: the part is built to keep working after hits up to this
##                 calibre (UH-60 blades and gearbox: 23 mm). Such rounds do only `tolerance` of
##                 their damage; bigger rounds and rocket warheads do all of it.
##   params.seals_up_to_mm   fuel: self-sealing cells close up after rounds up to this calibre.
## Rocket warheads (HEAT) also burst where they strike: every zone within the blast radius
## takes blast damage, armour plates soak part of it.
##
## Each step, `update()` writes the result onto a HeliFlightModel's damage hooks, and
## `override_controls()` replaces the pilot's inputs while nobody is flying. Another helicopter
## gets the same behaviour from its own JSON file.

enum Status { OK, DAMAGED, CRITICAL, DESTROYED }
const STATUS_NAMES := ["OK", "DAMAGED", "CRITICAL", "DESTROYED"]


class Zone:
	var id := ""
	var name := ""
	var system := ""
	var shape := "box"
	var center := Vector3.ZERO
	var size := Vector3.ONE
	var axis := Vector3.UP
	var radius := 1.0
	var thickness := 0.3
	var max_hp := 100.0
	var hp := 100.0
	var armor := 1.0
	var pass_through := 0.0
	var coverage := 1.0
	var part_of := ""
	var params := {}
	var plate_mm := 0.0
	var plate_faces: Array = []       # empty = every side
	var plate_cover := 1.0
	var plate_spall := 0.05
	var tolerant_mm := 0.0
	var tolerance := 0.3
	var on_fire := false
	var fire_t := 0.0             # seconds this fire has been burning
	var starved_t := 0.0          # seconds it has been burning with no fuel reaching it
	var shut_down := false        # engine: fuel shut off (fire handle pulled); gives no power
	var flamed_out := false       # engine: quit after a hit; gives no power until repaired
	var leak_t := 0.0             # hydraulics / tail gearbox: seconds it has been losing fluid
	var depressurised := false    # hydraulics: no pressure left

	func fraction() -> float:
		return clampf(hp / max_hp, 0.0, 1.0)

	func status() -> int:
		if hp <= 0.0:
			return Status.DESTROYED
		var f := fraction()
		if f < 0.35:
			return Status.CRITICAL
		if f < 0.9:
			return Status.DAMAGED
		return Status.OK

	func p(key: String, default: Variant) -> Variant:
		return params.get(key, default)


var aircraft := ""
## An aeroplane's zones ("plane" in the JSON): the warnings name its parts.
var plane := false
var zones: Array[Zone] = []
var by_id := {}

## Below this fraction of full tanks: FUEL LOW (red), land now.
const LOW_FUEL := 0.1
var fuel_capacity := 1100.0
var fuel := 1100.0
var fuel_burn := 0.13            # kg/s with the engines pulling cruise power (real rate)
var fuel_leak := 0.0             # kg/s through holes
## What the engines burn right now, kg/s (FuelPlan: power drawn x game scale). Read by the HUD.
var burn_now := 0.0
## Fuel needed to get back to the base with a reserve (kg); the FOB service sets it, 0 = unknown.
var bingo := 0.0
## How full the ground crew fills the tanks (FuelPlan.LOADS): lighter lifts more, flies less far.
var fuel_load := 1.0
var _bingo_called := false

var flying := ""                 # id of the crew zone at the controls, "" if nobody can fly
var takeover_left := 0.0         # >0: the other pilot is taking the controls
var oil_time := 0.0              # seconds the transmission has been losing oil
var seized := false
## The tail boom broke off (a heavy round or a warhead finished it): no tail rotor, no fin, and
## the nose drops. Rifle fire that shoots the boom to pieces only cuts the drive shaft.
var tail_separated := false
## A crash bent the airframe (AirframeWreck shows it): straightened out once everything is repaired.
var bent := false
## Calibre (mm) from which a round can tear a wrecked boom off; params.tear_mm on the boom zone.
const TEAR_MM := 12.0

## Engine fire bottles: one name per shot, used in order (UH-60: MAIN then RESERVE). None = the
## aircraft has only fire warning lights and the crew can only shut the engine down.
var bottle_names: Array[String] = []
var bottles_left := 0
## Mi-8: the first shot fires by itself when a fire is detected (AUTO mode), after this delay.
var auto_first_shot := false
var auto_delay := 1.5
## Chance one shot puts the fire out (halon flooding the engine bay).
var bottle_success := 0.8

## Rounds that struck the aircraft, and how many of them armour plate stopped.
var rounds_hit := 0
var rounds_stopped := 0

## Heavy controls with every hydraulic system gone (JSON "boost_off"): share of the normal
## attitude authority, of the normal response (lag), of the pedals, and how fast (per second)
## the cyclic and the collective can be moved against the stick forces.
## The player's cockpit (FullPit): engine zone id -> the share of its power that its lever and fuel
## let through, and how readily the controls answer (the BOOST button). Empty and 1: everything on.
var throttles := {}
var pit_boost := 1.0
var boost_off := {"authority": 0.45, "lag": 0.45, "pedals": 0.6, "stick_rate": 1.0, "lever_rate": 0.4}
## Tail rotor pitch control jammed: the pedals are stuck at `jammed_pedals`.
var pedals_jammed := false
var jammed_pedals := 0.0
var _jam_pending := false
var _surge_t := 0.0
var _boost_hands := {}           # cyclic and lever as the heavy controls let them move

## An aircraft that remembers (AirframeLog): the ground crew only patches up what was shot, so part of
## every hit stays on that zone as wear until it is repaired properly. Zone id -> share of its hit
## points a field repair can't give back. Worn parts lift and pull a little less, and now and then
## a patch gives way in the air.
var keep_wear := false
var wear := {}
const WEAR_SHARE := 0.3          # of the hit points a zone loses, this much stays lost
const MAX_WEAR := 0.3
const WORN_POWER := 0.25         # an engine loses this share of its wear in power
const GIVES_WAY_FROM := 0.12     # parts less worn than this hold
const GIVES_WAY := 0.05          # chance a minute in the air, times all the wear over that
const GIVING_WAY := ["engine", "hydraulics", "tail_rotor", "fuel"]
var _gave_way := false

var _events: Array = []          # [{text, level, type, zone}]
var _frozen := {}                # control positions held while the controls change hands
var _rng := RandomNumberGenerator.new()


## Build from a dictionary in the JSON layout.
func _init(def: Dictionary = {}, seed_value: int = 0) -> void:
	_rng.seed = seed_value if seed_value != 0 else randi()
	if not def.is_empty():
		load_definition(def)


static func from_file(path: String, seed_value: int = 0) -> HeliDamageModel:
	var text := FileAccess.get_file_as_string(path)
	var def: Variant = JSON.parse_string(text)
	if typeof(def) != TYPE_DICTIONARY:
		push_error("damage definition not readable: " + path)
		return HeliDamageModel.new({}, seed_value)
	return HeliDamageModel.new(def, seed_value)


func load_definition(def: Dictionary) -> void:
	aircraft = String(def.get("aircraft", ""))
	plane = bool(def.get("plane", false))
	fuel_capacity = float(def.get("fuel_kg", 1000.0))
	var bo: Dictionary = def.get("boost_off", {})
	for k in bo:
		boost_off[k] = float(bo[k])
	fuel_burn = float(def.get("fuel_burn_kg_s", 0.1))
	zones.clear()
	by_id.clear()
	for zd: Dictionary in def.get("zones", []):
		var z := Zone.new()
		z.id = String(zd["id"])
		z.name = String(zd.get("name", z.id.to_upper()))
		z.system = String(zd.get("system", "structure"))
		z.shape = String(zd.get("shape", "box"))
		z.center = _vec(zd.get("center", [0, 0, 0]))
		z.size = _vec(zd.get("size", [1, 1, 1]))
		z.axis = _vec(zd.get("axis", [0, 1, 0])).normalized()
		z.radius = float(zd.get("radius", 1.0))
		z.thickness = float(zd.get("thickness", 0.3))
		z.max_hp = float(zd.get("hp", 100.0))
		z.armor = float(zd.get("armor", 1.0))
		z.pass_through = float(zd.get("pass_through", 0.0))
		z.coverage = float(zd.get("coverage", 1.0))
		z.part_of = String(zd.get("part_of", ""))
		z.params = zd.get("params", {})
		z.plate_mm = float(zd.get("plate_mm", 0.0))
		z.plate_faces = zd.get("plate_faces", [])
		z.plate_cover = float(zd.get("plate_cover", 1.0))
		z.plate_spall = float(zd.get("plate_spall", 0.05))
		z.tolerant_mm = float(zd.get("tolerant_mm", 0.0))
		z.tolerance = float(zd.get("tolerance", 0.3))
		zones.append(z)
		by_id[z.id] = z
	reset()


static func _vec(a: Array) -> Vector3:
	return Vector3(float(a[0]), float(a[1]), float(a[2]))


## The hit points the ground crew at the base can bring a zone back to.
func patched_hp(z: Zone) -> float:
	return z.max_hp * (1.0 - float(wear.get(z.id, 0.0))) if keep_wear else z.max_hp


## The most wear a zone takes: never so much that a patched system leaks or fails by itself.
static func max_wear(z: Zone) -> float:
	match z.system:
		"crew", "cabin": return 0.0
		"hydraulics": return clampf(1.0 - float(z.p("leak_below", 0.75)) - 0.05, 0.0, MAX_WEAR)
		"tail_rotor": return clampf(1.0 - float(z.p("gearbox_leak_below", 0.5)) - 0.05, 0.0, MAX_WEAR)
		"transmission": return clampf(1.0 - float(z.p("oil_leak_below", 0.6)) - 0.05, 0.0, MAX_WEAR)
	return MAX_WEAR


func _wear_out(z: Zone, lost: float) -> void:
	if keep_wear and lost > 0.0 and max_wear(z) > 0.0:
		wear[z.id] = minf(max_wear(z), float(wear.get(z.id, 0.0)) + WEAR_SHARE * lost / z.max_hp)


## The worn parts worth telling the player about, worst first: [[zone id, name, wear 0..MAX_WEAR], ...].
func worn_parts(from := 0.03) -> Array:
	var out := []
	for z in zones:
		if keep_wear and float(wear.get(z.id, 0.0)) >= from:
			out.append([z.id, z.name, float(wear[z.id])])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[2] > b[2])
	return out


## Anything the ground crew at the base could still put right.
func needs_repair() -> bool:
	for z in zones:
		if z.hp < patched_hp(z) - z.max_hp * 0.001:
			return true
	return bent


## Repaired (as far as the ground crew can: `wear`), refuelled, both pilots fit, fire bottles full.
func reset() -> void:
	_gave_way = false
	for z in zones:
		z.hp = patched_hp(z)
		_fire_out(z)
		z.shut_down = false
		z.flamed_out = false
		z.leak_t = 0.0
		z.depressurised = false
	pedals_jammed = false
	jammed_pedals = 0.0
	_jam_pending = false
	_boost_hands.clear()
	bottles_left = bottle_names.size()
	rounds_hit = 0
	rounds_stopped = 0
	fuel = fuel_capacity * fuel_load
	fuel_leak = 0.0
	burn_now = 0.0
	_bingo_called = false
	oil_time = 0.0
	seized = false
	tail_separated = false
	bent = false
	takeover_left = 0.0
	_frozen.clear()
	_events.clear()
	flying = ""
	for role in ["pilot", "copilot"]:
		var c := _crew(role)
		if c and flying == "":
			flying = c.id


## Ground crew at work (FOB service): fires out and leaks patched at once, then every zone gains
## `fraction_per_s` of its hit points and the tanks `fuel_per_s` of their capacity each second.
## A dead pilot is replaced as soon as that seat is repaired. Returns true once all is whole.
func repair_step(dt: float, fraction_per_s: float, fuel_per_s: float) -> bool:
	var done := true
	for z in zones:
		_fire_out(z)
		z.shut_down = false
		z.flamed_out = false            # relit on the ground
		var whole := patched_hp(z)
		if z.hp < whole:
			z.hp = minf(whole, z.hp + z.max_hp * fraction_per_s * dt)
			done = done and z.hp >= whole
	fuel_leak = 0.0
	# filled to the load asked for (or drained down to it: a lighter aircraft for a hot day)
	var want := fuel_capacity * fuel_load
	fuel = move_toward(fuel, want, fuel_capacity * fuel_per_s * dt)
	done = done and absf(fuel - want) < 0.01
	if fuel > bingo:
		_bingo_called = false
	var tx := _worst("transmission")
	if tx == null or tx.fraction() >= float(tx.p("oil_leak_below", 0.6)):
		seized = false
		oil_time = 0.0
	# hydraulic lines and tail gearbox patched and topped up once their zone is fixed
	for z in zones:
		if (z.system == "hydraulics" and z.fraction() >= float(z.p("leak_below", 0.75))) \
				or (z.system == "tail_rotor" and z.fraction() >= float(z.p("gearbox_leak_below", 0.5))):
			z.leak_t = 0.0
			z.depressurised = false
		if pedals_jammed and z.system in ["tail_rotor", "tail_boom"] and z.hp >= patched_hp(z):
			pedals_jammed = false
	if flying == "" or zone(flying) == null or zone(flying).hp <= 0.0:
		for role in ["pilot", "copilot"]:
			var c := _crew(role)
			if c:
				flying = c.id
				takeover_left = 0.0
				_frozen.clear()
				break
	if done:
		reset()
	return done


## How whole the aircraft is, 0..1 (hit points over all zones).
func integrity() -> float:
	var hp := 0.0
	var mx := 0.0
	for z in zones:
		hp += z.hp
		mx += z.max_hp
	return hp / mx if mx > 0.0 else 1.0


func zone(id: String) -> Zone:
	return by_id.get(id)


func status(id: String) -> int:
	var z := zone(id)
	return z.status() if z else Status.OK


# --- hits ------------------------------------------------------------------------------
## Every zone the ray from `origin` along `dir` (unit, model frame) passes through, nearest
## first, as [zone, distance] pairs, up to `max_dist` metres.
func trace(origin: Vector3, dir: Vector3, max_dist: float = 3000.0) -> Array:
	var out := []
	for z in zones:
		var t := _ray_box(origin, dir, z.center, z.size) if z.shape == "box" else _ray_disc(origin, dir, z)
		if t >= 0.0 and t <= max_dist:
			out.append([z, t])
	out.sort_custom(func(a: Array, b: Array) -> bool: return a[1] < b[1])
	return out


## One round of `damage` along a ray in the model's frame. Works through the zones it meets
## (skin lets part of it through to what is behind; armour plate may stop it) and applies the
## damage. `round_id` (Ballistics.TERMINAL) and its `speed` when it strikes decide what armour
## it gets through and how hard it still hits; "" = a rifle round at full speed.
## Returns {hit: bool, point: Vector3 (first thing it hit), zones: [ids], stopped: bool}.
## `max_dist`: the round only gets this far (one step of its flight); it must strike its first
## zone within that, then works on through whatever is behind.
func apply_round(origin: Vector3, dir: Vector3, damage: float, max_dist: float = INF,
		round_id := "", speed := 0.0) -> Dictionary:
	var result := {"hit": false, "point": Vector3.ZERO, "zones": [], "stopped": false}
	var hits := trace(origin, dir)
	if hits.is_empty() or float(hits[0][1]) > max_dist:
		return result
	var term := Ballistics.terminal(round_id)
	var heat := String(term["kind"]) == "heat"
	var cal := float(term["cal"])
	var pen := Ballistics.pen_at(round_id, speed)
	var left := damage
	if speed > 0.0 and not heat:
		# a slower bullet carries less energy (it falls with v^2)
		left *= clampf(pow(speed / Ballistics.velocity(round_id), 2.0), 0.25, 1.0)
	var from_side := _side_of(-dir)
	for h: Array in hits:
		var z: Zone = h[0]
		if z.coverage < 1.0 and _rng.randf() > z.coverage:
			continue                      # between the blades
		var target := zone(z.part_of) if z.part_of != "" and by_id.has(z.part_of) else z
		if not result["hit"]:
			result["hit"] = true
			result["point"] = origin + dir * float(h[1])
			rounds_hit += 1
			if heat:
				# the warhead bursts on the first thing it meets; its jet carries on through
				_blast(origin + dir * float(h[1]), float(term.get("blast", 2.5)), damage, -dir)
		if z.plate_mm > 0.0 and _plate_covers(z, from_side):
			if pen <= z.plate_mm:
				damage_zone(target, left * z.armor * z.plate_spall, false, cal)
				(result["zones"] as Array).append(target.id)
				result["stopped"] = true
				rounds_stopped += 1
				break
			pen -= z.plate_mm
			left *= 0.7
		var amount := left * z.armor
		if not heat and z.tolerant_mm > 0.0 and cal <= z.tolerant_mm + 0.01:
			amount *= z.tolerance
		damage_zone(target, amount, false, cal)
		(result["zones"] as Array).append(target.id)
		left *= z.pass_through
		pen *= maxf(z.pass_through, 0.5)
		if left < 0.5:
			break
	return result


## Which side of the aircraft a round coming from direction `from` (unit, model frame, pointing
## back at the shooter) enters: the face of the box whose outward normal it is closest to.
static func _side_of(from: Vector3) -> String:
	var ax := absf(from.x)
	var ay := absf(from.y)
	var az := absf(from.z)
	if ay >= ax and ay >= az:
		return "above" if from.y > 0.0 else "below"
	if ax >= az:
		return "right" if from.x > 0.0 else "left"
	return "rear" if from.z > 0.0 else "front"      # -Z is the nose


func _plate_covers(z: Zone, side: String) -> bool:
	if not z.plate_faces.is_empty() and not z.plate_faces.has(side):
		return false
	return z.plate_cover >= 1.0 or _rng.randf() < z.plate_cover


## A warhead bursting at `at` (model frame): every zone within `radius` takes blast and
## fragments, falling off with distance. Armour plate facing the burst soaks most of it.
func _blast(at: Vector3, radius: float, damage: float, toward_shooter: Vector3) -> void:
	var side := _side_of(toward_shooter)
	for z in zones:
		if z.part_of != "" or z.hp <= 0.0:
			continue
		var d := _dist_to_zone(at, z)
		if d > radius:
			continue
		var amount := damage * 0.6 * (1.0 - d / radius)
		if z.coverage < 1.0:
			amount *= 0.5                 # blades: some fragments find them
		if z.plate_mm > 0.0 and (z.plate_faces.is_empty() or z.plate_faces.has(side)):
			amount *= 1.0 - 0.7 * z.plate_cover
		damage_zone(z, amount, false, 85.0)


static func _dist_to_zone(p: Vector3, z: Zone) -> float:
	if z.shape == "box":
		var lo := z.center - z.size * 0.5
		var hi := z.center + z.size * 0.5
		return p.distance_to(p.clamp(lo, hi))
	var q := p - z.center
	var along := q.dot(z.axis)
	var flat := q - z.axis * along
	var out := maxf(flat.length() - z.radius, 0.0)
	return Vector2(out, maxf(absf(along) - z.thickness * 0.5, 0.0)).length()


## Take `amount` hit points off a zone and work out what that changes.
## `cal`: calibre (mm) of what did it (0 = not a round): fuel cells seal only up to theirs,
## incendiary-sized rounds start engine fires more easily.
func damage_zone(z: Zone, amount: float, from_fire: bool = false, cal := 0.0) -> void:
	if amount <= 0.0:
		return
	if z.hp <= 0.0:
		# a boom already shot through snaps off when something heavy hits it again
		if z.system == "tail_boom" and not from_fire:
			_maybe_tear_tail(z, cal, amount)
		return
	var before := z.status()
	var before_frac := z.fraction()
	_wear_out(z, minf(amount, z.hp))
	z.hp = maxf(0.0, z.hp - amount)
	var after := z.status()
	match z.system:
		"engine":
			var chance := float(z.p("fire_chance", 0.0)) * (2.0 if cal >= 12.0 else 1.0)
			if not from_fire and not z.on_fire and z.fraction() < 0.5 and z.hp > 0.0 \
					and _rng.randf() < chance:
				z.on_fire = true
				z.fire_t = 0.0
				z.starved_t = 0.0
				_event(z.name + " FIRE", 2, "fire", z)
			elif not from_fire and not z.flamed_out and not z.shut_down and after == Status.CRITICAL \
					and _rng.randf() < float(z.p("flameout_chance", 0.1)):
				# compressor stall or fuel control shot: the engine quits
				z.flamed_out = true
				_event(z.name + " FLAMEOUT", 2, "engine_out", z)
		"hydraulics":
			if not from_fire and z.hp > 0.0 and z.fraction() < float(z.p("leak_below", 0.75)) \
					and z.leak_t <= 0.0 and not z.depressurised:
				z.leak_t = 0.001
				_event(z.name + " LEAK", 1, "hyd_leak", z)
			if after == Status.DESTROYED and not z.depressurised:
				_depressurise(z)
			return
		"tail_rotor", "tail_boom":
			if not from_fire and not pedals_jammed and not _jam_pending and z.hp > 0.0 \
					and _rng.randf() < float(z.p("jam_chance", 0.0)):
				_jam_pending = true
			if z.system == "tail_rotor" and not from_fire and z.hp > 0.0 and z.leak_t <= 0.0 \
					and z.fraction() < float(z.p("gearbox_leak_below", 0.5)):
				z.leak_t = 0.001
				_event("TAIL GEARBOX OIL LEAK", 1, "tr_oil", z)
		"fuel":
			if after == Status.DESTROYED and before != after:
				fuel_leak += float(z.p("leak_kg_s_destroyed", 4.0))   # cells torn open
			if not from_fire:
				var seal := float(z.p("self_seal_chance", 0.5))
				if cal > float(z.p("seals_up_to_mm", 99.0)):
					seal *= 0.3           # too big a hole for the cell to close
				if _rng.randf() > seal:
					if fuel_leak <= 0.0:
						_event("FUEL LEAK", 1, "leak", z)
					fuel_leak += float(z.p("leak_kg_s_per_hit", 0.5))
		"cabin":
			if not from_fire and _rng.randf() < float(z.p("passenger_hit_chance", 0.0)):
				_event("", 0, "passenger_hit", z)
		"crew":
			if after == Status.DESTROYED:
				_event(z.name + " KILLED", 2, "crew_killed", z)
				if flying == z.id:
					_hand_over()
				return
			if before_frac >= float(z.p("wounded_below", 0.6)) and z.fraction() < float(z.p("wounded_below", 0.6)):
				_event(z.name + " WOUNDED", 1, "crew_wounded", z)
			if flying == z.id and z.fraction() < GIVES_UP_CONTROLS and takeover_left <= 0.0:
				var other := _other_pilot()
				if other and other.fraction() > z.fraction() + 0.3:
					_hand_over()          # too badly hurt to fly on: the other pilot takes it
			return
	if z.system == "tail_boom" and after == Status.DESTROYED and not from_fire:
		_maybe_tear_tail(z, cal, amount)
		if tail_separated:
			return
	if after != before and z.system != "cabin":
		if after == Status.DESTROYED:
			_event(_destroyed_text(z), 2, "destroyed", z)
		elif after == Status.CRITICAL:
			_event(z.name + " CRITICAL", 1, "critical", z)
		elif after == Status.DAMAGED and z.system != "structure":
			_event(z.name + " DAMAGED", 1, "damaged", z)


func _depressurise(z: Zone) -> void:
	z.depressurised = true
	z.leak_t = 0.0
	if hydraulics_failed():
		_event("HYDRAULICS FAILED: CONTROLS HEAVY", 2, "hyd_fail", z)
	else:
		_event(z.name + " PRESSURE LOST", 1, "hyd_press", z)


## The aircraft has hydraulic systems and none of them has pressure: boost off, heavy controls.
func hydraulics_failed() -> bool:
	var any := false
	for z in zones:
		if z.system == "hydraulics" and z.part_of == "":
			any = true
			if not z.depressurised:
				return false
	return any


func _maybe_tear_tail(z: Zone, cal: float, amount: float) -> void:
	if tail_separated or cal < float(z.p("tear_mm", TEAR_MM)) or amount < z.max_hp * 0.05:
		return
	tail_separated = true
	z.hp = 0.0
	_event("TAIL SEPARATED" if plane else "TAIL BOOM SEPARATED", 2, "tail_off", z)


func _destroyed_text(z: Zone) -> String:
	match z.system:
		"engine": return z.name + " OUT"
		"main_rotor": return "MAIN ROTOR FAILURE"
		"tail_rotor": return "TAIL ROTOR FAILURE"
		"tail_boom": return "TAIL CONTROLS LOST" if plane else "TAIL ROTOR DRIVE LOST"
		"transmission": return "TRANSMISSION SEIZED"
		"fuel": return "FUEL CELLS DESTROYED"
	return z.name + " DESTROYED"


func _crew(role: String) -> Zone:
	for z in zones:
		if z.system == "crew" and String(z.p("role", "")) == role and z.hp > 0.0:
			return z
	return null


## The other seat with controls, while whoever sits there lives (door gunners can't fly).
func _other_pilot() -> Zone:
	for z in zones:
		if z.system == "crew" and z.hp > 0.0 and z.id != flying and String(z.p("role", "")) in ["pilot", "copilot"]:
			return z
	return null


func _hand_over() -> void:
	var other := _other_pilot()
	if other:
		flying = other.id
		takeover_left = float(other.p("takeover_s", 2.5))
	else:
		flying = ""
		_event("NOBODY AT THE CONTROLS", 2, "uncontrolled", null)


# --- the crew ------------------------------------------------------------------------------
## The crew seats in the order crew_bits() packs them.
const CREW_SEATS := ["pilot", "copilot", "gunner_l", "gunner_r"]
## A pilot hurt worse than this lets the other one fly.
const GIVES_UP_CONTROLS := 0.35
## A door gunner stands in the open doorway with a vest on: a few rifle rounds.
const GUNNER_HP := 45.0


## A door gunner's body as a hit zone (his seat comes from the model, not from the JSON).
func add_gunner(side: String, center: Vector3, size: Vector3) -> Zone:
	var z := Zone.new()
	z.id = "gunner_" + side.to_lower()
	z.name = "LEFT GUNNER" if side == "L" else "RIGHT GUNNER"
	z.system = "crew"
	z.center = center
	z.size = size
	z.max_hp = GUNNER_HP
	z.hp = GUNNER_HP
	z.coverage = 0.7                 # a man doesn't fill his box
	z.pass_through = 0.4
	z.params = {"role": "gunner", "wounded_below": 0.75}
	zones.append(z)
	by_id[z.id] = z
	return z


## 0 = fit (or no such seat), 1 = wounded, 2 = dead.
func crew_state(id: String) -> int:
	var z := zone(id)
	if z == null or z.system != "crew":
		return 0
	if z.hp <= 0.0:
		return 2
	return 1 if z.fraction() < float(z.p("wounded_below", 0.6)) else 0


## All of it in two bits a seat, for co-op and the replay.
func crew_bits() -> int:
	var bits := 0
	for i in CREW_SEATS.size():
		bits |= crew_state(CREW_SEATS[i]) << (i * 2)
	return bits


## The aircraft crashed: everyone but the pilot at the controls is thrown about (his own luck is
## the player's, EvadeDirector). `odds`: x = the chance to be killed, y = to be hurt.
func crash_crew(odds: Vector2) -> void:
	for z in zones:
		if z.system != "crew" or z.hp <= 0.0 or z.id == flying:
			continue
		var roll := _rng.randf()
		if roll < odds.x:
			damage_zone(z, z.max_hp * 2.0)
		elif roll < odds.x + odds.y:
			damage_zone(z, maxf(0.0, z.hp - z.max_hp * 0.3))


# --- per step ----------------------------------------------------------------------------
## Run fires, leaks and the transmission, then write the damage onto the flight model.
func update(dt: float, fm: HeliFlightModel) -> void:
	var running := fm.engine_on and fm.power_available > 0.0
	_update_fires(dt, fm.engine_on)
	# fuel
	var was := fuel
	burn_now = 0.0
	if running:
		# a helicopter's engines drink by the power they give: least at 60 to 80 kt, most in a hover or a climb
		var lever := fm.collective
		if not plane and not fm.on_ground:
			lever = FuelPlan.CRUISE_COLLECTIVE * fm.shaft_w / fm.aero.hover_w / maxf(fm.power_available, 0.1)
		burn_now = fuel_burn * FuelPlan.scale * FuelPlan.burn_factor(lever, fm.rpm, fm.power_available)
	fuel = maxf(0.0, fuel - (fuel_leak + burn_now) * dt)
	if was > 0.0 and fuel <= 0.0:
		_event("FUEL EXHAUSTED: ENGINES FLAMED OUT", 2, "fuel_out", null)
	elif was >= fuel_capacity * LOW_FUEL and fuel < fuel_capacity * LOW_FUEL:
		_event("FUEL LOW: LAND NOW", 2, "fuel_low", null)
	elif bingo > 0.0 and fuel < bingo and not _bingo_called and fuel >= fuel_capacity * LOW_FUEL:
		_bingo_called = true
		_event("BINGO FUEL: RETURN TO BASE", 1, "bingo", null)
	# transmission running out of oil (the worse one, with two gearboxes like the Chinook's)
	var tx := _worst("transmission")
	if tx and not seized:
		if tx.hp <= 0.0:
			seized = true
		elif tx.fraction() < float(tx.p("oil_leak_below", 0.6)):
			oil_time += dt * (2.0 if fm.rpm > 0.5 else 0.3)
			if oil_time >= float(tx.p("run_dry_s", 60.0)):
				seized = true
				_wear_out(tx, tx.hp)
				tx.hp = 0.0
				_event("TRANSMISSION SEIZED", 2, "destroyed", tx)
	# hydraulic fluid running out of the holes, tail gearbox oil
	for z in zones:
		if z.leak_t <= 0.0 or z.depressurised:
			continue
		z.leak_t += dt
		if z.system == "hydraulics" and z.leak_t >= float(z.p("leak_s", 45.0)):
			_depressurise(z)
		elif z.system == "tail_rotor" and z.hp > 0.0 \
				and z.leak_t >= float(z.p("gearbox_run_dry_s", 90.0)) * (1.0 if fm.rpm > 0.5 else 4.0):
			z.leak_t = 0.0
			_wear_out(z, z.hp)
			z.hp = 0.0
			_event("TAIL ROTOR DRIVE FAILED", 2, "destroyed", z)
	if _jam_pending:
		_jam_pending = false
		pedals_jammed = true
		jammed_pedals = clampf(fm.pedals, -1.0, 1.0)
		_event("RUDDER JAMMED" if plane else "TAIL ROTOR CONTROL JAMMED", 2, "tr_jam", null)
	if keep_wear and not fm.on_ground:
		_hold_together(dt)
	_surge_t += dt
	if takeover_left > 0.0:
		takeover_left -= dt
		if takeover_left <= 0.0:
			var c := zone(flying)
			_event((c.name if c else "COPILOT") + " HAS THE CONTROLS", 1, "takeover", c)
	_apply(fm)


## A patched part may give way in the air, once a flight: the worse worn, the sooner.
func _hold_together(dt: float) -> void:
	if _gave_way:
		return
	var weak := []
	var over := 0.0
	for z in zones:
		if z.system in GIVING_WAY and z.hp > z.max_hp * 0.5 and float(wear.get(z.id, 0.0)) >= GIVES_WAY_FROM:
			weak.append(z)
			over += float(wear[z.id])
	if not weak.is_empty() and _rng.randf() < over * GIVES_WAY * dt / 60.0:
		give_way(weak[_rng.randi() % weak.size()])


## The patch on `z` fails: an engine surges, hydraulics or a fuel cell leak, the tail rotor bites less.
func give_way(z: Zone) -> void:
	_gave_way = true
	_event(z.name + ": A FIELD REPAIR GAVE WAY", 1, "gave_way", z)
	var to: float = {"engine": 0.3, "hydraulics": float(z.p("leak_below", 0.75)) - 0.1,
		"tail_rotor": float(z.p("gearbox_leak_below", 0.5)) + 0.05}.get(z.system, 0.6)
	damage_zone(z, z.hp - z.max_hp * to, true)
	if z.system == "hydraulics" and z.leak_t <= 0.0 and not z.depressurised:
		z.leak_t = 0.001
	elif z.system == "fuel":
		fuel_leak += float(z.p("leak_kg_s_per_hit", 0.5))


func _apply(fm: HeliFlightModel) -> void:
	fm.clear_damage()
	# power from the engines
	var power := 0.0
	var any_engine := false
	for z in zones:
		if z.system != "engine":
			continue
		any_engine = true
		var share := float(z.p("power_share", 0.5))
		match z.status():
			Status.DESTROYED: share = 0.0
			Status.CRITICAL:
				# a shot-up engine surges: the power hunts up and down
				var ph := float(z.id.hash() % 100) * 0.1
				var surge := 0.5 + 0.5 * sin(_surge_t * 1.7 + ph) * sin(_surge_t * 0.63 + ph * 2.0)
				share *= float(z.p("damaged_power", 0.7)) * lerpf(1.0, 0.75, surge)
		if z.shut_down or z.flamed_out:
			share = 0.0
		if keep_wear:
			share *= 1.0 - WORN_POWER * float(wear.get(z.id, 0.0))
		share *= float(throttles.get(z.id, 1.0))
		if z.on_fire:
			share *= 0.8
		power += share
	if not any_engine:
		power = 1.0
	if fuel <= 0.0:
		power = 0.0
	var tx := _first("transmission")
	if seized:
		power = 0.0
		fm.rotor_brake = float(tx.p("seized_rotor_brake", 0.35)) if tx else 0.35
	fm.power_available = power

	var noise := 0.0
	for z in zones:
		match z.system:
			"main_rotor":
				if z.part_of != "":
					continue
				if z.hp <= 0.0:
					fm.rotor_thrust_scale = 0.0
					noise += 1.0
				else:
					fm.rotor_thrust_scale *= lerpf(float(z.p("min_lift", 0.8)), 1.0, z.fraction())
					noise += float(z.p("vibration", 0.3)) * (1.0 - z.fraction())
			"tail_rotor":
				if z.hp <= 0.0:
					fm.tail_rotor_lost = true
					fm.yaw_authority = 0.0
				else:
					fm.yaw_authority *= lerpf(float(z.p("min_authority", 0.35)), 1.0, z.fraction())
			"tail_boom":
				if z.hp <= 0.0:
					fm.tail_rotor_lost = true
					fm.yaw_authority = 0.0
				if tail_separated:
					fm.tail_off = true
			"structure":
				if z.hp <= 0.0 and bool(z.p("critical", true)):
					# the airframe is coming apart
					fm.rotor_thrust_scale *= 0.4
					fm.control_authority *= 0.4
					noise += 0.6
				elif z.hp <= 0.0:
					fm.yaw_authority *= 0.8
	# boost off: every hydraulic system gone, the controls are heavy and the servos judder
	if hydraulics_failed():
		fm.control_authority *= float(boost_off["authority"])
		fm.control_lag = float(boost_off["lag"])
		fm.yaw_authority *= float(boost_off["pedals"])
		noise += 0.12
	fm.control_lag *= pit_boost
	fm.pedals_jammed = pedals_jammed
	fm.jammed_pedals = jammed_pedals
	# the pilot flying
	var pilot := zone(flying)
	if pilot:
		var wb := float(pilot.p("wounded_below", 0.6))
		if pilot.fraction() < wb:
			var hurt := 1.0 - pilot.fraction() / wb
			fm.control_authority *= lerpf(1.0, 0.6, hurt)
			noise += 0.35 * hurt
	fm.control_noise = minf(noise, 1.2)


## The most shot-up zone of a system (the first one when they are all alike).
func _worst(system: String) -> Zone:
	var out: Zone = null
	for z in zones:
		if z.system == system and z.part_of == "" and (out == null or z.fraction() < out.fraction()):
			out = z
	return out


func _first(system: String) -> Zone:
	for z in zones:
		if z.system == system and z.part_of == "":
			return z
	return null


## Nobody's hands on the controls: while the other pilot takes over they stay where they were;
## with nobody left, the slumped pilot lets the stick fall forward and sideways.
func override_controls(fm: HeliFlightModel, dt: float) -> void:
	if takeover_left > 0.0 or flying == "":
		if _frozen.is_empty():
			_frozen = {"collective": fm.collective, "cyclic": fm.cyclic, "pedals": fm.pedals}
		if takeover_left > 0.0:
			fm.collective = _frozen["collective"]
			fm.cyclic = _frozen["cyclic"]
			fm.pedals = _frozen["pedals"]
			return
		var c: Vector2 = _frozen["cyclic"]
		_frozen["cyclic"] = c.move_toward(Vector2(0.45, 0.6), dt * 0.12)
		_frozen["pedals"] = move_toward(float(_frozen["pedals"]), 0.35, dt * 0.1)
		_frozen["collective"] = move_toward(float(_frozen["collective"]), 0.2, dt * 0.02)
		fm.collective = _frozen["collective"]
		fm.cyclic = _frozen["cyclic"]
		fm.pedals = _frozen["pedals"]
	else:
		_frozen.clear()
	_heavy_controls(fm, dt)


## Boost off: the stick and the lever only move as fast as the pilot can shove them against the
## blade forces, so they trail the hands (and the tilt of the phone).
func _heavy_controls(fm: HeliFlightModel, dt: float) -> void:
	if not hydraulics_failed():
		_boost_hands.clear()
		return
	if _boost_hands.is_empty():
		_boost_hands = {"cyclic": fm.cyclic, "collective": fm.collective}
	var c: Vector2 = (_boost_hands["cyclic"] as Vector2).move_toward(fm.cyclic, float(boost_off["stick_rate"]) * dt)
	var l := move_toward(float(_boost_hands["collective"]), fm.collective, float(boost_off["lever_rate"]) * dt)
	_boost_hands["cyclic"] = c
	_boost_hands["collective"] = l
	fm.cyclic = c
	fm.collective = l


func can_fly() -> bool:
	return flying != "" and takeover_left <= 0.0


# --- fire --------------------------------------------------------------------------------
## Fit the aircraft's fire bottles: one name per shot. `auto_first`: the first fires by itself.
func set_extinguishers(names: Array, auto_first: bool = false, success: float = 0.8) -> void:
	bottle_names.clear()
	for n in names:
		bottle_names.append(String(n))
	bottles_left = bottle_names.size()
	auto_first_shot = auto_first
	bottle_success = success


func any_fire() -> bool:
	return burning() != null


## The engine that has been burning longest, or null.
func burning() -> Zone:
	var best: Zone = null
	for z in zones:
		if z.on_fire and (best == null or z.fire_t > best.fire_t):
			best = z
	return best


## The bottle the next shot comes from ("" when they are all used).
func next_bottle() -> String:
	if bottles_left <= 0 or bottle_names.is_empty():
		return ""
	return bottle_names[bottle_names.size() - bottles_left]


## The crew pull the burning engine's fire handle and fire the next bottle into it. Pulling the
## handle shuts that engine's fuel off, so it gives no more power. Returns what happened:
## "out", "still_burning", "no_fire", "empty", "none_fitted".
func discharge(shut_engine: bool = true) -> String:
	if bottle_names.is_empty():
		return "none_fitted"
	var z := burning()
	if z == null:
		return "no_fire"
	if bottles_left <= 0:
		return "empty"
	var bottle := next_bottle()
	bottles_left -= 1
	_event(bottle, 0, "fire_bottle", z)
	if shut_engine and z.system == "engine":
		z.shut_down = true
	if _rng.randf() < bottle_success:
		_fire_out(z)
		_event(z.name + " FIRE OUT (%s)" % bottle, 1, "fire_out", z)
		return "out"
	_event(z.name + " STILL BURNING" + (": FIRE " + next_bottle() if bottles_left > 0 else ""), 2, "fire_ext_failed", z)
	return "still_burning"


## Fresh bottles fitted (FOB). True if any were missing.
func refill_extinguishers() -> bool:
	var was := bottles_left
	bottles_left = bottle_names.size()
	return was < bottles_left


func _fire_out(z: Zone) -> void:
	z.on_fire = false
	z.fire_t = 0.0
	z.starved_t = 0.0


## Burn: the engine itself while it lasts, the transmission and airframe around it (heat),
## for as long as fuel reaches it. With the fuel cut it dies down after `burnout_s`.
func _update_fires(dt: float, engines_on: bool) -> void:
	for z in zones:
		if not z.on_fire:
			continue
		z.fire_t += dt
		var dps := float(z.p("fire_dps", 4.0))
		var fed := engines_on and not z.shut_down and fuel > 0.0
		if not fed:
			z.starved_t += dt
			dps *= 0.5
		if z.hp > 0.0:
			damage_zone(z, dps * dt, true)
		for target_id: String in z.p("fire_spreads_to", ["transmission", "fuselage"]):
			var t := zone(target_id)
			if t and t.hp > 0.0:
				damage_zone(t, dps * float(z.p("fire_spread", 0.3)) * dt, true)
		if not fed and z.starved_t >= float(z.p("burnout_s", 20.0)):
			_fire_out(z)
			_event(z.name + " FIRE OUT", 1, "fire_out", z)
		elif z.on_fire and auto_first_shot and z.fire_t >= auto_delay \
				and bottles_left == bottle_names.size() and bottles_left > 0:
			discharge(false)      # AUTO mode: the first shot goes by itself; the engine keeps running


# --- readouts ----------------------------------------------------------------------------
## New things that happened since the last call: [{text, level (0 info, 1 caution, 2 warning),
## type, zone (id or "")}]. Types: fire, fire_bottle (text = which bottle), fire_out,
## fire_ext_failed, leak, passenger_hit, crew_killed, crew_wounded,
## uncontrolled, takeover, destroyed, critical, damaged, bingo, fuel_low, fuel_out,
## engine_out (flameout), hyd_leak, hyd_press (one system gone), hyd_fail (all gone: boost off),
## tr_oil (tail gearbox leaking), tr_jam (tail rotor pitch control jammed), gave_way (a worn part).
func pop_events() -> Array:
	var e := _events
	_events = []
	return e


func _event(text: String, level: int, type: String, z: Zone) -> void:
	_events.append({"text": text, "level": level, "type": type, "zone": z.id if z else ""})


## The caution panel: what is wrong right now, as [text, level] (1 amber, 2 red).
func warnings(fm: HeliFlightModel = null) -> Array:
	var out := []
	for z in zones:
		if z.part_of != "":
			continue
		var s := z.status()
		match z.system:
			"engine":
				if z.on_fire: out.append([z.name + " FIRE", 2])
				if z.shut_down and s != Status.DESTROYED: out.append([z.name + " SHUT DOWN", 1])
				elif z.flamed_out and s != Status.DESTROYED: out.append([z.name + " OUT", 2])
				elif s == Status.DESTROYED: out.append([z.name + " OUT", 2])
				elif s == Status.CRITICAL: out.append([z.name + " LOW POWER", 1])
			"transmission":
				if seized: out.append(["XMSN SEIZED", 2])
				elif z.fraction() < float(z.p("oil_leak_below", 0.6)):
					out.append(["XMSN OIL PRESS  %ds" % int(maxf(0.0, float(z.p("run_dry_s", 60.0)) - oil_time) / 2.0), 2])
			"main_rotor":
				if s == Status.DESTROYED: out.append(["MAIN ROTOR FAILURE", 2])
				elif s >= Status.DAMAGED and z.hp < patched_hp(z) - 0.01: out.append(["ROTOR DAMAGE", 1 if s == Status.DAMAGED else 2])
			"tail_rotor":
				if s == Status.DESTROYED: out.append(["TAIL ROTOR FAILURE", 2])
				elif z.leak_t > 0.0:
					out.append(["TAIL GBX OIL  %ds" % int(maxf(0.0, float(z.p("gearbox_run_dry_s", 90.0)) - z.leak_t)), 2])
				elif s >= Status.DAMAGED and z.hp < patched_hp(z) - 0.01: out.append(["TAIL ROTOR DAMAGE", 1])
			"hydraulics":
				if z.depressurised:
					if not hydraulics_failed(): out.append([z.name + " PRESS", 1])
				elif z.leak_t > 0.0:
					out.append([z.name + " LEAK  %ds" % int(maxf(0.0, float(z.p("leak_s", 45.0)) - z.leak_t)), 1])
			"tail_boom":
				if s == Status.DESTROYED: out.append(["TAIL CONTROLS" if plane else "TAIL ROTOR DRIVE", 2])
				elif s == Status.CRITICAL: out.append([z.name, 1])
			"structure":
				if s >= Status.CRITICAL: out.append([z.name, 2 if s == Status.DESTROYED else 1])
			"crew":
				if s == Status.DESTROYED: out.append([z.name + " KILLED", 2])
				elif z.fraction() < float(z.p("wounded_below", 0.6)): out.append([z.name + " WOUNDED", 1])
	if fuel_leak > 0.0 and fuel > 0.0:
		out.append(["FUEL LEAK", 1])
	if fuel <= 0.0:
		out.append(["FUEL EXHAUSTED", 2])
	elif fuel < fuel_capacity * LOW_FUEL:
		out.append(["FUEL LOW", 2])
	elif bingo > 0.0 and fuel < bingo:
		out.append(["BINGO FUEL", 1])
	if not bottle_names.is_empty() and bottles_left == 0 and any_fire():
		out.append(["FIRE BOTTLES EMPTY", 2])
	if hydraulics_failed():
		out.append(["HYDRAULICS: BOOST OFF", 2])
	if pedals_jammed:
		out.append(["RUDDER" if plane else "TAIL ROTOR CONTROL", 2])
	if flying == "":
		out.append(["NO PILOT", 2])
	if fm and not plane and not fm.on_ground and fm.rpm < 0.9 and fm.rpm > 0.0:
		out.append(["LOW ROTOR RPM", 2])
	return out


## For a damage diagram: [id, name, status, fraction] of each zone with its own hit points.
func summary() -> Array:
	var out := []
	for z in zones:
		if z.part_of == "" and z.system != "cabin":
			out.append([z.id, z.name, z.status(), z.fraction()])
	return out


# --- geometry ----------------------------------------------------------------------------
## Distance along the ray to where it enters the box (0 if it starts inside), or -1.
static func _ray_box(o: Vector3, d: Vector3, c: Vector3, s: Vector3) -> float:
	var lo := c - s * 0.5
	var hi := c + s * 0.5
	var t0 := 0.0
	var t1 := INF
	for i in 3:
		if absf(d[i]) < 1e-8:
			if o[i] < lo[i] or o[i] > hi[i]:
				return -1.0
		else:
			var ta := (lo[i] - o[i]) / d[i]
			var tb := (hi[i] - o[i]) / d[i]
			t0 = maxf(t0, minf(ta, tb))
			t1 = minf(t1, maxf(ta, tb))
			if t0 > t1:
				return -1.0
	return t0


## Distance to where the ray crosses a disc (a flat cylinder), or -1.
static func _ray_disc(o: Vector3, d: Vector3, z: Zone) -> float:
	var n := z.axis
	var denom := d.dot(n)
	var h := (z.center - o).dot(n)
	if absf(denom) > 1e-4:
		# through the faces: where it crosses the mid plane
		var t := h / denom
		if t < 0.0:
			return -1.0
		var q := o + d * t - z.center
		if (q - n * q.dot(n)).length() <= z.radius:
			return t
		return -1.0
	# edge on: inside the thickness, closest approach to the hub within the radius
	if absf(h) > z.thickness * 0.5:
		return -1.0
	var tc := (z.center - o).dot(d)
	if tc < 0.0:
		return -1.0
	var r := (o + d * tc - z.center)
	if r.length() > z.radius:
		return -1.0
	return maxf(0.0, tc - sqrt(z.radius * z.radius - r.length_squared()))
