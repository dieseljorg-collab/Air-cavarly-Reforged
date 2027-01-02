extends SceneTree
## The player's A-10 (or with the id of another jet: field, and attack for those with bombs) on the Germany map: godot --headless --fixed-fps 60 --path . --script res://tests/a10_field_test.gd -- [f16|f15|mig29|tornado|su24|rf4|su17|f104|mig21|mig23] [touch] [field] [attack] [defense]
## touch: fingers on the switches of its cockpit, cold on the runway.
## field: it takes off from Sickels, lands there again and stops; the same on the highway strip.
## attack: flown by hand in the running game: a gun run and a bomb run on wrecks, aimed by the marks on the glass.
## defense: the Defense mode with the A-10: bombs on a Soviet column on its way, home, new bombs.

const DT := 1.0 / 60.0
const KT := HeliFlightModel.KT
## The other jets: bombs, shells, approach speed m/s.
const JETS := {"f16": [6, 511, 70.0], "f15": [0, 940, 72.0], "mig29": [0, 150, 72.0], "tornado": [4, 180, 76.0], "su24": [4, 500, 82.0], "rf4": [0, 0, 76.0], "su17": [0, 160, 76.0],
	"f104": [2, 725, 88.0], "mig21": [2, 200, 84.0], "mig23": [0, 200, 76.0]}
var fails := 0
var id := "a10"
var bombs := 8
var shells := 1174
var approach := 63.0                     # m/s
var world: Node3D
var heli: Helicopter
var fm: PlaneFlightModel


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if JETS.has(a):
			id = a
			bombs = JETS[a][0]
			shells = JETS[a][1]
			approach = JETS[a][2]
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false          # neither is saved
	GameSettings.aircraft_id = id
	GameSettings.wingmen = 0
	DefenseDirector.on = "defense" in OS.get_cmdline_user_args()
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	for i in 3: await process_frame
	heli = world.get_node("BlackHawk")
	fm = heli.wings()
	_check("the game starts in it, cold, with its bombs and shells", heli.def.id == id and not fm.engine_on and heli.bombs.left == bombs and heli.cannon.ammo == shells)
	var only := Array(OS.get_cmdline_user_args()).filter(func(a: String) -> bool: return not JETS.has(a))
	if only.is_empty() or "touch" in only: await _touch()
	if only.is_empty() or "field" in only: await _field()
	if only.is_empty() or "attack" in only: await _attack()
	if "defense" in only: await _defense()
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


## Down the line from `from` towards `to` at 3 degrees, flare, brakes.
func _approach(from: Vector3, to: Vector3) -> void:
	var line := to - from
	line.y = 0.0
	line = line.normalized()
	var hdg := rad_to_deg(atan2(line.x, -line.z))
	fm.start_flying(from - line * 1500.0 + Vector3(0, 78.0, 0), hdg, approach)
	fm.gear = 1.0
	fm.flap = 1.0
	fm.flap_target = 1.0
	world.settle_map(fm.pos)
	for i in int(75.0 / DT):
		if fm.on_ground or fm.crashed: break
		var h: float = fm.pos.y - world.ground_height(fm.pos)
		var left := maxf(0.0, (from - fm.pos).dot(line))
		var high := fm.pos.y - (from.y + 4.0 + left * tan(deg_to_rad(3.0)))
		var sink := -deg_to_rad(3.0) - clampf(high * 0.012, -0.05, 0.05) if h > 7.0 else -0.032
		fm.cyclic.y = clampf(-sink / deg_to_rad(fm.climb_angle), -1.0, 1.0)
		var off := line.cross(fm.pos - from).y
		var err := wrapf(hdg - fm.heading_deg() + clampf(off * 0.4, -10.0, 10.0), -180.0, 180.0)
		fm.cyclic.x = clampf(err * 0.08, -0.5, 0.5) if h > 5.0 else 0.0
		fm.collective = clampf((0.42 if fm.mil_thrust > 0.0 else 0.30) + (approach * 0.937 - fm.airspeed_kt() / KT) * 0.06, 0.05, 1.0) if h > 4.0 else 0.0
		fm.step(DT)
	print("     down at ", fm.pos, " ", int(fm.airspeed_kt()), " kt ", int(fm.touchdown_fpm), " ft/min ", fm.crash_reason)
	fm.cyclic = Vector2.ZERO
	fm.collective = 0.0
	for i in int(20.0 / DT): fm.step(DT)


