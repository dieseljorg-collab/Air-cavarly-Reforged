class_name EnemyAntiAir
extends RefCounted
## Enemy riflemen shooting at the helicopter. Plain logic with no scene nodes (ports to Unity):
## it decides who fires, when, and with what launch velocity; EnemyRounds then flies each round
## (Ballistics: drop, drag, time of flight) and traces it through the aircraft's hit zones.
##
## Riflemen fire short bursts at an aircraft in the air within `range_airborne`, or one sitting on
## the ground within `range_landed`, if they can see it. They aim at where it will be when the
## round arrives and hold over for the drop, but most under-lead a moving target and guess the
## range (so the holdover) only roughly, and suppression spoils their aim. A soldier busy with
## infantry close by keeps fighting them instead.
##
## Rounds: AK 7.62x39 for riflemen, PKM / SVD 7.62x54R for machine gunners and snipers, PG-7V
## rockets for RPG gunners (slow and arcing: much harder to lead, but it hurts). Gunners on the
## technicals' DShK fire 12.7x108 armour-piercing incendiary: the round that gets through the
## armour plate the rifles cannot. ZU-23-2 crews fire 23x152 from twin barrels, far out.
## A ZSU-23-4 Shilka lays four of those barrels by radar: see RADAR_*.

const MUZZLE_VELOCITY := 715.0       # m/s, the AK's 7.62x39 (the default round)
const ROUND := "762x39"

var range_airborne := 380.0
var range_landed := 110.0
var ground_fight_range := 60.0       # a ground target this close takes priority over the aircraft
var round_damage := 9.0
var spread_deg := 0.9                # aiming error of an average shooter, one sigma
var range_error := 0.15              # how far off an average shooter's range guess is, one sigma
var burst := Vector2i(3, 6)
var burst_gap := 0.11
var rest := Vector2(1.2, 2.8)

