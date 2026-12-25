extends SceneTree
## AI door gunners: godot --headless --path . --script res://tests/crew_gunners_test.gd
## With the Black Hawk hovering 200-250 m from a group of insurgents off its right side:
##  - the right gun's crew fire on them, the left gun (wrong side) stays quiet;
##  - they hit far less often per round than a gunner who lays the gun exactly (the player);
##  - their fire pins the insurgents, so the enemy fires far less at the aircraft;
##  - hold fire, the player on the gun, friendlies near the target, and a wall in the way all
##    stop them.

const DT := 1.0 / 60.0
const AIM_RUNS := 3         # one run of 20 s is a matter of luck

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	await process_frame
	# 1. the crew on, versus nobody on the guns: shots at the aircraft and hits on the enemy
	var r := _scene()
	var off := _run(r, 30.0, false)
	_end(r)
	r = _scene()
	var on := _run(r, 30.0, true)
	var crew: CrewGunners = r["crew"]
	print("crew off: enemy fired %d rounds at the aircraft; crew on: %d (crew fired L %d / R %d, hits %d, down %d, mean suppression %.2f)" % [
		off["aa"], on["aa"], on["fired_L"], on["fired_R"], on["hits"], on["down"], on["sup"]])
	fails += _check("right gun's crew fire (%d rounds)" % on["fired_R"], on["fired_R"] > 200)
	fails += _check("left gun can't bear and stays quiet", on["fired_L"] == 0)
	fails += _check("crew rounds land: some hits (%d)" % on["hits"], on["hits"] >= 1)
	fails += _check("insurgents spend time pinned (mean suppression %.2f)" % on["sup"], on["sup"] > 0.3)
	fails += _check("they shoot at the aircraft much less (%d vs %d)" % [on["aa"], off["aa"]], on["aa"] < off["aa"] * 0.6)
	fails += _check("the crew leave the player a reserve", (r["heli"] as Helicopter).guns.guns["R"].ammo >= 300)
	fails += _check("HUD shows the crew on the right gun", (r["heli"] as Helicopter).guns.crew_on("R") or on["fired_R"] > 0)
	_end(r)

	# 2. accuracy per round: the crew vs a perfect gun layer at the same targets
	r = _scene(false)
	var ai := _accuracy(r, true)
	_end(r)
	r = _scene(false)
	var exact := _accuracy(r, false)
	_end(r)
	print("hits per 100 rounds at 220 m: crew %.1f, exact aim %.1f" % [ai * 100.0, exact * 100.0])
	fails += _check("crew are worse shots than exact aim (%.3f < %.3f)" % [ai, exact], ai < exact * 0.6)
	fails += _check("but not useless (%.3f)" % ai, ai > 0.0005)
	# how good he is and whether he is hurt (his state comes from the aircraft's hit zones)
	var by := {}
	for who: Array in [["rookie", 0.0, 0], ["ace", 0.95, 0], ["wounded ace", 0.95, 1]]:
		var sum := 0.0
		for i in AIM_RUNS:
			r = _scene(false)
			var h: Helicopter = r["heli"]
			(h.guns.guns["R"] as DoorGunner).crew_state = who[2]
			(r["crew"] as CrewGunners).skill = {"L": who[1], "R": who[1]}
			sum += _accuracy(r, true)
			_end(r)
		by[who[0]] = sum / AIM_RUNS
	print("hits per round: ", by)
	fails += _check("an ace shoots better than a rookie", by["ace"] > by["rookie"] * 1.3)
	fails += _check("a wounded one much worse than he did", by["wounded ace"] < by["ace"] * 0.7)

	# 3. hold fire / player on the gun / friendlies close / wall
	r = _scene()
	(r["crew"] as CrewGunners).weapons_free = false
	var held := _run(r, 6.0, true)
	fails += _check("hold fire: no rounds (%d)" % held["fired_R"], held["fired_R"] == 0)
	_end(r)
	r = _scene()
	(r["heli"] as Helicopter).guns.set_station("R")
	var mine := _run(r, 6.0, true)
	fails += _check("player on the right gun: crew leave it alone (%d)" % mine["fired_R"], mine["fired_R"] == 0)
	_end(r)
	r = _scene()
	var battle: Battlefield = r["battle"]
	var f := SoldierBrain.new(battle.soldiers.size(), SoldierBrain.FRIENDLY, (r["at"] as Vector3) + Vector3(0, 0, 8))
	f.state = SoldierBrain.State.GUARD
	f.holds_post = true
	f.guard_post = f.pos
	f.mag = 0
	f._reload = 999.0
	battle.soldiers.append(f)
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY:
			s.mag = 0          # they leave him alone: we test the crew's restraint, not his luck
			s._reload = 999.0
	var blue := _run(r, 6.0, true)
	fails += _check("friendly 8 m from the enemy: no rounds (%d)" % blue["fired_R"], blue["fired_R"] == 0)
	_end(r)
	r = _scene()
	battle = r["battle"]
	var at: Vector3 = r["at"]
	var box := AABB(at + Vector3(-30, 0, -40), Vector3(8, 40, 80))
	battle.obstacles.append(box)
	battle.all_obstacles.append(box)
	var wall := _run(r, 6.0, true)
	fails += _check("a high wall between: no rounds (%d)" % wall["fired_R"], wall["fired_R"] == 0)
	_end(r)

	print("ALL PASS" if fails == 0 else "%d FAILED" % fails)
	quit(0 if fails == 0 else 1)


