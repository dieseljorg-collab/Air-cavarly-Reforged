class_name AirStrike
extends EnemyAirWing
## Attack helicopters and jets that come, attack and go home: Mi-24Vs (AttackHeli) and Su-25s (AttackJet) over the
## border, AH-1Fs, A-10s and F-16Cs for NATO, and so on; fighters (FighterJet) that hunt what the other side has in the air
## and photo jets (ReconJet). For the Defense mode: `launch` sends a wave at whatever `targets` returns, `lost`, `finished`
## and the crews' states say how it goes, `live` is for NATO's air defence (AirDefense.for_side).
##
## While nobody fights on the Germany map it is a practice: MENU > CREW > SOVIET AIR STRIKE or NATO AIR STRIKE sends
## those of PRACTICE at the hulks on the range south-west of the airfield, never at anybody. Once they are on
## their way the button puts a camera beside them (your own aircraft has to stand on the ground).

signal lost(h: Helicopter)
signal finished
## A photo jet got away with its pictures of `at`.
signal photographed(kind: String, at: Vector3)

## The two practices by side: menu id, name, what is said, the way they come in and the waves [kind, how many, m out, s later].
const PRACTICE := {
	SoldierBrain.ENEMY: {"id": "air_strike", "name": "SOVIET AIR STRIKE", "heading": Vector3(-0.973, 0, -0.23),
		"say": "SOVIET AIR STRIKE: MI-24, SU-25 AND SU-24 COME FOR THE HULKS SOUTH-WEST OF THE RUNWAY",
		"waves": [["mi24v", 2, 5200.0, 0.0], ["su25", 2, 9500.0, 42.0], ["su24", 2, 11000.0, 170.0], ["su17", 1, 11000.0, 290.0]]},
	SoldierBrain.FRIENDLY: {"id": "nato_strike", "name": "NATO AIR STRIKE", "heading": Vector3(0.973, 0, 0.23),
		"say": "NATO AIR STRIKE: COBRAS, A-10, F-16 AND TORNADOS GO FOR THE HULKS SOUTH-WEST OF THE RUNWAY",
		"waves": [["ah1f", 2, 4800.0, 0.0], ["a10", 2, 8500.0, 50.0], ["f16", 2, 9500.0, 135.0], ["tornado", 2, 10500.0, 250.0], ["rf4", 1, 11000.0, 350.0]]},
}
## The third practice: MENU > CREW > AIR COMBAT, two F-15s against two MiG-29s over the range.
const COMBAT := {SoldierBrain.FRIENDLY: ["f15", 2, 6500.0], SoldierBrain.ENEMY: ["mig29", 2, 6500.0]}
const FIGHTERS := ["f15", "mig29"]
const PHOTO := ["rf4", "su17"]
## Which weapon pass by pass, where it is not bombs, rockets, gun.
const ORDERS := {"a10": ["gun", "bombs", "gun"], "tornado": ["bombs", "bombs", "gun"], "su24": ["bombs", "bombs", "gun"]}
const HEAR_EVERY := 0.25
const HEARD_FROM := 9000.0
const GONE := 7500.0                 # m from the target area they are out of the picture
const SPREAD := 130.0                # m between two of a wave
const BOMB_BURST := [[Vector3(0, 1, 0), 3.4], [Vector3(6, 2, 3), 2.0], [Vector3(-5, 3, 5), 2.2], [Vector3(-2, 2, -7), 2.0], [Vector3(1, 11, 0), 2.4], [Vector3(-1, 19, 1), 1.7]]
const WRECK_TIME := 90.0

var side := SoldierBrain.ENEMY
var other: AirStrike                 # the other side's practice: one at a time
var focus := Vector3.ZERO            # the middle of what they attack
var heading := Vector3(-0.973, 0, -0.23)      # flat, the way they come in
var targets: Callable                # () -> Array of VehicleBrain, Helicopter or Vector3
var spare: Callable                  # () -> Array of Vector3: for jets that come when every target is gone
var prey: Callable                   # () -> Array of Helicopter: what its fighters hunt
## The fighters' missiles: the ones of that side's air defence, or its own (made when the first fighter comes).
var air_missiles: EnemyMissiles
## Its fighters follow their prey without firing (practice).
var hold_fire := false
var audio: GameAudio
var jets: Array[AttackJet] = []
var watching := false
var cam: Camera3D

