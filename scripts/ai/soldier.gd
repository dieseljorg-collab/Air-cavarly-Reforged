class_name Soldier
extends Node3D
## Draws one SoldierBrain with the infantry of 1988 from models/soldiers.glb (built by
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

## Mesh variants per team and role; men of one role with several looks take turns (different face, a pack on the back).
const FRIENDLY_LOOKS := {"rifleman": ["F_Rifleman", "F_Rifleman2"], "medic": ["F_Medic"], "machine_gunner": ["F_Gunner"],
	"sniper": ["F_Sniper"], "rpg": ["F_Rifleman"]}
const ENEMY_LOOKS := {"rifleman": ["E_Rifleman", "E_Rifleman2"], "medic": ["E_Medic"], "machine_gunner": ["E_Gunner"],
	"sniper": ["E_Sniper"], "rpg": ["E_Rocket"]}

## Ground speed (m/s) each moving clip matches at normal playback speed.
const CLIP_SPEED := {"Walk": 1.6, "Run": 3.9, "CrouchWalk": 1.1}
const RUN_ABOVE := 3.0           # m/s: faster than this plays Run instead of Walk
const LOOPED := ["Idle", "Aim", "Walk", "Run", "Crouch", "CrouchWalk", "Sit", "Wounded", "Carried", "Treat", "Rope", "SitLean"]
## One-shot clips drawn while getting in: the jump from the ground to the sill, and sitting down.
const JUMP_IN := 0.45
const LOW_ROOF_BEND := 0.50     # rad more at the waist under a low roof
## Under a low roof on a low bench (the Gazelle's): how far his hips sink below the usual seat, and
## how far his thighs tip up for his boots to stay on the floor.
const LOW_BENCH := 0.12
const LOW_BENCH_KNEES := 0.29
const SIT_DOWN := 0.57
## Longest a man takes from the ground to his seat through a side door.
const CLIMB_TIME := 1.6
## Where he stands before he sits down, in the seat's own frame.
const SEAT_FRONT := Vector3(0, 0, -0.25)
## How far in front of him the rope hangs in the "Rope" clip.
const ROPE_AHEAD := 0.20

## Too small to see past this, so skip drawing it (saves draw calls with many soldiers out).
const DRAW_RANGE := 650.0
# From here on the light version (a fifth of the triangles) is drawn.
const LIGHT_RANGE := 30.0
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
var _bent := 0.0
var _sunk := 0.0                    # 0..1 down on a low bench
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
# getting in: seconds since he left the ground (-1 = seated), the way there in the seat's own frame
var _climb := -1.0
var _climb_from := Vector3.ZERO
var _climb_sill := Vector3.ZERO
var _climb_jump := true
var _climb_short := false
var _climb_t := [0.0, 0.0]        # time to the sill, and from there to the seat
var _climb_way: Array[Vector3] = []    # corners between the sill and the seat (the aisle)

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
	if b.airman != "":
		return "Airman"
	var looks: Dictionary = FRIENDLY_LOOKS if b.team == SoldierBrain.FRIENDLY else ENEMY_LOOKS
	var mine: Array = looks.get(b.role, looks["rifleman"])
	if b.manpads != "":
		mine = [looks["rifleman"][0]]            # the launcher is load enough
	return mine[absi(b.id) % mine.size()]


func _init(b: SoldierBrain) -> void:
	brain = b
	name = "%s_%d" % ["Friendly" if b.team == SoldierBrain.FRIENDLY else "Enemy", b.id]


