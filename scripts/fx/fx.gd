class_name Fx
extends MultiMeshInstance3D
## Smoke, fire, flashes, sparks, dust and trails of the whole game, in ONE draw call. World makes one and keeps it in
## Fx.me; everything that burns, smokes or goes off calls the static functions here (they do nothing in a headless
## test or a scene without a world).
##
## A puff is written once, when it is born; where it is, how big and how thick it is after that is worked out in
## fx.gdshader, so a battlefield full of smoke costs the phone's processor nothing. They sit in a ring: when it is
## full the oldest goes. What a phone IS slow at is big soft pictures on top of each other, so how many puffs an
## effect gets falls with the distance, the GRAPHICS setting and FramePace (share()).
##
## The pictures: tools/fx/make_fx_atlas.py. Things that go on for a while: FxSource (a fire, a smoke grenade) and
## FxTrail (behind anything that flies). Lights in the air and gun flashes are their own small nodes: light_node(),
## flash_node(), streak_material().

enum { PUFF1, PUFF2, PUFF3, PUFF4, WISP1, WISP2, TRAIL, EARTH, FLAME1, FLAME2, STAR, JET, GLOW, SPARKS, CHAFF, RING }
## How a picture is set up: facing the eye, a length of trail, drawn out along its way, standing on its foot, flat.
enum { FACE = 0, SEGMENT = 16, ALONG = 32, STANDING = 48, FLAT = 64 }

const MAX := 1500
const ATLAS := "res://textures/fx/fx_atlas.png"
const FAR := 7000.0                       # m: nothing is drawn beyond
const NO_GROUND := 9999.0

const SOOT := Color(0.075, 0.07, 0.065)
const DARK := Color(0.20, 0.185, 0.17)
const GREY := Color(0.50, 0.49, 0.47)
const WHITE := Color(0.90, 0.90, 0.89)
const EARTH_COLOUR := Color(0.30, 0.235, 0.165)
const DUST := Color(0.52, 0.45, 0.35)

static var me: Fx
## The replay runs while the game is paused.
static var replaying := false

var now := 0.0
var sun: DirectionalLight3D
var env: Environment
var born := 0                             # puffs since the start (for the tests and the tools)
var _mm: MultiMesh
var _next := 0
var _used := 0
var _ends := 0.0                          # when the last of them has gone
var _mat: ShaderMaterial
var _light_t := 0.0
var _eye := Vector3.ZERO
var _rng := RandomNumberGenerator.new()
var _lamps: Array[OmniLight3D] = []
var _lamp_t: Array[float] = []
var _lamp_next := 0


func _init() -> void:
	name = "Fx"
	process_mode = Node.PROCESS_MODE_ALWAYS
	process_priority = -50                # the clock is set before anybody lights something this frame


## World calls this once its sun and sky are there.
static func begin(world: Node, sun_: DirectionalLight3D, env_: Environment) -> void:
	replaying = false
	if DisplayServer.get_name() == "headless":
		return
	var f := Fx.new()
	f.sun = sun_
	f.env = env_
	world.add_child(f)


func _ready() -> void:
	top_level = true
	me = self
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	_mat = ShaderMaterial.new()
	_mat.shader = load("res://scripts/fx/fx.gdshader")
	_mat.set_shader_parameter("atlas", load(ATLAS))
	# before the glass, the rotor discs and everything else one looks through: those are nearer as a rule
	_mat.render_priority = -1
	q.material = _mat
	_mm = MultiMesh.new()
	_mm.transform_format = MultiMesh.TRANSFORM_3D
	_mm.use_colors = true
	_mm.use_custom_data = true
	_mm.mesh = q
	_mm.instance_count = MAX
	_mm.visible_instance_count = 1        # one dead puff: the shader is built while the game loads
	_mm.custom_aabb = AABB(Vector3.ONE * -40000.0, Vector3.ONE * 80000.0)
	multimesh = _mm
	custom_aabb = _mm.custom_aabb
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_look_at_light()


func _exit_tree() -> void:
	if me == self:
		me = null


