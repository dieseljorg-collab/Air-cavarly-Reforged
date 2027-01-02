class_name Flares
extends Node3D
## The aircraft's flare dispensers: a FLARE press throws a salvo (one flare out of each side),
## bright burning pellets that fall away behind and below. While a salvo burns it may draw off a
## homing missile coming at the aircraft, if that turns hard as well (Manpads.decoy_chance). AUTO (aircraft with a
## missile warner, AircraftDef.missile_warner) throws salvos by itself when a launch is detected.
##
## Lives in world space (top_level), so the flares fall on where they were thrown.

signal dispensed(at: Vector3)

const SALVO := 2                 # flares per press, one each side
const BURN := 3.5                # s a flare burns
const DECOY_WINDOW := 2.5        # s a salvo can still pull a missile off
const COOLDOWN := 0.45
const EJECT := 25.0              # m/s sideways out of the dispenser
const DRAG := 1.6                # 1/s: they slow quickly in the air
const AUTO_RANGE := 550.0        # m: AUTO starts throwing when the warner has a missile this close
const AUTO_GAP := 0.8            # s between AUTO salvos while it keeps coming

var heli: Node3D
var capacity := 0
var left := 0
var auto := true
var _cd := 0.0
## Distance to the nearest missile homing on us (the helicopter sets it), INF = none.
var threat_m := INF
var _auto_armed := false
var _auto_t := 0.0
var _salvos: Array[Dictionary] = []    # {id, age, flares: [{pos, vel, node}]}
var _next_id := 1
var _mesh: SphereMesh
var _mat: StandardMaterial3D
## White smoke each burning flare leaves behind it.
var _smoke: MultiMeshInstance3D
var _puffs: Array[Dictionary] = []     # {pos, age}
var _puff_t := 0.0
const PUFF_EVERY := 0.05
const PUFF_LIFE := 2.5
const MAX_PUFFS := 240


func _ready() -> void:
	top_level = true
	_mesh = SphereMesh.new()
	_mesh.radius = 0.5
	_mesh.height = 1.0
	_mesh.radial_segments = 8
	_mesh.rings = 4
	_mat = StandardMaterial3D.new()
	_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_mat.albedo_color = Color(1.0, 0.95, 0.8)
	_mat.emission_enabled = true
	_mat.emission = Color(1.0, 0.85, 0.55)
	_mat.emission_energy_multiplier = 16.0
	var quad := SphereMesh.new()        # a round puff (a flat quad shows square corners)
	quad.radius = 0.5
	quad.height = 1.0
	quad.radial_segments = 8
	quad.rings = 4
	var smoke := StandardMaterial3D.new()
	smoke.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	smoke.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	smoke.vertex_color_use_as_albedo = true
	quad.material = smoke
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = quad
	mm.instance_count = MAX_PUFFS
	mm.visible_instance_count = 0
	_smoke = MultiMeshInstance3D.new()
	_smoke.multimesh = mm
	_smoke.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_smoke)


func setup(h: Node3D, d: AircraftDef) -> void:
	heli = h
	capacity = d.flares
	left = capacity
	auto = d.missile_warner


func fitted() -> bool:
	return capacity > 0


func rearm() -> void:
	left = capacity


## Throw one salvo. Returns why not ("" = thrown).
func fire() -> String:
	if capacity <= 0:
		return "NO FLARE DISPENSERS"
	if left <= 0:
		return "FLARES EMPTY"
	if _cd > 0.0:
		return "BUSY"
	_cd = COOLDOWN
	var n := mini(SALVO, left)
	left -= n
	var b := heli.global_transform.basis
	var vel: Vector3 = heli.get("fm").vel if heli.get("fm") else Vector3.ZERO
	var at := heli.global_position + b * Vector3(0, 0.6, 1.5)
	var salvo := {"id": _next_id, "age": 0.0, "flares": []}
	_next_id += 1
	for k in n:
		var side := -1.0 if k % 2 == 0 else 1.0
		var out := b * Vector3(side, -0.6, 0.4).normalized() * EJECT
		var node: MeshInstance3D = null
		if is_inside_tree():
			node = MeshInstance3D.new()
			node.mesh = _mesh
			node.material_override = _mat
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			add_child(node)
			node.global_position = at
		(salvo["flares"] as Array).append({"pos": at, "vel": vel + out, "node": node})
	_salvos.append(salvo)
	dispensed.emit(at)
	return ""


