extends SceneTree
## Destructible walls and buildings (Destructibles):
## godot --headless --path . --script res://tests/destructible_test.gd
## 1. A rocket bursting on a compound wall breaches the bay it hit: the wall's obstacle box
##    splits round the gap, sight passes through the gap and not through what stands.
## 2. An RPG only holes a wall; rifle rounds do nothing; .50 cal chews a bay through.
## 3. Three rockets on a house bring it down: rubble roof at mound height, its lamps go out.
##    One rocket smashes a crate. HESCO at the base never falls but stops rockets.
## 4. Co-op: a client's map built the same way takes the host's hit points and ends up the same.
## 5. Cost: redrawing the biggest village after a hit.
## 6. In the game: a man behind a wall takes far less of a blast than one in the open; a house
##    falling in kills the man against it; rockets burst on walls.

const ROCKET_R := 9.0
const ROCKET_D := 160.0

var fails := 0


const TOWN := Vector2(-924, -558)           # a level field


## The map's own things and, in a field, a little place of walls and houses to knock down.
class TestTown extends Settlements:
	func build(t: Terrain) -> void:
		super(t)
		var b := MeshBatch.new()
		for k in 5:
			_breakable(b, "wall", TOWN + Vector2(-40, k * 14.0), Vector3(18.0, 2.2, 0.5), Color(0.6, 0.5, 0.4))
		for k in 5:
			var v0 := b.verts.size()
			var box := _solid(b, TOWN.x + 10.0, TOWN.y + k * 16.0, Vector3(8.0, 3.0, 7.0), Color(0.6, 0.55, 0.45), true)
			destructibles.register("house", _place, v0, b.verts.size(), box, Color(0.6, 0.55, 0.45), box.end.y - 3.0, [box])
		_breakable(b, "crate", TOWN + Vector2(30, 0), Vector3(2.6, 0.9, 1.2), WOOD)
		_finish(b, "TestTown")


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var t := Terrain.new()
	MapLayout.apply(t)
	t.prepare()
	var s := TestTown.new()
	root.add_child(s)
	s.build(t)
	var d := s.destructibles
	_walls(s, d)
	_houses(s, d)
	_coop(t, s)
	_cost(s, d)
	s.queue_free()
	await process_frame
	await _in_game()
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


## The first structure of `kind` whose middle is within `r` of x/z and that is untouched.
func _find(d: Destructibles, kind: String, near: Vector2, min_bays := 1, r := 400.0) -> Destructibles.Structure:
	for i in d.count():
		var st := d.structure(i)
		var c := st.box.get_center()
		if st.kind == kind and st.bays() >= min_bays and not st.damaged() and Vector2(c.x, c.z).distance_to(near) < r:
			return st
	return null


## A point just outside the wall's face at bay `i`, at chest height.
func _face(st: Destructibles.Structure, i: int, out := 0.3) -> Vector3:
	var bb := st.bay_box(i)
	var c := bb.get_center()
	var across := 2 if st.axis == 0 else 0
	c[across] = bb.position[across] - out
	c.y = st.floor_y + 1.2
	return c


func _through(st: Destructibles.Structure, i: int) -> Array:
	var c := st.bay_box(i).get_center()
	c.y = st.floor_y + 1.0
	var across := 2 if st.axis == 0 else 0
	var a := c
	var b := c
	a[across] -= 3.0
	b[across] += 3.0
	return [a, b]


