extends SceneTree
## The crew in the real game: a call-out, a wounded co-pilot from the cockpit, the co-pilot flying
## after the pilot is killed, MENU > MY CREW, and the crash panel. Writes /tmp/shots/game_*.png.
##   xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/crew_game_shots.gd
var world: Node3D
var heli: Helicopter
var crew: CrewDirector


func _initialize() -> void:
	GameSettings.ensure_loaded()
	var id := OS.get_environment("CREW_AIRCRAFT")
	GameSettings.aircraft_id = id if id != "" else "uh60"
	CrewRoster.save_path = "user://crew_shots.json"
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _save(name: String, frames := 4) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/game_%s.png" % name)
	print("saved ", name, " t=", Time.get_ticks_msec() / 1000)


func _hold(at: Vector3, hdg: float) -> void:
	heli.fm.reset(at, hdg)
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.fm.pos = at


func _hurt(seat: String, share: float) -> void:
	var z := heli.damage.zone(seat)
	heli.damage.damage_zone(z, z.max_hp * share)


func _main() -> void:
	for i in 10:
		await process_frame
	heli = world.find_children("*", "Helicopter", true, false)[0]
	crew = world.find_children("*", "CrewDirector", true, false)[0]
	var rng := 6
	for m: CrewRoster.Member in crew.roster.members.values():
		m.missions = rng
		m.kills = rng * 2
		rng += 7
	crew.roster.lose("gunner_l", "enemy fire")
	crew.roster.recruit("gunner_l").missions = 2
	crew._seat()
	var at := heli.fm.pos + Vector3(0, 60, 0)
	_hold(at, 0.0)
	crew._say(crew.member("gunner_l"), ["vehicle", "clock_9"], "VEHICLE, 9 O'CLOCK, 400 M")
	await _save("call", 8)
	_hurt("copilot", 0.5)
	for i in 25:
		_hold(at, 0.0)
		await process_frame
	await _save("copilot_wounded")
	_hold(at, 0.0)
	_hurt("copilot", -0.4)
	_hurt("pilot", 2.0)
	for i in 40:
		_hold(at, 0.0)
		await process_frame
	await _save("copilot_flies")
	crew.open_panel()
	await _save("panel")
	crew._panel.pressed.emit("close")
	await process_frame
	heli.damage.reset()
	_hold(at, 0.0)
	heli.fm.vel = Vector3(4, -24, -8)
	for i in 400:
		await process_frame
		if heli.fm.crashed:
			break
	await _save("crash", 30)
	quit()
