class_name GrassField
extends MultiMeshInstance3D
## Tufts of grass on the ground round the camera, so the ground has some
## texture close up (on foot, and in a low hover). One MultiMesh, about 2700 tufts within
## RADIUS, remade when the camera has moved REBUILD metres; nothing when the camera is high up
## or the GRAPHICS setting is LOW. Tufts take the ground's colour (TerrainView._color), keep
## off roads, water, steep slopes, helipads and the packed earth of the base, villages and LZs.

const RADIUS := 34.0
const SPACING := 1.15
const REBUILD := 10.0
const MAX_AGL := 30.0
const PAD_RADIUS := 15.2
const MIN_GAP := 0.4                # s between rebuilds (flying low and fast)

var terrain: Terrain
var view: TerrainView
var veg: Vegetation
var _centre := Vector3.INF
var _task := -1
var _result := PackedFloat32Array()
var _empty := PackedInt32Array()
var _since := 0.0


func setup(t: Terrain, v: TerrainView, p_veg: Vegetation) -> void:
	terrain = t
	view = v
	veg = p_veg
	name = "Grass"
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	multimesh = MultiMesh.new()
	multimesh.transform_format = MultiMesh.TRANSFORM_3D
	multimesh.use_colors = true
	multimesh.mesh = _tuft_mesh()
	multimesh.instance_count = 0
	visibility_range_end = RADIUS + 6.0
	visibility_range_end_margin = 4.0
	visibility_range_fade_mode = GeometryInstance3D.VISIBILITY_RANGE_FADE_SELF


func _process(dt: float) -> void:
	_since += dt
	var cam := get_viewport().get_camera_3d()
	if cam == null or terrain == null:
		return
	if GraphicsQuality.current == "low":
		visible = false
		return
	var p := cam.global_position
	var agl := p.y - terrain.height(p.x, p.z)
	visible = agl < MAX_AGL
	if not visible:
		return
	if _task != -1:
		if WorkerThreadPool.is_task_completed(_task):
			WorkerThreadPool.wait_for_task_completion(_task)
			_task = -1
			_apply(_result)
		return
	if (_centre == Vector3.INF or Vector2(p.x - _centre.x, p.z - _centre.z).length() > REBUILD) and _since > MIN_GAP:
		# worked out on a worker thread from a snapshot of the heights; shown when ready
		_centre = p
		_since = 0.0
		var store := terrain.snapshot()
		_task = WorkerThreadPool.add_task(func() -> void: _result = _compute(p, store))


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Lays the tufts round `at` now (tools and tests; the game does it on a worker thread).
func rebuild(at: Vector3) -> void:
	_centre = at
	_since = 0.0
	_apply(_compute(at, terrain.snapshot()))


func _apply(buf: PackedFloat32Array) -> void:
	multimesh.instance_count = buf.size() / 16
	if buf.size() > 0:
		multimesh.buffer = buf


## The tufts round `at`, as a MultiMesh buffer. Thread-safe: reads only `store` (heights), the
## view's colours and the road mask. The same spot always gets the same tuft (seeded by its cell).
func _compute(at: Vector3, store: Array) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	var shade := {}                    # 6 m cell -> the ground's colour there
	var n := int(RADIUS / SPACING)
	var gx := int(floor(at.x / SPACING))
	var gz := int(floor(at.z / SPACING))
	var buf := PackedFloat32Array()      # 12 floats of transform + 4 of colour per tuft
	var built := []
	for z in terrain.zones:
		if Vector2(at.x, at.z).distance_to(z["center"]) < RADIUS + float(z["inner"]) + 20.0:
			built.append(z)
	var pads := PackedVector2Array()         # the enemy's gravel helipads near by (EnemyAirWing)
	for cap: Dictionary in MapLayout.CAPITALS:
		for p: Vector2 in (cap["pads"] as Array) + [cap.get("lift_pad", Vector2.INF), cap.get("gunship_pad", Vector2.INF)]:
			if Vector2(at.x, at.z).distance_to(p) < RADIUS + PAD_RADIUS:
				pads.append(p)
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var cx := gx + i
			var cz := gz + j
			rng.seed = hash(Vector2i(cx, cz))
			var x := (cx + rng.randf()) * SPACING
			var z := (cz + rng.randf()) * SPACING
			var d := Vector2(x - at.x, z - at.z).length()
			if d > RADIUS or rng.randf() < (0.90 if terrain.desert else 0.12):     # the desert has a dry tuft here and there
				continue
			var h := terrain.height_in(store, x, z)
			if h < Terrain.WATER_LEVEL + 1.2:
				continue
			var nrm := terrain.normal_in(store, x, z)
			if nrm.y < 0.8:
				continue
			if veg and veg._on_road(x, z):
				continue
			var bare := false
			for zn: Dictionary in built:
				if Vector2(x, z).distance_to(zn["center"]) < float(zn["inner"]) * 0.85:
					bare = true
					break
			for p in pads:
				bare = bare or Vector2(x, z).distance_to(p) < PAD_RADIUS
			if bare:
				continue
			var key := Vector2i(int(floor(x / 6.0)), int(floor(z / 6.0)))
			if not shade.has(key):
				shade[key] = view._color(x, z, h, nrm.y, _empty)
			var ground: Color = shade[key]
			var s := rng.randf_range(0.6, 1.25)
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * rng.randf_range(0.7, 1.3), s))
			var col := (ground * rng.randf_range(0.85, 1.15)).lerp(Color(0.6, 0.56, 0.36), rng.randf() * 0.25)
			buf.append_array([b.x.x, b.y.x, b.z.x, x, b.x.y, b.y.y, b.z.y, h - 0.03, b.x.z, b.y.z, b.z.z, z,
				col.r, col.g, col.b, 1.0])
	return buf


## A tuft: seven blades leaning out (one triangle each, both sides drawn), about 35 cm tall.
static func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 7:
		var a := TAU * float(k) / 7.0 + 0.4 * float(k % 2)
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-out.z, 0.0, out.x) * 0.06
		var root := out * 0.03
		var tip := out * (0.14 + 0.05 * float(k % 3)) + Vector3(0, 0.26 + 0.08 * float(k % 3), 0)
		var nrm := (out + Vector3(0, 1.5, 0)).normalized()
		st.set_normal(nrm)
		st.set_color(Color(0.88, 0.88, 0.88))
		st.add_vertex(root - side)
		st.set_color(Color(0.88, 0.88, 0.88))
		st.add_vertex(root + side)
		st.set_color(Color(1.1, 1.1, 1.0))
		st.add_vertex(tip)
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.roughness = 1.0
	mat.metallic_specular = 0.0
	m.surface_set_material(0, mat)
	return m
