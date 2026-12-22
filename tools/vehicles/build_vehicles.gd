extends SceneTree
## Builds the ground vehicle models from published dimensions and writes them as glTF
## (models/vehicles/<kind>.glb, plus the shared palette texture). Run with:
##   godot --headless --path . --script res://tools/vehicles/build_vehicles.gd
## then `godot --headless --path . --import` so Godot imports the new files.
##
## Every model has the same node layout, which VehicleView looks for by name:
##   Body            the hull, one mesh (matte + glossy surface)
##   Turret          yaw pivot (gunner's ring / pedestal / turret), Turret/TurretMesh
##   Turret/Gun      pitch pivot (trunnion), Gun/GunMesh, Gun/Muzzle (where the flash goes)
##   Wheel_<n>       one per wheel, origin on the hub, spins about its local x
##   Gunner          where the gunner's feet are (open mounts) or his eye is (turrets)
## Kinds and sources (Wikipedia, AM General / Oshkosh spec sheets):
##   gun_truck  M1151 HMMWV, O-GPK turret, M2 .50     4.93 x 2.31 x 1.99 m, WB 3.30, track 1.82, 37x12.5R16.5
##   matv       Oshkosh M-ATV, O-GPK turret, M2 .50    6.05 x 2.49 x 2.59 m, WB 3.93, 395/85R20
##   technical  Toyota Hilux (N80-era) single cab, DShK on a pedestal  4.69 x 1.69 x 1.65 m, WB 2.85
##   brdm2      BRDM-2, BPU-1 turret, KPVT 14.5 + PKT  5.75 x 2.37 x 2.31 m, WB 3.10, track 1.84, 13.00-18
##   btr70      BTR-70, BPU-1 turret, KPVT 14.5 + PKT  7.535 x 2.80 x 2.32 m, 8x8, axles 1.35/1.70/1.35
##   zu23       ZU-23-2 twin 23 mm AA gun in firing position (carriage on its jacks, wheels up)
##              4.57 x 1.83 m, 2A14 barrels 2.01 m, trunnions ~1.0 m up, in a sandbag ring

const OUT := "res://models/vehicles/"

var matte: StandardMaterial3D
var glossy: StandardMaterial3D


func _initialize() -> void:
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(OUT))
	var tex := ImageTexture.create_from_image(VehicleKit.palette_image())
	matte = StandardMaterial3D.new()
	matte.resource_name = "VehiclePaint"
	matte.albedo_texture = tex
	matte.roughness = 0.88
	matte.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	glossy = StandardMaterial3D.new()
	glossy.resource_name = "VehicleGloss"
	glossy.albedo_texture = tex
	glossy.roughness = 0.3
	glossy.metallic = 0.35
	glossy.texture_filter = BaseMaterial3D.TEXTURE_FILTER_NEAREST_WITH_MIPMAPS
	var only := OS.get_cmdline_user_args()
	for kind in ["gun_truck", "matv", "technical", "brdm2", "btr70", "zu23"]:
		if not only.is_empty() and not only.has(kind):
			continue
		var root: Node3D = call("_build_" + kind)
		root.name = kind
		_save(root, kind)
	quit()


func _save(root: Node3D, kind: String) -> void:
	var tris := 0
	for n in _all(root):
		if n is MeshInstance3D:
			for s in n.mesh.get_surface_count():
				tris += n.mesh.surface_get_array_len(s) / 3
	var doc := GLTFDocument.new()
	var state := GLTFState.new()
	var err := doc.append_from_scene(root, state)
	if err == OK:
		err = doc.write_to_filesystem(state, ProjectSettings.globalize_path(OUT + kind + ".glb"))
	print("%s: %d triangles -> %s (%s)" % [kind, tris, OUT + kind + ".glb", error_string(err)])
	root.free()


func _all(n: Node) -> Array:
	var out := [n]
	for c in n.get_children():
		out.append_array(_all(c))
	return out


func _mesh(kit: VehicleKit, name: String, parent: Node3D, at := Vector3.ZERO) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = name
	mi.mesh = kit.to_mesh(matte, glossy)
	mi.mesh.resource_name = name
	mi.position = at
	parent.add_child(mi)
	mi.owner = parent if parent.owner == null else parent.owner
	return mi


func _node(name: String, parent: Node3D, at: Vector3) -> Node3D:
	var n := Node3D.new()
	n.name = name
	n.position = at
	parent.add_child(n)
	n.owner = parent if parent.owner == null else parent.owner
	return n


## Wheels: one mesh for each side (the hub faces out), placed at `hubs`.
func _wheels(root: Node3D, hubs: Array, radius: float, width: float, rim: float, hub_colour: String, segs := 16) -> void:
	var meshes := {}
	for side in [-1.0, 1.0]:
		var k := VehicleKit.new()
		k.wheel(Vector3.ZERO, radius, width, rim, hub_colour, segs, true, side)
		meshes[side] = k.to_mesh(matte, glossy)
	for i in hubs.size():
		var p: Vector3 = hubs[i]
		var mi := MeshInstance3D.new()
		mi.name = "Wheel_%d" % i
		mi.mesh = meshes[1.0 if p.x > 0.0 else -1.0]
		mi.position = p
		root.add_child(mi)
		mi.owner = root