func _process(dt: float) -> void:
	if get_tree().paused and not replaying:
		return
	now += dt
	_mat.set_shader_parameter("now", now)
	var cam := get_viewport().get_camera_3d()
	if cam:
		_eye = cam.global_position
	_light_t -= dt
	if _light_t <= 0.0:
		_light_t = 0.5
		_look_at_light()
	for i in _lamps.size():
		if _lamp_t[i] > 0.0:
			_lamp_t[i] -= dt
			_lamps[i].light_energy = 9.0 * clampf(_lamp_t[i] / 0.35, 0.0, 1.0) ** 2
			_lamps[i].visible = _lamp_t[i] > 0.0
	if now > _ends and _used > 1:         # all gone: start the ring again
		_used = 1
		_next = 0
		_mm.visible_instance_count = 1


## Everything in the air gone (the replay jumps in time).
static func clear() -> void:
	if me:
		me._ends = 0.0


## Smoke is lit by the sun and the sky of the hour: white in the afternoon, a dark mass at night.
func _look_at_light() -> void:
	if sun and is_instance_valid(sun) and sun.is_inside_tree():
		_mat.set_shader_parameter("to_sun", sun.global_basis.z)
		var c := sun.light_color.srgb_to_linear() * sun.light_energy * 0.95
		_mat.set_shader_parameter("sun_light", Vector3(c.r, c.g, c.b) if sun.visible else Vector3.ZERO)
	if env:
		var fog := env.fog_light_color.srgb_to_linear() * env.fog_light_energy
		var c := fog * 0.75
		_mat.set_shader_parameter("sky_light", Vector3(c.r, c.g, c.b) + Vector3(0.006, 0.007, 0.010))
		_mat.set_shader_parameter("haze", Vector4(fog.r, fog.g, fog.b, env.fog_density if env.fog_enabled else 0.0))
	var w := Weather.current.wind if Weather.current else Vector3(1.2, 0, 0.5)
	_mat.set_shader_parameter("wind", Vector3(w.x, 0, w.z) * 0.8)


# --- one puff --------------------------------------------------------------------------------------------------
## `what`: a picture + how it is set up. `s0`..`s1`: metres across, from birth to end. `heat`: 0 smoke, about 1 burning.
## `rise`: m/s (ALONG: m/s2). `floor_y`: the ground, which it melts into instead of being cut off by it.
## `spin`: 0..1 where it starts turned (ALONG: how many times as long as wide).
func put(what: int, at: Vector3, vel: Vector3, life: float, s0: float, s1: float, c: Color, heat := 0.0, rise := 0.0,
		drag := 1.2, floor_y := -INF, spin := -1.0) -> void:
	var i := _next
	_next = (_next + 1) % MAX
	if i >= _used:
		_used = i + 1
		_mm.visible_instance_count = _used
	born += 1
	_ends = maxf(_ends, now + life)
	_mm.set_instance_transform(i, Transform3D(Basis(vel, Vector3(now, life, drag), Vector3(s0, s1, rise)), at))
	_mm.set_instance_color(i, c.srgb_to_linear())
	_mm.set_instance_custom_data(i, Color(what, spin if spin >= 0.0 else _rng.randf(), heat, at.y - floor_y if floor_y > -INF else NO_GROUND))


## A length of trail from `a` to `b`, the `n`th of its row, its far end `dt` seconds older than the near one.
## A short one shows only its part of the picture, else that would be squeezed together into stripes.
func trail(a: Vector3, b: Vector3, n: int, life: float, s0: float, s1: float, c: Color, heat: float, rise: float, dt: float) -> void:
	var half := (b - a) * 0.5
	var cut := clampi(roundi(log(s1 * 0.6 / maxf(half.length(), 0.01)) / log(2.0)), 0, 3)
	var parts := 1 << cut
	put(TRAIL + SEGMENT, a + half, half, life, s0, s1, c, heat, rise, dt, -INF, cut + float(n % parts) / parts)


func _any(k: float) -> Vector3:
	return Vector3(_rng.randf_range(-k, k), _rng.randf_range(-k, k), _rng.randf_range(-k, k))


func _about(x: float, by := 0.25) -> float:
	return x * _rng.randf_range(1.0 - by, 1.0 + by)


func _cloud() -> int:
	return _rng.randi() % 4


func _tint(c: Color, alpha: float) -> Color:
	var k := _rng.randf_range(0.85, 1.12)
	return Color(c.r * k, c.g * k, c.b * k, alpha)