var _drill: VehicleDrill
var _plan := {}
var _waves: Array = []               # [seconds left, kind, number, m out]
var _n := 0
var _running := false
var _wrecks_t := {}                  # Helicopter -> seconds
var _claimed := {}                   # target -> crew
var _shown: Helicopter
var _own_missiles := false
var _combat := false                 # the AIR COMBAT practice
var _hear_t := 0.0
var _told: Array = []                # aircraft whose warning receivers hear our fighters
var _yaw := 0.5
var _pitch := 0.16


## The practice on the Germany map.
func setup_practice(h: Helicopter, b: Battlefield, c: TouchControls, a: GameAudio, drill: VehicleDrill, team := SoldierBrain.ENEMY) -> void:
	side = team
	_plan = PRACTICE[team]
	heading = _plan["heading"]
	battle = b
	player = h
	controls = c
	audio = a
	_drill = drill
	ground_height = h.fm.ground_height
	# they attack the hulks and nothing else, but for the fighters, which attack each other
	friendly_aircraft = func() -> Array: return other.live() if _combat else []
	prey = func() -> Array: return other.live() if _combat else []
	photographed.connect(func(kind: String, _at: Vector3) -> void:
		var down := drill.hulks.filter(func(v: VehicleBrain) -> bool: return v.destroyed).size()
		_say("PHOTOS OF THE %s: %d OF %d HULKS DESTROYED" % [AircraftDef.display_name_of(kind).get_slice(" ", 0), down, drill.hulks.size()]))
	targets = func() -> Array: return drill.hulks.filter(func(v: VehicleBrain) -> bool: return not v.destroyed)
	spare = func() -> Array: return drill.hulks.map(func(v: VehicleBrain) -> Vector3: return v.pos)
	for v: VehicleBrain in drill.hulks:
		focus += v.pos / drill.hulks.size()
	on_spawn = func(x: Helicopter) -> void:
		if audio:
			audio.add_remote_aircraft(x)
			x.rockets.fired.connect(func(at: Vector3) -> void:
				audio.play_at(["s5_rocket_0", "s5_rocket_1"][randi() % 2], at, 0.0, randf_range(0.95, 1.05), false))
			x.missiles.fired.connect(func(at: Vector3) -> void: audio.play_at("hot_launch", at, 0.0, 0.9, false))
	if controls:
		controls.hidden_buttons.erase(_plan["id"])
		if side == SoldierBrain.FRIENDLY:
			controls.hidden_buttons.erase("air_combat")
		controls.action.connect(_on_action)
	_label()


func _on_action(id: String) -> void:
	if id == _plan["id"]:
		if watching:
			stop_watching()
		elif running() and not _combat:
			watch()
		elif _combat:
			_say("WAIT UNTIL THE AIR COMBAT IS OVER")
		elif other and other.running():
			_say("WAIT UNTIL THE %s IS OVER" % other._plan["name"])
		else:
			practice()
	elif id == "air_combat" and side == SoldierBrain.FRIENDLY:
		if watching:
			stop_watching()
		elif _combat:
			watch()
		elif running() or other.running():
			_say("WAIT UNTIL THE %s IS OVER" % (self if running() else other)._plan["name"])
		else:
			combat()
	elif id == "view" and watching:
		stop_watching()


func practice() -> void:
	for v: VehicleBrain in _drill.hulks:
		battle.motor_pool.restore(v)
	for w: Array in _plan["waves"]:
		launch(w[0], w[1], w[2], w[3])
	_say(_plan["say"])
	_label()


func combat() -> void:
	for s: AirStrike in [self, other]:
		s._combat = true
		var w: Array = COMBAT[s.side]
		s.launch(w[0], w[1], w[2])
	_say("AIR COMBAT: TWO F-15 AGAINST TWO MIG-29 SOUTH-WEST OF THE RUNWAY")
	_label()
	other._label()


func running() -> bool:
	return _running


## A wave of `n` aircraft of `kind` from `out` metres away, `delay` seconds from now.
func launch(kind: String, n: int, out: float, delay := 0.0) -> void:
	_waves.append([delay, kind, n, out])
	_running = true


func _label() -> void:
	if controls and not _plan.is_empty():
		controls.labels[_plan["id"]] = "BACK TO YOUR AIRCRAFT" if watching else "WATCH THE AIR STRIKE" if _running and not _combat else _plan["name"]
		if side == SoldierBrain.FRIENDLY:
			controls.labels["air_combat"] = "BACK TO YOUR AIRCRAFT" if watching and _combat else "WATCH THE AIR COMBAT" if _combat else "AIR COMBAT"


func exit_point() -> Vector3:
	return focus - heading * (GONE + 3000.0)


