class_name EnemyAirWing
extends Node3D
## The enemy's helicopters: Mi-8s kept only at their capitals (MapLayout.CAPITALS), parked on a
## heliport outside the town. When coalition aircraft or troops come near a capital its Mi-8s
## start up, patrol round the town and attack: door guns (DShK) at aircraft and troops, S-5
## rocket passes at troops and at aircraft sitting on the ground. Hurt or empty, they go home to
## rearm; shot down, a new one is flown in to the capital some minutes later, as long as the
## town is still theirs (once its flag is taken, nothing more comes).
##
## Each Mi-8 is a real Helicopter (EnemyHeli + AiPilot), so the player's rounds, rockets and
## missiles damage it zone by zone through Battlefield.air_targets, and it crashes like any other.
## Single player (free flight, missions, campaign); not in co-op yet.
##
## Each capital also keeps an Mi-8 troop carrier on its own pad (EnemyTroopLift). Some minutes
## after the coalition raises its flag over a position, the nearest one flies eight fighters to
## a landing zone by it; they run for the flag and pull it down if nobody of ours holds it
## (Battlefield.can_retake, which world.gd turns on in free flight; the campaign has it anyway).
##
## And a Mi-2URN gunship on a pad of its own (EnemyGunship): it scrambles with the Mi-8s, hunts
## further out, makes cannon runs on coalition helicopters and rocket and cannon passes on troops.

const SCRAMBLE := 3600.0             # coalition this close to a capital sounds the alarm
const SHOW := 6500.0                 # parked aircraft further than this from the player are hidden
const RESPAWN := 540.0               # seconds before a replacement arrives
const PAD_BLOCKED := 15.0           # and looks again this often while a wreck is on its pad
const WRECK_CLEAR := 2500.0          # an old wreck is removed once the player is this far away
const LIFT_DELAY := 180.0            # seconds after a capture before fighters are flown in
const LIFT_AGAIN := 300.0            # and at least this long between lifts to the same position
const LIFT_LZ_NEAR := 450.0          # a cleared LZ this close to a position is where they land
const LIFT_PAD := -1                 # pad index of the troop carrier
const GUNSHIP_PAD := -2              # and of the Mi-2 gunship

var battle: Battlefield
var player: Helicopter
var controls: TouchControls
var ground_height: Callable = func(_p: Vector3) -> float: return 0.0
## (h: Helicopter) -> void, called for every Mi-8 made (sounds).
var on_spawn: Callable
## Who it may fight: () -> Array of the coalition's aircraft (the player and any friendly AI).
var friendly_aircraft: Callable
var crews: Array[EnemyHeli] = []
var wrecks: Array = []               # [Helicopter, time shot down]
var _alarm := {}                     # capital name -> alarm on
var _warned := {}                    # capital name -> told the player
var _respawn := []                   # [capital, pad index, seconds left]
var _seed := 70
var _pads_built := false
## Troop lifts to retake captured positions (off in missions: set before setup).
var troop_lifts := true
## Mi-2 gunships at the capitals (only when its model is in the project; set before setup).
var gunships := true
var _clock := 0.0
var _captured_at := {}               # site index -> _clock when its flag went up
var _last_lift := {}                 # site index -> _clock when a lift was last sent there


func setup(b: Battlefield, h: Helicopter, c: TouchControls, ground: Callable) -> void:
	battle = b
	player = h
	controls = c
	ground_height = ground
	if friendly_aircraft == null or not friendly_aircraft.is_valid():
		friendly_aircraft = _default_friendlies
	for cap in MapLayout.CAPITALS:
		if not _capital_in_play(cap):
			continue
		_build_heliport(cap)
		for i in (cap["pads"] as Array).size():
			_spawn(cap, i)
		if troop_lifts and cap.has("lift_pad"):
			_spawn(cap, -1)
		if _gunships_on() and cap.has("gunship_pad"):
			_spawn(cap, GUNSHIP_PAD)


func _default_friendlies() -> Array:
	var out: Array = [player]
	for a in battle.other_aircraft:
		out.append(a)
	return out


## A mission that leaves the capital's town out of play leaves its helicopters out too.
func _capital_in_play(cap: Dictionary) -> bool:
	for s in battle.sites:
		if s["name"] == cap["site"]:
			return true
	return false


func _site_index(cap: Dictionary) -> int:
	return battle._site_names.find(String(cap["site"]))


