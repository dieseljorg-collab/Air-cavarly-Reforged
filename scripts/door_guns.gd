class_name DoorGuns
extends RefCounted
## The two M134 door guns and their gunners.
##
## Each side in the model (suffix _L / _R) has:
##   DoorGun_Yaw_*      turns the gun left/right (local Y)
##   DoorGun_Pitch_*    tilts it up/down (local X), parent of the parts below
##   DoorGun_Barrels_*  the six-barrel cluster, spins about local Z
##   DoorGun_Flash_*    muzzle flash mesh, shown only while firing
##   DoorGunner_Rig_*   the seated gunner; his arms are kept on the grips here with two-bone IK
## Aiming is driven directly from code; the Traverse / Elevate / Fire clips in the model are
## for previewing in Blender and are skipped by HeliAnimator.

const SIDES := ["L", "R"]
const ROUNDS_PER_GUN := 3000
const FIRE_RATE := 50.0             # rounds per second (3000 rpm)
const SPIN_UP_TIME := 0.35          # seconds from rest to full barrel speed
const BARREL_REVS := 8.0            # visual barrel revolutions per second at full speed
const AIM_SENSITIVITY := 0.0035     # radians per pixel of swipe
## Gun frame (Godot axes, pitch node): grips sit 0.30 m behind the pivot, 0.075 m up.
const GRIP_L := Vector3(-0.09, 0.075, 0.30)
const GRIP_R := Vector3(0.09, 0.075, 0.30)
const MUZZLE := Vector3(0.0, 0.06, -0.72)
const EYE := Vector3(0.0, 0.30, 0.50)     # fallback when the model has no gunner rig
const HEAD_EYE_UP := 0.10                   # eyes above the head bone
const HEAD_EYE_FWD := 0.09                  # and toward the gun

class Gun:
	var side := "L"
	var yaw_node: Node3D
	var pitch_node: Node3D
	var barrels: Node3D
	var flash: Node3D
	var skeleton: Skeleton3D
	var yaw_base := Quaternion.IDENTITY
	var pitch_base := Quaternion.IDENTITY
	var barrel_base := Quaternion.IDENTITY
	var yaw := 0.0
	var pitch := 0.0
	var yaw_limits := Vector2(deg_to_rad(-45.0), deg_to_rad(45.0))
	var pitch_limits := Vector2(deg_to_rad(-45.0), deg_to_rad(15.0))
	var ammo := ROUNDS_PER_GUN
	var spin := 0.0                 # 0..1 barrel speed
	var spin_phase := 0.0
	var shot_timer := 0.0
	var firing := false
	var shots_fired := 0
	var arms := {}                  # "L"/"R" -> [upper, fore, hand] bone ids
	var head_bone := -1

var guns := {}                      # "L"/"R" -> Gun
## Which gun the player is on: "" (flying), "L" or "R".
var station := ""
var trigger := false
var bullets: Bullets
var _rng := RandomNumberGenerator.new()


func _init(model: Node) -> void:
	for s in SIDES:
		var g := Gun.new()
		g.side = s
		g.yaw_node = model.find_child("DoorGun_Yaw_" + s, true, false) as Node3D
		g.pitch_node = model.find_child("DoorGun_Pitch_" + s, true, false) as Node3D
		g.barrels = model.find_child("DoorGun_Barrels_" + s, true, false) as Node3D
		g.flash = model.find_child("DoorGun_Flash_" + s, true, false) as Node3D
		var rig := model.find_child("DoorGunner_Rig_" + s, true, false)
		if rig is Skeleton3D:
			g.skeleton = rig
		elif rig:
			g.skeleton = rig.find_children("*", "Skeleton3D", true, false).front() if not rig.find_children("*", "Skeleton3D", true, false).is_empty() else null
		if g.yaw_node == null or g.pitch_node == null:
			continue
		g.yaw_base = g.yaw_node.quaternion
		g.pitch_base = g.pitch_node.quaternion
		if g.barrels:
			g.barrel_base = g.barrels.quaternion
		if g.flash:
			g.flash.visible = false
		var extras = g.yaw_node.get_meta("extras", {})
		if extras is Dictionary:
			if extras.has("yaw_min_deg"):
				g.yaw_limits = Vector2(deg_to_rad(extras["yaw_min_deg"]), deg_to_rad(extras["yaw_max_deg"]))
			if extras.has("pitch_min_deg"):
				g.pitch_limits = Vector2(deg_to_rad(extras["pitch_min_deg"]), deg_to_rad(extras["pitch_max_deg"]))
		if g.skeleton:
			g.head_bone = g.skeleton.find_bone("Head")
			for hand in ["L", "R"]:
				var ids := [_bone(g.skeleton, "UpperArm", hand), _bone(g.skeleton, "Forearm", hand), _bone(g.skeleton, "Hand", hand)]
				if not ids.has(-1):
					g.arms[hand] = ids
		guns[s] = g