## How much of an effect at `at` is worth drawing: 0 (too far) .. 1. `reach`: m where it starts to thin out.
static func share(at: Vector3, reach := 700.0) -> float:
	if me == null:
		return 0.0
	var d := me._eye.distance_to(at)
	if d > FAR:
		return 0.0
	var k: float = [1.0, 0.7, 0.6, 0.5][FramePace.now()]
	if GraphicsQuality.current == "low":
		k = minf(k, 0.6)
	return k * clampf(reach / maxf(d, 1.0), 0.35, 1.0)


func _n(count: float, k: float) -> int:
	return maxi(1, roundi(count * k))


static func _floor(p: Vector3) -> float:
	return CombatMath.ground_y(p.x, p.z)


## What the ground throws up: earth, or snow.
static func soil() -> Color:
	return Color(0.80, 0.83, 0.88) if Winter.on else EARTH_COLOUR


static func dust() -> Color:
	return Winter.POWDER if Winter.on else DUST


# --- things that go off -----------------------------------------------------------------------------------------
## A warhead or shell bursting. `size` 1 = a 70 mm rocket, 0.22 = a 20 mm shell, 3 = a bomb. `fuel`: a vehicle, its
## ammunition or a dump going up: a rolling fireball and black smoke instead of mostly earth.
static func burst(at: Vector3, size := 1.0, fuel := false) -> void:
	if me:
		me._burst(at, size, fuel)


func _burst(at: Vector3, s: float, fuel: bool) -> void:
	var k := share(at, 400.0 + 500.0 * s)
	if k <= 0.0:
		return
	var g := _floor(at)
	var low := at.y - g < 2.5 * s + 1.0
	if s < 0.4:
		_small_burst(at, s / 0.22, k, g, low)
		return
	var foot := Vector3(at.x, g, at.z)
	var slow := maxf(sqrt(s), 0.8)        # big ones take longer over it
	_light_up(at, s)
	if low:
		# dust driven out along the ground, then what stands in the air after it
		put(RING + FLAT, foot + Vector3(0, 0.35, 0), Vector3.ZERO, 1.3, 3.0 * s, 24.0 * s, _tint(dust(), 0.5), 0.0, 0.0, 0.0)
		for i in _n(7, k):
			var a := TAU * (i + _rng.randf()) / 7.0
			put(_cloud(), foot + Vector3(cos(a), 0.6, sin(a)) * s, Vector3(cos(a) * _about(8.0), 1.4, sin(a) * _about(8.0)) * s / slow, _about(4.2) * slow, 2.2 * s,
				_about(7.5) * s, _tint(dust(), 0.62), 0.0, 0.25, 1.9, g)
		if not fuel:
			for i in _n(3, k):
				put(EARTH + STANDING, foot + _any(0.8 * s) * Vector3(1, 0, 1), Vector3.ZERO, _about(1.3), 3.5 * s, _about(13.0, 0.3) * s ** 0.8, _tint(soil() * 0.8, 0.9), 0.0, 0.0, 0.0, g)
	# the smoke it leaves: heaves up, rolls and thins out. Born glowing, soot a moment later
	var smoke := SOOT if fuel else (DARK.lerp(soil(), 0.45) if low else DARK)
	for i in _n(8 if fuel else 6, k):
		var up := _rng.randf_range(2.0, 15.0 if fuel else 11.0)
		put(_cloud(), at + _any(0.9 * s) + Vector3(0, 0.6 * s, 0), (_any(3.6) * Vector3(1, 0.4, 1) + Vector3(0, up, 0)) * s / slow, _about(5.5 if fuel else 4.0) * slow, 2.2 * s,
			_about(8.5 if fuel else 7.0) * s, _tint(smoke, 0.92), 1.25 if fuel else 0.9, 1.6 if fuel else 0.5, 1.5, g if low else -INF)
	# the fireball itself
	for i in _n(7 if fuel else 4, k):
		put(_cloud(), at + _any(0.8 * s) + Vector3(0, 0.8 * s, 0), (_any(5.0) + Vector3(0, 7.0 if fuel else 4.0, 0)) * s / slow, _about(1.5 if fuel else 0.55) * slow, 1.6 * s,
			_about(6.5 if fuel else 4.6) * s, _tint(SOOT, 0.95), _about(2.3, 0.1), 1.0, 2.2, g if low else -INF)
	put(GLOW, at + Vector3(0, s, 0), Vector3.ZERO, 0.16, 20.0 * s, 26.0 * s, Color(1.0, 0.85, 0.6, 1.0), 1.0, 0.0, 0.0)
	put(SPARKS, at + Vector3(0, 0.8 * s, 0), Vector3.ZERO, 0.4, 3.0 * s, 15.0 * s, Color(1.0, 0.8, 0.5, 1.0), 1.0, 0.0, 0.0)
	# burning bits on their own arcs
	for i in _n(9 if fuel else 5, k):
		var v := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(0.5, 1.5), _rng.randf_range(-1, 1)) * _about(15.0, 0.4) * sqrt(s)
		put(JET + ALONG, at + Vector3(0, 0.5 * s, 0), v, _about(1.5, 0.35), 0.35 * sqrt(s), 0.12, Color(1.0, 0.7, 0.4, 1.0), 1.0, -9.8, 0.35, -INF, 5.0)