static func pv(a: Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for p in a:
		out.append(p)
	return out


## Thin armour plates round a ring (angle 0 = straight ahead, positive to the right),
## from angle a0 to a1 in `n` plates, each from y0 to y1.
func _plate_ring(k: VehicleKit, r: float, a0: float, a1: float, n: int, y0: float, y1: float, colour: String, t := 0.035) -> void:
	for i in n:
		var a := lerpf(a0, a1, (i + 0.5) / n)
		var chord := 2.0 * r * sin(absf(a1 - a0) / n * 0.5) + 0.01
		k.box(Vector3(sin(a) * r, (y0 + y1) * 0.5, -cos(a) * r), Vector3(chord, y1 - y0, t), colour, Basis(Vector3.UP, -a))


## O-GPK gunner protection kit on a roof ring: front shield with a gun slot and armoured glass,
## angled side wings, lower plates round the sides and back. Turret frame: ring top at y 0.
func _ogpk(t: VehicleKit, paint: String, dark: String) -> void:
	t.cylinder(Vector3(0, -0.06, 0), Vector3(0, 0.1, 0), 0.74, 18, dark, -1.0, paint)
	# front: a centre shield with a slot the gun pokes through
	var r := 0.78
	for side in [-1.0, 1.0]:
		t.box(Vector3(side * 0.24, 0.55, -r), Vector3(0.36, 0.9, 0.04), paint)
		t.box(Vector3(side * 0.24, 0.78, -r - 0.025), Vector3(0.28, 0.3, 0.012), "glass")      # armoured window
	t.box(Vector3(0, 0.25, -r), Vector3(0.14, 0.3, 0.04), paint)       # under the slot
	t.box(Vector3(0, 0.92, -r), Vector3(0.14, 0.16, 0.04), paint)      # over the slot
	# angled front wings with windows
	for side in [-1.0, 1.0]:
		var a: float = side * 0.75
		var c := Vector3(sin(a) * (r - 0.02), 0.55, -cos(a) * (r - 0.02))
		var b := Basis(Vector3.UP, -a)
		t.box(c, Vector3(0.52, 0.9, 0.04), paint, b)
		t.box(c + b * Vector3(0, 0.22, -0.025), Vector3(0.36, 0.28, 0.012), "glass", b)
		# hinged side plates further back, lower
		_plate_ring(t, r - 0.03, side * 1.35, side * 2.3, 3, 0.1, 0.72, paint)
	# low plates round the back (the gunner climbs in from the cab)
	_plate_ring(t, r - 0.03, 2.35, TAU - 2.35, 4, 0.1, 0.4, paint)
	# top edge rail
	t.box(Vector3(0, 1.0, -r + 0.02), Vector3(0.84, 0.04, 0.08), dark)


## Browning M2 .50 on its cradle. Gun frame: trunnion at the origin, barrel along -z.
func _m2(g: VehicleKit) -> float:
	g.box(Vector3(0, 0.02, 0.08), Vector3(0.12, 0.17, 0.6), "gun")                # receiver
	g.box(Vector3(0, 0.12, 0.05), Vector3(0.08, 0.04, 0.4), "gun")                # top cover
	g.cylinder(Vector3(0, 0.03, -0.22), Vector3(0, 0.03, -0.52), 0.045, 8, "gun") # barrel support (perforated jacket)
	g.cylinder(Vector3(0, 0.03, -0.22), Vector3(0, 0.03, -1.36), 0.022, 8, "gun") # barrel, 1.14 m
	g.cylinder(Vector3(0, 0.03, -1.36), Vector3(0, 0.03, -1.42), 0.03, 8, "gun", 0.025)  # flash hider
	g.box(Vector3(0, 0.03, 0.42), Vector3(0.14, 0.1, 0.05), "gun")                # back plate
	for s in [-1.0, 1.0]:
		g.box(Vector3(s * 0.06, 0.03, 0.47), Vector3(0.03, 0.12, 0.06), "black")    # spade grips
	g.box(Vector3(-0.13, -0.03, 0.05), Vector3(0.12, 0.2, 0.3), "olive_dark")    # ammo can
	g.box(Vector3(0, -0.1, 0.0), Vector3(0.08, 0.1, 0.16), "gun")                 # cradle
	return -1.43


## DShKM 12.7 mm: finned barrel, big muzzle brake, receiver with the spade grips.
func _dshk(g: VehicleKit, shield: bool) -> float:
	g.box(Vector3(0, 0.02, 0.12), Vector3(0.13, 0.15, 0.66), "gun")
	g.cylinder(Vector3(0, 0.03, -0.2), Vector3(0, 0.03, -1.07), 0.024, 8, "gun")
	for i in 6:
		var z := -0.24 - i * 0.075
		g.cylinder(Vector3(0, 0.03, z), Vector3(0, 0.03, z - 0.04), 0.052, 8, "gun")   # cooling fins
	g.box(Vector3(0, 0.03, -1.1), Vector3(0.1, 0.06, 0.1), "gun")                         # muzzle brake
	for s in [-1.0, 1.0]:
		g.box(Vector3(s * 0.06, 0.03, 0.5), Vector3(0.03, 0.13, 0.06), "wood")
	g.box(Vector3(-0.14, -0.02, 0.08), Vector3(0.13, 0.19, 0.34), "olive_dark")        # ammo box
	g.box(Vector3(0, 0.15, 0.25), Vector3(0.02, 0.1, 0.02), "gun")                       # AA sight post
	if shield:
		g.box(Vector3(0, 0.05, -0.32), Vector3(0.58, 0.36, 0.025), "olive_dark")
	return -1.16


## BPU-1 turret (BRDM-2, BTR-60PB/70/80): a low cone with the KPVT 14.5 mm and a coaxial PKT.
## Turret frame: roof at y 0. Returns the gun pivot and the muzzle distance via `info`.
func _bpu1(t: VehicleKit, g: VehicleKit, paint: String, dark: String) -> Vector3:
	t.cylinder(Vector3(0, 0, 0), Vector3(0, 0.44, 0), 0.66, 12, paint, 0.46, paint)
	t.cylinder(Vector3(0, -0.03, 0), Vector3(0, 0.02, 0), 0.72, 12, dark, 0.7)         # ring guard
	t.box(Vector3(0, 0.2, -0.6), Vector3(0.36, 0.28, 0.16), paint)                   # mantlet base
	t.box(Vector3(0.3, 0.48, 0.05), Vector3(0.14, 0.1, 0.2), paint)                  # sight housing
	t.box(Vector3(0.3, 0.5, -0.06), Vector3(0.1, 0.06, 0.02), "glass")
	t.box(Vector3(-0.2, 0.47, 0.15), Vector3(0.1, 0.06, 0.12), dark)                 # periscope
	# gun: mantlet and the two barrels
	g.box(Vector3(0, 0, 0.02), Vector3(0.3, 0.22, 0.16), paint)
	g.cylinder(Vector3(0, 0, -0.08), Vector3(0, 0, -0.62), 0.075, 10, paint, 0.065)   # KPVT barrel jacket
	g.cylinder(Vector3(0, 0, -0.62), Vector3(0, 0, -1.42), 0.026, 8, "gun")           # KPVT barrel
	g.cylinder(Vector3(0, 0, -1.42), Vector3(0, 0, -1.5), 0.04, 8, "gun", 0.035)      # flash hider
	g.cylinder(Vector3(0.14, 0.02, -0.06), Vector3(0.14, 0.02, -0.34), 0.016, 6, "gun")  # PKT
	return Vector3(0, 0.2, -0.62)


# =============================================================================================
# M1151 HMMWV with an O-GPK turret and an M2
# =============================================================================================
func _build_gun_truck() -> Node3D:
	var root := Node3D.new()
	var k := VehicleKit.new()
	var hw := 1.09
	var zf := -1.63                      # front axle (wheelbase 3.30 m)
	var zr := 1.67
	var wr := 0.47                       # 37 in tyre
	var paint := "tan"
	var dark := "tan_dark"
	# lower body: hood, fenders, doors and the rear deck in one side profile, with wheel arches
	var body := pv([Vector2(-2.42, 0.64), Vector2(-2.42, 1.0), Vector2(-2.32, 1.12), Vector2(-0.70, 1.24),
		Vector2(1.06, 1.26), Vector2(2.44, 1.26), Vector2(2.44, 0.66), Vector2(zr + 0.5, 0.66),
		Vector2(zr + 0.44, 1.0), Vector2(zr - 0.4, 1.02), Vector2(zr - 0.48, 0.6), Vector2(zf + 0.48, 0.6),
		Vector2(zf + 0.42, 1.02), Vector2(zf - 0.42, 1.02), Vector2(zf - 0.48, 0.66)])
	k.extrude_x(body, -hw, hw, paint)
	k.box(Vector3(0, 0.72, 0.0), Vector3(1.44, 0.5, 4.6), dark)                       # underbody between the wheels
	# the cab: thick armoured windshield and doors, flat roof
	var cab := pv([Vector2(-0.70, 1.24), Vector2(-0.52, 1.96), Vector2(1.06, 1.96), Vector2(1.06, 1.26)])
	k.extrude_x(cab, -1.05, 1.05, paint)
	# trunk deck behind the cab
	k.box(Vector3(0, 1.36, 1.75), Vector3(2.08, 0.2, 1.36), paint)
	# windshield: two thick panes, upright
	var wn := Vector3(0, 0.25, -0.97).normalized()
	for s in [-1.0, 1.0]:
		var c := Vector3(s * 0.5, 1.62, -0.61) + wn * 0.012
		k.box(c, Vector3(0.82, 0.5, 0.015), "glass", Basis(Vector3.RIGHT, 0.245))
	# door windows (small, thick) and door seams
	for s in [-1.0, 1.0]:
		var x: float = s * 1.056
		k.box(Vector3(x, 1.62, -0.18), Vector3(0.02, 0.4, 0.56), "glass")
		k.box(Vector3(x, 1.62, 0.62), Vector3(0.02, 0.4, 0.5), "glass")
		for z in [-0.6, 0.2, 1.02]:
			k.box(Vector3(s * 1.096, 1.0, z), Vector3(0.012, 0.6, 0.025), dark)       # door gaps
			k.box(Vector3(s * 1.06, 1.6, z), Vector3(0.012, 0.65, 0.025), dark)
		k.box(Vector3(s * 1.1, 1.1, -0.38), Vector3(0.03, 0.04, 0.14), "black")     # handles
		k.box(Vector3(s * 1.1, 1.1, 0.42), Vector3(0.03, 0.04, 0.14), "black")
		# armour hinges
		for z in [-0.56, 0.24]:
			for y in [0.85, 1.5]:
				k.box(Vector3(s * 1.1, y, z), Vector3(0.04, 0.1, 0.06), dark)
		# mirror on an arm
		k.box(Vector3(s * 1.15, 1.55, -0.62), Vector3(0.16, 0.03, 0.03), "black")
		k.box(Vector3(s * 1.24, 1.6, -0.62), Vector3(0.04, 0.24, 0.16), "black")
		# headlight and indicator in the fender front, blackout light
		k.cylinder(Vector3(s * 0.78, 0.9, -2.42), Vector3(s * 0.78, 0.9, -2.46), 0.09, 10, "black", -1.0, "light")
		k.box(Vector3(s * 0.78, 1.04, -2.42), Vector3(0.1, 0.05, 0.04), "amber")
		# tail lights
		k.box(Vector3(s * 0.95, 1.0, 2.45), Vector3(0.12, 0.18, 0.03), "red")
		# antenna on the rear corner
		k.box(Vector3(s * 0.95, 1.5, 2.3), Vector3(0.08, 0.1, 0.08), "black")
		k.box(Vector3(s * 0.95, 2.6, 2.3), Vector3(0.015, 2.2, 0.015), "black")
		# fender flares over the tyres
		for z in [zf, zr]:
			k.box(Vector3(s * 1.05, 1.06, z), Vector3(0.12, 0.05, 0.98), dark)
	# grille with vertical slots, bumper with tow shackles
	k.box(Vector3(0, 0.84, -2.425), Vector3(1.1, 0.32, 0.02), "black")
	for i in 9:
		k.box(Vector3(-0.48 + i * 0.12, 0.84, -2.44), Vector3(0.04, 0.32, 0.02), paint)
	k.box(Vector3(0, 0.6, -2.47), Vector3(2.1, 0.14, 0.14), dark)
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.5, 0.6, -2.56), Vector3(0.06, 0.1, 0.06), "black")
	k.box(Vector3(0, 0.6, 2.46), Vector3(2.0, 0.12, 0.1), dark)                       # rear bumper
	k.box(Vector3(0, 0.55, 2.53), Vector3(0.12, 0.1, 0.1), "black")                   # pintle hook
	k.box(Vector3(0.7, 0.62, 2.35), Vector3(0.08, 0.08, 0.3), "black")               # exhaust
	# hood details: centre power dome, air intake
	k.box(Vector3(0, 1.2, -1.45), Vector3(0.9, 0.04, 1.4), paint, Basis(Vector3.RIGHT, -0.075))
	k.box(Vector3(0.5, 1.25, -0.8), Vector3(0.3, 0.04, 0.12), "black")
	# roof: turret opening ring
	k.cylinder(Vector3(0, 1.96, 0.25), Vector3(0, 2.0, 0.25), 0.78, 18, dark)
	_mesh(k, "Body", root)
	_wheels(root, [Vector3(-0.91, wr, zf), Vector3(0.91, wr, zf), Vector3(-0.91, wr, zr), Vector3(0.91, wr, zr)], wr, 0.32, 0.22, "hub_tan")
	# turret
	var turret := _node("Turret", root, Vector3(0, 2.0, 0.25))
	var t := VehicleKit.new()
	_ogpk(t, paint, dark)
	t.box(Vector3(0, 0.25, -0.5), Vector3(0.08, 0.5, 0.08), "gun")                    # pintle post
	_mesh(t, "TurretMesh", turret)
	var gun := _node("Gun", turret, Vector3(0, 0.55, -0.5))
	var g := VehicleKit.new()
	var muzzle := _m2(g)
	_mesh(g, "GunMesh", gun)
	_node("Muzzle", gun, Vector3(0, 0.03, muzzle))
	_node("Gunner", root, Vector3(0, 1.3, 0.25))
	return root


