class_name AircraftDetails
extends Node3D
## The small things on an aircraft: screws round its panes, warning stencils, static wicks. What goes where is worked out
## by tools/detail/build.py and kept in data/detail_<model>.json. One mesh per moving part (airframe, doors, canopy) for the
## outside and one for the side towards the pilot, drawn only from close by, without shadows, in one material. A wreck bends
## and tears them like any other part (AirframeWreck, TailBreak).
## The sun's flashes on the same aircraft: SunGlint.

const ATLAS := preload("res://textures/aircraft_details.png")
## Drawn to (m): screws on the outside, screws inside the cockpit and cabin, stencils and wicks.
const OUT_RANGE := 26.0
const IN_RANGE := 9.0
const MARK_RANGE := 70.0
const HEAD := 0.0058                 # radius of a screw's head
const HEAD_IN := 0.0045              # inside, where the eye is half a metre away
const CORNERS := 8

static var enabled := true
static var _data := {}               # model -> the file
static var _made := {}               # model -> {part: {"out": mesh, "in": mesh, "marks": mesh}}
static var _material: StandardMaterial3D

var _task := -1
var _result := {}
var _model: Node3D
var _key := ""
var shown: Array[MeshInstance3D] = []


static func path_of(model_path: String) -> String:
	return "res://data/detail_%s.json" % model_path.get_file().get_basename()


static func data_of(model_path: String) -> Dictionary:
	var k := path_of(model_path)
	if not _data.has(k):
		var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(k)) if FileAccess.file_exists(k) else null
		_data[k] = d if d is Dictionary else {"parts": {}}
	return _data[k]


## Puts the details on `m`; null if there are none for it. The meshes are made on a worker thread the first time.
static func fit(m: Node3D, model_path: String) -> AircraftDetails:
	if not enabled or (data_of(model_path)["parts"] as Dictionary).is_empty():
		return null
	var d := AircraftDetails.new()
	d.name = "AircraftDetails"
	d._model = m
	d._key = path_of(model_path)
	m.add_child(d)
	if _made.has(d._key):
		d._show()
	else:
		var data: Dictionary = _data[d._key]
		d._task = WorkerThreadPool.add_task(func() -> void: d._result = arrays(data))
	return d


func _process(_dt: float) -> void:
	if _task == -1:
		set_process(false)
	elif WorkerThreadPool.is_task_completed(_task):
		_finish()


func _exit_tree() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


## Waits for the meshes (tests and pictures).
func finish() -> void:
	if _task != -1:
		_finish()


func _finish() -> void:
	WorkerThreadPool.wait_for_task_completion(_task)
	_task = -1
	if not _made.has(_key):
		var out := {}
		for part: String in _result:
			out[part] = {}
			for what: String in _result[part]:
				var mesh := ArrayMesh.new()
				mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, _result[part][what])
				mesh.surface_set_material(0, material())
				AircraftJoin.know(mesh, [_result[part][what]])       # for a wreck, which bends them with the skin
				out[part][what] = mesh
		_made[_key] = out
	_result = {}
	_show()


func _show() -> void:
	set_process(false)
	var far := GraphicsQuality.detail_range()
	for part: String in _made[_key]:
		var on: Node3D = self if part == "." else _model.find_child(part, true, false) as Node3D
		if on == null:
			continue
		for what: String in _made[_key][part]:
			var mi := MeshInstance3D.new()
			mi.name = "Details_" + what
			mi.set_meta("details", true)
			mi.mesh = _made[_key][part][what]
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			mi.visibility_range_end = {"out": OUT_RANGE, "in": IN_RANGE, "marks": MARK_RANGE}[what] * far \
					+ mi.mesh.get_aabb().get_longest_axis_size() * 0.5       # the range is measured to the middle of it
			mi.visibility_range_end_margin = 1.0
			on.add_child(mi)
			shown.append(mi)


static func material() -> StandardMaterial3D:
	if _material == null:
		var m := StandardMaterial3D.new()
		m.resource_name = "AircraftDetails"
		m.albedo_texture = ATLAS
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
		m.alpha_scissor_threshold = 0.5
		m.roughness = 0.42
		m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		_material = m
	return _material