func captured(cap: Dictionary) -> bool:
	var i := _site_index(cap)
	return i >= 0 and battle.captured.has(i)


func capital_point(cap: Dictionary) -> Vector3:
	var c: Vector2 = cap["center"]
	return Vector3(c.x, CombatMath.ground_y(c.x, c.y), c.y)


func _gunships_on() -> bool:
	return gunships and AircraftDef.by_id("mi2").available()


## Pad `i` at a capital's heliport; LIFT_PAD is the troop carrier's, GUNSHIP_PAD the Mi-2's.
func _pad_point(cap: Dictionary, i: int) -> Vector3:
	var p: Vector2
	if i == GUNSHIP_PAD:
		p = cap["gunship_pad"]
	elif i < 0:
		p = cap["lift_pad"]
	else:
		p = (cap["pads"] as Array)[i]
	return Vector3(p.x, float(ground_height.call(Vector3(p.x, 0, p.y))), p.y)


func _spawn(cap: Dictionary, pad: int) -> EnemyHeli:
	var lift := pad == LIFT_PAD
	var gunship := pad == GUNSHIP_PAD
	var crew: EnemyHeli
	if lift:
		crew = EnemyTroopLift.new(_seed)
	elif gunship:
		crew = EnemyGunship.new(_seed)
	else:
		crew = EnemyHeli.new(_seed)
	_seed += 1
	crew.capital = cap
	crew.home = _pad_point(cap, pad)
	crew.home_yaw = deg_to_rad(-float(cap["heading"]))
	crew.name = "%s %s" % [cap["name"], "lift" if lift else "gunship" if gunship else str(pad + 1)]
	var h := Helicopter.new()
	if lift:
		h.name = "EnemyLift_%s" % cap["name"]
	elif gunship:
		h.name = "EnemyMi2_%s" % cap["name"]
	else:
		h.name = "EnemyMi8_%s_%d" % [cap["name"], pad + 1]
	h.def = AircraftDef.by_id("mi2" if gunship else "mi8")
	h.spawn = crew.home
	crew.heli = h
	add_child(h)
	h.fm.ground_height = ground_height
	h.fm.reset(crew.home, float(cap["heading"]))
	h.fm.engine_on = false
	h.fm.rpm = 0.0
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	h.fm.wind = player.fm.wind if player else Vector3.ZERO
	crew.bullets = _arm(h, SoldierBrain.ENEMY)
	battle.air_targets.append(h)
	crews.append(crew)
	if on_spawn and on_spawn.is_valid():
		on_spawn.call(h)
	return crew


## Its guns and rockets hit what is in the world: `friendly_aircraft`, troops, vehicles, walls.
func _arm(h: Helicopter, team: int) -> Bullets:
	# its own rounds: they hit coalition aircraft through their hit zones, and troops and walls
	var bullets := Bullets.new()
	bullets.name = "Rounds"
	bullets.ground_height = ground_height
	var id := h.get_instance_id()         # it may have gone home while its rounds are still in the air
	bullets.hit_test = func(a: Vector3, b: Vector3) -> bool:
		return _enemy_round(a, b, instance_from_id(id) as Helicopter)
	add_child(bullets)
	h.tree_exited.connect(bullets.queue_free)
	h.guns.bullets = bullets
	h.cannon.bullets = bullets
	h.rockets.ground_height = ground_height
	h.rockets.blast = func(at: Vector3, radius: float, damage: float, from: Vector3) -> void:
		battle.blast_at(at, radius, damage, from, "%s rockets" % h.def.display_name.get_slice(" ", 0))
		blast_aircraft(at, radius, damage, friendly_aircraft.call())
	h.rockets.fired.connect(func(at: Vector3) -> void:
		battle.rocket.emit(at, team))
	return bullets


## An enemy round's step from a to b: first any coalition aircraft in the way (hit zones, armour),
## then troops, vehicles and walls (Battlefield.bullet_step).
func _enemy_round(a: Vector3, b: Vector3, shooter: Helicopter) -> bool:
	var seg := b - a
	var len := seg.length()
	if len < 1e-4:
		return false
	var mid := (a + b) * 0.5
	var reach := len * 0.5 + EnemyRounds.NEAR
	for h in friendly_aircraft.call():
		if not is_instance_valid(h):
			continue
		var c: Vector3 = (h as Node3D).global_position
		if c.distance_squared_to(mid) > reach * reach:
			continue
		if not (h as Node3D).visible or (h as Helicopter).fm.crashed:
			continue
		if EnemyRounds._seg_dist(a, b, c) > EnemyRounds.NEAR:
			continue
		var res: Dictionary = (h as Helicopter).take_round(a, seg / len, air_damage(Bullets.step_round), len, Bullets.step_round, Bullets.step_speed)
		if res["hit"]:
			if h.fx:
				h.fx.spark(res["point"])
			return true
	return battle.bullet_step(a, b, shooter.global_position if shooter else a)