func _field() -> void:
	fm.engine_on = true
	for i in 40: await physics_frame
	for n in world.get_children():
		n.set_process(false)
		n.set_physics_process(false)
	var start: Array = MapLayout.runway_start()
	_check("at the end of the runway, looking down it", fm.pos.distance_to(start[0]) < 1.0 and absf(wrapf(fm.heading_deg() - float(start[1]), -180.0, 180.0)) < 1.0)
	fm.turbulence = 0.0
	fm.engine_on = true
	fm.rpm = 1.0
	fm.flap = 0.5
	fm.flap_target = 0.5
	fm.collective = 1.0
	var p0 := fm.pos
	var run := 0.0
	for i in int(30.0 / DT):
		if fm.airspeed_kt() > fm.rotate_speed() * KT: fm.cyclic.y = -0.8
		fm.step(DT)
		if run == 0.0 and not fm.on_ground: run = fm.pos.distance_to(p0)
	_check("it leaves the runway after %d m" % int(run), run > 200.0 and run < (900.0 if id in ["tornado", "su24", "f104", "mig21"] else 560.0))
	_check("and climbs away over the trees and houses (%d m, %s)" % [int(fm.pos.y), fm.crash_reason], not fm.crashed and fm.pos.y > 80.0)
	var f := Vector3(sin(deg_to_rad(float(start[1]))), 0.0, -cos(deg_to_rad(float(start[1]))))
	_approach(start[0], (start[0] as Vector3) + f * 500.0)
	var along := (fm.pos - (start[0] as Vector3)).dot(f)
	_check("lands on the runway and stops %d m down it" % int(along), not fm.crashed and fm.on_ground and fm.vel.length() < 0.2 and along > 0.0 and along < 900.0)
	_check("still on the asphalt", absf(f.cross(fm.pos - (start[0] as Vector3)).y) < 18.0)
	var s: Dictionary = GermanyLayout.strip
	var a := Vector3(s["a"].x, 0, s["a"].y)
	var d := (Vector3(s["b"].x, 0, s["b"].y) - a).normalized()
	a += d * 100.0
	a.y = GermanyLayout.strip_height(100.0)
	_approach(a, a + d * 500.0)
	var on := (fm.pos - a).dot(d)
	_check("it lands on the Autobahn strip and stops %d m down it" % int(on), not fm.crashed and fm.on_ground and fm.vel.length() < 0.2 and on > -100.0 and on < 900.0)
	_check("on the concrete", absf(d.cross(fm.pos - a).y) < 15.0)
	for n in world.get_children():
		n.set_process(true)
		n.set_physics_process(true)


# --- weapons ---------------------------------------------------------------------------------------------------
var full: FullPit
var glass: GlassHud                      # the F-16's


func _mark(spot: String) -> Vector2:
	return glass.get(spot) if glass else full.sys.air[spot]


func _set_out(at: Vector3, dive: float, out: float, speed: float) -> void:
	var from := Vector3(-0.6, 0, -0.8).normalized() * out
	var p := at + from + Vector3(0, out * tan(deg_to_rad(dive)), 0)
	fm.start_flying(p, rad_to_deg(atan2(-from.x, from.z)), speed)
	heli.gear_target = 1.0
	fm.gear = 0.0
	heli.damage.repair_all() if heli.damage.has_method("repair_all") else null
	heli.controls.collective = 0.75


