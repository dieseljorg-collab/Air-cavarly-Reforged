class_name SoldierLook
extends RefCounted
## The one material every soldier shares (vertex colours from models/soldiers.glb), so all the
## soldiers on screen batch into the same pipeline state.

static var _mat: StandardMaterial3D
static var _soviet: StandardMaterial3D


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.92
		_mat.albedo_color = Color.WHITE
	return _mat


## The same for Soviet soldiers: the plain khaki of their summer uniform over the squad's helmets and vests.
static func soviet() -> StandardMaterial3D:
	if _soviet == null:
		_soviet = material().duplicate()
		_soviet.albedo_color = Color(0.92, 0.80, 0.50)
	return _soviet
