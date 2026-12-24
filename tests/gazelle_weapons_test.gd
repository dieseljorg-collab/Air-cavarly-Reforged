extends SceneTree
## The Gazelle's weapons: godot --headless --path . --script res://tests/gazelle_weapons_test.gd
## 20 mm cannon fires 20x102 rounds forward from the right outrigger, bursts where they land and
## the pipper predicts where; HOT missiles follow the nose (SACLOS) and hit what it points at.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var d := AircraftDef.by_id("gazelle")
	_check("gazelle is in the menu order", AircraftDef.ORDER.has("gazelle"))
	_check("gazelle glb present", d.available())
	_check("20x102 is a network round", Ballistics.ORDER.has("20x102"))
	var h := Helicopter.new()
	h.def = d
	h.spawn = Vector3(0, 100, 0)
	root.add_child(h)
	h.fm.ground_height = func(_p: Vector3) -> float: return 0.0
	h.fm.reset(Vector3(0, 100, 0))
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	_check("cannon fitted, 240 rounds", h.cannon.fitted() and h.cannon.ammo == 240)
	_check("4 HOT", h.missiles.has_missiles() and h.missiles.left == 4)
	_check("no door guns on the Gazelle", not h.guns.available())
	var flash := h.model.find_child("Gz_Cannon_Flash", true, false) as Node3D
	_check("muzzle flash hidden at rest", flash == null or not flash.visible)

	# cannon: one second of fire, nose 15 deg down at 100 m
	var bullets := Bullets.new()
	root.add_child(bullets)
	var bursts: Array = []
	bullets.explode = func(at: Vector3, r: float, dmg: float, _from: Vector3) -> void: bursts.append([at, r, dmg])
	h.cannon.bullets = bullets
	h.fm.basis = Basis(Vector3.RIGHT, deg_to_rad(-15.0))
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	var pip := h.cannon.impact_point(Vector3.ZERO, h.fm.ground_height)
	for i in 60:
		h.cannon.update(1.0 / 60.0, true, Vector3.ZERO)
	_check("fires ~12 rounds a second (%d)" % h.cannon.shots, h.cannon.shots >= 11 and h.cannon.shots <= 14)
	_check("ammo counts down", h.cannon.ammo == 240 - h.cannon.shots)
	var flashed := false
	for i in 10:
		h.cannon.update(0.001, true, Vector3.ZERO)
		flashed = flashed or (flash != null and flash.visible)
	h.cannon.update(0.2, false, Vector3.ZERO)
	_check("flash shows while firing and hides after", flash == null or (flashed and not flash.visible))
	for i in 240:
		bullets.step(1.0 / 60.0)
	_check("every shell burst on the ground (%d of %d)" % [bursts.size(), h.cannon.shots], bursts.size() == h.cannon.shots)
	# 12 rounds scatter too much for a fair average (1 run in 50 was over 3 m): fire a longer burst
	for i in 300:
		h.cannon.update(1.0 / 60.0, true, Vector3.ZERO)
		bullets.step(1.0 / 60.0)
	h.cannon.update(0.2, false, Vector3.ZERO)
	for i in 240:
		bullets.step(1.0 / 60.0)
	var mean := Vector3.ZERO
	for b in bursts:
		mean += b[0] / bursts.size()
	print("pipper at %s, shells landed round %s (%.1f m apart)" % [pip, mean, pip.distance_to(mean)])
	_check("pipper predicts where the shells land (within 3 m)", pip != Vector3.INF and pip.distance_to(mean) < 3.0)
	_check("shells land to the right of the centreline (right outrigger)", mean.x > 0.3)

	# HOT: target 1500 m ahead on the ground, the nose held on it
	var target := Vector3(0, 0, -1500)
	var hit_at: Array = []
	h.missiles.ground_height = h.fm.ground_height
	h.missiles.blast = func(at: Vector3, _r: float, _dmg: float, _from: Vector3) -> void: hit_at.append(at)
	var aim := func() -> void:
		var s: Array = h.missiles.sight()
		var want: Vector3 = (target - (s[0] as Vector3)).normalized()
		h.fm.basis = Basis.looking_at(want, Vector3.UP)
		h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	aim.call()
	_check("HOT fires", h.missiles.fire() == "" and h.missiles.left == 3)
	var t := 0.0
	while hit_at.is_empty() and t < 20.0:
		aim.call()
		h.missiles.step(1.0 / 60.0)
		t += 1.0 / 60.0
	print("HOT impact after %.1f s at %s" % [t, hit_at[0] if not hit_at.is_empty() else "none"])
	_check("HOT hits within 5 m of the sight point", not hit_at.is_empty() and (hit_at[0] as Vector3).distance_to(target) < 5.0)
	_check("HOT flight time realistic for 1.5 km (5-9 s)", t > 5.0 and t < 9.0)

	# turn the nose away: the wire breaks and it misses
	h.missiles.rearm()
	hit_at.clear()
	aim.call()
	h.missiles._cooldown = 0.0
	h.missiles.fire()
	t = 0.0
	while hit_at.is_empty() and t < 20.0:
		if t > 1.0:
			h.fm.basis = Basis(Vector3.UP, deg_to_rad(60.0))
			h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
		h.missiles.step(1.0 / 60.0)
		t += 1.0 / 60.0
	_check("looking away breaks the guidance (lands >100 m off)", hit_at.is_empty() or (hit_at[0] as Vector3).distance_to(target) > 100.0)
	# the door-gun fit: two guns, rear doors locked open, no troops; forward limit = towards the nose
	var dg := Helicopter.new()
	dg.def = AircraftDef.by_id("gazelle_dg")
	root.add_child(dg)
	_check("door-gun Gazelle has guns L and R", dg.guns.guns.has("L") and dg.guns.guns.has("R"))
	_check("door-gun Gazelle carries no troops", dg.def.seats.is_empty())
	_check("rear doors locked open", dg.anim.get_value("RearDoor_L_Open") > 0.99 and dg.anim.get_value("RearDoor_R_Open") > 0.99 \
		and not dg.DOORS.has("door_cabin_l"))
	var dgh := dg.model.find_child("Gz_DoorGuns", true, false) as Node3D
	var trh := h.model.find_child("Gz_DoorGuns", true, false) as Node3D
	_check("troop Gazelle hides the door-gun fit", trh == null or not trh.visible)
	_check("door-gun Gazelle shows it", dgh != null and dgh.visible)
	for side in ["L", "R"]:
		var g: DoorGunner = dg.guns.guns.get(side)
		if g == null:
			continue
		var fwd_lim := g.yaw_limits.y if side == "R" else g.yaw_limits.x
		var z := {}
		for a in [0.0, fwd_lim]:
			g.yaw = a
			g.update(0.016, false, Vector3.ZERO, null)
			var mx: Transform3D = dg.model.global_transform.affine_inverse() * g.pitch_node.global_transform
			z[a] = [mx.origin, -mx.basis.z]
		print("%s gun at rest points %s, at the forward limit %.0f deg points %s" % [side, z[0.0][1], rad_to_deg(fwd_lim), z[fwd_lim][1]])
		_check("%s gun points out of its side at rest" % side, (z[0.0][1] as Vector3).x * (1.0 if side == "R" else -1.0) > 0.9)
		_check("%s gun's forward limit swings it towards the nose" % side, (z[fwd_lim][1] as Vector3).z < -0.3)
	print("gazelle weapons test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