# =============================================================================================
# Oshkosh M-ATV (M1240) with an O-GPK turret and an M2
# =============================================================================================
func _build_matv() -> Node3D:
	var root := Node3D.new()
	var k := VehicleKit.new()
	var zf := -1.95
	var zr := 1.98                       # wheelbase 3.93 m
	var wr := 0.59                       # 395/85R20
	var paint := "tan"
	var dark := "tan_dark"
	# V-shaped crew capsule hull under the cab and cargo area
	var vs := pv([Vector2(0, 0.42), Vector2(0.55, 0.52), Vector2(0.96, 1.0), Vector2(0.96, 1.1), Vector2(0, 1.1)])
	k.loft([[-1.35, vs], [2.98, vs]], [dark, dark, dark, dark])
	# engine and hood, sloping down to the grille
	var hood := pv([Vector2(-3.0, 0.82), Vector2(-3.0, 1.42), Vector2(-2.9, 1.6), Vector2(-1.32, 1.8), Vector2(-1.32, 0.82)])
	k.extrude_x(hood, -0.96, 0.96, paint)
	k.box(Vector3(0, 0.76, -2.3), Vector3(1.2, 0.3, 1.4), dark)                       # front axle / engine bay floor
	# front fenders: flat-topped, wide, over the big tyres
	for s in [-1.0, 1.0]:
		var f := pv([Vector2(-2.78, 1.26), Vector2(-2.68, 1.5), Vector2(-1.34, 1.6), Vector2(-1.3, 1.26), Vector2(zf + 0.55, 1.26),
			Vector2(zf + 0.4, 1.3), Vector2(zf - 0.4, 1.3), Vector2(zf - 0.55, 1.26)])
		k.extrude_x(f, s * 0.95, s * 1.26, paint)
		k.box(Vector3(s * 1.1, 1.0, -1.36), Vector3(0.3, 0.6, 0.04), "black")       # mud flap
		# rear fender
		k.box(Vector3(s * 1.12, 1.32, zr), Vector3(0.3, 0.06, 1.35), dark)
		k.box(Vector3(s * 1.12, 1.0, zr + 0.66), Vector3(0.3, 0.6, 0.04), "black")
	# grille, brush guard / bumper, lights
	k.box(Vector3(0, 1.15, -3.01), Vector3(1.6, 0.5, 0.02), "black")
	for i in 6:
		k.box(Vector3(0, 0.95 + i * 0.075, -3.025), Vector3(1.6, 0.025, 0.02), paint)
	k.box(Vector3(0, 0.82, -3.12), Vector3(2.2, 0.22, 0.2), dark)
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.55, 1.25, -3.12), Vector3(0.07, 0.6, 0.07), dark)        # guard uprights
		k.box(Vector3(s * 0.82, 1.22, -3.06), Vector3(0.22, 0.12, 0.05), "light")
		k.box(Vector3(s * 0.82, 1.32, -3.06), Vector3(0.12, 0.06, 0.05), "amber")
		k.box(Vector3(s * 0.85, 0.76, -3.24), Vector3(0.08, 0.12, 0.08), "black")   # tow eyes
	k.box(Vector3(0, 1.55, -3.12), Vector3(1.18, 0.06, 0.07), dark)
	# armoured cab: steep windshield, slab sides, roof
	var c0 := pv([Vector2(0, 1.08), Vector2(1.22, 1.08), Vector2(1.22, 1.76), Vector2(1.15, 1.8), Vector2(0, 1.82)])
	var c1 := pv([Vector2(0, 1.08), Vector2(1.22, 1.08), Vector2(1.22, 1.76), Vector2(1.12, 2.55), Vector2(0, 2.59)])
	k.loft([[-1.32, c0], [-0.95, c1], [1.28, c1]], [paint, paint, paint, paint])
	# windshield: two panes on the raked front
	var wn := Vector3(0, 0.37, -0.73).normalized()           # out of the glass (forward and up)
	for s in [-1.0, 1.0]:
		var c := Vector3(s * 0.55, 2.18, -1.14) + wn * 0.012
		k.box(c, Vector3(0.9, 0.62, 0.015), "glass_green", Basis(Vector3.RIGHT, atan2(0.37, 0.73)))
	# side windows on the sloped upper sides, door frames and hinges
	for s in [-1.0, 1.0]:
		var lean: float = atan2(0.1, 0.79)                 # upper side leans in
		var b := Basis(Vector3.FORWARD, s * lean)
		for zc in [-0.42, 0.58]:
			k.box(Vector3(s * 1.185, 2.12, zc), Vector3(0.015, 0.48, 0.66), "glass_green", b)
			k.box(Vector3(s * 1.19, 2.12, zc), Vector3(0.02, 0.56, 0.74), "black", b)   # frame behind the glass
		for z in [-0.9, 0.06, 1.12]:
			k.box(Vector3(s * 1.225, 1.45, z), Vector3(0.015, 0.75, 0.03), dark)
		for z in [-0.82, 0.14]:
			for y in [1.25, 1.65]:
				k.box(Vector3(s * 1.24, y, z), Vector3(0.05, 0.12, 0.08), dark)       # hinges
		k.box(Vector3(s * 1.25, 1.45, -0.2), Vector3(0.04, 0.05, 0.16), "black")     # handles
		k.box(Vector3(s * 1.25, 1.45, 0.8), Vector3(0.04, 0.05, 0.16), "black")
		# steps under the doors
		k.box(Vector3(s * 1.15, 0.78, -0.4), Vector3(0.22, 0.05, 0.5), dark)
		k.box(Vector3(s * 1.15, 0.78, 0.6), Vector3(0.22, 0.05, 0.5), dark)
		# big mirrors
		k.box(Vector3(s * 1.36, 2.0, -1.15), Vector3(0.3, 0.04, 0.04), "black")
		k.box(Vector3(s * 1.52, 1.9, -1.15), Vector3(0.05, 0.4, 0.22), "black")
		# antennas on the rear corners
		k.box(Vector3(s * 1.05, 2.1, 2.85), Vector3(0.1, 0.1, 0.1), "black")
		k.box(Vector3(s * 1.05, 3.2, 2.85), Vector3(0.015, 2.2, 0.015), "black")
		k.box(Vector3(s * 1.1, 1.3, 2.99), Vector3(0.14, 0.2, 0.03), "red")
	# exhaust stack at the right front of the cab
	k.cylinder(Vector3(1.05, 1.8, -1.38), Vector3(1.05, 2.5, -1.38), 0.06, 8, "black")
	# rear cargo tub with a rack, spare wheel on the back
	k.box(Vector3(0, 1.2, 2.12), Vector3(2.4, 0.2, 1.72), paint)                      # tub floor
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 1.18, 1.55, 2.12), Vector3(0.05, 0.5, 1.72), paint)
		k.box(Vector3(s * 1.18, 2.05, 2.12), Vector3(0.05, 0.05, 1.72), dark)
		k.box(Vector3(s * 1.18, 1.95, 2.95), Vector3(0.05, 0.25, 0.05), dark)
	k.box(Vector3(0, 1.55, 2.98), Vector3(2.4, 0.5, 0.05), paint)
	k.box(Vector3(0.25, 1.65, 2.2), Vector3(1.1, 0.4, 0.8), "canvas")               # kit bags
	k.box(Vector3(-0.6, 1.55, 2.3), Vector3(0.6, 0.3, 0.5), "olive_dark")           # ammo boxes
	k.push(Transform3D(Basis(Vector3.UP, PI * 0.5), Vector3(-0.55, 1.75, 3.2)))
	k.wheel(Vector3.ZERO, wr, 0.38, 0.3, "hub_tan", 14, true, 1.0)
	k.pop()
	k.box(Vector3(0, 0.88, 3.02), Vector3(2.2, 0.16, 0.12), dark)                     # rear bumper
	# roof: turret ring and the gunner's hatch rim
	k.cylinder(Vector3(0, 2.59, 0.3), Vector3(0, 2.63, 0.3), 0.8, 18, dark)
	_mesh(k, "Body", root)
	_wheels(root, [Vector3(-1.04, wr, zf), Vector3(1.04, wr, zf), Vector3(-1.04, wr, zr), Vector3(1.04, wr, zr)], wr, 0.4, 0.3, "hub_tan")
	var turret := _node("Turret", root, Vector3(0, 2.63, 0.3))
	var t := VehicleKit.new()
	_ogpk(t, paint, dark)
	t.box(Vector3(0, 0.25, -0.5), Vector3(0.08, 0.5, 0.08), "gun")
	_mesh(t, "TurretMesh", turret)
	var gun := _node("Gun", turret, Vector3(0, 0.55, -0.5))
	var g := VehicleKit.new()
	var muzzle := _m2(g)
	_mesh(g, "GunMesh", gun)
	_node("Muzzle", gun, Vector3(0, 0.03, muzzle))
	_node("Gunner", root, Vector3(0, 1.9, 0.3))
	return root


