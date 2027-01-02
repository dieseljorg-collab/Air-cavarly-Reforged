extends SceneTree
## Close looks at ground vehicles in the game's light, without a map, for finding gaps, corners and loose parts. Writes
## <folder>/<kind>_<view>.jpg: all round (front_r, front_l, rear_l, rear_r, side_r, side_l, top, low), then close: r0 .. r2 and l0 .. l2
## along the flanks, t0 .. t2 along the roof, nose, tail, turret_r / turret_l / turret_b, and what RideSpots' places see:
## s_driver, s_driver_l, s_driver_r, s_gunner, s_rider ("s" for these alone).
## xvfb-run -a -s "-screen 0 1280x720x24" godot --rendering-driver opengl3 --path . --resolution 960x600 --script res://tools/vehicles/polish_shots.gd -- <folder> <kind>[,<kind>] [views]
var cam: Camera3D
var out := "/tmp/vp"
var only: Array = []


func _initialize() -> void:
	_go.call_deferred()


func _go() -> void:
	Winter.on = OS.get_environment("SNOW") != ""           # SNOW=1 before the command: whitewashed
	var args := Array(OS.get_cmdline_user_args())
	out = args.pop_front()
	var kinds: PackedStringArray = String(args.pop_front()).split(",")
	only = args
	DirAccess.make_dir_recursive_absolute(out)
	root.get_viewport().msaa_3d = Viewport.MSAA_2X
	var w: Node3D = load("res://scripts/world.gd").new()
	w._environment()
	for c in w.get_children():
		w.remove_child(c)
		if c is WorldEnvironment: (c as WorldEnvironment).environment.fog_enabled = false
		root.add_child(c)
	w.free()
	var floor_ := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(120, 120)
	floor_.mesh = pm
	var gm := StandardMaterial3D.new()
	gm.albedo_color = Winter.LIT if Winter.on else Color(0.30, 0.33, 0.20)
	gm.roughness = 1.0
	floor_.material_override = gm
	root.add_child(floor_)
	cam = Camera3D.new()
	cam.near = 0.05
	cam.far = 200.0
	root.add_child(cam)
	cam.current = true
	for kind in kinds:
		var v := VehicleBrain.new(0, SoldierBrain.FRIENDLY, kind, Vector3.ZERO, 0.0)
		var view := VehicleView.new(v)
		root.add_child(view)
		for i in 3: await process_frame
		await _round(kind, view)
		view.free()
	quit()


