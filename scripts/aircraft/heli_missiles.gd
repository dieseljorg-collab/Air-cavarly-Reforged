class_name HeliMissiles
extends Node3D
## Wire-guided anti-tank missiles (the Gazelle's four HOT). SACLOS, as on the real one: the
## missile flies down the sight line and the crew keep the sight on the target until it hits.
## In the game the sight is the aircraft's nose (the gunsight in the middle of the screen), so
## the pilot steers the missile by holding the nose on the target. Turn more than WIRE_ANGLE
## away from the missile, or let it pass MAX_RANGE, and the wire breaks: it flies on unguided.
##
## Fired from the gunner sight (target_point gives a point), a missile instead flies straight to
## the sight's laser dot and follows it as the gunner moves the crosshair; if the gunner leaves
## the sight it keeps going for the last dot.
##
## Lives in world space (top_level). world.gd wires `ground_height`, `blast` (Battlefield.blast_at)
## and `hit_test` (Battlefield.bullet_step: vehicles, soldiers, walls).

signal fired(at: Vector3)
signal exploded(at: Vector3)

## True while `fired` is sent for another player's missile (fire_copy).
var copying := false

const EJECT_SPEED := 20.0       # m/s out of the tube
const BOOST_ACCEL := 180.0      # m/s^2 for BOOST_TIME (the booster), then the sustainer
const BOOST_TIME := 0.9
const SUSTAIN_ACCEL := 25.0
const BURN_TIME := 17.0
const CRUISE_SPEED := 250.0     # the sustainer holds about this
const DRAG := 0.0004            # 1/m
const TURN_RATE := 0.9          # rad/s the fins can turn it
const GAIN := 2.2               # how hard it steers back onto the sight line
const MAX_RANGE := 4000.0       # wire length
const WIRE_ANGLE := 30.0        # deg off the nose where the guidance loses the missile
const MAX_LIFE := 20.0
const RELOAD := 1.5
const BLAST_RADIUS := 7.0
const BLAST_DAMAGE := 520.0     # HEAT warhead: kills any vehicle in the game

var ground_height: Callable = func(_p: Vector3) -> float: return 0.0
## (at, radius, damage, from) -> void
var blast: Callable
## (from, to) -> bool: true stops the missile there (it hit something)
var hit_test: Callable
## (from, to, damage) -> bool: true when the step strikes an enemy aircraft (its warhead goes off
## on the hit zones there: Battlefield.missile_air_step). Checked before `hit_test`.
var air_hit: Callable
## () -> Vector3: the gunner sight's laser dot, or Vector3.INF when the sight is not in use.
var target_point: Callable

const POINT_TURN_RATE := 2.4    # rad/s when flying to the sight's dot (it steers harder)
const POINT_GAIN := 4.0

