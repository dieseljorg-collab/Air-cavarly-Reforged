extends SceneTree
## Mi-8 UPK-23 gun pods: godot --headless --path . --script res://tests/mi8_gunpod_test.gd
## The pods hang on the outer pylons in place of the outer UB-32s, the pilot fires them as a fixed
## gun (both pods in turn, 23 mm shells along the nose), and the enemy's Mi-8s carry them too.

const DT := 1.0 / 30.0
var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _main() -> void:
	var world := Node3D.new()
	root.add_child(world)
	var h := Helicopter.new()
	h.def = AircraftDef.by_id("mi8")
	world.add_child(h)
	var l := h.model.find_child("UPK_L_Muzzle", true, false) as Node3D
	var r := h.model.find_child("UPK_R_Muzzle", true, false) as Node3D
	_check("both pods hung, with muzzles", l != null and r != null)
	_check("left pod on the left, right on the right, ahead of the cabin doors",
			l != null and r != null and l.global_position.x < -2.8 and r.global_position.x > 2.8 and l.global_position.z < -2.0)
	var wl := h.model.find_child("Mi8_Weapons_L", true, false) as MeshInstance3D
	var xf := h._model_xf(wl) if wl else Transform3D()
	var outer := 0.0                     # furthest triangle middle from the centreline
	var tris := 0
	if wl:
		for si in wl.mesh.get_surface_count():
			var arr := wl.mesh.surface_get_arrays(si)
			var v: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
			var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX]
			for k in range(0, idx.size(), 3):
				var c := xf * ((v[idx[k]] + v[idx[k + 1]] + v[idx[k + 2]]) / 3.0)
				outer = maxf(outer, absf(c.x))
				tris += 1
	_check("the outer UB-32 is gone from under the left pod (%d triangles left, reach |x| %.2f)" % [tris, outer], tris > 100 and outer < 2.85)
	_check("the GUN is fitted: 500 rounds of 23 mm", h.cannon.fitted() and h.cannon.ammo == 500 and h.cannon.round_id() == "23x115")
	var fired: Array = []
	var b := Bullets.new()
	world.add_child(b)
	h.cannon.bullets = b
	h.fm.on_ground = true
	for i in 15:
		h.cannon.update(DT, true, Vector3.ZERO)
		fired.append(h.cannon.muzzle_transform().origin.x)
	_check("it fires (%d rounds gone)" % (500 - h.cannon.ammo), h.cannon.ammo < 500 and h.cannon.ammo > 450)
	var sides := {}
	for x in fired:
		sides[signf(x)] = true
	_check("the two pods fire in turn", sides.size() == 2)
	var dir := -h.cannon.muzzle_transform().basis.z
	_check("along the nose, a little low", dir.z < -0.99 and dir.y < 0.0 and dir.y > -0.05)
	print("mi8 gun pod test: %s" % ("all passed" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1