## A cannon shell: a crack of light, a spurt of earth, a ball of grey smoke.
func _small_burst(at: Vector3, s: float, k: float, g: float, low: bool) -> void:
	put(GLOW, at + Vector3(0, 0.3, 0), Vector3.ZERO, 0.09, 5.0 * s, 3.5 * s, Color(1.0, 0.85, 0.6, 1.0), 1.0, 0.0, 0.0)
	if low:
		put(EARTH + STANDING, Vector3(at.x, g, at.z), Vector3.ZERO, _about(0.8), 1.0 * s, _about(3.8) * s, _tint(soil(), 1.0), 0.0, 0.0, 0.0, g)
	for i in _n(3, k):
		put(_cloud(), at + Vector3(0, 0.4, 0), _any(1.6) + Vector3(0, 1.8, 0), _about(1.5), 0.6 * s, _about(2.9) * s,
			_tint(DARK.lerp(dust(), 0.55) if low else DARK, 0.7), 0.7 if i == 0 else 0.0, 0.3, 1.8, g if low else -INF)
	if k > 0.6:
		put(SPARKS, at + Vector3(0, 0.3, 0), Vector3.ZERO, 0.2, 0.8 * s, 3.6 * s, Color(1.0, 0.8, 0.5, 1.0), 1.0, 0.0, 0.0)


## At night a burst throws its light on everything round it, for a third of a second. In daylight nobody would see it.
func _light_up(at: Vector3, s: float) -> void:
	if NightWorld.current == null or not is_instance_valid(NightWorld.current) or not NightWorld.current.is_dark() or FramePace.now() > 1 or _eye.distance_to(at) > 900.0:
		return
	if _lamps.size() < 2:
		var l := OmniLight3D.new()
		l.light_color = Color(1.0, 0.66, 0.34)
		l.shadow_enabled = false
		l.top_level = true
		add_child(l)
		_lamps.append(l)
		_lamp_t.append(0.0)
	_lamp_next = (_lamp_next + 1) % _lamps.size()
	_lamps[_lamp_next].global_position = at + Vector3(0, 2.0 + s, 0)
	_lamps[_lamp_next].omni_range = 45.0 * sqrt(s)
	_lamp_t[_lamp_next] = 0.35


## A bullet of `cal` mm striking the ground.
static func hit_ground(at: Vector3, cal := 7.62) -> void:
	var k := share(at, 250.0)
	if k <= 0.15 or me._eye.distance_squared_to(at) > 1200.0 * 1200.0:
		return
	var s := clampf(cal / 7.62, 0.8, 2.5)
	var g := _floor(at)
	me.put(EARTH + STANDING, at, Vector3.ZERO, me._about(0.55), 0.35 * s, me._about(1.5) * s, me._tint(soil(), 0.95), 0.0, 0.0, 0.0, g)
	me.put(WISP1 + me._rng.randi() % 2, at + Vector3(0, 0.25, 0), me._any(0.5) + Vector3(0, 1.0, 0), me._about(1.5), 0.45 * s, me._about(2.1) * s, me._tint(dust(), 0.5), 0.0, 0.15, 2.0, g)


