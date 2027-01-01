class_name HotLz
extends RefCounted
## A hot LZ dust-off: the unit calling for the medevac is still in contact. The enemy line sits
## CONTACT_RANGE out on one side of the landing zone (dug in, watching the LZ: they shoot at an
## aircraft sitting there from rifle range, not only at one flying over), a sniper has the LZ
## from high ground, and an RPG team waits further out (all on the far side from the base) and comes running when an aircraft sits
## down (HeliHunters). The unit tells the pilot where the enemy is and which way to come in, and
## waves them off while the enemy line is still shooting (shoot it up first, or come in fast).
##
## On the ground the door gunners hose the enemy line (the crew put them first and rest less
## between bursts) while the buddies carry the wounded over. Every second on the ground counts:
## after PUSH_AFTER seconds the enemy line pushes in on the LZ, after REINFORCE_AFTER more of
## them come up, and the sniper and the RPG team zero in all the while.
##
## Owned and stepped by MedevacSite (kind "hot"). Plain logic over Battlefield's SoldierBrains.

const CONTACT_RANGE := Vector2(210.0, 290.0)   # m from the LZ to the enemy line
const CONTACT_ROLES := ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman"]
const LINE_GAP := 9.0                # m between men along the enemy line
const SNIPER_RING := Vector2(260.0, 460.0)
const RPG_FROM := Vector2(290.0, 350.0)   # the RPG team waits this far out on the enemy side (about
                                          # 20 s of running from rocket range of the LZ)
const PUSH_AFTER := 25.0             # s on the ground before the enemy line pushes in
const PUSH_TO := 120.0               # ... to this far from the LZ
const REINFORCE_AFTER := 45.0        # s on the ground before more of them come up
const REINFORCE_ROLES := ["rpg", "rifleman", "machine_gunner", "rifleman"]
const BRIEF_RANGE := 2500.0          # the unit talks the pilot in from this far
const WAVE_OFF_RANGE := 900.0        # ... and waves them off from this close while it is too hot
const TOO_HOT := 3                   # enemy shooters still in the fight: too hot to land
const CALL_GAP := 25.0
const CREW_PRIORITY := 90.0          # door gunners: enemies at the LZ come first (metres of priority)
const CREW_REST := 0.5               # ... and they rest this much between bursts while on the LZ
const ON_LZ := 260.0                 # m: landed this close counts as sitting on the LZ

var battle: Battlefield
var site: MedevacSite
var sector := Vector3.FORWARD        # unit vector from the LZ towards the enemy line
var enemy_at := Vector3.ZERO         # middle of the enemy line
var contact: Array[SoldierBrain] = []
var sniper: SoldierBrain
var rpg_team: Array[SoldierBrain] = []
var reinforcements: Array[SoldierBrain] = []
var ground_time := 0.0               # s the aircraft has been sitting on the LZ this time
var total_ground := 0.0              # s on the LZ, all landings
var landings := 0
var pushed := false
var reinforced := false
var briefed := false
var cleared_said := false

var _rng := RandomNumberGenerator.new()
var _said := {}                      # call key -> time
var _time := 0.0
var _crew: CrewGunners
var _crew_rest := Vector2.ZERO
var _landed_before := false
var _off_t := 0.0                    # s since the aircraft was last sitting on the LZ
const LIFTED := 3.0                  # ... this long off it (a bounce, a shuffle) and it has gone


