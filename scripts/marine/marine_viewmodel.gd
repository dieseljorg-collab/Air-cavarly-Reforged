class_name MarineViewModel
extends Node3D
## The Marine's weapon in first person (MarineCamera): what his class carried in 1988, his hands on it
## (models/marine_viewmodels.glb and textures/marine, tools/viewmodels), and how it moves:
##   - held low right at the hip; AIM brings the sight up to the eye, lined up exactly on the
##     middle of the view (the sight's marker on the camera's axis, at its eye relief),
##   - SIGHT switches: the M16A2's two rear apertures (the wide one for close and for dusk, the
##     fine one for far), the M21's ART II scope at 3x or 9x; the SAW and the airman's CAR-15 have
##     their one iron sight,
##   - a scope ends in the eyepiece: the model goes and MarineControls draws the picture through
##     the glass (reticle, the dark tube round it),
##   - every shot kicks it back and up, a flash at the muzzle, the bolt back and forth, a case out
##     of the ejection port,
##   - it lags a little behind the look (inertia), bobs with the steps, breathes when still,
##   - RUN: carried across the chest, muzzle down (no shooting at a run),
##   - RELOAD: tilted, the magazine out and down, the left hand brings the next one in; on the SAW
##     the feed cover goes up first and the new belt is laid in,
##   - grenade / launcher / rocket / first aid: lowered out of the way for a moment.
## Engine-side only; MarineBrain keeps the rounds and the timings.

const SCENE_PATH := "res://models/marine_viewmodels.glb"
const SHEET := "res://textures/marine/%s_%s.png"

## The weapon per class, and its sights in the order SIGHT steps through them.
const WEAPON_OF := {"rifleman": "VM_M16A2", "corpsman": "VM_M16A2", "assault": "VM_M16A2",
	"grenadier": "VM_M16A2", "autorifleman": "VM_M249", "marksman": "VM_M21", "aircrew": "VM_CAR15"}
const SIGHTS_OF := {"VM_M16A2": ["peep", "peep_fine"], "VM_CAR15": ["iron"], "VM_M249": ["iron"],
	"VM_M21": ["scope_lo", "scope_hi"]}
## Each weapon's pictures in textures/marine.
const SHEET_OF := {"VM_M16A2": "m16", "VM_CAR15": "car15", "VM_M249": "m249", "VM_M21": "m21"}
## Parts only there with (or without) the 40 mm launcher under the barrel.
const WITH_LAUNCHER := ["M203", "HandL203"]
const WITHOUT_LAUNCHER := ["Guard", "HandL"]
## name: on the button; marker: where the eye goes; fov: the view through it (vertical,
## degrees); relief: the eye that far behind the marker (m); overlay: drawn by MarineControls
## once the eye is in ("" = over the weapon's own iron sights); part: the aperture that is up;
## open: how much wider it looks with the eye behind it, where it blurs into a ghost of a ring.
const SIGHTS := {
	"peep": {"name": "WIDE PEEP", "marker": "SightWide", "fov": 46.0, "relief": 0.085, "overlay": "", "part": "PeepWide", "open": 1.7},
	"peep_fine": {"name": "FINE PEEP", "marker": "SightFine", "fov": 32.0, "relief": 0.085, "overlay": "", "part": "PeepFine", "open": 2.0},
	"iron": {"name": "SIGHTS", "marker": "SightWide", "fov": 46.0, "relief": 0.085, "overlay": "", "open": 1.7},
	"scope_lo": {"name": "3X", "marker": "SightScope", "fov": 23.0, "relief": 0.08, "overlay": "art"},
	"scope_hi": {"name": "9X", "marker": "SightScope", "fov": 7.8, "relief": 0.08, "overlay": "art"},
}
## Per weapon: kick per shot (m back, rad up), the camera's climb per shot (rad).
const RECOIL := {"VM_M16A2": [0.02, 0.04, 0.008], "VM_CAR15": [0.022, 0.045, 0.009],
	"VM_M249": [0.016, 0.03, 0.006], "VM_M21": [0.05, 0.11, 0.03]}