# =============================================================================================
# Pickup technical: an old single-cab Hilux with a DShK on a pedestal in the bed
# =============================================================================================
func _build_technical() -> Node3D:
	var root := Node3D.new()
	var k := VehicleKit.new()
	var zf := -1.57
	var zr := 1.28                       # wheelbase 2.85 m
	var wr := 0.365
	var hw := 0.845
	var paint := "white"
	# lower body: front end, hood, doors, with the front arch
	var body := pv([Vector2(-2.33, 0.46), Vector2(-2.33, 0.86), Vector2(-2.24, 0.96), Vector2(-0.86, 1.04),
		Vector2(0.44, 1.04), Vector2(0.44, 0.5), Vector2(-1.1, 0.48), Vector2(zf + 0.43, 0.52),
		Vector2(zf + 0.33, 0.78), Vector2(zf, 0.83), Vector2(zf - 0.33, 0.78), Vector2(zf - 0.43, 0.52), Vector2(-2.12, 0.46)])
	k.extrude_x(body, -hw, hw, paint)
	# dirt and rust along the bottom of the doors and the front wings
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * (hw + 0.004), 0.56, -0.33), Vector3(0.01, 0.12, 1.5), "white_dirty")
		k.box(Vector3(s * (hw + 0.006), 0.55, -0.5), Vector3(0.01, 0.06, 0.22), "rust")
		k.box(Vector3(s * (hw + 0.004), 0.58, -2.2), Vector3(0.01, 0.14, 0.2), "white_dirty")
	# cab
	var cab := pv([Vector2(-0.86, 1.04), Vector2(-0.4, 1.63), Vector2(0.36, 1.63), Vector2(0.42, 1.04)])
	k.extrude_x(cab, -0.8, 0.8, paint)
	var wn := Vector3(0, 0.46, -0.59).normalized()
	k.box(Vector3(0, 1.335, -0.63) + wn * 0.01, Vector3(1.4, 0.68, 0.012), "glass", Basis(Vector3.RIGHT, atan2(0.46, 0.59)))
	k.box(Vector3(0, 1.36, 0.4), Vector3(1.2, 0.36, 0.012), "glass", Basis(Vector3.RIGHT, 0.1))
	for s in [-1.0, 1.0]:
		var side := pv([Vector2(-0.72, 1.12), Vector2(-0.38, 1.56), Vector2(0.3, 1.56), Vector2(0.32, 1.12)])
		k.extrude_x(side, s * 0.803, s * 0.81, "glass")
		k.box(Vector3(s * 0.85, 0.98, -0.62), Vector3(0.012, 0.42, 0.02), "black")       # door gap
		k.box(Vector3(s * 0.85, 0.95, 0.3), Vector3(0.03, 0.03, 0.1), "black")          # handle
		k.box(Vector3(s * 0.9, 1.12, -0.74), Vector3(0.1, 0.1, 0.03), "black")           # mirror
		# headlights and indicators in the grille
		k.box(Vector3(s * 0.58, 0.8, -2.33), Vector3(0.36, 0.15, 0.03), "light")
		k.box(Vector3(s * 0.8, 0.8, -2.32), Vector3(0.07, 0.12, 0.03), "amber")
	k.box(Vector3(0, 0.8, -2.335), Vector3(0.74, 0.18, 0.02), "black")                # grille
	k.box(Vector3(0, 0.8, -2.34), Vector3(0.74, 0.03, 0.02), "chrome")
	k.box(Vector3(0, 0.5, -2.38), Vector3(1.72, 0.14, 0.1), "steel")                    # front bumper
	# bed: floor, sides with the rear arch, front wall, tailgate
	k.box(Vector3(0, 0.62, 1.37), Vector3(1.56, 0.12, 1.86), "black")                   # frame under the bed
	k.box(Vector3(0, 0.74, 1.38), Vector3(1.56, 0.04, 1.86), "white_dirty")             # floor
	var bed := pv([Vector2(0.46, 0.56), Vector2(0.46, 1.02), Vector2(2.31, 1.02), Vector2(2.31, 0.56),
		Vector2(zr + 0.44, 0.56), Vector2(zr + 0.34, 0.78), Vector2(zr, 0.83), Vector2(zr - 0.34, 0.78), Vector2(zr - 0.44, 0.56)])
	for s in [-1.0, 1.0]:
		k.extrude_x(bed, s * 0.78, s * hw, paint)
		k.box(Vector3(s * (hw + 0.004), 0.6, 2.0), Vector3(0.01, 0.08, 0.5), "white_dirty")
		k.box(Vector3(s * 0.8, 1.03, 1.38), Vector3(0.09, 0.02, 1.86), "white_dirty")   # rail cap
		k.box(Vector3(s * 0.7, 0.86, 2.33), Vector3(0.12, 0.18, 0.02), "red")           # tail lights
	k.box(Vector3(0, 0.79, 0.47), Vector3(1.56, 0.46, 0.04), paint)                     # bed front wall
	k.box(Vector3(0, 0.79, 2.3), Vector3(1.56, 0.46, 0.04), paint)                      # tailgate
	k.box(Vector3(0, 0.8, 2.325), Vector3(0.5, 0.08, 0.01), "rust")
	k.box(Vector3(0, 0.5, 2.36), Vector3(1.6, 0.1, 0.08), "steel")                      # rear bumper
	# roll bar welded behind the cab, spare tyre and fuel jerry cans in the bed
	for s in [-1.0, 1.0]:
		k.cylinder(Vector3(s * 0.72, 1.02, 0.56), Vector3(s * 0.62, 1.72, 0.56), 0.03, 6, "black")
	k.cylinder(Vector3(-0.62, 1.72, 0.56), Vector3(0.62, 1.72, 0.56), 0.03, 6, "black")
	k.push(Transform3D(Basis(Vector3.FORWARD, PI * 0.5), Vector3(0.38, 0.86, 2.0)))
	k.wheel(Vector3.ZERO, wr, 0.2, 0.2, "steel", 12, true, 1.0)
	k.pop()
	k.box(Vector3(-0.55, 0.92, 2.05), Vector3(0.17, 0.34, 0.25), "olive_dark")
	k.box(Vector3(-0.34, 0.92, 2.05), Vector3(0.17, 0.34, 0.25), "olive")
	# pedestal base plate bolted to the bed
	k.box(Vector3(0, 0.78, 1.0), Vector3(0.5, 0.04, 0.5), "gun")
	_mesh(k, "Body", root)
	_wheels(root, [Vector3(-0.72, wr, zf), Vector3(0.72, wr, zf), Vector3(-0.72, wr, zr), Vector3(0.72, wr, zr)], wr, 0.21, 0.19, "steel", 12)
	# the gun on its pedestal: the turret pivot is where the gunner stands, the post is ahead of him
	var turret := _node("Turret", root, Vector3(0, 0.76, 1.42))
	var t := VehicleKit.new()
	t.cylinder(Vector3(0, 0.0, -0.42), Vector3(0, 1.0, -0.42), 0.05, 8, "gun")
	t.cylinder(Vector3(0, 0.0, -0.42), Vector3(0, 0.25, -0.42), 0.12, 8, "gun", 0.06)
	_mesh(t, "TurretMesh", turret)
	var gun := _node("Gun", turret, Vector3(0, 1.06, -0.42))
	var g := VehicleKit.new()
	var muzzle := _dshk(g, true)
	_mesh(g, "GunMesh", gun)
	_node("Muzzle", gun, Vector3(0, 0.03, muzzle))
	_node("Gunner", root, Vector3(0, 0.76, 1.42))
	return root


