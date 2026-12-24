extends SceneTree
## Enemy soldiers hit by a helicopter's gun: one 7.62 mm (or bigger) round anywhere on the body
## kills, from level and from above, standing and crouched; a round beside him does not. Our own
## men keep their body armour. godot --headless --path . --script res://tests/gun_kill_test.gd

var fails := 0
var _rng := RandomNumberGenerator.new()


func _initialize() -> void:
	_main.call_deferred()


func _check(label: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + label)
	if not ok:
		fails += 1


func _reset(s: SoldierBrain, at: Vector3, crouched: bool) -> void:
	s.pos = at
	s.health = s.max_health()
	s.wounded = false
	s.state = SoldierBrain.State.GUARD
	s.crouched = crouched


## Share of `n` rounds of `rid` through the body that [hit, killed], coming down at `deg`.
func _shoot(battle: Battlefield, s: SoldierBrain, at: Vector3, rid: String, deg: float, crouched: bool, n := 200) -> Vector2:
	var hit := 0
	var dead := 0
	var tall := 1.1 if crouched else 1.7
	Bullets.step_round = rid
	for i in n:
		_reset(s, at, crouched)
		var yaw := _rng.randf() * TAU
		var pitch := deg_to_rad(deg)
		var d := Vector3(cos(yaw) * cos(pitch), -sin(pitch), sin(yaw) * cos(pitch))
		var through := at + Vector3(_rng.randf_range(-0.15, 0.15), _rng.randf_range(0.1, tall - 0.05), _rng.randf_range(-0.15, 0.15))
		# the step ends where the round meets the ground, as Bullets.step gives it
		var a := through - d * 6.0
		var b := through + d * minf(6.0, (through.y - at.y) / maxf(sin(pitch), 0.001))
		if battle.bullet_step(a, b, a - d * 200.0):
			hit += 1
		if s.is_dead():
			dead += 1
	Bullets.step_round = ""
	return Vector2(hit, dead) / n


func _main() -> void:
	_rng.seed = 5
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	for i in 30:
		await physics_frame
	var battle: Battlefield = world.get_node("Battlefield")
	var foe: SoldierBrain
	var ours: SoldierBrain
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and ours == null:
			ours = s
		elif s.team != SoldierBrain.FRIENDLY and foe == null and s.alive() and s.on_ground():
			foe = s
	# the two of them alone in the open sky: nothing else can stop a round
	battle.air_targets = []
	battle.soldiers.assign([foe, ours])
	var at := Vector3(3000, 500, 3000)
	ours.pos = at + Vector3(200, 0, 0)
	_reset(foe, at, false)
	battle._man_grid_frame = -1
	for rid in ["762x51", "127x99", "127x108"]:
		for crouched in [false, true]:
			for deg in [0.0, 20.0, 45.0, 70.0]:
				var r := _shoot(battle, foe, at, rid, deg, crouched)
				_check("%s from %2.0f deg above, %s: %3.0f%% hit, %3.0f%% dead" % [rid, deg, "crouched" if crouched else "standing", r.x * 100, r.y * 100],
					r.x > 0.99 and r.y > 0.99)
	_reset(foe, at, false)
	Bullets.step_round = "762x51"
	var beside := battle.bullet_step(at + Vector3(0.6, 1, -5), at + Vector3(0.6, 1, 5), at)
	var over := battle.bullet_step(at + Vector3(0, 2.2, -5), at + Vector3(0, 2.2, 5), at)
	_check("rounds beside and over him miss", not beside and not over and foe.health == foe.max_health())
	_reset(foe, at + Vector3(200, 0, 0), false)
	_reset(ours, at, false)
	battle._man_grid_frame = -1
	var f := _shoot(battle, ours, at, "762x51", 20.0, false)
	_check("our own men in body armour mostly live through one round (%.0f%% dead)" % (f.y * 100), f.x > 0.99 and f.y < 0.1)
	print("gun kill test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)
