class_name Settlements
extends Node3D
## What is built on the map besides its towns (those are streamed, GermanyTowns): the airfields, the highway
## strip, Point Alpha and the border's towers (GermanyScenery, with the helpers here), the enemy's hilltop
## positions and the landing zone markers.
##
## Every solid thing is also an axis-aligned box in `obstacles`, which the infantry
## AI uses for line of sight, cover and walking round things, and the door-gun rounds stop on.
## `roof_height()` lets the helicopter land on flat roofs instead of sinking through them.

const WOOD := Color(0.4, 0.3, 0.2)

var terrain: Terrain
var obstacles: Array[AABB] = []
var _roofs := {}                     # Vector2i (32 m cell) -> Array of AABB
## What heavy weapons can knock down (and what rockets burst on).
var destructibles: Destructibles
## Landing zone smoke is drawn this far out. Beyond it the particles are switched off: a particle
## system goes on simulating every frame even where its visibility range hides it.
const SMOKE_RANGE := 2500.0
var _smokes: Array[CPUParticles3D] = []
var _smoke_t := 0.0
var _rng := RandomNumberGenerator.new()
var _place := -1                     # the Destructibles place the batch being built goes to


func build(t: Terrain) -> void:
	terrain = t
	_rng.seed = 1988                 # every phone in a co-op game builds the same
	destructibles = Destructibles.new()
	destructibles.name = "Destructibles"
	destructibles.settlements = self
	destructibles.obstacle_list = obstacles
	add_child(destructibles)
	_place = destructibles.begin_place()
	GermanyScenery.new(self).build()
	for site in MapLayout.SITES:
		if site["kind"] == "outpost":
			_build_outpost(site["center"])
	for lz in MapLayout.LANDING_ZONES:
		_build_lz(lz)
	destructibles.register_rest(obstacles)      # never fall, stop rockets


## A roof that fell in (Destructibles): nothing to land on there any more.
func remove_roof(box: AABB) -> void:
	for cz in range(int(floor(box.position.z / 32.0)), int(floor(box.end.z / 32.0)) + 1):
		for cx in range(int(floor(box.position.x / 32.0)), int(floor(box.end.x / 32.0)) + 1):
			var key := Vector2i(cx, cz)
			if _roofs.has(key):
				(_roofs[key] as Array).erase(box)


func add_roof(box: AABB) -> void:
	_add_roof(box)


## Highest flat roof under (x, z), or -INF.
func roof_height(x: float, z: float) -> float:
	var key := Vector2i(int(floor(x / 32.0)), int(floor(z / 32.0)))
	if not _roofs.has(key):
		return -INF
	var best := -INF
	for box: AABB in _roofs[key]:
		if x >= box.position.x and x <= box.end.x and z >= box.position.z and z <= box.end.z:
			best = maxf(best, box.end.y)
	return best


## Flat roofs (their boxes) with any part within `r` metres of (x, z) on the ground plan:
## where enemy snipers climb up to watch the sky.
func roofs_near(c: Vector3, r: float) -> Array:
	var out: Array = []
	var seen := {}
	for cz in range(int(floor((c.z - r) / 32.0)), int(floor((c.z + r) / 32.0)) + 1):
		for cx in range(int(floor((c.x - r) / 32.0)), int(floor((c.x + r) / 32.0)) + 1):
			for box: AABB in _roofs.get(Vector2i(cx, cz), []):
				if seen.has(box):
					continue
				seen[box] = true
				var nx := clampf(c.x, box.position.x, box.end.x)
				var nz := clampf(c.z, box.position.z, box.end.z)
				if Vector2(nx - c.x, nz - c.z).length() <= r:
					out.append(box)
	return out


# --- helpers ------------------------------------------------------------------------------
func _ground(x: float, z: float, sx: float, sz: float) -> float:
	var h := terrain.height(x, z)
	for c in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		h = minf(h, terrain.height(x + c.x * sx * 0.5, z + c.y * sz * 0.5))
	return h


## A solid box standing on the ground at (x, z): drawn, an obstacle, and a roof if asked.
func _solid(b: MeshBatch, x: float, z: float, size: Vector3, col: Color, roof := false, top_col := Color(0, 0, 0, 0)) -> AABB:
	var g := _ground(x, z, size.x, size.z) - 0.4
	var top := terrain.height(x, z) + size.y
	var s := Vector3(size.x, top - g, size.z)
	b.box(Vector3(x, g, z), s, col, top_col)
	var box := AABB(Vector3(x - size.x * 0.5, g, z - size.z * 0.5), s)
	obstacles.append(box)
	if roof:
		_add_roof(box)
	return box


func _add_roof(box: AABB) -> void:
	for cz in range(int(floor(box.position.z / 32.0)), int(floor(box.end.z / 32.0)) + 1):
		for cx in range(int(floor(box.position.x / 32.0)), int(floor(box.end.x / 32.0)) + 1):
			var key := Vector2i(cx, cz)
			if not _roofs.has(key):
				_roofs[key] = []
			_roofs[key].append(box)


func _finish(b: MeshBatch, node_name: String) -> void:
	var mi := MeshInstance3D.new()
	mi.name = node_name
	mi.mesh = b.commit(MeshBatch.vertex_color_material())
	mi.visibility_range_end = 4500.0       # far ones are not drawn
	mi.visibility_range_end_margin = 200.0
	add_child(mi)
	destructibles.finish_place(_place, mi, b)
	_place = destructibles.begin_place()


