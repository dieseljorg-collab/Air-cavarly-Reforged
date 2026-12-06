class_name Battlefield
extends Node3D
## The ground war: the squad riding in the Black Hawk's cabin, the enemy position they are
## dropped against, cover, gunfire and tracers. Each soldier's decisions are in SoldierBrain;
## this node gives the brains their world (obstacles, cover, contacts, orders) and draws them.
##
## DROP button (or B): landed with troops aboard, opens the cabin doors and the squad gets
## out both sides, regroups beside the aircraft and moves on the enemy. Landed with the cabin
## empty, it calls the squad back aboard.

const SQUAD_SIZE := 8
const PICKUP_RANGE := 400.0          # metres: soldiers this close run back when you press PICK UP
const ROPE_MIN_HEIGHT := 2.0         # fast-rope hover window, metres above the ground
const ROPE_MAX_HEIGHT := 25.0
const ROPE_MAX_DRIFT := 4.0          # m/s over the ground; more than this and nobody else goes
const ROPE_ANCHORS := [Vector3(-1.45, 1.95, 0.0), Vector3(1.45, 1.95, 0.0)]   # helicopter frame
const AID_STATION_RADIUS := 20.0     # landing this close to the pad treats the wounded aboard
const ENEMY_COUNT := 6
const SQUAD_NAMES := ["Lead", "Alpha 2", "Alpha 3", "Alpha 4", "Bravo 1", "Bravo 2", "Bravo 3", "Bravo 4"]
## Where the enemy position is, and how far the squad will walk to it from a drop.
@export var enemy_position := Vector3(10, 0, -150)
@export var objective_max_walk := 600.0

## Cabin seats in the model's frame: two rows facing out to the doors (floor at y 0.63).
const SEATS := [
	Vector3(-0.5, 0.63, -1.1), Vector3(0.5, 0.63, -1.1),
	Vector3(-0.5, 0.63, -0.35), Vector3(0.5, 0.63, -0.35),
	Vector3(-0.5, 0.63, 0.4), Vector3(0.5, 0.63, 0.4),
	Vector3(-0.5, 0.63, 1.1), Vector3(0.5, 0.63, 1.1),
]

var heli: Helicopter
var controls: TouchControls
var obstacles: Array[AABB] = []
var soldiers: Array[SoldierBrain] = []
var nodes := {}                      # brain id -> Soldier

var _cover: PackedVector3Array
var _cover_claims := {}              # cover index -> brain id
var _brain_cover := {}               # brain id -> cover index
var _contacts := [{}, {}]            # per team: enemy id -> [pos, time]
var _order := ["regroup", "guard"]
var _rally := Vector3.ZERO
var _objective := Vector3.ZERO
var _has_objective := false
var _regroup_time := 0.0
var _seat_of := {}                   # brain id -> seat index
var _drop_pending := false
var _rope_pending := false
var _roping := false
var _rope_linger := 0.0
var _ropes: Array[MeshInstance3D] = []
var _boarding := false
var _time := 0.0
var _secured_said := false
var _rng := RandomNumberGenerator.new()
var _label: Label
var _tracers: Array = []             # [node, from, to, t]
var _tracer_mesh: BoxMesh
var _tracer_mat: StandardMaterial3D


func setup(h: Helicopter, c: TouchControls, ui_layer: CanvasLayer, scan_root: Node) -> void:
	heli = h
	controls = c
	_rng.seed = 1234
	_scan_buildings(scan_root)
	_build_enemy_position()
	_build_field_cover()
	_cover = CombatMath.cover_spots(obstacles)
	_spawn_squad()
	_spawn_enemies()
	if controls:
		controls.action.connect(_on_action)
	if ui_layer:
		_label = Label.new()
		_label.position = Vector2(170, 16)    # right of the collective slider
		_label.add_theme_font_size_override("font_size", 18)
		_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.85))
		_label.add_theme_constant_override("outline_size", 5)
		ui_layer.add_child(_label)
	_tracer_mesh = BoxMesh.new()
	_tracer_mesh.size = Vector3(0.06, 0.06, 4.0)
	_tracer_mat = StandardMaterial3D.new()
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(1.0, 0.75, 0.3)
	_tracer_mesh.material = _tracer_mat