## Per-missile numbers that differ from the HOT's (the constants above): AircraftDef.missile_kind.
## The Mi-24A's 9M17M Falanga-M (AT-2 Swatter) is radio-command guided, slower, steers more lazily
## and is bigger; there is no wire to break, but the guidance still loses it off the sight line.
const KINDS := {
	"hot": {"label": "HOT"},
	"falanga": {"label": "ATGM", "cruise_speed": 200.0, "boost_accel": 120.0, "boost_time": 1.1, "sustain_accel": 18.0,
		"burn_time": 20.0, "turn_rate": 0.7, "max_range": 4000.0, "wire_angle": 25.0, "reload": 2.0,
		"max_life": 24.0, "blast_radius": 7.0, "blast_damage": 520.0, "radius": 0.071, "length": 1.16},
	# 9M120 Ataka (Mi-35M): radio-command, supersonic (~400 m/s cruise), 6 km
	"ataka": {"label": "ATAKA", "cruise_speed": 400.0, "boost_accel": 240.0, "boost_time": 1.5, "sustain_accel": 40.0,
		"burn_time": 10.0, "turn_rate": 1.1, "max_range": 6000.0, "wire_angle": 30.0, "reload": 1.5,
		"max_life": 20.0, "blast_radius": 7.5, "blast_damage": 600.0, "radius": 0.065, "length": 1.83},
	# 9M114 Shturm (Mi-24V): the Ataka's forerunner, radio-command, ~400 m/s, 5 km
	"shturm": {"label": "SHTURM", "cruise_speed": 390.0, "boost_accel": 230.0, "boost_time": 1.5, "sustain_accel": 35.0,
		"burn_time": 9.0, "turn_rate": 1.0, "max_range": 5000.0, "wire_angle": 30.0, "reload": 2.5,
		"max_life": 18.0, "blast_radius": 7.0, "blast_damage": 560.0, "radius": 0.065, "length": 1.6},
	# BGM-71 TOW (AH-1F): wire-guided from the gunner's sight, ~280 m/s at burnout, 3,750 m of wire
	"tow": {"label": "TOW", "cruise_speed": 270.0, "boost_accel": 190.0, "boost_time": 1.5, "sustain_accel": 0.0,
		"burn_time": 1.6, "turn_rate": 0.8, "max_range": 3750.0, "wire_angle": 30.0, "reload": 2.5,
		"max_life": 22.0, "blast_radius": 7.0, "blast_damage": 580.0, "radius": 0.076, "length": 1.45},
	# AGM-114 Hellfire (AH-64): laser-homing on the sight's spot, fast (~425 m/s), 8 km, no wire
	"hellfire": {"label": "HELLFIRE", "cruise_speed": 425.0, "boost_accel": 260.0, "boost_time": 1.6, "sustain_accel": 75.0,
		"burn_time": 9.0, "turn_rate": 1.4, "max_range": 8000.0, "wire_angle": 60.0, "reload": 1.0,
		"max_life": 26.0, "blast_radius": 8.0, "blast_damage": 650.0, "radius": 0.089, "length": 1.63},
	# AGM-65 Maverick (A-10): sees its vehicle itself, fire and forget
	"agm65": {"label": "MAVERICK", "cruise_speed": 330.0, "boost_accel": 160.0, "boost_time": 1.2, "sustain_accel": 30.0,
		"burn_time": 6.0, "turn_rate": 1.4, "max_range": 9000.0, "wire_angle": 60.0, "reload": 0.8,
		"max_life": 32.0, "blast_radius": 9.0, "blast_damage": 900.0, "radius": 0.15, "length": 2.49},
	# Kh-29T (Su-24M): the Soviet one of that kind, twice as heavy, 317 kg of warhead
	"kh29": {"label": "KH-29T", "cruise_speed": 400.0, "boost_accel": 150.0, "boost_time": 1.6, "sustain_accel": 35.0,
		"burn_time": 6.0, "turn_rate": 1.2, "max_range": 10000.0, "wire_angle": 60.0, "reload": 0.8,
		"max_life": 32.0, "blast_radius": 14.0, "blast_damage": 1500.0, "radius": 0.2, "length": 3.8},
}

var heli: Node3D
var def: AircraftDef
var cruise_speed := CRUISE_SPEED
var boost_accel := BOOST_ACCEL
var boost_time := BOOST_TIME
var sustain_accel := SUSTAIN_ACCEL
var burn_time := BURN_TIME
var turn_rate := TURN_RATE
var max_range := MAX_RANGE
var wire_angle := WIRE_ANGLE
var reload := RELOAD
var max_life := MAX_LIFE
var blast_radius := BLAST_RADIUS
var blast_damage := BLAST_DAMAGE
var left := 0
var _cooldown := 0.0
var _next := 0
var _missiles: Array[Dictionary] = []
var _mesh: CapsuleMesh
## The model's missiles on the rails (def.missile_nodes), null where the model has none.
var _rail_nodes: Array[Node3D] = []
var _flame_mat: StandardMaterial3D


func setup(h: Node3D, d: AircraftDef) -> void:
	heli = h
	def = d
	top_level = true
	var k: Dictionary = KINDS.get(d.missile_kind if d else "", {})
	cruise_speed = k.get("cruise_speed", CRUISE_SPEED)
	boost_accel = k.get("boost_accel", BOOST_ACCEL)
	boost_time = k.get("boost_time", BOOST_TIME)
	sustain_accel = k.get("sustain_accel", SUSTAIN_ACCEL)
	burn_time = k.get("burn_time", BURN_TIME)
	turn_rate = k.get("turn_rate", TURN_RATE)
	max_range = k.get("max_range", MAX_RANGE)
	wire_angle = k.get("wire_angle", WIRE_ANGLE)
	reload = k.get("reload", RELOAD)
	max_life = k.get("max_life", MAX_LIFE)
	blast_radius = k.get("blast_radius", BLAST_RADIUS)
	blast_damage = k.get("blast_damage", BLAST_DAMAGE)
	_mesh = CapsuleMesh.new()
	_mesh.radius = k.get("radius", 0.075)
	_mesh.height = k.get("length", 1.3)
	_mesh.radial_segments = 8
	_mesh.rings = 1
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.42, 0.45, 0.36)
	_mesh.material = body
	_flame_mat = StandardMaterial3D.new()
	_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_mat.albedo_color = Color(1.0, 0.85, 0.55)
	_flame_mat.emission_enabled = true
	_flame_mat.emission = Color(1.0, 0.7, 0.35)
	_flame_mat.emission_energy_multiplier = 10.0
	_rail_nodes.clear()
	var model: Node3D = h.get("model") if h else null
	for n in (d.missile_nodes if d else []):
		_rail_nodes.append(model.find_child(n, true, false) as Node3D if model else null)
	rearm()


