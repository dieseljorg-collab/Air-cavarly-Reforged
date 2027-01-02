class_name Wingmen
extends Node
## Friendly AI helicopters flying with the player (free flight and the dynamic campaign), so a
## solo sortie isn't a lonely one. Each wingman is a real aircraft model (a Helicopter with
## `remote` on, drawn like a co-op player's) flown by a WingmanPilot.
##
## Roles:
##  - gunship (AH-6, UH-1B): escorts the player and makes rocket / gun runs on enemies near
##    them; on ATTACK it works over the enemy position nearest the player.
##  - lift (UH-60): carries its own squad. In formation it just follows (door gunners cover);
##    on ATTACK it flies an air assault: lands its squad short of the nearest enemy position,
##    goes back to the base, and once the position falls (or the squad is hurt) picks them up
##    and takes them on to the next one, via the base for replacements.
## Door gunners on any wingman shoot at enemies they can see, less accurately than the player.
##
## Orders (MENU > WINGMEN, or N): ESCORT -> ATTACK -> RTB. Wingmen start their engines when the
## player does and lift off with them; they land beside the player when the player lands.
## Damage is the aircraft's real hit-location model: a badly hit wingman goes home for repairs,
## one shot down comes down where it is (its crew start a CSAR call if none is running) and a
## replacement launches from the base a few minutes later.

const ORDERS := ["escort", "attack", "rtb"]
const ORDER_TEXT := {"escort": "ESCORT", "attack": "ATTACK", "rtb": "RTB"}
## Who comes along for 1, 2, 3 wingmen by default: [aircraft id, role, callsign]. The player
## can choose each one's aircraft and role (SETTINGS > AI WINGMEN > AIRCRAFT, GameSettings.
## wingman_fleet); fleet() is what actually flies.
const FLEET := [["ah6", "gunship", "VIPER 2"], ["uh60", "lift", "HAWK 3"], ["uh1b", "gunship", "SABRE 4"]]
## Gunship callsigns by wingman slot (a lift ship is always HAWK).
const GUNSHIP_NAMES := ["VIPER", "COBRA", "SABRE"]
## A lift wingman carries at most this many of its own troops (a Chinook seats 28: a phone
## would struggle with that many more soldiers on the map).
const LIFT_SQUAD_MAX := 16
const ROLE_TEXT := {"gunship": "GUNSHIP: rocket and gun runs", "lift": "LIFT: air assaults with its own squad"}
## Formation slots in the player's frame (x right, y up, z back), metres.
const SLOTS := [Vector3(40, 6, 35), Vector3(-45, 4, 40), Vector3(85, 10, 75)]
## Parking spots at the base (the co-op pads beside the main one).
const HOMES := [Vector3(-62, 0, 30), Vector3(62, 0, 30), Vector3(-31, 0, 2)]
const ENGAGE_NEAR_PLAYER := 900.0    # escorts go for enemies this close to the player
const ENGAGE_LEASH := 1600.0          # and give up on them this far from the player
const GUN_RANGE := 650.0
const ROCKET_RANGE := Vector2(320.0, 780.0)
const ROCKET_MISS := 10.0           # m: fires a pair only if it would land this close to the target
const RUN_BREAK := 260.0
const LZ_STANDOFF := 330.0            # the lift lands its squad this far short of the position
const REPLACE_AFTER := 180.0          # seconds before a lost wingman is replaced
const DAMAGED_RTB := 0.55             # integrity below which a wingman goes home for repairs

var battle: Battlefield
var heli: Helicopter                  # the player's
var controls: TouchControls
var bullets: Bullets
var air_defense: AirDefense
var audio: GameAudio
var csar: Node                        # CsarDirector, when there is one
var ground: Callable
var order := "escort"
## Escorts go for enemies this close to the player (tests turn it off).
var engage_radius := ENGAGE_NEAR_PLAYER
## A strike called in on the radio (MarineDirector): gunships work over the ground round this
## point until strike_left runs out. INF = none.
var strike_point := Vector3.INF
var strike_left := 0.0
const STRIKE_RADIUS := 180.0
var wingmen: Array = []               # Wingman
var _spawned := 0
var _pending: Array = []              # [seconds left, fleet index] replacements on the way
var _wrecks: Array = []               # [Helicopter, seconds since the crash]
var _rng := RandomNumberGenerator.new()


class Wingman extends RefCounted:
	var index := 0                    # fleet / slot / home index
	var heli: Helicopter
	var pilot := WingmanPilot.new()
	var role := "gunship"
	var callsign := ""
	var state := "parked"
	var state_t := 0.0
	var home := Vector3.ZERO
	var home_yaw := 0.0
	var squad: Squad
	# attack runs
	var target: Variant = null        # SoldierBrain / VehicleBrain / Node3D (aircraft)
	var target_pos := Vector3.INF
	var phase := "in"
	var break_point := Vector3.ZERO
	var pairs_this_run := 0
	var trim := Vector3.ZERO           # aim correction from where the rockets would land (_rocket_trim)
	var trim_t := 0.0
	var rocket_miss := INF            # m: how far off a pair fired now would land
	var scan_t := 0.0
	# the lift's air assault
	var site := -1
	var lz := Vector3.ZERO
	var land_at := Vector3.ZERO
	var crew: CrewGunners             # its door gunners
	var said := {}                    # message key -> time it was last said
	var down := false
	var shot_t := 0.0