## How far the bolt (with the M21's operating rod) runs back (m).
const BOLT := {"VM_M16A2": 0.055, "VM_CAR15": 0.055, "VM_M21": 0.075}
## The reload: from where the left hand holds the weapon to under its magazine.
const TO_MAG := {"VM_M16A2": Vector3(0.01, -0.154, 0.20), "VM_CAR15": Vector3(0.01, -0.150, 0.15),
	"VM_M249": Vector3(0.0, -0.090, 0.10), "VM_M21": Vector3(-0.01, -0.126, 0.15)}
const TO_MAG_M203 := Vector3(-0.01, -0.106, 0.16)        # that hand starts lower, under the launcher
## The eye comes as near to an iron sight as in life; the picture would be cut open by the camera's
## near plane there, so the whole weapon grows round the eye, which changes nothing in the view.
const NEAR_SCALE := 2.6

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
var _ghost: StandardMaterial3D        # the rear aperture, out of focus
var parts := {}                      # the other moving parts: name -> MeshInstance3D
var launcher := false                # the M203 is under the barrel
var look := ""                       # whose hands: "us" or "aircrew"
## The weapon was shot empty (the bolt stands open until the new magazine is in).
var empty := false
var flash: Node3D
var _markers := {}                   # name -> Vector3 in the weapon's frame
var _kick := 0.0                     # m pushed back by the shots, springs forward
var _kick_rot := 0.0
var _sway := Vector2.ZERO            # inertia: lags the look
var _bob := 0.0
var _breath := 0.0
var _flash_t := 0.0
var _bolt := 0.0                     # 1 = all the way back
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
	var w: String = WEAPON_OF.get(class_id, "VM_M16A2")
	var l := String(MarineClass.get_class_def(class_id)["special"]) == "launcher"
	var hands := "aircrew" if class_id == "aircrew" else "us"
	if w == weapon and l == launcher and hands == look:
		return
	weapon = w
	launcher = l
	look = hands
	sight_index = 0
	if mesh:
		mesh.queue_free()
	mesh = null
	mag = null
	hand_l = null
	parts.clear()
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
	var steel := _sheet(SHEET_OF[w])
	var skin := _sheet("hands_" + look)
	mesh.material_override = steel
	_ghost = steel.duplicate()
	_ghost.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost.albedo_color.a = 0.5
	skin.albedo_color = Color(0.80, 0.77, 0.74)        # the game's sun is strong
	for c in mesh.get_children():
		var short := String(c.name).trim_prefix(w + "_")
		if c is MeshInstance3D:
			var p := c as MeshInstance3D
			if short in (WITHOUT_LAUNCHER if launcher else WITH_LAUNCHER):
				if w == "VM_M16A2":
					mesh.remove_child(p)
					p.free()
					continue
			p.material_override = (WinterPaint.sleeves(skin) if Winter.on and look == "us" else skin) if short.begins_with("Hand") else steel
			if short == "Mag":
				mag = p
			elif short.begins_with("HandL"):
				hand_l = p
			else:
				parts[short] = p
		elif c is Node3D:
			_markers[short] = (c as Node3D).position
	for g: GeometryInstance3D in find_children("*", "GeometryInstance3D", true, false):
		g.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_build_flash()


## The material of one sheet of pictures. Not kept: only the weapon in his hands is in memory.
static func _sheet(id: String) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_texture = load(SHEET % [id, "colour"])
	m.normal_enabled = true
	m.normal_texture = load(SHEET % [id, "normal"])
	var orm: Texture2D = load(SHEET % [id, "orm"])
	m.roughness_texture = orm
	m.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
	# half the metal: the open sky would turn black steel pale blue and make its edges sparkle
	m.metallic = 0.45
	m.metallic_specular = 0.28
	m.metallic_texture = orm
	m.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
	return m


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
	return SIGHTS_OF.get(weapon, ["iron"])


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


