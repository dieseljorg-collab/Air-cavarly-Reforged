extends SceneTree
## The aeroplanes are flown by tilting the phone, as the helicopters are: a pretended gravity sensor goes through the
## touch controls into the running game. godot --headless --fixed-fps 60 --path . --script res://tests/jet_tilt_test.gd -- a10|f16|c130

const DT := 1.0 / 60.0
const HOLD := 40.0                     # degrees the phone leans back in the hand
## speed m/s, the bank and the climb it has to reach (degrees), the power it taxies with
const EXPECT := {"a10": [135.0, 20.0, 5.0, 0.35], "f16": [190.0, 20.0, 5.0, 0.12], "c130": [110.0, 10.0, 3.0, 0.35]}
var fails := 0
var world: Node3D
var heli: Helicopter
var fm: PlaneFlightModel


func _initialize() -> void:
	var args := OS.get_cmdline_user_args()
	GameSettings.ensure_loaded()
	GameSettings.map_id = "germany"          # neither is saved
	GameSettings.aircraft_id = args[0] if not args.is_empty() else "f16"
	GameSettings.wingmen = 0
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


## The phone in landscape: `right` degrees to the right, `back` degrees towards you, from how it is held.
func _hold(right: float, back: float, seconds: float) -> void:
	var a := deg_to_rad(HOLD - back)
	var r := deg_to_rad(right)
	Input.set_gravity(Vector3(sin(r), -cos(r) * cos(a), -cos(r) * sin(a)) * 9.8)
	for i in int(seconds / DT):
		await physics_frame


func _climb() -> float:
	return rad_to_deg(asin(clampf(fm.vel.y / maxf(fm.vel.length(), 1.0), -1.0, 1.0)))


func _run() -> void:
	for i in 3: await process_frame
	heli = world.get_node("BlackHawk")
	fm = heli.wings()
	var id := GameSettings.aircraft_id
	var want: Array = EXPECT[id]
	_check("%s stands on the runway, with tilt as its only stick" % heli.def.display_name, heli.def.id == id and fm.on_ground and heli.controls.tilt_enabled)
	fm.turbulence = 0.0
	fm.wind = Vector3.ZERO
	heli.controls.assist_mode = "on"
	fm.assist = true
	fm.agile = false
	await _hold(0.0, 0.0, 0.2)
	heli.controls.recentre()
	await _hold(0.0, 0.0, 0.3)
	_check("no round stick on the screen", not heli.controls.stick_shown())
	# on the ground
	var h0 := fm.heading_deg()
	fm.engine_on = true
	fm.rpm = 1.0
	heli.controls.collective = want[3]
	await _hold(0.0, 0.0, 5.0)
	_check("it rolls straight with the phone level (%.1f)" % (fm.heading_deg() - h0), absf(wrapf(fm.heading_deg() - h0, -180, 180)) < 1.0 and fm.vel.length() > 3.0)
	await _hold(12.0, 0.0, 1.0)
	_check("phone right: it steers right (%.1f degrees at %.0f m/s)" % [wrapf(fm.heading_deg() - h0, -180, 180), fm.vel.length()], wrapf(fm.heading_deg() - h0, -180, 180) > 1.0)
	h0 = fm.heading_deg()
	await _hold(-12.0, 0.0, 1.4)
	_check("phone left: left (%.1f)" % wrapf(fm.heading_deg() - h0, -180, 180), wrapf(fm.heading_deg() - h0, -180, 180) < -1.0)
	# in the air
	await _hold(0.0, 0.0, 0.5)
	fm.start_flying(Vector3(fm.pos.x, 900.0, fm.pos.z), 90.0, want[0])
	heli.gear_target = 1.0
	fm.gear = 0.0
	heli.controls.collective = 0.7
	await _hold(0.0, 0.0, 4.0)
	_check("phone level: it flies level (bank %.1f, climb %.1f)" % [fm.bank_deg(), _climb()], absf(fm.bank_deg()) < 2.0 and absf(_climb()) < 1.5)
	h0 = fm.heading_deg()
	await _hold(20.0, 0.0, 1.5)
	_check("phone right: %.0f degrees of right bank after 1.5 s" % fm.bank_deg(), fm.bank_deg() > want[1])
	await _hold(20.0, 0.0, 3.0)
	_check("and it turns right (%.0f degrees)" % wrapf(fm.heading_deg() - h0, -180, 180), wrapf(fm.heading_deg() - h0, -180, 180) > 4.0)
	await _hold(0.0, 0.0, 2.0)
	_check("phone level again: wings level (%.1f)" % fm.bank_deg(), absf(fm.bank_deg()) < 4.0)
	await _hold(-20.0, 0.0, 1.5)
	_check("phone left: %.0f degrees to the left" % -fm.bank_deg(), fm.bank_deg() < -want[1])
	await _hold(0.0, 0.0, 3.0)
	await _hold(0.0, 20.0, 3.0)
	_check("phone towards you: it climbs (%.0f degrees)" % _climb(), _climb() > want[2])
	await _hold(0.0, 0.0, 4.0)
	_check("level: it holds its height again (%.1f)" % _climb(), absf(_climb()) < 1.5)
	await _hold(0.0, -20.0, 2.5)
	_check("phone away: it goes down (%.0f degrees)" % _climb(), _climb() < -want[2])
	_check("nothing broke (%s)" % fm.crash_reason, not fm.crashed)
	Input.set_gravity(Vector3.ZERO)
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)