## A bullet striking metal: sparks and a wisp of paint and dust.
static func hit_metal(at: Vector3, size := 1.0) -> void:
	if share(at, 400.0) <= 0.15:
		return
	me.put(SPARKS, at, Vector3.ZERO, 0.16, 0.35 * size, 1.7 * size, Color(1.0, 0.8, 0.5, 1.0), 1.0, 0.0, 0.0)
	for i in 3:
		me.put(JET + ALONG, at, me._any(9.0) + Vector3(0, 2, 0), me._about(0.4, 0.4), 0.07 * size, 0.03, Color(1.0, 0.75, 0.4, 1.0), 1.0, -9.8, 1.0, -INF, 6.0)
	me.put(WISP2, at, me._any(0.6), 0.8, 0.25 * size, 1.1 * size, me._tint(GREY, 0.45))


## A cloud of dust or earth out of a box that is `half` wide (a wall comes down, an aircraft digs in).
static func dust_cloud(at: Vector3, half: Vector3, size: float, count: int, life := 5.0, c := Color(0, 0, 0, 0)) -> void:
	var k := share(at, 600.0)
	if k <= 0.0:
		return
	var tone := dust() if c.a == 0.0 else c
	for i in me._n(count, k):
		var o := Vector3(me._rng.randf_range(-half.x, half.x), me._rng.randf_range(0, half.y * 2.0), me._rng.randf_range(-half.z, half.z))
		var out := Vector3(o.x, 0, o.z).normalized() * me._about(2.4, 0.5) + Vector3(0, me._rng.randf_range(0.3, 2.4), 0)
		me.put(me._cloud(), at + o, out, me._about(life), size * 0.5, me._about(size * 1.7), me._tint(tone, 0.8), 0.0, 0.1, 1.0, _floor(at))


# --- guns ---------------------------------------------------------------------------------------------------------
## mm of a cartridge (Ballistics id).
static func calibre(id: String) -> float:
	return float((Ballistics.TERMINAL.get(id, {}) as Dictionary).get("cal", 7.62))


## Dust behind a wheel or a track at `at` of something going `vel`.
static func track_dust(at: Vector3, vel: Vector3, size := 1.0) -> void:
	if me == null or me._eye.distance_squared_to(at) > 600.0 * 600.0:
		return
	me.put(WISP1 + me._rng.randi() % 2, at + Vector3(0, 0.3, 0), vel * 0.25 + me._any(0.6) + Vector3(0, 0.7, 0), me._about(2.6), 0.9 * size, me._about(3.6) * size, me._tint(dust(), 0.42), 0.0, 0.1, 1.2, at.y)


var _shots := {}                          # where a gun is smoking -> rounds since its last puff

## A round of `cal` mm leaving a muzzle at `at` along `dir`: the gas that hangs in front of the gun. `vel`: the gun's own.
static func gun_smoke(at: Vector3, dir: Vector3, cal: float, vel := Vector3.ZERO) -> void:
	if me and me._eye.distance_squared_to(at) < (150.0 * 150.0 if cal < 10.0 else 700.0 * 700.0):
		me._gun_smoke(at, dir, cal, vel)


func _gun_smoke(at: Vector3, dir: Vector3, cal: float, vel: Vector3) -> void:
	# a minigun fires far more rounds than there need be puffs: one every 40 ms and gun
	var key := Vector3i(at / 3.0)
	if _shots.size() > 64:
		_shots.clear()
	if now - float(_shots.get(key, -1.0)) < 0.04 / maxf(share(at), 0.3):
		return
	_shots[key] = now
	var s := cal / 7.62
	put(WISP1 + _rng.randi() % 2, at + dir * 0.35 * s, dir * _about(5.0) * sqrt(s) + vel * 0.55 + _any(0.5), _about(0.7 + 0.25 * s), 0.22 * s, _about(1.25) * s,
		_tint(Color(0.66, 0.65, 0.63), clampf(0.07 + 0.06 * s, 0.0, 0.5)), 0.0, 0.5, 3.0)


## The gun of a tank or a howitzer: a ball of fire out of the muzzle, smoke driven ahead, dust off the ground.
static func cannon(at: Vector3, dir: Vector3, size := 1.0) -> void:
	if me:
		me._cannon(at, dir, size)


