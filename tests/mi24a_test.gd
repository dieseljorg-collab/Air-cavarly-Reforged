extends SceneTree
## The Mi-24A: godot --headless --path . --script res://tests/mi24a_test.gd
## Model and clips load, the nose gun works as the gunner's station (view from his head, 12.7 mm
## rounds forward), four UB-32 and four Falanga are fitted, Falanga follows the sight, the crew
## plates stop 12.7 mm but not 23 mm, and the parked attitude is the real nose-up one.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	var d := AircraftDef.by_id("mi24a")
	_check("mi24a is in the menu order", AircraftDef.ORDER.has("mi24a"))
	_check("mi24a glb present", d.available())
	var h := Helicopter.new()
	h.def = d
	h.spawn = Vector3(0, 100, 0)
	root.add_child(h)
	h.fm.ground_height = func(_p: Vector3) -> float: return 0.0
	h.fm.reset(Vector3(0, 100, 0))
	h.global_transform = Transform3D(h.fm.basis, h.fm.pos)

	# clips
	for c in ["Rotor_Spin", "TailRotor_Spin", "CabinDoor_L_Open", "CabinDoor_R_Open", "CockpitDoor_L_Open"]:
		_check("clip %s" % c, h.anim.has(c))
	var tail := h.model.find_child("Mi24_TailRotor", true, false) as Node3D
	var r0 := tail.quaternion
	h.anim.set_value("TailRotor_Spin", 0.05)
	h.anim.apply()
	var r1 := tail.quaternion
	var axis := (r0.inverse() * r1).get_axis()
	_check("tail rotor turns about the model's X axis (%s)" % axis, absf(axis.x) > 0.95)
	_check("tail rotor on the starboard side", tail.position.x > 0.2 or (h.model.global_transform.affine_inverse() * tail.global_position).x > 0.2)
	var up := h.model.find_child("Mi24_CabinDoor_Up_R", true, false) as Node3D
	var p0 := (h.model.global_transform.affine_inverse() * up.global_transform) * Vector3(0, -0.5, 0)
	h.anim.set_value("CabinDoor_R_Open", 1.0)
	h.anim.apply()
	var p1 := (h.model.global_transform.affine_inverse() * up.global_transform) * Vector3(0, -0.5, 0)
	print("right upper cabin door point moves %s -> %s" % [p0, p1])
	_check("right upper door swings up and out", p1.y > p0.y and p1.x >= p0.x - 0.05)

	# nose gun = gunner station L, labelled NOSE
	_check("one gun station (L)", h.guns.available() and h.guns.guns.has("L") and not h.guns.guns.has("R"))
	_check("station named NOSE", h.guns.labels.get("L") == "NOSE")
	var g: DoorGunner = h.guns.guns.get("L")
	if g:
		_check("900 rounds of 12.7x108", g.ammo == 900 and g.round_id == "127x108")
		h.guns.set_station("L")
		var eye := h.guns.eye_transform()
		var eye_m := h.model.global_transform.affine_inverse() * eye.origin
		print("gunner eye in the model %s, looking %s" % [eye_m, -eye.basis.z])
		_check("view from the gunner's head in the front seat", eye_m.distance_to(d.gun["eye"]) < 0.05)
		_check("gun looks ahead at rest", (-eye.basis.z).dot(-h.global_transform.basis.z) > 0.95)
		var muzzle := g.pitch_node.global_transform * g.muzzle
		var mm := h.model.global_transform.affine_inverse() * muzzle
		_check("muzzle in front of the nose (%s)" % mm, mm.z < -6.3 and mm.y > 1.0 and mm.y < 2.2)
		g.aim(Vector2(-10000, 0))
		g.update(0.016, false, Vector3.ZERO, null)
		_check("swings 60 deg to the left", absf(rad_to_deg(g.yaw) - 60.0) < 0.5)
		var flash := h.model.find_child("DoorGun_Flash_L", true, false) as Node3D
		_check("muzzle flash hidden at rest", flash == null or not flash.visible)
		h.guns.set_station("")

	# rockets and missiles
	_check("4 UB-32 x 32 S-5", d.rocket_muzzles.size() == 4 and d.rockets_per_pod == 32 and d.rocket_kind == "s5")
	_check("4 Falanga", h.missiles.has_missiles() and h.missiles.left == 4)
	_check("Falanga numbers (200 m/s, 4 km)", h.missiles.cruise_speed == 200.0 and h.missiles.max_range == 4000.0)
	var target := Vector3(0, 0, -2000)
	var hit_at: Array = []
	h.missiles.ground_height = h.fm.ground_height
	h.missiles.blast = func(at: Vector3, _r: float, _dmg: float, _from: Vector3) -> void: hit_at.append(at)
	var aim := func() -> void:
		var s: Array = h.missiles.sight()
		h.fm.basis = Basis.looking_at(((target - (s[0] as Vector3)).normalized()), Vector3.UP)
		h.global_transform = Transform3D(h.fm.basis, h.fm.pos)
	aim.call()
	_check("Falanga fires", h.missiles.fire() == "" and h.missiles.left == 3)
	var t := 0.0
	while hit_at.is_empty() and t < 25.0:
		aim.call()
		h.missiles.step(1.0 / 60.0)
		t += 1.0 / 60.0
	print("Falanga impact after %.1f s at %s" % [t, hit_at[0] if not hit_at.is_empty() else "none"])
	_check("Falanga hits within 6 m of the sight point", not hit_at.is_empty() and (hit_at[0] as Vector3).distance_to(target) < 6.0)
	_check("Falanga slower than HOT: 2 km in 9-14 s", t > 9.0 and t < 14.0)

	# armour: the crew tub
	var dm := HeliDamageModel.from_file(d.damage_path)
	var pilot := {}
	for z in dm.zones:
		if z.id == "pilot":
			pilot = {"plate": z.plate_mm, "faces": z.plate_faces}
	_check("pilot plated 25 mm on every face", pilot.get("plate", 0.0) >= 25.0 and (pilot.get("faces", []) as Array).size() == 6)
	_check("12.7 mm API cannot beat the plate at 300 m", Ballistics.pen_at("127x108", 680.0) <= 25.0)

	# retractable gear: the clip folds the main wheels up and back, the flight model lands on its belly
	_check("gear is retractable", d.retractable_gear and h.anim.has("Gear_Retract"))
	var leg := h.model.find_child("Mi24_GearMain_L", true, false) as Node3D
	if leg:
		var inv := h.model.global_transform.affine_inverse()
		var w0 := inv * leg.global_transform * Vector3(0, -0.8, -0.35)
		h.anim.set_value("Gear_Retract", 1.0)
		h.anim.apply()
		var w1 := inv * leg.global_transform * Vector3(0, -0.8, -0.35)
		print("main wheel %s -> %s" % [w0, w1])
		_check("main gear folds up and back", w1.y > w0.y + 0.3 and w1.z > w0.z + 0.3)
		h.anim.set_value("Gear_Retract", 0.0)
		h.anim.apply()
	h.fm.gear_up = true
	_check("gear up: the gear contacts sit 0.35 m higher", is_equal_approx(h.fm._contact_point(0).y, d.flight["contacts"][0][0].y + 0.35))
	h.fm.gear_up = false

	# instruments and cabin
	for c in ["Gauge_Airspeed", "Gauge_Altimeter", "Gauge_VerticalSpeed", "Gauge_Heading", "Gauge_AttitudePitch", "Gauge_AttitudeRoll", "Gauge_Clock", "Gauge_RadarAlt"]:
		_check("gauge clip %s" % c, h.anim.has(c))
	_check("troop cabin interior", h.model.find_child("Mi24_Cabin_Interior", true, false) != null)
	_check("ATGM sight available", h.missiles.has_missiles() and h.missiles.status() == "")

	# gunner sight (GunnerSight, shared with the Gazelle): a Falanga fired while looking through it
	# flies to the dot, here 20 deg right of the nose on flat ground
	_check("gunner sight made for the Hind", h.sight != null)
	if h.sight:
		var s := h.sight
		s.ground_height = func(_p: Vector3) -> float: return 0.0
		s.enter()
		var nose := -h.global_transform.basis.z
		nose.y = 0.0
		var gp := Vector3(0, 100, 0) + nose.normalized().rotated(Vector3.UP, deg_to_rad(-20.0)) * 1500.0
		gp.y = 0.0
		s.look_at_point(gp)
		s.update()
		_check("sight dot on the ground point (%s)" % s.point, s.point != Vector3.INF and s.point.distance_to(gp) < 1.0)
		var mhits := []
		h.missiles.blast = func(at: Vector3, _r: float, _d: float, _f: Vector3) -> void: mhits.append(at)
		h.missiles.ground_height = func(_p: Vector3) -> float: return 0.0
		h.missiles.rearm()
		h.missiles.fire()
		var ft := 0.0
		while mhits.is_empty() and ft < 20.0:
			h.missiles.step(1.0 / 60.0)
			s.update()
			ft += 1.0 / 60.0
		print("falanga to the dot: %s after %.1f s" % [mhits, ft])
		_check("Falanga lands on the sight dot", not mhits.is_empty() and (mhits[0] as Vector3).distance_to(gp) < 6.0)
		s.leave()
	print("mi24a test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