## Damage of one round on an aircraft's hit zone (as EnemyAntiAir's): by calibre.
static func air_damage(round_id: String) -> float:
	var cal := float(Ballistics.terminal(round_id).get("cal", 7.62))
	if cal >= 19.0:
		return 70.0
	if cal >= 14.0:
		return 60.0
	if cal >= 12.0:
		return 40.0
	return 10.0


## An explosion's fragments reaching aircraft within its reach (a rocket landing by a parked
## helicopter, a missile bursting by a Mi-8).
static func blast_aircraft(at: Vector3, radius: float, damage: float, aircraft: Array) -> void:
	for h in aircraft:
		if not is_instance_valid(h) or (h as Helicopter).fm.crashed:
			continue
		var hp := (h as Helicopter).aim_point()
		var d := at.distance_to(hp)
		if d > radius + 6.0:
			continue
		var k := clampf(1.0 - maxf(d - 3.0, 0.0) / (radius + 3.0), 0.15, 1.0)
		var dir := (hp - at).normalized() if d > 0.1 else Vector3.DOWN
		for i in 3:
			var jitter := Vector3(randf_range(-1, 1), randf_range(-0.6, 0.6), randf_range(-1, 1)) * 2.0
			var to := (hp + jitter - at).normalized() if d > 0.1 else dir
			(h as Helicopter).take_round(at - to * 0.5, to, damage * k * 0.35, d + 10.0, "127x108", 600.0)


func _physics_process(dt: float) -> void:
	if battle == null or player == null:
		return
	var pp := player.global_position
	_clock += dt
	_schedule_lifts()
	# the alarm at each capital: coalition aircraft or troops near it
	for cap in MapLayout.CAPITALS:
		if not _capital_in_play(cap):
			continue
		var on := _threat_near(capital_point(cap), SCRAMBLE) and not captured(cap)
		var was: bool = _alarm.get(cap["name"], false)
		_alarm[cap["name"]] = on
		if on and not was:
			var n := 0
			var kinds := PackedStringArray()
			for c in crews:
				if c.capital == cap and c.alive() and not c is EnemyTroopLift:
					c.scramble(n * 18.0 + randf_range(0.0, 4.0))
					n += 1
					if not kinds.has(c.short_name()):
						kinds.append(c.short_name())
			if n > 0 and not _warned.get(cap["name"], false):
				_warned[cap["name"]] = true
				_say("ENEMY %s STARTING UP AT %s HELIPORT" % [" AND ".join(kinds), String(cap["name"]).to_upper()])
	var i := 0
	while i < crews.size():
		var c := crews[i]
		if not is_instance_valid(c.heli):
			crews.remove_at(i)
			continue
		var was_alive := c.state != "dead"
		c.think(self, dt)
		if not c.heli.resting:
			c.pilot.missile = c.heli.break_from()
			c.pilot.step(c.heli.fm, dt)
		_rest(c, pp)
		if was_alive and c.state == "dead":
			_shot_down(c)
			crews.remove_at(i)
			continue
		i += 1
	# replacements, and old wrecks out of sight
	var j := 0
	while j < _respawn.size():
		var r: Array = _respawn[j]
		r[2] = float(r[2]) - dt
		if float(r[2]) <= 0.0:
			if captured(r[0]) or _pad_free(r[0], r[1]):
				_respawn.remove_at(j)
				if not captured(r[0]):
					_spawn(r[0], r[1])
				continue
			r[2] = PAD_BLOCKED          # a wreck on its pad: it comes once that is cleared
		j += 1
	j = 0
	while j < wrecks.size():
		var w: Helicopter = wrecks[j][0]
		if not is_instance_valid(w):
			wrecks.remove_at(j)
			continue
		if w.global_position.distance_to(pp) > WRECK_CLEAR and Time.get_ticks_msec() / 1000.0 - float(wrecks[j][1]) > 120.0:
			battle.air_targets.erase(w)
			w.queue_free()
			wrecks.remove_at(j)
			continue
		j += 1