# --- scenery and spawning --------------------------------------------------------------
## Buildings already in the world (BoxMesh MeshInstances) block sight and movement too.
func _scan_buildings(root: Node) -> void:
	if root == null:
		return
	for n in root.get_children():
		var mi := n as MeshInstance3D
		if mi and mi.mesh is BoxMesh:
			var s: Vector3 = (mi.mesh as BoxMesh).size
			if s.y > 1.0:
				obstacles.append(AABB(mi.position - s * 0.5, s))


func _build_enemy_position() -> void:
	var sand := _mat(Color(0.52, 0.45, 0.3))
	var wood := _mat(Color(0.45, 0.33, 0.2))
	var wall := _mat(Color(0.55, 0.5, 0.42))
	var e := enemy_position
	# two huts
	_obstacle(e + Vector3(-12, 0, -8), Vector3(6, 3, 5), wall)
	_obstacle(e + Vector3(10, 0, -12), Vector3(7, 3.2, 6), wall)
	# a sandbag line facing south (towards the landing zone), with gaps
	_obstacle(e + Vector3(-14, 0, 6), Vector3(7, 1.1, 0.9), sand)
	_obstacle(e + Vector3(-3, 0, 8), Vector3(6, 1.1, 0.9), sand)
	_obstacle(e + Vector3(8, 0, 7), Vector3(7, 1.1, 0.9), sand)
	_obstacle(e + Vector3(18, 0, 3), Vector3(0.9, 1.1, 6), sand)
	# crates inside
	_obstacle(e + Vector3(0, 0, -3), Vector3(1.4, 1.2, 1.4), wood)
	_obstacle(e + Vector3(-5, 0, -14), Vector3(2.4, 1.2, 1.2), wood)
	_obstacle(e + Vector3(4, 0, 0), Vector3(1.2, 1.2, 2.4), wood)


## Low walls, crates and rock piles scattered between the pad and the enemy, so the squad
## has something to bound between.
func _build_field_cover() -> void:
	var stone := _mat(Color(0.42, 0.4, 0.36))
	var wood := _mat(Color(0.45, 0.33, 0.2))
	var start := Vector3(0, 0, -25)
	var end := enemy_position + Vector3(0, 0, 25)
	for i in 22:
		var t := _rng.randf()
		var p := start.lerp(end, t) + Vector3(_rng.randf_range(-35, 35), 0, _rng.randf_range(-6, 6))
		if Vector2(p.x, p.z).length() < 22.0:
			continue
		var wide := _rng.randf() < 0.6
		var size := Vector3(_rng.randf_range(3.0, 6.0), 1.1, 0.9) if wide else Vector3(1.5, 1.2, 1.5)
		if wide and _rng.randf() < 0.3:
			size = Vector3(size.z, size.y, size.x)
		_obstacle(p, size, stone if wide else wood)


func _obstacle(foot: Vector3, size: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = foot + Vector3(0, size.y * 0.5, 0)
	add_child(mi)
	obstacles.append(AABB(Vector3(foot.x - size.x * 0.5, 0, foot.z - size.z * 0.5), size))


func _mat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	return m


func _spawn_squad() -> void:
	for i in SQUAD_SIZE:
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.FRIENDLY, Vector3.ZERO)
		b.callsign = SQUAD_NAMES[i]
		b.slot = i
		b.is_leader = i == 0
		b.set_riding()
		_seat_of[b.id] = i
		_add(b)


func _spawn_enemies() -> void:
	var e := enemy_position
	var posts := [Vector3(-14, 0, 4.6), Vector3(-5, 0, 6.6), Vector3(-1, 0, 6.6), Vector3(6, 0, 5.6),
		Vector3(10, 0, 5.6), Vector3(16.5, 0, 2), Vector3(-12, 0, -4), Vector3(8, 0, -7.5)]
	for i in ENEMY_COUNT:
		var b := SoldierBrain.new(soldiers.size(), SoldierBrain.ENEMY, e + posts[i % posts.size()])
		b.callsign = "Enemy %d" % (i + 1)
		b.slot = i
		b.state = SoldierBrain.State.GUARD
		b.guard_facing = PI + _rng.randf_range(-0.6, 0.6)    # looking south, towards the pad
		b.facing = b.guard_facing
		_add(b)


