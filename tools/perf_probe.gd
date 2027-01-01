extends SceneTree
## Performance probe: loads the real game world, puts the aircraft in a few busy situations and
## prints CPU time per frame (scripts + physics), draw calls, objects and triangles, and how much
## each big system costs (measured by pausing it for a while and seeing what the frame saves).
##
## CPU only (no renderer; --fixed-fps 60 makes every frame one 60 Hz step, so "wall" is the
## main thread's real cost per frame):
##   godot --headless --fixed-fps 60 --path . --script res://tools/perf_probe.gd
## With the renderer (draw calls, triangles; GL on llvmpipe, so GPU times mean nothing):
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . \
##       --resolution 1600x720 --script res://tools/perf_probe.gd
## User args after "--": scenario names (pad, battle, bimbach), "nobreakdown", "draws" (no CPU
## breakdown), "profile" (see profile_server.gd), "frames=N", "warm=N", "quality=low|medium|high",
## "battery=on" (30 Hz simulation; run with --fixed-fps 30 so a frame is one step).

var FRAMES := 240
var WARM := 300

var world: Node3D
var heli: Helicopter
var only: Array = []
var breakdown := true
var profile := false
var cpu_breakdown := true


func _initialize() -> void:
	GameSettings.ensure_loaded()
	FramePace.hold = true
	FramePace.level = 0          # a saved step-down would halve the simulation and hide the shadows
	OS.low_processor_usage_mode_sleep_usec = 0   # headless sleeps 6.9 ms a frame otherwise
	for a in OS.get_cmdline_user_args():
		if a == "profile":
			profile = true
			breakdown = false
		elif a == "draws":
			cpu_breakdown = false
		elif a == "nobreakdown":
			breakdown = false
		elif a.begins_with("frames="):
			FRAMES = int(a.substr(7))
		elif a.begins_with("warm="):
			WARM = int(a.substr(5))
		elif a.begins_with("battery="):
			# battery=on: the 30 Hz simulation of SETTINGS > BATTERY SAVER (pair with --fixed-fps 30)
			GameSettings.ensure_loaded()
			GameSettings.battery_id = a.substr(8)
			Engine.physics_ticks_per_second = BatterySaver.target_ticks(true)
		elif a.begins_with("pace="):
			FramePace.level = int(a.substr(5))
		elif a.begins_with("aircraft="):
			GameSettings.aircraft_id = a.substr(9)
		elif a.begins_with("quality="):
			GameSettings.ensure_loaded()
			GameSettings.graphics_id = a.substr(8)
		else:
			only.append(a)
	var t0 := Time.get_ticks_msec()
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	print("world _ready: %d ms" % (Time.get_ticks_msec() - t0))
	_main.call_deferred()


func _main() -> void:
	for i in 5:
		await process_frame
	heli = world.get_node("BlackHawk")
	var scenarios := [
		["pad", Vector3(0, 0, 0), false],
		["battle", Vector3(-1187, 70, -310), true],        # hovering 420 m south of Haimbach, its fighters awake
		["bimbach", Vector3(-4400, 120, -3500), true],  # inside the scramble ring of the enemy heliport
	]
	for s in scenarios:
		if only.is_empty() or s[0] in only:
			await _scenario(s[0], s[1], s[2])
	quit()


func _place(at: Vector3, airborne: bool) -> void:
	var fm := heli.fm
	if not airborne:
		return
	var g: float = world.ground_height(at)
	var p := Vector3(at.x, g + at.y, at.z)
	fm.reset(p, 0.0)
	fm.pos = p
	fm.engine_on = true
	fm.rpm = 1.0
	fm.on_ground = false
	heli.global_transform = Transform3D(fm.basis, p)
	heli._hover_on()