func _bone(sk: Skeleton3D, base: String, hand: String) -> int:
	for n in [base + "." + hand, base + "_" + hand, base + hand]:
		var i := sk.find_bone(n)
		if i != -1:
			return i
	return -1


func available() -> bool:
	return not guns.is_empty()


func current() -> Gun:
	return guns.get(station)


## Cycle flying -> left gun -> right gun -> flying. Returns the new station.
func next_station() -> String:
	var order := [""]
	for s in SIDES:
		if guns.has(s):
			order.append(s)
	station = order[(order.find(station) + 1) % order.size()]
	if station == "":
		trigger = false
	return station


## Swipe on screen moves the gun of the current station. Swipe right aims right, up aims up.
func aim(delta_px: Vector2) -> void:
	var g := current()
	if g == null:
		return
	g.yaw = clampf(g.yaw - delta_px.x * AIM_SENSITIVITY, g.yaw_limits.x, g.yaw_limits.y)
	g.pitch = clampf(g.pitch - delta_px.y * AIM_SENSITIVITY, g.pitch_limits.x, g.pitch_limits.y)


func rearm() -> void:
	for g: Gun in guns.values():
		g.ammo = ROUNDS_PER_GUN


## Where the gunner's eye is, looking along the barrels.
## First person through the gunner's own eyes: the camera sits in the gunner's head (10 cm
## above the head bone, a little forward) and looks where the gun points. The head's back
## faces are culled, so it doesn't block the view from inside.
func eye_transform() -> Transform3D:
	var g := current()
	if g == null:
		return Transform3D.IDENTITY
	var t := g.pitch_node.global_transform.orthonormalized()
	if g.skeleton and g.head_bone >= 0:
		var head := g.skeleton.global_transform * g.skeleton.get_bone_global_pose(g.head_bone).origin
		var fwd := -t.basis.z
		var flat := Vector3(fwd.x, 0.0, fwd.z).normalized() if Vector2(fwd.x, fwd.z).length() > 0.01 else fwd
		var eye := head + t.basis.y.normalized() * HEAD_EYE_UP + flat * HEAD_EYE_FWD
		return Transform3D(t.basis, eye)
	return Transform3D(t.basis, t * EYE)


