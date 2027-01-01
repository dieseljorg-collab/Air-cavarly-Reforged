extends SceneTree
## FREE FLIGHT: DRIVE THE ABRAMS, in the real world scene (a box stands in without the model):
## godot --headless --path . --script res://tests/tank_drive_test.gd
## Taking the tank at the base, the touch buttons, driving out, SABOT and HEAT on real vehicles,
## the coax, repair, getting out, and being knocked out.

const DT := 1.0 / 30.0

var fails := 0
var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var td: TankDirector


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _run(seconds: float, until := Callable()) -> void:
	var t := 0.0
	while t < seconds and not (until.is_valid() and until.call()):
		heli._physics_process(DT)
		battle._physics_process(DT)
		battle.motor_pool._process(DT)
		td.step(DT)
		td._process(DT)
		td.guns.step(DT)
		t += DT


## Put the middle of the view on a point.
func _look(at: Vector3) -> void:
	for k in 3:
		var d := (at - td.cam.global_position).normalized()
		td.cam.yaw = atan2(-d.x, -d.z)
		td.cam.pitch = asin(d.y)
		td.cam.step(0.0)


func _enemy(kind: String, at: Vector3) -> VehicleBrain:
	at.y = battle.ground_y(at)
	var v := VehicleBrain.new(battle.motor_pool.vehicles.size(), SoldierBrain.ENEMY, kind, at, PI)
	battle.motor_pool._add(v)
	return v


func _touch(p: Vector2, down: bool, index := 0) -> void:
	var e := InputEventScreenTouch.new()
	e.index = index
	e.position = p
	e.pressed = down
	td.ui._input(e)


## Lay on `v`, wait for the gun and a loaded round, fire, and wait for the shell.
func _shoot(v: VehicleBrain) -> void:
	_run(15.0, func() -> bool:
		_look(v.pos + Vector3(0, 1.2, 0))
		return td.tank.loaded == td.tank.wanted and td.tank.lay_error() < 0.001 and td._aim_vehicle == v)
	td.fire_main()
	_run(3.0, func() -> bool: return td.shells.shells.is_empty())


