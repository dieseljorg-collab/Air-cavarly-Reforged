class_name A10Outside
extends Node3D
## The A-10 seen from outside. It only shows what A10Systems says: control surfaces, speed brakes, canopy, ladder,
## refuelling door, turning fans, gun barrels, lights and the loads on the pylons. From the pilot's seat the front
## of it is hidden, because the cockpit model stands there. The model is built by tools/a10/ext/build.py.

const MODEL := "res://models/a10/a10.glb"
const NOSE := 2.735                       # the cockpit's origin lies this far aft of the gun's muzzle
const ORIGIN := 8.0                       # and the model's origin this far
const MISSILES := [3, 9, 11]
## parts that would stand in the pilot's way
const FRONT := ["A10_Front", "A10_Windscreen", "A10_Glass", "A10_Canopy", "A10_Pit", "A10_Pilot", "A10_NoseDoor", "A10_Gear_N", "A10_Gun", "A10_ReceiverDoor", "A10_Ladder"]

var gear := 1.0                           # 1 down .. 0 up
var from_seat := true
var model: Node3D
var _n := {}                              # name -> Node3D
var _rest := {}                           # name -> its transform at rest
var _shown := {}                          # eased values
var _fall := {}                           # station -> [speed, seconds]
var _glow := {}                           # light -> Array of MeshInstance3D
var _ladder := 0.0
var _rods := {}                           # "L_up" -> [node, foot on the aileron's nose box, head on the brake]


func _ready() -> void:
	position = Vector3(0, A10Ramp.GROUND, ORIGIN - NOSE)
	model = (load(MODEL) as PackedScene).instantiate()
	add_child(model)
	for c: Node in model.find_children("*", "Node3D", true, false):
		_n[String(c.name)] = c
		_rest[String(c.name)] = (c as Node3D).transform
	var glass := StandardMaterial3D.new()
	glass.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	glass.albedo_color = Color(0.30, 0.38, 0.38, 0.20)
	glass.roughness = 0.04
	glass.metallic_specular = 0.9
	var dim := {}
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		for k in m.mesh.get_surface_count():
			var mat := m.mesh.surface_get_material(k)
			if mat and "Glass" in mat.resource_name:
				m.set_surface_override_material(k, glass)
				m.set_meta("glass", true)
			elif mat is BaseMaterial3D:
				# the desert sun is set for the dark cockpit; out here it would bleach the camouflage
				m.set_surface_override_material(k, _shaded(mat, dim))
	_make_rods()
	_make_glows()
	view(true)


func _shaded(mat: BaseMaterial3D, seen: Dictionary) -> BaseMaterial3D:
	if not seen.has(mat):
		var d: BaseMaterial3D = mat.duplicate()
		var k := 0.62 if mat.albedo_texture else 0.70
		d.albedo_color = Color(mat.albedo_color.r * k, mat.albedo_color.g * k, mat.albedo_color.b * k, mat.albedo_color.a)
		seen[mat] = d
	return seen[mat]


## From the pilot's seat, or from outside.
func view(seat: bool) -> void:
	from_seat = seat
	for k: String in FRONT:
		if _n.has(k): _n[k].visible = not seat
	for m: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		m.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF if seat or m.has_meta("glass") else GeometryInstance3D.SHADOW_CASTING_SETTING_ON


## Turns a part about its hinge, which is its own x axis. Positive: the trailing edge goes down on a wing or
## tailplane, right on a rudder.
func _hinge(id: String, deg: float) -> void:
	var r: Transform3D = _rest[id]
	var way := signf(r.basis.x.x) if absf(r.basis.x.x) > 0.5 else 1.0
	_n[id].transform = Transform3D(r.basis * Basis(Vector3.RIGHT, deg_to_rad(deg) * way), r.origin)


## A speed brake half: it opens on its own hinge at the skin and goes along with the whole aileron.
func _brake(id: String, side: String, deg: float) -> void:
	_hinge(id, deg)
	var mid := "A10_Aileron_mid_" + side
	_n[id].transform = _n[mid].transform * (_rest[mid] as Transform3D).affine_inverse() * _n[id].transform


func _ease(id: String, goal: float, dt: float, rate: float) -> float:
	_shown[id] = move_toward(_shown.get(id, goal), goal, rate * dt)
	return _shown[id]