## Put the enemy around the LZ. `cfg` (all optional): "roles" (Array, the enemy line), "range"
## (m), "sniper" (bool), "rpg_team" (bool), "bearing" (radians, where the enemy is; random if
## absent), "seed".
func setup(b: Battlefield, s: MedevacSite, cfg := {}) -> void:
	battle = b
	site = s
	if cfg.has("seed"):
		_rng.seed = int(cfg["seed"])
	else:
		_rng.randomize()
	# the enemy is out on the far side from the base, more or less (none spawn in its safe zone)
	var away := site.at - battle.safe_center
	var out_bearing := atan2(away.x, -away.z) if Vector2(away.x, away.z).length() > 1.0 else 0.0
	var bearing: float = cfg.get("bearing", out_bearing + _rng.randf_range(-1.75, 1.75))
	var r: float = cfg.get("range", _rng.randf_range(CONTACT_RANGE.x, CONTACT_RANGE.y))
	if not cfg.has("bearing"):
		# a side from which they can see the LZ (the hills hide it from most of them otherwise)
		for k in 16:
			var b2 := out_bearing + _rng.randf_range(-1.75, 1.75)
			var r2 := _rng.randf_range(CONTACT_RANGE.x, CONTACT_RANGE.y)
			if _sees_lz(site.at + Vector3(sin(b2), 0, -cos(b2)) * r2):
				bearing = b2
				r = r2
				break
	sector = Vector3(sin(bearing), 0, -cos(bearing))     # compass bearing: 0 = north (-Z)
	enemy_at = _ground(site.at + sector * r)
	var roles: Array = cfg.get("roles", CONTACT_ROLES)
	contact = _line(roles, enemy_at, "Contact")
	if cfg.get("sniper", true):
		var spot := HeliHunters.ridge_spot(site.at, SNIPER_RING.x, SNIPER_RING.y, [enemy_at], _rng)
		if spot == Vector3.INF or battle._too_close_to_base(spot):
			spot = _ground(site.at + sector.rotated(Vector3.UP, 0.6) * SNIPER_RING.y)
		if not battle._too_close_to_base(spot):
			var d := site.at - spot
			sniper = battle._new_hunter(-4, "sniper", "%s sniper" % _tag(), spot, atan2(-d.x, -d.z))
			sniper.perch = true
			sniper.set_meta("lz_threat", true)
			battle.hunters.add_team("sniper", [sniper])
	if cfg.get("rpg_team", true):
		var at := _ground(site.at + sector.rotated(Vector3.UP, _rng.randf_range(-0.5, 0.5)) * _rng.randf_range(RPG_FROM.x, RPG_FROM.y))
		if not battle._too_close_to_base(at):
			var d := site.at - at
			var face := atan2(-d.x, -d.z)
			var gunner := battle._new_hunter(-4, "rpg", "%s RPG team" % _tag(), at, face)
			var lp := _ground(at + sector.cross(Vector3.UP) * 3.0)
			var loader := battle._new_hunter(-4, "rifleman", "%s RPG loader" % _tag(), lp, face)
			loader.heli_hunter = "rpg"
			gunner.buddy = loader
			loader.buddy = gunner
			for m in [gunner, loader]:
				m.set_meta("lz_threat", true)
			rpg_team = [gunner, loader]
			battle.hunters.add_team("rpg", rpg_team)


func _tag() -> String:
	return "%s contact" % site.callsign


func _ground(p: Vector3) -> Vector3:
	p = CombatMath.clear_spot(p, battle.obstacles, 0.8)
	p.y = battle.ground_y(p)
	return p


## A firing position near `p` that can see the LZ over the hills: tries a little to either side
## and walks in towards the LZ (not closer than 110 m) until one does; `p` itself if none does.
func _sighted(p: Vector3) -> Vector3:
	var side := sector.cross(Vector3.UP)
	for k in 8:
		for off in [0.0, 25.0, -25.0, 50.0, -50.0]:
			var q := _ground(p.lerp(site.at, 0.07 * k) + side * off)
			if Vector2(q.x - site.at.x, q.z - site.at.z).length() < 110.0:
				continue
			if _sees_lz(q):
				return q
	return _ground(p)


func _sees_lz(p: Vector3) -> bool:
	p = _ground(p)
	return CombatMath.has_los(p + Vector3(0, CombatMath.EYE_STANDING, 0), site.at + Vector3(0, 2.0, 0), battle.obstacles)


## Enemy fighters spread along a line across `sector` at `centre`, facing the LZ.
func _line(roles: Array, centre: Vector3, tag: String) -> Array[SoldierBrain]:
	var men := battle.spawn_hunters(centre, roles, centre, "%s %s" % [site.callsign, tag])
	var side := sector.cross(Vector3.UP)
	var n := men.size()
	for i in n:
		var m := men[i]
		var p := _sighted(centre + side * (float(i) - 0.5 * float(n - 1)) * LINE_GAP + sector * _rng.randf_range(-6.0, 6.0))
		m.pos = p
		m.guard_post = p
		m.holds_post = true
		var d := site.at - p
		m.guard_facing = atan2(-d.x, -d.z)
		m.facing = m.guard_facing
		m.state = SoldierBrain.State.GUARD
		m.set_meta("lz_threat", true)
		m._go(p, SoldierBrain.WALK)
	return men


## Enemy at the LZ still putting rounds out (alive, not run off, not pinned by the door guns).
func heat() -> int:
	var n := 0
	for m in contact + reinforcements:
		if m.fighting() and not m.fled and m.suppression <= float(m.team_trait("pinned")):
			n += 1
	return n


## Enemy at the LZ still in the fight at all.
func enemy_left() -> int:
	var n := 0
	for m in contact + reinforcements + rpg_team + ([sniper] if sniper else []):
		if m.fighting() and not m.fled:
			n += 1
	return n


func on_lz(h: Helicopter) -> bool:
	var hp := h.global_position
	return h.is_landed() and Vector2(hp.x - site.at.x, hp.z - site.at.z).length() < ON_LZ


