extends SceneTree
## How far the drawn roads lie above (+) or under (-) the drawn ground, by road class:
## godot --headless --path . --script res://tools/germany/road_gaps.gd -- [every=9] [lod=0]
## Measured at the corners, sides and middle of road triangles near the ground (bridges, over 3 m, are counted apart).

const NAMES := {0: "Autobahn", 1: "trunk", 2: "primary", 3: "secondary", 4: "tertiary", 5: "lane", 6: "street", 7: "service",
	8: "track", 9: "slip road", 10: "railway", 32: "patrol road", 33: "raked strip"}
var t := Terrain.new()
var step := 12.0


func _initialize() -> void:
	var every := 9
	var lod := 0
	for a in OS.get_cmdline_user_args():
		if a.begins_with("every="): every = int(a.trim_prefix("every="))
		if a.begins_with("lod="): lod = int(a.trim_prefix("lod="))
	step = 12.0 * int(TerrainView.LOD_STEPS[lod])
	MapLayout.apply(t)
	t.prepare()
	var g := GermanyGround.new(t)
	var gaps := {}
	var tris := 0
	var made := 0
	var usec := 0
	for k in range(0, t.sections * t.sections, every):
		var s := Vector2i(k % t.sections, k / t.sections)
		for dz in range(-1, 2):
			for dx in range(-1, 2):
				if Rect2i(0, 0, t.sections, t.sections).has_point(s + Vector2i(dx, dz)):
					t.ensure_section(s.x + dx, s.y + dz)
		var store := t.snapshot()
		var t0 := Time.get_ticks_usec()
		var out := g.section_arrays(store, s, lod)
		usec += Time.get_ticks_usec() - t0
		made += 1
		if not out.has("road"):
			continue
		var v: PackedVector3Array = out["road"][Mesh.ARRAY_VERTEX]
		var c: PackedColorArray = out["road"][Mesh.ARRAY_COLOR]
		var ix: PackedInt32Array = out["road"][Mesh.ARRAY_INDEX]
		tris += ix.size() / 3
		for i in range(0, ix.size(), 3):
			var p := v[ix[i]]
			var q := v[ix[i + 1]]
			var r := v[ix[i + 2]]
			var cls := int(round(c[ix[i]].a * 100.0))
			if not gaps.has(cls):
				gaps[cls] = PackedFloat32Array()
			for x: Vector3 in [p, q, r, (p + q) * 0.5, (q + r) * 0.5, (r + p) * 0.5, (p + q + r) / 3.0]:
				gaps[cls].append(x.y - drawn(x.x, x.z))
	print("%d sections, %.1f ms each, %d road triangles each" % [made, usec / 1000.0 / made, tris / made])
	var keys := gaps.keys()
	keys.sort()
	for cls: int in keys:
		var a: PackedFloat32Array = gaps[cls]
		var over := 0
		var low := PackedFloat32Array()
		for x in a:
			if x > 3.0: over += 1
			else: low.append(x)
		low.sort()
		if low.is_empty():
			continue
		var at := func(f: float) -> float: return low[int(f * (low.size() - 1))]
		print("%-12s %6d points  1%% %6.2f  10%% %6.2f  half %6.2f  90%% %6.2f  99%% %6.2f  most %6.2f   bridges %d" % [NAMES.get(cls, str(cls)),
			a.size(), at.call(0.01), at.call(0.1), at.call(0.5), at.call(0.9), at.call(0.99), at.call(1.0), over])
	quit()


## The ground as its triangles are drawn (the diagonal runs from +x to +z), not the curved surface between four points.
func drawn(x: float, z: float) -> float:
	var gx := (x - t.origin.x) / step
	var gz := (z - t.origin.y) / step
	var ix := int(floor(gx))
	var iz := int(floor(gz))
	var k := int(step / 12.0)
	var fx := gx - ix
	var fz := gz - iz
	var b := t.grid_height((ix + 1) * k, iz * k)
	var c := t.grid_height(ix * k, (iz + 1) * k)
	if fx + fz <= 1.0:
		var a := t.grid_height(ix * k, iz * k)
		return a + (b - a) * fx + (c - a) * fz
	var d := t.grid_height((ix + 1) * k, (iz + 1) * k)
	return d + (c - d) * (1.0 - fx) + (b - d) * (1.0 - fz)
