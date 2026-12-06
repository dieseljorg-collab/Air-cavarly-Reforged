extends SceneTree
## Door gun checks: godot --headless --path . --script res://tests/gun_test.gd
## 1. Bullet drop: a round fired level from 100 m falls and slows as expected.
## 2. With the real model: guns found, aim limits hold, firing spends ammo, hands stay on grips.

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
	print("PASS" if ok else "FAIL")
	quit(0 if ok else 1)
	return false
