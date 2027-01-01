extends SceneTree
## Screenshots of the enemy Mi-8s (writes /tmp/shots/enemy_*.png):
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/enemy_air_screenshots.gd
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
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/enemy_%s.png" % name)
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
	var hp: Vector2 = naw["heliport"]
	var pad := Vector3(hp.x, t.height(hp.x, hp.y), hp.y)
	# 1: parked on the heliport outside Bimbach
	await _look(pad + Vector3(-45, 18, 40), pad + Vector3(0, 2, 0))
	await _save("heliport")
	# 2: a Black Hawk hovering 1.6 km south: they start up and come for it
	var hold_at := Vector3(3500, 0, -1750)
	hold = hold_at + Vector3(0, t.height(hold_at.x, hold_at.z) + 80.0, 0)
	player.fm.pos = hold
	player.fm.basis = Basis(Vector3.UP, PI)     # facing north, towards Bimbach
	player.global_transform = Transform3D(player.fm.basis, hold)
	_step(70.0)
	var m8: EnemyHeli = wing.crews[0]
	_step(40.0, func() -> bool: return m8.heli.guns.sight_trigger)
	print("Mi-8 %s at %s, %d m from the Black Hawk" % [m8.state, m8.heli.global_position, m8.heli.global_position.distance_to(hold)])
	var mp := m8.heli.global_position
	var away := (mp - hold).normalized()
	await _look(mp + away * 28.0 + Vector3(0, 6, 0) + away.cross(Vector3.UP) * 14.0, hold)
	await _save("door_gun_attack")
	# 3: from behind the Black Hawk, the HUD bracket on the Mi-8
	await _look(hold - (mp - hold).normalized() * 30.0 + Vector3(0, 7, 0), mp)
	await _save("hud_marker")
	# 4: a Black Hawk landed near Pilgerzell gets a rocket pass
	var mir: Dictionary = MapLayout.CAPITALS[1]
	var mh: Vector2 = mir["heliport"]
	var land := Vector3(mh.x + 1100.0, 0, mh.y + 1150.0)
	land.y = t.height(land.x, land.z)
	hold = land + Vector3(0, 2.0, 0)
	hold_landed = true
	var r8: EnemyHeli = null
	for c: EnemyHeli in wing.crews:
		if c.capital["name"] == "Pilgerzell":
			r8 = c
	_step(300.0, func() -> bool: return r8.state == "attack" and r8.heli.rockets._rockets.size() >= 2)
	_step(0.15)
	print("Pilgerzell Mi-8 %s, %d rockets in the air, %d m out" % [r8.state, r8.heli.rockets._rockets.size(), r8.heli.global_position.distance_to(land)])
	var rp := r8.heli.global_position
	var fwd := -r8.heli.global_basis.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var side := fwd.cross(Vector3.UP)
	await _look(rp + side * 26.0 + Vector3(0, 6, 0) + fwd * 6.0, rp + fwd * 25.0 + Vector3(0, -6, 0))
	await _save("rocket_pass")
	quit()