func setup(b: Battlefield, h: Helicopter, c: TouchControls, p_bullets: Bullets, ad: AirDefense, au: GameAudio, count: int) -> void:
	battle = b
	heli = h
	controls = c
	bullets = p_bullets
	air_defense = ad
	audio = au
	ground = heli.fm.ground_height
	_rng.randomize()
	for i in mini(count, fleet().size()):
		_spawn(i, false)
	if controls:
		controls.action.connect(_on_action)
		_update_label()


func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_N and controls:
		controls.action.emit("wingmen")


func _on_action(id: String) -> void:
	if id != "wingmen" or wingmen.is_empty():
		return
	set_order(ORDERS[(ORDERS.find(order) + 1) % ORDERS.size()])


## ESCORT, ATTACK or RTB, for every wingman.
func set_order(o: String) -> void:
	order = o
	_update_label()
	match o:
		"escort": _radio("WINGMEN: FORMING ON YOU", 3.0)
		"attack":
			var s := _site_near(heli.global_position)
			_radio("WINGMEN: ATTACKING %s" % (battle.site_name(s).to_upper() if s >= 0 else "TARGETS OF OPPORTUNITY"), 3.0)
		"rtb": _radio("WINGMEN: RETURNING TO BASE", 3.0)
	for w: Wingman in wingmen:
		if w.down:
			continue
		w.target = null
		if w.state in ["run", "lz_in", "unload", "pickup", "boarding", "to_base", "rearm", "form", "land_near", "attack_site"]:
			_set_state(w, "decide")


## Call the gunships onto `at` for `seconds` (a radio call from the ground). Returns the
## callsigns that answer ("" when no gunship is up or able).
func strike(at: Vector3, seconds := 90.0) -> String:
	var who := PackedStringArray()
	for w: Wingman in wingmen:
		if w.down or w.role != "gunship" or _needs_base(w):
			continue
		who.append(w.callsign)
	if who.is_empty():
		return ""
	strike_point = at
	strike_left = seconds
	for w: Wingman in wingmen:
		if not w.down and w.role == "gunship" and w.state in ["form", "decide", "attack_site", "run", "land_near", "strike"]:
			w.target = null
			_set_state(w, "decide")
	return ", ".join(who)


func _update_label() -> void:
	if controls:
		controls.labels["wingmen"] = "WINGMEN: %s" % ORDER_TEXT[order]


# --- making them -------------------------------------------------------------------------------
## The roles `def` can fly as a wingman: "gunship" needs rockets or a fixed gun, "lift" seats.
static func roles_for(def: AircraftDef) -> Array:
	var out := []
	if def.plane:
		return out                     # an aeroplane can neither hover nor land in a field
	if not def.rocket_muzzles.is_empty() or not def.fixed_gun.is_empty():
		out.append("gunship")
	if not def.seats.is_empty():
		out.append("lift")
	return out


static func callsign_for(i: int, role: String) -> String:
	return "%s %d" % ["HAWK" if role == "lift" else GUNSHIP_NAMES[i % GUNSHIP_NAMES.size()], i + 2]


## The wingmen as chosen in the settings: [aircraft id, role, callsign] per slot. A choice
## whose model is missing or that can't fly that role falls back to the default for the slot.
static func fleet() -> Array:
	var out := []
	var chosen := GameSettings.wingman_fleet()
	for i in FLEET.size():
		var id: String = FLEET[i][0]
		var role: String = FLEET[i][1]
		if i < chosen.size():
			var parts := String(chosen[i]).split(":")
			if parts.size() == 2 and AircraftDef.ORDER.has(parts[0]):
				var d := AircraftDef.by_id(parts[0])
				if d.available() and roles_for(d).has(parts[1]):
					id = parts[0]
					role = parts[1]
		out.append([id, role, callsign_for(i, role)])
	return out


## Set before setup() to fly these instead of the settings' fleet ([id, role, callsign] each);
## MARINE mode's escort gunship.
var fleet_override: Array = []


func _spawn(i: int, announce: bool) -> Wingman:
	var f: Array = fleet_override[i] if i < fleet_override.size() else fleet()[i]
	var def := AircraftDef.by_id(f[0])
	if not def.available():
		def = AircraftDef.by_id(AircraftDef.DEFAULT)
	var w := Wingman.new()
	w.index = i
	w.role = f[1]
	w.callsign = f[2]
	w.home = HOMES[i]
	w.home.y = float(ground.call(w.home))
	w.home_yaw = 0.0
	var h := Helicopter.new()
	h.remote = true
	h.def = def
	h.spawn = w.home
	h.name = "Wingman_%d" % _spawned
	_spawned += 1
	get_parent().add_child(h)
	w.heli = h
	h.fm.ground_height = ground
	h.fx.mirror = false                       # its own damage model drives the smoke and fire
	h.remote_bullets = bullets
	h.guns.bullets = bullets
	h.cannon.bullets = bullets
	h.cannon.rearm()
	h.rockets.ground_height = ground
	h.rockets.blast = battle.blast_at
	h.rockets.rearm()
	h.rockets.fired.connect(func(at: Vector3) -> void: battle.rocket.emit(at, SoldierBrain.FRIENDLY))
	h.remote_round.connect(func(lf: Vector3, ld: Vector3, dmg: float, rid: String, speed: float) -> void:
		_hit(w, lf, ld, dmg, rid, speed))
	w.pilot.configure(def.flight)
	w.pilot.reset(w.home, w.home_yaw)
	battle.other_aircraft.append(h)
	if air_defense:
		if air_defense.targets.is_empty():
			air_defense.targets.append(heli)
		air_defense.targets.append(h)
	if audio:
		audio.add_remote_aircraft(h)
	if w.role == "lift" and not def.seats.is_empty():
		w.squad = battle.add_squad(10 + _spawned, h, -1, mini(def.seats.size(), LIFT_SQUAD_MAX))
	var tag := Label3D.new()
	tag.name = "Callsign"
	tag.text = w.callsign
	tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	tag.fixed_size = true
	tag.pixel_size = 0.0011
	tag.font_size = 26
	tag.outline_size = 8
	tag.no_depth_test = true
	tag.modulate = Color(0.55, 1.0, 0.6)
	tag.position = Vector3(0, 5.0, 0)
	h.add_child(tag)
	wingmen.append(w)
	_apply(w)
	if announce:
		_radio("%s: LAUNCHING FROM THE BASE" % w.callsign, 3.0)
	return w