## Parked aircraft cost as little as they can. Out past SHOW they are dormant (not drawn, nothing
## can hit them); nearer, once the rotor has stopped, they still stand there to be seen and shot
## at, but nothing in them runs until they are hit or start up.
func _rest(c: EnemyHeli, player_pos: Vector3) -> void:
	var h := c.heli
	var fm := h.fm
	var d := h.global_position.distance_to(player_pos)
	h.visible = c.state != "parked" or d < SHOW
	# (a new one first runs for a moment, to settle on its wheels and pose its parts)
	var still := c.state == "parked" and c._t > 1.0 and fm.on_ground and not fm.engine_on and fm.rpm < 0.001 \
			and fm.vel.length_squared() < 0.0025 and not fm.crashed and h.damage.rounds_hit == 0 and not h.damage.any_fire()
	h.dormant = not h.visible and still
	h.set_resting(still)


func _pad_free(cap: Dictionary, pad: int) -> bool:
	var p := _pad_point(cap, pad)
	for w in wrecks:
		if is_instance_valid(w[0]) and (w[0] as Node3D).global_position.distance_to(p) < 25.0:
			return false
	return true


func _shot_down(c: EnemyHeli) -> void:
	battle.air_targets.erase(c.heli)
	var kind := c.short_name()
	battle._count("E %s shot down" % {"MI-8": "Mi-8", "MI-2": "Mi-2"}.get(kind, kind))
	wrecks.append([c.heli, Time.get_ticks_msec() / 1000.0])
	_say(("ENEMY %s DOWN" % kind) if c.heli.global_position.distance_to(player.global_position) < 3000.0 else "ENEMY %s DOWN NEAR %s" % [kind, String(c.capital["name"]).to_upper()])
	var pads: Array = c.capital["pads"]
	var pad := LIFT_PAD if c is EnemyTroopLift else GUNSHIP_PAD if c is EnemyGunship else 0
	for k in pads.size():
		if pad >= 0 and c.home.distance_to(_pad_point(c.capital, k)) < 5.0:
			pad = k
	_respawn.append([c.capital, pad, RESPAWN])


func _say(text: String) -> void:
	if controls:
		controls.show_message(text, 4.0)


## Troop lifts: a position whose coalition flag has been up LIFT_DELAY gets fighters flown in
## by the nearest ready carrier (one at a time per position, LIFT_AGAIN apart).
func _schedule_lifts() -> void:
	if not troop_lifts:
		return
	for i in battle.captured:
		if not _captured_at.has(i):
			_captured_at[i] = _clock
	for i in _captured_at.keys():
		if not battle.captured.has(i):
			_captured_at.erase(i)
	var busy := {}
	for c in crews:
		if c is EnemyTroopLift and (c as EnemyTroopLift).site >= 0 and c.alive():
			busy[(c as EnemyTroopLift).site] = true
	for i in _captured_at:
		if busy.has(i) or _clock - float(_captured_at[i]) < LIFT_DELAY or not battle.site_awake(i):
			continue
		if _last_lift.has(i) and _clock - float(_last_lift[i]) < LIFT_AGAIN:
			continue
		var best: EnemyTroopLift = null
		var bd := INF
		for c in crews:
			if c is EnemyTroopLift and (c as EnemyTroopLift).can_go() and not captured(c.capital):
				var d := c.home.distance_to(flag_point(i))
				if d < bd:
					bd = d
					best = c
		if best == null:
			return
		best.send(i, lz_for(i))
		_last_lift[i] = _clock
		busy[i] = true
		_say("ENEMY HUEY TAKING OFF FROM %s WITH TROOPS FOR %s" % [String(best.capital["name"]).to_upper(), battle.site_name(i).to_upper()])


## Still worth flying the fighters in: the coalition flag is still up there.
func lift_still_wanted(c: EnemyTroopLift) -> bool:
	return c.site >= 0 and battle.captured.has(c.site)


func flag_point(i: int) -> Vector3:
	return battle.flag_position(i)