func _add(b: SoldierBrain) -> void:
	soldiers.append(b)
	var s := Soldier.new(b)
	add_child(s)
	nodes[b.id] = s


# --- the world interface the brains use ------------------------------------------------
func enemies_of(team: int) -> Array:
	var out := []
	for s in soldiers:
		if s.team != team and s.alive() and s.on_ground():
			out.append(s)
	return out


func report_contact(team: int, enemy: SoldierBrain) -> void:
	_contacts[team][enemy.id] = [enemy.pos, _time]


func contacts(team: int) -> Dictionary:
	var out := {}
	var d: Dictionary = _contacts[team]
	for k in d.keys():
		var e: SoldierBrain = soldiers[k]
		if not e.alive() or _time - d[k][1] > SoldierBrain.CONTACT_MEMORY:
			d.erase(k)
			continue
		out[k] = d[k][0]
	return out


func find_cover(b: SoldierBrain, threat: Vector3, max_travel: float, closer: bool) -> Variant:
	var best := -1
	var best_score := INF
	for i in _cover.size():
		if _cover_claims.has(i) and _cover_claims[i] != b.id:
			continue
		var s := CombatMath.score_cover(_cover[i], b.pos, threat, obstacles, max_travel, closer)
		if s < best_score:
			best_score = s
			best = i
	if best < 0:
		return null
	_cover_claims[best] = b.id
	_brain_cover[b.id] = best
	return _cover[best]


func release_cover(b: SoldierBrain) -> void:
	if _brain_cover.has(b.id):
		_cover_claims.erase(_brain_cover[b.id])
		_brain_cover.erase(b.id)


## One round from `shooter` at `target`: roll the hit, suppress, and draw a tracer.
func fire(shooter: SoldierBrain, target: SoldierBrain) -> void:
	var eye := shooter.pos + Vector3(0, CombatMath.EYE_STANDING if not shooter.crouched else CombatMath.EYE_CROUCHED, 0)
	var dist := shooter.pos.distance_to(target.pos)
	var expo := CombatMath.exposure(eye, target.pos, target.crouched, obstacles)
	if target.crouched and not target.has_cover and not target.moving:
		expo *= 0.5      # down low in the open: a small target, though not a hidden one
	var p := CombatMath.hit_chance(dist, expo, shooter.moving, shooter.suppression, shooter.skill)
	var hit := _rng.randf() < p
	target.on_shot_at(shooter.pos, hit, _rng.randf_range(30.0, 45.0))
	# the shooter gives away where they are
	report_contact(target.team, shooter)
	# rounds landing close keep the target's buddies' heads down too
	for s in soldiers:
		if s != target and s.team == target.team and s.alive() and s.on_ground() and s.pos.distance_to(target.pos) < 3.0:
			s.suppression = minf(1.0, s.suppression + 0.05)
	if (shooter.id + int(_time * 10.0)) % 2 == 0:
		var to := target.pos + Vector3(0, CombatMath.CHEST_CROUCHED if target.crouched else CombatMath.CHEST_STANDING, 0)
		if not hit:
			to += Vector3(_rng.randf_range(-1.5, 1.5), _rng.randf_range(-0.6, 1.0), _rng.randf_range(-1.5, 1.5))
		var from := shooter.pos + Basis(Vector3.UP, shooter.facing) * Vector3(0.14, 0.0, -0.9) + Vector3(0, eye.y - shooter.pos.y - 0.15, 0)
		_spawn_tracer(from, to)