## Per role, where it differs from the rifle: round (Ballistics.ROUNDS), damage, spread (deg, one
## sigma), burst (min, max rounds), gap and rest (seconds), range (fraction of the rifle's range),
## tracer (every n-th round of a shooter is a tracer).
const ROLE_FIRE := {
	"machine_gunner": {"round": "762x54r", "burst": Vector2i(8, 16), "gap": 0.075, "spread": 1.3, "rest": Vector2(1.5, 3.0),
		"tracer": 3},
	"sniper": {"round": "762x54r", "burst": Vector2i(1, 1), "spread": 0.35, "damage": 14.0, "rest": Vector2(2.5, 4.5),
		"range": 1.2, "range_error": 0.07},
	"dshk": {"round": "127x108", "burst": Vector2i(5, 10), "gap": 0.1, "spread": 0.55, "damage": 40.0,
		"rest": Vector2(1.5, 3.0), "range": 1.6, "range_error": 0.12, "tracer": 3},
	# KPVT 14.5 mm in a BPU-1 turret (BRDM-2, BTR-70): steadier than a DShK on a pickup, longer reach
	"kpvt": {"round": "145x114", "burst": Vector2i(4, 8), "gap": 0.1, "spread": 0.45, "damage": 60.0,
		"rest": Vector2(1.5, 3.0), "range": 1.8, "range_error": 0.1, "tracer": 3},
	# ZU-23-2: two 23 mm barrels at ~2,000 rounds a minute between them, a reflex sight that works
	# out the lead, and reach out to ~1,200 m: the one gun here that is built to kill aircraft
	"zu23": {"round": "23x152", "burst": Vector2i(8, 14), "gap": 0.035, "spread": 0.15, "damage": 75.0,
		"rest": Vector2(1.5, 3.2), "range": 3.2, "range_error": 0.05, "tracer": 3, "lead_sight": true},
	# ZSU-23-4: four barrels laid by radar. It has to track an aircraft for a while first ("radar"),
	# and an aircraft down low is lost in the ground clutter
	"shilka": {"round": "23x152", "burst": Vector2i(14, 24), "gap": 0.03, "spread": 0.18, "damage": 60.0,
		"rest": Vector2(1.6, 3.0), "range": 3.6, "range_error": 0.02, "tracer": 3, "lead_sight": true, "radar": true},
	# 2A42 on the BMP-2: 30 mm shells in short bursts at the slow rate, a gun sight that can look up
	# but no radar and no lead computer: dangerous to a helicopter that hovers or flies straight
	"2a42": {"round": "30x165", "burst": Vector2i(4, 8), "gap": 0.16, "spread": 0.28, "damage": 95.0,
		"rest": Vector2(1.6, 3.2), "range": 2.6, "range_error": 0.08, "tracer": 2},
	# NATO's vehicles against Soviet aircraft (AirDefense with side FRIENDLY). The Bradley's sight can
	# look up but has no radar; the Vulcan has a radar that measures the range and sets the lead
	"m242": {"round": "25x137", "burst": Vector2i(4, 8), "gap": 0.3, "spread": 0.24, "damage": 80.0,
		"rest": Vector2(1.6, 3.2), "range": 2.6, "range_error": 0.08, "tracer": 1},
	"m2hb": {"round": "127x99", "burst": Vector2i(6, 12), "gap": 0.11, "spread": 0.5, "damage": 40.0,
		"rest": Vector2(1.5, 3.0), "range": 1.7, "range_error": 0.12, "tracer": 5},
	"vulcan": {"round": "20x102", "burst": Vector2i(20, 32), "gap": 0.034, "spread": 0.2, "damage": 60.0,
		"rest": Vector2(1.4, 2.6), "range": 3.1, "range_error": 0.02, "tracer": 4, "lead_sight": true},
	"mg3": {"round": "762x51", "burst": Vector2i(10, 18), "gap": 0.055, "spread": 0.7, "damage": 11.0,
		"rest": Vector2(1.5, 3.0), "range": 1.3, "range_error": 0.13, "tracer": 4},
	"pkt": {"round": "762x54r", "burst": Vector2i(8, 15), "gap": 0.08, "spread": 0.7, "damage": 11.0,
		"rest": Vector2(1.6, 3.2), "range": 1.3, "range_error": 0.13, "tracer": 4},
	"rh202": {"round": "20x139", "burst": Vector2i(5, 10), "gap": 0.07, "spread": 0.26, "damage": 62.0,
		"rest": Vector2(1.6, 3.2), "range": 2.6, "range_error": 0.08, "tracer": 2},
	# Gepard: twin 35 mm laid by radar like the Shilka's, slower but each shell counts for more
	"gepard": {"round": "35x228", "burst": Vector2i(10, 18), "gap": 0.055, "spread": 0.16, "damage": 95.0,
		"rest": Vector2(1.6, 3.0), "range": 3.6, "range_error": 0.02, "tracer": 3, "lead_sight": true, "radar": true, "tag": "GP"},
	# SA-8: the radar needs the same lock as the Shilka's, then a missile leaves the launcher
	# ("sam", AirDefense fires it). near: closer than this (m) it cannot. Chaff, the jammer and flying low work.
	"osa": {"round": "127x108", "burst": Vector2i(1, 1), "rest": Vector2(9.0, 14.0), "range": 8.5, "radar": true, "tag": "8",
		"sam": true, "near": 300.0},
	"rpg": {"round": "pg7v", "burst": Vector2i(1, 1), "spread": 1.2, "damage": 150.0, "rest": Vector2(9.0, 14.0),
		"range": 0.75, "rocket": true, "tracer": 1},
	# HeliHunters: marksmen with a scoped SVD picking off the pilot from far out, and RPG teams
	# whose loader has the next rocket ready (rest is for gunner + loader; alone it takes longer)
	"hunter_sniper": {"round": "762x54r", "burst": Vector2i(1, 1), "spread": 0.22, "damage": 45.0, "rest": Vector2(3.0, 5.0),
		"range": 2.1, "range_error": 0.05},
	"hunter_rpg": {"round": "pg7v", "burst": Vector2i(1, 1), "spread": 1.0, "damage": 150.0, "rest": Vector2(5.0, 7.0),
		"range": 0.8, "rocket": true, "tracer": 1},
}