# --- the aircraft --------------------------------------------------------------------------------------------
func _send(kind: String, n: int, out: float) -> void:
	for i in n:
		var across := heading.cross(Vector3.UP) * (float(i) - (n - 1) * 0.5) * SPREAD
		var at := focus - heading * (out + i * (900.0 if AircraftDef.by_id(kind).plane else 90.0)) + across
		at.y = float(ground_height.call(at)) + 60.0
		for k in 6:                          # over the hill it comes from behind
			at.y = maxf(at.y, float(ground_height.call(at + heading * 120.0 * k)) + 60.0)
		_make(kind, at, i)


func _make(kind: String, at: Vector3, i: int) -> void:
	var h := Helicopter.new()
	h.name = "Strike_%s_%d" % [kind, _n]
	h.def = AircraftDef.by_id(kind)
	h.spawn = at
	add_child(h)
	h.fm.ground_height = ground_height
	if player:
		h.fm.obstacles = player.fm.obstacles
		h.fm.wind = player.fm.wind
	var compass := rad_to_deg(atan2(heading.x, -heading.z))
	var bullets := _arm(h, side)
	h.missiles.ground_height = ground_height
	h.missiles.blast = _burst.bind(h)
	h.missiles.hit_test = func(a: Vector3, b: Vector3) -> bool: return battle.bullet_step(a, b, h.global_position)
	if h.def.retractable_gear:
		h.gear_target = 1.0
		h.anim.set_value(h.def.gear_clip, 1.0)
	_n += 1
	if h.def.plane:
		var j: AttackJet = FighterJet.new() if kind in FIGHTERS else ReconJet.new() if kind in PHOTO else AttackJet.new()
		j.heli = h
		j.strike = self
		j.cruise = AttackJet.cruise_of(h.def)
		if j is FighterJet:
			_missiles_ready()
			at.y += FighterJet.HIGH - 60.0
			(j as FighterJet).arm()
		elif j is ReconJet:
			(j as ReconJet).arm()
		h.wings().start_flying(at, compass, j.cruise)
		h.wings().gear = 0.0
		j.wing_side = signf(heading.x)   # away from the airfield, whichever way they come
		if ORDERS.has(kind):
			j.order.assign(ORDERS[kind])
		if kind == "tornado":
			j.pairs = 1                               # two runs with its four bombs
		h.cannon.catch_up = true
		j.bombs = h.bombs
		j.bombs.blast = _burst.bind(h)
		jets.append(j)
	else:
		h.fm.reset(at, compass)
		h.fm.on_ground = false
		h.fm.engine_on = true
		h.fm.rpm = 1.0
		h.fm.collective = 0.6
		h.fm.vel = heading * AttackHeli.cruise_of(h.def)
		var c := _heli_crew(i * 2 + 1)
		c.heli = h
		c.strike = self
		c.bullets = bullets
		c.home = exit_point()
		c.arm()
		crews.append(c)
	h.fm.gear_up = h.def.retractable_gear
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	if side == SoldierBrain.ENEMY:
		battle.air_targets.append(h)
	if on_spawn.is_valid():
		on_spawn.call(h)


func _heli_crew(seed_value: int) -> AttackHeli:
	return AttackHeli.new(seed_value)


func _missiles_ready() -> void:
	if air_missiles:
		return
	air_missiles = EnemyMissiles.new()
	air_missiles.name = "FighterMissiles"
	air_missiles.battle = battle
	air_missiles.side = -1               # no teams on the ground
	add_child(air_missiles)
	_own_missiles = true


## Their radars on the warning receivers of what they hunt.
func _tell_receivers() -> void:
	var now: Array = prey.call() if prey.is_valid() and _running else []
	for h: Variant in _told:
		if is_instance_valid(h) and h not in now:
			(h as Helicopter).radar.hear(name, [])
	_told = []
	for h: Variant in now:
		if not _can_hear(h):
			continue
		var list := []
		for j in jets:
			var f := j as FighterJet
			if f and f.alive() and f.state != "falling" and f.heli.fm.pos.distance_to(h.fm.pos) < HEARD_FROM:
				var on := f.is_after(h)
				# searching it is only heard in front of the nose
				if on or (-f.heli.fm.basis.z).angle_to(h.fm.pos - f.heli.fm.pos) < 0.9:
					list.append({"id": f.heli.get_instance_id(), "pos": f.heli.fm.pos, "tag": "29" if f.heli.def.id == "mig29" else "15",
						"level": f.level if on else RadarDefence.Level.SEARCH})
		(h as Helicopter).radar.hear(name, list)
		_told.append(h)