## One step of a door-gun round, from `a` to `b`. Hits the first soldier on the ground whose body
## the step passes through (a 0.35 m thick column, lower when crouched), puts the heads down of
## anyone it passes close to, and stops on walls, crates and buildings. Returns true if it hit.
func bullet_step(a: Vector3, b: Vector3) -> bool:
	var stop := false
	for box in obstacles:
		if CombatMath.segment_hits_box(a, b, box):
			stop = true
			break
	var seg := b - a
	var len2 := seg.length_squared()
	if len2 < 1e-6:
		return stop
	for s in soldiers:
		if not s.alive() or not s.on_ground():
			continue
		var top := CombatMath.EYE_CROUCHED + 0.15 if s.crouched else CombatMath.EYE_STANDING + 0.15
		# closest point of the step to the soldier's centre line
		var c := s.pos + Vector3(0, top * 0.5, 0)
		var t := clampf((c - a).dot(seg) / len2, 0.0, 1.0)
		var p := a + seg * t
		var flat := Vector2(p.x - s.pos.x, p.z - s.pos.z).length()
		if flat < 0.35 and p.y > s.pos.y and p.y < s.pos.y + top:
			s.on_shot_at(heli.global_position, true, _rng.randf_range(45.0, 70.0))
			return true
		if flat < 3.0 and p.y < s.pos.y + top + 2.0:
			s.suppression = minf(1.0, s.suppression + 0.08)
	return stop


func order(team: int) -> String:
	return _order[team]


## Where this soldier should be in the formation right now.
func formation_anchor(b: SoldierBrain) -> Vector3:
	var lead := leader(b.team)
	if _order[b.team] == "advance" and lead:
		var f := (_objective - lead.pos)
		f.y = 0.0
		f = f.normalized() if f.length() > 0.1 else Vector3.FORWARD
		if b == lead:
			return _objective
		var right := f.cross(Vector3.UP)
		var k := _rank(b)
		var side := -1.0 if k % 2 == 1 else 1.0
		var rank := float((k + 1) / 2)
		return lead.pos - f * rank * 3.5 + right * side * rank * 3.5
	# regroup: a ring around the rally point, leader in the middle
	if b == lead:
		return _rally
	var k2 := _rank(b)
	var a := TAU * float(k2) / float(maxi(1, _alive_on_ground(b.team) - 1))
	return _rally + Vector3(sin(a), 0, cos(a)) * 4.0


func leader(team: int) -> SoldierBrain:
	for s in soldiers:
		if s.team == team and s.alive() and s.on_ground():
			return s
	return null


## Position among the living teammates on the ground (0 = leader).
func _rank(b: SoldierBrain) -> int:
	var k := 0
	for s in soldiers:
		if s == b:
			return k
		if s.team == b.team and s.alive() and s.on_ground():
			k += 1
	return k


func _alive_on_ground(team: int) -> int:
	var n := 0
	for s in soldiers:
		if s.team == team and s.alive() and s.on_ground():
			n += 1
	return n


func movers(team: int) -> int:
	var n := 0
	for s in soldiers:
		if s.team == team and s.state == SoldierBrain.State.TAKE_COVER:
			n += 1
	return n


func team_size(team: int) -> int:
	return _alive_on_ground(team)


## Just outside the cabin door on the soldier's seat side.
func door_point(b: SoldierBrain) -> Vector3:
	var side := -1.0 if b.slot % 2 == 0 else 1.0
	var p := heli.global_transform * Vector3(side * 2.2, 0, 0.0)
	p.y = 0.0
	return p


# --- DROP / BOARD ------------------------------------------------------------------------
func _unhandled_key_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k and k.pressed and not k.echo and k.physical_keycode == KEY_B and controls:
		controls.action.emit("drop")


func _on_action(id: String) -> void:
	if id == "drop":
		request_drop()


func aboard() -> int:
	var n := 0
	for s in soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state == SoldierBrain.State.RIDING:
			n += 1
	return n


## Riders who can get out and fight (the wounded stay in the cabin).
func fit_aboard() -> int:
	var n := 0
	for s in soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state == SoldierBrain.State.RIDING and not s.wounded:
			n += 1
	return n


