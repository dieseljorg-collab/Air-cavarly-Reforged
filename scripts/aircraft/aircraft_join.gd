class_name AircraftJoin
extends Node
## Draws an aircraft in far fewer pieces. A model is 45-200 meshes with up to 350 surfaces, and
## every surface is a draw call, which is work for the phone's processor as well as its graphics
## chip: the Venom alone was half of all the draw calls in a battle.
##
## Everything that moves together (the airframe, one door, the swashplate...) is copied into one
## mesh under the part that moves it (its "mover"):
##   * all the plain coloured surfaces become ONE surface: the colour goes into the vertices,
##     roughness and metalness into the UVs, which look themselves up in a small ramp texture;
##   * textured, glass and lit surfaces are joined per material;
##   * everything that casts a shadow becomes one mesh that only the sun sees.
## The original nodes stay where they are, visible as far as the game knows (hit marks, tail break,
## animation and doors all still use them), but on no render layer, so they are not drawn.
##
## What moves is taken from the animations and `extra_movers`. As a safety net every joined part
## is checked in turn; one that moved or was hidden on its own after all is learnt as a mover for
## that model and the aircraft is joined again.
##
## The meshes are read back a few at a time and put together on a worker thread, and shared by
## every aircraft of the same type.

const READS_PER_FRAME := 6           # mesh surfaces read back per frame (each stalls the GPU a little)
const CHECKS_PER_FRAME := 3
const WAIT := 0.6                    # seconds after the model is built (the cockpit pages, crew... are fitted)
const RANGE := 500.0                 # an aircraft further off than this is left as it is (it draws little)
## [largest size up to (m), band]: small parts are not drawn far away, as in AircraftLod.
const SMALL := 0.6
const MEDIUM := 1.5

## How soon the shadow's shape is simplified (1 = like the aircraft itself): it falls on the ground
## in a coarse shadow map, where the detail is lost anyway.
static var SHADOW_DETAIL := 0.2

static var enabled := true
static var _surfaces := {}           # "mesh id/surface" -> arrays read back
static var _simpler := {}            # the same -> [[edge length, indices], ...], finest first
static var _built := {}              # signature -> [[ArrayMesh, materials], ...]
static var _learned := {}            # model path -> {node name: true}
static var _plain := {}              # cull mode -> the one material of every plain surface
static var _ramp: ImageTexture

var model: Node3D
var key := ""
var extra_movers: Array = []         # Node3D (nulls are skipped)
var leave: Array = []                # never joined, nor anything under them

var _state := 0                      # 0 waiting, 1 reading, 2 on the worker, 3 joined, 4 left alone
var _t := 0.0
var _groups: Array = []              # {mover, small, shadow, items: [[mesh, surface, xf, material]]}
var _todo: Array = []                # surfaces still to read back
var _task := -1
var _result: Array = []
var _sig := ""
var _joined: Array = []              # [MeshInstance3D, mover, transform in the mover, layers, cast_shadow]
var _proxies: Array[MeshInstance3D] = []
var _next := 0
var _movers := {}


## Starts joining `m` in a moment. `path` names the type (its aircraft share the result).
static func attach(m: Node3D, path: String, movers: Array, leave: Array = []) -> AircraftJoin:
	var j := AircraftJoin.new()
	j.name = "AircraftJoin"
	j.model = m
	j.key = path
	j.extra_movers = movers
	j.leave = leave
	m.add_child(j)
	return j


static func of(m: Node) -> AircraftJoin:
	return m.get_node_or_null("AircraftJoin") as AircraftJoin if m else null


func joined() -> bool:
	return _state == 3


## Back to the separate parts (the tail is about to come off). `for_good`: until again().
func undo(for_good := true) -> void:
	_finish_task()
	for r: Array in _joined:
		var mi: MeshInstance3D = r[0] if is_instance_valid(r[0]) else null
		if mi:
			mi.layers = r[3]
			mi.cast_shadow = r[4]
	_joined.clear()
	for p in _proxies:
		if is_instance_valid(p):
			p.free()
	_proxies.clear()
	_state = 4 if for_good else 0
	_t = 0.0


