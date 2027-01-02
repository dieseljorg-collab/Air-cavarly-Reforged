class_name SunGlint
extends Node3D
## The sun flashing on an aircraft. Two small stars, one for the glass and one for bare metal, stand where the surface
## mirrors the sun into the camera: on a round canopy the flash wanders along as the aircraft turns, a flat pane flashes for
## a moment. From the seat, the scratches in the windscreen light up round the sun instead. The places come from
## data/detail_<model>.json (tools/detail/build.py). No light and no texture: at most two small quads, and nothing is
## worked out at night, under cloud or from far away.

const RANGE := 900.0
const FULL_SUN := 1.1                # the sun's strength on a clear day (WeatherDef), flashes fade below it
const NO_SUN := 0.45                 # a closed deck of cloud, or the moon
const SCRATCH_AT := 25.0             # the scratches' light is drawn this far off, so that frames and roof cut it out (m)
const SCRATCH_WIDE := 0.30           # its half width as a share of that

static var enabled := true
static var _quad: QuadMesh

var sun: DirectionalLight3D
var model: Node3D
var _groups := [[], []]              # glass, metal: [[node, places, ways, turns, panes], ...]
var _stars: Array[MeshInstance3D] = []
var _power := [0.0, 0.0]
var _inside: MeshInstance3D
var _skip := 0


static func fit(m: Node3D, model_path: String) -> SunGlint:
	var parts: Dictionary = AircraftDetails.data_of(model_path)["parts"]
	if not enabled or parts.is_empty() or DisplayServer.get_name() == "headless":
		return null
	var g := SunGlint.new()
	g.name = "SunGlint"
	g.model = m
	g.read(parts)
	m.add_child(g)
	return g


func read(parts: Dictionary) -> void:
	for part: String in parts:
		var on: Node3D = model if part == "." else model.find_child(part, true, false) as Node3D
		for k in 2:
			var rows: Array = (parts[part] as Dictionary).get(["glass", "metal"][k], [])
			if on == null or rows.is_empty():
				continue
			var p := PackedVector3Array()
			var n := PackedVector3Array()
			var t := PackedFloat32Array()
			var on_pane := PackedInt32Array()
			for r: Array in rows:
				p.append(Vector3(r[0], r[1], r[2]))
				n.append(Vector3(r[3], r[4], r[5]))
				t.append(r[6])
				on_pane.append(int(r[7]))
			(_groups[k] as Array).append([on, p, n, t, on_pane])


func _ready() -> void:
	if _quad == null:
		_quad = QuadMesh.new()
		_quad.size = Vector2(2, 2)
	for k in 3:
		var mi := MeshInstance3D.new()
		mi.name = ["OnGlass", "OnMetal", "Scratches"][k]
		mi.mesh = _quad
		mi.top_level = true
		mi.visible = false
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mi.set_meta("damage_mark", true)         # no part of the airframe: not bent, torn off, hit or joined
		var m := ShaderMaterial.new()
		m.shader = preload("res://scripts/aircraft/sun_glint.gdshader")
		m.set_shader_parameter("kind", 1.0 if k == 2 else 0.0)
		m.render_priority = 2
		mi.material_override = m
		add_child(mi)
		if k < 2:
			_stars.append(mi)
		else:
			_inside = mi


## How strongly the sun shines, 0 under cloud and at night.
static func sunshine(s: DirectionalLight3D) -> float:
	if s == null or not is_instance_valid(s) or not s.is_inside_tree() or not s.visible:
		return 0.0
	return clampf((s.light_energy - NO_SUN) / (FULL_SUN - NO_SUN), 0.0, 1.0)