## Friendlies on the ground that a pickup here would reach: [fit, wounded].
func in_pickup_range() -> Array:
	var fit := 0
	var hurt := 0
	for s in soldiers:
		if s.team != SoldierBrain.FRIENDLY or not s.on_ground() or s.is_dead():
			continue
		if s.pos.distance_to(heli.global_position) > PICKUP_RANGE:
			continue
		if s.state == SoldierBrain.State.WOUNDED:
			hurt += 1
		else:
			fit += 1
	return [fit, hurt]


## DROP / PICK UP button: landed with fit troops aboard, they get out; otherwise everyone on the
## ground within PICKUP_RANGE runs back and boards, carrying their wounded, wherever you landed.
func request_drop() -> void:
	if _boarding:
		_say("WAITING FOR %d TO BOARD" % _count_state(SoldierBrain.State.BOARD), 2.0)
		return
	if fit_aboard() > 0:
		if _roping or _rope_pending:
			_say("FAST-ROPING: HOLD THE HOVER", 2.0)
			return
		if not heli.is_landed():
			var why := hover_problem()
			if why != "":
				_say(why, 2.5)
				return
			heli.set_cabin_doors(true)
			_rope_pending = true
			_say("ROPES OUT: HOLD THE HOVER", 2.5)
			return
		heli.set_cabin_doors(true)
		_drop_pending = true
		_say("DOORS OPEN: TROOPS OUT", 2.0)
		return
	if not heli.is_landed():
		_say("LAND NEAR THE SQUAD TO PICK THEM UP", 2.0)
		return
	var runners: Array = []
	var hurt: Array = []
	for s in soldiers:
		if s.team != SoldierBrain.FRIENDLY or not s.on_ground() or s.is_dead():
			continue
		if s.pos.distance_to(heli.global_position) > PICKUP_RANGE:
			continue
		if s.state == SoldierBrain.State.WOUNDED:
			hurt.append(s)
		else:
			s.start_board()
			release_cover(s)
			runners.append(s)
	if runners.is_empty():
		_say("NO TROOPS WITHIN %d M" % int(PICKUP_RANGE) if hurt.is_empty() else "NOBODY LEFT TO CARRY THE WOUNDED", 2.5)
		return
	# each wounded soldier gets the nearest free buddy
	var carried := 0
	for w in hurt:
		var best: SoldierBrain = null
		for r in runners:
			if r.carrying == null and (best == null or r.pos.distance_to(w.pos) < best.pos.distance_to(w.pos)):
				best = r
		if best:
			best.carry(w)
			carried += 1
	heli.set_cabin_doors(true)
	_boarding = true
	_say("PICKUP: %d COMING%s" % [runners.size(), "" if carried == 0 else ", CARRYING %d WOUNDED" % carried], 2.5)


## Why we can't fast-rope right now ("" = we can): too high, too low or drifting.
func hover_problem() -> String:
	var h: float = heli.fm.pos.y - heli.fm.ground_height.call(heli.fm.pos)
	var v := heli.fm.vel
	if h > ROPE_MAX_HEIGHT:
		return "TOO HIGH TO FAST-ROPE: DESCEND BELOW %d M" % int(ROPE_MAX_HEIGHT)
	if h < ROPE_MIN_HEIGHT:
		return "LAND OR CLIMB TO %d M TO FAST-ROPE" % int(ROPE_MIN_HEIGHT)
	if Vector2(v.x, v.z).length() > ROPE_MAX_DRIFT or absf(v.y) > 2.0:
		return "HOLD A STEADY HOVER TO FAST-ROPE"
	return ""


func _start_fast_rope() -> void:
	var per_side := [0, 0]
	for s in soldiers:
		if s.team != SoldierBrain.FRIENDLY or s.state != SoldierBrain.State.RIDING or s.wounded:
			continue
		var seat: Vector3 = SEATS[_seat_of[s.id]]
		var side := signf(seat.x)
		var i := 0 if side < 0 else 1
		var path: Array[Vector3] = [Vector3(side * 0.85, 0.63, clampf(seat.z, -0.5, 0.5)), Vector3(side * 1.3, 0.63, 0.0)]
		s.pos = heli.global_transform * seat
		s.exit_frame = heli.global_transform
		s.start_fast_rope(path, ROPE_ANCHORS[i], 0.3 + per_side[i] * 1.4)
		per_side[i] += 1
	_roping = true
	_set_rally()


