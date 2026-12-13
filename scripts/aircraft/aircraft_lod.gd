class_name AircraftLod
extends RefCounted
## Distance detail for an aircraft model: each aircraft is 45-100 separate meshes with up to 250
## surfaces, and every surface is a draw call (twice with shadows). Small parts (instruments,
## levers, rivets, antennas, the crew's kit) stop being drawn beyond a distance that grows with
## their size, and on MEDIUM only parts of 1.5 m and up cast shadows (each shadow-casting surface is
## drawn again for the sun's shadow map; the big parts make the shadow's shape anyway), so a wingman or an enemy Mi-8 a few hundred
## metres off costs a fraction of one parked next to the camera. Nothing in the aircraft is
## hidden at the distances the chase and cockpit cameras use.
##
## The ranges shrink with SETTINGS > GRAPHICS (GraphicsQuality.detail_range()).

## [largest size up to (m), drawn to (m)]: smallest first. Bigger parts are always drawn.
const BANDS := [[0.25, 60.0], [0.6, 140.0], [1.5, 380.0], [3.5, 1100.0]]
## The stand-in disc of a spinning rotor and the like: never culled by size.
const KEEP := ["RotorBlur"]


## Sets the ranges on every mesh under `model`. Returns how many parts got a range.
static func apply(model: Node3D, scale := -1.0) -> int:
	if scale < 0.0:
		scale = GraphicsQuality.detail_range()
	var to_model := model.global_transform.affine_inverse() if model.is_inside_tree() else Transform3D.IDENTITY
	var n := 0
	for mi: MeshInstance3D in model.find_children("*", "MeshInstance3D", true, false):
		if mi.mesh == null or mi.has_meta("damage_mark") or String(mi.name) in KEEP:
			continue
		var xf := _model_xf(mi, model) if not model.is_inside_tree() else to_model * mi.global_transform
		var size := (xf * mi.get_aabb()).get_longest_axis_size()
		if size < GraphicsQuality.part_shadow_min():
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		for b in BANDS:
			if size <= b[0]:
				mi.visibility_range_end = b[1] * scale
				mi.visibility_range_end_margin = 10.0
				mi.visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_DISABLED
				n += 1
				break
	return n


static func _model_xf(n: Node3D, model: Node3D) -> Transform3D:
	var xf := n.transform
	var p := n.get_parent()
	while p != null and p != model:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf
