extends SceneTree
## Screenshots of the enemy Mi-2 gunships (writes /tmp/shots/mi2_*.png); needs models/mi2.glb:
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/mi2_screenshots.gd
## The aircraft are stepped by hand between pictures (fast), then a few frames are drawn.
const DT := 1.0 / 30.0

var world: Node3D
var cam: Camera3D
var wing: EnemyAirWing
var player: Helicopter
var hold := Vector3.INF
var hold_landed := false


func _initialize() -> void:
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String) -> void:
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/mi2_%s.png" % name)
	print("saved ", name)


func _look(from: Vector3, to: Vector3) -> void:
	cam.global_position = from
	cam.look_at(to, Vector3.UP)
	cam.current = true
	world.settle_map(from)
	for i in 4:
		await process_frame


func _hold_player() -> void:
	if hold == Vector3.INF:
		return
	player.fm.pos = hold
	player.fm.vel = Vector3.ZERO
	player.fm.on_ground = hold_landed
	player.fm.engine_on = true
	player.fm.rpm = 1.0
	player.global_position = hold


## Fly the enemy (and nothing else) forward `seconds`.
func _step(seconds: float, until: Callable = Callable()) -> void:
	for i in int(seconds / DT):
		_hold_player()
		wing._physics_process(DT)
		for c: EnemyHeli in wing.crews:
			c.heli._physics_process(DT)
			c.heli._process(DT)          # the fixed gun fires here
			c.heli.rockets._physics_process(DT)
			c.bullets.step(DT)
		if until.is_valid() and until.call():
			return
		if OS.has_environment("EA_DEBUG") and i % 300 == 0:
			for c: EnemyHeli in wing.crews:
				print("  t%d %s %s pos %s agl %.0f rockets %d tgt %s" % [i / 30, c.name, c.state, c.heli.global_position.round(), c.heli.fm.pos.y - world.terrain.height(c.heli.fm.pos.x, c.heli.fm.pos.z), c.heli.rockets.left, c.target])


func _main() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	for i in 5:
		await process_frame
	for c in world.get_children():
		if c is HeliCamera:
			cam = c
			c.set_process(false)
			c.set_physics_process(false)
		if c is EnemyAirWing:
			wing = c
		if c is Helicopter:
			player = c
	player.set_physics_process(false)
	var t: Terrain = world.terrain
	var naw: Dictionary = MapLayout.CAPITALS[0]
	var g: EnemyGunship = null
	for c: EnemyHeli in wing.crews:
		if c is EnemyGunship and c.capital["name"] == "Nawabad":
			g = c
	var gp: Vector2 = naw["gunship_pad"]
	var pad := Vector3(gp.x, t.height(gp.x, gp.y), gp.y)
	# 1: parked on its pad at Nawabad's heliport, the Mi-8s behind
	await _look(pad + Vector3(-16, 5, 14), pad + Vector3(0, 1.6, 0))
	await _save("parked")
	await _look(pad + Vector3(-11, 2.2, -5), pad + Vector3(-0.8, 0.9, -0.8))
	await _save("parked_gun_side")
	# the Mi-8s beside it carry UPK-23 gun pods on the outer pylons
	var p8: Vector2 = (naw["pads"] as Array)[0]
	var m8 := Vector3(p8.x, t.height(p8.x, p8.y), p8.y)
	await _look(m8 + Vector3(-9, 2.2, -9), m8 + Vector3(-2.6, 1.2, -0.6))
	await _save("mi8_gun_pods")
	# 2: a Black Hawk hovering 1.8 km south: the Mi-2 scrambles and makes a cannon run
	var hold_at := Vector3(3500, 0, -1700)
	hold = hold_at + Vector3(0, t.height(hold_at.x, hold_at.z) + 80.0, 0)
	player.fm.pos = hold
	player.fm.basis = Basis(Vector3.UP, PI)
	player.global_transform = Transform3D(player.fm.basis, hold)
	_step(200.0, func() -> bool: return g.heli.cannon.firing)
	_step(0.25)
	var mp := g.heli.global_position
	print("Mi-2 %s at %s, %d m from the Black Hawk, %d shots" % [g.state, mp, mp.distance_to(hold), g.heli.cannon.shots])
	var fwd := -g.heli.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var left := Vector3.UP.cross(fwd)
	await _look(mp + left * 16.0 + fwd * 6.0 + Vector3(0, 3, 0), mp + fwd * 12.0)
	await _save("cannon_run")
	await _look(hold - (mp - hold).normalized() * 25.0 + Vector3(0, 6, 0), mp)
	await _save("from_blackhawk")
	quit()