func _ready() -> void:
	if _scene == null:
		_scene = load(MODEL_PATH)
	_model = (load(Airman.MODEL) as PackedScene).instantiate() if brain.airman != "" else _scene.instantiate()
	_model.rotation.y = PI                       # the glb faces +Z; soldiers face -Z
	add_child(_model)
	variant = look_for(brain)
	for mi: MeshInstance3D in _model.find_children("*", "MeshInstance3D", true, false):
		var far := mi.name == variant + "_Far"
		if mi.name == "AirVisor":
			mi.material_override = Airman.visor()
			mi.visibility_range_end = LIGHT_RANGE
		elif mi.name != variant and not far:
			mi.get_parent().remove_child(mi)
			mi.free()
		else:
			mi.material_override = SoldierLook.of(brain)
			mi.visibility_range_begin = LIGHT_RANGE if far else 0.0
			mi.visibility_range_end = DRAW_RANGE if far else LIGHT_RANGE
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
	if brain.manpads == "stinger":           # its folding antenna grid, the sight and the box under it
		for p in [[Vector3(0.12, 0.14, -0.78), Vector3(0.16, 0.13, 0.012)], [Vector3(0, 0.02, -0.62), Vector3(0.06, 0.1, 0.24)],
				[Vector3(-0.08, 0.19, -0.42), Vector3(0.02, 0.05, 0.34)]]:
			var part := BoxMesh.new()
			part.size = p[1]
			st.append_from(part, 0, Transform3D(Basis.IDENTITY, p[0]))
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


func _clip_length(clip: String) -> float:
	return _anim.get_animation(clip).length if _anim.has_animation(clip) else 0.5


## How he rides: most sit back with the rifle between the knees, some lean forward with it across the lap.
func _sit_clip() -> String:
	return "SitLean" if brain.id % 3 == 1 and brain.state != SoldierBrain.State.IN_VEHICLE else "Sit"


## Just got aboard from the ground: from where he stands, up onto `sill` (a jump, or running up the
## ramp), stooped across the cabin and down into `seat`. `way`: the corners he walks round on the
## way from the sill (a long cabin's aisle). Drawing only.
func climb_in(seat: Transform3D, sill: Vector3, jump: bool, way: Array[Vector3] = []) -> void:
	var to_seat := seat.affine_inverse()
	_climb_from = to_seat * brain.pos
	_climb_sill = to_seat * sill
	_climb_jump = jump
	_climb_t[0] = JUMP_IN if jump else clampf(_climb_from.distance_to(_climb_sill) / 4.0, 0.2, 1.4)
	_climb_t[1] = clampf(_climb_sill.length() / 3.0, 0.15, CLIMB_TIME - JUMP_IN - SIT_DOWN if jump else 1.6)
	_climb_short = _climb_sill.length() < 0.05      # straight into the seat, no room to walk
	_climb_way.clear()
	if not way.is_empty():
		_climb_way.append(_climb_sill)
		for p in way:
			_climb_way.append(to_seat * p)
		_climb_way.append(SEAT_FRONT)
		_climb_t[1] = _way_length() / 3.0
	_climb = 0.0


## Seconds until he sits (0 = seated).
func climb_left() -> float:
	return maxf(0.0, _climb_t[0] + _climb_t[1] + SIT_DOWN - _climb) if _climb >= 0.0 else 0.0


func _way_length() -> float:
	var l := 0.0
	for i in _climb_way.size() - 1:
		l += _climb_way[i].distance_to(_climb_way[i + 1])
	return l


## Where he is after `m` metres of the way from the sill to the seat: [point, direction].
func _along_way(m: float) -> Array:
	for i in _climb_way.size() - 1:
		var a := _climb_way[i]
		var b := _climb_way[i + 1]
		var l := a.distance_to(b)
		if m <= l or i == _climb_way.size() - 2:
			return [a.lerp(b, clampf(m / maxf(l, 0.01), 0.0, 1.0)), b - a]
		m -= l
	return [SEAT_FRONT, Vector3.FORWARD]