## A hand on the stick: holds the mark `spot` (as FullPit draws it on the glass) on `at`, with `dive` degrees down
## when `dive` is given, until `when` (the way from the mark to the target, metres to it) is true.
func _aim(goal: Callable, spot: String, dive: float, when: Callable, seconds: float) -> bool:
	var sum := 0.0
	for i in int(seconds / DT):
		await physics_frame
		if fm.crashed: return false
		var at: Vector3 = goal.call()
		var mark := _mark(spot)
		var err := (glass.seen_from_seat(at) if glass else full._seen_from_seat(at)) - (mark if mark != Vector2.INF else Vector2.ZERO)
		if when.call(err, fm.pos.distance_to(at)): return true
		# the stick gives an angle of climb: the one it has now, and what is missing
		var now := rad_to_deg(asin(clampf(fm.vel.y / fm.vel.length(), -1.0, 1.0)))
		var climb := now + clampf(err.y * 5.0, -8.0, 8.0) if dive == 0.0 else -dive
		# how far it is off to the side over the ground, not in the banked glass; what stays off is a target that moves
		var side := err.rotated(-deg_to_rad(fm.bank_deg())).x
		sum = clampf(sum + side * DT, -2.0, 2.0)
		heli.controls.cyclic = Vector2(clampf(side * 0.3 + sum * 0.15, -0.7, 0.7), clampf(-climb / rad_to_deg(deg_to_rad(fm.climb_angle)), -1, 1))
		if OS.has_environment("VERBOSE") and i % 30 == 0: print("       %5.0f m  err %s  mark %s  climb %.1f bank %.0f %d kt" % [fm.pos.distance_to(at), err, mark, now, fm.bank_deg(), fm.airspeed_kt()])
	return false


func _pull_out() -> void:
	heli.controls.weapon_trigger["jet_fire"] = false
	for i in int(10.0 / DT):
		heli.controls.cyclic = Vector2(0, -0.8)
		await physics_frame


## The corners of the numbers' boxes and the ends of the heading tape, seen from the seat, against the glass itself.
func _numbers_inside() -> bool:
	var rim := PackedVector2Array()
	for v: Vector3 in glass.glass.mesh.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]:
		var d := heli.model.global_transform.affine_inverse() * glass.glass.global_transform * v - heli.def.cockpit_eye
		rim.append(glass._spot(rad_to_deg(atan2(d.x, -d.z)), rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length()))))
	rim = Geometry2D.convex_hull(rim)
	var pts: Array = []
	for side: float in [-1.0, 1.0]:
		for y: float in [214.0 - GlassHud.BOX.y, 214.0 + GlassHud.BOX.y, 320.0]:
			pts.append(Vector2(256.0 + side * (GlassHud.SIDE + GlassHud.BOX.x), y))
		pts.append(Vector2(256.0 + side * (GlassHud.TAPE + 18.0), 44.0))
	if full.shown:                      # moving scales with boxes outside them, two lists below
		pts = [Vector2(39, 195), Vector2(39, 233), Vector2(481, 195), Vector2(481, 233), Vector2(66, 90), Vector2(166, 40 if id == "f15" else 34), Vector2(346, 40 if id == "f15" else 34), Vector2(48, GlassHud.LISTS + 94), Vector2(476, GlassHud.LISTS + 94)]
	if id == "su24" and full.shown: pts = Su24Hud.CORNERS      # it has its own picture on a narrower glass
	if id == "f104" and full.shown: pts = F104Hud.CORNERS      # a sight with a ring only
	if OS.has_environment("VERBOSE"): print("  rim ", rim)
	return pts.all(func(p: Vector2) -> bool: return Geometry2D.is_point_in_polygon(p, rim))