# --- building the meshes (on a worker thread) -------------------------------------------------
static func arrays(data: Dictionary) -> Dictionary:
	var out := {}
	for part: String in data["parts"]:
		var d: Dictionary = data["parts"][part]
		var made := {}
		for what in ["out", "in"]:
			if d.has(what):
				made[what] = screws(d[what], int(data["kind"]), HEAD if what == "out" else HEAD_IN)
		if d.has("marks"):
			made["marks"] = _marks(d["marks"])
		if not made.is_empty():
			out[part] = made
	return out


## Every screw is an eight-cornered head whose corners' normals lean outwards, so that it catches the light like a
## domed one; `kind` is the slot in it (0 cross, 1 straight).
static func screws(d: Dictionary, kind: int, head := HEAD) -> Array:
	var n := int(d["n"])
	var at := Marshalls.base64_to_raw(d["at"])
	var way := Marshalls.base64_to_raw(d["way"])
	var col := Marshalls.base64_to_raw(d["col"])
	var v := PackedVector3Array()
	var nr := PackedVector3Array()
	var uv := PackedVector2Array()
	var cl := PackedColorArray()
	var ix := PackedInt32Array()
	v.resize(n * CORNERS)
	nr.resize(n * CORNERS)
	uv.resize(n * CORNERS)
	cl.resize(n * CORNERS)
	ix.resize(n * (CORNERS - 2) * 3)
	var cell := Vector2(0.125, 0.25)
	var mid := Vector2(0.0625 + 0.125 * kind, 0.125)
	var ring := PackedVector2Array()
	for c in CORNERS:
		ring.append(Vector2.from_angle(TAU * (c + 0.5) / CORNERS))
	for i in n:
		var p := Vector3(at.decode_s16(i * 6), at.decode_s16(i * 6 + 2), at.decode_s16(i * 6 + 4)) * 0.001
		var o := Vector3(way.decode_s8(i * 3), way.decode_s8(i * 3 + 1), way.decode_s8(i * 3 + 2)).normalized()
		var x := o.cross(Vector3.UP if absf(o.y) < 0.9 else Vector3.RIGHT).normalized().rotated(o, float(i * 7 % 11))
		var y := o.cross(x)
		var shade := Color8(col[i * 3], col[i * 3 + 1], col[i * 3 + 2])
		p += o * 0.0016                  # clear of the paint, also seen from far off
		for c in CORNERS:
			var k := i * CORNERS + c
			var r := x * ring[c].x + y * ring[c].y
			v[k] = p + r * head
			nr[k] = (o + r * 0.65).normalized()
			uv[k] = mid + ring[c] * cell * 0.49
			cl[k] = shade
		for c in CORNERS - 2:
			var q := (i * (CORNERS - 2) + c) * 3
			ix[q] = i * CORNERS
			ix[q + 1] = i * CORNERS + c + 2
			ix[q + 2] = i * CORNERS + c + 1
	return _surface(v, nr, uv, cl, ix)


static func _marks(d: Dictionary) -> Array:
	var f := func(k: String) -> PackedFloat32Array: return Marshalls.base64_to_raw(d[k]).to_float32_array()
	var col: PackedFloat32Array = f.call("col")
	var cl := PackedColorArray()
	for i in range(0, col.size(), 4):
		cl.append(Color(col[i], col[i + 1], col[i + 2], col[i + 3]))
	return _surface(_three(f.call("v")), _three(f.call("n")), _two(f.call("uv")), cl, Marshalls.base64_to_raw(d["ix"]).to_int32_array())


static func _three(a: PackedFloat32Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in range(0, a.size(), 3):
		out.append(Vector3(a[i], a[i + 1], a[i + 2]))
	return out


static func _two(a: PackedFloat32Array) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in range(0, a.size(), 2):
		out.append(Vector2(a[i], a[i + 1]))
	return out


static func _surface(v: PackedVector3Array, n: PackedVector3Array, uv: PackedVector2Array, c: PackedColorArray, ix: PackedInt32Array) -> Array:
	var a := []
	a.resize(Mesh.ARRAY_MAX)
	a[Mesh.ARRAY_VERTEX] = v
	a[Mesh.ARRAY_NORMAL] = n
	a[Mesh.ARRAY_TEX_UV] = uv
	a[Mesh.ARRAY_COLOR] = c
	a[Mesh.ARRAY_INDEX] = ix
	return a
