extends SceneTree
## Battle and crash damage up close, on one aircraft over bare ground, with nothing else in the way.
## Writes /tmp/shots/close_<id>_<what>.png: holes, slant (gouges), blast, glass, inside, crash_a, crash_b,
## crash_nose, wall.
##   xvfb-run -a godot --path . --rendering-driver opengl3 --resolution 1280x720 --script res://tools/damage_closeups.gd -- uh60 [what ...]
var h: Helicopter
var cam: Camera3D
var id := "uh60"
var only: PackedStringArray


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		id = args[0]
		only = args.slice(1)
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _frames(n: int) -> void:
	for i in n:
		await process_frame


func _shot(what: String, from: Vector3, at: Vector3, fov := 45.0) -> void:
	cam.fov = fov
	cam.global_position = from
	cam.look_at(at)
	await _frames(4)
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/close_%s_%s.png" % [id, what])
	print("saved %s: marks %d, blows %d, debris %d" % [what, h.fx.marks.count(), h.fx.wreck.blows.size(), h.fx.wreck.debris.size()])


func _wants(what: String) -> bool:
	return only.is_empty() or what in only


func _fire(at: Vector3, offset: Vector3, rid: String) -> void:
	var from := h.global_transform * (at + offset)
	var to := h.global_transform * at
	h.damage.rounds_hit = 1            # or it counts as repaired
	h.fx.hit(to, (to - from).normalized(), float(Ballistics.terminal(rid)["cal"]), Ballistics.terminal(rid)["kind"] == "heat")


func _fly_into(vel: Vector3, pitch: float, bank: float, up := 3.0, wall := false) -> void:
	h._reset()
	h.fm.reset(Vector3(0, up, 0), 0.0)
	h.fm.basis = Basis.from_euler(Vector3(deg_to_rad(pitch), 0, deg_to_rad(bank)))
	h.fm.vel = vel
	h.fm.on_ground = false
	h.fm.engine_on = true
	h.fm.rpm = 1.0
	h.fm.obstacles = Callable()
	if wall:
		h.fm.obstacles = func(_p: Vector3, _r: float) -> Array: return [[AABB(Vector3(-15, 0, -14), Vector3(30, 9, 3)), "solid"]]
	RenderingServer.render_loop_enabled = false       # nobody looks while it falls: much faster
	for i in 300:
		await physics_frame
	RenderingServer.render_loop_enabled = true
	await _frames(20)
	# how high the lowest part of it is over the ground (about 0: it lies on it)
	var low := {}
	for mi: MeshInstance3D in h.model.find_children("*", "MeshInstance3D", true, false):
		if mi.has_meta("joined") or mi.has_meta("damage_mark") or mi.mesh == null or not mi.is_visible_in_tree():
			continue
		for s in mi.mesh.get_surface_count():
			for v: Vector3 in mi.mesh.surface_get_arrays(s)[Mesh.ARRAY_VERTEX]:
				var y := (mi.global_transform * v).y
				if y < low.get(mi.name, INF):
					low[mi.name] = y
	for d: Variant in h.fx.wreck.debris:
		if is_instance_valid(d):
			var y := INF
			for mi: MeshInstance3D in d.find_children("*", "MeshInstance3D", true, false):
				for v: Vector3 in mi.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
					y = minf(y, (mi.global_transform * v).y)
			print("  piece: %.2f over the ground, resting %s, corners %d" % [y, d.resting, d.corners.size()])
	var names := low.keys()
	names.sort_custom(func(a: Variant, b: Variant) -> bool: return low[a] < low[b])
	print("lowest: ", names.slice(0, 4).map(func(n: Variant) -> String: return "%s %.2f" % [n, low[n]]), " origin %.2f legs %.2f flat %s" % [h.fm.pos.y, h.fm.leg_drop(), h.fm.legs_flat])