# =============================================================================================
# BRDM-2 scout car with the BPU-1 turret
# =============================================================================================
func _build_brdm2() -> Node3D:
	var root := Node3D.new()
	var k := VehicleKit.new()
	var zf := -1.55
	var zr := 1.55                       # wheelbase 3.10 m
	var wr := 0.535                      # 13.00-18
	var paint := "olive"
	var dark := "olive_dark"
	var bands := [dark, dark, paint, paint, paint, paint]
	var full := pv([Vector2(0, 0.43), Vector2(0.7, 0.43), Vector2(0.72, 1.1), Vector2(1.18, 1.13), Vector2(1.18, 1.38), Vector2(0.88, 1.86), Vector2(0, 1.88)])
	k.loft([
		[-2.875, pv([Vector2(0, 0.8), Vector2(0.55, 0.8), Vector2(0.56, 0.86), Vector2(0.8, 0.9), Vector2(0.8, 0.95), Vector2(0.65, 0.98), Vector2(0, 0.99)])],
		[-2.3, pv([Vector2(0, 0.47), Vector2(0.7, 0.47), Vector2(0.72, 1.1), Vector2(1.12, 1.13), Vector2(1.12, 1.33), Vector2(0.85, 1.42), Vector2(0, 1.44)])],
		[-1.75, full],
		[1.7, full],
		[2.875, pv([Vector2(0, 0.62), Vector2(0.68, 0.62), Vector2(0.7, 1.05), Vector2(1.1, 1.08), Vector2(1.1, 1.3), Vector2(0.82, 1.64), Vector2(0, 1.66)])],
	], bands)
	# windscreens on the glacis, with the armoured flaps propped open above them
	var gl_a := Vector3(0, 1.44, -2.3)
	var gl_b := Vector3(0, 1.88, -1.75)
	var up := (gl_b - gl_a).normalized()
	var out := Vector3(0, -up.z, up.y)           # out of the glacis (forward and up)
	if out.z > 0.0:
		out = -out
	var tilt := Basis(Vector3.RIGHT, -atan2(gl_b.y - gl_a.y, gl_b.z - gl_a.z) + PI * 0.5)
	for s in [-1.0, 1.0]:
		var c := gl_a.lerp(gl_b, 0.45) + Vector3(s * 0.36, 0, 0) + out * 0.012
		k.box(c, Vector3(0.56, 0.36, 0.015), "glass", tilt)
		# flap hinged at the top of the glacis, propped up and forward
		var hinge := gl_b + Vector3(s * 0.36, 0.02, 0)
		var flap := Basis(Vector3.RIGHT, 0.55)
		k.box(hinge + flap * Vector3(0, 0, -0.22), Vector3(0.6, 0.025, 0.44), paint, flap)
		k.box(hinge + Vector3(0, 0.06, -0.3), Vector3(0.025, 0.14, 0.025), "black")
		# headlights in guards on the bow
		k.cylinder(Vector3(s * 0.62, 1.12, -2.38), Vector3(s * 0.62, 1.12, -2.48), 0.07, 8, "black", -1.0, "light")
		k.box(Vector3(s * 0.62, 1.22, -2.44), Vector3(0.18, 0.02, 0.14), dark)
		# side vision blocks and the small side hatch
		k.box(Vector3(s * 1.05, 1.55, -1.3), Vector3(0.04, 0.08, 0.2), "glass", Basis(Vector3.FORWARD, s * 1.0))
		k.box(Vector3(s * 1.05, 1.55, -0.6), Vector3(0.04, 0.08, 0.2), "glass", Basis(Vector3.FORWARD, s * 1.0))
		# exhaust silencers on the rear corners
		k.cylinder(Vector3(s * 0.75, 1.48, 2.3), Vector3(s * 0.75, 1.48, 2.85), 0.08, 8, "black")
		# stowage boxes on the hull sides
		k.box(Vector3(s * 1.2, 1.25, 0.5), Vector3(0.06, 0.2, 0.7), dark)
	# roof hatches for the driver and commander, engine deck grilles
	for s in [-1.0, 1.0]:
		k.cylinder(Vector3(s * 0.42, 1.87, -1.35), Vector3(s * 0.42, 1.92, -1.35), 0.28, 10, dark, -1.0, paint)
		for i in 4:
			k.box(Vector3(s * 0.4, 1.84 - i * 0.04, 1.85 + i * 0.22), Vector3(0.6, 0.02, 0.12), "black", Basis(Vector3.RIGHT, -0.19))
	k.box(Vector3(0, 0.85, -2.9), Vector3(0.9, 0.06, 0.08), dark)                       # nose edge strip
	k.box(Vector3(0, 0.95, 2.9), Vector3(0.5, 0.35, 0.04), dark)                        # water-jet cover
	k.box(Vector3(0, 0.6, 0), Vector3(1.4, 0.3, 4.6), "olive_dark")                     # belly
	_mesh(k, "Body", root)
	_wheels(root, [Vector3(-0.92, wr, zf), Vector3(0.92, wr, zf), Vector3(-0.92, wr, zr), Vector3(0.92, wr, zr)], wr, 0.33, 0.25, "olive_dark")
	var turret := _node("Turret", root, Vector3(0, 1.87, -0.15))
	var t := VehicleKit.new()
	var g := VehicleKit.new()
	var pivot := _bpu1(t, g, paint, dark)
	_mesh(t, "TurretMesh", turret)
	var gun := _node("Gun", turret, pivot)
	_mesh(g, "GunMesh", gun)
	_node("Muzzle", gun, Vector3(0, 0, -1.5))
	_node("Gunner", root, Vector3(0, 0.75, -0.15))
	return root


