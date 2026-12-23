extends SceneTree
## A gunship has no cabin: godot --headless --path . --script res://tests/gunship_pickup_test.gd
## The Black Hawk's squad gets out at the base when the pilot takes the AH-6; PICK UP then must
## not board them (it used to seat 8 in an aircraft with no seats, and the battle stopped every
## frame on a modulo by zero: rocket fireballs stayed for ever and hit soldiers never fell).

var fails := 0
var world: Node3D


func _initialize() -> void:
	GameSettings.file = "user://gunship_pickup_test_settings.cfg"
	GameSettings.set_aircraft("uh60")
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_main.call_deferred()


func _main() -> void:
	for i in 5:
		await process_frame
	var heli: Helicopter = world.get_node("BlackHawk")
	var battle: Battlefield = world.get_node("Battlefield")
	var fob: FobService = world.get_node("FobService")
	for i in 60:
		await physics_frame
	_check("8 aboard the Black Hawk at the base (%d)" % battle.aboard(), battle.aboard() == 8)
	_check("swapped to the AH-6", fob.swap("ah6") == "" and heli.def.id == "ah6")
	for i in 60:
		await physics_frame
	battle.request_drop()     # PICK UP
	for i in 300:
		await physics_frame
	var riding := 0
	var boarding := 0
	for s in battle.soldiers:
		if battle.squad_of.get(s.id, -1) != 0:
			continue          # the wingmen's own troops
		if s.state == SoldierBrain.State.RIDING:
			riding += 1
		elif s.state == SoldierBrain.State.BOARD:
			boarding += 1
	_check("nobody boards the AH-6 (%d riding, %d boarding)" % [riding, boarding], riding == 0 and boarding == 0)

	# rockets into an enemy: it goes down and the fireball burns out
	var target: SoldierBrain = null
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s.alive() and s.on_ground():
			target = s
			break
	var at := target.pos + Vector3(0, 30, 60)
	# aimed so that the rockets come down on him (they drop a little on the way)
	var dir := (target.pos - at).normalized()
	for i in 6:
		_hold(heli, at, dir)
		var lands: Vector3 = heli.rockets.impact_point(Vector3.ZERO)["point"]
		if lands != Vector3.INF:
			dir = (dir * at.distance_to(target.pos) + (target.pos - lands) * 0.7).normalized()
	_hold(heli, at, dir)
	print("  lands %.1f m from him" % (heli.rockets.impact_point(Vector3.ZERO)["point"] as Vector3).distance_to(target.pos))
	_check("rockets away", heli.rockets.fire_pair() == "")
	var peak := 0
	for i in 60:
		_hold(heli, at, dir)
		await physics_frame
		peak = maxi(peak, battle._blasts.size())
	_check("the rockets blew up (%d fireballs)" % peak, peak >= 1)
	_check("the target is down", not target.alive())
	for i in 150:
		_hold(heli, at, dir)
		await physics_frame
	_check("the fireballs burn out (%d left)" % battle._blasts.size(), battle._blasts.size() <= peak - 1 or battle._blasts.is_empty())
	DirAccess.remove_absolute(ProjectSettings.globalize_path(GameSettings.file))
	print("gunship pickup test: %s" % ("PASS" if fails == 0 else "%d FAILED" % fails))
	quit(fails)


func _hold(heli: Helicopter, at: Vector3, dir: Vector3) -> void:
	heli.fm.pos = at
	heli.fm.basis = Basis.looking_at(dir, Vector3.UP)
	heli.fm.vel = Vector3.ZERO
	heli.global_transform = Transform3D(heli.fm.basis, at)


func _check(what: String, ok: bool) -> void:
	print(("  ok    " if ok else "  FAIL  ") + what)
	if not ok:
		fails += 1