## Every frame while roping: soldiers follow the drifting helicopter; if the hover is lost,
## the ones not on a rope yet sit back down.
func _update_fast_rope(dt: float) -> void:
	if _rope_pending and heli.cabin_doors_open() > 0.85:
		_rope_pending = false
		if hover_problem() == "":
			_start_fast_rope()
		else:
			_say("HOVER LOST: NOBODY WENT", 2.0)
	var on_ropes := 0
	var waiting := 0
	var lost := hover_problem() != "" or heli.is_landed() or heli.fm.crashed
	for s in soldiers:
		if s.state != SoldierBrain.State.DISMOUNT or not s.fast_rope:
			continue
		s.exit_frame = heli.global_transform
		if s.exit_delay > 0.0:
			s.pos = heli.global_transform * (SEATS[_seat_of[s.id]] as Vector3)   # still in the seat
		if s.can_cancel_exit():
			if lost and not heli.is_landed():
				s.set_riding()
				waiting += 1
				continue
		on_ropes += 1
	if waiting > 0:
		_say("HOVER LOST: %d STAYED ABOARD" % waiting, 2.5)
	if _roping and on_ropes == 0:
		_roping = false
		_rope_linger = 1.5
	_rope_linger -= dt
	_draw_ropes(_roping or _rope_pending or _rope_linger > 0.0)


func _draw_ropes(show: bool) -> void:
	if _ropes.is_empty():
		var m := StandardMaterial3D.new()
		m.albedo_color = Color(0.12, 0.1, 0.08)
		for a in ROPE_ANCHORS:
			var mi := MeshInstance3D.new()
			var cm := CylinderMesh.new()
			cm.top_radius = 0.035
			cm.bottom_radius = 0.035
			cm.height = 1.0
			cm.radial_segments = 6
			cm.material = m
			mi.mesh = cm
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(mi)
			_ropes.append(mi)
	for i in _ropes.size():
		var r := _ropes[i]
		r.visible = show and not heli.is_landed()
		if not r.visible:
			continue
		var top: Vector3 = heli.global_transform * ROPE_ANCHORS[i]
		var len := maxf(top.y, 0.1)
		r.global_transform = Transform3D(Basis().scaled(Vector3(1, len, 1)), Vector3(top.x, top.y * 0.5, top.z))


func _count_state(st: int) -> int:
	var n := 0
	for s in soldiers:
		if s.team == SoldierBrain.FRIENDLY and s.state == st:
			n += 1
	return n


func _start_dismount() -> void:
	var x := heli.global_transform
	var per_side := [0, 0]
	for s in soldiers:
		if s.team != SoldierBrain.FRIENDLY or s.state != SoldierBrain.State.RIDING or s.wounded:
			continue
		var seat: Vector3 = SEATS[_seat_of[s.id]]
		var side := signf(seat.x)
		var z := clampf(seat.z, -0.5, 0.5)
		var path: Array[Vector3] = [
			x * Vector3(side * 0.85, 0.63, z),
			x * Vector3(side * 1.3, 0.63, z),
			x * Vector3(side * 2.3, 0.0, z + 0.3),
		]
		path[2].y = 0.0
		var k: int = per_side[0 if side < 0 else 1]
		per_side[0 if side < 0 else 1] = k + 1
		s.pos = x * seat
		s.start_dismount(path, 0.2 + k * 0.6)
	_set_rally()


## Rally beside the aircraft (on the ground below it), towards the objective if one is in reach.
func _set_rally() -> void:
	_has_objective = heli.global_position.distance_to(enemy_position) < objective_max_walk and _enemies_left() > 0
	_objective = enemy_position + Vector3(0, 0, 30)
	var away := heli.global_transform.basis.x
	if _has_objective:
		var d := enemy_position - heli.global_position
		d.y = 0
		away = d.normalized()
	away.y = 0
	_rally = heli.global_position + away.normalized() * 14.0
	_rally.y = 0.0
	_rally = CombatMath.push_out(_rally, obstacles, 1.0)
	_order[SoldierBrain.FRIENDLY] = "regroup"
	_regroup_time = 0.0
	_secured_said = false