func again() -> void:
	if _state == 4:
		_state = 0
		_t = 0.0


func _exit_tree() -> void:
	_finish_task()


func _finish_task() -> void:
	if _task != -1:
		WorkerThreadPool.wait_for_task_completion(_task)
		_task = -1


func _process(dt: float) -> void:
	match _state:
		0:
			_t += dt
			if enabled and _t > WAIT and model.is_visible_in_tree() and _near():
				_plan()
		1:
			_read()
		2:
			if WorkerThreadPool.is_task_completed(_task):
				_finish_task()
				var made := []
				for g: Array in _result:
					made.append((g[0] as ImporterMesh).get_mesh())
				_built[_sig] = made
				_result = []
				_install()
		3:
			_check()


func _near() -> bool:
	var cam := get_viewport().get_camera_3d()
	return cam != null and cam.global_position.distance_squared_to(model.global_position) < RANGE * RANGE


# --- what goes together -------------------------------------------------------------------
func _plan() -> void:
	_movers.clear()
	for n in extra_movers:
		if n is Node3D and is_instance_valid(n):
			_movers[n] = true
	for nm: String in _learned.get(key, {}):
		for n in model.find_children(nm, "Node3D", true, false):
			_movers[n] = true
	_groups.clear()
	_joined.clear()
	var by_key := {}
	var sig := PackedStringArray([key, "s" if GraphicsQuality.preset()["shadows"] else "n"])
	_walk(model, model, by_key, sig)
	_groups.assign(by_key.values())
	_sig = "|".join(sig).md5_text()
	if _joined.is_empty():
		_state = 4
		return
	if _built.has(_sig):
		_install()
		return
	_todo.clear()
	for g: Dictionary in _groups:
		for it: Array in g["items"]:
			if not _surfaces.has(_sk(it[0], it[1])) or not _simpler.has(_sk(it[0], it[1])):
				_todo.append([it[0], it[1]])
	_state = 1


static func _sk(mesh: Mesh, s: int) -> String:
	return "%d/%d" % [mesh.get_instance_id(), s]


## The arrays of a mesh surface, read back from the graphics chip once a game (each time stalls it).
static func arrays_of(mesh: Mesh, s: int) -> Array:
	var k := _sk(mesh, s)
	if not _surfaces.has(k):
		_surfaces[k] = mesh.surface_get_arrays(s)
	return _surfaces[k]


static func has_arrays(mesh: Mesh, s: int) -> bool:
	return _surfaces.has(_sk(mesh, s))


## A mesh made while playing (a crushed fuselage): its arrays are known already.
static func know(mesh: Mesh, arrays: Array) -> void:
	for s in arrays.size():
		_surfaces[_sk(mesh, s)] = arrays[s]
		_simpler[_sk(mesh, s)] = []


## Such a mesh is no longer needed. (What was joined with it goes in drop_joined().)
static func forget(mesh: Mesh) -> void:
	for s in mesh.get_surface_count():
		_surfaces.erase(_sk(mesh, s))
		_simpler.erase(_sk(mesh, s))


## Forgets the joined meshes shown now: they were made for this one wreck.
func drop_joined() -> void:
	_built.erase(_sig)


## Joins again in the next frame (the parts have changed).
func renew() -> void:
	undo(false)
	_t = WAIT


func _walk(n: Node, mover: Node3D, by_key: Dictionary, sig: PackedStringArray) -> void:
	if n is Skeleton3D or n is DamageFx or n is DamageMarks \
			or n.has_meta("damage_mark") or n.has_meta("details") or leave.has(n):
		return
	if n != model and _movers.has(n):
		mover = n as Node3D
	var mi := n as MeshInstance3D
	if mi and mi.mesh is ArrayMesh and mi.skin == null and mi.layers == 1 and mi.material_override == null \
			and mi.material_overlay == null and mi.transparency == 0.0 and _shown(mi, mover):
		_take(mi, mover, by_key, sig)
	for c in n.get_children():
		_walk(c, mover, by_key, sig)