func _attack() -> void:
	full = world.get_node("FullPit")
	var battle: Battlefield = world.get_node("Battlefield")
	var cam: HeliCamera = world.get_children().filter(func(n: Node) -> bool: return n is HeliCamera)[0]
	var hulks: Array = world.get_node("AirStrike")._drill.hulks
	var hits: Array[Vector3] = []
	battle.blast.connect(func(at: Vector3) -> void: hits.append(at))
	cam.mode = HeliCamera.Mode.COCKPIT
	fm.turbulence = 0.0
	fm.engine_on = true
	fm.rpm = 1.0
	for i in 200: await process_frame
	if id != "a10":
		glass = cam.get_node("GlassHud")
		_check("the head-up display is on its glass", glass.glass != null and glass.glass.material_override is ShaderMaterial and full.shown == FullPit.fitted(heli.def))
		_check("its numbers stand inside the frame", _numbers_inside())
	else:
		_check("the full cockpit is there", full.pit is A10PitModel and full.shown and full.screens is A10PitScreens)
		_check("from the MENU everything is on: %s %s" % [full.sys.no_guns, full.sys.no_bombs], full.sys.no_guns.contains("WHEELS") and full.sys.no_bombs == "")
	var tank: VehicleBrain = hulks[3]           # a BMP-2
	_set_out(tank.pos, 12.0, 2600.0, 140.0)
	var on_tank := func() -> Vector3: return tank.pos + Vector3(0, 1, 0)
	var close := func(err: Vector2, m: float) -> bool: return m < 1000.0 and err.length() < 0.2
	var on := await _aim(on_tank, "gun_spot", 0.0, close, 20.0)
	_check("the gun's ring comes to rest on a wreck (%.0f m away, %.0f kt)" % [fm.pos.distance_to(tank.pos), fm.airspeed_kt()], on)
	var had := heli.cannon.ammo
	heli.controls.weapon_trigger["jet_fire"] = true          # the gun is what it starts with
	await _aim(on_tank, "gun_spot", 0.0, func(_e: Vector2, _m: float) -> bool: return false, 1.6)
	if OS.has_environment("VERBOSE"): print("  tank ", tank.pos, " ", tank.health, " ", hits.slice(0, 12))
	await _pull_out()
	_check("a burst of %d shells destroys it (%d left of it)" % [had - heli.cannon.ammo, tank.health], tank.destroyed)
	_check("and it climbs away (%d m, %s)" % [fm.pos.y - world.ground_height(fm.pos), fm.crash_reason], not fm.crashed and fm.vel.y > 0.0)
	var goal: VehicleBrain = null
	for v: VehicleBrain in hulks:
		if not v.destroyed: goal = v
	_set_out(goal.pos, 22.0, 2600.0, 130.0)
	hits.clear()
	heli.controls.action.emit("jet_weapon")
	_check("WEAPON goes on to the bombs", heli.weapons.current() == "bomb")
	var past := func(err: Vector2, _m: float) -> bool: return _mark("bomb_spot") != Vector2.INF and err.y <= 0.0
	on = await _aim(func() -> Vector3: return goal.pos, "bomb_spot", 22.0, past, 20.0)
	_check("the bombs' cross reaches a wreck (%.0f m away, %.0f m high, it falls %.1f s)" % [fm.pos.distance_to(goal.pos), fm.pos.y - world.ground_height(fm.pos), heli.bombs.falls_for], on)
	heli.controls.action.emit("jet_fire")
	var state: Array = [goal.destroyed, goal.pos]
	await _pull_out()
	if OS.has_environment("VERBOSE"): print("  ", state, goal.destroyed, goal.pos, hits, " hulks ", hulks.map(func(v: VehicleBrain) -> Array: return [v.kind, v.destroyed, v.health if "health" in v else 0]))
	var off := INF
	for h in hits: off = minf(off, Vector2(h.x - goal.pos.x, h.z - goal.pos.z).length())
	_check("a pair is gone, %d left" % heli.bombs.left, heli.bombs.left == bombs - 2)
	_check("%d explosions, the nearest %.0f m from it" % [hits.size(), off], hits.size() >= 2 and off < 25.0)
	_check("the wreck is destroyed", goal.destroyed)
	_check("it flies on (%s)" % fm.crash_reason, not fm.crashed)


