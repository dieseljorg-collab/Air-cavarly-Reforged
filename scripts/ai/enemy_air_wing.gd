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

const SCRAMBLE := 3600.0             # coalition this close to a capital sounds the alarm
const SHOW := 6500.0                 # parked aircraft further than this from the player are hidden
const RESPAWN := 540.0               # seconds before a replacement arrives
const WRECK_CLEAR := 2500.0          # an old wreck is removed once the player is this far away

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


func _pad_point(cap: Dictionary, i: int) -> Vector3:
	var p: Vector2 = (cap["pads"] as Array)[i]
	return Vector3(p.x, float(ground_height.call(Vector3(p.x, 0, p.y))), p.y)


func _spawn(cap: Dictionary, pad: int) -> EnemyHeli:
	var crew := EnemyHeli.new(_seed)
	_seed += 1
	crew.capital = cap
	crew.home = _pad_point(cap, pad)
	crew.home_yaw = deg_to_rad(-float(cap["heading"]))
	crew.name = "%s %d" % [cap["name"], pad + 1]
	var h := Helicopter.new()
	h.name = "EnemyMi8_%s_%d" % [cap["name"], pad + 1]
	h.def = AircraftDef.by_id("mi8")
	h.spawn = crew.home
	crew.heli = h
	add_child(h)
	h.fm.ground_height = ground_height
	h.fm.reset(crew.home, float(cap["heading"]))
	h.fm.engine_on = false
	h.fm.rpm = 0.0
	h.fm.wind = player.fm.wind if player else Vector3.ZERO
	# its own rounds: they hit coalition aircraft through their hit zones, and troops and walls
	var bullets := Bullets.new()
	bullets.name = "Rounds"
	bullets.ground_height = ground_height
	bullets.hit_test = func(a: Vector3, b: Vector3) -> bool:
		return _enemy_round(a, b, h)
	add_child(bullets)
	h.guns.bullets = bullets
	h.cannon.bullets = bullets
	crew.bullets = bullets
	h.rockets.ground_height = ground_height
	h.rockets.blast = func(at: Vector3, radius: float, damage: float, from: Vector3) -> void:
		battle.blast_at(at, radius, damage, from, "Mi-8 rockets")
		blast_aircraft(at, radius, damage, friendly_aircraft.call())
	h.rockets.fired.connect(func(at: Vector3) -> void:
		battle.rocket.emit(at, SoldierBrain.ENEMY))
	battle.air_targets.append(h)
	crews.append(crew)
	if on_spawn and on_spawn.is_valid():
		on_spawn.call(h)
	return crew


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
	return battle.bullet_step(a, b, shooter.global_position)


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
	# the alarm at each capital: coalition aircraft or troops near it
	for cap in MapLayout.CAPITALS:
		if not _capital_in_play(cap):
			continue
		var on := _threat_near(capital_point(cap), SCRAMBLE) and not captured(cap)
		var was: bool = _alarm.get(cap["name"], false)
		_alarm[cap["name"]] = on
		if on and not was:
			var n := 0
			for c in crews:
				if c.capital == cap and c.alive():
					c.scramble(n * 18.0 + randf_range(0.0, 4.0))
					n += 1
			if n > 0 and not _warned.get(cap["name"], false):
				_warned[cap["name"]] = true
				_say("ENEMY MI-8 STARTING UP AT %s HELIPORT" % String(cap["name"]).to_upper())
	var i := 0
	while i < crews.size():
		var c := crews[i]
		if not is_instance_valid(c.heli):
			crews.remove_at(i)
			continue
		var was_alive := c.state != "dead"
		c.think(self, dt)
		c.pilot.step(c.heli.fm, dt)
		# parked far away: not drawn, and (once its rotor has stopped) not simulated either
		c.heli.visible = c.state != "parked" or c.heli.global_position.distance_to(pp) < SHOW
		var fm := c.heli.fm
		c.heli.dormant = not c.heli.visible and fm.on_ground and not fm.engine_on and fm.rpm < 0.001 \
				and fm.vel.length_squared() < 0.0025 and not fm.crashed and not c.heli.damage.any_fire()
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
			_respawn.remove_at(j)
			if not captured(r[0]) and _pad_free(r[0], r[1]):
				_spawn(r[0], r[1])
			continue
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


func _pad_free(cap: Dictionary, pad: int) -> bool:
	var p := _pad_point(cap, pad)
	for w in wrecks:
		if is_instance_valid(w[0]) and (w[0] as Node3D).global_position.distance_to(p) < 25.0:
			return false
	return true


func _shot_down(c: EnemyHeli) -> void:
	battle.air_targets.erase(c.heli)
	battle._count("E Mi-8 shot down")
	wrecks.append([c.heli, Time.get_ticks_msec() / 1000.0])
	_say("ENEMY MI-8 DOWN" if c.heli.global_position.distance_to(player.global_position) < 3000.0 else "ENEMY MI-8 DOWN NEAR %s" % String(c.capital["name"]).to_upper())
	var pads: Array = c.capital["pads"]
	var pad := 0
	for k in pads.size():
		if c.home.distance_to(_pad_point(c.capital, k)) < 5.0:
			pad = k
	_respawn.append([c.capital, pad, RESPAWN])


func _say(text: String) -> void:
	if controls:
		controls.show_message(text, 4.0)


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


## The best thing for `crew` to attack: coalition aircraft in the air first, then troops or an
## aircraft on the ground; all within DETECT of it and LEASH of its capital. null if none.
func pick_target(crew: EnemyHeli) -> Variant:
	var me := crew.heli.global_position
	var home := capital_point(crew.capital)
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
		if score < best_score:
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
		if d < best_score:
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
	var home := capital_point(crew.capital)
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


## Clear line of sight: hills and the buildings near the action.
func can_see(a: Vector3, b: Vector3) -> bool:
	return CombatMath.has_los(a, b, battle.obstacles)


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
	for i in (cap["pads"] as Array).size():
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
		disc.global_position = p + Vector3(0, 0.0, 0)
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
		ring.global_position = p + Vector3(0, 0.16, 0)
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
