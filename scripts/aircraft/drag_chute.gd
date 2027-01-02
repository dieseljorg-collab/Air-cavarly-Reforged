class_name DragChute
extends Node3D
## The brake parachute in a jet's tail (AircraftDef.drag_chute): one pull opens the door and the canopy streams out, fills
## and holds the jet back (PlaneFlightModel.chute_cds); a second lets it go and it stays lying on the runway. Opened too fast
## it tears off. A new one is packed with the ammunition at the base. Model: tools/dragchute/build_chute.py, the same for every
## jet, dyed and sized by its AircraftDef. The F-104's door is part of it; the others' doors were cut from their own tails
## by tools/dragchute/tail_doors.py

enum {PACKED, OUT, GONE}

const KT := 1.94384
const DOOR := 0.16                    # s, the door springs open
const STREAM := 0.55                  # s until the line is stretched
const FILL := 0.85                    # s from there until the canopy is full
const SAG := [4.0, 13.0]              # m/s of wind: below the first it lies on the ground, above the second it flies
const DOOR_OPEN := 100.0              # degrees
const PETALS := 62.0

signal opened(at: Vector3)

var heli: Helicopter
var state := PACKED
var armed := false                    # opens by itself once the wheels are down and it is slow enough
var age := 0.0                        # s since the pull
var canopy: Canopy
var _door: Node3D
var _bay: Node3D
var _tail := {}                       # the doors in the jet's own model, by the end of their names
var _was_pos := Vector3.ZERO
var _vel := Vector3.ZERO              # of a remote aircraft, from its steps


func setup(h: Helicopter) -> void:
	heli = h
	if canopy: canopy.queue_free()
	canopy = null
	for n in [_door, _bay]:
		if n: n.queue_free()
	_door = null
	_bay = null
	_tail = {}
	if fitted() and heli.model:
		for n in heli.model.find_children("*_Chute*", "Node3D", true, false):
			_tail[String(n.name).get_slice("_", 1).trim_prefix("Chute") + String(n.name).get_slice("_", 2)] = n
	if fitted() and heli.def.drag_chute.get("own_door", false):
		var scene: Node = (load(heli.def.drag_chute["model"]) as PackedScene).instantiate()
		for id: String in ["Door", "Bay"]:
			var n := scene.find_child(id, true, false) as Node3D
			n.owner = null
			n.get_parent().remove_child(n)
			add_child(n)
			n.visible = false
		_door = get_node("Door")
		_bay = get_node("Bay")
		scene.free()
	repack()


func fitted() -> bool:
	return not heli.def.drag_chute.is_empty()


func limit_kt() -> float:
	return heli.def.drag_chute["kt"]


func repack() -> void:
	if canopy: canopy.let_go(Vector3.ZERO)
	canopy = null
	state = PACKED
	armed = false
	age = 0.0
	_drag(0.0)
	_show_door(0.0)


## The handle: out it comes, whatever the speed.
func pull() -> void:
	if not fitted() or state != PACKED: return
	state = OUT
	armed = false
	age = 0.0
	_was_pos = heli.global_position
	canopy = Canopy.new(heli.def.drag_chute)
	add_child(canopy)
	canopy.follow(_hook(), _wind(), 0.0, 0.0)
	opened.emit(heli.global_position)


## Off the hook: it stays behind.
func release() -> void:
	if state != OUT: return
	state = GONE
	_drag(0.0)
	canopy.let_go(_speed())
	canopy = null


## How far it has filled, 0 to 1. The canopy pulls a little harder for a moment when it cracks open.
func fill() -> float:
	return smoothstep(0.25, 1.0, (age - DOOR - STREAM) / FILL)


func _physics_process(dt: float) -> void:
	if heli == null or not fitted(): return
	step(dt)


func step(dt: float) -> void:
	var fm := heli.fm
	if heli.remote:
		if state == OUT: age += dt
		_vel = _vel.lerp((heli.global_position - _was_pos) / maxf(dt, 0.001), 0.2)
		_was_pos = heli.global_position
		return
	if armed and fm.on_ground and fm.airspeed_kt() < limit_kt():
		if fm.airspeed_kt() > 40.0: pull()
		else: armed = false
	if state != OUT: return
	age += dt
	var f := fill()
	if f > 0.2 and fm.airspeed_kt() > float(heli.def.drag_chute["tears_kt"]):
		release()
		heli.say_drag_chute("DRAG CHUTE TORN OFF: open it below %d KNOTS" % roundi(limit_kt()))
		return
	if fm.crashed:
		release()
		return
	var shock := 1.0 + 0.35 * exp(-maxf(age - DOOR - STREAM - FILL * 0.8, 0.0) * 3.0)
	_drag(float(heli.def.drag_chute["cds"]) * f * shock * _flies(_wind().length()))


func _drag(cds: float) -> void:
	if heli.def.plane and not heli.remote: heli.wings().chute_cds = cds


static func _flies(wind: float) -> float:
	return smoothstep(SAG[0], SAG[1], wind)


func _speed() -> Vector3:
	return _vel if heli.remote else heli.fm.vel