# =============================================================================================
# BTR-70 armoured personnel carrier with the BPU-1 turret
# =============================================================================================
func _build_btr70() -> Node3D:
	var root := Node3D.new()
	var k := VehicleKit.new()
	var axles := [-2.2, -0.85, 0.85, 2.2]
	var wr := 0.55
	var paint := "olive"
	var dark := "olive_dark"
	var bands := [dark, dark, paint, paint, paint, paint]
	var full := pv([Vector2(0, 0.47), Vector2(0.98, 0.47), Vector2(1.0, 1.13), Vector2(1.4, 1.17), Vector2(1.4, 1.4), Vector2(1.0, 1.85), Vector2(0, 1.87)])
	k.loft([
		[-3.77, pv([Vector2(0, 0.86), Vector2(0.82, 0.86), Vector2(0.84, 0.9), Vector2(1.05, 0.95), Vector2(1.05, 1.0), Vector2(0.85, 1.03), Vector2(0, 1.05)])],
		[-3.12, pv([Vector2(0, 0.5), Vector2(0.98, 0.5), Vector2(1.0, 1.13), Vector2(1.36, 1.17), Vector2(1.36, 1.36), Vector2(1.0, 1.44), Vector2(0, 1.46)])],
		[-2.5, full],
		[2.55, full],
		[3.77, pv([Vector2(0, 0.72), Vector2(0.95, 0.72), Vector2(0.98, 1.08), Vector2(1.32, 1.12), Vector2(1.32, 1.34), Vector2(0.98, 1.6), Vector2(0, 1.62)])],
	], bands)
	var gl_a := Vector3(0, 1.46, -3.12)
	var gl_b := Vector3(0, 1.87, -2.5)
	var up := (gl_b - gl_a).normalized()
	var out := Vector3(0, -up.z, up.y)
	if out.z > 0.0:
		out = -out
	var tilt := Basis(Vector3.RIGHT, -atan2(gl_b.y - gl_a.y, gl_b.z - gl_a.z) + PI * 0.5)
	for s in [-1.0, 1.0]:
		var c := gl_a.lerp(gl_b, 0.5) + Vector3(s * 0.42, 0, 0) + out * 0.012
		k.box(c, Vector3(0.62, 0.38, 0.015), "glass", tilt)
		var hinge := gl_b + Vector3(s * 0.42, 0.02, 0)
		var flap := Basis(Vector3.RIGHT, 0.5)
		k.box(hinge + flap * Vector3(0, 0, -0.24), Vector3(0.66, 0.025, 0.48), paint, flap)
		k.box(hinge + Vector3(0, 0.07, -0.32), Vector3(0.025, 0.15, 0.025), "black")
		k.cylinder(Vector3(s * 0.7, 1.12, -3.2), Vector3(s * 0.7, 1.12, -3.3), 0.07, 8, "black", -1.0, "light")
		k.box(Vector3(s * 0.7, 1.22, -3.26), Vector3(0.18, 0.02, 0.14), dark)
		# driver/commander hatches behind the windscreens, troop hatches on the roof
		k.cylinder(Vector3(s * 0.45, 1.86, -2.15), Vector3(s * 0.45, 1.91, -2.15), 0.28, 10, dark, -1.0, paint)
		for z in [0.25, 1.15]:
			k.box(Vector3(s * 0.62, 1.88, z), Vector3(0.5, 0.05, 0.62), dark)
		# side door between the 2nd and 3rd axles, firing ports, vision blocks
		var lean := Basis(Vector3.FORWARD, s * atan2(0.4, 0.45))
		k.box(Vector3(s * 1.205, 1.6, 0.05), Vector3(0.03, 0.42, 0.62), dark, lean)
		for z in [-1.6, -0.5, 0.75, 1.5]:
			k.cylinder(Vector3(s * 1.16, 1.58, z), Vector3(s * 1.24, 1.62, z), 0.05, 6, "black")
			k.box(Vector3(s * 1.1, 1.72, z + 0.18), Vector3(0.04, 0.06, 0.14), "glass", lean)
		# exhaust silencers on the rear corners, stowage
		k.cylinder(Vector3(s * 0.9, 1.35, 3.0), Vector3(s * 0.9, 1.35, 3.72), 0.09, 8, "black")
		k.box(Vector3(s * 1.42, 1.28, -1.6), Vector3(0.05, 0.2, 0.8), dark)
		k.box(Vector3(s * 1.42, 1.28, 1.6), Vector3(0.05, 0.2, 0.8), dark)
	# engine deck grilles
	for s in [-1.0, 1.0]:
		for i in 5:
			k.box(Vector3(s * 0.45, 1.86 - i * 0.045, 2.65 + i * 0.2), Vector3(0.7, 0.02, 0.12), "black", Basis(Vector3.RIGHT, -0.21))
	k.box(Vector3(0, 0.9, -3.8), Vector3(1.2, 0.06, 0.08), dark)
	k.box(Vector3(0, 1.0, 3.8), Vector3(0.6, 0.35, 0.04), dark)
	k.box(Vector3(0, 0.62, 0), Vector3(1.9, 0.3, 6.4), dark)
	_mesh(k, "Body", root)
	var hubs := []
	for z in axles:
		hubs.append(Vector3(-1.19, wr, z))
		hubs.append(Vector3(1.19, wr, z))
	_wheels(root, hubs, wr, 0.32, 0.25, "olive_dark", 14)
	var turret := _node("Turret", root, Vector3(0, 1.86, -0.95))
	var t := VehicleKit.new()
	var g := VehicleKit.new()
	var pivot := _bpu1(t, g, paint, dark)
	_mesh(t, "TurretMesh", turret)
	var gun := _node("Gun", turret, pivot)
	_mesh(g, "GunMesh", gun)
	_node("Muzzle", gun, Vector3(0, 0, -1.5))
	_node("Gunner", root, Vector3(0, 0.75, -0.95))
	return root


