class_name Bullets
extends Node3D
## Door-gun rounds (7.62 mm from the M134 / M60, 12.7 mm from the DShK), flown as point masses
## by Ballistics: gravity pulls them down (bullet drop), air drag slows them, and they keep the
## helicopter's own velocity, so long shots arc and fall short and rounds fired sideways from a
## fast helicopter drift with it. Every fifth round is a tracer (red for NATO ammunition, green
## for Soviet) that burns out at its real range; every round that lands throws up a puff of dust.
##
## Lives in world space (not under the helicopter) so rounds keep flying after they leave.

const MUZZLE_VELOCITY := 853.0      # m/s, M80 ball (the default round, 7.62x51)
const GRAVITY := Ballistics.GRAVITY
const DRAG := 0.00088               # 1/m: a = -DRAG * |v| * v, 853 -> ~550 m/s over 500 m
const MAX_LIFE := 8.0
const MAX_PUFFS := 40

## Every round fired (co-op sends ours to the other players).
## Night: tracers are drawn thicker (NightWorld sets it; they glow in the dark).
static var night_glow := 1.0

signal fired(at: Vector3, dir: Vector3, carrier_vel: Vector3, tracer: bool, round_id: String, muzzle_velocity: float)

## Wind the rounds drift in, m/s world (the game's Weather sets it; the same for every gun).
static var wind := Vector3.ZERO
var ground_height: Callable = func(_p: Vector3) -> float: return 0.0
## Optional: (from, to) -> bool, called for each round's step; true stops the round there.
## The Battlefield uses it so rounds hit soldiers and stop on walls.
var hit_test: Callable
## Optional: (at, radius, damage, from) -> void, for rounds that burst where they strike (the
## Gazelle's 20 mm HEI). The Battlefield's small_blast.
var explode: Callable
## Optional: (at) -> void, for every round that strikes the ground or a wall (the Battlefield's
## round_impact: rounds smacking the dirt round a man keep his head down).
var impact: Callable
## The cartridge and speed (m/s) of the round whose step hit_test is looking at, for whoever
## needs more than where it is (MotorPool's armour). Set just before each hit_test call.
static var step_round := ""
static var step_speed := 0.0
## True while hit_test looks at a step that is well clear of the ground (CLEAR_AGL up at its end,
## so even on a steep slope the whole step passes high over every wall, man and vehicle): only
## aircraft can be in its way. Most rounds spend most of their flight like that.
static var step_clear := false
const CLEAR_AGL := 40.0

var _pos := PackedVector3Array()
var _vel := PackedVector3Array()
var _life := PackedFloat32Array()
var _k := PackedFloat32Array()      # drag per round
var _rid := PackedStringArray()     # cartridge per round (Ballistics id)
var _burnout := PackedFloat32Array()  # seconds until the tracer burns out
var _he := []                       # [radius, damage, from] per round, or null
var _tracer := []                   # MeshInstance3D or null per round
var _tracer_pool := {}              # colour -> Array[MeshInstance3D]
var _tracer_mesh: BoxMesh
var _tracer_mats := {}              # colour -> StandardMaterial3D
var _puffs: Array[MeshInstance3D] = []
var _puff_age: Array[float] = []
var _puff_mat: StandardMaterial3D
var _puff_mesh: SphereMesh
var _next_puff := 0
var impacts := 0


func _ready() -> void:
	top_level = true
	_tracer_mesh = BoxMesh.new()
	_tracer_mesh.size = Vector3(0.12, 0.12, 1.0) * Vector3(night_glow, night_glow, 1.0)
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


## One round of `round_id` (see Ballistics.ROUNDS) leaving the muzzle at `at` along `dir`, with the
## aircraft's velocity added. `muzzle_velocity` < 0 uses the cartridge's standard velocity.
func fire(at: Vector3, dir: Vector3, carrier_vel: Vector3, tracer: bool, round_id := "762x51", muzzle_velocity := -1.0) -> void:
	var r := Ballistics.round_data(round_id)
	var v0 := float(r["velocity"]) if muzzle_velocity <= 0.0 else muzzle_velocity
	fired.emit(at, dir, carrier_vel, tracer, round_id, v0)
	_pos.append(at)
	_vel.append(dir * v0 + carrier_vel)
	_life.append(0.0)
	_k.append(float(r["k"]))
	_rid.append(round_id)
	_burnout.append(Ballistics.time_to(float(r["tracer"]), v0, float(r["k"])))
	_he.append([float(r["he"]), float(r.get("he_damage", 0.0)), at] if r.has("he") else null)
	var t: MeshInstance3D = null
	if tracer:
		t = _take_tracer(r["colour"])
		t.visible = true
	_tracer.append(t)


