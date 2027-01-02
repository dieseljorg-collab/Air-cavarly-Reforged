class_name FixedGun
extends RefCounted
## A gun fixed to the airframe and fired by the pilot, who aims it by pointing the nose (the
## Gazelle's GIAT M621 20 mm on the right outrigger). Numbers come from AircraftDef.fixed_gun.
##
## The muzzle is the model's `muzzle_node` empty when it has one, else `muzzle` (model frame).
## The flash node (exported visible) is hidden at rest and flickers while the gun fires.
## Twin guns (the AH-6's two M134s): `muzzle_nodes` / `flash_nodes` list one per gun and the
## rounds alternate between them; `spin_nodes` (barrel clusters) spin about their local Z,
## winding up over `spin_up` seconds before the first round; `tracer_every` (default 3).

var def: AircraftDef
var model: Node3D
var bullets: Bullets
var ammo := 0
var rounds := 0
var firing := false          # trigger held and rounds going out (for sound and the HUD)
var shots := 0               # rounds fired since the start (tracer count, tests)
var _cool := 0.0
var _muzzle: Node3D
var _flash: Node3D
var _muzzles: Array[Node3D] = []
var _flashes: Array[Node3D] = []
var _flash_size := 1.0
var _old: Array[Node3D] = []         # the model's own flashes, never shown: Fx's are used
var _spinners: Array[Node3D] = []
var _spin := 0.0             # barrel speed, 0..1
var _gun_i := 0              # which of the twin guns fires next
var _rng := RandomNumberGenerator.new()


func _init(m: Node3D, d: AircraftDef) -> void:
	model = m
	def = d
	rounds = int(d.fixed_gun.get("rounds", 0))
	ammo = rounds
	var muzzle_name := str(d.fixed_gun.get("muzzle_node", ""))
	var flash_name := str(d.fixed_gun.get("flash_node", ""))
	if model and muzzle_name != "":
		_muzzle = model.find_child(muzzle_name, true, false) as Node3D
	if model and flash_name != "":
		_flash = model.find_child(flash_name, true, false) as Node3D
	if _flash:
		_flash.visible = false
	if model:
		for n in d.fixed_gun.get("muzzle_nodes", []):
			var mz := model.find_child(str(n), true, false) as Node3D
			if mz:
				_muzzles.append(mz)
		for n in d.fixed_gun.get("flash_nodes", []):
			var f := model.find_child(str(n), true, false) as Node3D
			if f:
				_old.append(f)
				f.visible = false
		for n in d.fixed_gun.get("spin_nodes", []):
			var b := model.find_child(str(n), true, false) as Node3D
			if b:
				_spinners.append(b)
	if model and rounds > 0:
		if _flash:
			_old.append(_flash)
		_flash = null
		for mz: Node3D in (_muzzles if not _muzzles.is_empty() else [_muzzle]):
			_flashes.append(_make_flash(mz))


## A flash at muzzle `m` (null: where the def says it is), firing along the aircraft's nose.
func _make_flash(m: Node3D) -> Node3D:
	_flash_size = 1.4 * (Fx.calibre(round_id()) / 7.62) ** 0.7
	var f := Fx.flash_node(_flash_size, true)
	f.visible = false
	var turn := Basis.IDENTITY
	if m:
		var n: Node = m
		while n and n != model:          # the model need not be in the tree yet
			turn = (n as Node3D).transform.basis * turn if n is Node3D else turn
			n = n.get_parent()
		m.add_child(f)
	else:
		model.add_child(f)
		f.position = def.fixed_gun.get("muzzle", Vector3.ZERO)
	var hold := Node3D.new()             # its own frame, so that a flash can be scaled at will
	f.get_parent().add_child(hold)
	f.reparent(hold, false)
	hold.transform = Transform3D(turn.orthonormalized().inverse(), f.position)
	f.position = Vector3.ZERO
	return f


## Whether a muzzle flash can be seen now.
func flash_lit() -> bool:
	return _flashes.any(func(f: Node3D) -> bool: return f.is_visible_in_tree())