# --- every frame ---------------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if battle == null or get_tree().paused:
		return
	step(dt)


## One step of every wingman (tests call this directly).
func step(dt: float) -> void:
	if strike_point != Vector3.INF:
		strike_left -= dt
		if strike_left <= 0.0:
			strike_point = Vector3.INF
	for w: Wingman in wingmen.duplicate():
		if not is_instance_valid(w.heli):
			wingmen.erase(w)
			continue
		w.state_t += dt
		if w.down:
			if not w.pilot.crashed and w.pilot.fall(dt, ground):
				_crashed(w)
		else:
			_think(w, dt)
			_door_guns(w, dt)
			_check_damage(w, dt)
		_apply(w)
	for p: Array in _pending:
		p[0] -= dt
	for p: Array in _pending.duplicate():
		if p[0] <= 0.0:
			_pending.erase(p)
			_spawn(p[1], true)
	for wr: Array in _wrecks.duplicate():
		wr[1] += dt
		var h: Helicopter = wr[0]
		if not is_instance_valid(h):
			_wrecks.erase(wr)
		elif wr[1] > 300.0 and h.global_position.distance_to(heli.global_position) > 900.0:
			_wrecks.erase(wr)
			h.queue_free()


## Copy the pilot's state onto the aircraft that is drawn.
func _apply(w: Wingman) -> void:
	var fm := w.heli.fm
	var p := w.pilot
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
	w.heli.global_transform = Transform3D(fm.basis, fm.pos)


func _set_state(w: Wingman, s: String) -> void:
	w.state = s
	w.state_t = 0.0
	w.pilot.aim_at = Vector3.INF


func _player_flying() -> bool:
	return not heli.fm.on_ground and not heli.fm.crashed and heli.fm.radar_alt_ft() > 10.0


func _player_yaw() -> float:
	var f := -heli.fm.basis.z
	return atan2(-f.x, -f.z) if Vector2(f.x, f.z).length() > 0.1 else 0.0


# --- the brain -----------------------------------------------------------------------------------
func _think(w: Wingman, dt: float) -> void:
	var p := w.pilot
	p.missile = w.heli.break_from()
	if w.state != "run" and w.state != "attack_site":
		_cannon(w, dt, false)
	match w.state:
		"parked":
			p.park(dt, ground, heli.fm.engine_on and order != "rtb" or (order == "attack" and _player_flying()))
			if strike_point != Vector3.INF and w.role == "gunship":
				p.spool(dt, true)
			if p.ready_to_fly() and (_player_flying() or (order == "attack" and _attack_work(w)) or (strike_point != Vector3.INF and w.role == "gunship")):
				_say(w, "airborne", "%s: AIRBORNE" % w.callsign, 2.0, 60.0)
				_set_state(w, "decide")
		"decide":
			_decide(w)
		"form":
			_fly_formation(w, dt)
			if (order == "attack" or (strike_point != Vector3.INF and w.role == "gunship")) and w.state_t > 2.0:
				_set_state(w, "decide")
			elif not _player_flying() and heli.fm.on_ground and not heli.fm.crashed:
				w.land_at = _landing_spot(w)
				_set_state(w, "land_near")
			elif w.role == "gunship":
				w.scan_t -= dt
				if w.scan_t <= 0.0:
					w.scan_t = 1.0
					var t = _find_target(w, heli.global_position, engage_radius)
					if t != null:
						_start_run(w, t)
		"land_near":
			if _player_flying() or heli.fm.crashed:
				_set_state(w, "decide")
			elif p.land(dt, w.land_at, ground):
				p.park(dt, ground, true)
		"run":
			_attack_run(w, dt)
		"attack_site":
			_attack_site(w, dt)
		"strike":
			_strike(w, dt)
		"lz_in":
			if p.land(dt, w.lz, ground):
				_apply(w)
				battle.request_drop(w.squad)
				_say(w, "lz", "%s: ON THE GROUND AT THE LZ, TROOPS OUT" % w.callsign, 3.0, 20.0)
				_set_state(w, "unload")
			elif w.state_t > 240.0:
				_set_state(w, "to_base")
		"unload":
			p.park(dt, ground, true)
			var riders := battle.aboard(w.squad)
			if (riders == 0 and not w.squad.drop_pending and w.state_t > 8.0) or w.state_t > 30.0:
				w.heli.set_cabin_doors(false)
				_radio("%s: TROOPS ARE ON THE GROUND AT %s, HEADING BACK" % [w.callsign, battle.site_name(w.site).to_upper()], 3.5)
				_set_state(w, "to_base")
		"pickup":
			var lead := _squad_leader(w)
			if lead == null:
				_set_state(w, "to_base")
			elif p.land(dt, w.land_at, ground):
				_apply(w)
				var who := _squad_on_ground(w)
				w.heli.set_cabin_doors(true)
				battle.call_aboard(who, w.squad)
				_set_state(w, "boarding")
			elif w.state_t > 240.0:
				_set_state(w, "to_base")
		"boarding":
			p.park(dt, ground, true)
			if (not w.squad.boarding and w.state_t > 3.0) or w.state_t > 60.0:
				w.heli.set_cabin_doors(false)
				_say(w, "extract", "%s: SQUAD ABOARD, %d PAX" % [w.callsign, battle.aboard(w.squad)], 2.5, 10.0)
				_set_state(w, "to_base")
		"to_base":
			if p.land(dt, w.home, ground):
				_set_state(w, "rearm")
		"rearm":
			p.park(dt, ground, order != "rtb")
			if w.state_t < dt * 1.5:
				_rearm(w)
			if w.squad and w.squad.boarding and w.state_t < 60.0:
				pass                          # replacements still walking out to us
			elif w.state_t > 15.0:
				if order == "rtb" or (not _player_flying() and order != "attack"):
					w.heli.set_cabin_doors(false)
					_set_state(w, "parked")
				elif p.ready_to_fly():
					_set_state(w, "decide")


