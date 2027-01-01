class_name GrassField
extends MultiMeshInstance3D
## Grass on the ground round the camera, so it has depth close up (on foot, and in a low hover): blades
## that sway in the wind, denser near the eye and in clumps, with some taller stalks gone to seed. One MultiMesh of at most
## 4500 tufts within RADIUS, remade when the camera has moved REBUILD metres; nothing when the
## camera is high up or the GRAPHICS setting is LOW. The shader gives each tuft the colour the ground picture
## has under it, and only stubble on ploughed fields. None on roads, water, steep slopes, helipads and the base's ground.

const RADIUS := 36.0
const SPACING := 0.82
const FULL := 14.0                  # m with every tuft; they thin out from there
const REBUILD := 7.0
const MAX_AGL := 30.0
const PAD_RADIUS := 15.2
const BASE_RADIUS := 136.0          # none on the concrete round the base's pads
const MIN_GAP := 0.4                # s between rebuilds (flying low and fast)

var terrain: Terrain
var view: TerrainView
var veg: Vegetation
var _centre := Vector3.INF
var _task := -1
var _result := PackedFloat32Array()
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
	var mat := GermanyGround._mat(SHADER)
	for what in ["picture", "map_origin", "map_size"]:
		mat.set_shader_parameter(what, v.germany.ground_mat.get_shader_parameter(what))
	multimesh.mesh.surface_set_material(0, mat)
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


## The tufts round `at`, as a MultiMesh buffer. Thread-safe: reads only `store` (heights) and the
## map's data. The same spot always gets the same tuft (seeded by its cell).
func _compute(at: Vector3, store: Array) -> PackedFloat32Array:
	var rng := RandomNumberGenerator.new()
	var n := int(RADIUS / SPACING)
	var gx := int(floor(at.x / SPACING))
	var gz := int(floor(at.z / SPACING))
	var buf := PackedFloat32Array()      # 12 floats of transform + 4 of colour per tuft
	var here := Vector2(at.x, at.z)
	var pads := PackedVector2Array()         # the enemy's gravel helipads near by (EnemyAirWing)
	for cap: Dictionary in MapLayout.CAPITALS:
		for p: Vector2 in (cap["pads"] as Array) + [cap.get("lift_pad", Vector2.INF), cap.get("gunship_pad", Vector2.INF)]:
			if here.distance_to(p) < RADIUS + PAD_RADIUS:
				pads.append(p)
	var roads := roads_near(terrain, here, RADIUS)
	var at_base := here.distance_to(MapLayout.FOB) < BASE_RADIUS + RADIUS
	var on_field := GermanyLayout.on_runway(here) or GermanyLayout.on_runway(here, "soviet")
	var at_strip := Geometry2D.get_closest_point_to_segment(here, GermanyLayout.strip["a"], GermanyLayout.strip["b"]).distance_to(here) < 90.0 + RADIUS
	for j in range(-n, n + 1):
		for i in range(-n, n + 1):
			var cx := gx + i
			var cz := gz + j
			var far := Vector2(i, j).length() * SPACING
			if far > RADIUS:
				continue
			rng.seed = hash(Vector2i(cx, cz))
			var x := (cx + rng.randf()) * SPACING
			var z := (cz + rng.randf()) * SPACING
			# clumps 3 to 8 m across, and thinner further off
			var clump := 0.5 + 0.25 * sin(x * 0.71 + 1.7 * sin(z * 0.23)) + 0.25 * sin(z * 0.87 + 1.9 * sin(x * 0.31))
			if rng.randf() > (0.25 + 0.75 * clump) * (1.0 - 0.8 * smoothstep(FULL, RADIUS, far)):
				continue
			if Winter.on and rng.randf() < 0.55:
				continue                          # most of it lies under the snow
			var p := Vector2(x, z)
			if at_base and p.distance_to(MapLayout.FOB) < BASE_RADIUS:
				continue
			if on_field and (GermanyLayout.on_runway(p) or GermanyLayout.on_runway(p, "soviet")):
				continue
			if at_strip and Geometry2D.get_closest_point_to_segment(p, GermanyLayout.strip["a"], GermanyLayout.strip["b"]).distance_to(p) < 90.0:
				continue
			# the map counts the land along roads as bare too: there only the road itself is
			var cover := terrain.germany.cover_at(x, z)
			var bare := cover == GermanyData.Cover.WATER
			var by_road := false
			for q in pads:
				bare = bare or p.distance_to(q) < PAD_RADIUS
			for k in range(0, roads.size(), 3):
				if bare:
					break
				var d := Geometry2D.get_closest_point_to_segment(p, roads[k], roads[k + 1]).distance_to(p) - roads[k + 2].x
				bare = d < 0.0
				by_road = by_road or d < 14.0
			if bare or (cover == GermanyData.Cover.BARE and not by_road):
				continue
			var h := terrain.height_in(store, x, z)
			var e := 2.0
			if Vector2(terrain.height_in(store, x + e, z) - h, terrain.height_in(store, x, z + e) - h).length() > 0.7 * e:
				continue
			var s := rng.randf_range(0.75, 1.3)
			var tall := rng.randf_range(0.7, 1.15) + 0.35 * clump
			var seedy := 0.0
			if rng.randf() < 0.07:                # a few long stalks gone to seed
				tall *= 1.9
				s *= 0.7
				seedy = 1.0
			var b := Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s * tall, s))
			var shade := rng.randf_range(0.85, 1.15)
			buf.append_array([b.x.x, b.y.x, b.z.x, x, b.x.y, b.y.y, b.z.y, h - 0.03, b.x.z, b.y.z, b.z.z, z,
				shade, shade * rng.randf_range(0.95, 1.05), shade * 0.95, seedy])
	return buf


