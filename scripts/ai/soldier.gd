class_name Soldier
extends Node3D
## Draws one SoldierBrain with the low-poly infantry from models/soldiers.glb (built by
## tools/soldiers/build_soldiers.py): one skinned mesh per soldier (one draw call), picked by team
## and role, with baked clips for standing, aiming, walking, running, crouching, riding, dying,
## lying wounded, being carried, treating and fast-roping. Friendlies get a marker over the head
## so they are easy to spot from the air. All decisions live in SoldierBrain.
##
## The gun hangs on the rig's "weapon" bone. WeaponModels.make(role, team) (scripts/ai/weapon_models.gd)
## supplies it when that script is in the project: origin at the pistol grip, barrel along -Z, a
## "Muzzle" Marker3D. Without it a plain placeholder gun is drawn.

const MODEL_PATH := "res://models/soldiers.glb"
const WEAPONS_PATH := "res://scripts/ai/weapon_models.gd"

## Mesh variant per team and role. Enemies without their own entry rotate through ENEMY_LOOKS.
const FRIENDLY_LOOKS := {"rifleman": "F_Rifleman", "medic": "F_Medic", "machine_gunner": "F_Gunner",
	"sniper": "F_Sniper", "rpg": "F_Rifleman"}
const ENEMY_LOOKS := ["E_Turban", "E_Pakol", "E_Shemagh"]
const ENEMY_ROLE_LOOKS := {"rpg": "E_Rocket"}

## Ground speed (m/s) each moving clip matches at normal playback speed.
const CLIP_SPEED := {"Walk": 1.6, "Run": 3.9, "CrouchWalk": 1.1}
const RUN_ABOVE := 3.0           # m/s: faster than this plays Run instead of Walk
const LOOPED := ["Idle", "Aim", "Walk", "Run", "Crouch", "CrouchWalk", "Sit", "Wounded", "Carried", "Treat", "Rope"]

## Too small to see past this, so skip drawing it (saves draw calls with many soldiers out).
const DRAW_RANGE := 650.0
## Further than this from the camera a soldier is only moved four times a second (not drawn).
const FAR_SYNC := DRAW_RANGE + 60.0
## Far soldiers update their animation less often: [distance, every n-th frame].
const ANIM_LOD := [[90.0, 1], [220.0, 2], [400.0, 4]]

var brain: SoldierBrain
var _far_t := 0.0
var variant := ""

var _model: Node3D
var _anim: AnimationPlayer
var _skel: Skeleton3D
var _gun: Node3D
var _round: Node3D               # the RPG-7's rocket, hidden while the tube is empty
var _flash: MeshInstance3D
var _marker: MeshInstance3D
var _clip := ""
var _anim_dt := 0.0
var _frame := 0
var _last_pos := Vector3.INF
var _speed := 0.0
var _was_down := false

static var _scene: PackedScene
static var _weapons: Script
static var _weapons_checked := false
static var _mats := {}


static func _mat(key: String, col: Color) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		m.emission_enabled = true
		m.emission = col
		m.emission_energy_multiplier = 3.0
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats[key] = m
	return _mats[key]


## The mesh variant a soldier of this team and role wears.
static func look_for(b: SoldierBrain) -> String:
	if b.team == SoldierBrain.FRIENDLY:
		return FRIENDLY_LOOKS.get(b.role, "F_Rifleman")
	if b.manpads != "":
		return "E_Rocket"
	if ENEMY_ROLE_LOOKS.has(b.role):
		return ENEMY_ROLE_LOOKS[b.role]
	return ENEMY_LOOKS[b.id % ENEMY_LOOKS.size()]


func _init(b: SoldierBrain) -> void:
	brain = b
	name = "%s_%d" % ["Friendly" if b.team == SoldierBrain.FRIENDLY else "Enemy", b.id]


