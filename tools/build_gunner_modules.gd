extends SceneTree
## Builds the door-gunner modules from the Black Hawk model:
##   scenes/gunners/door_gunner_left.tscn, scenes/gunners/door_gunner_right.tscn
## Each holds one M134 on its mount plus the seated gunner, with the DoorGunner script on the
## root (origin = gun mount). Run it again after re-exporting models/blackhawk.glb:
##   godot --headless --path . --script res://tools/build_gunner_modules.gd

func _process(_dt: float) -> bool:
	var model := (load("res://models/blackhawk.glb") as PackedScene).instantiate() as Node3D
	root.add_child(model)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://scenes/gunners"))
	var fails := 0
	for s in ["L", "R"]:
		var g := DoorGunner.extract(model, s)
		if g == null:
			push_error("no DoorGun_Mount_%s in the model" % s)
			fails += 1
			continue
		g.get_parent().remove_child(g)
		g.transform = Transform3D.IDENTITY     # the mount point decides where it goes
		g.side = s
		_reset_pose(g)
		_own(g, g)
		var packed := PackedScene.new()
		packed.pack(g)
		var path: String = DoorGunner.SCENES[s]
		var err := ResourceSaver.save(packed, path)
		print("%s: %s (%d nodes)" % [path, error_string(err), _count(g)])
		fails += int(err != OK)
		g.free()
	model.free()
	quit(fails)
	return true


## Back to the rest pose, so the saved scene shows the gun centred.
func _reset_pose(g: DoorGunner) -> void:
	g.yaw = 0.0
	g.pitch = 0.0
	g.yaw_node.quaternion = g.yaw_base
	g.pitch_node.quaternion = g.pitch_base
	if g.skeleton:
		g.skeleton.reset_bone_poses()


## Owner for saving, and copies of meshes, skins and materials so the scene doesn't point into
## the glb's import cache.
func _own(n: Node, owner_node: Node) -> void:
	for c in n.get_children():
		if c.name == "FirstPersonArms":
			continue          # made at runtime
		c.owner = owner_node
		if c is MeshInstance3D:
			var mi := c as MeshInstance3D
			var m := mi.mesh.duplicate() as Mesh
			for i in m.get_surface_count():
				var mat := mi.mesh.surface_get_material(i)
				if mat:
					m.surface_set_material(i, mat.duplicate())
			mi.mesh = m
			if mi.skin:
				mi.skin = mi.skin.duplicate()
			for i in mi.get_surface_override_material_count():
				var om := mi.get_surface_override_material(i)
				if om:
					mi.set_surface_override_material(i, om.duplicate())
		c.scene_file_path = ""
		_own(c, owner_node)


func _count(n: Node) -> int:
	var k := 1
	for c in n.get_children():
		k += _count(c)
	return k
