class_name ForwardBase
extends Node3D
## A few trucks in a field close to the border: where a mission on the Germany map starts and ends (mission key
## `home`). Marker panels round the landing spot by day, a square of lamps at night.

const PARK := 38.0                   # m from the landing spot to the trucks
const PANEL := 14.0

var at := Vector3.ZERO


func setup(battle: Battlefield, home: Vector2, dark: bool) -> void:
	at = Vector3(home.x, battle.ground_y(Vector3(home.x, 0, home.y)), home.y)
	battle.aid_stations.append(at)
	var kinds := ["m49", "m35", "m113"]
	for i in kinds.size():
		var a := PI * 0.5 + (i - 1) * 0.42       # along the southern side, tails to the woods
		var p := at + Vector3(cos(a), 0, sin(a)) * PARK
		battle.motor_pool.post(kinds[i], p, -PI * 0.5 + 0.2 * i, false)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED if dark else BaseMaterial3D.SHADING_MODE_PER_PIXEL
	if dark:
		var dot := SphereMesh.new()
		dot.radius = 0.16
		dot.height = 0.32
		dot.radial_segments = 6
		dot.rings = 3
		mat.albedo_color = Color(0.35, 1.0, 0.45)
		mat.emission_enabled = true
		mat.emission = Color(0.35, 1.0, 0.45)
		mat.emission_energy_multiplier = 5.0
		dot.material = mat
		mm.mesh = dot
	else:
		var box := BoxMesh.new()
		box.size = Vector3(0.7, 0.05, 2.4)
		mat.albedo_color = Color(0.95, 0.38, 0.12)
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		box.material = mat
		mm.mesh = box
	mm.instance_count = 8
	for i in 8:
		var a := TAU * i / 8.0
		var p := Vector3(cos(a), 0, sin(a)) * PANEL
		p.y = battle.ground_y(at + p) - at.y + 0.12
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, -a), p))
	var mi := MultiMeshInstance3D.new()
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	global_position = at
