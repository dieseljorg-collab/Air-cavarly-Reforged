class_name EnemyBase
extends Node3D
## The Soviet command post behind the border, seen once: by a prisoner who is marched to the dugout. Tent, dugout,
## aerial and boxes (models/captive/camp.glb) and the vehicles of the mode, set on the real land. +z is the way he
## comes from. Captivity builds it, steps it and takes it away again.

const CAMP := "res://models/captive/camp.glb"
const LOOK_NEAR := Vector2(20500, -14400)      # by the guns (DefensePlan.BATTERY)
const ROOM := 46.0
const FROM := 17.0                             # m he walks, from here to there
const TO := 4.6
const EYE := 1.62
## Vehicles: kind, place, heading. They stand at the edges, clear of the way.
const VEHICLES := [["btr70", Vector2(8.6, 2.0), -2.5], ["ural", Vector2(-7.2, 15.0), 0.35], ["bmp2", Vector2(14.5, -7.0), -2.2], ["brdm2", Vector2(11.8, 11.5), -1.35],
	["uralfuel", Vector2(-16.0, -12.5), 1.2], ["t80bv", Vector2(21.0, 3.0), -1.9]]
const THINGS := [["Dugout", Vector2(0, 0), 0.0], ["Tent", Vector2(-10.5, 0.5), 0.35], ["Mast", Vector2(6.4, -7.5), 0.0], ["Stores", Vector2(4.6, 3.4), -0.5]]
## Men who stand about: place, which way they look.
const MEN := [[Vector2(1.75, 3.0), 2.7], [Vector2(-3.4, 6.2), 2.2], [Vector2(-4.5, 6.9), -0.6], [Vector2(7.1, 6.6), 1.9], [Vector2(-8.0, 5.8), 2.6], [Vector2(13.0, 1.0), 0.5]]

var place := Vector3.ZERO
var cam := Camera3D.new()
var _battle: Battlefield
var _escort: Array[Soldier] = []
var _men: Array[Soldier] = []
var _t := 0.0

static var _spot := Vector3.INF


## Level open ground near the guns, the flattest of those found. The same one the whole game long.
static func find_place() -> Vector3:
	if _spot != Vector3.INF:
		return _spot
	var land := CombatMath.ground as Terrain
	var rng := RandomNumberGenerator.new()
	rng.seed = 39
	var best := INF
	for room: float in [ROOM, 30.0]:
		for p in FieldFinder.find(land, LOOK_NEAR, 1500.0, 14, room, 60.0, rng):
			var h := land.height(p.x, p.y)
			var steep := 0.0
			for k in 8:
				var q := p + Vector2.from_angle(k * TAU / 8.0) * 16.0
				steep = maxf(steep, absf(land.height(q.x, q.y) - h))
			if steep < best:
				best = steep
				_spot = Vector3(p.x, h, p.y)
		if _spot != Vector3.INF:
			break
	if _spot == Vector3.INF:
		_spot = Vector3(LOOK_NEAR.x, land.height(LOOK_NEAR.x, LOOK_NEAR.y), LOOK_NEAR.y)
	return _spot


func setup(b: Battlefield, at: Vector3, dark: bool) -> void:
	_battle = b
	place = at
	Vegetation.clear_spot(b, at, 30.0)
	var camp := (load(CAMP) as PackedScene).instantiate()
	for t: Array in THINGS:
		var from := camp.find_child(t[0], true, false) as MeshInstance3D
		var mi := MeshInstance3D.new()
		mi.name = t[0]
		mi.mesh = from.mesh
		add_child(mi)
		mi.global_transform = Transform3D(Basis(Vector3.UP, t[2]), _on(t[1]))
	camp.free()
	for v: Array in VEHICLES:
		var at2 := _on(v[1])
		var car := VehicleView.new(VehicleBrain.new(0, SoldierBrain.ENEMY, v[0], at2, v[2]))
		add_child(car)
		car.global_transform = Transform3D(_slope(v[1], 2.6) * Basis(Vector3.UP, v[2]), at2)
	for i in MEN.size():
		_men.append(_man(i, MEN[i][0], MEN[i][1]))
	_escort = [_man(20, Vector2(0.75, FROM - 3.2), 0.0), _man(21, Vector2(-1.35, FROM - 0.9), 0.0)]
	if dark:
		for l: Array in [[Vector2(1.5, 2.2), 3.2, 3.0], [Vector2(-7.5, 4.5), 3.4, 2.4]]:
			var o := OmniLight3D.new()
			o.light_color = Color(1.0, 0.80, 0.52)
			o.light_energy = l[2]
			o.omni_range = 14.0
			add_child(o)
			o.global_position = _on(l[0]) + Vector3(0, l[1], 0)
	cam.fov = 64.0
	cam.near = 0.05
	cam.far = 6000.0
	add_child(cam)
	step(0.0, 0.0)


func _on(p: Vector2) -> Vector3:
	var q := place + Vector3(p.x, 0, p.y)
	q.y = _battle.ground_y(q)
	return q


func _slope(p: Vector2, r: float) -> Basis:
	var x := (_on(p + Vector2(r, 0)) - _on(p - Vector2(r, 0))).normalized()
	var z := (_on(p + Vector2(0, r)) - _on(p - Vector2(0, r))).normalized()
	var up := z.cross(x).normalized()
	x = (x - up * x.dot(up)).normalized()
	return Basis(x, up, x.cross(up))


func _man(i: int, p: Vector2, facing: float) -> Soldier:
	var b := SoldierBrain.new(9000 + i, SoldierBrain.ENEMY, _on(p))
	b.regular = true
	b.facing = facing
	var s := Soldier.new(b)
	add_child(s)
	return s


## k: 0 at the truck, 1 at the door.
func step(dt: float, k: float) -> void:
	_t += dt
	var z := lerpf(FROM, TO, clampf(k, 0.0, 1.0))
	for i in 2:
		var b := _escort[i].brain
		var p := Vector2([0.55, -1.15][i], z - [2.9, 0.75][i])
		if i == 0:                                       # the man in front steps aside before the door
			p.x = lerpf(0.55, 1.5, smoothstep(0.55, 0.9, k))
			p.y = maxf(p.y, 2.6)
		var at := _on(p)
		b.moving = b.pos.distance_to(at) > 0.001
		b.pos = at
		b.facing = 0.0
	for s in _escort + _men:
		s.sync(dt, Transform3D.IDENTITY, false)
	# he limps
	var limp := absf(sin(_t * 3.0)) * 0.035 + absf(sin(_t * 1.5)) * 0.03
	var eye := _on(Vector2(0, z))
	cam.global_position = eye + Vector3(sin(_t * 1.5) * 0.035, EYE - 0.05 + limp, 0)
	var yaw := 0.42 * sin(clampf(k * 1.25, 0.0, 1.0) * TAU * 0.98) * (1.0 - smoothstep(0.7, 1.0, k))
	cam.rotation = Vector3(-0.05 - 0.07 * smoothstep(0.75, 1.0, k) + sin(_t * 3.0) * 0.006, yaw, sin(_t * 1.5) * 0.022)