## Advance spin-up, firing, barrels, flash and gunner arms. heli_vel is the aircraft's
## velocity so the rounds leave with it.
func update(dt: float, heli_vel: Vector3) -> void:
	for g: Gun in guns.values():
		g.firing = trigger and g.side == station and g.ammo > 0
		g.spin = move_toward(g.spin, 1.0 if g.firing else 0.0, dt / (SPIN_UP_TIME if g.firing else 1.2))
		g.spin_phase = fposmod(g.spin_phase + g.spin * BARREL_REVS * dt, 1.0)

		g.yaw_node.quaternion = g.yaw_base * Quaternion(Vector3.UP, g.yaw)
		g.pitch_node.quaternion = g.pitch_base * Quaternion(Vector3.RIGHT, g.pitch)
		if g.barrels:
			g.barrels.quaternion = g.barrel_base * Quaternion(Vector3.BACK, g.spin_phase * TAU)

		var shooting := g.firing and g.spin > 0.98
		if shooting:
			g.shot_timer += dt
			var muzzle := g.pitch_node.global_transform * MUZZLE
			var dir := -g.pitch_node.global_basis.z.normalized()
			while g.shot_timer >= 1.0 / FIRE_RATE and g.ammo > 0:
				g.shot_timer -= 1.0 / FIRE_RATE
				g.ammo -= 1
				g.shots_fired += 1
				if bullets:
					# about 2 mils of dispersion, like a pintle-mounted minigun
					var spread := Vector3(_rng.randfn(0.0, 0.002), _rng.randfn(0.0, 0.002), _rng.randfn(0.0, 0.002))
					bullets.fire(muzzle, (dir + spread).normalized(), heli_vel, g.shots_fired % 5 == 0)
		else:
			g.shot_timer = 0.0
		if g.flash:
			g.flash.visible = shooting and _rng.randf() > 0.25
			if g.flash.visible:
				var s := _rng.randf_range(0.6, 1.15)
				g.flash.scale = Vector3(s, s * _rng.randf_range(0.8, 1.2), s)
				g.flash.rotate_object_local(Vector3.BACK, _rng.randf() * TAU)
		_pose_arms(g)


## Keep the gunner's hands on the grips: a two-bone IK per arm that keeps the elbow bent
## the way the rest pose bends it.
func _pose_arms(g: Gun) -> void:
	var sk := g.skeleton
	if sk == null or g.arms.is_empty():
		return
	var to_sk := sk.global_transform.affine_inverse()
	for hand in g.arms:
		var ids: Array = g.arms[hand]
		var upper: int = ids[0]
		var fore: int = ids[1]
		var hnd: int = ids[2]
		sk.set_bone_pose_rotation(upper, sk.get_bone_rest(upper).basis.get_rotation_quaternion())
		sk.set_bone_pose_rotation(fore, sk.get_bone_rest(fore).basis.get_rotation_quaternion())
		var grip := GRIP_L if hand == "L" else GRIP_R
		var target := to_sk * (g.pitch_node.global_transform * grip)
		var gu := sk.get_bone_global_pose(upper)
		var gf := sk.get_bone_global_pose(fore)
		var gh := sk.get_bone_global_pose(hnd)
		var s := gu.origin
		var e0 := gf.origin
		var h0 := gh.origin
		var a := s.distance_to(e0)
		var b := e0.distance_to(h0)
		var to_t := target - s
		var dist := clampf(to_t.length(), 0.01, a + b - 0.001)
		var dir := to_t.normalized()
		var bend := (e0 - s) - dir * (e0 - s).dot(dir)
		if bend.length() < 0.0001:
			bend = Vector3.DOWN
		bend = bend.normalized()
		var x := (a * a - b * b + dist * dist) / (2.0 * dist)
		var hgt := sqrt(maxf(a * a - x * x, 0.0))
		var elbow := s + dir * x + bend * hgt
		# upper arm
		var q1 := _arc(e0 - s, elbow - s)
		var parent_u := sk.get_bone_parent(upper)
		var pb := sk.get_bone_global_pose(parent_u).basis if parent_u != -1 else Basis.IDENTITY
		var new_u := Basis(q1) * gu.basis
		sk.set_bone_pose_rotation(upper, (pb.inverse() * new_u).get_rotation_quaternion())
		# forearm
		gf = sk.get_bone_global_pose(fore)
		gh = sk.get_bone_global_pose(hnd)
		var q2 := _arc(gh.origin - gf.origin, s + dir * dist - gf.origin)
		var new_f := Basis(q2) * gf.basis
		var gu2 := sk.get_bone_global_pose(upper)
		sk.set_bone_pose_rotation(fore, (gu2.basis.inverse() * new_f).get_rotation_quaternion())


func _arc(from: Vector3, to: Vector3) -> Quaternion:
	if from.length() < 1e-6 or to.length() < 1e-6:
		return Quaternion.IDENTITY
	var f := from.normalized()
	var t := to.normalized()
	if f.dot(t) > 0.999999:
		return Quaternion.IDENTITY
	return Quaternion(f, t)