func step(s: A10Systems, stick: Vector2, pedals: float, lights: Dictionary, dt: float) -> void:
	# without hydraulics the stick only reaches the small tabs: the surfaces barely move
	var power := 1.0 if s.hyd[0] > 900.0 or s.hyd[1] > 900.0 else 0.12
	var roll := _ease("roll", (stick.x + s.trim["roll"] * 0.25) * power, dt, 5.0)
	var pull := _ease("pull", (stick.y + s.trim["pitch"] * 0.25) * power, dt, 5.0)
	var yaw := _ease("yaw", (pedals + s.trim["yaw"] * 0.25) * power, dt, 5.0)
	var air := s.brakes_air * 80.0
	_shown["brake"] = s.brakes_air
	for side: String in ["L", "R"]:
		var a := roll * 20.0 * (1.0 if side == "L" else -1.0)
		_hinge("A10_Aileron_mid_" + side, a)
		_brake("A10_Aileron_up_" + side, side, -air)
		_brake("A10_Aileron_low_" + side, side, air)
		_push_rods(side)
		_hinge("A10_Flap1_" + side, s.flaps)
		_hinge("A10_Flap2_" + side, s.flaps)
		_hinge("A10_Elevator_" + side, -pull * (25.0 if pull > 0.0 else 10.0))
		_hinge("A10_Rudder_" + side, yaw * 25.0)
		_hinge("A10_Gear_" + side, (1.0 - gear) * 84.0)
		var fan: float = s.fan[0 if side == "L" else 1]
		_n["A10_Fan_" + side].rotate_object_local(Vector3.UP, fan * 0.32 * dt)
	_hinge("A10_Gear_N", (1.0 - gear) * 97.0)
	_hinge("A10_ReceiverDoor", s.aar_door * 33.0)
	_hinge("A10_Canopy", s.canopy * 48.0)
	_n["A10_NoseDoor"].visible = not from_seat and gear > 0.02
	_n["A10_Canopy"].visible = not from_seat and not s.canopy_lost
	_n["A10_Pilot"].visible = not from_seat and not s.ejected
	_ladder = move_toward(_ladder, 1.0 if s.ladder else 0.0, dt * 0.9)
	_n["A10_Ladder"].visible = not from_seat and _ladder > 0.02
	_n["A10_Ladder"].position = _rest["A10_Ladder"].origin + Vector3(0.18, 1.12, 0) * (1.0 - _ladder)
	if s.firing: _n["A10_Gun"].rotate_object_local(Vector3.UP, 38.0 * dt)
	_loads(s, dt)
	for k: String in _glow:
		var x: float = lights.get(k, 0.0)
		for g: MeshInstance3D in _glow[k]:
			g.visible = x > 0.01 and not (from_seat and g.has_meta("front"))
			g.transparency = 1.0 - clampf(x, 0.0, 1.0)


## A load that was let go: missiles fly off ahead, everything else drops onto the ramp.
func _loads(s: A10Systems, dt: float) -> void:
	for n in range(1, 12):
		var id := "A10_Store_%d" % n
		if not _n.has(id): continue
		var o: Node3D = _n[id]
		if not s.fired_off.has(n):
			if _fall.has(n):
				_fall.erase(n)
				o.transform = _rest[id]
			o.visible = true
			continue
		var f: Array = _fall.get_or_add(n, [0.0, 0.0])
		f[1] += dt
		if n in MISSILES:
			f[0] += 160.0 * dt
			o.position.z -= f[0] * dt
			o.visible = f[1] < 3.0
		else:
			f[0] += 9.8 * dt
			o.position.y = maxf(o.position.y - f[0] * dt, 0.42 if n in [4, 8] else 0.36)
			o.visible = f[1] < 20.0


# --- the push rods of the speed brakes ---------------------------------------------------------------------
const RODS := [5.57, 6.5, 7.49]           # metres out from the middle, as in tools/a10/ext/a10_hull.py


## Three rods to each half of each aileron, one mesh a half: they run from the nose box to the brake's inside.
func _make_rods() -> void:
	var steel := StandardMaterial3D.new()
	steel.albedo_color = Color(0.42, 0.43, 0.44)
	steel.metallic = 0.6
	steel.roughness = 0.35
	for side: String in ["L", "R"]:
		var hinge: Transform3D = _rest["A10_Aileron_mid_" + side]
		var along := hinge.basis.x.normalized() * signf(hinge.basis.x.x)      # toward starboard
		var up := Vector3.BACK.cross(along).normalized()
		var mid: float = absf(hinge.origin.x)
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		for out: float in RODS:
			var x := (out - mid) / absf(along.x) * (1.0 if side == "R" else -1.0)
			for part: Array in [[0.0, 0.42, 0.019], [0.4, 1.0, 0.012]]:          # jack, then its bright rod
				_tube(st, x, part[0], part[1], part[2])
		var o := MeshInstance3D.new()
		o.mesh = st.commit()
		o.material_override = steel
		o.visible = false
		model.add_child(o)
		for half: String in ["up", "low"]:
			var r := o if half == "up" else o.duplicate() as MeshInstance3D
			if half == "low": model.add_child(r)
			var s := 1.0 if half == "up" else -1.0
			_rods[side + "_" + half] = [r, hinge.origin + Vector3.BACK * 0.11 + up * 0.02 * s, hinge.origin + Vector3.BACK * 0.16 - up * 0.07 * s, along]


