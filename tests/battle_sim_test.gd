extends SceneTree
## Infantry balance check: godot --headless --path . --script res://tests/battle_sim_test.gd
## Runs the squad's assault on the default enemy position (8 friendlies dropped at the pad,
## 6 insurgents dug in 150 m away behind sandbags) with several random seeds, then an even
## 6 v 6 fight in the open and 6 v 10 in the open, and prints who wins, how many each side loses
## and what kills them. Friendlies are elite troops (body armour, trained shooters): they should
## win nearly every time and lose few men, even attacking a dug-in position, and still win most
## fights against nearly twice their number. Insurgents who run off or give up are out of it.

const DT := 1.0 / 60.0
const SEEDS := 10

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	await process_frame
	var assault := _series("assault on the dug-in position", false)
	fails += _check("friendlies take the position in at least 9 of %d runs (%d)" % [SEEDS, assault["wins"]], assault["wins"] >= 9)
	fails += _check("friendlies lose under 2.5 men a run on average (%.1f)" % assault["f_lost"], assault["f_lost"] < 2.5)
	fails += _check("insurgents land fewer hits than friendlies (%d v %d)" % [assault["e_hits"], assault["f_hits"]], assault["e_hits"] < assault["f_hits"])
	fails += _check("insurgents still hurt the squad: some friendlies hit over the series (%d)" % assault["e_hits"], assault["e_hits"] > 20)
	var open := _series("6 v 6 in the open", true)
	fails += _check("friendlies win the even fight in the open in at least 9 of %d runs (%d)" % [SEEDS, open["wins"]], open["wins"] >= 9)
	fails += _check("and lose under 1.5 men a run (%.1f)" % open["f_lost"], open["f_lost"] < 1.5)
	var many := _series("6 v 10 in the open", true, 10)
	fails += _check("friendlies beat 10 insurgents in at least 7 of %d runs (%d)" % [SEEDS, many["wins"]], many["wins"] >= 7)
	fails += _check("outnumbered, the insurgents are still a threat: friendlies lose men (%.1f a run)" % many["f_lost"], many["f_lost"] > 0.3)
	fails += _check("some insurgents break (run or give up) over the series (%d)" % (many["broke"] + open["broke"]), many["broke"] + open["broke"] > 0)
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _series(title: String, open_field: bool, n_enemy := 6) -> Dictionary:
	print("--- ", title)
	var wins := 0
	var f_lost := 0
	var e_lost := 0
	var secs := 0.0
	var total := {}
	for k in SEEDS:
		var r := _battle(k, open_field, n_enemy)
		if r["winner"] == "F":
			wins += 1
		f_lost += r["f_lost"]
		e_lost += r["e_lost"]
		secs += r["time"]
		for key in r["tally"]:
			total[key] = int(total.get(key, 0)) + int(r["tally"][key])
		print("seed %2d  winner %s  friendlies lost %d of %d  insurgents out %d of %d (%d ran, %d gave up)  %ds" % [
			k, r["winner"], r["f_lost"], r["f_n"], r["e_lost"], r["e_n"], int(r["tally"].get("E fled", 0)),
			int(r["tally"].get("E surrendered", 0)), int(r["time"])])
	var keys := total.keys()
	keys.sort()
	for key in keys:
		print("    %-28s %d" % [key, total[key]])
	var fs := maxi(1, int(total.get("F shots", 0)))
	var es := maxi(1, int(total.get("E shots", 0)))
	print("    hit rate: friendlies %.1f%%  insurgents %.1f%%" % [100.0 * total.get("F hits", 0) / fs, 100.0 * total.get("E hits", 0) / es])
	print("    wins %d/%d, average lost: friendlies %.1f  insurgents %.1f, %.0f s" % [wins, SEEDS, float(f_lost) / SEEDS, float(e_lost) / SEEDS, secs / SEEDS])
	return {"wins": wins, "f_lost": float(f_lost) / SEEDS, "e_hits": int(total.get("E hits", 0)), "f_hits": int(total.get("F hits", 0)),
		"broke": int(total.get("E fled", 0)) + int(total.get("E surrendered", 0))}


func _battle(k: int, open_field: bool, n_enemy := 6) -> Dictionary:
	var world := Node3D.new()
	root.add_child(world)
	var heli := Helicopter.new()
	world.add_child(heli)
	var battle := Battlefield.new()
	battle.enemy_position = Vector3(10, 0, -150)
	battle.safe_radius = 0.0
	if open_field:
		battle.enemy_position = Vector3(3000, 0, 3000)    # nobody at the dug-in position
		battle.default_enemies = false
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle]:
		n.set_process(false)
		n.set_physics_process(false)
	battle._rng.seed = 1000 + k * 77
	if open_field:
		# two lines of six, 140 m apart on bare ground, each knowing roughly where the other is
		var roles := ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "sniper"]
		battle.obstacles.clear()
		battle._cover = PackedVector3Array()
		var keep: Array[SoldierBrain] = []
		for s in battle.soldiers:
			if s.team == SoldierBrain.FRIENDLY and keep.size() < 6:
				keep.append(s)
		for s in battle.soldiers:
			if not keep.has(s):
				battle.nodes[s.id].queue_free()
				battle.nodes.erase(s.id)
		battle.soldiers = keep
		for i in 6:
			var f := keep[i]
			f.set_role(roles[i])
			f.state = SoldierBrain.State.GUARD
			f.holds_post = true
			f.pos = Vector3(-500 + (i - 2.5) * 6.0, 0, 400)
			f.guard_post = f.pos
			f.guard_facing = PI
			f.facing = PI
		for i in n_enemy:
			var e := SoldierBrain.new(battle.soldiers.size(), SoldierBrain.ENEMY, Vector3(-500 + (i - (n_enemy - 1) * 0.5) * 6.0, 0, 260))
			e.set_role(roles[i % roles.size()])
			e.state = SoldierBrain.State.GUARD
			e.guard_facing = 0.0
			e.facing = 0.0
			battle.group_of[e.id] = "enemy"
			battle._site_of[e.id] = 0
			battle._add(e)
	for s in battle.soldiers:
		s._rng.seed = s.id * 7919 + k * 104729 + 13
		s.skill = SoldierBrain.skill_roll(s.team, s._rng)
		s.nerve = s._trait_range("nerve")
	var f_n := _count(battle, 0, false)
	var e_n := _count(battle, 1, false)
	var t := 0.0
	if not open_field:
		heli.fm.on_ground = true
		battle.request_drop()
	while t < 300.0:
		for i in 60:
			heli._physics_process(DT)
			heli._process(DT)
			battle._physics_process(DT)
			battle._process(DT)
		t += 1.0
		if _count(battle, 0, true) == 0 or _count(battle, 1, true) == 0:
			break
	var f_up := _count(battle, 0, true)
	var e_up := _count(battle, 1, true)
	var r := {"winner": "F" if e_up == 0 and f_up > 0 else ("E" if f_up == 0 else "-"),
		"f_lost": f_n - f_up, "e_lost": e_n - e_up, "f_n": f_n, "e_n": e_n, "time": t, "tally": battle.tally.duplicate()}
	world.free()
	return r


## Soldiers of `team`; with `fighting`, only those still in the fight (not wounded, dead, given
## up, running or run off).
func _count(battle: Battlefield, team: int, fighting: bool) -> int:
	var n := 0
	for s in battle.soldiers:
		if s.team == team and (not fighting or (s.fighting() and not s.fled)):
			n += 1
	return n


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