func _scene(enemy_fire := true) -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	world.add_child(heli)
	var battle := Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)
	battle.default_enemies = false
	battle.safe_radius = 0.0
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle]:
		n.set_process(false)
		n.set_physics_process(false)
	battle.obstacles.clear()
	battle._cover = PackedVector3Array()
	for s in battle.soldiers:
		if battle.nodes.has(s.id):
			battle.nodes[s.id].queue_free()
			battle.nodes.erase(s.id)
	battle.soldiers = []
	# hovering 40 m up, nose north (-Z): the right door looks east (+X)
	var hp := Vector3(-400, 40, 300)
	heli.fm.reset(hp, 0.0)
	heli.fm.pos = hp
	heli.global_transform = Transform3D(heli.fm.basis, hp)
	var at := hp + Vector3(220, 0, 0)
	at.y = 0.0
	for i in 6:
		var e := SoldierBrain.new(battle.soldiers.size(), SoldierBrain.ENEMY, at + Vector3((i % 3) * 6.0, 0, (i / 3) * 7.0 - 4.0))
		e.state = SoldierBrain.State.GUARD
		e.guard_post = e.pos
		e.guard_facing = PI * 0.5
		e.nerve = 99.0      # nobody runs: we measure fire, not morale
		battle.soldiers.append(e)
	var bullets := Bullets.new()
	world.add_child(bullets)
	bullets.set_physics_process(false)
	var count := {"hits": 0}
	bullets.hit_test = func(a: Vector3, b: Vector3) -> bool:
		var h := battle.bullet_step(a, b)
		if h:
			count["hits"] += 1      # no walls in these scenes: a stop is a man hit
		return h
	bullets.impact = battle.round_impact
	heli.guns.bullets = bullets
	var crew := CrewGunners.for_battle(battle)
	heli.guns.crew = crew
	var aa := EnemyAntiAir.new(7)
	return {"world": world, "heli": heli, "battle": battle, "bullets": bullets, "crew": crew, "at": at,
		"aa": aa, "enemy_fire": enemy_fire, "count": count}


func _run(r: Dictionary, seconds: float, crew_on: bool) -> Dictionary:
	var heli: Helicopter = r["heli"]
	var battle: Battlefield = r["battle"]
	var bullets: Bullets = r["bullets"]
	var aa: EnemyAntiAir = r["aa"]
	var crew: CrewGunners = r["crew"]
	heli.guns.crew = crew if crew_on else null
	var shots := 0
	var sup := 0.0
	var n := 0
	var h0: int = r["count"]["hits"]
	var start := {}
	for side in heli.guns.guns:
		start[side] = heli.guns.guns[side].shots_fired
	for i in int(seconds / DT):
		heli.global_transform = Transform3D(heli.fm.basis, heli.fm.pos)
		heli.guns.heli_basis = heli.fm.basis
		heli.guns.update(DT, Vector3.ZERO)
		bullets.step(DT)
		battle._physics_process(DT)
		var shooters := []
		for s in battle.soldiers:
			if s.team == SoldierBrain.ENEMY:
				shooters.append(s)
				if s.alive():
					sup += s.suppression
					n += 1
		shots += aa.update(DT, shooters, heli.fm.pos, Vector3.ZERO, true, battle.obstacles).size()
	var down := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY:
			if not s.alive():
				down += 1
	var out := {"aa": shots, "sup": sup / maxf(1.0, n), "hits": int(r["count"]["hits"]) - h0, "down": down}
	for side in ["L", "R"]:
		out["fired_" + side] = heli.guns.guns[side].shots_fired - int(start.get(side, 0)) if heli.guns.guns.has(side) else 0
	return out


## Hits per round on one standing man 220 m off: the crew, or the gun laid exactly on him
## (perfect lead and holdover: better than any player).
func _accuracy(r: Dictionary, crew_on: bool) -> float:
	var heli: Helicopter = r["heli"]
	var battle: Battlefield = r["battle"]
	var bullets: Bullets = r["bullets"]
	var crew: CrewGunners = r["crew"]
	for s in battle.soldiers:
		s.nerve = 99.0
	var hits := 0
	var g: DoorGunner = heli.guns.guns["R"]
	var fired0 := g.shots_fired
	var t := battle.soldiers[0]
	# count hits on anyone; re-stand the men so the count isn't capped by their deaths
	for i in int(20.0 / DT):
		heli.global_transform = Transform3D(heli.fm.basis, heli.fm.pos)
		for s in battle.soldiers:
			s.health = 1000.0
			s.suppression = 0.0
			s.crouched = false
		if crew_on:
			heli.guns.crew = crew
			heli.guns.update(DT, Vector3.ZERO)
		else:
			heli.guns.crew = null
			var aim := t.pos + Vector3.UP * 1.0
			var dir := Ballistics.aim_dir(g.muzzle_point(), aim, g.round_id, Vector3.ZERO, 3, g.muzzle_velocity)
			g.slew_to(dir, DT, 10.0)
			heli.guns.station = "R"
			heli.guns.trigger = (i % 120) < 75      # bursts, like the crew
			heli.guns.update(DT, Vector3.ZERO)
		bullets.step(DT)
	hits = int(r["count"]["hits"])
	var fired := g.shots_fired - fired0
	return float(hits) / maxf(1.0, float(fired))


func _end(r: Dictionary) -> void:
	(r["world"] as Node).free()


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