func _scenario(name: String, at: Vector3, airborne: bool) -> void:
	_place(at, airborne)
	var t0 := Time.get_ticks_msec()
	world.settle_map(heli.global_position)
	print("\n== %s: map settled in %d ms" % [name, Time.get_ticks_msec() - t0])
	# let the battle wake, wingmen catch up, enemy aircraft scramble
	for i in WARM:
		await physics_frame
	if profile:
		EngineDebugger.profiler_enable("servers", true, [400, false])
	var base := await _measure(FRAMES)
	if profile:
		EngineDebugger.profiler_enable("servers", false)
		for i in 3:
			await process_frame
	_print("all on", base)
	_census()
	if not breakdown:
		return
	var systems := ["Battlefield", "Wingmen", "EnemyAir", "BlackHawk", "Bullets", "GameAudio", "MapStreamer",
		"Weather", "AirDefense", "RadioCalls", "CSAR", "Mission", "Vegetation", "Terrain", "Settlements"]
	for s in systems if cpu_breakdown else []:
		var n := world.get_node_or_null(s)
		if n == null:
			continue
		n.process_mode = Node.PROCESS_MODE_DISABLED
		var m := await _measure(120)
		n.process_mode = Node.PROCESS_MODE_INHERIT
		print("  %-12s cpu %5.2f ms/frame" % [s, base["cpu"] - m["cpu"]])
	# rendering: hide groups and count what they cost in draw calls
	for s in ["Settlements", "Vegetation", "Terrain", "BlackHawk", "Battlefield", "Wingmen", "EnemyAir"]:
		var n := world.get_node_or_null(s) as Node3D
		if n == null:
			continue
		n.visible = false
		var m := await _measure(4)
		n.visible = true
		print("  %-12s draws %5d  tris %8d" % [s, base["draws"] - m["draws"], base["prims"] - m["prims"]])
	var helis := world.find_children("*", "Helicopter", true, false)
	for h in helis:
		h.visible = false
	var mh := await _measure(4)
	for h in helis:
		h.visible = true
	print("  %-12s draws %5d  tris %8d  (%d aircraft)" % ["all aircraft", base["draws"] - mh["draws"], base["prims"] - mh["prims"], helis.size()])
	var cam := world.get_viewport().get_camera_3d()
	for h: Helicopter in helis:
		print("    %-14s %s %4.0f m from the camera" % [h.name, h.def.id, cam.global_position.distance_to(h.global_position)])


func _measure(frames: int) -> Dictionary:
	var cpu := 0.0
	var worst := 0.0
	var phys := 0.0
	var draws := 0.0
	var objs := 0.0
	var prims := 0.0
	var t_start := Time.get_ticks_usec()
	for i in frames:
		await process_frame
		var p := Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0
		var ph := Performance.get_monitor(Performance.TIME_PHYSICS_PROCESS) * 1000.0
		cpu += p + ph
		phys += ph
		worst = maxf(worst, p + ph)
		draws += Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
		objs += Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME)
		prims += Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME)
	var wall := (Time.get_ticks_usec() - t_start) / 1000.0 / frames
	return {"wall": wall, "cpu": cpu / frames, "phys": phys / frames, "worst": worst, "draws": draws / frames,
		"objs": objs / frames, "prims": prims / frames}


func _print(label: String, m: Dictionary) -> void:
	print("  %s: wall %.2f ms/frame, cpu %.2f ms/frame (physics %.2f, worst %.2f), %d draw calls, %d objects, %d triangles, %d nodes" % [
		label, m["wall"], m["cpu"], m["phys"], m["worst"], int(m["draws"]), int(m["objs"]), int(m["prims"]),
		int(Performance.get_monitor(Performance.OBJECT_NODE_COUNT))])


func _census() -> void:
	var b: Battlefield = world.get_node("Battlefield")
	var alive := 0
	for s in b.soldiers:
		if s.alive:
			alive += 1
	var wing := world.get_node_or_null("EnemyAir")
	var wm := world.get_node_or_null("Wingmen")
	print("  soldiers %d (alive %d), enemy aircraft %d, wingmen %d, meshes %d, lights %d, particles %d" % [
		b.soldiers.size(), alive, wing.crews.size() if wing else 0, wm.get_child_count() if wm else 0,
		_count(world, "MeshInstance3D"), _count(world, "Light3D"), _count(world, "GPUParticles3D") + _count(world, "CPUParticles3D")])


func _count(n: Node, cls: String) -> int:
	var c := 1 if n.is_class(cls) else 0
	for k in n.get_children():
		c += _count(k, cls)
	return c
