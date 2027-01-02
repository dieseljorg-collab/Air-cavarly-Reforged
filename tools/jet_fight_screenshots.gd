extends SceneTree
## Pictures of a jet in a fight: gunsight on an aircraft, missile lock, a hard turn with its vapour, the g on the pilot.
## xvfb-run -a -s "-screen 0 1600x720x24" godot --rendering-driver opengl3 --path . --resolution 1600x720 --fixed-fps 60
## --script res://tools/jet_fight_screenshots.gd -- <folder> [f16|f15|...]

const HOLD := 40.0
var out := "/tmp/fight"
var w: Node3D
var heli: Helicopter
var fm: PlaneFlightModel


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var args := OS.get_cmdline_user_args()
	out = args[0]
	DirAccess.make_dir_recursive_absolute(out)
	Engine.max_physics_steps_per_frame = 30
	GameSettings.ensure_loaded()
	GameSettings.file = "user://fight_shots.cfg"
	GameSettings.with_enemies = false
	GameSettings.practice = []
	GameSettings.aircraft_id = args[1] if args.size() > 1 else "f16"
	GameSettings.wingmen = 0
	w = (load("res://scenes/main.tscn") as PackedScene).instantiate()
	root.add_child(w)
	current_scene = w
	_draw(false)
	await _steps(8)
	heli = w.get_node("BlackHawk")
	fm = heli.wings()
	fm.turbulence = 0.0
	fm.engine_on = true
	fm.rpm = 1.0
	var full: FullPit = w.get_node_or_null("FullPit")
	if full and full.sys: full.sys.quick_start(1.0)
	_tilt(0.0, 0.0)
	await _steps(20)
	heli.controls.recentre()
	var strike: AirStrike = w.get_node("AirStrike")
	strike.launch("su25", 1, 6000.0)
	await _steps(30)
	var foe: Helicopter = strike.live()[-1]
	while heli.weapons.current() != "gun":
		_press("weapon")
	_view(1)
	await _behind(foe, 650.0, 20, true)
	await _shot("gun")
	_press("weapon")
	await _behind(foe, 1800.0, 200, false)
	await _shot("missile")
	_view(0)
	await _turn(150)
	await _shot("turn")
	_view(1)
	await _turn(700)
	await _shot("g")
	quit()


## Points the jet at `foe` from `far` m behind it, at its lead with the gun.
func _behind(foe: Helicopter, far: float, steps: int, lead: bool) -> void:
	var from := foe.fm.pos - foe.fm.vel.normalized().rotated(Vector3.UP, 0.5) * far + Vector3(0, 30, 0)
	_start(from, foe.fm.pos, 220.0)
	for i in steps:
		var d := (foe.fm.pos + (foe.fm.vel * far / 1000.0 if lead else Vector3.ZERO) - fm.pos).normalized()
		fm.basis = Basis.looking_at(d, Vector3.UP)
		fm.vel = d * 220.0
		fm.ang_vel = Vector3.ZERO
		await physics_frame


## Over to the right and back: ASSIST ON's hardest turn.
func _turn(steps: int) -> void:
	heli.controls.assist_mode = "on"
	_tilt(0.0, 0.0)
	_start(Vector3(fm.pos.x, 1200.0, fm.pos.z), fm.pos + Vector3(0, 0, -900), 290.0)
	heli.controls.collective = 1.0
	await _steps(20)
	_tilt(27.0, 27.0)
	await _steps(steps)
	print("g %.1f kt %.0f bank %.0f oxygen %.2f" % [fm.load_g, fm.airspeed_kt(), fm.bank_deg(), heli.pilot_g.oxygen])


func _start(at: Vector3, to: Vector3, speed: float) -> void:
	var d := to - at
	fm.start_flying(at, rad_to_deg(atan2(d.x, -d.z)), speed)
	fm.gear = 0.0
	heli.gear_target = 1.0
	heli.controls.collective = 0.8


func _tilt(right: float, back: float) -> void:
	var a := deg_to_rad(HOLD - back)
	var r := deg_to_rad(right)
	Input.set_gravity(Vector3(sin(r), -cos(r) * cos(a), -cos(r) * sin(a)) * 9.8)


func _press(button: String) -> void:
	var c := heli.controls
	c._touch_down(5, c.weapon_center(button))
	c._touch_up(5)


func _view(mode: int) -> void:
	var cam: Node = heli.get_viewport().get_camera_3d()
	for i in 4:
		if cam.mode == mode: return
		cam.cycle_view()


func _steps(n: int) -> void:
	for i in n: await physics_frame


func _draw(on: bool) -> void:
	RenderingServer.render_loop_enabled = on


func _shot(name_: String) -> void:
	_draw(true)
	for i in (40 if name_ == "turn" else 4): await process_frame
	await RenderingServer.frame_post_draw
	root.get_texture().get_image().save_png(out.path_join(name_ + ".png"))
	print("shot ", name_)
	_draw(false)