## What to do now, from the order and the role.
func _decide(w: Wingman) -> void:
	var p := w.pilot
	if order == "rtb":
		_set_state(w, "to_base" if not _at_home(w) else "rearm")
		return
	if _needs_base(w):
		_set_state(w, "to_base" if not _at_home(w) else "rearm")
		return
	if strike_point != Vector3.INF and w.role == "gunship" and p.ready_to_fly():
		_set_state(w, "strike")
		return
	if order == "attack":
		if w.role == "lift" and w.squad:
			_plan_assault(w)
			return
		var s := _site_near(heli.global_position)
		if s >= 0:
			w.site = s
			_set_state(w, "attack_site")
			return
	if not _player_flying() and heli.fm.on_ground:
		if p.on_ground:
			_set_state(w, "parked" if _at_home(w) else "land_near")
			w.land_at = p.pos
		else:
			w.land_at = _landing_spot(w)
			_set_state(w, "land_near")
		return
	_set_state(w, "form")


func _at_home(w: Wingman) -> bool:
	return w.pilot.on_ground and Vector2(w.pilot.pos.x - w.home.x, w.pilot.pos.z - w.home.z).length() < 15.0


## Out of rockets and gun rounds, or badly hit: back to the base.
func _needs_base(w: Wingman) -> bool:
	if w.heli.damage.integrity() < DAMAGED_RTB:
		return true
	if w.role != "gunship":
		return false
	var rockets := w.heli.rockets.has_rockets() and w.heli.rockets.left > 0
	var gun := w.heli.cannon.fitted() and w.heli.cannon.ammo > 0
	return not rockets and not gun


func _rearm(w: Wingman) -> void:
	var h := w.heli
	var hurt := h.damage.integrity() < 0.999
	h.damage.reset()
	h.rockets.rearm()
	h.cannon.rearm()
	h.guns.rearm()
	if hurt:
		_say(w, "repaired", "%s: REPAIRED AND REARMED" % w.callsign, 2.5, 30.0)
	if w.squad:
		var r := battle.replenish_squad(w.home, 160.0, w.squad)
		if r[0] + r[1] > 0:
			w.heli.set_cabin_doors(true)


# --- formation -----------------------------------------------------------------------------------
func _slot_point(w: Wingman) -> Vector3:
	var yb := Basis(Vector3.UP, _player_yaw())
	return heli.global_position + yb * SLOTS[w.index % SLOTS.size()]


func _fly_formation(w: Wingman, dt: float) -> void:
	var p := w.pilot
	var slot := _slot_point(w)
	var pv := heli.fm.vel
	var to := slot - p.pos
	var want: Vector3
	if Vector2(to.x, to.z).length() > 400.0:
		want = to.normalized() * p.max_speed
	else:
		want = pv + to * 0.4
	want.y = pv.y + clampf(to.y * 0.5, -p.sink, p.climb)
	var face := Vector3.ZERO
	if Vector2(pv.x, pv.z).length() < 6.0 and Vector2(to.x, to.z).length() < 30.0:
		face = -heli.fm.basis.z               # hovering together: same heading as the leader
	p.steer(dt, want, ground, face)


## Beside the player, on the ground, clear of buildings.
func _landing_spot(w: Wingman) -> Vector3:
	var yb := Basis(Vector3.UP, _player_yaw())
	var off: Vector3 = SLOTS[w.index % SLOTS.size()]
	var at := heli.global_position + yb * Vector3(signf(off.x) * (30.0 + 25.0 * (w.index / 2)), 0.0, 12.0)
	at = CombatMath.clear_spot(at, battle.all_obstacles, 9.0)
	at.y = float(ground.call(at))
	return at


# --- gunships: attack runs ----------------------------------------------------------------------
func _site_near(from: Vector3) -> int:
	var best := -1
	var bd := INF
	for i in battle.site_count():
		if not battle.site_open(i):
			continue
		var d := from.distance_to(battle.site_position(i))
		if d < bd:
			bd = d
			best = i
	return best