## A hunter's aim spread and range error, times this: moving fast (settle 0) .. hovering (settle 1).
const SETTLE_AIM := Vector2(1.8, 0.45)
## Without his loader an RPG hunter rests this much longer between rockets.
const NO_LOADER_REST := 1.7

## Radar guns ("radar" in ROLE_FIRE): seconds of unbroken track before they fire, the height above
## the ground (m) an aircraft has to be at to be tracked, how fast the track fades once it is lost
## (times real time), and the range (m) inside which the gunner needs no radar.
const RADAR_LOCK := 2.5
const RADAR_FLOOR := 20.0
const RADAR_FADE := 2.0
const RADAR_BLIND := 450.0
## Against an aircraft that jams (RadarDefence): the lock builds this much slower and holds only this
## long before it breaks. A bundle of chaff breaks the track this often and blinds the radar a while (s).
const JAM_SLOWS := 0.35
const JAM_HOLD := 1.6
const CHAFF_BREAKS := 0.65
const CHAFF_BLINDS := 2.5

## Brain ids whose radar is following an aircraft, after the last `update`; and those that picked it
## up just now (SoldierBrains).
var tracking := {}
var new_tracks: Array[SoldierBrain] = []

## How fast a shoulder-fired burst opens up (times 1 - the side's recoil trait, per round).
const SPRAY_CLIMB := 1.2

var _state := {}                     # brain id -> {cd, left}
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = 99) -> void:
	_rng.seed = seed_value


## One step. `shooters`: SoldierBrains that may fire (enemies of the aircraft). `aim_point`: the
## aircraft's centre in world space, `vel` its velocity. Returns the rounds fired this step as
## {shooter, from (muzzle), dir (unit), vel (launch velocity), round, damage, rocket, tracer}:
## hand them to EnemyRounds.fire to fly them.
## `crew_point`: the pilot's seat in world space (snipers among the HeliHunters aim there; INF =
## the centre). `ecm`: what the aircraft has against radars. `settle`: HeliHunters.settle() for this aircraft (how long it has hung about).
## The longest reach of any weapon, times range_airborne.
func longest_reach() -> float:
	if _longest <= 0.0:
		_longest = 1.0
		for r: Dictionary in ROLE_FIRE.values():
			if not r.has("sam"):
				_longest = maxf(_longest, float(r.get("range", 1.0)))
	return _longest


## How far brain `b` may have to look for aircraft, times range_airborne.
func reach_of(b: SoldierBrain) -> float:
	if b.vehicle and VehicleBrain.KINDS[b.vehicle.kind].has("sam"):
		return float(ROLE_FIRE[String(b.vehicle.stat("aa_fire"))]["range"])
	return longest_reach()
var _longest := 0.0


## `id` is nowhere near an aircraft: his burst is over.
func forget(id: int) -> void:
	_state.erase(id)
	tracking.erase(id)


## The radar of brain `id` has its lock: the guns are laid.
func locked(id: int) -> bool:
	return float((_state.get(id, {}) as Dictionary).get("lock", 0.0)) >= RADAR_LOCK


## The track is broken: the radar has to find the aircraft and start again.
func _break_track(b: SoldierBrain, st: Dictionary, blind: float) -> void:
	st["lock"] = 0.0
	st["held"] = 0.0
	st["blind"] = blind
	tracking.erase(b.id)


