class_name CanopyGlass
extends RefCounted
## Gives an aircraft's windows and canopy glass that mirrors the sky (canopy_glass.gdshader) in place of the plain
## see-through material of its model. The glass of the head-up display, sights and the green roof panes stay as they are.

const SHADER := preload("res://scripts/aircraft/canopy_glass.gdshader")

static var _made := {}               # the model's material -> ours


static func fit(model: Node3D) -> void:
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null:
			continue
		for s in mi.mesh.get_surface_count():
			var m := mi.mesh.surface_get_material(s) as BaseMaterial3D
			if m and is_window(m.resource_name):
				mi.set_surface_override_material(s, _of(m))


static func is_window(material_name: String) -> bool:
	return material_name.trim_suffix(".001").ends_with("_Glass") or material_name == "mat_1-Glass.jpg"      # the Apache's


static func _of(m: BaseMaterial3D) -> ShaderMaterial:
	if not _made.has(m):
		var g := ShaderMaterial.new()
		g.shader = SHADER
		g.resource_name = m.resource_name       # marks of hits and the crumpling know glass by its name
		g.set_shader_parameter("tint", m.albedo_color)
		g.set_shader_parameter("dark", m.albedo_color.a * 0.8)
		_made[m] = g
	return _made[m]


static func is_ours(m: Material) -> bool:
	return m is ShaderMaterial and (m as ShaderMaterial).shader == SHADER