# =============================================================================================
# ZU-23-2 twin 23 mm anti-aircraft gun, dug in
# =============================================================================================
func _build_zu23() -> Node3D:
	var root := Node3D.new()
	var k := VehicleKit.new()
	var paint := "olive"
	var dark := "olive_dark"
	# sandbag ring round the pit (open at the back for the ammunition), two courses high
	var ring_r := 2.55
	var n := 22
	for course in 2:
		for i in n:
			var a := TAU * (i + 0.5 * course) / n
			if absf(wrapf(a - PI, -PI, PI)) < 0.45:
				continue                    # the gap at the back (+z)
			var c := Vector3(sin(a) * ring_r, 0.16 + course * 0.27, -cos(a) * ring_r)
			k.box(c, Vector3(0.68, 0.26, 0.42), "canvas" if (i + course) % 3 else "tan_dust", Basis(Vector3.UP, -a))
	# carriage: the low box frame on its three levelling jacks, with the towing bar folded
	k.box(Vector3(0, 0.34, 0.05), Vector3(0.9, 0.16, 1.9), paint)
	k.box(Vector3(0, 0.3, -1.25), Vector3(0.22, 0.1, 0.7), paint)          # front leg
	for s in [-1.0, 1.0]:
		k.box(Vector3(s * 0.7, 0.3, 0.55), Vector3(0.6, 0.1, 0.2), paint, Basis(Vector3.UP, s * 0.5))   # side legs
		k.cylinder(Vector3(s * 0.98, 0.0, 0.75), Vector3(s * 0.98, 0.32, 0.75), 0.05, 6, "gun")      # jack screws
		k.cylinder(Vector3(s * 0.98, 0.0, 0.75), Vector3(s * 0.98, 0.03, 0.75), 0.14, 8, "gun")      # jack pads
		# the wheels, lifted clear of the ground on their swing arms
		k.box(Vector3(s * 0.62, 0.42, 0.2), Vector3(0.12, 0.1, 0.5), dark)
		k.push(Transform3D(Basis.IDENTITY, Vector3(s * 0.82, 0.46, 0.25)))
		k.wheel(Vector3.ZERO, 0.36, 0.2, 0.2, "olive_dark", 12, true, s)
		k.pop()
	k.cylinder(Vector3(0, 0.0, -1.55), Vector3(0, 0.3, -1.55), 0.05, 6, "gun")
	k.cylinder(Vector3(0, 0.0, -1.55), Vector3(0, 0.03, -1.55), 0.14, 8, "gun")
	k.box(Vector3(0.0, 0.46, 1.25), Vector3(0.1, 0.08, 0.9), dark, Basis(Vector3.RIGHT, -0.15))   # drawbar
	# spare ammunition boxes stacked in the pit
	for i in 3:
		k.box(Vector3(1.55, 0.13 + i * 0.22, 1.0 - i * 0.05), Vector3(0.5, 0.2, 0.26), "olive_dust" if i % 2 else dark)
	k.box(Vector3(-1.5, 0.13, 1.2), Vector3(0.5, 0.2, 0.26), dark)
	_mesh(k, "Body", root)
	# upper mount: the rotating platform with both seats and the cradle's side frames
	var turret := _node("Turret", root, Vector3(0, 0.42, 0.0))
	var t := VehicleKit.new()
	t.cylinder(Vector3(0, 0.0, 0), Vector3(0, 0.08, 0), 0.62, 14, paint)
	t.box(Vector3(0, 0.12, 0.2), Vector3(1.2, 0.06, 0.9), paint)           # platform
	for s in [-1.0, 1.0]:
		t.box(Vector3(s * 0.32, 0.38, -0.1), Vector3(0.06, 0.5, 0.42), paint)   # side frames up to the trunnions
		# the two seats out at the back corners, the gunner on the left with the foot pedals
		t.box(Vector3(s * 0.42, 0.42, 0.62), Vector3(0.36, 0.05, 0.32), "seat")
		t.box(Vector3(s * 0.42, 0.62, 0.8), Vector3(0.36, 0.36, 0.05), "seat")
		t.cylinder(Vector3(s * 0.42, 0.15, 0.62), Vector3(s * 0.42, 0.4, 0.62), 0.03, 6, "gun")
		# hand wheels for traverse and elevation
		t.cylinder(Vector3(s * 0.2, 0.55, 0.42), Vector3(s * 0.2, 0.57, 0.36), 0.12, 10, "black")
	t.box(Vector3(-0.42, 0.22, 0.25), Vector3(0.3, 0.04, 0.16), "black")           # pedals
	_mesh(t, "TurretMesh", turret)
	var gun := _node("Gun", turret, Vector3(0, 0.62, -0.1))
	var g := VehicleKit.new()
	for s in [-1.0, 1.0]:
		var x: float = s * 0.13
		g.box(Vector3(x, 0.0, 0.08), Vector3(0.15, 0.2, 1.1), "gun")                       # 2A14 receiver
		g.box(Vector3(x, 0.12, 0.1), Vector3(0.1, 0.05, 0.7), "gun")                         # feed cover
		g.cylinder(Vector3(x, 0.0, -0.47), Vector3(x, 0.0, -0.95), 0.055, 8, "gun")          # barrel jacket / spring
		g.cylinder(Vector3(x, 0.0, -0.95), Vector3(x, 0.0, -2.42), 0.03, 8, "gun")           # barrel
		g.cylinder(Vector3(x, 0.0, -2.42), Vector3(x, 0.0, -2.58), 0.055, 8, "gun", 0.05)    # flash hider
		g.cylinder(Vector3(x, 0.0, -1.7), Vector3(x, 0.0, -1.76), 0.045, 8, "gun")           # barrel carrying handle collar
		g.box(Vector3(s * 0.33, -0.02, 0.15), Vector3(0.2, 0.3, 0.5), dark)                 # 50-round box on the outside
		g.box(Vector3(s * 0.23, 0.05, 0.15), Vector3(0.06, 0.08, 0.36), "brass")            # belt going in
	g.box(Vector3(0, -0.08, 0.1), Vector3(0.12, 0.1, 0.6), "gun")                            # cradle between the guns
	# ZAP-23 sight on its arm in front of the gunner (left seat)
	g.box(Vector3(-0.3, 0.32, 0.38), Vector3(0.1, 0.18, 0.14), "gun")
	g.box(Vector3(-0.3, 0.42, 0.31), Vector3(0.08, 0.06, 0.012), "glass")
	g.box(Vector3(-0.22, 0.2, 0.38), Vector3(0.1, 0.05, 0.05), "gun")
	_mesh(g, "GunMesh", gun)
	_node("Muzzle", gun, Vector3(0, 0.0, -2.6))
	_node("Gunner", root, Vector3(-0.42, 0.84, 0.62))
	return root
