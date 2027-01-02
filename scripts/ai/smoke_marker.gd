class_name SmokeMarker
extends CPUParticles3D
## A coloured smoke grenade burning on the ground: a thick puff that drifts up and spreads,
## for MARK_TIME seconds, then fades and frees itself. Green marks friendlies, red the target.

const GREEN := Color(0.35, 0.85, 0.35)
const RED := Color(0.95, 0.25, 0.2)
const VIOLET := Color(0.7, 0.35, 0.95)
const YELLOW := Color(1.0, 0.85, 0.2)
const BURN := 45.0

var _left := BURN


static func pop(parent: Node, at: Vector3, colour: Color, burn := BURN) -> SmokeMarker:
	var s := SmokeMarker.new()
	s._left = burn
	s.name = "Smoke"
	s.amount = 90
	s.lifetime = 10.0
	s.preprocess = 2.0
	s.local_coords = false
	s.direction = Vector3.UP
	s.spread = 14.0
	s.initial_velocity_min = 2.0
	s.initial_velocity_max = 3.6
	s.gravity = Vector3(0.6, 0.25, 0.2)       # a little breeze
	s.damping_min = 0.2
	s.damping_max = 0.4
	s.scale_amount_min = 0.8
	s.scale_amount_max = 1.2
	var grow := Curve.new()
	grow.add_point(Vector2(0, 0.45))
	grow.add_point(Vector2(1, 2.2))
	s.scale_amount_curve = grow
	var fade := Gradient.new()
	fade.offsets = PackedFloat32Array([0.0, 0.15, 1.0])
	fade.colors = PackedColorArray([Color(colour, 0.0), Color(colour, 0.95), Color(colour.lerp(Color(0.8, 0.8, 0.8), 0.4), 0.0)])
	s.color_ramp = fade
	var q := QuadMesh.new()
	q.size = Vector2(6.0, 6.0)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.billboard_keep_scale = true            # or puffs still waiting to rise show as a black ball
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _puff()
	q.material = mat
	s.mesh = q
	s.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	s.position = at + Vector3(0, 0.3, 0)       # the parent sits at the world origin
	parent.add_child(s)
	s.emitting = true
	Sight.add_smoke(at, burn)
	return s


static var _puff_tex: Texture2D


## A soft round puff.
static func _puff() -> Texture2D:
	if _puff_tex:
		return _puff_tex
	var g := Gradient.new()
	g.offsets = PackedFloat32Array([0.0, 0.5, 1.0])
	g.colors = PackedColorArray([Color(1, 1, 1, 1), Color(1, 1, 1, 0.55), Color(1, 1, 1, 0)])
	var t := GradientTexture2D.new()
	t.gradient = g
	t.fill = GradientTexture2D.FILL_RADIAL
	t.fill_from = Vector2(0.5, 0.5)
	t.fill_to = Vector2(1.0, 0.5)
	t.width = 64
	t.height = 64
	_puff_tex = t
	return t


func _process(dt: float) -> void:
	_left -= dt
	if _left <= 0.0 and emitting:
		emitting = false
	if _left < -lifetime:
		queue_free()