func _main() -> void:
	MissionDirector.selected = ""
	CampaignDirector.on = false
	MarineDirector.on = false
	GameSettings.ensure_loaded()
	GameSettings.wingmen = 0
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	heli = world.get_node("BlackHawk")
	battle = world.get_node("Battlefield")
	controls = heli.controls
	td = world.get_node_or_null("Tank")
	_check("offered only with a model", (td != null) == TankDirector.available())
	if td == null:
		td = TankDirector.new()
		td.name = "Tank"
		world.add_child(td)
		td.setup(heli, battle, controls, controls.get_parent(), root.get_camera_3d(), world.get_node("GameAudio"))
	var heli_cam := td.heli_cam
	for n in world.get_children():
		n.set_process(false)
		n.set_physics_process(false)
	td.guns.set_physics_process(false)
	_run(0.5)
	_check("the tank stands clear of walls", CombatMath.push_out(td.tank.pos, battle.all_obstacles, 3.0).distance_to(td.tank.pos) < 0.01)
	var clear := true
	for v in battle.motor_pool.vehicles:
		clear = clear and (v == td.tank or v.pos.distance_to(td.tank.pos) > 7.0)
	_check("and of the trucks", clear and td.tank.pos.distance_to(heli.global_position) > 18.0)

	# --- taking it ---------------------------------------------------------------------------
	heli.fm.on_ground = false
	_check("refused in the air", td.resume() != "" and not td.active)
	heli.fm.on_ground = true
	controls.action.emit("tank")
	_check("on the ground the player has the tank", td.active and controls.on_foot and td.cam.current and td.tank.crewed())
	_check("the enemy can aim at it", td.tank.gunner() in battle.motor_pool.gunners_against(SoldierBrain.ENEMY))
	_check("the trucks don't count it as theirs", not td.tank in battle.motor_pool._friendly_trucks())
	td.ui.size = Vector2(1600, 720)

	# --- driving by touch -----------------------------------------------------------------------
	var from := td.tank.pos
	_touch(td.ui._stick_center() + Vector2(0, -td.ui._stick_radius()), true)
	td.ui._process(DT)
	td.ui.size = Vector2(1600, 720)
	_check("stick up is full throttle", td.tank.throttle > 0.95 and td.tank.steer == 0.0)
	_run(4.0)
	_check("it drives off (%.0f m)" % td.tank.pos.distance_to(from), td.tank.pos.distance_to(from) > 10.0)
	td.get_out()
	_check("no getting out while it rolls", td.active)
	_touch(Vector2.ZERO, false)
	td.ui._process(DT)
	_run(6.0)
	_check("let go: it stops", absf(td.tank.speed) < 0.1)

	# --- gunnery, in the most open field there is -------------------------------------------------
	var bases := []
	var field := Vector3.ZERO
	for z: Dictionary in [{"center": Vector2(0, -110)}] + MapLayout.LANDING_ZONES.filter(func(l: Dictionary) -> bool: return (l["center"] as Vector2).length() < 3000.0):
		var c: Vector2 = z["center"]
		td.tank.pos = Vector3(c.x, 0, c.y)
		td.tank.pos.y = battle.ground_y(td.tank.pos)
		var ways := []
		for ang in range(0, 360, 10):
			var p := td.tank.pos + Vector3(sin(deg_to_rad(ang)), 0, -cos(deg_to_rad(ang))) * 700.0
			p.y = battle.ground_y(p)
			var eye := td.tank.gun_xf().origin
			var to := p + Vector3.UP * 1.0
			if td._laser.cast(eye + (to - eye).normalized() * 8.0, to - eye, 685.0)[0] == Vector3.INF:
				ways.append(p)
		if ways.size() > bases.size():
			bases = ways
			field = td.tank.pos
	td.tank.pos = field
	print("  the field: ", field)
	_check("open ground to shoot over (%d ways)" % bases.size(), bases.size() >= 2)
	if bases.size() >= 2:
		var btr := _enemy("btr70", bases[0])
		var d0: Vector3 = bases[0] - field
		td.tank.heading = atan2(-d0.x, -d0.z)      # hull towards it: over the back deck the gun can't go down
		td.ui.press("ammo")
		_check("SABOT chosen", td.tank.wanted == "sabot")
		_shoot(btr)
		_check("one SABOT at %.0f m destroys a BTR-70" % td.tank.pos.distance_to(btr.pos), btr.destroyed)
		_check("the enemy knows where it came from", battle.contacts(SoldierBrain.ENEMY).has(td.tank.gunner().id))
		var brdm := _enemy("brdm2", bases[bases.size() / 2])
		td.ui.press("ammo")
		_shoot(brdm)
		_check("one HEAT destroys a BRDM-2", brdm.destroyed)
		_check("without hurting the tank", td.tank.health >= float(td.tank.stat("health")))
		var near := td.tank.pos + Vector3(0, 0, -60)
		var tech := _enemy("technical", near)
		var hp := tech.health
		_run(4.0, func() -> bool:
			_look(tech.pos + Vector3(0, 1.0, 0))
			return td.tank.lay_error() < 0.002 and td._aim_vehicle == tech)
		td.coax_held = true
		_run(3.0)
		td.coax_held = false
		_check("the coax hits a pickup (%.0f of %.0f hp left)" % [tech.health, hp], tech.health < hp)
	td.ui.press("sight")
	td.ui.press("zoom")
	td.cam.step(DT)
	_check("the sight at 10x sits on the turret", is_equal_approx(td.cam.fov, 6.5) and td.cam.global_position.distance_to(td.tank.turret_xf().origin) < 2.0)

	# --- the seats inside -------------------------------------------------------------------------
	td.ui.press("sight")
	if TankDirector.available():
		var seen := PackedStringArray()
		var view := td.view()
		var fits := true
		for i in TankCamera.SEATS.size():
			seen.append(td.cam.seat_name())
			td.cam.step(DT)
			view.sync(DT)
			var where: int = TankCamera.SEATS[i]["inside"]
			fits = fits and (view._basket != null and view._basket.visible) == (where == TankView.Inside.TURRET) \
				and (view._driver != null and view._driver.visible) == (where == TankView.Inside.HULL)
			td.ui.press("view")
		_check("VIEW goes round every seat (%s)" % ", ".join(seen), seen.size() == 6 and seen[0] != seen[5] and td.cam.seat_name() == seen[0])
		_check("each seat shows its own inside", fits)
		td.cam.take_seat(4)
		td.tank.loaded = ""
		td.tank.load_left = TankBrain.LOAD_TIME * 0.75
		view.sync(DT)
		_check("loading: the ready rack is open and the breech is down", view._door.position.x > view._door_at.x + 0.9 and view._block.position.y < view._block_at.y - 0.15)
		var laid := td.tank.aim_yaw
		td.cam.look.x = 1.0
		_run(0.5)
		_check("looking round inside leaves the gun alone", is_equal_approx(td.tank.aim_yaw, laid))
		td.cam.take_seat(0)
		_check("two tracks of %d shoes" % TankTrack.LINKS, view._tracks.size() == 2 and absf(TankTrack.length() / TankTrack.LINKS - 0.1937) < 0.006)

	# --- back at the base ------------------------------------------------------------------------
	td.tank.pos = TankDirector.HOME
	td.tank.health = 500.0
	_run(5.0)
	_check("repaired and rearmed at the base", td.tank.health > 1700.0 and td.tank.rearmed())
	_touch(td.ui.exit_rect().get_center(), true)
	_check("GET OUT: the pilot again", not td.active and not controls.on_foot and heli_cam.current and td.tank.occupants().is_empty())
	_check("nobody aims at an empty tank", battle.motor_pool.gunners_against(SoldierBrain.ENEMY).all(func(g: SoldierBrain) -> bool: return g.vehicle != td.tank))

	# --- knocked out -----------------------------------------------------------------------------
	_check("back in", td.resume() == "" and td.active)
	var old := td.tank
	battle.motor_pool.round_hit(old, "120x570", 1500.0, Vector3(0, 0, -1), 9999.0)
	_check("knocked out", old.destroyed)
	_run(5.0)
	_check("back in the pilot's seat", not td.active and not controls.on_foot)
	_check("another one at the base", td.resume() == "" and td.tank != old and td.tank.crewed())
	td.release()
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)