## The nearest enemy (fighter, vehicle or hostile aircraft) within `radius` of `around`, that
## the wingman can see. Fighters shooting right now come first.
func _find_target(w: Wingman, around: Vector3, radius: float) -> Variant:
	var me := w.heli.global_position
	var best: Variant = null
	var bd := INF
	var r2 := radius * radius
	for s in battle.soldiers:
		if s.team != SoldierBrain.ENEMY or not s.alive() or s.lies_in_wait:
			continue
		if s.state == SoldierBrain.State.IN_VEHICLE and not s.is_vehicle_gunner():
			continue
		if s.pos.distance_squared_to(around) > r2:
			continue
		var d := s.pos.distance_to(me) * (0.6 if s.firing else 1.0)
		if d < bd and _can_see(me, s.pos + Vector3(0, 1.0, 0)):
			bd = d
			best = s
	if battle.motor_pool:
		for v: VehicleBrain in battle.motor_pool.vehicles:
			if v.team != SoldierBrain.ENEMY or v.destroyed or v.pos.distance_squared_to(around) > r2:
				continue
			var d := v.pos.distance_to(me) * 0.7
			if d < bd and _can_see(me, v.pos + Vector3(0, 1.5, 0)):
				bd = d
				best = v
	# hostile helicopters: only gunships with a fixed gun go for them (rockets burst on the ground)
	for a in (_air_targets() if w.heli.cannon.fitted() else []):
		var ap := (a as Node3D).global_position
		if ap.distance_squared_to(around) > r2 * 1.5:
			continue
		var d := ap.distance_to(me) * 0.5
		if d < bd:
			bd = d
			best = a
	return best


func _air_targets() -> Array:
	var out: Array = []
	var list = battle.get("air_targets")
	if list is Array:
		for a in list:
			if a is Node3D and is_instance_valid(a) and a.visible and not (a.get("fm") != null and a.fm.crashed):
				out.append(a)
	return out


func _can_see(from: Vector3, to: Vector3) -> bool:
	return CombatMath.ground == null or CombatMath.ground.clear_line(from, to)


func _target_alive(t: Variant) -> bool:
	if t == null:
		return false
	if t is SoldierBrain:
		return (t as SoldierBrain).alive()
	if t is VehicleBrain:
		return not (t as VehicleBrain).destroyed
	if t is Node3D:
		return is_instance_valid(t) and (t as Node3D).visible and not (t.get("fm") != null and t.fm.crashed)
	return false


func _target_point(t: Variant) -> Vector3:
	if t is SoldierBrain:
		return (t as SoldierBrain).pos + Vector3(0, 0.9, 0)
	if t is VehicleBrain:
		return (t as VehicleBrain).pos + Vector3(0, 1.2, 0)
	if t is Node3D and is_instance_valid(t):
		return t.aim_point() if t.has_method("aim_point") else (t as Node3D).global_position
	return Vector3.INF


## How fast the target moves (aircraft and vehicles; soldiers are slow enough to ignore).
func _target_vel(t: Variant) -> Vector3:
	if t is Node3D and is_instance_valid(t) and t.get("fm") != null:
		return t.fm.vel
	if t is VehicleBrain:
		return (t as VehicleBrain).forward() * (t as VehicleBrain).speed
	return Vector3.ZERO


func _start_run(w: Wingman, t: Variant) -> void:
	w.target = t
	w.phase = "in"
	w.pairs_this_run = 0
	if w.state != "run":
		if t is Node3D:
			_say(w, "engage_air", "%s: ENGAGING ENEMY HELICOPTER" % w.callsign, 2.5, 25.0)
		else:
			_say(w, "engage", "%s: ENGAGING" % w.callsign, 2.0, 25.0)
	_set_state(w, "run")


## Over the enemy position on ATTACK: find something there and go for it, circling meanwhile.
func _attack_site(w: Wingman, dt: float) -> void:
	var p := w.pilot
	if w.site < 0 or not battle.site_open(w.site) or order != "attack":
		if w.site >= 0 and not battle.site_open(w.site):
			_say(w, "clear", "%s: %s LOOKS CLEAR" % [w.callsign, battle.site_name(w.site).to_upper()], 3.0, 30.0)
		_set_state(w, "decide")
		return
	if _needs_base(w):
		_set_state(w, "to_base")
		return
	var c := battle.site_position(w.site)
	w.scan_t -= dt
	if w.scan_t <= 0.0:
		w.scan_t = 1.0
		var t = _find_target(w, c, 520.0)
		if t != null:
			_start_run(w, t)
			return
	# orbit 650 m out, counter-clockwise
	var off := Vector3(p.pos.x - c.x, 0, p.pos.z - c.z)
	if off.length() < 1.0:
		off = Vector3(1, 0, 0)
	var r := off.normalized()
	var tangent := Vector3(-r.z, 0, r.x)
	var want := tangent * minf(p.max_speed, 45.0) + r * (650.0 - off.length()) * 0.3
	var tgt_y := float(ground.call(p.pos)) + 70.0
	want.y = (tgt_y - p.pos.y) * 0.4
	p.steer(dt, want, ground)


