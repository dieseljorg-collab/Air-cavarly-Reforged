class_name TankDirector
extends Node
## FREE FLIGHT: MENU > CREW > DRIVE THE ABRAMS. An M1A1 stands at the base; landed near it, the
## pilot can take it out and fight with it, and GET OUT puts him back in the pilot's seat (the
## tank stays where he left it). Asleep until then. Single player only.
##
## The tank itself is a TankBrain in the MotorPool; this node gives it a crew, turns the player's
## view into gun orders (laser range, superelevation, lead), and flies its shells.

const HOME := Vector3(46, 0, 24)
const REACH := 140.0                 # m: how near it the helicopter must have landed
const SERVICE_REACH := 45.0
const SERVICE_TIME := 4.0
const KO_TIME := 4.0
const MAX_RANGE := 4000.0
const FAR_POINT := 1500.0            # where the gun is laid when there is nothing to range on
const LASER_EVERY := 0.1

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var layer: CanvasLayer
var heli_cam: Camera3D
var audio: GameAudio
var ground: Callable

var tank: TankBrain
var cam: TankCamera
var ui: TankControls
var shells: TankShells
var guns: Bullets
var active := false
var coax_held := false
var aim_point := Vector3.INF
var range_m := 0.0
var _aim_vehicle: VehicleBrain
var _laser: GunnerSight
var _laser_t := 0.0
var _crew: Array[SoldierBrain] = []
var _hidden_tops := {}
var _hidden_ui: Array[CanvasItem] = []
var _ko_t := -1.0
var _service_t := 0.0
var _tracer := 0
var _loading := false
var _engine: AudioStreamPlayer3D
var _rng := RandomNumberGenerator.new()


## The tank is only offered once its model is in the game.
static func available() -> bool:
	return VehicleView.model_scene("m1a1") != null


func setup(h: Helicopter, b: Battlefield, c: TouchControls, p_layer: CanvasLayer, p_cam: Camera3D, p_audio: GameAudio) -> void:
	heli = h
	battle = b
	controls = c
	layer = p_layer
	heli_cam = p_cam
	audio = p_audio
	ground = heli.fm.ground_height
	_laser = GunnerSight.new()
	_laser.ground_height = ground
	_laser.ray = battle.sight_ray
	add_child(_laser)
	shells = TankShells.new()
	shells.battle = battle
	shells.ground_height = ground
	add_child(shells)
	guns = Bullets.new()
	guns.ground_height = ground
	guns.hit_test = _gun_round
	guns.impact = battle.round_impact
	add_child(guns)
	_park()
	controls.action.connect(func(id: String) -> void:
		if id == "tank" and not active:
			var why := resume()
			if why != "":
				controls.show_message(why, 2.5))


## A fresh tank at the base.
func _park() -> void:
	var at := HOME
	at.y = battle.ground_y(at)
	tank = TankBrain.new(battle.motor_pool.vehicles.size(), SoldierBrain.FRIENDLY, at, 0.0)
	tank.water_level = Terrain.WATER_LEVEL
	tank.crush = _crush
	battle.motor_pool._add(tank)
	shells.tank = tank
	_crew.clear()


func view() -> TankView:
	return battle.motor_pool.views[tank.id]


## Take the tank. Returns why not ("" when it worked).
func resume() -> String:
	if active or heli.fm.crashed:
		return ""
	if not heli.is_landed():
		return "LAND FIRST"
	if tank.destroyed:
		if heli.global_position.distance_to(HOME) > REACH:
			return "THE NEXT ABRAMS IS AT THE BASE"
		_park()
	if heli.global_position.distance_to(tank.pos) > REACH:
		return "LAND NEARER THE ABRAMS (%d m)" % int(heli.global_position.distance_to(tank.pos))
	active = true
	_ko_t = -1.0
	_seat_crew()
	_take_view()
	battle._say("YOU HAVE THE ABRAMS. DRAG TO AIM, STICK TO DRIVE", 4.0)
	return ""


func _seat_crew() -> void:
	if _crew.is_empty():
		for i in tank.seats.size():
			var c := TankBrain.Crew.new(battle.soldiers.size(), SoldierBrain.FRIENDLY, tank.pos)
			c.callsign = "Abrams %d" % (i + 1)
			battle.group_of[c.id] = "tank"
			battle.squad_of[c.id] = -98          # nobody's squad
			battle._add(c)
			_crew.append(c)
	for i in _crew.size():
		var c := _crew[i]
		c.vehicle = tank
		c.vehicle_seat = i
		tank.seats[i] = c
		c.enter_vehicle()
		c.pos = tank.seat_point(i)