func rearm() -> void:
	left = def.missile_muzzles.size() if def else 0
	_next = 0
	for n in _rail_nodes:
		if n:
			n.visible = true


## The weapon button's name.
func label() -> String:
	return str(KINDS.get(def.missile_kind if def else "", {}).get("label", "HOT"))


func has_missiles() -> bool:
	return def != null and not def.missile_muzzles.is_empty()


func in_flight() -> int:
	return _missiles.size()


## The newest missile in the air, for the sight: "" when none.
func status() -> String:
	if _missiles.is_empty():
		return ""
	var m: Dictionary = _missiles[_missiles.size() - 1]
	return "MSL %4.1f S  %s" % [float(m.t), "GUIDED" if m.wire else "LOST"]


## The sight line: from the aircraft's nose straight ahead (world).
func sight() -> Array:
	var xf := heli.global_transform
	return [xf * (def.aim_point + Vector3(0, 0, -1.5)), (-xf.basis.z).normalized()]


## Fires the next missile. Returns "" or why nothing was fired (for the HUD).
## `track` () -> Vector3: a missile that sees its target by itself (the Maverick) flies to that point all the way.
func fire(track := Callable()) -> String:
	if not has_missiles():
		return "NO MISSILES"
	if left <= 0:
		return "MISSILES EMPTY"
	if _cooldown > 0.0:
		return ""
	_cooldown = reload
	left -= 1
	var xf := heli.global_transform
	var slot := _next % def.missile_muzzles.size()
	var m: Vector3 = def.missile_muzzles[slot]
	_next += 1
	# the missile leaves its rail: hide the one on the model
	var rail := _rail_nodes[slot] if slot < _rail_nodes.size() else null
	if rail:
		rail.visible = false
	var p := xf * m
	var vel: Vector3 = heli.get("fm").vel if heli.get("fm") else Vector3.ZERO
	var fwd := (-xf.basis.z).normalized()
	var node: Node3D
	var flame: MeshInstance3D
	if rail and def.plane:
		node = FlyingMissile.of(rail)
		flame = node.get_node("Flame")
	else:
		node = MeshInstance3D.new()
		(node as MeshInstance3D).mesh = _mesh
		flame = MeshInstance3D.new()
		var fm := SphereMesh.new()
		fm.radius = 0.11
		fm.height = 0.36
		fm.material = _flame_mat
		flame.mesh = fm
		flame.position = Vector3(0, -0.72, 0)
		node.add_child(flame)
	add_child(node)
	node.global_position = p
	var tp: Vector3 = track.call() if track.is_valid() else _sight_point()
	_missiles.append({"track": track, "pos": p, "vel": vel + fwd * EJECT_SPEED, "t": 0.0, "wire": true, "start": p,
		"node": node, "flame": flame, "point": tp, "to_point": tp != Vector3.INF})
	fired.emit(p)
	return ""


## A missile another player fired from this aircraft: drawn flying to `track`'s point, harmless. It
## goes when the real one does (end_copy). `left` stays: a gunner's shots are counted by CoopCrew.
func fire_copy(track: Callable) -> void:
	if not has_missiles():
		return
	var had := left
	left = maxi(left, 1)
	_cooldown = 0.0
	copying = true
	fire(track)
	copying = false
	left = had
	_missiles[-1]["copy"] = true


## The real missile went off at `at`: its copy goes too.
func end_copy(at: Vector3) -> void:
	for i in _missiles.size():
		if _missiles[i].has("copy") and (_missiles[i].pos as Vector3).distance_to(at) < 150.0:
			(_missiles[i].node as Node).queue_free()
			_missiles.remove_at(i)
			return


## How many of our own (not copies) are in the air.
func guided() -> int:
	return _missiles.filter(func(m: Dictionary) -> bool: return not m.has("copy")).size()


## Where the missiles are being guided to: the sight's dot, or far down the sight line.
func aim_at() -> Vector3:
	var p := _sight_point()
	var s := sight()
	return p if p != Vector3.INF else (s[0] as Vector3) + (s[1] as Vector3) * max_range


## `n` left in the tubes: loaded again at the base when that is more than we had.
func set_left(n: int) -> void:
	if n > left:
		rearm()
	left = clampi(n, 0, def.missile_muzzles.size())


