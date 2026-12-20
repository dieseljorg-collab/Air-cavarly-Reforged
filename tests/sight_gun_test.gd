extends SceneTree
## The Mi-24A's nose gun laid by the gunner sight:
##   godot --headless --path . --script res://tests/sight_gun_test.gd
## The gun follows the crosshair (aiming above for the drop), GUN fires it and the rounds land
## on the target point; a point outside the gun's arc says so; leaving the sight lets go.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	_check("Hind lays its nose gun from the sight", AircraftDef.by_id("mi35").sight_gun == "L")
	_check("Gazelle has no sight gun", AircraftDef.by_id("gazelle").sight_gun == "")

	var flat := func(_p: Vector3) -> float: return 0.0
	var h := Helicopter.new()
	h.def = AircraftDef.by_id("mi35")
	h.spawn = Vector3(0, 60, 0)
	root.add_child(h)
	var tc := TouchControls.new()
	root.add_child(tc)
	h.attach_controls(tc)
	h.fm.ground_height = flat
	h.fm.reset(Vector3(0, 60, 0))
	h.fm.engine_on = true
	h.fm.rpm = 1.0
	h.fm.on_ground = false
	h.fm.collective = 0.55
	h.fm._thrust_frac = 0.55
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	_check("sight and sight gun made", h.sight != null and h.sight_gun != null and h.guns.sight_side == "L")
	h.sight.ground_height = flat
	h.sight.ray = func(_a: Vector3, _b: Vector3) -> Array: return [Vector3.INF, 0, null]
	var g := h.sight_gun

	# the aiming maths: the angles it works out point the barrels the way asked
	var worst := 0.0
	for d: Vector3 in [Vector3(0, -0.2, -1), Vector3(0.5, -0.3, -1), Vector3(-0.7, -0.1, -1), Vector3(0.2, 0.15, -1)]:
		var dir := h.global_basis * d.normalized()
		var a := g.angles_for(dir)
		g.yaw = a.x
		g.pitch = a.y
		worst = maxf(worst, rad_to_deg(g.barrel_dir().angle_to(dir)))
	print("aim solve worst error %.3f deg" % worst)
	_check("the gun points where it is asked (within 0.1 deg)", worst < 0.1)
	h._process(1.0 / 60.0)          # the gun's nodes take the angles
	var node_dir := -g.pitch_node.global_basis.z.normalized()
	_check("barrel_dir matches the gun's nodes (within 0.1 deg)", rad_to_deg(node_dir.angle_to(g.barrel_dir())) < 0.1)
	g.yaw = 0.0
	g.pitch = 0.0

	# into the sight; a spot 800 m out, 25 deg right of the nose
	h.set_sight(true)
	tc.gunner_mode = true
	_check("sight on", tc.sight_mode and h.sight.active)
	var hdg := h.sight.heli_heading() - deg_to_rad(25.0)
	var target := h.fm.pos + Vector3(-sin(hdg), 0, -cos(hdg)) * 800.0
	target.y = 0.0
	h.sight.look_at_point(target)
	for i in 90:
		h._physics_process(1.0 / 60.0)
		h._process(1.0 / 60.0)
	print("dot %s (wanted %s), gun yaw %.1f pitch %.1f" % [h.sight.point, target, rad_to_deg(g.yaw), rad_to_deg(g.pitch)])
	_check("the gun swung onto the target point", h.sight_gun_in_arc and h.sight_gun_on_target)
	var to_dot := (h.sight.point - g.muzzle_point()).normalized()
	_check("it aims a little above the line to the dot (bullet drop)", g.barrel_dir().y > to_dot.y + 0.001)

	# GUN for 1.5 s: the rounds land round the target point
	var bullets := Bullets.new()
	root.add_child(bullets)
	bullets.ground_height = flat
	var impacts: Array[Vector3] = []
	bullets.hit_test = func(_from: Vector3, to: Vector3) -> bool:
		if to.y <= 0.01:
			impacts.append(to)
		return false
	h.guns.bullets = bullets
	var before := g.ammo
	h.sight_gun_fire = true
	for i in 90:
		h._physics_process(1.0 / 60.0)
		h._process(1.0 / 60.0)
		bullets.step(1.0 / 60.0)
	h.sight_gun_fire = false
	for i in 60:
		h._physics_process(1.0 / 60.0)
		h._process(1.0 / 60.0)
	for i in 300:
		bullets.step(1.0 / 60.0)
	var fired := before - g.ammo
	var want := float(h.def.gun.get("fire_rate", 16.0)) * 1.5
	_check("GUN fires the nose gun (%d rounds, ~%d wanted)" % [fired, int(want)], fired >= want * 0.8 and fired <= want * 1.15)
	_check("letting go stops it", not h.guns.sight_trigger and not g.firing)
	var mean := Vector3.ZERO
	for p in impacts:
		mean += p / impacts.size()
	var off := mean - target
	var rng_dir := Vector3(target.x - h.fm.pos.x, 0, target.z - h.fm.pos.z).normalized()
	print("miss along range %.1f m, across %.1f m, heli vel %s" % [off.dot(rng_dir), off.dot(rng_dir.cross(Vector3.UP)), h.fm.vel])
	# the rounds come in at a shallow angle, so a small miss in height is a long one along the
	# ground: judge it as the height the stream passes above / below the point
	var graze := atan2(h.fm.pos.y, Vector2(target.x - h.fm.pos.x, target.z - h.fm.pos.z).length())
	var miss_h := off.dot(rng_dir) * tan(graze)
	print("%d impacts, centred %.1f m from the target point (%.2f m in height at %.1f deg)" % [impacts.size(), mean.distance_to(target), miss_h, rad_to_deg(graze)])
	_check("the rounds land on the target point (within 1 m in height, 2 m across)",
		impacts.size() >= fired - 2 and absf(miss_h) < 1.0 and absf(off.dot(rng_dir.cross(Vector3.UP))) < 2.0)

	# a point well behind the gun's arc (the sight can look 110 deg off the nose, the gun 60)
	hdg = h.sight.heli_heading() + deg_to_rad(100.0)
	var behind := h.fm.pos + Vector3(-sin(hdg), 0, -cos(hdg)) * 500.0
	behind.y = 0.0
	h.sight.look_at_point(behind)
	h.sight.update()
	h._lay_sight_gun(1.0 / 60.0)
	_check("a point outside the gun's arc is OUT OF ARC", not h.sight_gun_in_arc and not h.sight_gun_on_target)

	# leaving the sight lets go of the gun
	h.sight_gun_fire = true
	h.set_sight(false)
	h._physics_process(1.0 / 60.0)
	_check("out of the sight the gun stops", not h.guns.sight_trigger and not h.sight_gun_fire)
	print("sight gun test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
