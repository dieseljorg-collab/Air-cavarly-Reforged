class_name Bullets
extends Node3D
## 7.62 mm rounds from the door guns, flown as simple point masses: gravity pulls them down
## (bullet drop) and air drag slows them, so long shots arc and fall short. Every fifth round
## is a tracer you can see; every round that lands throws up a puff of dust.
##
## Lives in world space (not under the helicopter) so rounds keep flying after they leave.

const MUZZLE_VELOCITY := 850.0      # m/s, M80 ball from an M134
const GRAVITY := 9.81
const DRAG := 0.0011                # 1/m: a = -DRAG * |v| * v, about 850 -> 450 m/s over 600 m
const MAX_LIFE := 6.0
const MAX_PUFFS := 40

## Every round fired (co-op sends ours to the other players).
signal fired(at: Vector3, dir: Vector3, carrier_vel: Vector3, tracer: bool)

var ground_height: Callable = func(_p: Vector3) -> float: return 0.0
## Optional: (from, to) -> bool, called for each round's step; true stops the round there.
## The Battlefield uses it so rounds hit soldiers and stop on walls.
var hit_test: Callable

var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _life := PackedFloat32Array()
var _tracer := []                   # MeshInstance3D or null per round
var _tracer_pool: Array[MeshInstance3D] = []
var _tracer_mesh: BoxMesh
var _tracer_mat: StandardMaterial3D
var _puffs: Array[MeshInstance3D] = []
var _puff_age: Array[float] = []
var _puff_mat: StandardMaterial3D
var _puff_mesh: SphereMesh
var _next_puff := 0
var impacts := 0


func _ready() -> void:
	top_level = true
	_tracer_mesh = BoxMesh.new()
	_tracer_mesh.size = Vector3(0.12, 0.12, 1.0)
	_tracer_mat = StandardMaterial3D.new()
	_tracer_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_tracer_mat.albedo_color = Color(1.0, 0.45, 0.2)
	_tracer_mat.emission_enabled = true
	_tracer_mat.emission = Color(1.0, 0.4, 0.15)
	_tracer_mat.emission_energy_multiplier = 6.0
	_tracer_mesh.material = _tracer_mat
	_puff_mesh = SphereMesh.new()
	_puff_mesh.radius = 1.0
	_puff_mesh.height = 2.0
	_puff_mesh.radial_segments = 8
	_puff_mesh.rings = 4
	_puff_mat = StandardMaterial3D.new()
	_puff_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_puff_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_puff_mat.albedo_color = Color(0.45, 0.38, 0.28, 0.6)
	_puff_mesh.material = _puff_mat
	for i in MAX_PUFFS:
		var p := MeshInstance3D.new()
		p.mesh = _puff_mesh
		p.visible = false
		p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(p)
		_puffs.append(p)
		_puff_age.append(99.0)


func fire(at: Vector3, dir: Vector3, carrier_vel: Vector3, tracer: bool) -> void:
	fired.emit(at, dir, carrier_vel, tracer)
	_pos.append(at)
	_vel.append(dir * MUZZLE_VELOCITY + carrier_vel)
	_life.append(0.0)
	var t: MeshInstance3D = null
	if tracer:
		t = _tracer_pool.pop_back() if not _tracer_pool.is_empty() else null
		if t == null:
			t = MeshInstance3D.new()
			t.mesh = _tracer_mesh
			t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(t)
		t.visible = true
	_tracer.append(t)


func count() -> int:
	return _pos.size()


func _physics_process(dt: float) -> void:
	step(dt)


## Moves every round one step; split out so tests can run it without a scene tree.
func step(dt: float) -> void:
	var space := get_world_3d().direct_space_state if is_inside_tree() else null
	var i := 0
	while i < _pos.size():
		var p := _pos[i]
		var v := _vel[i]
		v += Vector3.DOWN * GRAVITY * dt
		v -= v * (DRAG * v.length() * dt)
		var np := p + v * dt
		var hit := false
		var hit_at := np
		var gh: float = ground_height.call(np)
		if np.y <= gh:
			hit = true
			var f := (p.y - gh) / maxf(p.y - np.y, 0.0001)
			hit_at = p.lerp(np, clampf(f, 0.0, 1.0))
			hit_at.y = gh
		if hit_test.is_valid() and hit_test.call(p, hit_at):
			hit = true      # a soldier or wall on the way (checked up to the ground impact)
		elif not hit and space:
			var q := PhysicsRayQueryParameters3D.create(p, np)
			var r := space.intersect_ray(q)
			if not r.is_empty():
				hit = true
				hit_at = r.position
		_life[i] += dt
		if hit or _life[i] > MAX_LIFE:
			if hit:
				impacts += 1
				if impacts % 2 == 0:
					_puff(hit_at)
			_remove(i)
			continue
		_pos[i] = np
		_vel[i] = v
		var t: MeshInstance3D = _tracer[i]
		if t:
			var len := clampf(v.length() * dt * 1.5, 1.0, 14.0)
			var fwd := v.normalized()
			var up := Vector3.UP if absf(fwd.y) < 0.99 else Vector3.RIGHT
			t.global_transform = Transform3D(Basis.looking_at(fwd, up).scaled(Vector3(1, 1, len)), np - fwd * len * 0.5)
		i += 1
	for k in _puffs.size():
		if _puff_age[k] < 1.2:
			_puff_age[k] += dt
			var a := _puff_age[k]
			var pf := _puffs[k]
			pf.visible = a < 1.2
			pf.scale = Vector3.ONE * (0.4 + a * 2.0)
			pf.position.y += dt * 0.6
			pf.transparency = clampf(a / 1.2, 0.0, 1.0)


func _remove(i: int) -> void:
	var t: MeshInstance3D = _tracer[i]
	if t:
		t.visible = false
		_tracer_pool.append(t)
	var last := _pos.size() - 1
	_pos[i] = _pos[last]
	_vel[i] = _vel[last]
	_life[i] = _life[last]
	_tracer[i] = _tracer[last]
	_pos.resize(last)
	_vel.resize(last)
	_life.resize(last)
	_tracer.resize(last)


func _puff(at: Vector3) -> void:
	var k := _next_puff
	_next_puff = (_next_puff + 1) % MAX_PUFFS
	_puff_age[k] = 0.0
	_puffs[k].position = at
	_puffs[k].visible = true