## Stretches of road within `r` of p, three entries each: one end, the other, (half its width, 0).
static func roads_near(t: Terrain, p: Vector2, r: float) -> PackedVector2Array:
	var out := PackedVector2Array()
	var w := t.cell * Terrain.SECTION_CELLS
	var s0 := t.section_of(p.x - r, p.y - r)
	var s1 := t.section_of(p.x + r, p.y + r)
	for sz in range(s0.y, s1.y + 1):
		for sx in range(s0.x, s1.x + 1):
			var o := t.origin + Vector2(sx, sz) * w
			for road: Dictionary in t.germany.section(sx, sz)["roads"]:
				var cls: int = road["cls"]
				if cls == GermanyData.Line.FENCE or cls == GermanyData.Line.SIGNAL:
					continue
				var half := float(road["width"]) * 0.5 + (0.1 if cls != GermanyData.Line.STREET else 1.2)
				if cls == GermanyData.Line.TRACK:
					half = 1.05                       # some grows over its edges
				var pts: PackedVector3Array = road["pts"]
				var a := o + Vector2(pts[0].x, pts[0].z)
				for i in range(1, pts.size()):
					var b := o + Vector2(pts[i].x, pts[i].z)
					if Geometry2D.get_closest_point_to_segment(p, a, b).distance_to(p) < r + half:
						out.append_array([a, b, Vector2(half, 0.0)])
					a = b
	return out


## A tuft: eight blades leaning out (one triangle each, both sides drawn), about 30 cm tall. UV.y
## is how high up the blade a corner is.
static func _tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for k in 8:
		var a := TAU * float(k) / 8.0 + 0.4 * float(k % 2)
		var out := Vector3(cos(a), 0.0, sin(a))
		var side := Vector3(-out.z, 0.0, out.x) * 0.026
		var root := out * (0.05 + 0.07 * float(k % 3))
		var tip := out * (0.18 + 0.09 * float(k % 3)) + Vector3(0, 0.20 + 0.07 * float((k * 2) % 3), 0)
		st.set_normal((out * 0.35 + Vector3(0, 1.5, 0)).normalized())
		for v: Array in [[root - side, 0.0], [root + side, 0.0], [tip, 1.0]]:
			st.set_uv(Vector2(0, v[1]))
			st.add_vertex(v[0])
	return st.commit()


const SHADER := """
shader_type spatial;
render_mode cull_disabled, specular_disabled;

uniform sampler2D picture : source_color, filter_linear_mipmap, repeat_disable;
uniform vec2 map_origin;
uniform float map_size;
varying vec3 tint;

void vertex() {
	vec3 root = MODEL_MATRIX[3].xyz;
	float up = UV.y;
	vec3 c = textureLod(picture, (root.xz - map_origin) / map_size, 0.0).rgb;
	// ploughed and stubble fields: short straw only
	float dry = smoothstep(0.92, 1.12, c.r / max(c.g, 0.001)) * smoothstep(1.25, 1.5, c.r / max(c.b, 0.001));
	VERTEX.y *= mix(1.0, 0.38, dry);
#ifdef SNOW
	VERTEX.y = VERTEX.y * 0.9 - 0.06;      // it stands in the snow
#endif
	vec2 wind = vec2(sin(TIME * 1.9 + root.x * 0.35 + root.z * 0.2), cos(TIME * 1.5 + root.z * 0.4));
	VERTEX.xz += wind * up * 0.035;
	// shrink away at the rim instead of popping
	VERTEX *= 1.0 - smoothstep(25.0, 35.0, distance(root, CAMERA_POSITION_WORLD));
	tint = c * 0.62 * mix(0.55, 1.5, up) * COLOR.rgb;
	tint = mix(tint, vec3(0.40, 0.33, 0.17) * mix(0.5, 1.0, up), max(dry * 0.6, COLOR.a * 0.7));
#ifdef SNOW
	tint = mix(vec3(0.24, 0.20, 0.12), vec3(0.42, 0.40, 0.34), up) * COLOR.rgb;      // dead stalks with rime on them
	tint = mix(SNOW_COLOUR, tint, smoothstep(0.0, 0.45, up));
#endif
}

void fragment() {
	ALBEDO = tint;
	NORMAL = normalize((VIEW_MATRIX * vec4(0.0, 1.0, 0.0, 0.0)).xyz);
	ROUGHNESS = 1.0;
}
"""