## Visible as far as everything below its mover goes (the mover itself may be hidden just now:
## what hangs under it is hidden with it).
static func _shown(n: Node3D, mover: Node3D) -> bool:
	var p: Node = n
	while p != null and p != mover:
		if p is Node3D and not (p as Node3D).visible:
			return false
		p = p.get_parent()
	return true


func _take(mi: MeshInstance3D, mover: Node3D, by_key: Dictionary, sig: PackedStringArray) -> void:
	var mesh := mi.mesh as ArrayMesh
	if mesh.get_blend_shape_count() > 0:
		return
	for s in mesh.get_surface_count():
		var m := mi.get_active_material(s)
		if mesh.surface_get_primitive_type(s) != Mesh.PRIMITIVE_TRIANGLES or m == null or m.next_pass != null:
			return
	var xf := _under(mi, mover)
	var size := (_under(mi, model) * mi.get_aabb()).get_longest_axis_size()
	var band := "a" if size <= SMALL else ("b" if size <= MEDIUM else "c")
	var mp := str(model.get_path_to(mover)) if mover != model else "."
	sig.append("%s>%s %s %s" % [mi.name, mp, mesh.get_instance_id(), band])
	var casts := mi.cast_shadow != GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for s in mesh.get_surface_count():
		var m := mi.get_active_material(s)
		var plain := is_plain(m)
		var how := "plain%d" % (m as BaseMaterial3D).cull_mode if plain else "m%d" % m.get_instance_id()
		sig.append(how if plain else m.resource_name)
		_add("%s/%s/%s" % [mp, band, how], mover, band, false, plain, m, [mesh, s, xf, m], by_key)
		if casts and not is_clear(m):
			sig.append("+")
			_add("%s/shadow" % mp, mover, "c", true, false, null, [mesh, s, xf, m], by_key)
	_joined.append([mi, mover, xf, mi.layers, mi.cast_shadow])


func _add(k: String, mover: Node3D, band: String, shadow: bool, plain: bool, mat: Material, item: Array, by_key: Dictionary) -> void:
	if not by_key.has(k):
		by_key[k] = {"mover": mover, "band": band, "shadow": shadow, "plain": plain, "mat": mat, "items": []}
	(by_key[k]["items"] as Array).append(item)


