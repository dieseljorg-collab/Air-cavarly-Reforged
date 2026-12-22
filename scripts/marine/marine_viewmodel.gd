class_name MarineViewModel
extends Node3D
## The Marine's weapon in first person (MarineCamera): his class's rifle with its real optic,
## gloved hands and sleeves (models/marine_viewmodels.glb, tools/weapons/build_viewmodels.py),
## and how it moves:
##   - held low right at the hip; AIM brings the sight up to the eye, lined up exactly on the
##     middle of the view (the sight's marker on the camera's axis, at its eye relief),
##   - SIGHT switches between the weapon's sights: the M4's TA31 RCO (4x) and the RMR red dot on
##     top of it, the M110's scope at 3.5x or 10x; the SAW has an EOTech holographic sight,
##   - magnified sights end in the eyepiece: the model goes and MarineControls draws the
##     picture through the glass (reticle, the dark tube round it),
##   - every shot kicks it back and up, a flash at the muzzle, a case out of the ejection port,
##   - it lags a little behind the look (inertia), bobs with the steps, breathes when still,
##   - RUN: carried across the chest, muzzle down (no shooting at a run),
##   - RELOAD: tilted, the magazine out and down, the left hand brings the next one in,
##   - grenade / launcher / rocket / first aid: lowered out of the way for a moment.
## Engine-side only; MarineBrain keeps the rounds and the timings.

const SCENE_PATH := "res://models/marine_viewmodels.glb"

## The weapon per class, and its sights in the order SIGHT steps through them.
const WEAPON_OF := {"rifleman": "VM_M4", "corpsman": "VM_M4", "assault": "VM_M4",
	"grenadier": "VM_M4_M203", "autorifleman": "VM_M249", "marksman": "VM_M110"}
const SIGHTS_OF := {"VM_M4": ["rco", "rmr"], "VM_M4_M203": ["rco", "rmr"], "VM_M249": ["holo"],
	"VM_M110": ["scope_lo", "scope_hi"]}
## name: on the button; marker: where the eye goes; fov: the view through it (vertical,
## degrees); relief: the eye that far behind the marker (m); overlay: drawn by MarineControls
## once the eye is in ("" = look through the model's own window, reticle drawn on the glass).
const SIGHTS := {
	"rco": {"name": "RCO 4X", "marker": "SightRCO", "fov": 17.5, "relief": 0.06, "overlay": "rco"},
	"rmr": {"name": "RMR", "marker": "SightRMR", "fov": 54.0, "relief": 0.26, "overlay": ""},
	"holo": {"name": "EOTECH", "marker": "SightHolo", "fov": 54.0, "relief": 0.3, "overlay": ""},
	"scope_lo": {"name": "3.5X", "marker": "SightScope", "fov": 20.0, "relief": 0.08, "overlay": "mildot"},
	"scope_hi": {"name": "10X", "marker": "SightScope", "fov": 7.0, "relief": 0.08, "overlay": "mildot"},
}
## Per weapon: kick per shot (m back, rad up), the camera's climb per shot (rad), and the case.
const RECOIL := {"VM_M4": [0.022, 0.045, 0.009], "VM_M4_M203": [0.022, 0.045, 0.009],
	"VM_M249": [0.016, 0.03, 0.006], "VM_M110": [0.05, 0.11, 0.032]}

const HIP := Vector3(0.12, -0.25, -0.43)
const HIP_ROT := Vector3(0.09, 0.08, -0.05)            # pitch, yaw, roll
const RUN := Vector3(0.08, -0.25, -0.36)
const RUN_ROT := Vector3(-0.32, 0.62, -0.32)
const LOWER := Vector3(0.12, -0.36, -0.34)
const LOWER_ROT := Vector3(-0.7, 0.2, -0.2)
const RELOAD_ROT := Vector3(0.22, 0.18, -0.42)

static var _scene: PackedScene