func _defense() -> void:
	var dd: DefenseDirector = world.get_node("Defense")
	for c in dd.layer.get_children():
		if c is DefenseMap: (c as DefenseMap).closed.emit()
	paused = false
	full = world.get_node("FullPit")
	var cam: HeliCamera = world.get_children().filter(func(n: Node) -> bool: return n is HeliCamera)[0]
	cam.mode = HeliCamera.Mode.COCKPIT
	var start: Array = MapLayout.runway_start()
	_check("DEFENSE starts it on the runway", dd.phase == "prepare" and fm.pos.distance_to(start[0]) < 2.0)
	_check("without a team or a squad to take along", heli.controls.hidden_buttons.has("team") and heli.controls.hidden_buttons.has("drop"))
	dd.start_now()
	for i in 1200:
		await physics_frame
		if not dd.columns.is_empty() and not dd.columns[0].living().is_empty(): break
	fm.engine_on = true
	fm.rpm = 1.0
	fm.turbulence = 0.0
	var column: SovietColumn = dd.columns[0]
	for i in int(12.0 / DT): await physics_frame
	fm.rpm = 1.0
	var tanks := column.living()
	var prey: VehicleBrain = tanks[0]
	var before := tanks.size()
	print("  column ", tanks.map(func(v: VehicleBrain) -> String: return v.kind), " at ", prey.pos)
	var was := [prey.pos]
	var lead := func() -> Vector3:
		var v: Vector3 = (prey.pos - (was[0] as Vector3)) / DT
		was[0] = prey.pos
		return prey.pos + v.limit_length(20.0) * heli.bombs.falls_for
	_set_out(prey.pos, 22.0, 2600.0, 130.0)
	var past := func(err: Vector2, _m: float) -> bool: return _mark("bomb_spot") != Vector2.INF and err.y <= 0.0
	var on := await _aim(lead, "bomb_spot", 20.0, past, 20.0)
	_check("the bombs' cross reaches the first tank of %d (%s)" % [before, prey.kind], on)
	var near := [INF]
	(world.get_node("Battlefield") as Battlefield).blast.connect(func(at: Vector3) -> void:
		for v in tanks: near[0] = minf(near[0], at.distance_to(v.pos)))
	heli.controls.action.emit("bomb")
	await _pull_out()
	print("  nearest %.0f m " % near[0], tanks.map(func(v: VehicleBrain) -> float: return v.health))
	_check("the bombs stop part of the column: %d of %d left" % [column.living().size(), before], column.living().size() < before)
	# home, for new bombs
	heli.gear_target = 0.0
	heli.controls.cyclic = Vector2(0, -0.2)
	for i in int(12.0 / DT): await physics_frame
	fm.reset(start[0], float(start[1]))
	heli.controls.collective = 0.0
	heli.controls.cyclic = Vector2.ZERO
	for i in int(40.0 / DT):
		await physics_frame
		if heli.bombs.left == bombs: break
	_check("back at Sickels the ground crew hangs new bombs (%d, %s)" % [heli.bombs.left, fm.crash_reason], heli.bombs.left == bombs)
	DefenseDirector.on = false


func _tap(id: String) -> void:
	full.touch.show_control(id)
	for i in 40: await process_frame
	var p := full.cam.unproject_position(full.pit.global_transform * full.pit.grab_point(full.pit.item(id)))
	seen[id] = full.touch.find(p)
	if seen[id] == id:
		full.touch.touch_down(7, p)
		full.touch.touch_up(7)
	for i in 30: await process_frame

var seen := {}


func _touch() -> void:
	full = world.get_node("FullPit")
	full.cam.mode = HeliCamera.Mode.COCKPIT
	for i in 200:
		await process_frame
		if full.shown: break
	var s := full.sys as A10PitSystems
	_check("cold and dark, with the checklist open", full.shown and not s.dc and full.touch.card)
	for id: String in ["battery", "inverter", "oxy_sup", "master_arm", "boost_main_l", "sas_yaw_l", "canopy", "hud_mode", "sta_4", "flap_lever", "speedbrake", "thr_l", "fire_l", "stick"]:
		await _tap(id)
	var wrong := seen.keys().filter(func(id: String) -> bool: return seen[id] != id)
	_check("a finger finds every control tried %s" % [wrong.map(func(id: String) -> String: return id + ">" + String(seen[id]))], wrong.is_empty())
	_check("they move: battery on, armed, fire handle out", s.dc and s.at("master_arm") == 0 and s.at("fire_l") == 1)
	_check("the throttle comes out of OFF", s.knob("thr_l") >= 0.0 and s.knob("thr_r") < 0.0)
	_check("a tap folds the stick away", not (full.pit as A10PitModel).cockpit.stick_shown)
	await _tap("stick")
	_check("and another brings it back (%s)" % seen["stick"], (full.pit as A10PitModel).cockpit.stick_shown)
	heli.controls.action.emit("engine")
	for i in int(14.0 / DT): await process_frame
	_check("MENU > ENGINE starts it, the checklist is through", fm.engine_on and s.jet.ac and full.steps.over() and s.at("thr_r") == 0)
	heli.controls.action.emit("engine")
	for i in 60: await process_frame
	_check("and stops it, the throttles go to OFF", not fm.engine_on and s.knob("thr_l") < 0.0)
	heli.controls.action.emit("engine")
	for i in 60: await process_frame