func _main() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-42, -60, 0)
	sun.shadow_enabled = true
	sun.light_energy = 1.2
	world.add_child(sun)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_COLOR
	env.environment.background_color = Color(0.55, 0.66, 0.78)
	env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.environment.ambient_light_color = Color(0.75, 0.8, 0.9)
	env.environment.ambient_light_energy = 0.55
	world.add_child(env)
	var floor_mesh := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(400, 400)
	floor_mesh.mesh = plane
	var grass := StandardMaterial3D.new()
	grass.albedo_color = Color(0.36, 0.4, 0.24)
	floor_mesh.material_override = grass
	world.add_child(floor_mesh)
	cam = Camera3D.new()
	world.add_child(cam)
	cam.position = Vector3(-12, 3, -6)
	cam.current = true
	h = Helicopter.new()
	h.def = AircraftDef.by_id(id)
	h.def.doors_open_at_start = []
	world.add_child(h)
	h.set_door_bits(0)
	h.fx.world_parent = world
	await _frames(90)
	var cab := h.damage.zone("cabin")
	if cab == null:
		cab = h.damage.zone("fuselage")
	var c := cab.center
	var half := h.damage.zone("fuselage").size.x * 0.5
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var pilot := h.damage.zone("pilot")
	if "clean" in only:
		await _shot("clean", h.global_transform * (c + Vector3(-half - 2.4, 0.3, 1.2)), h.global_transform * (c + Vector3(-half, 0, 2.0)))
	if _wants("holes"):
		for i in 14:
			_fire(c + Vector3(-half, rng.randf_range(-0.5, 0.5), 1.9 + rng.randf_range(-0.6, 0.9)), Vector3(-50, rng.randf_range(-12, 12), rng.randf_range(-25, 25)), "762x39")
		for i in 4:
			_fire(c + Vector3(-half, rng.randf_range(-0.5, 0.4), 2.0 + rng.randf_range(-0.6, 0.9)), Vector3(-50, rng.randf_range(-12, 12), rng.randf_range(-25, 25)), "127x108")
		_fire(c + Vector3(-half, 0.1, 2.9), Vector3(-50, 0, 10), "23x152")
		await _shot("holes", h.global_transform * (c + Vector3(-half - 2.4, 0.3, 1.2)), h.global_transform * (c + Vector3(-half, 0, 2.0)))
	if _wants("slant"):
		h._reset()
		for i in 12:
			_fire(c + Vector3(-half, rng.randf_range(-0.6, 0.5), 2.0 + rng.randf_range(-0.8, 0.9)), Vector3(-10, rng.randf_range(-6, 6), -50), "762x39" if i % 3 else "127x108")
		await _shot("slant", h.global_transform * (c + Vector3(-half - 2.4, 0.3, 1.2)), h.global_transform * (c + Vector3(-half, 0, 2.0)))
	if _wants("blast"):
		h._reset()
		var boom := h.damage.zone("tail_boom")
		var b := boom.center - Vector3(0, 0, boom.size.z * 0.3) if boom else c
		_fire(b, Vector3(-50, 0, 0), "pg7v")
		_fire(c + Vector3(-half, 0.1, 1.9), Vector3(-50, 10, -10), "pg7v")
		await _shot("blast", h.global_transform * (c + Vector3(-half - 5.5, 0.8, 3.0)), h.global_transform * (c + Vector3(-half, 0.2, 3.5)))
	if pilot and _wants("glass"):
		h._reset()
		for dy in [0.5, 0.75, 0.3]:
			for side in [1.0, -1.0]:
				_fire(Vector3(pilot.center.x * side, pilot.center.y + dy, pilot.center.z), Vector3(10 * side, 15, -150), "762x39")
		_fire(pilot.center + Vector3(0.05, 0.55, 0), Vector3(8, 15, -150), "762x39")
		await _shot("glass", h.global_transform * (pilot.center + Vector3(-1.6, 1.0, -3.6)), h.global_transform * (pilot.center + Vector3(-0.3, 0.4, -0.5)))
		await _shot("inside", h.global_transform * (pilot.center + Vector3(0, 0.62, 0.0)), h.global_transform * (pilot.center + Vector3(-0.15, 0.6, -3)), 70.0)
	if _wants("crash_a"):
		cam.position = Vector3(-14, 3, -14)
		await _fly_into(Vector3(-2, -14, -9), 4, 6)
		var p := h.global_position
		await _shot("crash_a", p + h.global_basis * Vector3(-11, 0, -9) + Vector3(0, 3.0, 0), p + Vector3(0, 1.0, 0), 55.0)
		await _shot("crash_b", p + h.global_basis * Vector3(4.5, 0, -6.5) + Vector3(0, 1.9, 0), p + h.global_basis * Vector3(0, 0.8, -1.5), 60.0)
	if _wants("crash_nose"):
		cam.position = Vector3(-14, 3, -14)
		await _fly_into(Vector3(0, -8, -17), -28, 0, 5.0)
		var p := h.global_position
		await _shot("crash_nose", p + h.global_basis * Vector3(-8, 0, -9) + Vector3(0, 2.6, 0), p + h.global_basis * Vector3(0, 1.0, -1.5), 55.0)
	if _wants("soft"):
		cam.position = Vector3(-14, 3, -14)
		await _fly_into(Vector3(0, -8.5, -3), 0, 0)
		var p := h.global_position
		print("soft: crashed %s, gear %s" % [h.fm.crashed, h.fm.gear_collapsed])
		await _shot("soft", p + h.global_basis * Vector3(-10, 0, -8) + Vector3(0, 2.6, 0), p + h.global_basis * Vector3(0, 1.0, -0.5), 55.0)
	quit()