## Where a group of places mirrors the sun to the camera: [strength 0..1, place], both directions in the same space.
## The places of the best pane are blended, so that the flash glides over a round one and never lies between two.
static func mirrored(p: PackedVector3Array, n: PackedVector3Array, turn: PackedFloat32Array, pane: PackedInt32Array, to_sun: Vector3, cam: Vector3) -> Array:
	var best := 0.0
	var on := -1
	var near := PackedInt32Array()
	var how := PackedFloat32Array()
	for i in p.size():
		var c := (cam - p[i]).normalized()
		var d := n[i].dot((to_sun + c).normalized())
		if d < 0.93:
			continue
		var wide := turn[i] + 0.02
		var w := exp(-2.0 * (1.0 - d) / (wide * wide * 0.6))        # 2 (1 - d): the angle it misses by, squared
		near.append(i)
		how.append(w)
		if w > best:
			best = w
			on = pane[i]
	var at := Vector3.ZERO
	var sum := 0.0
	for k in near.size():
		if pane[near[k]] == on:
			at += p[near[k]] * how[k]
			sum += how[k]
	return [smoothstep(0.10, 0.75, best), at / sum] if sum > 0.0 else [0.0, at]


func _process(dt: float) -> void:
	_skip = (_skip + 1) % 2
	var shine := sunshine(_the_sun())
	var cam := get_viewport().get_camera_3d()
	if shine <= 0.0 or cam == null or not model.is_visible_in_tree():
		_hide()
		return
	var eye := cam.global_position
	var far := eye.distance_to(global_position)
	if far > RANGE:
		_hide()
		return
	var to_sun := sun.global_basis.z
	var colour := Vector3(sun.light_color.r, sun.light_color.g, sun.light_color.b)
	var h := model.get_parent() as Helicopter
	var view := cam as HeliCamera
	var mine := view != null and h != null and view.target == h
	var pilot := mine and view.pilot_view()
	var seated := pilot or mine and (h.guns != null and h.guns.station != "" or view.controls != null and view.controls.sight_mode)
	_inside.visible = pilot and -cam.global_basis.z.dot(to_sun) > 0.35
	if seated:
		for s in _stars:
			s.visible = false
		if _inside.visible:
			var look := Basis.looking_at(-to_sun, Vector3.UP if absf(to_sun.y) < 0.99 else Vector3.RIGHT)
			_inside.global_transform = Transform3D(look.scaled(Vector3.ONE * SCRATCH_AT * SCRATCH_WIDE), eye + to_sun * SCRATCH_AT)
			_paint(_inside, colour, shine * 0.55)
		return
	if _skip == 0 and far > 120.0:
		return                                           # far ones every other frame
	for k in 2:
		var power := 0.0
		var at := Vector3.ZERO
		for g: Array in _groups[k]:
			var on: Node3D = g[0]
			if not is_instance_valid(on) or not on.is_visible_in_tree():
				continue
			var inv := on.global_transform.affine_inverse()
			var r := mirrored(g[1], g[2], g[3], g[4], (inv.basis * to_sun).normalized(), inv * eye)
			if r[0] > power:
				power = r[0]
				at = on.global_transform * (r[1] as Vector3)
		_power[k] = move_toward(_power[k], power, dt * 9.0)
		var s := _stars[k]
		s.visible = _power[k] > 0.02 and power > 0.0
		if not s.visible:
			continue
		var d := maxf(at.distance_to(eye), 0.5)
		var to_eye := (eye - at) / d
		var size: float = 0.11 * pow(d, 0.65) * (1.0 if k == 0 else 0.55) * (0.5 + 0.5 * _power[k])
		s.global_transform = Transform3D(cam.global_basis.orthonormalized().scaled(Vector3.ONE * size), at + to_eye * minf(0.06 + size * 0.25, d * 0.4))
		_paint(s, colour, shine * _power[k] * (1.0 if k == 0 else 0.6))


func _paint(mi: MeshInstance3D, colour: Vector3, strength: float) -> void:
	var m := mi.material_override as ShaderMaterial
	m.set_shader_parameter("colour", colour)
	m.set_shader_parameter("strength", strength)


func _hide() -> void:
	for s in _stars:
		s.visible = false
	_inside.visible = false
	_power = [0.0, 0.0]


func _the_sun() -> DirectionalLight3D:
	if sun == null or not is_instance_valid(sun):
		sun = null
		for l: Node in get_tree().get_nodes_in_group("sun"):
			sun = l as DirectionalLight3D
	return sun