## On a radio strike: go for what is round the strike point, circling it meanwhile.
func _strike(w: Wingman, dt: float) -> void:
	var p := w.pilot
	if strike_point == Vector3.INF:
		_say(w, "strike_done", "%s: OFF TARGET, BACK ON ESCORT" % w.callsign, 3.0, 30.0)
		_set_state(w, "decide")
		return
	if _needs_base(w):
		_say(w, "winchester", "%s: WINCHESTER, RTB TO REARM" % w.callsign, 3.0, 60.0)
		_set_state(w, "to_base")
		return
	var c := strike_point
	w.scan_t -= dt
	if w.scan_t <= 0.0:
		w.scan_t = 0.8
		var t = _find_target(w, c, STRIKE_RADIUS)
		if t != null:
			_start_run(w, t)
			return
	var off := Vector3(p.pos.x - c.x, 0, p.pos.z - c.z)
	if off.length() < 1.0:
		off = Vector3(1, 0, 0)
	var r := off.normalized()
	var tangent := Vector3(-r.z, 0, r.x)
	var want := tangent * minf(p.max_speed, 45.0) + r * (600.0 - off.length()) * 0.3
	if off.length() > 1500.0:
		want = -r * p.max_speed
	var tgt_y := float(ground.call(p.pos)) + 70.0
	want.y = (tgt_y - p.pos.y) * 0.4
	p.steer(dt, want, ground)


func _attack_run(w: Wingman, dt: float) -> void:
	var p := w.pilot
	var leash := heli.global_position if order != "attack" else (battle.site_position(w.site) if w.site >= 0 else heli.global_position)
	if strike_point != Vector3.INF:
		leash = strike_point
	if not _target_alive(w.target) or _target_point(w.target).distance_to(leash) > ENGAGE_LEASH:
		w.target = null
		# look for the next one close by before going back
		var t = _find_target(w, w.target_pos if w.target_pos != Vector3.INF else p.pos, 400.0)
		if t != null and not (t is Node3D) and w.target_pos.distance_to(leash) < ENGAGE_LEASH:
			w.target = t
		else:
			_cannon(w, dt, false)
			if strike_point != Vector3.INF:
				_set_state(w, "strike")
			else:
				_set_state(w, "attack_site" if order == "attack" and w.site >= 0 else "decide")
			return
	if _needs_base(w):
		_cannon(w, dt, false)
		_say(w, "winchester", "%s: WINCHESTER, RTB TO REARM" % w.callsign, 3.0, 60.0)
		_set_state(w, "to_base")
		return
	var tp := _target_point(w.target)
	w.target_pos = tp
	var to := tp - p.pos
	var flat := Vector3(to.x, 0, to.z)
	var dist := flat.length()
	var gy := float(ground.call(tp))
	var firing_gun := false
	var air := w.target is Node3D
	if w.phase == "in":
		var sp := p.max_speed if dist > 1300.0 else minf(p.max_speed, 42.0)
		var want := flat.normalized() * sp
		# dive in at about 14 degrees (from up to 160 m) with the nose on the target from 1.1 km:
		# steep enough that a small error in height doesn't throw the rounds long or short
		var alt := gy + clampf(dist * 0.25, 30.0, 160.0) if not air else maxf(tp.y, gy + 30.0)
		want.y = clampf((alt - p.pos.y) * 0.5, -p.sink, p.climb)
		var h := w.heli
		var rockets_now := not air and h.rockets.has_rockets() and h.rockets.left > 0 and w.pairs_this_run < 3 and dist > ROCKET_RANGE.x
		if air:
			# a helicopter: lead it with the gun, at its own height
			var tof := tp.distance_to(p.pos) / (h.cannon.velocity() * 0.8)
			p.aim_at = tp + _target_vel(w.target) * tof + Vector3(0, 0.5 * WingmanPilot.G * tof * tof, 0)
		elif dist < 1100.0:
			# hold the nose above the target by what the rounds will drop on the way
			var tof := rocket_time(dist, p.vel.length()) if rockets_now or not h.cannon.fitted() else dist / (h.cannon.velocity() * 0.8)
			# the rounds also keep the aircraft's own drift across the line of fire: take it off
			var line := to.normalized()
			var drift := p.vel - line * p.vel.dot(line)
			p.aim_at = tp + Vector3(0, 0.5 * WingmanPilot.G * tof * tof, 0) - drift * tof
			if rockets_now and dist < ROCKET_RANGE.y + 150.0:
				p.aim_at += _rocket_trim(w, tp, dt)
		p.steer(dt, want, ground, Vector3.ZERO, 12.0)
		var err := (-p.basis().z).angle_to((p.aim_at - p.pos).normalized()) if p.aim_at != Vector3.INF else PI
		if rockets_now and dist < ROCKET_RANGE.y and err < deg_to_rad(2.0) and w.rocket_miss < ROCKET_MISS:
			if h.rockets.fire_pair() == "" and h.rockets._cooldown >= HeliRockets.RELOAD - 0.001:
				w.pairs_this_run += 1
		if h.cannon.fitted() and not rockets_now and dist < GUN_RANGE + 150.0 and err < deg_to_rad(3.0) and (air or _clear_shot(p.pos, tp)):
			firing_gun = true
		if dist < RUN_BREAK:
			# break off to the side and go round again
			w.phase = "out"
			var side := 1.0 if _rng.randf() < 0.5 else -1.0
			var dir := flat.normalized() if dist > 1.0 else -p.forward()
			w.break_point = tp + dir * 450.0 + Vector3(-dir.z, 0, dir.x) * side * 450.0
			p.aim_at = Vector3.INF
	else:
		var to_b := w.break_point - p.pos
		var want := Vector3(to_b.x, 0, to_b.z).normalized() * p.max_speed
		var alt := float(ground.call(p.pos)) + 55.0
		want.y = clampf((alt - p.pos.y) * 0.4, -p.sink, p.climb)
		p.aim_at = Vector3.INF
		p.steer(dt, want, ground)
		if Vector2(to_b.x, to_b.z).length() < 120.0 or w.state_t > 40.0:
			w.phase = "in"
			w.pairs_this_run = 0
			w.trim = Vector3.ZERO
			w.rocket_miss = INF
			w.state_t = 0.0
	_cannon(w, dt, firing_gun)