## One step of a radar gun's tracking; true once it may fire. Line of sight is looked at a few
## times a second.
func _radar(dt: float, b: SoldierBrain, st: Dictionary, dist: float, clear_of_ground: bool, eye: Vector3, at: Vector3,
		obstacles: Array[AABB], ecm: RadarDefence = null) -> bool:
	st["blind"] = maxf(0.0, float(st.get("blind", 0.0)) - dt)
	if ecm and tracking.has(b.id):
		var tried: Dictionary = st.get_or_add("chaff", {})
		for id: int in ecm.chaff_near():
			if not tried.has(id):
				tried[id] = true
				if _rng.randf() < CHAFF_BREAKS:
					_break_track(b, st, CHAFF_BLINDS)
	if float(st["blind"]) > 0.0:
		return false
	var jammed := ecm != null and ecm.jamming() and dist > RadarDefence.BURN_THROUGH
	st["look"] = float(st.get("look", 0.0)) - dt
	if float(st["look"]) <= 0.0:
		st["look"] = 0.25
		st["sees"] = CombatMath.has_los(eye, at, obstacles)
	var lock := float(st.get("lock", 0.0))
	if bool(st.get("sees", false)) and (clear_of_ground or dist < RADAR_BLIND):
		lock = minf(lock + dt * (JAM_SLOWS if jammed else 1.0), RADAR_LOCK)
		if not tracking.has(b.id):
			tracking[b.id] = true
			new_tracks.append(b)
	else:
		lock = maxf(lock - dt * RADAR_FADE, 0.0)
		if lock <= 0.0:
			tracking.erase(b.id)
		st["lock"] = lock
		return false
	st["lock"] = lock
	if jammed and lock >= RADAR_LOCK:
		st["held"] = float(st.get("held", 0.0)) + dt
		if float(st["held"]) > JAM_HOLD:
			_break_track(b, st, 0.0)
			return false
	else:
		st["held"] = 0.0
	return lock >= RADAR_LOCK


