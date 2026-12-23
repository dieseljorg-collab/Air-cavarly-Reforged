extends SceneTree
## The Hips' squad uses the clamshells or the ramp at the back, clear of the door guns:
## godot --headless --path . --script res://tests/rear_jump_test.gd
## For the Mi-8 and the Mi-17: DROP opens the clamshells (the side doors stay open for the guns),
## everyone walks aft and jumps off the rear sill; PICK UP brings them back in the same way; and
## fast-roping goes down ropes behind the sill. Nobody comes near a door gun or walks through the
## hull on the way.

const DT := 1.0 / 60.0
const HOVER := Vector3(60, 9, -40)
var fails := 0
var heli: Helicopter
var battle: Battlefield
var near_gun := INF               # closest anyone on his way in or out came to a door gun
var in_hull := 0                  # samples of a man on the ground inside the hull's outline
var hops := {}


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _main() -> void:
	for id in ["mi8", "mi17"]:
		_aircraft(id)
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _aircraft(id: String) -> void:
	print("== ", id)
	var world := Node3D.new()
	root.add_child(world)
	heli = Helicopter.new()
	heli.def = AircraftDef.by_id(id)
	world.add_child(heli)
	battle = Battlefield.new()
	battle.enemy_position = Vector3(3000, 0, 3000)
	world.add_child(battle)
	battle.setup(heli, null, null, world)
	for n in [heli, battle]:
		n.set_process(false)
		n.set_physics_process(false)
	near_gun = INF
	in_hull = 0
	hops = {}
	_run(3.0)
	var n := battle.aboard()
	battle.request_drop()
	_run(20.0, false, func() -> bool: return _count(SoldierBrain.State.DISMOUNT) == 0 and battle.aboard() == 0)
	_check("all %d got out" % n, n == 8 and battle.aboard() == 0 and _count(SoldierBrain.State.DISMOUNT) == 0)
	_check("clamshells open", heli.anim.get_value(heli.def.troop_doors[0]) > 0.99)
	_check("side doors still open for the guns", heli.anim.get_value("CabinDoor_L_Open") > 0.99 and heli.anim.get_value("CabinDoor_R_Open") > 0.99)
	var ramp := heli.def.troop_doors[0] == "Ramp_Open"
	var ok := hops.size() == (0 if ramp else n)
	for z: float in hops.values():
		ok = ok and z > heli.def.ramp_hinge.z - 0.1
	_check("%s (%s)" % ["all walked down the ramp" if ramp else "each jumped off the rear sill", str(hops.values())], ok)
	_run(4.0)
	_check("nobody near a door gun getting out (closest %.1f m)" % near_gun, near_gun > 1.0)
	_check("nobody through the hull getting out", in_hull == 0)
	# scatter them: ahead, beside and behind, then PICK UP
	var x := heli.global_transform
	var k := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY:
			s.pos = x * ([Vector3(0, 0, -14), Vector3(6, 0, -6), Vector3(-7, 0, 0), Vector3(7, 0, 2),
				Vector3(0, 0, 16), Vector3(-1, 0, -12), Vector3(3, 0, 12), Vector3(-12, 0, 6)][k % 8] as Vector3)
			s.pos.y = battle.ground_y(s.pos)
			k += 1
	near_gun = INF
	battle.request_drop()
	_run(40.0, false, func() -> bool: return battle.aboard() == n)
	_check("PICK UP: all %d back aboard" % battle.aboard(), battle.aboard() == n)
	_check("clear of the guns getting in (closest %.1f m)" % near_gun, near_gun > 1.0)
	_check("nobody through the hull getting in (%d)" % in_hull, in_hull == 0)
	_check("doors wait for the last man", heli.anim.get_value(heli.def.troop_doors[0]) > 0.99)
	_run(8.0)
	_check("then the clamshells shut", heli.anim.get_value(heli.def.troop_doors[0]) < 0.01)
	var seated := true
	for s in battle.soldiers:
		if s.state == SoldierBrain.State.RIDING:
			seated = seated and (battle.nodes[s.id] as Soldier).climb_left() == 0.0
	_check("everyone sits", seated)
	# PICK UP while the last ones are still on their way out: everyone turns round
	battle.request_drop()
	_run(20.0, false, func() -> bool: return battle.aboard() == 0 and _count(SoldierBrain.State.DISMOUNT) <= 3)
	var late := _count(SoldierBrain.State.DISMOUNT)
	battle.request_drop()
	_run(30.0, false, func() -> bool: return battle.aboard() == n)
	_check("PICK UP with %d still getting out: all %d back aboard" % [late, battle.aboard()], late > 0 and battle.aboard() == n)
	_run(8.0)
	# fast-rope
	near_gun = INF
	heli.fm.reset(HOVER)
	_run(0.2, true)
	battle.request_drop()
	_run(30.0, true, func() -> bool: return battle.aboard() == 0 and _count(SoldierBrain.State.DISMOUNT) == 0)
	_check("all roped down (%d left)" % battle.aboard(), battle.aboard() == 0 and _count(SoldierBrain.State.DISMOUNT) == 0)
	_check("ropes clear of the guns (closest %.1f m)" % near_gun, near_gun > 1.0)
	world.free()


func _count(state: int) -> int:
	var c := 0
	for s in battle.soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state == state:
			c += 1
	return c


func _watch() -> void:
	var inv := heli.global_transform.affine_inverse()
	var d := heli.def
	for s in battle.soldiers:
		if s.team != SoldierBrain.FRIENDLY:
			continue
		var node: Soldier = battle.nodes[s.id]
		var moving := (s.state == SoldierBrain.State.DISMOUNT and s.exit_delay <= 0.0) or s.state == SoldierBrain.State.BOARD or node.climb_left() > 0.0
		if not moving:
			continue
		var p := inv * (node.global_position if s.state == SoldierBrain.State.RIDING else s.pos)
		for side in [-1.0, 1.0]:
			near_gun = minf(near_gun, Vector2(p.x - side * d.cabin_half_width, p.z - d.door_z).length())
		if s.hop >= 0.0 and not hops.has(s.id):
			hops[s.id] = snappedf(p.z, 0.01)
		if heli.is_landed() and p.y < 0.3 and absf(p.x) < d.cabin_half_width + 0.2 and p.z > -5.0 and p.z < minf(d.ramp_hinge.z, d.aisle.back().z + 0.5):
			in_hull += 1


func _run(seconds: float, hover := false, until := Callable()) -> void:
	for i in int(seconds / DT):
		if hover:
			_pin()
		heli._physics_process(DT)
		if hover:
			_pin()
			heli.global_position = HOVER
		heli._process(DT)
		battle._physics_process(DT)
		battle._process(DT)
		_watch()
		if until.is_valid() and until.call():
			return


func _pin() -> void:
	heli.fm.pos = HOVER
	heli.fm.vel = Vector3.ZERO
	heli.fm.on_ground = false
	heli.fm.basis = Basis.IDENTITY
	heli.fm.ang_vel = Vector3.ZERO
