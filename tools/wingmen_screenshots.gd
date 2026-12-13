extends SceneTree
## Screenshots of the AI wingmen (writes /tmp/shots/wingmen_*.png): the formation in flight with
## the WINGMEN order in the menu, a gunship's rocket run, and the UH-60 putting its squad down.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --script res://tools/wingmen_screenshots.gd

const DT := 1.0 / 30.0

var world: Node3D
var heli: Helicopter
var battle: Battlefield
var wing: Wingmen


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute("/tmp/shots")
	_main.call_deferred()


func _shot(name: String, frames := 10) -> void:
	for i in frames:
		await process_frame
	root.get_viewport().get_texture().get_image().save_png("/tmp/shots/wingmen_%s.png" % name)
	print("saved ", name)


## Everything moves on by `seconds` (the player's aircraft at `vel`, level over the ground).
func _sim(seconds: float, vel := Vector3.ZERO) -> void:
	var t := 0.0
	while t < seconds:
		if vel.length() > 0.1:
			heli.fm.pos += vel * DT
			var gy: float = world.ground_height(heli.fm.pos)
			heli.fm.pos.y = move_toward(heli.fm.pos.y, gy + 70.0, 8.0 * DT)
			heli.fm.basis = Basis(Vector3.UP, atan2(-vel.x, -vel.z))
		heli.fm.vel = vel
		heli.global_transform = Transform3D(heli.fm.basis, heli.fm.pos)
		battle._physics_process(DT)
		wing.step(DT)
		(world.get_node("Bullets") as Bullets)._physics_process(DT)
		for w: Wingmen.Wingman in wing.wingmen:
			w.heli._physics_process(DT)
			w.heli._process(DT)
			w.heli.rockets._physics_process(DT)
		t += DT


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 3
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	wing = world.get_node("Wingmen")
	for n in [heli, battle, world.get_node("AirDefense"), world.get_node("CSAR"), wing, world.get_node("Bullets")]:
		n.set_physics_process(false)
	var controls: TouchControls = heli.controls

	# 1. formation: flying out over the valley, everyone in their slots
	heli.fm.engine_on = true
	heli.fm.rpm = 1.0
	heli.fm.on_ground = false
	heli.fm.pos = Vector3(-200, 70, 300)
	for w: Wingmen.Wingman in wing.wingmen:
		w.pilot.reset(wing._slot_point(w), 0.0)
		w.pilot.on_ground = false
		w.pilot.engine_on = true
		w.pilot.rpm = 1.0
		wing._set_state(w, "form")
	wing.engage_radius = 0.0
	_sim(25.0, Vector3(-36, 0, -20))
	world.settle_map(heli.fm.pos)
	_sim(4.0, Vector3(-36, 0, -20))
	var cam: HeliCamera = null
	for c in world.get_children():
		if c is HeliCamera:
			cam = c
	controls.menu_open = true
	await _shot("menu", 60)
	controls.menu_open = false
	# the formation from behind and above
	var shot_cam := Camera3D.new()
	world.add_child(shot_cam)
	shot_cam.fov = 50.0
	shot_cam.far = 8000.0
	var yb := Basis(Vector3.UP, wing._player_yaw())
	shot_cam.global_position = heli.fm.pos + yb * Vector3(25, 22, 175)
	shot_cam.look_at(heli.fm.pos + yb * Vector3(15, 0, 35), Vector3.UP)
	shot_cam.make_current()
	await _shot("formation", 20)

	# 2. a rocket run: VIPER 2 dives on insurgents ahead of us
	wing.engage_radius = Wingmen.ENGAGE_NEAR_PLAYER
	# low open ground east of the base (a valley floor, not a snowy ridge)
	var spot := Vector3(2300, 0, 1300)
	var best := INF
	for i in 400:
		var q := Vector3(1600 + (i % 20) * 60, 0, 600 + (i / 20) * 60)
		var h: float = world.ground_height(q)
		if h < best:
			best = h
			spot = q
	spot.y = best
	var hunters := battle.spawn_hunters(spot, ["rifleman", "machine_gunner", "rifleman", "rpg"], spot + Vector3(0, 0, -20), "Shot")
	for e in hunters:
		e.pos = spot + Vector3(randf_range(-8, 8), 0, randf_range(-8, 8))
		e.pos.y = world.ground_height(e.pos)
	heli.fm.pos = spot + Vector3(0, 0, 900)
	heli.fm.pos.y = world.ground_height(heli.fm.pos) + 90.0
	heli.fm.basis = Basis.IDENTITY
	var viper: Wingmen.Wingman = wing.wingmen[0]
	for w: Wingmen.Wingman in wing.wingmen:
		w.pilot.reset(heli.fm.pos + Vector3(40 * (w.index + 1), 0, 40), 0.0)
		w.pilot.on_ground = false
		w.pilot.engine_on = true
		w.pilot.rpm = 1.0
		wing._set_state(w, "form")
	world.settle_map(spot)
	var left0 := viper.heli.rockets.left
	var t := 0.0
	while t < 60.0 and viper.heli.rockets.left > left0 - 4:
		_sim(0.1)
		t += 0.1
	_sim(0.35)
	var vp := viper.pilot.pos
	var back := viper.pilot.basis() * Vector3(10, 4, 24)
	shot_cam.global_position = vp + back
	shot_cam.look_at(spot.lerp(vp, 0.6), Vector3.UP)
	await _shot("rocket_run", 20)

	# 3. HAWK 3 puts its squad down short of the enemy position
	for e in hunters:
		e.health = 0.0
		e._die()
	heli.fm.pos = Vector3(300, 0, 200)
	heli.fm.pos.y = world.ground_height(heli.fm.pos) + 100.0
	wing.set_order("attack")
	var hawk: Wingmen.Wingman = wing.wingmen[1]
	hawk.pilot.reset(Vector3(350, 0, 150), 0.0)
	hawk.pilot.pos.y = world.ground_height(hawk.pilot.pos) + 60.0
	hawk.pilot.on_ground = false
	hawk.pilot.engine_on = true
	hawk.pilot.rpm = 1.0
	wing._set_state(hawk, "decide")
	t = 0.0
	var last := ""
	while t < 200.0 and not (hawk.state == "unload" and hawk.state_t > 2.0):
		if hawk.state != last:
			last = hawk.state
			print("  hawk %s at %.0f s, aboard %d" % [last, t, battle.aboard(hawk.squad)])
		_sim(0.2)
		t += 0.2
	world.settle_map(hawk.pilot.pos)
	var hp := hawk.pilot.pos
	var side := hawk.pilot.basis() * Vector3(-26, 6, 14)
	shot_cam.global_position = hp + side
	shot_cam.look_at(hp + Vector3(0, 1.5, 0), Vector3.UP)
	shot_cam.make_current()
	await _shot("lz_drop", 30)
	quit()