func _tent(b: MeshBatch, at: Vector2) -> void:
	var g := terrain.height(at.x, at.y)
	b.box(Vector3(at.x, g - 0.2, at.y), Vector3(12.0, 1.6, 6.0), Color(0.45, 0.44, 0.33))
	b.prism(Vector3(at.x, g + 1.4, at.y), Vector3(12.2, 1.8, 6.3), Color(0.47, 0.46, 0.35), Color(0.42, 0.41, 0.31))
	obstacles.append(AABB(Vector3(at.x - 6.0, g - 0.2, at.y - 3.0), Vector3(12.0, 3.4, 6.0)))


## A plain box that can be knocked down (`kind`: Destructibles.KINDS).
func _breakable(b: MeshBatch, kind: String, at: Vector2, size: Vector3, col: Color, top_col := Color(0, 0, 0, 0)) -> AABB:
	var v0 := b.verts.size()
	var box := _solid(b, at.x, at.y, size, col, false, top_col)
	destructibles.register(kind, _place, v0, b.verts.size(), box, col, box.end.y - size.y)
	return box


# --- enemy hilltop outpost and landing zones ----------------------------------------------
func _build_outpost(c: Vector2) -> void:
	var b := MeshBatch.new()
	var sand := Color(0.55, 0.48, 0.34)
	# a ring of sandbag walls with gaps, a bunker and a lookout
	for i in 8:
		var a := TAU * i / 8.0
		var p: Vector2 = c + Vector2(cos(a), sin(a)) * 16.0
		var along := absf(cos(a)) < 0.5
		var size := Vector3(6.0, 1.1, 0.9) if along else Vector3(0.9, 1.1, 6.0)
		_breakable(b, "sandbag", p, size, sand.darkened(_rng.randf_range(0.0, 0.1)))
	var v0 := b.verts.size()
	var bunker := _solid(b, c.x - 4.0, c.y + 3.0, Vector3(6.0, 2.2, 5.0), Color(0.45, 0.42, 0.36), true)
	b.box(Vector3(c.x - 4.0, bunker.end.y, c.y + 3.0), Vector3(6.6, 0.6, 5.6), sand)
	destructibles.register("bunker", _place, v0, b.verts.size(), bunker, Color(0.45, 0.42, 0.36), bunker.end.y - 2.2, [bunker])
	_breakable(b, "crate", Vector2(c.x + 6.0, c.y - 5.0), Vector3(1.4, 1.2, 1.4), WOOD)
	_breakable(b, "crate", Vector2(c.x + 3.0, c.y + 7.0), Vector3(2.4, 1.2, 1.2), WOOD)
	_finish(b, "Outpost")


func _build_lz(lz: Dictionary) -> void:
	var b := MeshBatch.new()
	b.snow = false                           # the panels stay orange
	var c: Vector2 = lz["center"]
	var orange := Color(1.0, 0.45, 0.1)
	for k in [Vector2(-14, -14), Vector2(14, -14), Vector2(14, 14), Vector2(-14, 14)]:
		var p: Vector2 = c + k
		var g := terrain.height(p.x, p.y)
		b.box(Vector3(p.x, g + 0.02, p.y), Vector3(2.0, 0.05, 1.0), orange)
	var mi := MeshInstance3D.new()
	mi.name = lz["name"]
	var mat := MeshBatch.vertex_color_material()
	mat.emission_enabled = true
	mat.emission = orange
	mat.emission_energy_multiplier = 0.6
	mi.mesh = b.commit(mat)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)
	# green smoke to find it from the air, and its name when it is far off
	var g := terrain.height(c.x, c.y)
	var smoke := CPUParticles3D.new()
	smoke.amount = 28
	smoke.lifetime = 7.0
	smoke.direction = Vector3(0.3, 1, 0)
	smoke.spread = 12.0
	smoke.initial_velocity_min = 2.0
	smoke.initial_velocity_max = 3.5
	smoke.gravity = Vector3(0.6, 0.25, 0.2)
	smoke.damping_min = 0.3
	smoke.damping_max = 0.6
	smoke.scale_amount_min = 2.5
	smoke.scale_amount_max = 5.0
	var curve := Curve.new()
	curve.add_point(Vector2(0, 0.3))
	curve.add_point(Vector2(1, 1.6))
	smoke.scale_amount_curve = curve
	var grad := Gradient.new()
	grad.set_color(0, Color(0.45, 0.85, 0.45, 0.65))
	grad.set_color(1, Color(0.6, 0.75, 0.6, 0.0))
	smoke.color_ramp = grad
	var qm := QuadMesh.new()
	qm.size = Vector2(1, 1)
	var sm := StandardMaterial3D.new()
	sm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	sm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	sm.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	sm.billboard_keep_scale = true             # or puffs still waiting to rise show as a black ball
	sm.vertex_color_use_as_albedo = true
	sm.albedo_texture = DamageFx._soft_dot()
	qm.material = sm
	smoke.mesh = qm
	smoke.position = Vector3(c.x + 14.0, g + 0.5, c.y + 14.0)
	smoke.visibility_range_end = SMOKE_RANGE
	add_child(smoke)
	_smokes.append(smoke)
	var label := Label3D.new()
	label.text = lz["name"]
	label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	label.fixed_size = true
	label.pixel_size = 0.0009
	label.font_size = 26
	label.outline_size = 8
	label.modulate = Color(0.75, 1.0, 0.75)
	label.no_depth_test = true
	label.position = Vector3(c.x, g + 25.0, c.y)
	label.visibility_range_begin = 250.0
	label.visibility_range_end = 4000.0
	label.layers = SightDisplay.MAP_LABEL_LAYER     # not on the gunner's sight screen
	add_child(label)


func _process(dt: float) -> void:
	_smoke_t -= dt
	if _smoke_t > 0.0:
		return
	_smoke_t = 0.5
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return
	for s in _smokes:
		s.visible = cam.global_position.distance_to(s.global_position) < SMOKE_RANGE
