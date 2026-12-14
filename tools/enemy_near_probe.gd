extends SceneTree
## Lag near enemy helicopters: hovers the player inside Nawabad's scramble ring and lets the
## enemy Mi-8s come for it, printing the frame cost against the distance to the nearest one.
##   godot --headless --fixed-fps 60 --path . --script res://tools/enemy_near_probe.gd [-- seconds=N]

var SECONDS := 120
var world: Node3D
var heli: Helicopter


func _initialize() -> void:
	OS.low_processor_usage_mode_sleep_usec = 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("seconds="):
			SECONDS = int(a.substr(8))
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _main() -> void:
	for i in 5:
		await process_frame
	heli = world.get_node("BlackHawk")
	var at := Vector3(2600, 0, -1500)
	var p := Vector3(at.x, world.ground_height(at) + 60.0, at.z)
	heli.fm.reset(p, 0.0)
	heli.fm.pos = p
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.fm.on_ground = false
	heli.global_transform = Transform3D(heli.fm.basis, p)
	heli._hover_on()
	world.settle_map(p)
	var wing: EnemyAirWing = world.get_node("EnemyAir")
	var frames := 0
	var t0 := Time.get_ticks_usec()
	for i in SECONDS * 60:
		await physics_frame
		heli.fm.pos = p          # hold the hover spot (the probe is about the enemy, not our flying)
		frames += 1
		if frames == 60:
			var ms := (Time.get_ticks_usec() - t0) / 1000.0 / frames
			var near := INF
			var st := ""
			for c in wing.crews:
				if c.heli and is_instance_valid(c.heli):
					var d := c.heli.global_position.distance_to(heli.global_position)
					if d < near:
						near = d
						st = c.state
			var rounds := 0
			for b in world.find_children("*", "Bullets", true, false):
				rounds += (b as Bullets).count()
			print("t %3d s  nearest Mi-8 %5.0f m (%s)  %6.2f ms/frame  rounds %d  player integrity %.2f" % [
				i / 60, near, st, ms, rounds, heli.damage.integrity() if heli.damage and heli.damage.has_method("integrity") else -1.0])
			frames = 0
			t0 = Time.get_ticks_usec()
	quit()
