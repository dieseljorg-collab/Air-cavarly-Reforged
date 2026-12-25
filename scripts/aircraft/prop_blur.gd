class_name PropBlur
extends Node3D
## The propellers of an aeroplane at speed: 17 turns a second are more than the screen can show (the
## blades would seem to stand still or run backwards), so above half speed each propeller's blades are
## hidden and a see-through disc with a few soft streaks turns slowly in their place.

const RINGS := [[0.16, 0.30], [0.35, 0.20], [0.70, 0.13], [0.90, 0.12], [0.94, 0.30], [1.0, 0.24]]      # share of the radius, alpha
const SPOKES := 48

static var _disc: ArrayMesh
static var _material: StandardMaterial3D

var blades: Array[Node3D] = []
var _discs: Array[MeshInstance3D] = []
var _turn := 0.0


## The blur for `def`'s propellers on `model`, or null when it has none.
static func fit(model: Node3D, def: AircraftDef) -> PropBlur:
	if def.prop_blades.is_empty():
		return null
	var out := PropBlur.new()
	out.name = "PropBlur"
	model.add_child(out)
	for n in def.prop_blades:
		var b := model.find_child(n, true, false) as Node3D
		if b == null:
			continue
		out.blades.append(b)
		var d := MeshInstance3D.new()
		d.mesh = _disc_mesh()
		d.material_override = _disc_material()
		d.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		d.scale = Vector3(def.prop_radius, def.prop_radius, 1.0)
		var mi := b as MeshInstance3D            # the blades go round the middle of their mesh
		var at := b.transform * (mi.get_aabb().get_center() if mi else Vector3.ZERO)
		var p := b.get_parent()
		while p != null and p != model:
			at = (p as Node3D).transform * at
			p = p.get_parent()
		d.position = at
		d.visible = false
		out.add_child(d)
		out._discs.append(d)
	return out


func show_speed(rpm: float) -> void:
	var fast := rpm > 0.5
	_turn = fposmod(_turn + get_process_delta_time() * 7.0, TAU)
	for b in blades:
		b.visible = not fast
	for i in _discs.size():
		_discs[i].visible = fast
		_discs[i].rotation.z = _turn + i * 0.7


## A flat ring of triangles facing the nose, one metre in radius, brighter along four soft streaks.
static func _disc_mesh() -> ArrayMesh:
	if _disc:
		return _disc
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in RINGS.size() - 1:
		for i in SPOKES:
			var q := [[k, i], [k + 1, i], [k + 1, i + 1], [k, i], [k + 1, i + 1], [k, i + 1]]
			for c: Array in q:
				var a := TAU * float(c[1]) / SPOKES
				var streak := 0.72 + 0.55 * pow(0.5 + 0.5 * cos(a * 4.0), 3.0)
				var r: float = RINGS[c[0]][0]
				var col := Color(0.62, 0.50, 0.16) if k >= 3 else Color(0.11, 0.11, 0.11)
				col.a = float(RINGS[c[0]][1]) * streak
				st.set_color(col)
				st.set_normal(Vector3.FORWARD)
				st.add_vertex(Vector3(cos(a) * r, sin(a) * r, 0.0))
	_disc = st.commit()
	return _disc


static func _disc_material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_material.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _material