## The picture MarineControls draws over the view now ("" none, "art" the scope).
func overlay() -> String:
	return String(sight_def()["overlay"]) if ads > 0.93 else ""


## A shot left the muzzle: kick, flash, a case.
func shot() -> void:
	var r: Array = RECOIL.get(weapon, [0.02, 0.04, 0.008])
	_kick = minf(_kick + float(r[0]), 0.08)
	_kick_rot = minf(_kick_rot + float(r[1]) * (0.55 if ads > 0.5 else 1.0), 0.25)
	_flash_t = 0.05
	_flash_frames = 2
	_bolt = 1.0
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
	var cover := 0.0
	var belt := true
	var under: Vector3 = TO_MAG_M203 if launcher else TO_MAG.get(weapon, Vector3.ZERO)
	if reloading:
		rk = smoothstep(0.0, 0.15, reload) * (1.0 - smoothstep(0.85, 1.0, reload))
		var fetch := Vector3(-0.10, -0.34, 0.10)       # down to the pouch and back
		if parts.has("Cover"):                          # the SAW: cover up, belt and box out, new ones in, cover down
			cover = smoothstep(0.08, 0.17, reload) * (1.0 - smoothstep(0.84, 0.90, reload))
			belt = reload < 0.22 or reload > 0.70
		var away := smoothstep(0.24, 0.40, reload) * (1.0 - smoothstep(0.48, 0.66, reload))
		# down first and then back, or it would brush through the magazine; the same way home
		var down := smoothstep(0.06, 0.15, reload) * (1.0 - smoothstep(0.85, 0.96, reload))
		var back := smoothstep(0.10, 0.20, reload) * (1.0 - smoothstep(0.78, 0.91, reload))
		hand_off = Vector3(under.x * back, under.y * down, under.z * back) + fetch * away
		mag_off = fetch * away
		mag_shown = reload < 0.40 or reload > 0.48
		if not reload < 0.44:                           # the last push home
			hand_off.y += 0.012 * sin(clampf((reload - 0.66) / 0.08, 0.0, 1.0) * PI)
		pos += Vector3(-0.06, 0.08, 0.04) * rk
		rot += RELOAD_ROT * rk
	if mag:
		mag.position = mag_off
		mag.visible = mag_shown
	if hand_l:
		hand_l.position = hand_off
	if parts.has("Cover"):
		(parts["Cover"] as Node3D).rotation.x = -1.2 * cover
		(parts["Belt"] as Node3D).visible = belt
	# the bolt: back with the shot and forward again; standing open on an empty magazine
	_bolt = move_toward(_bolt, 1.0 if empty and weapon != "VM_M249" and reload < 0.76 else 0.0, dt * 22.0)
	for n in ["Bolt", "Charge"] if weapon == "VM_M21" else ["Bolt"]:
		if parts.has(n):
			(parts[n] as Node3D).position.z = float(BOLT.get(weapon, 0.0)) * _bolt
	# the rear sight's aperture
	var up := String(sd.get("part", ""))
	for n in ["PeepWide", "PeepFine"]:
		if parts.has(n):
			var ring := parts[n] as MeshInstance3D
			ring.visible = up == "" or n == up
			var wide := lerpf(1.0, float(sd.get("open", 1.0)), e)
			ring.scale = Vector3(wide, wide, 1.0)
			ring.position = Vector3(mk.x, mk.y, 0.0) * (1.0 - wide)
			ring.material_override = _ghost if e > 0.5 else mesh.material_override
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
	var grow := lerpf(1.0, NEAR_SCALE, e)
	transform = Transform3D(Basis.from_euler(rot).scaled(Vector3.ONE * grow), pos * grow)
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
	node.global_basis = gx.basis.orthonormalized() * Basis(Vector3.FORWARD, PI * 0.5)
	if weapon == "VM_M21":
		node.scale = Vector3(1.25, 1.15, 1.25)
	else:
		node.scale = Vector3.ONE
	var b := gx.basis.orthonormalized()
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
