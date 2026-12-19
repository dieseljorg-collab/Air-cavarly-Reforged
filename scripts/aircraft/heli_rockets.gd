class_name HeliRockets
extends Node3D
## Unguided rocket pods (Huey XM-3 with 2.75" FFAR, Mi-8 UB-32 with S-5). Each press of
## ROCKETS fires one rocket from each pod. Rockets fly straight off the rails, speed up for a
## moment, then fall with gravity; where they hit the ground they explode through `blast`.
##
## Lives in world space (top_level) so rockets keep flying after they leave the aircraft.
## world.gd wires `ground_height` and `blast` (Battlefield.blast_at).

signal fired(muzzle: Vector3)
signal exploded(at: Vector3)

const LAUNCH_SPEED := 45.0      # m/s off the rail, plus the aircraft's own speed
const BOOST_ACCEL := 260.0      # m/s^2 while the motor burns
const BURN_TIME := 1.6
const GRAVITY := 9.81
const MAX_LIFE := 12.0
const RELOAD := 0.25            # seconds between pairs
const BLAST_RADIUS := 9.0
const BLAST_DAMAGE := 160.0

var ground_height: Callable = func(_p: Vector3) -> float: return 0.0
## (at, radius, damage, from) -> void
var blast: Callable
## (from, to) -> Vector3: where a rocket's step first meets a wall or building (Vector3.INF for
## none), so rockets burst on walls instead of flying through them. One for every pod in the
## game (the world sets it: Destructibles.segment_hit).
static var hit_world: Callable

var heli: Node3D
var def: AircraftDef
var left := 0
var _cooldown := 0.0
var _rockets: Array[Dictionary] = []
var _mesh: CapsuleMesh
var _flame_mat: StandardMaterial3D


func setup(h: Node3D, d: AircraftDef) -> void:
	heli = h
	def = d
	top_level = true
	_mesh = CapsuleMesh.new()
	_mesh.radius = 0.04
	_mesh.height = 1.2
	_mesh.radial_segments = 6
	_mesh.rings = 1
	var body := StandardMaterial3D.new()
	body.albedo_color = Color(0.82, 0.82, 0.78)
	_mesh.material = body
	_flame_mat = StandardMaterial3D.new()
	_flame_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_flame_mat.albedo_color = Color(1.0, 0.7, 0.3)
	_flame_mat.emission_enabled = true
	_flame_mat.emission = Color(1.0, 0.55, 0.2)
	_flame_mat.emission_energy_multiplier = 8.0
	rearm()


func rearm() -> void:
	left = def.rockets_per_pod * def.rocket_muzzles.size() if def else 0


func has_rockets() -> bool:
	return def != null and not def.rocket_muzzles.is_empty()


## Fires one rocket per pod. Returns "" or why nothing was fired (for the HUD).
func fire_pair() -> String:
	if not has_rockets():
		return "NO ROCKET PODS"
	if left <= 0:
		return "ROCKETS EMPTY"
	if _cooldown > 0.0:
		return ""
	_cooldown = RELOAD
	var xf := heli.global_transform
	var vel: Vector3 = heli.get("fm").vel if heli.get("fm") else Vector3.ZERO
	var fwd := -xf.basis.z.normalized()
	for m in def.rocket_muzzles:
		if left <= 0:
			break
		left -= 1
		var p := xf * m
		var node := MeshInstance3D.new()
		node.mesh = _mesh
		var flame := MeshInstance3D.new()
		var fm := SphereMesh.new()
		fm.radius = 0.09
		fm.height = 0.3
		fm.material = _flame_mat
		flame.mesh = fm
		flame.position = Vector3(0, -0.65, 0)
		node.add_child(flame)
		add_child(node)
		_rockets.append({"pos": p, "vel": vel + fwd * LAUNCH_SPEED, "dir": fwd, "t": 0.0, "node": node, "flame": flame})
		fired.emit(p)
	return ""