## Nobody in the tank: the men wait inside it, out of the enemy's sights.
func _stand_down() -> void:
	tank.seats.fill(null)
	tank.throttle = 0.0
	tank.steer = 0.0
	for c in _crew:
		c.health = 100.0
		c.vehicle = tank
		c.state = SoldierBrain.State.IN_VEHICLE
		c.vehicle_seat = VehicleBrain.DRIVER
		(battle.nodes[c.id] as Node3D).visible = false


func _take_view() -> void:
	controls.on_foot = true
	controls.menu_open = false
	controls.collective = 0.0
	_hidden_tops.clear()
	for b in TouchControls.TOP_BUTTONS:
		_hidden_tops[b[0]] = controls.hidden_buttons.has(b[0])
		controls.hidden_buttons[b[0]] = true
	cam = TankCamera.new()
	cam.director = self
	cam.controls = controls
	cam.yaw = tank.heading + tank.turret
	cam.fov = TankCamera.OUTSIDE_FOV
	cam.far = heli_cam.far
	add_child(cam)
	cam.step(0.0)
	heli_cam.set_process(false)
	cam.current = true
	ui = TankControls.new()
	ui.director = self
	layer.add_child(ui)
	for n in layer.get_children():
		if (n is DamageHud or n is GunControls or n is AtgmSight or n is SightControls) and n.visible:
			(n as CanvasItem).visible = false
			n.set_process_input(false)
			n.set_process(false)
			_hidden_ui.append(n)
	if battle._label:
		battle._label.visible = false
	if audio and _engine == null:
		_engine = audio._3d("Aircraft", 9.0)
		_engine.stream = audio._looped("gazelle_turbine_loop")
		add_child(_engine)
	if _engine:
		_engine.play()


## GET OUT: the pilot's seat again; the tank stays here.
func get_out() -> void:
	if active and absf(tank.speed) > 2.0:
		battle._say("STOP FIRST", 1.5)
		return
	release()


func release() -> void:
	if not active:
		return
	active = false
	coax_held = false
	view().set_inside(TankView.Inside.NONE)
	_stand_down()
	controls.on_foot = false
	for b in TouchControls.TOP_BUTTONS:
		if not _hidden_tops.get(b[0], false):
			controls.hidden_buttons.erase(b[0])
	ui.queue_free()
	ui = null
	cam.current = false
	cam.queue_free()
	cam = null
	heli_cam.set_process(true)
	heli_cam.current = true
	for n in _hidden_ui:
		if is_instance_valid(n):
			n.visible = true
			n.set_process_input(true)
			n.set_process(true)
	_hidden_ui.clear()
	if battle._label:
		battle._label.visible = true
	if _engine:
		_engine.stop()
	controls.show_message("BACK IN THE PILOT'S SEAT", 2.5)


func _physics_process(dt: float) -> void:
	if not get_tree().paused:
		step(dt)


func _process(dt: float) -> void:
	if active:
		cam.step(dt)
		if _engine:
			_engine.global_position = tank.pos + Vector3.UP
			_engine.pitch_scale = 0.62 + 0.3 * clampf(absf(tank.speed) / 18.0 + absf(tank.throttle) * 0.3, 0.0, 1.0)


func step(dt: float) -> void:
	shells.step(dt)
	if not active:
		return
	if tank.destroyed:
		if _ko_t < 0.0:
			cam.take_seat(0)
			_ko_t = 0.0
			coax_held = false
			_stand_down()
			battle._say("TANK KNOCKED OUT", KO_TIME)
		_ko_t += dt
		if _ko_t > KO_TIME:
			release()
		return
	_aim(dt)
	if audio and _loading and tank.loaded != "":
		audio.play_at("bh_door_close", tank.gun_xf().origin, -5.0, 1.25)      # the breech slams shut
	_loading = tank.load_left > 0.0
	if coax_held and tank.fire_coax():
		_tracer += 1
		var at := tank.gun_xf() * TankBrain.COAX
		# the coax has its own ballistics: its own line to the same spot, with a little spread
		var to := aim_point if aim_point != Vector3.INF else at + tank.bore() * FAR_POINT
		var dir := Ballistics.aim_dir(at, to, "762x51") if tank.lay_error() < 0.03 else tank.bore()
		dir = (dir + Vector3(_rng.randfn(0, 0.0012), _rng.randfn(0, 0.0012), _rng.randfn(0, 0.0012))).normalized()
		guns.fire(at, dir, tank.forward() * tank.speed, _tracer % 5 == 0, "762x51")
		if audio:
			audio.play_at("m60_shot_%d" % (_tracer % 2), at, -4.0)
		if _tracer % 10 == 0:
			_give_away()
	_service(dt)