## How much to move the aim so that a pair fired now lands on `tp`, from where the rockets really
## would come down (HeliRockets.impact_point, looked up ten times a second). Also keeps how far off
## that is: a hill in front of the target makes it a big miss.
func _rocket_trim(w: Wingman, tp: Vector3, dt: float) -> Vector3:
	w.trim_t -= dt
	if w.trim_t <= 0.0:
		w.trim_t = 0.1
		var at: Vector3 = w.heli.rockets.impact_point(w.pilot.vel)["point"]
		w.rocket_miss = at.distance_to(tp) if at != Vector3.INF else INF
		if w.rocket_miss < 60.0:
			w.trim = (w.trim + (tp - at) * 0.25).limit_length(25.0)
	return w.trim


## No ground between `from` and `to` (the last few metres don't count).
func _clear_shot(from: Vector3, to: Vector3) -> bool:
	for i in range(1, 12):
		var q := from.lerp(to + Vector3(0, 1, 0), i / 12.0)
		if q.y < float(ground.call(q)):
			return false
	return true


## Seconds a rocket takes to cover `dist` metres, fired from an aircraft doing `carrier` m/s
## (HeliRockets: off the rail, boosted for BURN_TIME, then coasting).
static func rocket_time(dist: float, carrier: float) -> float:
	var v0 := HeliRockets.LAUNCH_SPEED + carrier
	var a := HeliRockets.BOOST_ACCEL
	var tb := HeliRockets.BURN_TIME
	var s_burn := v0 * tb + 0.5 * a * tb * tb
	if dist <= s_burn:
		return (-v0 + sqrt(v0 * v0 + 2.0 * a * dist)) / a
	return tb + (dist - s_burn) / (v0 + a * tb)


func _cannon(w: Wingman, dt: float, trigger: bool) -> void:
	var c := w.heli.cannon
	if c == null or not c.fitted():
		return
	c.update(dt, trigger, w.pilot.vel)
	if c.firing:
		w.shot_t -= dt
		if w.shot_t <= 0.0:
			w.shot_t = 0.12
			battle.shot.emit(c.muzzle_transform().origin, "machine_gunner", SoldierBrain.FRIENDLY)


# --- the lift: air assault ---------------------------------------------------------------------
func _squad_members(w: Wingman) -> Array:
	var out: Array = []
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and battle.squad_of.get(s.id, -999) == w.squad.id:
			out.append(s)
	return out


func _squad_on_ground(w: Wingman) -> Array:
	return _squad_members(w).filter(func(s: SoldierBrain) -> bool: return s.on_ground() and not s.is_dead())


func _squad_leader(w: Wingman) -> SoldierBrain:
	var best: SoldierBrain = null
	for s: SoldierBrain in _squad_on_ground(w):
		if s.alive() and (best == null or s.is_leader):
			best = s
	return best


## Work for the lift on ATTACK: a squad to take somewhere or to fetch.
func _attack_work(w: Wingman) -> bool:
	if w.role != "lift" or w.squad == null:
		return w.role == "gunship" and _site_near(heli.global_position) >= 0
	return true


func _plan_assault(w: Wingman) -> void:
	var riders := battle.aboard(w.squad)
	var ground_men := _squad_on_ground(w)
	var fit := ground_men.filter(func(s: SoldierBrain) -> bool: return s.alive())
	var their_site_done := w.site < 0 or not battle.site_open(w.site)
	if not fit.is_empty() and riders == 0:
		# our squad is out there: fetch them once their position has fallen or they are worn down
		var lead := _squad_leader(w)
		var far_from_base := lead != null and lead.pos.distance_to(w.home) > 300.0
		if far_from_base and (their_site_done or fit.size() <= 3):
			w.land_at = CombatMath.clear_spot(lead.pos + (w.pilot.pos - lead.pos).normalized() * 40.0, battle.all_obstacles, 9.0)
			w.land_at.y = float(ground.call(w.land_at))
			_radio("%s: COMING TO PICK UP OUR SQUAD" % w.callsign, 3.0)
			_set_state(w, "pickup")
			return
		if far_from_base:
			_set_state(w, "to_base" if not _at_home(w) else "rearm")   # wait at the base
			return
	if riders == 0:
		if not _at_home(w):
			_set_state(w, "to_base")
			return
		# at the base with nobody aboard: replacements for the dead, then go
		if w.state != "rearm":
			_set_state(w, "rearm")
		return
	var s := _site_near(heli.global_position)
	if s < 0:
		_set_state(w, "form")
		return
	w.site = s
	var c := battle.site_position(s)
	var from := w.pilot.pos - c
	from.y = 0.0
	from = from.normalized() if from.length() > 1.0 else Vector3(0, 0, 1)
	w.lz = c + from * LZ_STANDOFF
	w.lz = CombatMath.clear_spot(w.lz, battle.all_obstacles, 10.0)
	w.lz.y = float(ground.call(w.lz))
	_radio("%s: INBOUND TO %s WITH %d TROOPS" % [w.callsign, battle.site_name(s).to_upper(), riders], 3.0)
	_set_state(w, "lz_in")