func _sight_point() -> Vector3:
	if target_point.is_valid():
		return target_point.call()
	return Vector3.INF


func _physics_process(dt: float) -> void:
	step(dt)


func step(dt: float) -> void:
	_cooldown = maxf(_cooldown - dt, 0.0)
	var i := 0
	while i < _missiles.size():
		var m := _missiles[i]
		m.t += dt
		var v: Vector3 = m.vel
		var speed := v.length()
		var dir := v / maxf(speed, 0.001)
		if m.to_point:
			# fly to the sight's laser dot, following it while the gunner moves it
			var tp: Vector3 = m.track.call() if (m.track as Callable).is_valid() else _sight_point()
			if tp != Vector3.INF:
				m.point = tp
			var want: Vector3 = ((m.point as Vector3) - (m.pos as Vector3)).normalized()
			var ang := dir.angle_to(want)
			if m.t > 0.15 and ang > 0.0001:
				var axis := dir.cross(want)
				if axis.length_squared() > 1e-8:
					dir = dir.rotated(axis.normalized(), minf(minf(ang * POINT_GAIN, POINT_TURN_RATE) * dt, ang))
				v = dir * speed
			if (m.pos as Vector3).distance_to(m.start) > max_range + 500.0:
				m.to_point = false
				m.wire = false
		# guidance: steer towards a point a little further down the sight line than the missile
		elif m.wire and heli and is_instance_valid(heli):
			var s := sight()
			var o: Vector3 = s[0]
			var los: Vector3 = s[1]
			var mp: Vector3 = m.pos
			var along: float = (mp - o).dot(los)
			# (judged once it is well out: tubes far out on the wingtips start a few metres off the line)
			var off: float = rad_to_deg(los.angle_to(mp - o)) if along > 60.0 else 0.0
			if along > max_range or off > wire_angle or bool(heli.get("fm").crashed if heli.get("fm") else false):
				m.wire = false
			else:
				var aim := o + los * (maxf(along, 0.0) + maxf(speed, 60.0) * 0.6)
				var want: Vector3 = (aim - mp).normalized()
				var turn := minf(dir.angle_to(want) * GAIN, turn_rate) * dt
				if dir.angle_to(want) > 0.0001:
					var axis := dir.cross(want)
					if axis.length_squared() > 1e-8:
						dir = dir.rotated(axis.normalized(), minf(turn, dir.angle_to(want)))
				v = dir * speed
		# motor: booster, then the sustainer holds the cruise speed; gravity always
		var thrust := 0.0
		if m.t < boost_time:
			thrust = boost_accel
		elif m.t < burn_time and speed < cruise_speed:
			thrust = sustain_accel + (cruise_speed - speed) * 2.0
		else:
			(m.flame as Node3D).visible = m.t < burn_time
		v = Ballistics.step_velocity(v, DRAG, dt, thrust)
		# a guided missile holds its height against gravity (the guidance flies it, not a ballistic arc)
		if m.wire:
			v += Vector3.UP * Ballistics.GRAVITY * dt
		var prev: Vector3 = m.pos
		var np: Vector3 = prev + v * dt
		var g: float = ground_height.call(np)
		var hit := np.y <= g
		if hit:
			# where along the step it met the ground (a step is ~8 m at the 30 Hz battery-saver rate)
			var above := prev.y - float(ground_height.call(prev))
			var f := clampf(above / maxf(above - (np.y - g), 0.001), 0.0, 1.0)
			np = prev.lerp(np, f)
			np.y = ground_height.call(np)
		var copy: bool = m.has("copy")
		if not hit and not copy and air_hit.is_valid() and m.t > 0.3 and air_hit.call(prev, np, blast_damage):
			hit = true
		if not hit and not copy and hit_test.is_valid() and m.t > 0.3 and hit_test.call(prev, np):
			hit = true
		if hit or m.t > max_life:
			if hit and not copy:
				if blast.is_valid():
					blast.call(np, blast_radius, blast_damage, m.start)
				exploded.emit(np)
			(m.node as Node).queue_free()
			_missiles.remove_at(i)
			continue
		m.pos = np
		m.vel = v
		var n: Node3D = m.node
		n.global_position = np
		if v.length_squared() > 1.0:
			var y := v.normalized()
			var x := y.cross(Vector3.UP)
			if x.length_squared() < 1e-4:
				x = Vector3.RIGHT
			x = x.normalized()
			n.global_basis = Basis(x, y, x.cross(y))
		i += 1


## The missiles on the rails: each disappears when it is fired.
func rail_nodes() -> Array:
	return _rail_nodes