func _round(kind: String, view: VehicleView) -> void:
	var b := _box(view)
	var c := b.get_center()
	var L := maxf(b.size.z, 2.4)
	var H := b.size.y
	var W := b.size.x
	var hull := float(VehicleBrain.KINDS[kind]["length"])
	var d := maxf(L, 3.0)
	for e: Array in [["front_r", Vector3(.75, .42, -.95), 34], ["front_l", Vector3(-.75, .30, -.95), 34], ["rear_l", Vector3(-.75, .45, .95), 34], ["rear_r", Vector3(.75, .30, .95), 34],
			["side_r", Vector3(1.5, .12, 0), 36], ["side_l", Vector3(-1.5, .12, 0), 36], ["top", Vector3(0, 1.6, .05), 36], ["low", Vector3(.5, -.08, -.9), 38]]:
		await _shot(kind, e[0], c + (e[1] as Vector3) * d, c, e[2])
	for i in 3:
		var z := (float(i) - 1.0) * hull * 0.33
		await _shot(kind, "r%d" % i, Vector3(W * .5 + 1.9, H * .62, z - .5), Vector3(W * .3, H * .42, z), 58)
		await _shot(kind, "l%d" % i, Vector3(-W * .5 - 1.9, H * .62, z - .5), Vector3(-W * .3, H * .42, z), 58)
		await _shot(kind, "t%d" % i, Vector3(.6, H + 1.7, z + 1.2), Vector3(0, H * .7, z), 58)
	await _shot(kind, "nose", Vector3(.7, H * .75, -hull * .5 - 2.0), Vector3(0, H * .42, -hull * .4), 58)
	await _shot(kind, "tail", Vector3(-.7, H * .75, hull * .5 + 2.0), Vector3(0, H * .42, hull * .4), 58)
	if view.turret:
		var t := view.turret.global_position
		await _shot(kind, "turret_r", t + Vector3(2.4, 1.1, -1.6), t + Vector3(0, .25, -.1), 50)
		await _shot(kind, "turret_l", t + Vector3(-2.4, 1.1, -1.6), t + Vector3(0, .25, -.1), 50)
		await _shot(kind, "turret_b", t + Vector3(-1.0, 1.3, 2.4), t + Vector3(0, .25, 0), 50)
	# the places the player takes, as VehicleRide puts the camera
	cam.near = 0.05
	for p: String in RideSpots.posts(view.v):
		view.open_up(RideSpots.opened(view.v, p))
		var from := RideSpots.driver_eye(view.v)
		if p == "driver":
			for q: Array in [["", 0.0, -8.0], ["_l", 55.0, -20.0], ["_r", -55.0, -20.0], ["_down", 0.0, -40.0]]:
				await _look(kind, "s_driver" + q[0], from, q[1], q[2], 70)
		elif p == "gunner":
			var sighted := view.v.enclosed() or not view.v.cannon().is_empty() or bool(VehicleBrain.KINDS[kind].get("missile_only", false))
			from = view.gun.global_position + ((RideSpots.SCOPES.get(kind, Vector3(0, 0.42, 0)) as Vector3) if sighted else Vector3(0, 0.3, 0.75))
			if RideSpots.SIGHTS.has(kind):
				from = view.gun.global_transform * (RideSpots.SIGHTS[kind] as Vector3)
			cam.near = 0.25 if sighted else 0.05
			await _look(kind, "s_gunner", from, 0, 0, 40 if sighted else 70)
			cam.near = 0.05
		else:
			var spots := RideSpots.places(view.v)
			var cab := RideSpots.cab_seat(view.v)
			if not spots.is_empty():
				var turn := Basis(Vector3.UP, float(spots[0][1]))
				from = (spots[0][0] as Vector3) + Vector3(0, 0.72, 0) + turn * Vector3(0, 0, -0.12)
				await _look(kind, "s_rider", from, rad_to_deg(spots[0][1]), -12, 70)
				await _look(kind, "s_rider_f", from, rad_to_deg(spots[0][1]) + (70.0 if spots[0][0].x > 0 else -70.0) * (1.0 if spots[0][1] < 0 else -1.0), -12, 70)
			elif not cab.is_empty():
				await _look(kind, "s_rider", cab[0], rad_to_deg(cab[1]), -12, 70)


func _box(n: Node3D) -> AABB:
	var b := AABB()
	for m: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if m.visible:
			var a := m.global_transform * m.get_aabb()
			b = a if b.size == Vector3.ZERO else b.merge(a)
	return b


func _wants(nm: String) -> bool:
	return only.is_empty() or nm in only or (nm.begins_with("s_") and "s" in only)


func _shot(kind: String, nm: String, from: Vector3, to: Vector3, fov: float) -> void:
	if not _wants(nm):
		return
	from.y = maxf(from.y, 0.3)
	cam.position = from
	cam.fov = fov
	cam.look_at(to, Vector3.UP if nm != "top" else Vector3.LEFT)
	await _save(kind, nm)


func _look(kind: String, nm: String, from: Vector3, yaw: float, pitch: float, fov: float) -> void:
	if not _wants(nm):
		return
	cam.position = from
	cam.rotation_degrees = Vector3(pitch, yaw, 0)
	cam.fov = fov
	await _save(kind, nm)


func _save(kind: String, nm: String) -> void:
	for i in 3:
		await process_frame
	root.get_viewport().get_texture().get_image().save_jpg("%s/%s_%s.jpg" % [out, kind, nm], 0.9)