static func _under(n: Node3D, top: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var p: Node = n
	while p != null and p != top:
		if p is Node3D:
			xf = (p as Node3D).transform * xf
		p = p.get_parent()
	return xf


static func is_clear(m: Material) -> bool:
	return CanopyGlass.is_ours(m) \
			or m is BaseMaterial3D and (m as BaseMaterial3D).transparency != BaseMaterial3D.TRANSPARENCY_DISABLED


## Nothing but a colour, a roughness and a metalness.
static func is_plain(mat: Material) -> bool:
	var m := mat as StandardMaterial3D
	if m == null or is_clear(m) or m.shading_mode != BaseMaterial3D.SHADING_MODE_PER_PIXEL:
		return false
	if m.emission_enabled or m.normal_enabled or m.rim_enabled or m.clearcoat_enabled or m.heightmap_enabled \
			or m.vertex_color_use_as_albedo or m.no_depth_test or m.grow or m.render_priority != 0:
		return false
	if m.albedo_texture or m.metallic_texture or m.roughness_texture or m.ao_enabled or m.detail_enabled:
		return false
	return absf(m.metallic_specular - 0.5) < 0.01


# --- reading and building -------------------------------------------------------------------
func _read() -> void:
	for i in READS_PER_FRAME:
		if _todo.is_empty():
			break
		var r: Array = _todo.pop_back()
		var k := _sk(r[0], r[1])
		if not _surfaces.has(k):
			_surfaces[k] = (r[0] as Mesh).surface_get_arrays(r[1])
		if not _simpler.has(k):
			_simpler[k] = simpler_versions(r[0], r[1])
	if not _todo.is_empty():
		return
	_stored.clear()
	var jobs := []
	for g: Dictionary in _groups:
		var parts := []
		for it: Array in g["items"]:
			var m := it[3] as BaseMaterial3D
			parts.append([_surfaces[_sk(it[0], it[1])], it[2],
				m.albedo_color if m else Color.WHITE, Vector2(m.roughness, m.metallic) if m else Vector2.ONE,
				_simpler[_sk(it[0], it[1])]])
		jobs.append({"parts": parts, "plain": g["plain"], "shadow": g["shadow"]})
	_state = 2
	_task = WorkerThreadPool.add_task(func() -> void: _result = _build_all(jobs))


static func _build_all(jobs: Array) -> Array:
	var out := []
	for j: Dictionary in jobs:
		var arr := join_arrays(j["parts"], j["plain"], j["shadow"])
		var im := ImporterMesh.new()
		im.add_surface(Mesh.PRIMITIVE_TRIANGLES, arr, [], join_lods(j["parts"], (arr[Mesh.ARRAY_INDEX] as PackedInt32Array).size()))
		out.append([im])
	return out


## Edge lengths (m) of the joined mesh's simpler versions, for further and further away.
const LOD_STEPS := [0.004, 0.008, 0.016, 0.03, 0.06, 0.12, 0.25]

## The simpler versions the importer made of each part, put together the way the parts are: at every
## step each part gives the simplest version that is still that fine. (Simplifying the joined mesh
## afresh hardly works: its many small loose parts keep it from getting simpler.)
static func join_lods(parts: Array, full: int) -> Dictionary:
	var out := {}
	var last := full
	for step: float in LOD_STEPS:
		var idx := PackedInt32Array()
		var first := 0
		for p: Array in parts:
			var a: Array = p[0]
			var n := (a[Mesh.ARRAY_VERTEX] as PackedVector3Array).size()
			var xf: Transform3D = p[1]
			var size := xf.basis.get_scale().abs().x
			var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(n))
			var pick: Array = []
			for l: Array in p[4]:
				if float(l[0]) * size <= step:
					pick = l
			if not pick.is_empty():
				ix = _indices(pick[1], pick[2])
			_append(idx, ix, first, xf.basis.determinant() < 0.0)
			first += n
		if idx.size() < last * 0.9 and idx.size() > 0:
			out[step] = idx
			last = idx.size()
	return out


static func _indices(raw: PackedByteArray, small: bool) -> PackedInt32Array:
	if not small:
		return raw.to_int32_array()
	var ix := PackedInt32Array()
	ix.resize(raw.size() / 2)
	for i in ix.size():
		ix[i] = raw.decode_u16(i * 2)
	return ix


static func _append(idx: PackedInt32Array, ix: PackedInt32Array, first: int, flip: bool) -> void:
	var at := idx.size()
	idx.resize(at + ix.size())
	var b := 2 if flip else 1
	var c := 1 if flip else 2
	for i in range(0, ix.size(), 3):
		idx[at + i] = ix[i] + first
		idx[at + i + 1] = ix[i + b] + first
		idx[at + i + 2] = ix[i + c] + first


static var _stored := {}             # Mesh id -> its surfaces as stored (only while reading)

## The level-of-detail index lists of a surface: [[edge length, raw indices, 16 bit?], ...], finest
## first; unpacked by _indices() on the worker thread.
## (Taken from the mesh's stored form: RenderingServer.mesh_get_surface returns broken ones in 4.5.)
static func simpler_versions(mesh: Mesh, s: int) -> Array:
	var id := mesh.get_instance_id()
	if not _stored.has(id):
		var got: Variant = mesh.get("_surfaces")
		_stored[id] = got if got is Array else []
	if s >= (_stored[id] as Array).size():
		return []
	var d: Dictionary = _stored[id][s]
	var small := int(d.get("vertex_count", 0)) <= 65535
	var lods: Array = d.get("lods", [])
	var out := []
	for k in range(0, lods.size() - 1, 2):
		out.append([float(lods[k]), lods[k + 1], small])
	out.sort_custom(func(x: Array, y: Array) -> bool: return x[0] < y[0])
	return out