## Where a carrier sets down for position `i`: its cleared LZ when one is close (they are a few
## hundred metres short of each position), else the cleared ground at the position's edge, on
## the side away from the FOB.
func lz_for(i: int) -> Vector3:
	var c := flag_point(i)
	var best := Vector2.INF
	var bd := LIFT_LZ_NEAR
	for z in MapLayout.LANDING_ZONES:
		var p: Vector2 = z["center"]
		var d := Vector2(c.x, c.z).distance_to(p)
		if d < bd and p.distance_to(MapLayout.FOB) > MapLayout.SAFE_RADIUS + 60.0:
			bd = d
			best = p
	var out: Vector3
	if best != Vector2.INF:
		out = Vector3(best.x, 0.0, best.y)
	elif i == 0:
		var f := MapLayout.approach_field()
		out = Vector3(f.x, 0.0, f.y)
	else:
		var away := Vector2(c.x, c.z) - MapLayout.FOB
		away = away.normalized() if away.length() > 1.0 else Vector2(0, -1)
		out = c + Vector3(away.x, 0.0, away.y) * 30.0
		out = CombatMath.clear_spot(out, battle.obstacles, 10.0)
	out.y = float(ground_height.call(out))
	return out


## The carrier on the ground at its LZ: its fighters jump out and go for the flag. How many.
func drop_troops(c: EnemyTroopLift) -> int:
	var n := battle.spawn_attack(c.site, CampaignState.attacker_roles(c.troops), c.heli.global_position)
	battle._count("E troops landed")
	if n > 0:
		_say("ENEMY TROOPS LANDED NEAR %s" % battle.site_name(c.site).to_upper())
	return n


## Coalition aircraft in the air or troops on the ground within `r` of `p`.
func _threat_near(p: Vector3, r: float) -> bool:
	var r2 := r * r
	for h in friendly_aircraft.call():
		if is_instance_valid(h) and not (h as Helicopter).fm.crashed and _flat2(h.global_position - p) < r2:
			# the player's own aircraft sitting at the base doesn't count (it never is near)
			return true
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.on_ground() and s.alive() and _flat2(s.pos - p) < r2:
			return true
	return false


func alarm(cap: Dictionary) -> bool:
	return _alarm.get(cap["name"], false)


## How far a crew makes out a man on the ground (m), in the open by day.
const SEES_MAN := 1500.0


## The best thing for `crew` to attack, of what they can see: coalition aircraft in the air first, then troops or an
## aircraft on the ground; all within DETECT of it and LEASH of its capital. null if none.
func pick_target(crew: EnemyHeli) -> Variant:
	var me := crew.heli.global_position
	var home := crew.leash_center(self)
	var best: Variant = null
	var best_score := INF
	for h in friendly_aircraft.call():
		if not is_instance_valid(h) or (h as Helicopter).fm.crashed or not (h as Node3D).visible:
			continue
		var p: Vector3 = (h as Node3D).global_position
		if _flat2(p - home) > EnemyHeli.LEASH * EnemyHeli.LEASH:
			continue
		var d := me.distance_to(p)
		if d > EnemyHeli.DETECT:
			continue
		var score := d * (0.6 if not (h as Helicopter).fm.on_ground else 0.8)
		if score < best_score and d < Sight.air_reach(me, h, battle.obstacles):
			best_score = score
			best = h
	for s in battle.soldiers:
		if s.team != SoldierBrain.FRIENDLY or not s.on_ground() or not s.alive():
			continue
		if _flat2(s.pos - home) > EnemyHeli.LEASH * EnemyHeli.LEASH:
			continue
		var d := me.distance_to(s.pos)
		if d > EnemyHeli.DETECT:
			continue
		if d < best_score and d < SEES_MAN * Sight.shows(s) * Sight.light(s.pos) and Sight.clear(me, s.pos + Vector3(0, 1.0, 0), battle.obstacles):
			best_score = d
			best = s
	return best


## Is it still worth attacking (alive, in reach of home)?
func still_valid(crew: EnemyHeli, t: Variant) -> bool:
	if t == null:
		return false
	if t is Helicopter:
		var h := t as Helicopter
		if not is_instance_valid(h) or h.fm.crashed or not h.visible:
			return false
	elif t is SoldierBrain:
		var s := t as SoldierBrain
		if not s.alive() or not s.on_ground():
			return false
	var p := target_point(t)
	var home := crew.leash_center(self)
	return _flat2(p - home) < EnemyHeli.LEASH * EnemyHeli.LEASH * 1.1 and crew.heli.global_position.distance_to(p) < EnemyHeli.DETECT * 1.3


