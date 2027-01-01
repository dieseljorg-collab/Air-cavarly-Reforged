class_name WeaponModels
extends RefCounted
## The infantry weapons (models/infantry_weapons.glb, built by
## tools/weapons/build_infantry_weapons.py) as attachable nodes for any soldier model.
##
## Convention: the returned node's origin is the top of the pistol grip (right hand), the barrel
## points along -Z (the soldier's forward), +Y is up. Child Marker3Ds:
##   "Muzzle"       where the flash / tracer / rocket starts
##   "SupportHand"  where the left hand goes
##   "Stock"        the point that sits in (or, for launchers, on) the shoulder
##   "Backblast"    launchers only: the exhaust at the back
## The RPG-7 also has a "Round" mesh (the PG-7V) to hide while it is being reloaded.
##
## Each weapon is one mesh with one shared vertex-colour material: one draw call per soldier.

const SCENE_PATH := "res://models/infantry_weapons.glb"

## Which weapon each role carries, per side. Both sides as they stood in Germany in 1988.
const FRIENDLY_WEAPONS := {
	"rifleman": "M16A2", "machine_gunner": "M249", "sniper": "M21", "rpg": "M136_AT4", "medic": "M16A2",
}
const ENEMY_WEAPONS := {
	"rifleman": "AK74", "machine_gunner": "PKM", "sniper": "SVD", "rpg": "RPG7", "medic": "AK74",
}
const ALL := ["M4A1", "M249", "M110", "M3_MAAWS", "AKM", "PKM", "SVD", "RPG7", "M16A2", "M21", "M136_AT4", "AK74"]

static var _templates := {}       # weapon name -> MeshInstance3D template (not in the tree)
static var _material: StandardMaterial3D
static var _loaded := false


## The weapon name for a role on a side (team is SoldierBrain.FRIENDLY / ENEMY).
static func weapon_for(role: String, team: int) -> String:
	var table: Dictionary = FRIENDLY_WEAPONS if team == SoldierBrain.FRIENDLY else ENEMY_WEAPONS
	return table.get(role, table["rifleman"])


## A new weapon node for this role and side. Returns null if the model file is missing.
static func make(role: String, team: int) -> Node3D:
	return make_named(weapon_for(role, team))


static func make_named(weapon: String) -> Node3D:
	_load()
	if not _templates.has(weapon):
		return null
	var root := Node3D.new()
	root.name = "Weapon_" + weapon
	root.set_meta("weapon", weapon)
	var mesh := (_templates[weapon] as Node3D).duplicate() as MeshInstance3D
	mesh.transform = Transform3D.IDENTITY
	root.add_child(mesh)
	_finish(mesh, weapon, root)
	return root


## The local position of a marker ("Muzzle", "Stock", ...) in the weapon's frame, without
## building a node (for aiming maths and placing the weapon on a body).
static func marker_position(weapon: String, marker: String) -> Vector3:
	_load()
	if not _templates.has(weapon):
		return Vector3.ZERO
	for c in (_templates[weapon] as Node).get_children():
		if String(c.name) == weapon + "_" + marker:
			return (c as Node3D).position
	return Vector3.ZERO


static func material() -> StandardMaterial3D:
	if _material == null:
		_material = StandardMaterial3D.new()
		_material.vertex_color_use_as_albedo = true
		_material.roughness = 0.6
		_material.metallic = 0.15
		_material.metallic_specular = 0.4
	return _material


## Markers: "M4A1_Muzzle" -> "Muzzle" (Marker3D, re-parented to the weapon root so callers
## find them with root.get_node("Muzzle")). Child meshes ("RPG7_Round") become "Round".
static func _finish(mesh: MeshInstance3D, weapon: String, root: Node3D) -> void:
	mesh.name = "Mesh"
	mesh.material_override = material()
	for c in mesh.get_children():
		var short := String(c.name).trim_prefix(weapon + "_")
		if c is MeshInstance3D:
			c.name = short
			(c as MeshInstance3D).material_override = material()
			continue
		var m := Marker3D.new()
		m.name = short
		m.position = (c as Node3D).position
		root.add_child(m)
		mesh.remove_child(c)
		c.free()


static func _load() -> void:
	if _loaded:
		return
	_loaded = true
	if not ResourceLoader.exists(SCENE_PATH):
		push_warning("WeaponModels: %s missing" % SCENE_PATH)
		return
	var scene := (load(SCENE_PATH) as PackedScene).instantiate()
	for n in ALL:
		var found := scene.find_child(n, true, false)
		if found is MeshInstance3D:
			found.get_parent().remove_child(found)
			found.owner = null
			_set_owner(found, null)
			_templates[n] = found
	scene.free()


static func _set_owner(n: Node, o: Node) -> void:
	for c in n.get_children():
		c.owner = o
		_set_owner(c, o)