## Poses him on his way from the ground to the seat; false once he is sitting.
func _climbing(dt: float, seat: Transform3D) -> bool:
	_climb += dt
	var t0: float = _climb_t[0]
	var t1: float = _climb_t[1]
	var stand := SEAT_FRONT
	var p := Vector3.ZERO
	var yaw := 0.0
	if _climb < t0:
		var k := _climb / t0
		p = _climb_from.lerp(_climb_sill, k)
		if _climb_jump:
			p.y = lerpf(_climb_from.y, _climb_sill.y, smoothstep(0.0, 0.75, k)) + 0.10 * sin(PI * k)
			_play("JumpIn", 0.08)
		else:
			_play("Run", 0.1)
		var d := _climb_sill - _climb_from
		yaw = atan2(-d.x, -d.z)
		if _climb_short:
			yaw = lerp_angle(yaw, 0.0, smoothstep(0.35, 1.0, k))      # turns to sit as he goes in
	elif _climb_short:
		_climb = -1.0
		return false
	elif _climb < t0 + t1:
		p = _climb_sill.lerp(stand, (_climb - t0) / t1)
		var d := stand - _climb_sill
		if not _climb_way.is_empty():
			var w := _along_way((_climb - t0) * 3.0)
			p = w[0]
			d = w[1]
		yaw = atan2(-d.x, -d.z)
		_play("CrouchWalk", 0.12)
	elif _climb < t0 + t1 + SIT_DOWN:
		var k := smoothstep(0.0, 0.55, (_climb - t0 - t1) / SIT_DOWN)
		var d := stand - (_climb_sill if _climb_way.is_empty() else _climb_way[_climb_way.size() - 2])
		p = stand.lerp(Vector3.ZERO, k)
		yaw = lerp_angle(atan2(-d.x, -d.z), 0.0, k)
		_play("SitDown", 0.12)
	else:
		_climb = -1.0
		return false
	global_transform = seat * Transform3D(Basis(Vector3.UP, yaw), p)
	return true


var owed_draw := 0.0                 # time and frames since the last sync (far soldiers skip some)
var skipped := 1

## Called every frame by the battlefield, every third one far away. `seat` is the cabin seat transform while riding.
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
		if _climb >= 0.0 and _climbing(dt, seat):
			speed_scale = {"JumpIn": _clip_length("JumpIn") / JUMP_IN, "CrouchWalk": 2.2, "Run": 1.0}.get(_clip, 1.0)
		else:
			global_transform = seat
			var fresh := _clip != "Sit" and _clip != "SitLean"
			var settled := _clip == "SitDown"
			_play(_sit_clip(), 0.25 if settled or not fresh or _clip == "JumpIn" else 0.0)
			if fresh and not settled:
				_anim.seek(fposmod(brain.id * 1.37, _clip_length(_clip)))      # not all in step
		_flash.visible = false
		if _marker:
			_marker.visible = false
		_last_pos = Vector3.INF
	elif brain.state == SoldierBrain.State.WOUNDED:
		down = true
		_climb = -1.0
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
		_climb = -1.0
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
		var blend := 0.2
		if brain.on_rope:
			clip = "Rope" if brain.rope_grab >= 1.0 else "RopeGrab"
			speed_scale = 1.0 if clip == "Rope" else _clip_length("RopeGrab") / SoldierBrain.ROPE_REACH
			blend = 0.06
			# the rope runs through his gloves, not through him
			global_position += global_basis.z * ROPE_AHEAD * brain.rope_grab
		elif brain.hop >= 0.0:
			clip = "JumpOut"
			blend = 0.08
			speed_scale = _clip_length("JumpOut") / maxf(brain.hop_time, 0.1)
		elif brain.land_left > 0.0:
			clip = "Land"
			blend = 0.05
			speed_scale = _clip_length("Land") / SoldierBrain.LAND_TIME
		elif brain.state == SoldierBrain.State.DISMOUNT and brain.exit_delay > 0.0:
			clip = _sit_clip() if brain.low_seat or brain.exit_delay > _clip_length("StandUp") else "StandUp"
		elif brain.state == SoldierBrain.State.IN_VEHICLE:
			if brain.vehicle and brain.vehicle.perch.has(brain.vehicle_seat):       # on the outside of it
				clip = "Sit"
				global_basis = brain.vehicle.stance * Basis(Vector3.UP, float(brain.vehicle.perch[brain.vehicle_seat][1]))
			elif brain.vehicle and VehicleBrain.KINDS[brain.vehicle.kind].has("gun_x"):       # an open gun's crew
				clip = "Treat" if brain.vehicle_seat == VehicleBrain.GUNNER else "Idle"
			elif brain.vehicle and VehicleBrain.KINDS[brain.vehicle.kind].has("sits"):
				clip = "Sit"
			else:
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
		_play(clip, blend)
		_flash.visible = brain.firing and clip in ["Aim", "Crouch", "Walk", "CrouchWalk", "Idle"]
	if _clip != "Carried":
		_gun.visible = brain.state != SoldierBrain.State.SURRENDER
	if _round:
		_round.visible = brain.mag > 0
	_was_down = down
	if _marker and brain is PilotBrain:
		_marker.visible = false          # the player on foot: no marker over his own head
	_animate(dt * speed_scale)


