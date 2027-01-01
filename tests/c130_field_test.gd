extends SceneTree
## The C-130H on the Germany map: godot --headless --path . --script res://tests/c130_field_test.gd
## It starts at the end of the runway of Sickels, nothing stands in its way, it takes off over the trees and
## lands there again; and it lands and stops on the highway strip.

const DT := 1.0 / 60.0
const KT := HeliFlightModel.KT
var fails := 0
var world: Node3D
var heli: Helicopter


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false          # neither is saved
	GameSettings.aircraft_id = "c130"
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


## Fly the approach by hand: along the line from `from` towards `to`, down to it at 3 degrees, and stop.
func _approach(fm: PlaneFlightModel, from: Vector3, to: Vector3) -> void:
	var line := to - from
	line.y = 0.0
	line = line.normalized()
	var hdg := rad_to_deg(atan2(line.x, -line.z))
	fm.start_flying(from - line * 1500.0 + Vector3(0, 78.0, 0), hdg, 58.0)
	fm.flap = 1.0
	fm.flap_target = 1.0
	world.settle_map(fm.pos)
	for i in int(75.0 / DT):
		if fm.on_ground or fm.crashed:
			break
		var h: float = fm.pos.y - world.ground_height(fm.pos)
		var path := asin(clampf(fm.vel.y / maxf(fm.vel.length(), 1.0), -1.0, 1.0))
		var left := maxf(0.0, (from - fm.pos).dot(line))           # to the threshold
		var high := fm.pos.y - (from.y + 4.0 + left * tan(deg_to_rad(3.0)))
		var sink := -deg_to_rad(3.0) - clampf(high * 0.012, -0.05, 0.05) if h > 7.0 else -0.032
		fm.cyclic.y = clampf(-sink / deg_to_rad(fm.climb_angle), -1.0, 1.0)
		var off := line.cross(fm.pos - from).y                   # left of the line +
		var err := wrapf(hdg - fm.heading_deg() + clampf(off * 0.4, -10.0, 10.0), -180.0, 180.0)
		fm.cyclic.x = clampf(err * 0.08, -0.5, 0.5) if h > 5.0 else 0.0
		fm.collective = clampf(0.30 + (54.0 - fm.airspeed_kt() / KT) * 0.06, 0.05, 1.0) if h > 4.0 else 0.04
		fm.step(DT)
	print("     down at ", fm.pos, " ", int(fm.airspeed_kt()), " kt ", int(fm.touchdown_fpm), " ft/min ", fm.crash_reason)
	fm.cyclic = Vector2.ZERO
	fm.collective = 0.0
	for i in int(20.0 / DT):
		fm.step(DT)


func _run() -> void:
	for i in 3:
		await process_frame
	heli = world.get_node("BlackHawk")
	heli.fm.engine_on = true                 # as from the MENU: the cockpit's switches follow
	for i in 40:
		await physics_frame
	for n in world.get_children():
		n.set_process(false)
		n.set_physics_process(false)
	var fm := heli.wings()
	_check("the game starts in the C-130H", heli.def.id == "c130" and fm != null)
	if fm == null:
		quit(1)
		return
	var start: Array = MapLayout.runway_start()
	_check("at the end of the runway, looking down it", fm.pos.distance_to(start[0]) < 1.0 and absf(wrapf(fm.heading_deg() - float(start[1]), -180.0, 180.0)) < 1.0)
	world.settle_map(fm.pos)
	fm.turbulence = 0.0
	fm.engine_on = true
	fm.rpm = 1.0
	fm.flap = 0.5
	fm.flap_target = 0.5
	fm.collective = 1.0
	var p0 := fm.pos
	var run := 0.0
	for i in int(30.0 / DT):
		if fm.airspeed_kt() > fm.rotate_speed() * KT:
			fm.cyclic.y = -0.8
		fm.step(DT)
		if run == 0.0 and not fm.on_ground:
			run = fm.pos.distance_to(p0)
	_check("it leaves the runway after %d m" % int(run), run > 200.0 and run < 560.0)
	_check("and climbs away over the trees and houses (%d m, %s)" % [int(fm.pos.y), fm.crash_reason], not fm.crashed and fm.pos.y > 80.0)
	var f := Vector3(sin(deg_to_rad(float(start[1]))), 0.0, -cos(deg_to_rad(float(start[1]))))
	_approach(fm, start[0], (start[0] as Vector3) + f * 500.0)
	var along := (fm.pos - (start[0] as Vector3)).dot(f)
	_check("lands on the runway and stops %d m down it" % int(along), not fm.crashed and fm.on_ground and fm.vel.length() < 0.2 and along > 0.0 and along < 900.0)
	_check("still on the asphalt (%.1f m off the middle)" % absf(f.cross(fm.pos - (start[0] as Vector3)).y), absf(f.cross(fm.pos - (start[0] as Vector3)).y) < 12.0)
	var fob: FobService = world.get_node("FobService")
	_check("the ground crew reaches it there", fob.in_area() if heli.global_position.distance_to(fm.pos) < 1.0 else fob.PLANE_RADIUS > 300.0)
	# the highway strip
	var s: Dictionary = GermanyLayout.strip
	var a := Vector3(s["a"].x, 0, s["a"].y)
	var b := Vector3(s["b"].x, 0, s["b"].y)
	var d := (b - a).normalized()
	a += d * 100.0
	a.y = GermanyLayout.strip_height(100.0)
	var trees := 0
	for e: Array in [[s["a"], -d], [s["b"], d]]:
		for m in range(0, 900, 25):
			var p := Vector3(e[0].x, 0, e[0].y) + (e[1] as Vector3) * m
			world.settle_map(p)
			for o: Array in world.obstacle_index.near(Vector3(p.x, world.ground_height(p), p.z), 21.0):
				trees += 1
	_check("no trees or houses under the wings on either approach (%d)" % trees, trees == 0)
	_approach(fm, a, b)
	var on := (fm.pos - a).dot(d)
	_check("it lands on the Autobahn strip and stops %d m down it" % int(on), not fm.crashed and fm.on_ground and fm.vel.length() < 0.2 and on > -100.0 and on < 900.0)
	_check("on the concrete (%.1f m off the middle)" % absf(d.cross(fm.pos - a).y), absf(d.cross(fm.pos - a).y) < 15.0)
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)