# --- door gunners ------------------------------------------------------------------------------
## The same AI crew as on the player's own guns (CrewGunners: worse shots than the player, hold
## fire near friendlies, suppressive fire), one crew per wingman.
func _door_guns(w: Wingman, dt: float) -> void:
	var h := w.heli
	if h.guns == null or h.guns.guns.is_empty():
		return
	if w.crew == null:
		w.crew = CrewGunners.for_battle(battle)
		w.crew._rng.seed = 4242 + 97 * _spawned + w.index
		w.crew.reserve = 0.0
	var ready := w.pilot.rpm >= 0.9 and (not w.pilot.on_ground or w.state == "unload")
	var ai := {}
	if ready:
		ai = w.crew.update(dt, h.guns.guns, [], w.pilot.basis(), w.pilot.vel)
	var any := false
	for side in h.guns.guns:
		var g: DoorGunner = h.guns.guns[side]
		var fire := bool(ai.get(side, false))
		if not ready:
			g.yaw = move_toward(g.yaw, 0.0, 0.8 * dt)
			g.pitch = move_toward(g.pitch, 0.0, 0.8 * dt)
		h.remote_guns[side] = [g.yaw, g.pitch, fire]
		any = any or fire
	if any:
		w.shot_t -= dt
		if w.shot_t <= 0.0:
			w.shot_t = 0.15
			battle.shot.emit(h.global_position, "machine_gunner", SoldierBrain.FRIENDLY)


# --- damage ------------------------------------------------------------------------------------
func _hit(w: Wingman, lf: Vector3, ld: Vector3, dmg: float, rid: String, speed: float) -> void:
	if w.down:
		return
	w.heli.damage.apply_round(lf, ld, dmg, INF, rid, speed)
	_say(w, "hits", "%s: TAKING FIRE" % w.callsign, 2.0, 30.0)


func _check_damage(w: Wingman, dt: float) -> void:
	var d := w.heli.damage
	if w.pilot.engine_on:
		d.update(dt, w.heli.fm)
	for e: Dictionary in d.pop_events():
		if int(e.get("level", 0)) >= 2:
			_say(w, "dmg", "%s: %s" % [w.callsign, str(e.get("text", "HIT"))], 2.5, 8.0)
	if w.pilot.on_ground and not w.pilot.engine_on:
		return
	var dead := not d.can_fly() or d.seized or d.tail_separated or d.integrity() < 0.25 or w.heli.fm.power_available <= 0.05
	if dead and not w.pilot.on_ground:
		_shot_down(w)
	elif d.integrity() < DAMAGED_RTB and w.state in ["form", "run", "attack_site", "land_near"]:
		_say(w, "rtb_dmg", "%s: BADLY HIT, RTB FOR REPAIRS" % w.callsign, 3.0, 60.0)
		_set_state(w, "to_base")


func _shot_down(w: Wingman) -> void:
	w.down = true
	w.pilot.aim_at = Vector3.INF
	_cannon(w, 0.0, false)
	for side in w.heli.remote_guns:
		w.heli.remote_guns[side] = [0.0, 0.0, false]
	_radio("%s IS GOING DOWN!" % w.callsign, 4.0)


func _crashed(w: Wingman) -> void:
	var h := w.heli
	var at := h.global_position
	battle.other_aircraft.erase(h)
	if air_defense:
		air_defense.targets.erase(h)
	if h.has_node("Callsign"):
		h.get_node("Callsign").queue_free()
	if w.squad and battle.squads.has(w.squad.id):
		battle.unload_for_swap(w.squad)
		battle.remove_squad(w.squad.id)      # the survivors join the player's squad
	wingmen.erase(w)
	_wrecks.append([h, 0.0])
	_pending.append([REPLACE_AFTER, w.index])
	# the crew got out: someone has to fetch them
	var started := false
	if csar and is_instance_valid(csar) and csar.has_method("start_event") and at.distance_to(Vector3.ZERO) > 1200.0:
		var cur = csar.get("site")
		if cur == null or not is_instance_valid(cur) or cur.done:
			var site = csar.start_event(Vector2(at.x + 6.0, at.z + 6.0), w.callsign)
			if site and site.has_node("Wreck"):
				site.get_node("Wreck").visible = false     # its own aircraft lies right there
			started = true
	if not started:
		_radio("%s IS DOWN. REPLACEMENT IN %d MINUTES" % [w.callsign, int(REPLACE_AFTER / 60.0)], 4.0)


# --- radio -------------------------------------------------------------------------------------
func _radio(text: String, seconds: float) -> void:
	if controls:
		controls.show_message(text, seconds)
	else:
		print("[wingmen] ", text)


## Say something, not more often than every `gap` seconds for the same `key`.
func _say(w: Wingman, key: String, text: String, seconds: float, gap: float) -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if now - float(w.said.get(key, -1e9)) < gap:
		return
	w.said[key] = now
	_radio(text, seconds)


## For the HUD and tests: what each wingman is doing.
func status() -> Array:
	var out: Array = []
	for w: Wingman in wingmen:
		out.append({"callsign": w.callsign, "state": w.state, "aircraft": w.heli.def.id, "pos": w.pilot.pos})
	return out