## Sit where he is and hold it: a passenger nobody calls sync() for.
func sit_still() -> void:
	_play(_sit_clip(), 0.0)
	_anim.advance(brain.id * 1.37)
	_flash.visible = false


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
	every = maxi(every / maxi(skipped, 1), 1)      # already placed less often
	if (_frame + brain.id) % every != 0:
		return
	_anim.advance(_anim_dt)
	_bend(_anim_dt)
	_anim_dt = 0.0


## Under a low cabin roof he folds further forward than the clips do, so his helmet stays inside; he
## straightens up again as he jumps clear.
func _bend(dt: float) -> void:
	var want := 0.0
	if brain.low_roof:
		if _clip in ["CrouchWalk", "StandUp", "SitDown"]:
			want = 1.0
		elif _clip == "JumpOut":
			want = 1.0 - smoothstep(0.25, 0.7, brain.hop / maxf(brain.hop_time, 0.1))
	_bent = move_toward(_bent, want, dt * 6.0)
	if _bent > 0.0:
		_turn_bone("spine", LOW_ROOF_BEND * _bent)
	var sink := brain.low_roof and brain.low_seat and _clip in ["Sit", "SitLean", "SitDown"]
	var tuck := 0.0                 # off that bench he leaves the door in a crouch and stretches his legs outside
	if brain.low_roof and brain.low_seat and _clip == "JumpOut":
		tuck = 1.0 - smoothstep(0.35, 0.75, brain.hop / maxf(brain.hop_time, 0.1))
	_sunk = move_toward(_sunk, 1.0 if sink else 0.0, dt * 4.0)
	if _sunk > 0.0 or tuck > 0.0:
		var hips := _skel.find_bone("hips")
		var up := _skel.get_bone_global_pose(_skel.get_bone_parent(hips)).basis.orthonormalized()
		_skel.set_bone_pose_position(hips, _skel.get_bone_pose_position(hips) + up.inverse() * Vector3(0, -LOW_BENCH * _sunk - 0.42 * tuck, 0))
		for side in ["_L", "_R"]:
			_turn_bone("thigh" + side, -LOW_BENCH_KNEES * _sunk - 1.25 * tuck)
			_turn_bone("shin" + side, LOW_BENCH_KNEES * _sunk + 1.7 * tuck)


## Tips a bone (and all it carries) forward by `angle` round the man's left-right axis, on top of the clip.
func _turn_bone(bone: String, angle: float) -> void:
	var b := _skel.find_bone(bone)
	var up := _skel.get_bone_global_pose(_skel.get_bone_parent(b)).basis.orthonormalized()
	var turn := up.inverse() * Basis(Vector3.RIGHT, angle) * up
	_skel.set_bone_pose_rotation(b, turn.get_rotation_quaternion() * _skel.get_bone_pose_rotation(b))