var weapon := ""
var sight_index := 0
var ads := 0.0                       # 0 at the hip .. 1 the eye at the sight
var run_k := 0.0
var lower_k := 0.0
var lower_t := 0.0
var mesh: MeshInstance3D
var mag: MeshInstance3D
var hand_l: MeshInstance3D
var flash: Node3D
var _markers := {}                   # name -> Vector3 in the weapon's frame
var _kick := 0.0                     # m pushed back by the shots, springs forward
var _kick_rot := 0.0
var _sway := Vector2.ZERO            # inertia: lags the look
var _bob := 0.0
var _breath := 0.0
var _flash_t := 0.0
var _flash_frames := 0               # shown at least this many frames (slow frames)
var _flash_light: OmniLight3D
var _cases: Array[Dictionary] = []   # {node, vel, t}
var _case_mesh: CylinderMesh
var _case_mat: StandardMaterial3D
var _rng := RandomNumberGenerator.new()


func _ready() -> void:
	_rng.randomize()
	_case_mesh = CylinderMesh.new()
	_case_mesh.top_radius = 0.0048
	_case_mesh.bottom_radius = 0.0048
	_case_mesh.height = 0.045
	_case_mesh.radial_segments = 6
	_case_mesh.rings = 1
	_case_mat = StandardMaterial3D.new()
	_case_mat.albedo_color = Color(0.78, 0.6, 0.28)
	_case_mat.metallic = 0.7
	_case_mat.roughness = 0.35


## The weapon for a class (rebuilds only when it changes).
func set_class(class_id: String) -> void:
	var w: String = WEAPON_OF.get(class_id, "VM_M4")
	if w == weapon:
		return
	weapon = w
	sight_index = 0
	if mesh:
		mesh.queue_free()
	mesh = null
	mag = null
	hand_l = null
	_markers.clear()
	if _scene == null and ResourceLoader.exists(SCENE_PATH):
		_scene = load(SCENE_PATH)
	if _scene == null:
		return
	var all := _scene.instantiate()
	var src := all.get_node_or_null(w) as MeshInstance3D
	if src == null:
		all.free()
		return
	all.remove_child(src)
	all.free()
	mesh = src
	mesh.name = "Weapon"
	add_child(mesh)
	for c in mesh.get_children():
		var short := String(c.name).trim_prefix(w + "_")
		if c is MeshInstance3D:
			if short == "Mag":
				mag = c
			elif short == "HandL":
				hand_l = c
		elif c is Node3D:
			_markers[short] = (c as Node3D).position
	for g: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if g is MeshInstance3D:
			(g as MeshInstance3D).material_override = WeaponModels.material()
	_build_flash()