func _enemies_left() -> int:
	var n := 0
	for s in soldiers:
		if s.team == SoldierBrain.ENEMY and s.alive():
			n += 1
	return n


# --- frame update ------------------------------------------------------------------------
func _physics_process(dt: float) -> void:
	if heli == null:
		return
	_time += dt
	if _drop_pending and heli.cabin_doors_open() > 0.85:
		_drop_pending = false
		_start_dismount()
	if heli.fm.crashed:
		for s in soldiers:
			if s.state == SoldierBrain.State.RIDING:
				s.on_shot_at(heli.global_position, true, 999.0)
	_update_boarding()
	_update_fast_rope(dt)
	_treat_wounded()
	_update_orders(dt)
	for s in soldiers:
		s.update(dt, self)
		if not s.alive():
			release_cover(s)


func _update_boarding() -> void:
	if not _boarding:
		return
	var landed := heli.is_landed() and heli.cabin_doors_open() > 0.85
	var still := 0
	var left_behind := 0
	for s in soldiers:
		if s.state != SoldierBrain.State.BOARD:
			continue
		if not heli.is_landed():
			s.abort_board()                         # the aircraft left without them
			left_behind += 1
			continue
		still += 1
		if landed and s.pos.distance_to(door_point(s)) < 0.8:
			var w: SoldierBrain = s.carrying
			s.set_riding()
			if w and w.carried_by == s:
				w.set_riding()
	if left_behind > 0:
		var lead := leader(SoldierBrain.FRIENDLY)
		if lead:
			_hold(lead.pos)
		_say("%d LEFT BEHIND" % left_behind, 2.5)
	if still == 0:
		_boarding = false
		if aboard() > 0 and heli.is_landed():
			_say("%d ABOARD: DOORS CLOSING" % aboard(), 2.0)
			heli.set_cabin_doors(false)


## Landing back on the pad (the aid station) with wounded aboard gets them treated.
func _treat_wounded() -> void:
	if not heli.is_landed() or Vector2(heli.global_position.x, heli.global_position.z).length() > AID_STATION_RADIUS:
		return
	var n := 0
	for s in soldiers:
		if s.state == SoldierBrain.State.RIDING and s.wounded:
			s.heal()
			n += 1
	if n > 0:
		_say("%d WOUNDED TREATED: BACK IN THE FIGHT" % n, 3.0)


func _update_orders(dt: float) -> void:
	var f := SoldierBrain.FRIENDLY
	if _order[f] == "regroup":
		_regroup_time += dt
		var all_there := true
		var n := 0
		for s in soldiers:
			if s.team != f or not s.alive() or not s.on_ground():
				continue
			n += 1
			if s.state != SoldierBrain.State.REGROUP or s.pos.distance_to(formation_anchor(s)) > 2.5:
				all_there = false
		if n > 0 and _has_objective and _enemies_left() > 0 and (all_there or _regroup_time > 15.0) and _regroup_time > 3.0:
			_order[f] = "advance"
			_say("SQUAD MOVING OUT", 2.0)
	elif _order[f] == "advance":
		var lead := leader(f)
		if lead and lead.pos.distance_to(_objective) < 4.0 and contacts(f).is_empty():
			# reached the objective with nobody around: hold there, or push on if enemies are left
			if _enemies_left() > 0:
				_objective = enemy_position
				if lead.pos.distance_to(enemy_position) < 6.0:
					_hold(enemy_position)
			else:
				_hold(lead.pos)
	if _enemies_left() == 0 and not _secured_said and _alive_on_ground(f) > 0:
		_secured_said = true
		_say("AREA SECURE: land and press DROP to pick up the squad", 5.0)
		_hold(leader(f).pos)


func _hold(at: Vector3) -> void:
	_rally = at
	_order[SoldierBrain.FRIENDLY] = "regroup"
	_has_objective = _enemies_left() > 0 and at.distance_to(enemy_position) < objective_max_walk
	_regroup_time = 0.0