# --- 1 + 2 ----------------------------------------------------------------------------------
func _walls(s: Settlements, d: Destructibles) -> void:
	var qalat: Vector2 = TOWN
	var st := _find(d, "wall", qalat, 5)
	_check("there are walls of 5+ bays", st != null)
	if st == null:
		return
	var before := s.obstacles.size()
	var original := st.box
	var gone := []
	d.obstacles_changed.connect(func(r: Array, _a: Array) -> void: gone.append_array(r), CONNECT_ONE_SHOT)
	var fell := []
	d.fell.connect(func(f: AABB, k: String, big: bool) -> void: fell.append([f, k, big]))
	var mid := st.bays() / 2
	var pt := _through(st, mid)
	_check("before: the wall stops a line through the middle bay", d.segment_hit(pt[0], pt[1]) != Vector3.INF)
	d.blast(_face(st, mid), ROCKET_R, ROCKET_D)
	print("   bays hp after one rocket: %s" % [st.hp])
	_check("a rocket on the wall breaches the bay it hit", st.hp[mid] <= 0.0)
	_check("bays 2+ away still stand", st.hp[0] > 0.0 and st.hp[st.bays() - 1] > 0.0)
	_check("its old box left the obstacles (%d -> %d)" % [before, s.obstacles.size()], not s.obstacles.has(original) and gone.has(original))
	_check("two pieces stand either side of the gap", st.boxes.size() == 2)
	_check("a line through the gap is clear", d.segment_hit(pt[0], pt[1]) == Vector3.INF)
	var pe := _through(st, 0)
	_check("a line through the end bay is still stopped", d.segment_hit(pe[0], pe[1]) != Vector3.INF)
	_check("the fall was reported (wall, not big)", fell.size() >= 1 and fell[0][1] == "wall" and not fell[0][2])

	# 2. an RPG holes a wall, rifles do nothing, a .50 chews through
	var w2 := _find(d, "wall", qalat, 3)
	d.blast(_face(w2, 1, 0.0), 5.5, 125.0, 0.6)
	_check("an RPG on a wall holes it (%d of %d left) but does not breach it" % [int(w2.hp[1]), int(w2.max_hp)], w2.hp[1] > 0.0 and w2.hp[1] < w2.max_hp * Destructibles.DAMAGED)
	var w3 := _find(d, "wall", qalat, 3)
	var p3 := _through(w3, 1)
	for k in 200:
		d.round_hit(w3.box, p3[0], p3[1], "762x51")
	_check("200 rifle rounds leave a wall standing", not w3.damaged())
	var n := 0
	while w3.hp[1] > 0.0 and n < 100:
		d.round_hit(w3.boxes[0] if w3.boxes.size() == 1 else w3.box, p3[0], p3[1], "127x99")
		n += 1
	_check("a .50 cal burst breaches a bay (%d rounds)" % n, w3.hp[1] <= 0.0 and n > 10 and n < 30)


# --- 3 ----------------------------------------------------------------------------------------
func _houses(s: Settlements, d: Destructibles) -> void:
	var qalat: Vector2 = TOWN
	var h: Destructibles.Structure = null
	for i in d.count():
		var st := d.structure(i)
		var c := st.box.get_center()
		if st.kind == "house" and Vector2(c.x, c.z).distance_to(qalat) < 300.0:
			h = st
			break
	_check("there is a house", h != null)
	if h == null:
		return
	var c := h.box.get_center()
	var roof_before := s.roof_height(c.x, c.z)
	var top := Vector3(c.x, h.box.end.y, c.z)
	d.blast(top, ROCKET_R, ROCKET_D)
	_check("one rocket on a roof doesn't bring a house down", not h.fallen() and h.damaged())
	d.blast(top + Vector3(1.0, 0, 0), ROCKET_R, ROCKET_D)
	d.blast(top + Vector3(-1.0, 0, 0.5), ROCKET_R, ROCKET_D)
	_check("three rockets bring it down", h.fallen())
	var roof_after := s.roof_height(c.x, c.z)
	_check("the aircraft lands on the rubble now (roof %.1f -> %.1f, floor %.1f)" % [roof_before, roof_after, h.floor_y],
		roof_after < roof_before - 1.0 and absf(roof_after - (h.floor_y + Destructibles.RUBBLE_H)) < 0.3)
	_check("the rubble mound is a low obstacle", h.boxes.size() == 1 and h.boxes[0].end.y < h.floor_y + 1.5 and s.obstacles.has(h.boxes[0]))

	var crate := _find(d, "crate", qalat)
	_check("there is a woodpile or stall", crate != null)
	if crate:
		var cc := crate.box.get_center()
		d.blast(Vector3(cc.x + crate.box.size.x * 0.5 + 1.5, crate.floor_y, cc.z), ROCKET_R, ROCKET_D)
		_check("a rocket 1.5 m off smashes it flat (no obstacle left)", crate.fallen() and crate.boxes.is_empty())

	var fob := Vector2.ZERO
	var hesco := _find(d, "solid", fob, 1, 400.0)
	_check("the airfield's buildings are in (as never falling)", hesco != null)
	if hesco:
		var hc := hesco.box.get_center()
		d.blast(hc, ROCKET_R, 5000.0)
		_check("it doesn't fall", not hesco.damaged() and hesco.boxes.size() == 1)
		_check("but rockets burst on it", d.segment_hit(hc + Vector3(-10, 0, 0.1), hc + Vector3(10, 0, 0.1)) != Vector3.INF)