## Something for the door gun to shoot at while doing something else (closest within `r`).
func nearest_threat(crew: EnemyHeli, r: float) -> Variant:
	var me := crew.heli.global_position
	var best: Variant = null
	var bd := r
	for h in friendly_aircraft.call():
		if is_instance_valid(h) and not (h as Helicopter).fm.crashed and (h as Node3D).visible:
			var d := me.distance_to((h as Node3D).global_position)
			if d < bd:
				bd = d
				best = h
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.on_ground() and s.alive():
			var d := me.distance_to(s.pos)
			if d < bd:
				bd = d
				best = s
	return best


## Where to aim at a target (world).
func target_point(t: Variant) -> Vector3:
	if t is Helicopter:
		return (t as Helicopter).aim_point()
	if t is SoldierBrain:
		return (t as SoldierBrain).pos + Vector3(0, 1.0, 0)
	return Vector3.ZERO


## Clear line of sight: hills, woods, smoke and the buildings near the action.
func can_see(a: Vector3, b: Vector3) -> bool:
	return Sight.clear(a, b, battle.obstacles)


func gun_sound(at: Vector3) -> void:
	battle.shot.emit(at, "machine_gunner", SoldierBrain.ENEMY)


## Every enemy aircraft with its engines going (HUD markers, the AI gunners).
func live() -> Array:
	var out: Array = []
	for c in crews:
		if c.alive() and c.heli.visible and c.heli.fm.engine_on:
			out.append(c.heli)
	return out


static func _flat2(v: Vector3) -> float:
	return v.x * v.x + v.z * v.z


## The heliport outside a capital: a gravel pad with a painted circle for each aircraft, fuel
## drums and a windsock.
func _build_heliport(cap: Dictionary) -> void:
	var gravel := StandardMaterial3D.new()
	gravel.albedo_color = Color(0.3, 0.28, 0.25)
	gravel.roughness = 1.0
	var paint := StandardMaterial3D.new()
	paint.albedo_color = Color(0.85, 0.82, 0.72)
	var drum := StandardMaterial3D.new()
	drum.albedo_color = Color(0.25, 0.32, 0.22)
	var cloth := StandardMaterial3D.new()
	cloth.albedo_color = Color(0.95, 0.45, 0.1)
	var pad_ids: Array = range((cap["pads"] as Array).size())
	if troop_lifts and cap.has("lift_pad"):
		pad_ids.append(LIFT_PAD)
	if _gunships_on() and cap.has("gunship_pad"):
		pad_ids.append(GUNSHIP_PAD)
	for i in pad_ids:
		var p := _pad_point(cap, i)
		var disc := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 15.0
		cm.bottom_radius = 15.0
		cm.height = 0.3
		cm.radial_segments = 24
		disc.mesh = cm
		disc.material_override = gravel
		add_child(disc)
		disc.global_position = p + Vector3(0, -0.11, 0)          # its top just above the ground, so the wheels stand on it
		var ring := MeshInstance3D.new()
		var tm := TorusMesh.new()
		tm.inner_radius = 9.0
		tm.outer_radius = 9.6
		tm.rings = 24
		tm.ring_segments = 3
		ring.mesh = tm
		ring.material_override = paint
		ring.scale = Vector3(1, 0.05, 1)
		add_child(ring)
		ring.global_position = p + Vector3(0, 0.05, 0)
	var hp: Vector2 = cap["heliport"]
	var base := Vector3(hp.x, float(ground_height.call(Vector3(hp.x, 0, hp.y))), hp.y)
	for k in 6:
		var d := MeshInstance3D.new()
		var dm := CylinderMesh.new()
		dm.top_radius = 0.3
		dm.bottom_radius = 0.3
		dm.height = 0.9
		dm.radial_segments = 10
		d.mesh = dm
		d.material_override = drum
		add_child(d)
		d.global_position = base + Vector3(-28.0 + (k % 3) * 0.65, 0.45, 22.0 + (k / 3) * 0.65)
	var pole := MeshInstance3D.new()
	var pm := CylinderMesh.new()
	pm.top_radius = 0.05
	pm.bottom_radius = 0.07
	pm.height = 6.0
	pole.mesh = pm
	pole.material_override = paint
	add_child(pole)
	pole.global_position = base + Vector3(26.0, 3.0, 20.0)
	var sock := MeshInstance3D.new()
	var sm := CylinderMesh.new()
	sm.top_radius = 0.12
	sm.bottom_radius = 0.3
	sm.height = 2.0
	sock.mesh = sm
	sock.material_override = cloth
	add_child(sock)
	sock.global_position = base + Vector3(27.0, 5.7, 20.0)
	sock.rotation_degrees = Vector3(0, 0, 80)
