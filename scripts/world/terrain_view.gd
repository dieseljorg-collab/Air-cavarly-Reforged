class_name TerrainView
extends Node3D
## Draws a Terrain, section by section (768 m squares), in three levels of detail: full detail
## near the camera, every other grid point further out, and a coarse 96 m grid beyond, with whole blocks of
## 4 x 4 sections in the distance. What they look like is GermanyGround's work.
##
## The meshes are made by MapStreamer as the camera moves (on a worker thread: chunk_arrays() only reads its
## arguments), and installed here on the main thread.

const LOD_STEPS := [1, 2, 8]

var terrain: Terrain
var germany: GermanyGround
## Far blocks of 4 x 4 sections, Vector2i -> MeshInstance3D.
var blocks := {}
## Vector3i(sx, sz, lod) -> MeshInstance3D
var meshes := {}


func setup(t: Terrain) -> void:
	terrain = t
	germany = GermanyGround.new(t)


# --- installing (main thread) --------------------------------------------------------------
func install(key: Vector3i, data: Dictionary) -> void:
	if meshes.has(key):
		return
	var m := ArrayMesh.new()
	for part: Array in [["terrain", germany.ground_mat], ["road", germany.road_mat], ["river", germany.river_mat], ["solid", germany.solid_mat],
			["fence", germany.fence_mat]]:
		if data.has(part[0]):
			m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, data[part[0]])
			m.surface_set_material(m.get_surface_count() - 1, part[1])
	# the far levels never get close enough to cast a shadow worth drawing
	meshes[key] = _place(m, "Chunk_%d_%d_%d" % [key.x, key.y, key.z], key.z == 0)
	for sign: Array in data.get("signs", []):
		meshes[key].add_child(_town_name(sign[0], sign[1], sign[2]))


func _place(m: ArrayMesh, node_name: String, shadow: bool) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON if shadow else GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	add_child(mi)
	return mi


## The name on a town's yellow sign.
func _town_name(at: Vector3, yaw: float, town: String) -> Label3D:
	var l := Label3D.new()
	l.text = town
	l.font_size = 64
	l.outline_size = 0
	l.pixel_size = minf(0.0042, 1.4 / maxf(1.0, town.length() * 36.0))      # as wide as the board at most
	l.modulate = Color(0.04, 0.04, 0.04)
	l.shaded = true
	l.double_sided = false
	l.visibility_range_end = 130.0
	l.position = at
	l.rotation.y = yaw
	return l


## The far ground: a 3 km block.
func install_block(b: Vector2i, arrays: Array) -> void:
	if blocks.has(b):
		return
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	m.surface_set_material(0, germany.ground_mat)
	blocks[b] = _place(m, "Block_%d_%d" % [b.x, b.y], false)


func unload_block(b: Vector2i) -> void:
	if blocks.has(b):
		blocks[b].queue_free()
		blocks.erase(b)


func unload(key: Vector3i) -> void:
	if meshes.has(key):
		meshes[key].queue_free()
		meshes.erase(key)


## Show the level `want` of section s if it is there, else the nearest level that is.
func show_level(s: Vector2i, want: int) -> int:
	var shown := -1
	for d in [0, -1, 1, -2, 2]:
		var lod: int = want + d
		if lod >= 0 and lod < LOD_STEPS.size() and meshes.has(Vector3i(s.x, s.y, lod)):
			shown = lod
			break
	for lod in LOD_STEPS.size():
		var key := Vector3i(s.x, s.y, lod)
		if meshes.has(key):
			meshes[key].visible = lod == shown
	return shown


# --- making (any thread) -------------------------------------------------------------------
## Mesh arrays for section s at level lod, with heights from `store` (a Terrain.snapshot()).
func chunk_arrays(store: Array, s: Vector2i, lod: int) -> Dictionary:
	return germany.section_arrays(store, s, lod)


## The colour of the ground at one point (the grass takes it).
func colour_at(x: float, z: float) -> Color:
	return germany.colour_at(x, z)