static func _can_hear(h: Variant) -> bool:
	return is_instance_valid(h) and (h as Helicopter).radar.receiver


func _burst(at: Vector3, radius: float, damage: float, from: Vector3, h: Helicopter) -> void:
	battle.blast_at(at, radius, damage, from, h.def.display_name.get_slice(" ", 0))
	if radius > 20.0:
		show_bomb(battle, at)
	blast_aircraft(at, radius, damage, friendly_aircraft.call())


## A bomb goes off: a fireball and a column of earth that you see from the other end of the valley.
static func show_bomb(where: Battlefield, at: Vector3) -> void:
	for p: Array in BOMB_BURST:
		where._spawn_blast(at + p[0], p[1])


## Everything of it in the air that can still fight or be shot at.
func live() -> Array:
	var out: Array = []
	for c: Variant in _all():
		if c.alive():
			out.append(c.heli)
	return out


## Nobody of its own side flies in front of its guns.
func line_clear(h: Helicopter) -> bool:
	for c: Variant in _all():
		if c.heli == h:
			continue
		var to: Vector3 = c.heli.fm.pos - h.fm.pos
		if to.length() < 2500.0 and (-h.fm.basis.z).dot(to.normalized()) > 0.985:
			return false
	return true


func _all() -> Array:
	var out: Array = []
	out.append_array(crews)
	out.append_array(jets)
	return out


# --- their targets --------------------------------------------------------------------------------------------
func valid(t: Variant) -> bool:
	if t is VehicleBrain:
		return not (t as VehicleBrain).destroyed
	if t is Helicopter:
		return is_instance_valid(t) and not (t as Helicopter).fm.crashed
	return t != null


func point(t: Variant) -> Vector3:
	if t is VehicleBrain:
		return (t as VehicleBrain).pos + Vector3(0, 1.2, 0)
	if t is Helicopter:
		return (t as Helicopter).aim_point()
	return t if t is Vector3 else focus


## The nearest one nobody else goes for, or any.
func pick(crew: Variant) -> Variant:
	if crew.target != null and valid(crew.target):
		return crew.target
	for t: Variant in _claimed.keys():
		if _claimed[t] == crew or not _claimed[t].alive():
			_claimed.erase(t)
	var best: Variant = null
	var bd := INF
	for t: Variant in targets.call():
		var d: float = crew.heli.fm.pos.distance_to(point(t)) + (20000.0 if _claimed.has(t) else 0.0)
		if d < bd:
			bd = d
			best = t
	if best == null and spare.is_valid() and crew is AttackJet and crew.passes < 2:
		var spots: Array = spare.call()            # the wrecks: a practice is for everybody
		return spots[(jets.find(crew) * 2 + crew.passes) % spots.size()]
	if best != null and not _claimed.has(best):
		_claimed[best] = crew
	return best


func target_point(t: Variant) -> Vector3:
	return super.target_point(t) if t is SoldierBrain else point(t)


func pick_target(crew: EnemyHeli) -> Variant:
	return pick(crew)


func still_valid(_crew: EnemyHeli, t: Variant) -> bool:
	return (t as SoldierBrain).alive() if t is SoldierBrain else valid(t)


## What the nose gunner turns to besides: whatever flies or stands on the other side, else the targets.
func nearest_threat(crew: EnemyHeli, r: float) -> Variant:
	var best: Variant = null
	var bd := r
	for t: Variant in friendly_aircraft.call() + targets.call():
		var d := crew.heli.fm.pos.distance_to(point(t))
		if valid(t) and d < bd:
			bd = d
			best = t
	return best


func gun_sound(at: Vector3) -> void:
	battle.shot.emit(at, "machine_gunner", side)