# --- 4 -----------------------------------------------------------------------------------------
func _coop(t: Terrain, host: Settlements) -> void:
	var c := TestTown.new()
	root.add_child(c)
	c.build(t)
	var hd := host.destructibles
	var cd := c.destructibles
	_check("the client's map has the same structures (%d)" % cd.count(), cd.count() == hd.count())
	var same := true
	for i in hd.count():
		var hs := hd.structure(i)
		if hs.damaged():
			cd.apply_hp(i, hs.hp)
			var cs := cd.structure(i)
			if cs.boxes != hs.boxes or cs.box != hs.box:
				same = false
	_check("after the host's hit points, every damaged structure stands (or lies) the same", same)
	cd.redraw_now()
	c.queue_free()


# --- 5 -----------------------------------------------------------------------------------------
func _cost(s: Settlements, d: Destructibles) -> void:
	var naw: Vector2 = TOWN
	var w := _find(d, "wall", naw, 3)
	var mi := s.get_node("TestTown") as MeshInstance3D
	d.redraw_now()        # what earlier hits left to draw
	var n0: int = mi.mesh.surface_get_array_len(0)
	var t0 := Time.get_ticks_usec()
	d.blast(_face(w, 1), ROCKET_R, ROCKET_D)
	var t1 := Time.get_ticks_usec()
	d.redraw_now()
	var t2 := Time.get_ticks_usec()
	var n1: int = mi.mesh.surface_get_array_len(0)
	print("   blast %d us, redraw %s %d us, %d -> %d vertices" % [t1 - t0, mi.name, t2 - t1, n0, n1])
	_check("a hit costs under 2 ms on a PC", t2 - t0 < 2000)
	_check("the ruin is drawn into the place's mesh (one draw call still)", n1 > n0 and mi.mesh.get_surface_count() == 1)