func _cannon(at: Vector3, dir: Vector3, s: float) -> void:
	var k := share(at, 600.0)
	if k <= 0.0:
		return
	var g := _floor(at)
	_light_up(at, s)
	for i in _n(7, k):
		var f := _rng.randf()
		put(_cloud(), at + dir * (0.3 + 2.3 * f) * s, dir * (3.0 + 11.0 * f) * s + _any(1.5) * s, _about(2.4), 1.1 * s, _about(5.2) * s, _tint(GREY, 0.6), 0.9, 0.5, 2.8, g)
	for side: float in [-1.0, 1.0]:       # out of the muzzle brake or round the blast
		var out := dir.cross(Vector3.UP).normalized() * side
		put(_cloud(), at + out * 0.5 * s, out * 8.0 * s, 1.7, 0.7 * s, 2.8 * s, _tint(GREY, 0.5), 0.8, 0.4, 3.0, g)
	put(JET + ALONG, at + dir * 1.9 * s, dir * 6.0, 0.11, 2.4 * s, 3.0 * s, Color(1, 0.9, 0.75, 1), 1.0, 0.0, 0.0, -INF, 1.9)
	put(GLOW, at + dir * 1.0 * s, Vector3.ZERO, 0.10, 11.0 * s, 8.0 * s, Color(1.0, 0.8, 0.5, 1.0), 1.0, 0.0, 0.0)
	if at.y - g < 5.0 * s:
		for i in _n(6, k):
			var a := TAU * _rng.randf()
			var p := at - dir * _rng.randf_range(-3.0, 4.0) + Vector3(cos(a), 0, sin(a)) * 2.0
			p.y = g + 0.4
			put(WISP1 + i % 2, p, Vector3(cos(a), 0.2, sin(a)) * 3.5, _about(3.0), 1.6 * s, _about(5.0) * s, _tint(dust(), 0.5), 0.0, 0.1, 1.5, g)


## A rocket or missile leaving its launcher: fire and white smoke thrown out behind.
static func backblast(at: Vector3, back: Vector3, size := 1.0, vel := Vector3.ZERO) -> void:
	var k := share(at, 500.0)
	if k <= 0.0:
		return
	var g := _floor(at)
	for i in me._n(6, k):
		var f := me._rng.randf()
		me.put(me._cloud(), at + back * (0.4 + 2.5 * f) * size, back * (5.0 + 14.0 * f) * size + vel * 0.5 + me._any(1.3) * size, me._about(2.0), 0.5 * size, me._about(3.0) * size,
			me._tint(WHITE * 0.9, 0.55), 0.8 if f < 0.4 else 0.0, 0.4, 2.6, g)
	me.put(JET + ALONG, at + back * 0.9 * size, back * 4.0 + vel, 0.10, 0.9 * size, 1.1 * size, Color(1, 0.9, 0.75, 1), 1.0, 0.0, 0.0, -INF, 2.0)


# --- flares and chaff ------------------------------------------------------------------------------------------------
## A flare is thrown: the pop of its charge.
static func flare_pop(at: Vector3, out: Vector3, vel: Vector3) -> void:
	if share(at) <= 0.0:
		return
	me.put(GLOW, at, vel, 0.12, 4.0, 2.0, Color(1.0, 0.85, 0.6, 1.0), 1.0, 0.0, 0.0)
	me.put(WISP1, at, out * 5.0 + vel * 0.6, 1.0, 0.5, 2.4, me._tint(WHITE, 0.35), 0.0, 0.2, 2.0)


## Burning magnesium dripping off a flare.
static func flare_drip(at: Vector3, vel: Vector3) -> void:
	if share(at, 300.0) < 0.5:
		return
	me.put(JET + ALONG, at, vel * 0.7 + me._any(2.5), me._about(0.8, 0.4), 0.22, 0.05, Color(1.0, 0.9, 0.7, 1.0), 1.0, -9.8, 0.8, -INF, 3.5)