func _build_flash() -> void:
	if flash:
		flash.queue_free()
	flash = Node3D.new()
	flash.name = "Flash"
	var tex := GradientTexture2D.new()
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	var g := Gradient.new()
	g.set_color(0, Color(1.0, 0.95, 0.75, 1.0))
	g.set_color(1, Color(1.0, 0.5, 0.1, 0.0))
	g.add_point(0.35, Color(1.0, 0.7, 0.25, 0.8))
	tex.gradient = g
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.albedo_texture = tex
	# a star seen from behind (the face of the flash) and two blades along the barrel
	var face := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(0.16, 0.16)
	face.mesh = q
	face.material_override = m
	flash.add_child(face)
	for a in [0.0, PI * 0.5]:
		var side := MeshInstance3D.new()
		var qs := QuadMesh.new()
		qs.size = Vector2(0.07, 0.22)
		side.mesh = qs
		side.material_override = m
		side.rotation = Vector3(PI * 0.5, 0.0, a)
		side.position = Vector3(0, 0, -0.08)
		flash.add_child(side)
	for c in flash.get_children():
		(c as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash_light = OmniLight3D.new()
	_flash_light.light_color = Color(1.0, 0.75, 0.4)
	_flash_light.omni_range = 4.0
	_flash_light.light_energy = 0.0
	_flash_light.shadow_enabled = false
	flash.add_child(_flash_light)
	flash.position = _markers.get("Muzzle", Vector3(0, 0.06, -0.5)) + Vector3(0, 0, -0.03)
	flash.visible = false
	mesh.add_child(flash)


func sights() -> Array:
	return SIGHTS_OF.get(weapon, ["rmr"])


func sight() -> String:
	var s := sights()
	return s[clampi(sight_index, 0, s.size() - 1)]


func sight_def() -> Dictionary:
	return SIGHTS[sight()]


func next_sight() -> void:
	sight_index = (sight_index + 1) % sights().size()


## The view while aiming through the current sight (vertical degrees).
func sight_fov() -> float:
	return float(sight_def()["fov"])


## The picture MarineControls draws over the view now ("" none, "rco", "mildot").
func overlay() -> String:
	return String(sight_def()["overlay"]) if ads > 0.93 else ""


## Where the sight's aiming point is in the camera's frame (the reticle of a 1x sight sits on it).
func aim_point_local() -> Vector3:
	if mesh == null:
		return Vector3(0, 0, -50)
	var mk: Vector3 = _markers.get(String(sight_def()["marker"]), Vector3.ZERO)
	return transform * (mk + Vector3(0, 0, -50.0))


## A shot left the muzzle: kick, flash, a case.
func shot() -> void:
	var r: Array = RECOIL.get(weapon, [0.02, 0.04, 0.008])
	_kick = minf(_kick + float(r[0]), 0.08)
	_kick_rot = minf(_kick_rot + float(r[1]) * (0.55 if ads > 0.5 else 1.0), 0.25)
	_flash_t = 0.05
	_flash_frames = 2
	if flash:
		flash.rotation.z = _rng.randf() * TAU
		flash.scale = Vector3.ONE * _rng.randf_range(0.75, 1.2)
	_eject()


## How far the camera climbs for a shot (rad, MarineCamera).
func climb() -> float:
	return float(RECOIL.get(weapon, [0, 0, 0.008])[2])


func lower_for(seconds: float) -> void:
	lower_t = maxf(lower_t, seconds)


## One frame. look: this frame's look drag (pixels); reload: 0..1 through a reload, < 0 none.
func step(dt: float, aiming: bool, moving: bool, running: bool, crouched: bool, look: Vector2, reload: float) -> void:
	if mesh == null:
		return
	var k := 1.0 - exp(-dt * 12.0)
	var reloading := reload >= 0.0
	ads = move_toward(ads, 1.0 if aiming and not reloading and not running else 0.0, dt * (4.5 if aiming else 6.0))
	run_k = lerpf(run_k, 1.0 if running and moving and not aiming else 0.0, k * 0.8)
	lower_t = maxf(0.0, lower_t - dt)
	lower_k = lerpf(lower_k, 1.0 if lower_t > 0.0 else 0.0, k)
	# the sight on the eye: its marker on the camera's axis, the eye relief behind it
	var sd := sight_def()
	var mk: Vector3 = _markers.get(String(sd["marker"]), Vector3(0, 0.13, 0.05))
	var aimed := -mk + Vector3(0, 0, -float(sd["relief"]))
	var e := _ease(ads)
	var pos := HIP.lerp(aimed, e)
	var rot := HIP_ROT.lerp(Vector3.ZERO, e)
	pos = pos.lerp(RUN, run_k)
	rot = rot.lerp(RUN_ROT, run_k)
	pos = pos.lerp(LOWER, lower_k)
	rot = rot.lerp(LOWER_ROT, lower_k)
	# the reload: tilt in, magazine out and down, the hand brings the next one, tilt back
	var rk := 0.0
	var mag_off := Vector3.ZERO
	var hand_off := Vector3.ZERO
	var mag_shown := true
	if reloading:
		rk = smoothstep(0.0, 0.15, reload) * (1.0 - smoothstep(0.85, 1.0, reload))
		var well := Vector3(0, -0.1, -0.09)
		var rest := Vector3(0, 0.0, -0.22)
		if reload < 0.3:
			mag_off = Vector3(0, -0.35, 0.04) * smoothstep(0.12, 0.3, reload)
			hand_off = (well - rest) * smoothstep(0.08, 0.2, reload)
			mag_shown = reload < 0.27
		elif reload < 0.75:
			var t := smoothstep(0.42, 0.72, reload)
			mag_off = Vector3(-0.05, -0.28, 0.06) * (1.0 - t)
			hand_off = (well - rest) + Vector3(-0.05, -0.2, 0.05) * (1.0 - smoothstep(0.42, 0.62, reload)) * (1.0 if reload > 0.42 else 0.0)
			mag_shown = reload > 0.42
			if reload <= 0.42:
				hand_off = (well - rest) + Vector3(-0.06, -0.25, 0.06) * smoothstep(0.3, 0.42, reload)
		else:
			hand_off = (well - rest) * (1.0 - smoothstep(0.78, 0.95, reload))
		pos += Vector3(-0.06, 0.08, 0.04) * rk
		rot += RELOAD_ROT * rk
	if mag:
		mag.position = mag_off
		mag.visible = mag_shown
	if hand_l:
		hand_l.position = hand_off
	# steps, breathing, the lag behind the look, the shots' kick
	var sway_amp := 1.0 - 0.8 * e
	if moving:
		_bob += dt * (11.0 if running else 7.5)
	_breath += dt * (1.1 if crouched else 1.6)
	var bob := Vector3(cos(_bob) * 0.012, -absf(sin(_bob)) * 0.01, 0.0) * (1.8 if running else 1.0) * (1.0 if moving else 0.0)
	var breath := Vector3(sin(_breath * 0.5) * 0.0015, sin(_breath) * 0.002, 0.0)
	_sway = _sway.lerp(Vector2(-look.x, look.y) * 0.0006, 1.0 - exp(-dt * 8.0))
	_sway = _sway.limit_length(0.06)
	pos += (bob + breath) * sway_amp
	rot += Vector3(_sway.y, _sway.x, _sway.x * 0.5) * sway_amp
	_kick = move_toward(_kick, 0.0, dt * (0.35 + _kick * 6.0))
	_kick_rot = move_toward(_kick_rot, 0.0, dt * (0.9 + _kick_rot * 8.0))
	pos.z += _kick
	rot.x += _kick_rot
	transform = Transform3D(Basis.from_euler(Vector3(rot.x, rot.y, rot.z)), pos)
	# flash and light
	_flash_t -= dt
	var lit := _flash_t > 0.0 or _flash_frames > 0
	_flash_frames -= 1
	if flash:
		flash.visible = lit
		_flash_light.light_energy = 2.5 if lit else 0.0
	_step_cases(dt)


func _ease(x: float) -> float:
	return x * x * (3.0 - 2.0 * x)


# --- cases out of the port --------------------------------------------------------------------
func _eject() -> void:
	if not is_inside_tree() or not _markers.has("Ejection"):
		return
	var node: MeshInstance3D
	if _cases.size() >= 10:
		var old: Dictionary = _cases.pop_front()
		node = old["node"]
	else:
		node = MeshInstance3D.new()
		node.mesh = _case_mesh
		node.material_override = _case_mat
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.top_level = true
		add_child(node)
	var gx := mesh.global_transform
	node.global_position = gx * (_markers["Ejection"] as Vector3)
	node.global_basis = gx.basis * Basis(Vector3.FORWARD, PI * 0.5)
	if weapon == "VM_M110":
		node.scale = Vector3(1.25, 1.15, 1.25)
	else:
		node.scale = Vector3.ONE
	var b := gx.basis
	var v := b * Vector3(_rng.randf_range(1.6, 2.4), _rng.randf_range(1.0, 1.6), _rng.randf_range(0.2, 0.6))
	node.visible = true
	_cases.append({"node": node, "vel": v, "spin": Vector3(_rng.randf_range(-20, 20), _rng.randf_range(-20, 20), 0), "t": 0.0})


func _step_cases(dt: float) -> void:
	for c: Dictionary in _cases:
		var n: MeshInstance3D = c["node"]
		if not n.visible:
			continue
		c["t"] = float(c["t"]) + dt
		var v: Vector3 = c["vel"]
		v.y -= 9.8 * dt
		c["vel"] = v
		n.global_position += v * dt
		n.rotate_object_local(Vector3.RIGHT, (c["spin"] as Vector3).x * dt)
		n.rotate_object_local(Vector3.FORWARD, (c["spin"] as Vector3).y * dt)
		if float(c["t"]) > 0.7:
			n.visible = false
