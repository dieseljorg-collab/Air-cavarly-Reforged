extends SceneTree
## The C-130H's full cockpit in the world: the cold start with its own switches, the brake, and the levers that
## the MENU has too. godot --headless --path . --script res://tests/c130_start_test.gd

var fails := 0
var full: FullPit
var heli: Helicopter


func ok(cond: bool, what: String) -> void:
	print(("  ok   " if cond else "  FAIL ") + what)
	if not cond: fails += 1


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false          # neither is saved
	GameSettings.aircraft_id = "c130"
	change_scene_to_file("res://scenes/main.tscn")
	_go.call_deferred()


func wait(seconds: float) -> void:
	for i in int(seconds * Engine.physics_ticks_per_second): await physics_frame


func _go() -> void:
	for i in 5: await process_frame
	full = current_scene.get_node("FullPit")
	heli = full.heli
	var s := full.sys as C130Systems
	var w := heli.wings()
	var c := full.controls
	ok(s != null and s.share.size() == 4 and not w.engine_on, "cold on the runway")
	Engine.time_scale = 4.0
	Engine.physics_ticks_per_second = 240
	full.steps.restart()
	var waited := 0.0
	while not full.steps.over() and waited < 60.0:
		var st: Array = full.steps.list[full.steps.at]
		var it: Dictionary = s.items[st[1]]
		if waited == 0.0:
			s.sw[st[1]] = float(st[2])
			full.steps.used(st[1])
		var was := full.steps.at
		await wait(0.25)
		waited += 0.25
		if waited > 0.8 and PitTouch._springy(it, int(st[2])): s.sw[st[1]] = 1.0
		if full.steps.at != was:
			if PitTouch._springy(it, int(st[2])): s.sw[st[1]] = 1.0
			waited = 0.0
		if st[1] == "tcn_mode" and waited == 0.0:       # all four run, the brake still holds
			c.collective = 1.0
			heli.set_process_unhandled_input(false)
			w.collective = 1.0
			await wait(3.0)
			ok(w.vel.length() < 0.3 and w.braking, "PARKING BRAKE holds it at full power (%.2f m/s)" % w.vel.length())
			c.collective = 0.0
			await wait(3.0)
	ok(full.steps.over(), "the whole checklist works in the game%s" % ("" if full.steps.over() else ": stuck at " + String(full.steps.list[full.steps.at][0])))
	ok(w.engine_on and w.rpm > 0.97 and w.power_available > 0.95, "four engines: propellers %d %%, power %d %%" % [roundi(w.rpm * 100.0), roundi(w.power_available * 100.0)])
	ok(w.flap_target == 0.5 and not w.park_brake, "flaps at 50, brake off")
	c.action.emit("flaps")
	await wait(0.5)
	ok(w.flap_target == 1.0 and s.at("flaps") == 2, "the lever follows the MENU's FLAPS")
	s.put("flaps", 0); await wait(0.5); ok(w.flap_target == 0.0, "and moves them itself")
	s.put("gear", 0); await wait(1.6); ok(heli.gear_target < 0.5 and s.at("gear") == 1, "the gear handle stays down on the ground")
	s.put("ramp", 0); await wait(0.5); ok(heli.ramp_wanted(), "RAMP opens it"); await wait(6.0)
	ok(s.at("ramp") == 0 and heli.ramp_open() > 0.9, "all the way"); s.put("ramp", 1); await wait(0.5); ok(not heli.ramp_wanted(), "and shuts it")
	s.put("cond4", 1); await wait(1.0)
	ok(absf(w.power_available - 0.75) < 0.03 and w.engine_on, "engine 4 stopped: three quarters of the power (%d %%)" % roundi(w.power_available * 100.0))
	s.put("fire_t1", 1); await wait(1.0)
	ok(heli.damage.zone("engine_1").shut_down and w.power_available < 0.55, "FIRE handle 1 shuts engine 1")
	var cargo := current_scene.get_node("CargoOps") as CargoOps
	cargo.next_zone(); await wait(0.5)
	s.put("dop_dest", "DZ"); await wait(0.2)
	ok(s.air["dz"] != null and s.goal().distance_to(Vector3(cargo.zone["center"].x, 0, cargo.zone["center"].y)) < 1.0, "DZ on the navigation computer: %s" % cargo.zone["name"])
	s.put("jump", 0); await wait(0.3); ok(not cargo.dropping, "a green light with an empty hold does nothing")
	c.action.emit("engine"); await wait(1.0)
	ok(not w.engine_on and s.at("cond2") == 1, "MENU > ENGINE: the condition levers go to GROUND STOP")
	print("%d failed" % fails)
	quit(1 if fails else 0)