## A bundle of chaff bursts: a cloud of foil that glints as the strips turn, and hangs there.
static func chaff(at: Vector3, vel: Vector3) -> void:
	if share(at) <= 0.0:
		return
	for side: float in [-1.0, 1.0]:
		var out := vel.cross(Vector3.UP).normalized() * side if vel.length() > 1.0 else Vector3.RIGHT * side
		me.put(SPARKS, at + out, vel * 0.5, 0.12, 0.3, 1.6, Color(1.0, 0.85, 0.6, 1.0), 1.0)
		me.put(WISP2, at + out, vel * 0.5 + out * 2.0, 1.2, 0.5, 2.6, me._tint(GREY, 0.35), 0.0, 0.0, 2.0)
		for i in 5:
			me.put(CHAFF, at + out * 1.5 + me._any(0.8), vel * me._rng.randf_range(0.35, 0.6) + out * me._rng.randf_range(2.0, 7.0) + me._any(2.0), me._about(6.0), 1.0, me._about(9.0, 0.35),
				Color(0.92, 0.94, 1.0, 1.0), 0.0, -0.7, 2.4)


# --- small nodes of their own ---------------------------------------------------------------------------------------
static var _quad: QuadMesh
static var _light_mats := {}

## Something that shines in the air as long as the node is there (a flare, a rocket's motor): `size` m across its halo.
static func light_node(size: float, colour := Color(1.0, 0.86, 0.62), power := 1.0, least := 0.008) -> MeshInstance3D:
	var key := [size, colour, power, least]
	if not _light_mats.has(key):
		_light_mats[key] = _light_mat({"size": size, "colour": colour, "power": power, "least": least})
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2.ONE
	var n := MeshInstance3D.new()
	n.mesh = _quad
	n.material_override = _light_mats[key]
	n.custom_aabb = AABB(Vector3.ONE * -size, Vector3.ONE * 2.0 * size)
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


static func _light_mat(with: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://scripts/fx/fx_light.gdshader")
	m.set_shader_parameter("atlas", load(ATLAS))
	for p: String in with:
		m.set_shader_parameter(p, with[p])
	return m


## A tracer round: give a node streak_mesh() and this, +Z pointing back along its way, as long as its z scale.
static func streak_material(colour: Color, width := 0.34) -> ShaderMaterial:
	return _light_mat({"kind": 1, "colour": colour, "size": width, "least": 0.0016, "power": 1.3})


static func streak_mesh() -> QuadMesh:
	var q := QuadMesh.new()
	q.size = Vector2.ONE
	q.custom_aabb = AABB(Vector3(-0.5, -0.5, -0.5), Vector3.ONE)
	return q


static var _flash: ArrayMesh
static var _flash_mats := [null, null]

## A muzzle flash for a gun firing along -Z: for a 7.62 about `size` 1 (half a metre long). It flickers by itself while
## it is visible; `steady` leaves that to whoever shows it.
static func flash_node(size := 1.0, steady := false) -> MeshInstance3D:
	if _flash == null:
		_flash = _flash_mesh()
	var i := int(steady)
	if _flash_mats[i] == null:
		var m := ShaderMaterial.new()
		m.shader = load("res://scripts/fx/fx_flash.gdshader")
		m.set_shader_parameter("atlas", load(ATLAS))
		m.set_shader_parameter("flicker", 0.0 if steady else 1.0)
		_flash_mats[i] = m
	var n := MeshInstance3D.new()
	n.name = "MuzzleFlash"
	n.mesh = _flash
	n.material_override = _flash_mats[i]
	n.scale = Vector3.ONE * size
	n.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return n


## The star across the muzzle and two tongues crossed along the bore.
static func _flash_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var quad := func(p: Array, cell: int) -> void:
		var o := Vector2(cell % 4, cell / 4) * 0.25
		var uv := [Vector2(0.002, 0.248), Vector2(0.248, 0.248), Vector2(0.248, 0.002), Vector2(0.002, 0.002)]
		for i: int in [0, 1, 2, 0, 2, 3]:
			st.set_uv(o + uv[i])
			st.add_vertex(p[i])
	var r := 0.17
	quad.call([Vector3(-r, -r, -0.03), Vector3(r, -r, -0.03), Vector3(r, r, -0.03), Vector3(-r, r, -0.03)], STAR)
	var w := 0.15
	for a: float in [0.0, PI / 3.0, TAU / 3.0]:
		var u := Vector3(cos(a), sin(a), 0) * w
		quad.call([-u + Vector3(0, 0, 0.02), -u + Vector3(0, 0, -0.56), u + Vector3(0, 0, -0.56), u + Vector3(0, 0, 0.02)], JET)
	return st.commit()