## The parts that spin, move or flash.
func moving_nodes() -> Array:
	var out: Array = _old.duplicate()
	out.append_array(_flashes)
	out.append_array(_spinners)
	return out


## Several rounds a frame where the gun is faster than the frames (the attack jets' Gatlings); without it, one at most.
var catch_up := false


func fitted() -> bool:
	return rounds > 0


func rearm() -> void:
	ammo = rounds


## The muzzle in world space, pointing where the rounds go (-Z forward).
func muzzle_transform() -> Transform3D:
	var heli_xf := model.global_transform if model else Transform3D.IDENTITY
	var p: Vector3 = heli_xf * (def.fixed_gun.get("muzzle", Vector3.ZERO) as Vector3)
	if not _muzzles.is_empty():
		p = _muzzles[_gun_i % _muzzles.size()].global_position
	elif _muzzle:
		p = _muzzle.global_position
	# the gun is harmonised with the aircraft's nose (a few mils down, set in the def)
	var down: float = def.fixed_gun.get("depression_deg", 0.0)
	var b := heli_xf.basis.orthonormalized() * Basis(Vector3.RIGHT, -deg_to_rad(down))
	return Transform3D(b, p)


## Muzzle velocity of the round (m/s).
func velocity() -> float:
	return float(def.fixed_gun.get("velocity", Ballistics.velocity(round_id())))


func round_id() -> String:
	return str(def.fixed_gun.get("round", "762x51"))


func update(dt: float, trigger: bool, carrier_vel: Vector3) -> void:
	_cool = maxf(_cool - dt, -0.1 if catch_up and firing else 0.0)
	# electric Gatlings wind up before the first round and run down after the last
	var spin_up: float = def.fixed_gun.get("spin_up", 0.0)
	if spin_up > 0.0:
		_spin = clampf(_spin + dt / spin_up * (1.0 if trigger and ammo > 0 else -0.7), 0.0, 1.0)
	for b in _spinners:
		b.rotate_object_local(Vector3.FORWARD, _spin * 50.0 * dt)
	firing = trigger and ammo > 0 and (spin_up <= 0.0 or _spin >= 0.999)
	if firing:
		var rate: float = def.fixed_gun.get("fire_rate", 10.0)
		var spread: float = def.fixed_gun.get("spread", 0.003)
		while _cool <= 0.0 and ammo > 0:
			_cool += 1.0 / rate
			ammo -= 1
			shots += 1
			var xf := muzzle_transform()
			var dir := -xf.basis.z
			dir = (dir + xf.basis.x * _rng.randfn(0.0, spread) + xf.basis.y * _rng.randfn(0.0, spread)).normalized()
			if bullets:
				bullets.fire(xf.origin, dir, carrier_vel, shots % int(def.fixed_gun.get("tracer_every", 3)) == 0, round_id(), velocity())
			_gun_i += 1
	else:
		_cool = maxf(_cool, 0.0)
	# muzzle flash: random size and roll every frame while firing
	for i in _flashes.size():
		var fl := _flashes[i]
		fl.visible = firing and _rng.randf() > 0.25
		if fl.visible:
			var fs := _rng.randf_range(0.7, 1.25)
			fl.scale = Vector3.ONE * _flash_size * fs


## Where the rounds fired now would strike the ground (world), flying them through Ballistics
## with the aircraft's velocity; INF if they don't come down within `max_t` seconds. The HUD's
## gunsight pipper.
func impact_point(carrier_vel: Vector3, ground_height: Callable, max_t := 3.0) -> Vector3:
	var xf := muzzle_transform()
	var p := xf.origin
	var v := -xf.basis.z * velocity() + carrier_vel
	var k := Ballistics.drag(round_id())
	var dt := 1.0 / 30.0
	var t := 0.0
	while t < max_t:
		var nv := Ballistics.step_velocity(v, k, dt)
		var np := p + nv * dt
		var g: float = ground_height.call(np) if ground_height.is_valid() else 0.0
		if np.y <= g:
			var f := (p.y - g) / maxf(p.y - np.y, 0.0001)
			return p.lerp(np, clampf(f, 0.0, 1.0))
		p = np
		v = nv
		t += dt
	return Vector3.INF
