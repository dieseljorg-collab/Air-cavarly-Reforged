extends SceneTree
## Door gun checks: godot --headless --path . --script res://tests/gun_test.gd
## 1. Bullet drop: a round fired level from 100 m falls and slows as expected.
## 2. With the real model: guns found, aim limits hold, firing spends ammo, hands stay on grips.
## 3. The gunner modules: installed from scenes/gunners, and from the gunner's eye nothing of
##    the gunner or the gun body blocks the view at any aim angle (the old clipping bug).

func _initialize() -> void:
	var ok := true
	# --- 1. ballistics, without a scene tree ---
	var b := Bullets.new()
	b._ready()
	b.fire(Vector3(0, 100, 0), Vector3(0, 0, -1), Vector3.ZERO, true)
	var t := 0.0
	while t < 1.0 - 0.0001:
		b.step(1.0 / 120.0)
		t += 1.0 / 120.0
	var p: Vector3 = b._pos[0]
	var v: Vector3 = b._vel[0]
	print("after 1 s: range %.0f m, drop %.2f m, speed %.0f m/s" % [-p.z, 100.0 - p.y, v.length()])
	ok = ok and (-p.z) > 500.0 and (-p.z) < 850.0 and (100.0 - p.y) > 3.5 and (100.0 - p.y) < 5.5
	var n := 0
	while b.count() > 0 and n < 2000:
		b.step(1.0 / 60.0)
		n += 1
	print("round hit the ground after %.2f s, impacts %d" % [t + n / 60.0, b.impacts])
	ok = ok and b.impacts == 1
	b.free()
	_ok = ok


var _ok := true
var _done := false


func _process(_dt: float) -> bool:
	if _done:
		return true
	_done = true
	var ok := _ok
	# --- 2. the model ---
	var path := "res://models/blackhawk.glb"
	var scene: PackedScene = load(path)
	var model := scene.instantiate() as Node3D
	root.add_child(model)
	var guns := DoorGuns.new(model)
	print("guns found: ", guns.guns.keys())
	if guns.available():
		guns.next_station()
		var g := guns.current()
		guns.aim(Vector2(-100000, -100000))
		print("aim clamps to yaw %.0f, pitch %.0f deg" % [rad_to_deg(g.yaw), rad_to_deg(g.pitch)])
		ok = ok and is_equal_approx(g.yaw, g.yaw_limits.y) and is_equal_approx(g.pitch, g.pitch_limits.y)
		guns.aim(Vector2(30000, 30000))
		guns.trigger = true
		for i in 60:
			guns.update(1.0 / 60.0, Vector3.ZERO)
		print("ammo after 1 s of trigger (0.35 s spin-up): ", g.ammo)
		ok = ok and g.ammo < DoorGuns.ROUNDS_PER_GUN and g.ammo > DoorGuns.ROUNDS_PER_GUN - 50
		if g.skeleton and not g.arms.is_empty():
			for hand in g.arms:
				var ids: Array = g.arms[hand]
				var sk := g.skeleton
				var wrist := sk.global_transform * sk.get_bone_global_pose(ids[2]).origin
				var grip := g.pitch_node.global_transform * (DoorGuns.GRIP_L if hand == "L" else DoorGuns.GRIP_R)
				print("hand %s is %.3f m from its grip" % [hand, wrist.distance_to(grip)])
				ok = ok and wrist.distance_to(grip) < 0.03
		else:
			print("no gunner rig found")
		ok = _check_modules(model, guns) and ok
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
	return false


## In first person the gunner's body is on the layer cameras leave out, and rays across his
## view must not hit the gun's body or mount within 1 m.
func _check_modules(model: Node3D, guns: DoorGuns) -> bool:
	var ok := true
	for side in guns.guns:
		var g: DoorGunner = guns.guns[side]
		var from_scene := g.scene_file_path != ""
		print("%s gunner module from %s" % [side, g.scene_file_path if from_scene else "the model's own parts"])
		ok = ok and from_scene
		guns.set_station(side)
		ok = ok and g.body != null and g.body.layers == DoorGunner.BODY_HIDDEN_LAYER and g.fp_arms != null and g.fp_arms.visible
		var blockers: Array[MeshInstance3D] = []
		for mi in g.find_children("*", "MeshInstance3D", true, false):
			var n := String(mi.name)
			if n.begins_with("DoorGun_Barrels") or n.begins_with("DoorGun_Flash") or mi == g.fp_arms:
				continue      # the barrels are meant to be in view; arms only show on the grips
			if mi.layers & DoorGunner.BODY_HIDDEN_LAYER:
				continue      # the gunner's own body, which the camera doesn't draw
			blockers.append(mi)
		var worst := 0
		for yaw_deg in [-45.0, 0.0, 45.0]:
			for pitch_deg in [-45.0, -20.0, 0.0, 15.0]:
				g.yaw = deg_to_rad(yaw_deg)
				g.pitch = deg_to_rad(pitch_deg)
				g.update(0.0, false, Vector3.ZERO, null)
				var eye := g.eye_transform()
				var hits := 0
				for ix in range(-6, 7):
					for iy in range(-3, 4):
						var d := eye.basis * Vector3(ix * 0.12, iy * 0.12, -1.0).normalized()
						for mi in blockers:
							if _ray_hits(mi, eye.origin, d, 1.0):
								hits += 1
								break
				worst = maxi(worst, hits)
				if hits > 0:
					print("  %s gun at yaw %d pitch %d: %d of 91 view rays blocked" % [side, yaw_deg, pitch_deg, hits])
		print("%s gunner view: worst %d of 91 rays blocked by the gun body or mount" % [side, worst])
		ok = ok and worst == 0
	guns.set_station("")
	return ok


func _ray_hits(mi: MeshInstance3D, o: Vector3, d: Vector3, max_dist: float) -> bool:
	if mi.mesh == null:
		return false
	var tri := mi.mesh.get_faces()
	var xf := mi.global_transform
	for t in range(0, tri.size(), 3):
		var r = Geometry3D.ray_intersects_triangle(o, d, xf * tri[t], xf * tri[t + 1], xf * tri[t + 2])
		if r != null and o.distance_to(r) < max_dist:
			return true
	return false

