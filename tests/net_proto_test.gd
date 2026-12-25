extends SceneTree
## Co-op building blocks without a network: godot --headless --path . --script res://tests/net_proto_test.gd
## NetProto packs and unpacks aircraft, soldiers and vehicles; SnapshotBuffer plays states back
## smoothly, through jitter and a lost packet, and keeps going for a moment when they stop.

var fails := 0


func _initialize() -> void:
	_aircraft()
	_health()
	_soldiers()
	_vehicles()
	_buffer()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _check(what: String, ok: bool) -> void:
	print("%s %s" % ["PASS" if ok else "FAIL", what])
	if not ok:
		fails += 1


func _aircraft() -> void:
	var q := Basis.from_euler(Vector3(0.1, 2.0, -0.2)).get_rotation_quaternion()
	var s := {"pos": Vector3(120.5, 33.25, -870.0), "rot": q, "vel": Vector3(30, -2, 5), "rpm": 1.02,
		"collective": 0.61, "cyclic": Vector2(-0.3, 0.8), "pedals": 0.25,
		"flags": NetProto.F_ENGINE | NetProto.F_GUN_R, "doors": 0b01100 | 0b01_10_00_01 << 8, "gun_l": Vector2(0.4, -0.2), "gun_r": Vector2(-0.7, 0.1)}
	var bytes := NetProto.write_aircraft(s)
	var r := NetProto.read_aircraft(bytes)
	_check("aircraft state is %d bytes" % bytes.size(), bytes.size() == 56)
	_check("position and velocity exact", r["pos"] == s["pos"] and (r["vel"] as Vector3).is_equal_approx(s["vel"]))
	_check("rotation", (r["rot"] as Quaternion).is_equal_approx(q))
	_check("levers within 1 %", absf(r["rpm"] - 1.02) < 0.01 and absf(r["collective"] - 0.61) < 0.01
		and (r["cyclic"] as Vector2).distance_to(s["cyclic"]) < 0.01 and absf(r["pedals"] - 0.25) < 0.01)
	_check("flags, doors, guns", r["flags"] == s["flags"] and r["doors"] == s["doors"]
		and (r["gun_l"] as Vector2).distance_to(s["gun_l"]) < 0.001 and (r["gun_r"] as Vector2).distance_to(s["gun_r"]) < 0.001)
	_check("a short packet is refused", NetProto.read_aircraft(bytes.slice(0, 20)).is_empty())


## What a gunner is told about the aircraft he sits in.
func _health() -> void:
	var file := AircraftDef.by_id("uh60").damage_path
	var a := HeliDamageModel.from_file(file, 1)
	var b := HeliDamageModel.from_file(file, 2)
	a.damage_zone(a.zone("engine_1"), 9999.0)
	a.damage_zone(a.zone("tail_rotor"), a.zone("tail_rotor").max_hp * 0.4)
	a.fuel *= 0.5
	a.bottles_left = 1
	a.bent = true
	var bytes := NetProto.write_health(a)
	_check("damage in %d bytes" % bytes.size(), bytes.size() == 12 + a.zones.size() and NetProto.read_health(bytes, b))
	_check("fuel, bottles, bent airframe", is_equal_approx(a.fuel, b.fuel) and b.bottles_left == 1 and b.bent)
	var ok := true
	for i in a.zones.size():
		ok = ok and absf(a.zones[i].hp - b.zones[i].hp) <= a.zones[i].max_hp / 100.0 and a.zones[i].on_fire == b.zones[i].on_fire
	_check("every part as it is there", ok and b.zone("engine_1").hp <= 0.0)
	_check("damage of another aircraft is refused", not NetProto.read_health(bytes.slice(0, bytes.size() - 1), b))