func _process(dt: float) -> void:
	if heli == null:
		return
	var x := heli.global_transform
	for s in soldiers:
		var node: Soldier = nodes[s.id]
		if s.state == SoldierBrain.State.RIDING:
			var seat: Vector3 = SEATS[_seat_of[s.id]]
			# face out of the nearer door
			var b := Basis(Vector3.UP, PI * 0.5 if seat.x < 0 else -PI * 0.5)
			node.sync(dt, x * Transform3D(b, seat), true)
		else:
			node.sync(dt, Transform3D.IDENTITY, false)
	_update_tracers(dt)
	_update_label()


func _spawn_tracer(from: Vector3, to: Vector3) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _tracer_mesh
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	_tracers.append([mi, from, to, 0.0])
	if _tracers.size() > 60:
		(_tracers[0][0] as Node).queue_free()
		_tracers.remove_at(0)


func _update_tracers(dt: float) -> void:
	var i := 0
	while i < _tracers.size():
		var tr: Array = _tracers[i]
		var from: Vector3 = tr[1]
		var to: Vector3 = tr[2]
		var len := from.distance_to(to)
		tr[3] = float(tr[3]) + dt * 350.0
		var d: float = tr[3]
		var mi: MeshInstance3D = tr[0]
		if d > len + 3.0 or len < 0.5:
			mi.queue_free()
			_tracers.remove_at(i)
			continue
		var dir := (to - from) / len
		var head := from + dir * minf(d, len)
		mi.global_transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.99 else Vector3.RIGHT), head - dir * 1.5)
		i += 1


func _update_label() -> void:
	# the button says what it will do
	if controls:
		controls.labels["drop"] = ("DROP TROOPS" if heli.is_landed() else "FAST ROPE") if fit_aboard() > 0 else "PICK UP"
	if _label == null:
		return
	var ground := 0
	var down := 0
	var hurt_ground := 0
	var hurt_aboard := 0
	var states := {}
	for s in soldiers:
		if s.team != SoldierBrain.FRIENDLY:
			continue
		if s.is_dead():
			down += 1
		elif s.state == SoldierBrain.State.RIDING:
			if s.wounded:
				hurt_aboard += 1
		elif s.state == SoldierBrain.State.WOUNDED:
			hurt_ground += 1
		else:
			ground += 1
			states[s.state_name()] = states.get(s.state_name(), 0) + 1
	var lines := PackedStringArray()
	lines.append("SQUAD  %d aboard   %d on the ground   %d wounded   %d dead" % [aboard(), ground, hurt_ground + hurt_aboard, down])
	if not states.is_empty():
		var parts := PackedStringArray()
		for k in states:
			parts.append("%s %d" % [k, states[k]])
		lines.append("       " + ", ".join(parts))
	lines.append("ENEMY  %d left   (%d m %s)" % [_enemies_left(), int(heli.global_position.distance_to(enemy_position)), _compass(enemy_position - heli.global_position)])
	if heli.is_landed() and not _boarding:
		if fit_aboard() > 0:
			lines.append("Press DROP TROOPS (B) to put the squad down")
		else:
			var r := in_pickup_range()
			if r[0] > 0:
				lines.append("Press PICK UP (B): %d in range%s" % [r[0], "" if r[1] == 0 else ", %d wounded" % r[1]])
	elif fit_aboard() > 0 and not heli.is_landed() and not _roping and not _rope_pending:
		var why := hover_problem()
		lines.append("FAST ROPE (B): ready" if why == "" else "Fast rope: " + why.to_lower())
	if hurt_aboard > 0:
		lines.append("%d wounded aboard: land on the pad to treat them" % hurt_aboard)
	_label.text = "\n".join(lines)


func _compass(d: Vector3) -> String:
	var deg := fposmod(rad_to_deg(atan2(d.x, -d.z)), 360.0)
	return ["N", "NE", "E", "SE", "S", "SW", "W", "NW"][int(round(deg / 45.0)) % 8]


func _say(text: String, seconds: float) -> void:
	if controls:
		controls.show_message(text, seconds)
	else:
		print("[battlefield] ", text)