# --- every step -------------------------------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if battle == null or not _running:
		return
	for i in range(_waves.size() - 1, -1, -1):
		_waves[i][0] -= dt
		if _waves[i][0] <= 0.0:
			var w: Array = _waves.pop_at(i)
			_send(w[1], w[2], w[3])
	for i in range(crews.size() - 1, -1, -1):
		var c := crews[i] as AttackHeli
		c.think(self, dt)
		c.pilot.missile = c.heli.break_from()
		c.pilot.step(c.heli.fm, dt)
		if c.state == "dead" or c.gone:
			crews.remove_at(i)
			_leaves(c.heli, c.gone, c.short_name())
	if _own_missiles:
		air_missiles.step(dt, prey.call())
	_hear_t -= dt
	if _hear_t <= 0.0 and air_missiles:
		_hear_t = HEAR_EVERY
		_tell_receivers()
	for i in range(jets.size() - 1, -1, -1):
		var j := jets[i]
		j.think(dt)
		if j.state == "dead" or j.gone:
			jets.remove_at(i)
			_leaves(j.heli, j.gone, j.short_name())
	for h: Helicopter in _wrecks_t.keys():
		_wrecks_t[h] -= dt
		if _wrecks_t[h] <= 0.0 and h != _shown:
			_wrecks_t.erase(h)
			h.queue_free()
	if watching and (not player.fm.on_ground or player.fm.crashed):
		stop_watching()
	if _waves.is_empty() and crews.is_empty() and jets.is_empty():
		_running = false
		_tell_receivers()
		if _own_missiles:
			air_missiles.logic.missiles.clear()
			air_missiles.step(60.0, [])      # its smoke with them
		_claimed.clear()
		if watching:
			stop_watching()
		if not _plan.is_empty():
			_say("AIR COMBAT OVER" if _combat else "AIR STRIKE OVER")
			_combat = false
		_label()
		finished.emit()


func _leaves(h: Helicopter, home: bool, kind: String) -> void:
	battle.air_targets.erase(h)
	if home:
		if h == _shown:
			_shown = null
		h.queue_free()
		return
	_wrecks_t[h] = WRECK_TIME
	_say("%s SHOT DOWN" % kind)
	lost.emit(h)


# --- looking at it ----------------------------------------------------------------------------------------------
func watch() -> void:
	if not player.fm.on_ground or player.fm.vel.length() > 1.0:
		_say("LAND FIRST, THEN WATCH THE AIR STRIKE")
		return
	var own := get_viewport().get_camera_3d() as HeliCamera
	if own == null:
		return
	cam = Camera3D.new()
	cam.name = "StrikeCamera"
	cam.far = own.far
	cam.fov = 60.0
	cam.near = 0.3
	cam.cull_mask = own.cull_mask
	cam.set_meta("own", own)
	add_child(cam)
	own.set_process(false)
	watching = true
	_shown = null
	_look(0.0)
	cam.current = true
	controls.menu_open = false
	_say("SWIPE TO LOOK ROUND IT. CAMERA BRINGS YOU BACK")
	_label()


func stop_watching() -> void:
	if not watching:
		return
	watching = false
	var own := cam.get_meta("own") as HeliCamera
	cam.current = false
	cam.queue_free()
	cam = null
	_shown = null
	if is_instance_valid(own):
		own.set_process(true)
		own.current = true
	_label()


func _process(dt: float) -> void:
	if watching:
		_look(dt)


## The one nearest to its target; it stays with it until that one is gone or has gone home.
func _choose() -> Helicopter:
	var best: Helicopter = null
	var bd := INF
	for c: Variant in _all():
		var d: float = c.heli.fm.pos.distance_to(focus) + (50000.0 if c.state == "egress" else 0.0)
		if d < bd:
			bd = d
			best = c.heli
	return best


## Beside and behind it, turning with it, so that you see what it flies at.
func _look(dt: float) -> void:
	var d := controls.take_look_delta()
	_yaw -= d.x * 0.005
	_pitch = clampf(_pitch + d.y * 0.004, -0.3, 1.2)
	var busy := false
	for c: Variant in _all():
		busy = busy or (c.heli == _shown and c.state != "egress")
	if not is_instance_valid(_shown) or not busy:
		var next := _choose()
		if next:
			_shown = next
	var at := focus + Vector3(0, 6, 0)
	var way := heading
	var far := 60.0
	if is_instance_valid(_shown):
		at = _shown.global_transform * Vector3(0, 2.2, 0)
		var v := _shown.fm.vel
		way = Vector3(v.x, 0, v.z).normalized() if Vector2(v.x, v.z).length() > 5.0 else -_shown.fm.basis.z
		far = 27.0
	_turn = lerp_angle(_turn, atan2(-way.x, -way.z), 1.0 - exp(-dt * 1.6)) if dt > 0.0 else atan2(-way.x, -way.z)
	var eye := at + Basis(Vector3.UP, _turn + _yaw) * Basis(Vector3.RIGHT, -_pitch) * Vector3(0, 0, far)
	eye.y = maxf(eye.y, float(ground_height.call(eye)) + 1.5)
	cam.global_position = eye
	cam.look_at(at, Vector3.UP)


var _turn := 0.0