func _ready() -> void:
	if _scene == null:
		_scene = load(MODEL_PATH)
	_model = _scene.instantiate()
	_model.rotation.y = PI                       # the glb faces +Z; soldiers face -Z
	add_child(_model)
	variant = look_for(brain)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		if mi.name != variant:
			mi.get_parent().remove_child(mi)
			mi.free()
		else:
			mi.material_override = SoldierLook.material()
			mi.visibility_range_end = DRAW_RANGE
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	_skel = _model.find_children("*", "Skeleton3D", true, false)[0]
	_anim = _model.find_children("*", "AnimationPlayer", true, false)[0]
	_anim.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	for clip in LOOPED:
		if _anim.has_animation(clip):
			_anim.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	_attach_gun()

	if brain.team == SoldierBrain.FRIENDLY:
		_marker = MeshInstance3D.new()
		var q := PrismMesh.new()
		q.size = Vector3(0.35, 0.3, 0.05)
		_marker.mesh = q
		_marker.material_override = _mat("marker", Color(0.3, 1.0, 0.4))
		_marker.rotation_degrees.z = 180.0
		_marker.position.y = 2.4
		_marker.visibility_range_end = DRAW_RANGE
		_marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_marker)
	_play("Idle", 0.0)
	_anim.advance(randf() * 2.0)                  # so a squad doesn't breathe in step


func _attach_gun() -> void:
	var bone := _skel.find_bone("weapon")
	var mount := BoneAttachment3D.new()
	mount.bone_name = "weapon"
	_skel.add_child(mount)
	# The bone's rest is the grip with the gun shouldered; turn the gun so its -Z barrel lies
	# along the model's +Z (forward) there, whatever axes the bone itself has.
	var rest := _skel.get_bone_global_rest(bone)
	var hold := Node3D.new()
	hold.name = "Hold"
	hold.transform = rest.affine_inverse() * Transform3D(Basis(Vector3.UP, PI), rest.origin)
	mount.add_child(hold)
	if not _weapons_checked:
		_weapons_checked = true
		if ResourceLoader.exists(WEAPONS_PATH):
			_weapons = load(WEAPONS_PATH)
	if brain.manpads != "":
		_gun = _manpads_tube()
	elif _weapons and _weapons.has_method("make"):
		_gun = _weapons.call("make", brain.role, brain.team)
	if _gun == null:
		_gun = _placeholder_gun()
	_round = _gun.find_child("Round", true, false) as Node3D
	hold.add_child(_gun)
	_flash = MeshInstance3D.new()
	var fm := SphereMesh.new()
	fm.radius = 0.09
	fm.height = 0.18
	fm.radial_segments = 8
	fm.rings = 4
	_flash.mesh = fm
	_flash.material_override = _mat("flash", Color(1.0, 0.8, 0.35))
	_flash.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_flash.visible = false
	var muzzle := _gun.find_child("Muzzle", true, false) as Node3D
	if muzzle:
		muzzle.add_child(_flash)
	else:
		_flash.position = Vector3(0, 0.05, -0.8)
		_gun.add_child(_flash)
	for g: GeometryInstance3D in _gun.find_children("*", "GeometryInstance3D", true, false):
		g.visibility_range_end = minf(DRAW_RANGE, 300.0) if g != _flash else DRAW_RANGE