## Where a pair fired now would come down (world), for the HUD's rocket pipper: the rockets are
## flown here exactly as `_physics_process` flies them (rail speed plus the aircraft's velocity,
## motor boost along the nose, gravity), from the middle of the pods. Returns {"point", "time"};
## "point" is Vector3.INF when they don't reach the ground within the motor's MAX_LIFE.
## `step` is coarser than the physics tick to keep it cheap; the landing point is interpolated.
func impact_point(carrier_vel: Vector3, step := 1.0 / 30.0) -> Dictionary:
	if not has_rockets() or heli == null:
		return {"point": Vector3.INF, "time": 0.0}
	var xf := heli.global_transform
	var mid := Vector3.ZERO
	for m in def.rocket_muzzles:
		mid += m
	var p: Vector3 = xf * (mid / def.rocket_muzzles.size())
	var fwd := -xf.basis.z.normalized()
	var v := carrier_vel + fwd * LAUNCH_SPEED
	var t := 0.0
	while t < MAX_LIFE:
		t += step
		# the motor burns for the part of this step that lies before BURN_TIME
		var burn := clampf(BURN_TIME - (t - step), 0.0, step)
		v += fwd * BOOST_ACCEL * burn + Vector3.DOWN * GRAVITY * step
		var np := p + v * step
		var wall := _wall_hit(p, np)
		if wall != Vector3.INF:
			return {"point": wall, "time": t - step * (1.0 - p.distance_to(wall) / maxf(p.distance_to(np), 0.001))}
		var g: float = ground_height.call(np)
		if np.y <= g:
			var above := p.y - float(ground_height.call(p))
			var f := clampf(above / maxf(above - (np.y - g), 0.001), 0.0, 1.0)
			var at := p.lerp(np, f)
			at.y = ground_height.call(at)
			return {"point": at, "time": t - step * (1.0 - f)}
		p = np
	return {"point": Vector3.INF, "time": MAX_LIFE}


func _physics_process(dt: float) -> void:
	_cooldown = maxf(_cooldown - dt, 0.0)
	var i := 0
	while i < _rockets.size():
		var r := _rockets[i]
		r.t += dt
		# boost for the part of this step before burn-out, so 30 Hz and 60 Hz fly the same
		var burn := clampf(BURN_TIME - (r.t - dt), 0.0, dt)
		r.vel += r.dir * BOOST_ACCEL * burn
		if burn < dt:
			r.flame.visible = false
		r.vel += Vector3.DOWN * GRAVITY * dt
		var prev: Vector3 = r.pos
		r.pos += r.vel * dt
		var g: float = ground_height.call(r.pos)
		var wall := _wall_hit(prev, r.pos)
		if wall != Vector3.INF:
			# burst on the wall or building it flew into
			if blast.is_valid():
				blast.call(wall, BLAST_RADIUS, BLAST_DAMAGE, prev)
			exploded.emit(wall)
			r.node.queue_free()
			_rockets.remove_at(i)
			continue
		if r.pos.y <= g or r.t > MAX_LIFE:
			var at: Vector3 = r.pos
			if r.pos.y <= g:
				# where along the step it met the ground (long steps at the 30 Hz battery-saver rate)
				var above := prev.y - float(ground_height.call(prev))
				at = prev.lerp(r.pos, clampf(above / maxf(above - (r.pos.y - g), 0.001), 0.0, 1.0))
				at.y = ground_height.call(at)
				if blast.is_valid():
					blast.call(at, BLAST_RADIUS, BLAST_DAMAGE, prev)
				exploded.emit(at)
			r.node.queue_free()
			_rockets.remove_at(i)
			continue
		var n: MeshInstance3D = r.node
		n.global_position = r.pos
		if r.vel.length_squared() > 1.0:
			# capsule runs along local Y: point it along the flight path
			var y: Vector3 = r.vel.normalized()
			var x := y.cross(Vector3.UP)
			if x.length_squared() < 1e-4:
				x = Vector3.RIGHT
			x = x.normalized()
			n.global_basis = Basis(x, y, x.cross(y))
		i += 1


## Where the step a -> b meets a wall or building, or Vector3.INF. Steps high over the ground
## skip the look-up (nothing stands 40 m tall).
func _wall_hit(a: Vector3, b: Vector3) -> Vector3:
	if not hit_world.is_valid():
		return Vector3.INF
	if minf(a.y, b.y) - float(ground_height.call(b)) > 40.0:
		return Vector3.INF
	return hit_world.call(a, b)