func _wind() -> Vector3:
	# at a walk only the line drags it: a tail wind must not blow it under the wings
	var v := _speed()
	return v - heli.fm.wind * smoothstep(12.0, 30.0, v.length())


func _hook() -> Vector3:
	return heli.global_transform * (heli.def.drag_chute["at"] as Vector3)


func _process(dt: float) -> void:
	if state == PACKED or heli == null or not fitted(): return
	_show_door(clampf(age / DOOR, 0.0, 1.0))
	if canopy: canopy.follow(_hook(), _wind() if _speed().dot(heli.global_basis.z) < 0.0 else Vector3.ZERO, age, dt)


## 0 shut (the skin of the model itself shows), 1 hanging open.
func _show_door(k: float) -> void:
	for id: String in _tail:
		var n: Node3D = _tail[id]
		match id:
			"Bay": n.visible = k > 0.0
			"DoorL": n.rotation.y = -deg_to_rad(PETALS) * k
			"DoorR": n.rotation.y = deg_to_rad(PETALS) * k
			"DoorB": n.rotation.x = deg_to_rad(DOOR_OPEN) * k
			"DoorOff": n.visible = k <= 0.0            # the parachute takes the lid along
	if _door == null: return
	_door.visible = k > 0.0
	_bay.visible = k > 0.0
	_door.rotation.z = deg_to_rad(DOOR_OPEN) * k


## Another player's aircraft, or the replay's: only whether it is out.
func show_out(out: bool) -> void:
	if out and state != OUT:
		state = PACKED
		pull()
	elif not out and state == OUT: release()


## For pictures: one shape by itself.
func pose(shape: String) -> void:
	set_physics_process(false)
	set_process(false)
	if canopy == null: pull()
	_show_door(1.0)
	canopy.set_process(false)
	canopy.blend({shape: 1.0})
	canopy.lie(_hook(), 1.0 if shape == "Limp" else 0.0)
	canopy.place(_hook(), Vector3.BACK, 0.0 if shape in ["Limp", "Lying"] else Canopy.LIFT)
	canopy.scale = Vector3.ONE * canopy.size
	canopy.spread(0.0 if shape == "Stream" else 1.0)