## A MANPADS launcher on the shoulder: the long olive tube, the grip stock with the battery under
## it and the sight frame on the side. One merged mesh, same convention as WeaponModels.
func _manpads_tube() -> Node3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var tube := CylinderMesh.new()
	tube.top_radius = 0.04
	tube.bottom_radius = 0.04
	tube.height = 1.45
	tube.radial_segments = 8
	tube.rings = 1
	st.append_from(tube, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.1, -0.25)))
	var cap := CylinderMesh.new()
	cap.top_radius = 0.06
	cap.bottom_radius = 0.06
	cap.height = 0.08
	cap.radial_segments = 8
	cap.rings = 1
	st.append_from(cap, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.1, -0.95)))
	st.append_from(cap, 0, Transform3D(Basis(Vector3.RIGHT, PI * 0.5), Vector3(0, 0.1, 0.45)))
	for p in [[Vector3(0, -0.02, 0.0), Vector3(0.04, 0.16, 0.06)], [Vector3(0, -0.06, -0.12), Vector3(0.06, 0.08, 0.16)],
			[Vector3(-0.07, 0.16, -0.2), Vector3(0.02, 0.08, 0.1)]]:
		var bm := BoxMesh.new()
		bm.size = p[1]
		st.append_from(bm, 0, Transform3D(Basis.IDENTITY, p[0]))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	mi.material_override = _mat("manpads", Color(0.24, 0.27, 0.18))
	var gun := Node3D.new()
	gun.name = "Weapon_MANPADS"
	gun.add_child(mi)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0.1, -0.98)
	gun.add_child(muzzle)
	return gun


## A plain gun shape for when the weapon models are not in the project: one merged mesh.
func _placeholder_gun() -> Node3D:
	var len := {"machine_gunner": 1.05, "sniper": 1.15, "rpg": 0.95}.get(brain.role, 0.85) as float
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var parts := [
		[Vector3(0, 0.06, -len * 0.35), Vector3(0.05, 0.08, len * 0.7)],      # receiver + barrel
		[Vector3(0, 0.05, 0.2), Vector3(0.045, 0.1, 0.26)],                  # stock
		[Vector3(0, -0.04, 0.0), Vector3(0.035, 0.11, 0.05)],                # grip
		[Vector3(0, -0.03, -0.12), Vector3(0.035, 0.14, 0.07)],              # magazine
	]
	if brain.role == "rpg":
		parts = [[Vector3(0, 0.1, -0.15), Vector3(0.09, 0.09, 1.0)], [Vector3(0, 0.1, -0.72), Vector3(0.14, 0.14, 0.24)],
			[Vector3(0, -0.04, 0.0), Vector3(0.035, 0.11, 0.05)]]
	for p in parts:
		var bm := BoxMesh.new()
		bm.size = p[1]
		st.append_from(bm, 0, Transform3D(Basis.IDENTITY, p[0]))
	var mi := MeshInstance3D.new()
	mi.mesh = st.commit()
	var m := StandardMaterial3D.new()
	m.albedo_color = Color(0.12, 0.12, 0.11)
	m.roughness = 0.6
	mi.material_override = m
	var gun := Node3D.new()
	gun.add_child(mi)
	var muzzle := Marker3D.new()
	muzzle.name = "Muzzle"
	muzzle.position = Vector3(0, 0.06, -len * 0.72)
	gun.add_child(muzzle)
	return gun


func _play(clip: String, blend := 0.2) -> void:
	if clip == _clip:
		return
	_clip = clip
	_anim.play(clip, blend)