## A bundle of chaff: glittering strips that hang behind the aircraft for a moment.
func chaff_puff() -> void:
	if not is_inside_tree() or heli == null:
		return
	var at := heli.global_position + heli.global_transform.basis * Vector3(0, 0.6, 5.0)
	for k in 14:
		if _puffs.size() < MAX_PUFFS:
			_puffs.append({"pos": at + Vector3(randfn(0.0, 1.6), randfn(-1.0, 1.0), randfn(0.0, 1.6)), "age": randf() * 0.6})


## Co-op: the player flying this aircraft threw a salvo on their own screen; the same one here
## (their game keeps the count and the cooldown).
func throw_copy() -> void:
	if capacity <= 0:
		return
	left = capacity
	_cd = 0.0
	fire()


## A missile warner saw a launch: AUTO throws salvos once the missile gets within AUTO_RANGE.
## `force`: an AI crew watching for it themselves (no AUTO switch needed).
func on_launch_warning(force := false) -> void:
	if (auto or force) and capacity > 0:
		_auto_armed = true


## Salvo ids still able to pull a missile off.
func active_salvos() -> Array:
	var out := []
	for s in _salvos:
		if float(s["age"]) < DECOY_WINDOW:
			out.append(s["id"])
	return out


func _physics_process(dt: float) -> void:
	step(dt)


func step(dt: float) -> void:
	_cd = maxf(0.0, _cd - dt)
	_draw_smoke(dt)
	_puff_t += dt
	var emit := _puff_t >= PUFF_EVERY
	if emit:
		_puff_t = fmod(_puff_t, PUFF_EVERY)
	_auto_t = maxf(0.0, _auto_t - dt)
	if _auto_armed and left > 0 and threat_m < AUTO_RANGE and _auto_t <= 0.0 and _cd <= 0.0:
		_auto_t = AUTO_GAP
		fire()
	if threat_m == INF and _auto_t <= 0.0:
		_auto_armed = false        # nothing coming any more (it hit, missed or was decoyed)
	var i := 0
	while i < _salvos.size():
		var s := _salvos[i]
		s["age"] = float(s["age"]) + dt
		var age := float(s["age"])
		for f: Dictionary in s["flares"]:
			var v: Vector3 = f["vel"]
			v = v * exp(-DRAG * dt) + Vector3(0, -9.8 * dt * 0.5, 0)
			f["vel"] = v
			f["pos"] = (f["pos"] as Vector3) + v * dt
			var node: MeshInstance3D = f["node"]
			if node:
				node.global_position = f["pos"]
				node.scale = Vector3.ONE * clampf(1.2 - age / BURN, 0.2, 1.0)
		if _smoke and emit and age < BURN * 0.8:
			for f: Dictionary in s["flares"]:
				if _puffs.size() < MAX_PUFFS:
					_puffs.append({"pos": f["pos"], "age": 0.0})
		if age > BURN:
			for f: Dictionary in s["flares"]:
				if f["node"]:
					(f["node"] as Node).queue_free()
			_salvos.remove_at(i)
			continue
		i += 1


func _draw_smoke(dt: float) -> void:
	if _smoke == null:
		return
	var i := 0
	while i < _puffs.size():
		_puffs[i]["age"] = float(_puffs[i]["age"]) + dt
		if float(_puffs[i]["age"]) > PUFF_LIFE:
			_puffs[i] = _puffs[_puffs.size() - 1]
			_puffs.pop_back()
			continue
		i += 1
	var mm := _smoke.multimesh
	mm.visible_instance_count = _puffs.size()
	for k in _puffs.size():
		var a := float(_puffs[k]["age"]) / PUFF_LIFE
		mm.set_instance_transform(k, Transform3D(Basis.from_scale(Vector3.ONE * lerpf(0.8, 3.5, a)), _puffs[k]["pos"]))
		mm.set_instance_color(k, Color(0.95, 0.95, 0.93, 0.6 * (1.0 - a)))