## One tick (from MedevacSite.step). `waiting`: casualties still on the ground.
func step(dt: float, h: Helicopter, waiting: int) -> void:
	_time += dt
	var hp := h.global_position
	var d := Vector2(hp.x - site.at.x, hp.z - site.at.z).length()
	var here := on_lz(h)
	if waiting > 0 and not briefed and d < BRIEF_RANGE:
		briefed = true
		_say("brief", "%s: LZ IS HOT. ENEMY %s OF US, %d M. COME IN FROM THE %s, FAST AND LOW" % [
			site.callsign, RadioCalls._compass_word(sector), int(site.at.distance_to(enemy_at)),
			RadioCalls._compass_word(-sector)], 6.0, true)
	if waiting > 0 and not here and d < WAVE_OFF_RANGE and d > ON_LZ:
		if heat() >= TOO_HOT:
			_say("too_hot", "%s: LZ TOO HOT, WAVE OFF. HIT THE ENEMY %s OF US FIRST" % [site.callsign, RadioCalls._compass_word(sector)], 4.0)
		elif briefed and not cleared_said and enemy_left() > 0:
			cleared_said = true
			_say("cleared", "%s: THAT'S GOT THEIR HEADS DOWN. COME IN NOW" % site.callsign, 4.0, true)
	_off_t = 0.0 if here else _off_t + dt
	if here or (_landed_before and _off_t < LIFTED and d < ON_LZ):
		if not _landed_before:
			_landed_before = true
			landings += 1
			ground_time = 0.0
			if waiting > 0:
				_say("down", "%s: TAKING FIRE FROM THE %s. LOADING NOW, KEEP THEIR HEADS DOWN" % [site.callsign, RadioCalls._compass_word(sector)], 4.0, true)
			_crew_suppress(h, true)
		ground_time += dt
		total_ground += dt
		if waiting > 0 and ground_time > 15.0 and not pushed:
			_say("quick", "%s: MAKE IT QUICK, THEY'RE ZEROING IN ON YOU" % site.callsign, 3.0)
		if ground_time > PUSH_AFTER and not pushed:
			_push_in()
		if ground_time > REINFORCE_AFTER and not reinforced:
			_reinforce()
	elif _landed_before:
		_landed_before = false
		_crew_suppress(h, false)


## Door gunners: the enemy at the LZ first, and shorter breaks between bursts, while sitting on it.
func _crew_suppress(h: Helicopter, on: bool) -> void:
	var crew: CrewGunners = h.guns.crew if h.guns and "crew" in h.guns else null
	if on:
		if crew == null:
			return
		_crew = crew
		_crew_rest = crew.rest
		crew.rest = crew.rest * CREW_REST
		if not crew.weapons_free:
			_say("hold", "CREW CHIEF: WE'RE TAKING FIRE AND THE GUNS ARE ON HOLD", 3.0)
	elif _crew:
		_crew.rest = _crew_rest
		_crew = null


## Lift off when the aircraft goes (the site is done): put the crew back to normal.
func release() -> void:
	if _crew:
		_crew.rest = _crew_rest
		_crew = null


func _push_in() -> void:
	pushed = true
	var side := sector.cross(Vector3.UP)
	var n := contact.size()
	var moved := 0
	for i in n:
		var m := contact[i]
		if not m.fighting() or m.fled:
			continue
		var p := _ground(site.at + sector * PUSH_TO + side * (float(i) - 0.5 * float(n - 1)) * LINE_GAP * 1.5)
		if battle._too_close_to_base(p):
			continue
		m.move_to(p, true)
		moved += 1
	if moved > 0:
		_say("push", "%s: THEY'RE PUSHING IN ON THE LZ FROM THE %s" % [site.callsign, RadioCalls._compass_word(sector)], 4.0, true)


func _reinforce() -> void:
	reinforced = true
	var from := _ground(site.at + sector.rotated(Vector3.UP, _rng.randf_range(-0.4, 0.4)) * 420.0)
	if battle._too_close_to_base(from):
		return
	reinforcements = _line(REINFORCE_ROLES, from, "Reinforcements")
	for m in reinforcements:
		m.holds_post = true
		var p := _ground(site.at + (m.pos - site.at).normalized() * PUSH_TO * 1.3)
		m.move_to(p, true)
	if not reinforcements.is_empty():
		_say("more", "%s: MORE OF THEM COMING FROM THE %s. GET OUT OF HERE" % [site.callsign, RadioCalls._compass_word(sector)], 4.0, true)


func _say(key: String, text: String, seconds: float, once := false) -> void:
	if _said.has(key) and (once or _time - float(_said[key]) < CALL_GAP):
		return
	_said[key] = _time
	site._say(text, seconds)


## HUD mark for the enemy line while it is in the fight.
func hud_marks() -> Array:
	var n := 0
	var c := Vector3.ZERO
	for m in contact + reinforcements:
		if m.fighting() and not m.fled:
			n += 1
			c += m.pos
	if n == 0:
		return []
	return [{"at": c / float(n), "label": "ENEMY x%d" % n, "colour": SmokeMarker.RED}]
