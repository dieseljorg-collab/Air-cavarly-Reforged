class_name DamageFx
extends Node3D
## Smoke and fire on the model where it is damaged: a smoke trail from each zone that is
## critical or destroyed, flames from one that is burning, and a puff of sparks on every hit.
## Engines, transmission, fuel and the tail boom smoke; the rest only spark. Placed from the
## zone centres in the damage file, so it works on any helicopter. Child of the model node.

const SMOKERS := ["engine", "transmission", "fuel", "tail_boom", "main_rotor"]

var damage: HeliDamageModel
var _smoke := {}          # zone id -> CPUParticles3D
var _fire := {}
var _sparks: CPUParticles3D
## The replay sets these (bit i = damage.zones[i] smoking / burning); -1 = read the damage model.
var forced_smoke := -1
var forced_fire := -1
var _index := {}          # zone id -> index in damage.zones


func _init(d: HeliDamageModel) -> void:
	damage = d
	name = "DamageFx"


func _ready() -> void:
	for i in damage.zones.size():
		_index[damage.zones[i].id] = i
	for z in damage.zones:
		if z.part_of != "" or not SMOKERS.has(z.system):
			continue
		var at := z.center + Vector3(0, z.size.y * 0.5 if z.shape == "box" else 0.0, 0)
		if z.system == "main_rotor":
			at = z.center
		_smoke[z.id] = _emitter(at, Color(0.18, 0.18, 0.18, 0.55), 1.6, 3.5, 40)
		if z.system == "engine" or z.system == "fuel":
			_fire[z.id] = _emitter(at, Color(1.0, 0.45, 0.1, 0.9), 0.5, 0.6, 30)
	_sparks = _emitter(Vector3.ZERO, Color(1.0, 0.85, 0.4, 1.0), 0.06, 0.25, 12)
	_sparks.one_shot = true
	_sparks.explosiveness = 1.0
	_sparks.initial_velocity_min = 3.0
	_sparks.initial_velocity_max = 7.0
	_sparks.spread = 180.0


func _emitter(at: Vector3, color: Color, size: float, life: float, amount: int) -> CPUParticles3D:
	var p := CPUParticles3D.new()
	var m := QuadMesh.new()
	m.size = Vector2(size, size)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = _soft_dot()
	m.material = mat
	p.mesh = m
	p.amount = amount
	p.lifetime = life
	p.local_coords = false
	p.direction = Vector3.UP
	p.spread = 25.0
	p.gravity = Vector3(0, 1.5, 0)
	p.initial_velocity_min = 0.5
	p.initial_velocity_max = 1.5
	p.scale_amount_min = 0.6
	p.scale_amount_max = 1.6
	var g := Gradient.new()
	g.set_color(0, color)
	g.set_color(1, Color(color.r, color.g, color.b, 0.0))
	p.color_ramp = g
	p.position = at
	p.emitting = false
	add_child(p)
	return p


static var _dot: GradientTexture2D

## A round, soft-edged puff so the particles don't look like squares.
static func _soft_dot() -> GradientTexture2D:
	if _dot == null:
		var g := Gradient.new()
		g.set_color(0, Color(1, 1, 1, 1))
		g.set_color(1, Color(1, 1, 1, 0))
		_dot = GradientTexture2D.new()
		_dot.gradient = g
		_dot.fill = GradientTexture2D.FILL_RADIAL
		_dot.fill_from = Vector2(0.5, 0.5)
		_dot.fill_to = Vector2(1.0, 0.5)
		_dot.width = 64
		_dot.height = 64
	return _dot


## Sparks where a round hit (world space).
func spark(at: Vector3) -> void:
	_sparks.global_position = at
	_sparks.restart()


## Which zones smoke and burn right now, as bits (for the replay's recording).
static func zone_bits(d: HeliDamageModel) -> Vector2i:
	var smoke := 0
	var fire := 0
	for i in mini(d.zones.size(), 31):
		var z: HeliDamageModel.Zone = d.zones[i]
		if z.on_fire:
			fire |= 1 << i
		if z.status() >= HeliDamageModel.Status.CRITICAL or z.on_fire:
			smoke |= 1 << i
	return Vector2i(smoke, fire)


func _process(_dt: float) -> void:
	if forced_smoke >= 0:
		for id: String in _smoke:
			(_smoke[id] as CPUParticles3D).emitting = forced_smoke & (1 << int(_index[id])) != 0
		for id: String in _fire:
			(_fire[id] as CPUParticles3D).emitting = forced_fire & (1 << int(_index[id])) != 0
		return
	for id: String in _smoke:
		var z := damage.zone(id)
		(_smoke[id] as CPUParticles3D).emitting = z.status() >= HeliDamageModel.Status.CRITICAL or z.on_fire
	for id: String in _fire:
		(_fire[id] as CPUParticles3D).emitting = damage.zone(id).on_fire
