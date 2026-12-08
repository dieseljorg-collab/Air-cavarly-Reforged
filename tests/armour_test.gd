extends SceneTree
## Per-aircraft armour (HeliDamageModel plates + ballistic tolerance, Ballistics.TERMINAL):
## godot --headless --path . --script res://tests/armour_test.gd
## Prints how each helicopter fares hovering in front of riflemen, a DShK and an RPG.

const DT := 1.0 / 60.0
const DEFS := {"uh60": "res://data/damage/blackhawk.json", "mi8": "res://data/damage/mi8.json",
	"uh1b": "res://data/damage/uh1b.json"}

var fails := 0


func _init() -> void:
	# --- single rounds -------------------------------------------------------------------
	var d := HeliDamageModel.from_file(DEFS["uh60"], 5)
	var pilot := d.zone("pilot")
	# straight up through the floor into the pilot's seat: the seat pan stops rifle rounds
	var stopped := 0
	for i in 40:
		d.reset()
		var r := d.apply_round(Vector3(0.55, -20, -2.75), Vector3.UP, 9.0, INF, "762x39", 700.0)
		if r["stopped"]:
			stopped += 1
	_check("UH-60 seat stops AK rounds from below (%d / 40)" % stopped, stopped >= 25)
	d.reset()
	var hurt := 0
	for i in 40:
		d.reset()
		d.apply_round(Vector3(0.55, -20, -2.75), Vector3.UP, 40.0, INF, "127x108", 800.0)
		if pilot.hp < pilot.max_hp:
			hurt += 1
	_check("12.7 mm API goes through the seat (%d / 40 hurt the pilot)" % hurt, hurt >= 30)
	# through the windscreen from the front: no plate there
	d.reset()
	var r2 := d.apply_round(Vector3(0.55, 1.5, -30), Vector3.BACK, 9.0, INF, "762x39", 700.0)
	_check("windscreen is plain glass: a rifle round from the front reaches the pilot (%d hp)" % pilot.hp,
		not r2["stopped"] and pilot.hp < pilot.max_hp)
	# ballistic tolerance: 23 mm-rated gearbox vs Huey gearbox, same rifle rounds
	var bh := HeliDamageModel.from_file(DEFS["uh60"], 3)
	var hu := HeliDamageModel.from_file(DEFS["uh1b"], 3)
	var bh_tx := _gearbox_after(bh, Vector3(0.0, 2.45, -0.1))
	var hu_tx := _gearbox_after(hu, hu.zone("transmission").center)
	_check("20 rifle rounds into the gearbox: UH-60 %d%% left, Huey %d%%" % [int(bh_tx * 100), int(hu_tx * 100)],
		bh_tx > 0.85 and hu_tx < bh_tx)
	# an RPG on the cabin: the burst reaches the parts round it
	var rp := HeliDamageModel.from_file(DEFS["uh60"], 9)
	rp.apply_round(Vector3(-20, 1.3, -0.5), Vector3.RIGHT, 150.0, INF, "pg7v", 280.0)
	_check("RPG burst damages the airframe badly (integrity %d%%, fuselage %d%%)" % [int(rp.integrity() * 100),
		int(rp.zone("fuselage").fraction() * 100)], rp.integrity() < 0.9)

	# --- each aircraft in a fight ---------------------------------------------------------
	print("\n%-5s  %-26s  %s" % ["", "threat", "result"])
	var res := {}
	for id: String in DEFS:
		res[id] = {}
		res[id]["rifles"] = _engage(id, 6, "", 130.0, 60.0, 0.0)
		res[id]["rifles_side"] = _engage(id, 6, "", 130.0, 60.0, 90.0)
		res[id]["dshk"] = _engage(id, 1, "dshk", 300.0, 30.0, 90.0)
	_check("UH-60 hovers 60 s in front of 6 riflemen and is still fine (integrity %d%%, %s)" % [
		int(res["uh60"]["rifles"]["integrity"] * 100), res["uh60"]["rifles"]["red"]],
		res["uh60"]["rifles"]["red"].is_empty() and res["uh60"]["rifles"]["integrity"] > 0.85)
	_check("riflemen hurt the Huey more than the Black Hawk",
		res["uh1b"]["rifles"]["integrity"] < res["uh60"]["rifles"]["integrity"])
	var per_rifle := (1.0 - float(res["uh60"]["rifles_side"]["integrity"])) / maxf(res["uh60"]["rifles_side"]["hits"], 1)
	var per_dshk := (1.0 - float(res["uh60"]["dshk"]["integrity"])) / maxf(res["uh60"]["dshk"]["hits"], 1)
	_check("a DShK hit does far more harm to the UH-60 than a rifle hit (%.1fx)" % (per_dshk / maxf(per_rifle, 1e-6)),
		per_dshk > 3.0 * per_rifle)
	_check("side on, the UH-60's seat armour stops rounds (%d stopped)" %
		res["uh60"]["rifles_side"]["stopped"], res["uh60"]["rifles_side"]["stopped"] > 0)
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _gearbox_after(d: HeliDamageModel, at: Vector3) -> float:
	for i in 20:
		d.apply_round(at + Vector3(-15, 0.1 * (i % 3), 0), Vector3.RIGHT, 9.0, INF, "762x39", 650.0)
	return d.zone("transmission").fraction()