## The cloth itself; lives on by itself once it was let go.
class Canopy extends Node3D:
	const LIFT := 0.095               # rad it stands up behind the jet, so that the skirt clears the runway
	const LIES := 120.0               # s
	const SINK := 7.0                 # m/s
	const LOWER := 3.0                # m the shape key of that name lets the cloth down
	const HIGH := 0.95                # m above the runway: the hook it was modelled on
	const APART := 0.25               # rad, two side by side

	var cloths: Array[MeshInstance3D] = []
	var size := 1.0
	var free := false
	var _dir := Vector3.BACK          # from the jet to the canopy
	var _up := LIFT
	var _limp := 0.0
	var _t := 0.0
	var _vel := Vector3.ZERO
	var _was := {}
	static var _paints := {}          # dye -> the materials of the surfaces

	func _init(d: Dictionary) -> void:
		top_level = true
		size = d.get("size", 1.0)
		var scene: Node = (load(d["model"]) as PackedScene).instantiate()
		var cloth: MeshInstance3D = scene.find_child("Chute", true, false)
		cloth.owner = null
		cloth.get_parent().remove_child(cloth)
		scene.free()
		cloth.transform = Transform3D.IDENTITY
		cloth.custom_aabb = AABB(Vector3(-4, -6, -1), Vector3(8, 9, 14))
		var paint := _paint(cloth.mesh, d["dye"])
		for i in paint:
			cloth.set_surface_override_material(i, paint[i])
		cloths.append(cloth)
		if d.get("twin", false):
			cloths.append(cloth.duplicate())
		for c in cloths: add_child(c)

	static func _paint(mesh: Mesh, dye: Color) -> Dictionary:
		if _paints.has(dye): return _paints[dye]
		var out := {}
		for i in mesh.get_surface_count():
			var was := mesh.surface_get_material(i) as StandardMaterial3D
			match was.resource_name:
				"Chute_Cloth":
					var m := ShaderMaterial.new()
					m.shader = load("res://scripts/aircraft/drag_chute.gdshader")
					m.set_shader_parameter(&"cloth", load("res://textures/para/cloth.png"))
					m.set_shader_parameter(&"dye", dye)
					out[i] = m
				"Chute_Seam", "Chute_Pilot":                     # sewn on in the cloth's own colour
					var m: StandardMaterial3D = was.duplicate()
					m.albedo_color = dye.darkened(0.25)
					out[i] = m
		_paints[dye] = out
		return out

	func blend(weights: Dictionary) -> void:
		for c in cloths:
			for i in c.mesh.get_blend_shape_count():
				var id := String(c.mesh.get_blend_shape_name(i))
				if id != "Lower": c.set_blend_shape_value(i, weights.get(id, 0.0))
		_was = weights

	## `limp`: how far it lies on the runway under a hook at `at`.
	func lie(at: Vector3, limp: float) -> void:
		var low := clampf((at.y - _ground(at)) / size / LOWER, 0.0, 1.0) * limp
		for c in cloths: c.set_blend_shape_value(c.mesh.get_blend_shape_count() - 1, low)

	func place(at: Vector3, dir: Vector3, up: float) -> void:
		var flat := Vector3(dir.x, 0.0, dir.z).normalized()
		global_transform = Transform3D(Basis.looking_at(-flat, Vector3.UP) * Basis(Vector3.RIGHT, -up), at)

	## On the line: `wind` is the jet's speed through the air, age the seconds since the pull.
	func follow(at: Vector3, wind: Vector3, age: float, dt: float) -> void:
		_t += dt
		var w := wind.length()
		var out := clampf((age - DragChute.DOOR * 0.5) / DragChute.STREAM, 0.0, 1.0)
		var full := clampf((age - DragChute.DOOR - DragChute.STREAM) / DragChute.FILL, 0.0, 1.0)
		var air := DragChute._flies(w)
		_limp = move_toward(_limp, 1.0 - air, dt * (0.45 if air < 0.5 else 1.4)) if full >= 1.0 or air < 0.1 else 0.0
		var squid := smoothstep(0.0, 0.45, full)
		var open := smoothstep(0.35, 1.0, full)
		# it overshoots once when it cracks open, then breathes
		var breath := 0.10 * exp(-maxf(age - 1.4, 0.0) * 2.2) * cos(age * 11.0) + 0.018 * sin(_t * 7.3) + 0.012 * sin(_t * 11.9)
		var shapes := {"Stream": 1.0 - squid, "Squid": squid * (1.0 - open) + open * maxf(breath, 0.0) * (1.0 - _limp)}
		for k: String in shapes: shapes[k] *= 1.0 - _limp
		shapes["Limp"] = _limp
		blend(shapes)
		if _limp > 0.0: lie(at, _limp)
		if w > 0.8:
			var to := -wind / w
			_dir = to if dt <= 0.0 or age < 0.2 else _dir.lerp(to, 1.0 - exp(-dt * 3.0)).normalized()
			_up = lerpf(_up, LIFT + maxf(asin(clampf(to.y, -1.0, 1.0)), 0.0), 1.0 if dt <= 0.0 else 1.0 - exp(-dt * 4.0))
		var calm := 1.0 - _limp
		place(at, _dir.rotated(Vector3.UP, calm * (0.030 * sin(_t * 2.3) + 0.014 * sin(_t * 5.1))), calm * (_up + 0.012 * sin(_t * 3.1)))
		scale = Vector3(1.0, 1.0, maxf(out, 0.05)) * size
		spread(smoothstep(0.1, 0.6, full))

	## Two side by side push each other about.
	func spread(k: float) -> void:
		if cloths.size() < 2: return
		for i in 2:
			cloths[i].rotation = Vector3(0.03 * sin(_t * (3.7 + i)), APART * (1.0 if i == 0 else -1.0) + 0.05 * sin(_t * 2.9 + i * 2.0), 0.0) * k

	## Cut loose with the jet's speed `vel`.
	func let_go(vel: Vector3) -> void:
		if free: return
		free = true
		_t = 0.0
		_vel = vel
		_hung = _was.get("Limp", 0.0)
		var world := get_tree().current_scene if is_inside_tree() else null
		if world and world != get_parent():
			var t := global_transform
			get_parent().remove_child(self)
			world.add_child(self)
			global_transform = t

	func _process(dt: float) -> void:
		if not free: return
		_t += dt
		if _t > LIES:
			queue_free()
			return
		var b := clampf(_t / 1.9, 0.0, 1.0)
		if _vel == Vector3.ZERO and b >= 1.0: return
		var k := b * b * (3.0 - 2.0 * b)
		var now := {"Lying": k}
		for s: String in _was:
			if s != "Lying": now[s] = float(_from.get(s, _was[s])) * (1.0 - k) if _from else float(_was[s])
		if _from.is_empty():
			_from = _was.duplicate()
		else: blend(now)
		# the air stops it at once; in the air it sinks
		_vel = Vector3(_vel.x, 0.0, _vel.z) * exp(-dt * 4.5)
		if _vel.length() < 0.1: _vel = Vector3.ZERO
		var floor_y := _ground(global_position)
		var at := global_position + _vel * dt
		if at.y > floor_y:
			at.y = maxf(at.y - SINK * dt * minf(_t * 3.0, 1.0), floor_y)
			if at.y > floor_y and _vel == Vector3.ZERO: _vel = Vector3(0.11, 0, 0)          # not down yet
		place(at, global_basis.z, rotation.x * 0.0 + _up * (1.0 - k))
		scale = Vector3.ONE * size
		lie(at, maxf(_hung, k))

	var _from := {}
	var _hung := 0.0

	## Its origin lies one hook's height over the ground it is modelled on.
	func _ground(at: Vector3) -> float:
		var s := get_tree().current_scene
		var h: float = s.call("ground_height", at) if s and s.has_method("ground_height") else 0.0
		return h + HIGH * size