## Lay the gun on what the middle of the view is on: laser range, then the round's drop and the
## target's movement while it flies.
func _aim(dt: float) -> void:
	_laser_t -= dt
	if _laser_t <= 0.0 and cam.laying():
		_laser_t = LASER_EVERY
		var dir := cam.line()
		var from := cam.global_position + dir * (TankCamera.BACK if cam.seat == 0 and not cam.sight else 3.0)
		battle.motor_pool.firing = tank
		var hit := _laser.cast(from, dir, MAX_RANGE)
		battle.motor_pool.firing = null
		aim_point = hit[0]
		_aim_vehicle = hit[2] as VehicleBrain
		range_m = tank.gun_xf().origin.distance_to(aim_point) if aim_point != Vector3.INF else 0.0
	if not cam.laying():
		range_m = 0.0
		return
	var at := tank.gun_xf() * TankBrain.MUZZLE
	var id: String = TankBrain.ROUND[tank.loaded if tank.loaded != "" else tank.wanted]
	var to := aim_point if aim_point != Vector3.INF else cam.global_position + cam.line() * FAR_POINT
	var carrier := tank.forward() * tank.speed
	if _aim_vehicle:
		carrier -= _aim_vehicle.forward() * _aim_vehicle.speed      # lead: as if the target stood still
	var lay := Ballistics.aim_dir(at, to, id, carrier) if at.distance_to(to) > 12.0 else cam.line()
	tank.aim_yaw = atan2(-lay.x, -lay.z)
	tank.aim_pitch = asin(clampf(lay.y, -1.0, 1.0))


## Where the gun would hit now, near enough for the circle on the screen.
func bore_point() -> Vector3:
	var g := tank.gun_xf()
	var d := range_m if range_m > 0.0 else FAR_POINT
	var id: String = TankBrain.ROUND[tank.loaded if tank.loaded != "" else tank.wanted]
	return g * TankBrain.MUZZLE + tank.bore() * d + Vector3.DOWN * Ballistics.drop_at(d, Ballistics.velocity(id), Ballistics.drag(id))


func fire_main() -> void:
	if not active or tank.destroyed:
		return
	var id := tank.fire_main()
	if id == "":
		return
	var at := tank.gun_xf() * TankBrain.MUZZLE
	shells.fire(at, tank.bore(), tank.forward() * tank.speed, id)
	view().muzzle_blast(at, tank.bore())
	cam.jolt()
	if audio:
		audio.play_at("explosion_%d" % (_rng.randi() % 2), at, 4.0, 1.5)
	var hp := get_node_or_null("../Haptics") as Haptics
	if hp:
		hp.pulse(120, 1.0)
	_give_away()


## The enemy hears and sees the gun: those in reach know where the tank is.
func _give_away() -> void:
	var g := tank.gunner()
	if g:
		battle.report_contact(SoldierBrain.ENEMY, g)


## A coax round's step: anything but this tank.
func _gun_round(a: Vector3, b: Vector3) -> bool:
	battle.motor_pool.firing = tank
	var hit := battle.bullet_step(a, b, tank.pos)
	battle.motor_pool.firing = null
	return hit


var _crush_t := 0
## The hull against a wall: mud brick gives way.
func _crush(at: Vector3, _along: Vector3) -> void:
	var now := Time.get_ticks_msec()
	if battle.destructibles and now - _crush_t > 300:
		_crush_t = now
		battle.destructibles.blast(at + Vector3.UP, 4.5, 240.0)


## Stopped at its place in the base: repaired and rearmed.
func _service(dt: float) -> void:
	var needs := tank.health < float(tank.stat("health")) or not tank.rearmed()
	if not needs or absf(tank.speed) > 0.3 or Vector2(tank.pos.x - HOME.x, tank.pos.z - HOME.z).length() > SERVICE_REACH:
		_service_t = 0.0
		return
	_service_t += dt
	if _service_t > SERVICE_TIME:
		_service_t = 0.0
		tank.health = float(tank.stat("health"))
		tank.rearm()
		battle._say("ABRAMS REPAIRED AND REARMED", 2.5)


## The nearest position still in enemy hands: name, distance, which way.
func objective_line() -> String:
	var best := -1
	var near := INF
	for i in battle.site_count():
		if battle.site_open(i):
			var d := battle.site_position(i).distance_to(tank.pos)
			if d < near:
				near = d
				best = i
	if best < 0:
		return ""
	var to := battle.site_position(best) - tank.pos
	var names := ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
	var k := posmod(roundi(atan2(to.x, -to.z) / (PI / 4.0)), 8)
	return "%s  %.1f km %s" % [battle.site_name(best).to_upper(), near / 1000.0, names[k]]