func update(dt: float, shooters: Array, aim_point: Vector3, vel: Vector3, airborne: bool, obstacles: Array[AABB],
		crew_point := Vector3.INF, settle := 0.0, ecm: RadarDefence = null) -> Array:
	var shots := []
	new_tracks.clear()
	var clear_of_ground := airborne and aim_point.y - CombatMath.ground_y(aim_point.x, aim_point.z) > RADAR_FLOOR
	var max_range := range_airborne if airborne else range_landed
	for b: SoldierBrain in shooters:
		var mounted := b.is_vehicle_gunner()
		if not b.fighting() or not (b.on_ground() or mounted) or (mounted and String(b.vehicle.stat("aa_fire")) == ""):
			forget(b.id)
			continue
		var st: Dictionary = _state.get(b.id, {"cd": _rng.randf_range(0.0, rest.y), "left": 0, "n": 0})
		_state[b.id] = st
		st["cd"] = float(st["cd"]) - dt
		var hunter := not mounted and b.heli_hunter != "" and b.role in ["sniper", "rpg"]
		var rf: Dictionary = ROLE_FIRE.get(String(b.vehicle.stat("aa_fire")), ROLE_FIRE["dshk"]) if mounted \
			else ROLE_FIRE["hunter_" + b.role] if hunter else ROLE_FIRE.get(b.role, {})
		var target_point := crew_point if hunter and b.role == "sniper" and crew_point != Vector3.INF else aim_point
		# hunters: the longer the aircraft hangs about, the better they have its range and lead
		var settled := lerpf(SETTLE_AIM.x, SETTLE_AIM.y, clampf(settle, 0.0, 1.0)) if hunter else 1.0
		# a mounted gunner stands in the truck bed behind the gun
		var eye := b.pos + Vector3(0, 1.3 if mounted else CombatMath.EYE_STANDING, 0)
		var dist := eye.distance_to(target_point)
		# hunters watch the landing zones: an aircraft on the ground is as much a target as one in the air
		# so do the men holding the line round a hot LZ (HotLz)
		var reach := range_airborne if hunter or b.has_meta("lz_threat") else max_range
		if dist > reach * float(rf.get("range", 1.0)):
			st["left"] = 0
			tracking.erase(b.id)
			st["lock"] = 0.0
			continue
		if rf.has("radar"):
			if not _radar(dt, b, st, dist, clear_of_ground, eye, target_point, obstacles, ecm):
				st["left"] = 0
				continue
			b.target = null         # the aircraft comes first
		elif b.target != null and b.target.alive() and (mounted or b.target.pos.distance_to(b.pos) < ground_fight_range):
			continue      # busy with the fight on the ground (a mounted gun has one barrel)
		if float(st["cd"]) > 0.0:
			continue
		if not mounted and b.suppression > float(b.team_trait("pinned")):
			# pinned down (the door gunners hosing his position): head down, no aimed fire
			st["left"] = 0
			st["cd"] = 0.3
			continue
		if rf.has("sam"):
			if dist > float(rf["near"]):
				st["cd"] = _rng.randf_range(rf["rest"].x, rf["rest"].y)
				shots.append({"shooter": b, "sam": true})
			continue
		if int(st["left"]) <= 0:
			if not CombatMath.has_los(eye, target_point, obstacles):
				st["cd"] = 0.5
				continue
			var bu: Vector2i = rf.get("burst", burst)
			st["left"] = _rng.randi_range(bu.x, bu.y)
			# each burst starts from a fresh guess of the range (so of the holdover)
			st["range_guess"] = 1.0 + _rng.randfn(0.0, float(rf.get("range_error", range_error)) * settled / maxf(_skill(b, mounted), 0.3))
			st["i"] = 0
		st["left"] = int(st["left"]) - 1
		st["n"] = int(st.get("n", 0)) + 1
		var re: Vector2 = rf.get("rest", rest)
		st["cd"] = float(rf.get("gap", burst_gap)) if int(st["left"]) > 0 else _rng.randf_range(re.x, re.y) * (1.0 + b.suppression)
		if hunter and b.role == "rpg" and (b.buddy == null or not b.buddy.alive()):
			st["cd"] = float(st["cd"]) * NO_LOADER_REST
		var rid: String = rf.get("round", ROUND)
		var v0 := Ballistics.velocity(rid)
		# where it will be when the round gets there (most under-lead), and the holdover for the
		# drop on the way, from the range they think it is at
		var tf := Ballistics.flight_time(rid, dist)
		var lead := _rng.randf_range(0.3, 1.0) if not hunter else _rng.randf_range(lerpf(0.5, 0.9, settle), 1.0)
		if rf.get("lead_sight", false):
			lead = _rng.randf_range(0.75, 1.05)      # an AA sight: the gunner lays the ring ahead
		var aim := target_point + vel * tf * lead
		var guess := maxf(float(st.get("range_guess", 1.0)), 0.2)
		var held := Ballistics.aim_dir(eye, eye + (aim - eye) * guess, rid, Vector3.ZERO, 1)
		var sigma := deg_to_rad(float(rf.get("spread", spread_deg)) * settled * (1.0 + 2.5 * b.suppression) / maxf(_skill(b, mounted), 0.3))
		# held on full auto from the shoulder, the muzzle climbs off the aircraft round by round
		if not mounted and b.role != "machine_gunner":
			sigma *= 1.0 + SPRAY_CLIMB * float(st.get("i", 0)) * (1.0 - float(b.team_trait("recoil")))
		st["i"] = int(st.get("i", 0)) + 1
		var dir := _scatter(held, sigma)
		var every := int(rf.get("tracer", 2 if b.id % 2 == 0 else 0))
		shots.append({"shooter": b, "from": eye, "dir": dir, "vel": dir * v0, "round": rid,
			"damage": float(rf.get("damage", round_damage)), "rocket": rf.get("rocket", false),
			"tracer": every > 0 and int(st["n"]) % every == 0, "hunter": hunter})
	return shots


## The shooter's marksmanship with this weapon (a mounted gun: just their own).
func _skill(b: SoldierBrain, mounted: bool) -> float:
	if mounted or b.heli_hunter != "":
		return b.skill
	var rs: Dictionary = b.team_trait("role_skill")
	return b.skill * float(rs.get(b.role, 1.0))


## Turn `d` by a random angle with a normal spread of `sigma` radians.
func _scatter(d: Vector3, sigma: float) -> Vector3:
	var side := d.cross(Vector3.UP)
	if side.length() < 0.01:
		side = Vector3.RIGHT
	side = side.normalized()
	var up := side.cross(d).normalized()
	return (d + side * _rng.randfn(0.0, sigma) + up * _rng.randfn(0.0, sigma)).normalized()
