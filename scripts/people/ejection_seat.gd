class_name EjectionSeat
extends Node3D
## One of the ejection seats of models/ejection_seats.glb (tools/ejection/seats.py). Its origin is where the cushion meets
## the back, it looks along -Z and stands upright; the jet tilts it (AircraftDef.ejection).
##
##   ACES2  F-16C, F-15C, A-10A      H7  RF-4C      MK10  Tornado      K36  MiG-29, Su-24M, Su-17M4
##   GQ7  F-104G                   KM1  MiG-21, MiG-23

const MODEL := "res://models/ejection_seats.glb"
const PULL := {"ACES2": 0.050, "K36": 0.060, "MK10": 0.060, "H7": 0.060, "GQ7": 0.060, "KM1": 0.060}        # m the handle comes up, as in the clips

## The man moves as on the seat whose handle is in the same place.
const CLIPS := {"GQ7": "H7", "KM1": "K36"}

static var _mat: StandardMaterial3D

var kind := "ACES2"
var _handle: Node3D
var _straps: Node3D
var _booms: Node3D
var _flame: Node3D
var burning := false
var _smoke := FxTrail.new("seat")


func _init(p_kind := "ACES2") -> void:
	kind = p_kind
	var all := (load(MODEL) as PackedScene).instantiate()
	var one := all.find_child(kind, true, false) as Node3D
	one.get_parent().remove_child(one)
	all.free()
	one.owner = null
	for c in one.find_children("*", "", true, false):
		c.owner = null
	one.transform = Transform3D.IDENTITY
	add_child(one)
	for m: MeshInstance3D in one.find_children("*", "MeshInstance3D", true, false):
		m.material_override = _paint(m.mesh)
	_handle = one.find_child(kind + "_Handle", true, false)
	_straps = one.find_child(kind + "_Straps", true, false)
	_booms = one.find_child(kind + "_Booms", true, false)
	if _booms:
		_booms.visible = false
	var at := one.find_child(kind + "_Rocket", true, false) as Node3D
	_flame = Node3D.new()
	_flame.visible = false
	add_child(_flame)
	_flame.position = at.position
	_flame.rotation.x = deg_to_rad(-14.0)            # it pushes up and a little forward
	_flame.add_child(_fire(0.07, 0.085, 0.95, Color(1.0, 0.90, 0.62, 0.9), true))
	_flame.add_child(_fire(0.10, 0.17, 2.0, Color(1.0, 0.56, 0.16, 0.8), false))
	var light := OmniLight3D.new()
	light.light_color = Color(1.0, 0.75, 0.45)
	light.light_energy = 3.0
	light.omni_range = 6.0
	light.position.y = -0.5
	_flame.add_child(light)


## Fire out of the nozzles: `r` wide there, `belly` a third of the way down, and fading to nothing at its tip.
static func _fire(r: float, belly: float, length: float, hue: Color, core: bool) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := [[r, 0.0, 1.0], [belly * 0.9, 0.10, 1.0], [belly, 0.24, 0.85], [belly * 0.82, 0.48, 0.5], [belly * 0.5, 0.75, 0.2], [0.01, 1.0, 0.0]]
	for k in rings.size() - 1:
		for i in 12:
			for c: Array in [[k, i], [k + 1, i], [k + 1, i + 1], [k, i], [k + 1, i + 1], [k, i + 1]]:
				var g: Array = rings[c[0]]
				var a: float = TAU * float(c[1]) / 12.0
				st.set_color(Color(hue, hue.a * float(g[2])))
				st.add_vertex(Vector3(cos(a) * g[0], -length * float(g[1]), sin(a) * g[0]))
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD if core else BaseMaterial3D.BLEND_MODE_MIX
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.vertex_color_use_as_albedo = true
	st.set_material(m)
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


static func _paint(m: Mesh) -> StandardMaterial3D:
	if _mat == null:
		_mat = (m.surface_get_material(0) as StandardMaterial3D).duplicate()
		_mat.vertex_color_use_as_albedo = true
		_mat.roughness = 0.62
	return _mat


func clip(what: String) -> String:
	return what + String(CLIPS.get(kind, kind))


## 0 down .. 1 pulled.
func pull(x: float) -> void:
	_handle.position.y = float(PULL[kind]) * x


func strapped(on: bool) -> void:
	_straps.visible = on


## The K-36's two stabilisers, which run out behind it. The others have a drogue on a line (Ejection draws it).
func booms(on: bool) -> bool:
	if _booms:
		_booms.visible = on
	return _booms != null


func burn(on: bool) -> void:
	_flame.visible = on
	burning = on
	if on:
		Fx.backblast(global_position, -global_basis.y.normalized(), 0.8)


func _process(_dt: float) -> void:
	if burning:
		_smoke.step(_flame.global_transform * Vector3(0, -0.6, 0))