## One surface out of many: `parts` = [[arrays, transform, colour, (roughness, metallic)], ...].
static func join_arrays(parts: Array, plain: bool, shadow: bool) -> Array:
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var tans := PackedFloat32Array()
	var uvs := PackedVector2Array()
	var cols := PackedColorArray()
	var idx := PackedInt32Array()
	var with_tangents := not plain and not shadow
	var with_shade := with_tangents          # the shade the jets' builder baked into their corners
	for p: Array in parts:
		if p[0][Mesh.ARRAY_TANGENT] == null:
			with_tangents = false
		if p[0][Mesh.ARRAY_COLOR] == null:
			with_shade = false
	for p: Array in parts:
		var a: Array = p[0]
		var xf: Transform3D = p[1]
		var first := verts.size()
		var v: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
		verts.append_array(xf * v)
		var flip := xf.basis.determinant() < 0.0
		var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX] if a[Mesh.ARRAY_INDEX] != null else PackedInt32Array(range(v.size()))
		_append(idx, ix, first, flip)
		if shadow:
			continue
		var nb := xf.basis.inverse().transposed()
		var n: PackedVector3Array = a[Mesh.ARRAY_NORMAL] if a[Mesh.ARRAY_NORMAL] != null else PackedVector3Array()
		n.resize(v.size())
		for i in n.size():
			n[i] = (nb * n[i]).normalized()
		norms.append_array(n)
		if plain:
			var c := PackedColorArray()
			c.resize(v.size())
			c.fill(Color(p[2], 1.0))
			cols.append_array(c)
			var u := PackedVector2Array()
			u.resize(v.size())
			u.fill(ramp_uv(p[3]))
			uvs.append_array(u)
		else:
			var u: PackedVector2Array = a[Mesh.ARRAY_TEX_UV] if a[Mesh.ARRAY_TEX_UV] != null else PackedVector2Array()
			u.resize(v.size())
			uvs.append_array(u)
			if with_shade:
				cols.append_array(a[Mesh.ARRAY_COLOR])
			if with_tangents:
				var t: PackedFloat32Array = a[Mesh.ARRAY_TANGENT]
				for i in range(0, t.size(), 4):
					var d := (xf.basis * Vector3(t[i], t[i + 1], t[i + 2])).normalized()
					t[i] = d.x
					t[i + 1] = d.y
					t[i + 2] = d.z
					if flip:
						t[i + 3] = -t[i + 3]
				tans.append_array(t)
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_INDEX] = idx
	if not shadow:
		arr[Mesh.ARRAY_NORMAL] = norms
		arr[Mesh.ARRAY_TEX_UV] = uvs
		if plain or with_shade:
			arr[Mesh.ARRAY_COLOR] = cols
		if with_tangents:
			arr[Mesh.ARRAY_TANGENT] = tans
	return arr


const RAMP := 32

## Where (roughness, metallic) sits in the ramp texture.
static func ramp_uv(rm: Vector2) -> Vector2:
	return (rm.clamp(Vector2.ZERO, Vector2.ONE) * (RAMP - 1) + Vector2(0.5, 0.5)) / RAMP


## The material of all plain surfaces: red = roughness across, green = metalness down.
static func plain_material(cull: int) -> StandardMaterial3D:
	if _plain.has(cull):
		return _plain[cull]
	if _ramp == null:
		var img := Image.create_empty(RAMP, RAMP, false, Image.FORMAT_RGB8)
		for y in RAMP:
			for x in RAMP:
				img.set_pixel(x, y, Color(float(x) / (RAMP - 1), float(y) / (RAMP - 1), 0.0))
		_ramp = ImageTexture.create_from_image(img)
	var m := StandardMaterial3D.new()
	m.resource_name = "JoinedPlain"
	m.vertex_color_use_as_albedo = true
	m.vertex_color_is_srgb = true
	m.roughness = 1.0
	m.roughness_texture = _ramp
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	m.metallic = 1.0
	m.metallic_texture = _ramp
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	m.cull_mode = cull as BaseMaterial3D.CullMode
	_plain[cull] = m
	return m