func _soldiers() -> void:
	var list := []
	for i in 40:
		list.append({"id": i * 7, "team": i % 2, "role": NetProto.ROLES[i % 5], "state": i % 13,
			"pos": Vector3(i * 3.5, 1.25, -i), "facing": i * 0.3 - 2.0, "crouched": i % 3 == 0, "moving": i % 4 == 0,
			"firing": i % 5 == 0, "wounded": i % 6 == 0, "carried": i % 7 == 0, "replaced": i % 9 == 0, "vehicle": (i % 4) - 1, "seat": i % 3,
			"squad": (i % 5) - 1, "low_seat": i % 8 == 0, "act": i % 6, "act_a": (i % 30) * 0.05, "act_b": 0.55})
	var bytes := NetProto.write_soldiers(list)
	var back := NetProto.read_soldiers(bytes)
	_check("40 soldiers in %d bytes" % bytes.size(), bytes.size() == 2 + 40 * NetProto.SOLDIER_BYTES)
	var ok := back.size() == 40
	for i in mini(back.size(), 40):
		var a: Dictionary = list[i]
		var b: Dictionary = back[i]
		for k in ["id", "team", "role", "state", "pos", "crouched", "moving", "firing", "wounded", "carried", "replaced", "vehicle", "seat", "squad", "low_seat", "act"]:
			if a[k] != b[k]:
				ok = false
				print("  soldier %d %s: %s != %s" % [i, k, a[k], b[k]])
		if absf(float(a["act_a"]) - float(b["act_a"])) > 0.026 or absf(float(a["act_b"]) - float(b["act_b"])) > 0.026:
			ok = false
		if absf(angle_difference(float(a["facing"]), float(b["facing"]))) > 0.03:
			ok = false
	_check("every field comes back", ok)


func _vehicles() -> void:
	var list := [{"id": 0, "team": 0, "kind": "gun_truck", "pos": Vector3(30, 1, 14), "heading": 1.5, "speed": 12.0, "destroyed": false},
		{"id": 3, "team": 1, "kind": "technical", "pos": Vector3(-800, 5, 200), "heading": -2.0, "speed": 0.0, "destroyed": true}]
	var back := NetProto.read_vehicles(NetProto.write_vehicles(list))
	var kinds := NetProto.KINDS.map(func(k): return {"id": 1, "team": 1, "kind": k, "pos": Vector3.ZERO, "heading": 0.0, "speed": 0.0, "destroyed": true})
	_check("every kind of vehicle comes back", NetProto.read_vehicles(NetProto.write_vehicles(kinds)).map(func(d): return d["kind"]) == NetProto.KINDS)
	_check("vehicles come back", back.size() == 2 and back[1]["kind"] == "technical" and back[1]["destroyed"]
		and back[0]["pos"] == list[0]["pos"] and absf(back[0]["speed"] - 12.0) < 1e-4)


func _buffer() -> void:
	# an aircraft flying a circle, sent 20 times a second with jitter, one packet lost
	var buf := SnapshotBuffer.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var truth := func(t: float) -> Vector3:
		return Vector3(cos(t * 0.5) * 200.0, 50.0, sin(t * 0.5) * 200.0)
	var vel := func(t: float) -> Vector3:
		return Vector3(-sin(t * 0.5) * 100.0, 0.0, cos(t * 0.5) * 100.0)
	var arrivals := []
	for i in 60:
		var t := i * 0.05
		if i == 30:
			continue                          # lost
		arrivals.append([t + 0.08 + rng.randf_range(0.0, 0.04), t])
	arrivals.sort_custom(func(a, b) -> bool: return a[0] < b[0])
	var worst := 0.0
	var k := 0
	var now := 0.0
	while now < 2.9:
		while k < arrivals.size() and arrivals[k][0] <= now:
			var t: float = arrivals[k][1]
			buf.push(t + 1000.0, arrivals[k][0], {"pos": truth.call(t), "vel": vel.call(t), "rpm": 1.0})
			k += 1
		if now > 0.5:
			var s := buf.sample(now)
			# what we draw is the truth from about (link delay + buffer delay) ago
			var drawn_t := now - 0.08 - buf.delay
			worst = maxf(worst, (s["pos"] as Vector3).distance_to(truth.call(drawn_t)))
		now += 1.0 / 60.0
	_check("smooth playback through jitter and a lost packet (worst %.2f m off at 100 m/s)" % worst, worst < 1.5)
	# sender stops: carry on along the velocity for a moment, then hold
	var last := buf.sample(3.2)
	var later := buf.sample(5.0)
	_check("extrapolates briefly, then holds", (last["pos"] as Vector3).distance_to(later["pos"]) < 40.0)
	_check("old and repeated packets are ignored", (func() -> bool:
		var n := buf.size()
		buf.push(1000.0, 6.0, {"pos": Vector3.ZERO})
		return buf.size() == n).call())