## A tube of radius r at x, from share a to share b of the rod's length (its z axis, 0..1).
func _tube(st: SurfaceTool, x: float, a: float, b: float, r: float) -> void:
	for k in 8:
		var p := TAU * k / 8.0
		var q := TAU * (k + 1) / 8.0
		var u := Vector3(cos(p), sin(p), 0)
		var v := Vector3(cos(q), sin(q), 0)
		for e: Array in [[u, a], [u, b], [v, a], [v, a], [u, b], [v, b]]:
			st.set_normal(e[0])
			st.add_vertex(Vector3(x, 0, e[1]) + e[0] * r)


func _push_rods(side: String) -> void:
	for half: String in ["up", "low"]:
		var rod: Array = _rods[side + "_" + half]
		var box := "A10_Aileron_mid_" + side
		var brake := "A10_Aileron_%s_%s" % [half, side]
		var foot: Vector3 = _n[box].transform * ((_rest[box] as Transform3D).affine_inverse() * rod[1])
		var head: Vector3 = _n[brake].transform * ((_rest[brake] as Transform3D).affine_inverse() * rod[2])
		var way := head - foot
		var node: MeshInstance3D = rod[0]
		node.visible = _shown.get("brake", 0.0) > 0.03
		var x: Vector3 = rod[3]
		node.transform = Transform3D(Basis(x, way.cross(x).normalized(), way), foot)


# --- lights --------------------------------------------------------------------------------------------------
func _make_glows() -> void:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color.WHITE, Color(1, 1, 1, 0.35), Color(1, 1, 1, 0)])
	g.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	var tex := GradientTexture2D.new()
	tex.gradient = g
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 64
	tex.height = 64
	# light, metres aft of the muzzle, up, starboard, size, colour, on the front part
	for v: Array in [["position", 8.72, 2.40, -8.80, 0.5, Color(1, 0.10, 0.05), false], ["position", 8.72, 2.40, 8.80, 0.5, Color(0.1, 1, 0.3), false], ["position", 16.24, 2.225, 0, 0.4, Color.WHITE, false],
			["position", 15.76, 4.36, -2.90, 0.3, Color.WHITE, false], ["position", 15.76, 4.36, 2.90, 0.3, Color.WHITE, false],
			["anti", 5.76, 3.40, 0, 1.1, Color(1, 0.96, 0.92), false], ["anti", 11.4, 1.64, 0, 1.1, Color(1, 0.96, 0.92), false], ["anti", 8.72, 2.40, -8.80, 1.1, Color(1, 0.96, 0.92), false], ["anti", 8.72, 2.40, 8.80, 1.1, Color(1, 0.96, 0.92), false],
			["landing", 3.03, 1.33, 0.34, 1.3, Color(1, 0.96, 0.85), true], ["taxi", 3.03, 0.90, 0.34, 1.0, Color(1, 0.96, 0.85), true], ["receiver", 1.0, 2.62, 0, 0.35, Color(1, 0.96, 0.85), true]]:
		var q := QuadMesh.new()
		q.size = Vector2.ONE * float(v[4])
		_add_glow(v[0], q, _glow_mat(v[5], tex), Vector3(v[3], v[2], v[1] - ORIGIN), v[6])
	# the green strips for night formation
	for side: float in [-1.0, 1.0]:
		for v: Array in [[14.765, 4.01, 3.005, 0.05, 0.46, false], [10.35, 2.12, 0.655, 0.50, 0.05, false], [1.32, 2.23, 0.545, 0.36, 0.05, true]]:
			var q := QuadMesh.new()
			q.size = Vector2(v[3], v[4])
			var m := _glow_mat(Color(0.45, 0.95, 0.35), null)
			_add_glow("formation", q, m, Vector3(side * (float(v[2]) + 0.012), v[1], v[0] - ORIGIN), v[5]).rotation_degrees = Vector3(0, 90.0 * side + (12.0 * side if v[5] else 0.0), 0)


func _glow_mat(col: Color, tex: Texture2D) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.albedo_color = col
	if tex:
		m.albedo_texture = tex
		m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	return m


func _add_glow(k: String, mesh: Mesh, mat: Material, at: Vector3, front: bool) -> MeshInstance3D:
	var o := MeshInstance3D.new()
	o.mesh = mesh
	o.material_override = mat
	o.position = at
	o.visible = false
	o.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	if front: o.set_meta("front", true)
	add_child(o)
	if not _glow.has(k): _glow[k] = []
	_glow[k].append(o)
	return o