# --- showing it -----------------------------------------------------------------------------
func _install() -> void:
	var made: Array = _built[_sig]
	var scale := GraphicsQuality.detail_range()
	for i in _groups.size():
		var g: Dictionary = _groups[i]
		if not is_instance_valid(g["mover"]):
			continue
		var p := MeshInstance3D.new()
		p.name = "JoinedParts"
		p.set_meta("joined", true)
		p.mesh = made[i]
		if g["shadow"]:
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_SHADOWS_ONLY
			p.lod_bias = SHADOW_DETAIL
		else:
			p.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			var m0: BaseMaterial3D = (g["items"][0] as Array)[3] as BaseMaterial3D
			p.set_surface_override_material(0, plain_material(m0.cull_mode) if g["plain"] else g["mat"])
			if g["band"] != "c":
				p.visibility_range_end = (140.0 if g["band"] == "a" else 380.0) * scale
				p.visibility_range_end_margin = 10.0
		(g["mover"] as Node3D).add_child(p)
		_proxies.append(p)
	for r: Array in _joined:
		if is_instance_valid(r[0]):
			var mi := r[0] as MeshInstance3D
			mi.layers = 0
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_groups.clear()
	_next = 0
	_state = 3


## A few joined parts a frame: is each still where it was joined, and not hidden on its own?
func _check() -> void:
	for i in mini(CHECKS_PER_FRAME, _joined.size()):
		_next = (_next + 1) % _joined.size()
		var r: Array = _joined[_next]
		if not is_instance_valid(r[0]) or not is_instance_valid(r[1]):
			undo(false)
			return
		var mi: MeshInstance3D = r[0]
		var mover: Node3D = r[1]
		if _shown(mi, mover) and _under(mi, mover).is_equal_approx(r[2]):
			continue
		_learn(mi)
		undo(false)
		_t = WAIT
		return


## The part itself is remembered as moving on its own (its parents may be fine).
func _learn(mi: MeshInstance3D) -> void:
	if not _learned.has(key):
		_learned[key] = {}
	_learned[key][String(mi.name)] = true


# --- crew -----------------------------------------------------------------------------------
static var _crew := {}               # Mesh -> the same mesh with its plain surfaces in one

## A skinned figure's mesh with its plain surfaces in one.
## The bones and weights are kept, so it moves as before.
static func one_piece(mesh: ArrayMesh) -> ArrayMesh:
	if _crew.has(mesh):
		return _crew[mesh]
	var plain := []
	var out := ArrayMesh.new()
	for s in mesh.get_surface_count():
		if is_plain(mesh.surface_get_material(s)) and (mesh.surface_get_material(s) as BaseMaterial3D).cull_mode == BaseMaterial3D.CULL_BACK:
			plain.append(s)
	if plain.size() < 2 or mesh.get_blend_shape_count() > 0:
		_crew[mesh] = mesh
		return mesh
	var parts := []
	var bones := PackedInt32Array()
	var weights := PackedFloat32Array()
	var eight := 0
	for s: int in plain:
		var a := mesh.surface_get_arrays(s)
		var m := mesh.surface_get_material(s) as BaseMaterial3D
		parts.append([a, Transform3D.IDENTITY, m.albedo_color, Vector2(m.roughness, m.metallic)])
		bones.append_array(a[Mesh.ARRAY_BONES])
		weights.append_array(a[Mesh.ARRAY_WEIGHTS])
		if mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS:
			eight += 1
	if eight != 0 and eight != plain.size():
		_crew[mesh] = mesh
		return mesh
	var arr := join_arrays(parts, true, false)
	arr[Mesh.ARRAY_BONES] = bones
	arr[Mesh.ARRAY_WEIGHTS] = weights
	var flags := Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS if eight > 0 else 0
	out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
	out.surface_set_material(0, plain_material(BaseMaterial3D.CULL_BACK))
	for s in mesh.get_surface_count():
		if not plain.has(s):
			out.add_surface_from_arrays(mesh.surface_get_primitive_type(s), mesh.surface_get_arrays(s), [], {},
				mesh.surface_get_format(s) & Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS)
			out.surface_set_material(out.get_surface_count() - 1, mesh.surface_get_material(s))
	_crew[mesh] = out
	return out