# --- 6 -----------------------------------------------------------------------------------------
func _in_game() -> void:
	var world: Node3D = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	await process_frame
	var battle: Battlefield = world.get_node("Battlefield")
	for n in [world.get_node("BlackHawk"), battle, world.get_node("AirDefense"), world.get_node("FobService")]:
		n.set_process(false)
		n.set_physics_process(false)
	var d: Destructibles = battle.destructibles
	_check("the battlefield knows what can fall", d != null)
	var men: Array[SoldierBrain] = []
	for s in battle.soldiers:
		if s.team == SoldierBrain.ENEMY and s.on_ground() and s.alive():
			men.append(s)
	_check("there are enemy fighters to test with (%d)" % men.size(), men.size() >= 3)
	if men.size() < 3:
		world.queue_free()
		return
	var qalat := MapLayout.OBJECTIVE
	var w := _find(d, "wall", qalat, 2, 300.0)
	# man A crouched 0.6 m behind the wall; man B in the open the same distance from the burst
	var across := 2 if w.axis == 0 else 0
	var burst := _face(w, 1, 1.2)
	burst.y = w.floor_y
	var a := men[0]
	var b := men[1]
	var behind := w.bay_box(1).get_center()
	behind[across] = w.bay_box(1).end[across] + 0.6
	behind.y = w.floor_y
	a.pos = behind
	a.crouched = true
	var dist := Vector2(behind.x - burst.x, behind.z - burst.z).length()
	b.pos = burst + Vector3(0, 0, 0)
	b.pos[w.axis] += dist          # along the wall, in the open on the same side as the burst
	b.pos[across] = burst[across] - 0.5
	b.crouched = true
	for m in [a, b]:
		m.health = 100.0
	battle._box_grid_n = -1
	battle._update_active()
	battle.blast_at(burst, 5.5, 125.0, burst + Vector3(0, 0, -50), "E rpg")
	print("   RPG %.1f m off: behind the wall %.0f hp left, in the open %.0f (wall bay %d/%d)" % [dist, a.health, b.health, int(w.hp[1]), int(w.max_hp)])
	_check("the wall held against the RPG", w.hp[1] > 0.0)
	_check("the man behind the wall took under half what the man in the open did", (100.0 - a.health) < (100.0 - b.health) * 0.5)

	# a house falling in on a man against its wall
	var h: Destructibles.Structure = null
	for i in d.count():
		var st := d.structure(i)
		var c := st.box.get_center()
		if st.kind == "house" and not st.damaged() and Vector2(c.x, c.z).distance_to(qalat) < 300.0:
			h = st
			break
	var man := men[2]
	var hb := h.box
	man.pos = Vector3(hb.position.x - 0.35, h.floor_y, hb.get_center().z)
	man.health = 100.0
	var top := Vector3(hb.end.x - 1.0, hb.end.y, hb.get_center().z)
	var tally_before := int(battle.tally.get("E down by collapse", 0))
	for k in 3:
		battle.blast_at(top, ROCKET_R, ROCKET_D, top + Vector3(0, 0, -300), "rockets")
	_check("three rockets on the far end of the roof bring the house down", h.fallen())
	_check("the man against its wall is down (%s, %.0f hp)" % [man.state_name(), man.health], not man.alive())
	_check("the tally counts it as the collapse", int(battle.tally.get("E down by collapse", 0)) == tally_before + 1)
	_check("the battlefield's obstacles have the rubble, not the house", battle.all_obstacles.has(h.boxes[0]) and not battle.all_obstacles.has(hb))

	# a sniper on a roof comes down with it
	var h2: Destructibles.Structure = null
	for i in d.count():
		var st := d.structure(i)
		var c2 := st.box.get_center()
		if st.kind == "house" and not st.damaged() and Vector2(c2.x, c2.z).distance_to(qalat) < 300.0 and st != h:
			h2 = st
			break
	var sn := men[1]
	sn.health = 100.0
	sn.state = SoldierBrain.State.GUARD
	sn.pos = Vector3(h2.box.get_center().x, h2.box.end.y + 0.05, h2.box.get_center().z)
	sn.perch = true
	var top2 := Vector3(h2.box.position.x + 0.5, h2.box.end.y, h2.box.position.z + 0.5)
	for k in 3:
		battle.blast_at(top2, ROCKET_R, ROCKET_D * 0.8, top2 + Vector3(0, 0, -300), "rockets")
	_check("a man on a roof that falls in is down and on the rubble (%s, y %.1f, floor %.1f)" % [sn.state_name(), sn.pos.y, h2.floor_y],
		h2.fallen() and not sn.alive() and sn.pos.y < h2.floor_y + 2.0 and not sn.perch)

	# rockets burst on walls
	var w4 := _find(d, "wall", qalat, 2, 300.0)
	var r := HeliRockets.new()
	r.ground_height = world.ground_height
	var pt := _through(w4, 1)
	var hit := r._wall_hit(pt[0], pt[1])
	_check("a rocket's step through a wall stops on its face", hit != Vector3.INF and hit.distance_to(pt[0]) < 3.0)
	r.free()
	world.queue_free()
	await process_frame