## `n` shooters (role, "" = the usual mix) at `dist` m fire at the aircraft hovering 30 m up for
## `seconds`. Returns {integrity, red (red warnings), hits, stopped}.
## `yaw_deg`: 0 = nose to the shooters, 90 = side on.
func _engage(id: String, n: int, role: String, dist: float, seconds: float, yaw_deg: float) -> Dictionary:
	var d := HeliDamageModel.from_file(DEFS[id], 11)
	var aa := EnemyAntiAir.new(3)
	var shooters := []
	for i in n:
		var b := SoldierBrain.new(i, SoldierBrain.ENEMY, Vector3(-10 + i * 4, 0, -dist))
		if role != "":
			b.role = role     # EnemyAntiAir.ROLE_FIRE entry (a technical's gunner uses "dshk")
		shooters.append(b)
	var heli_x := Transform3D(Basis(Vector3.UP, deg_to_rad(yaw_deg)), Vector3(0, 30, -20))
	var hits := 0
	for i in int(seconds / DT):
		var shots: Array = aa.update(DT, shooters, heli_x * Vector3(0, 1.4, 0), Vector3.ZERO, true, [] as Array[AABB])
		for s: Dictionary in shots:
			if _fly_round(d, heli_x, s)["hit"]:
				hits += 1
	var red := []
	for w: Array in d.warnings():
		if int(w[1]) == 2:
			red.append(w[0])
	var parts := []
	for z: Array in d.summary():
		if z[0] != "cabin" and float(z[3]) < 0.999:
			parts.append("%s %d%%" % [z[1], int(float(z[3]) * 100)])
	print("%-5s  %-34s  %d hits (%d stopped by plate): %s  | %s" % [id,
		"%d x %s at %d m, %d s, %s" % [n, role if role != "" else "rifle mix", int(dist), int(seconds), "nose on" if yaw_deg == 0.0 else "side on"],
		hits, d.rounds_stopped, ", ".join(parts), str(d.warnings())])
	return {"integrity": d.integrity(), "red": red, "hits": hits, "stopped": d.rounds_stopped}


## Flies one enemy round (Ballistics) at the aircraft and applies it where it strikes.
func _fly_round(d: HeliDamageModel, heli_x: Transform3D, s: Dictionary) -> Dictionary:
	var inv := heli_x.affine_inverse()
	var p: Vector3 = s["from"]
	var v: Vector3 = s["vel"]
	var rid: String = s["round"]
	var t := 0.0
	while t < 4.0:
		var nv := Ballistics.step_velocity(v, Ballistics.drag(rid), DT, Ballistics.thrust_at(rid, t))
		var np := p + (v + nv) * 0.5 * DT
		var seg := np - p
		if (np - heli_x.origin).length() < 40.0:
			var res := d.apply_round(inv * p, (inv.basis * seg).normalized(), s["damage"], seg.length(), rid, v.length())
			if res["hit"]:
				return res
		p = np
		v = nv
		t += DT
	return {"hit": false}


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1