## Called every frame by the battlefield. `seat` is the cabin seat transform while riding.
func sync(dt: float, seat: Transform3D, riding: bool) -> void:
	# out of sight (past DRAW_RANGE nothing of him is drawn): only follow the brain now and then
	if not riding and is_inside_tree():
		var cam := get_viewport().get_camera_3d()
		if cam and cam.global_position.distance_squared_to(brain.pos) > FAR_SYNC * FAR_SYNC:
			_far_t -= dt
			if _far_t > 0.0:
				return
			_far_t = 0.25
			global_transform = Transform3D(Basis(Vector3.UP, brain.facing), brain.pos)
			_last_pos = Vector3.INF
			_anim_dt = 0.0
			return
	var speed_scale := 1.0
	var down := false
	if riding:
		global_transform = seat
		_play("Sit", 0.0 if _clip == "" or _clip == "Rope" else 0.25)
		_flash.visible = false
		if _marker:
			_marker.visible = false
		_last_pos = Vector3.INF
	elif brain.state == SoldierBrain.State.WOUNDED:
		down = true
		_flash.visible = false
		if _marker:
			_marker.visible = true
			_marker.material_override = _mat("marker_hurt", Color(1.0, 0.25, 0.2))
			_marker.rotate_y(dt * 4.0)
		if brain.carried_by:
			# over the carrier's right shoulder: legs down his front, head down his back
			var c := brain.carried_by
			var b := Basis(Vector3.UP, c.facing + PI)
			global_transform = Transform3D(b, c.pos + Vector3(0, 0.62, 0) + Basis(Vector3.UP, c.facing) * Vector3(0.22, 0, 0))
			_play("Carried", 0.15)
			_gun.visible = false
		else:
			global_transform = Transform3D(Basis(Vector3.UP, brain.facing), brain.pos)
			if not _was_down:
				_play("Death", 0.1)
			elif _clip == "Death" and not _anim.is_playing():
				_play("Wounded", 0.3)
			elif _clip == "Carried":
				_play("Wounded", 0.3)
	elif brain.state == SoldierBrain.State.SURRENDER:
		# given up: kneeling, weapon on the ground, no marker
		global_transform = Transform3D(Basis(Vector3.UP, brain.facing), brain.pos)
		_play("Crouch", 0.3)
		_flash.visible = false
		if _marker:
			_marker.visible = false
	elif not brain.alive():
		down = true
		global_transform = Transform3D(Basis(Vector3.UP, brain.facing), brain.pos)
		if _clip != "Wounded":
			_play("Death", 0.1)
		_flash.visible = false
		if _marker:
			_marker.visible = false
	else:
		if _marker:
			_marker.material_override = _mat("marker", Color(0.3, 1.0, 0.4))
			_marker.visible = true
			_marker.rotate_y(dt * 2.0)
		# speed from how far the brain actually moved (works for mirrored co-op soldiers too)
		if _last_pos != Vector3.INF and dt > 0.0:
			var v := Vector2(brain.pos.x - _last_pos.x, brain.pos.z - _last_pos.z).length() / dt
			_speed = lerpf(_speed, v, 1.0 - exp(-dt * 8.0))
		_last_pos = brain.pos
		global_transform = Transform3D(Basis(Vector3.UP, brain.facing), brain.pos)
		var clip := "Idle"
		if brain.on_rope:
			clip = "Rope"
		elif brain.state == SoldierBrain.State.IN_VEHICLE:
			clip = "Aim" if brain.is_vehicle_gunner() else "Sit"
		elif brain.state == SoldierBrain.State.TREAT and brain.patient != null and not brain.moving:
			clip = "Treat"
		elif brain.moving and _speed > 0.25:
			if brain.crouched:
				clip = "CrouchWalk"
			elif _speed > RUN_ABOVE:
				clip = "Run"
			else:
				clip = "Walk"
			speed_scale = clampf(_speed / CLIP_SPEED[clip], 0.6, 1.8)
		elif brain.crouched:
			clip = "Crouch"
		elif brain.firing or brain.target != null or brain.state == SoldierBrain.State.ENGAGE:
			clip = "Aim"
		_play(clip)
		_flash.visible = brain.firing and clip in ["Aim", "Crouch", "Walk", "CrouchWalk", "Idle"]
	if _clip != "Carried":
		_gun.visible = brain.state != SoldierBrain.State.SURRENDER
	if _round:
		_round.visible = brain.mag > 0
	_was_down = down
	if _marker and brain is PilotBrain:
		_marker.visible = false          # the player on foot: no marker over his own head
	_animate(dt * speed_scale)


## Steps the animation, less often for soldiers far from the camera.
func _animate(dt: float) -> void:
	_anim_dt += dt
	_frame += 1
	var every := 8
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	if cam:
		var d := cam.global_position.distance_to(global_position)
		if d > DRAW_RANGE:
			return
		for lod in ANIM_LOD:
			if d < lod[0]:
				every = lod[1]
				break
	else:
		every = 1
	if (_frame + brain.id) % every != 0:
		return
	_anim.advance(_anim_dt)
	_anim_dt = 0.0