func _take_tracer(c: Color) -> MeshInstance3D:
	var pool: Array = _tracer_pool.get(c, [])
	_tracer_pool[c] = pool
	if not pool.is_empty():
		return pool.pop_back()
	if not _tracer_mats.has(c):
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = c
		m.emission_enabled = true
		m.emission = c
		m.emission_energy_multiplier = 6.0
		_tracer_mats[c] = m
	var t := MeshInstance3D.new()
	t.mesh = _tracer_mesh
	t.material_override = _tracer_mats[c]
	t.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	t.set_meta("colour", c)
	add_child(t)
	return t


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
		v = Ballistics.step_velocity(v - wind, _k[i], dt) + wind    # drag acts on the round's airspeed
		var np := p + v * dt
		var hit := false
		var hit_at := np
		var gh: float = ground_height.call(np)
		if np.y <= gh:
			hit = true
			# where along the step it met the ground: a step is up to 50 m long, and on rising
			# ground the height at its end says little about the ground on the way there
			var n := maxi(1, ceili(p.distance_to(np) / 3.0))
			var a := p
			for k in range(1, n + 1):
				var b := p.lerp(np, float(k) / n)
				var h: float = ground_height.call(b)
				if b.y <= h or k == n:
					hit_at = a.lerp(b, clampf((a.y - h) / maxf(a.y - b.y, 0.0001), 0.0, 1.0)) if a.y > h else b
					hit_at.y = h
					break
				a = b
		var hit_any := false
		if hit_test.is_valid():
			step_round = _rid[i]
			step_speed = v.length()
			step_clear = np.y - gh > CLEAR_AGL
			hit_any = hit_test.call(p, hit_at)
			step_clear = false
		if hit_any:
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
				var he = _he[i]
				if he != null and explode.is_valid():
					explode.call(hit_at, he[0], he[1], he[2])
				elif impacts % 2 == 0:
					_puff(hit_at)
				if impact.is_valid():
					impact.call(hit_at)
			_remove(i)
			continue
		_pos[i] = np
		_vel[i] = v
		var t: MeshInstance3D = _tracer[i]
		if t and _life[i] > _burnout[i]:
			_release_tracer(t)      # burnt out: the round flies on unseen
			_tracer[i] = null
			t = null
		if t:
			var len := clampf(v.length() * dt * 1.5, 1.0, 14.0)
			var fwd := v.normalized()
			var up := Vector3.UP if absf(fwd.y) < 0.99 else Vector3.RIGHT
			t.global_transform = Transform3D(Ballistics.stretch(Basis.looking_at(fwd, up), 1.0, len), np - fwd * len * 0.5)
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
		_release_tracer(t)
	var last := _pos.size() - 1
	_pos[i] = _pos[last]
	_vel[i] = _vel[last]
	_life[i] = _life[last]
	_k[i] = _k[last]
	_rid[i] = _rid[last]
	_burnout[i] = _burnout[last]
	_he[i] = _he[last]
	_tracer[i] = _tracer[last]
	_pos.resize(last)
	_vel.resize(last)
	_life.resize(last)
	_k.resize(last)
	_rid.resize(last)
	_burnout.resize(last)
	_he.resize(last)
	_tracer.resize(last)


func _release_tracer(t: MeshInstance3D) -> void:
	t.visible = false
	(_tracer_pool[t.get_meta("colour")] as Array).append(t)


func _puff(at: Vector3) -> void:
	var k := _next_puff
	_next_puff = (_next_puff + 1) % MAX_PUFFS
	_puff_age[k] = 0.0
	_puffs[k].position = at
	_puffs[k].visible = true
