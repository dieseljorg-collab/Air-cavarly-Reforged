class_name DoorGunner
extends Node3D
## One door-gun station as a self-contained module: an M134 on its pintle mount and the
## seated gunner who works it, with everything that makes it work (aim limits, spin-up and
## firing, muzzle flash, hands kept on the grips, and the first-person eye).
##
## Ready-made modules: scenes/gunners/door_gunner_left.tscn and door_gunner_right.tscn
## (made from the Black Hawk model by tools/build_gunner_modules.gd). To put gunners on a
## helicopter, either
##   - add a Node3D (or Marker3D) called GunnerMount_L / GunnerMount_R to its model where the
##     gun pivot goes, or
##   - leave the glb's own DoorGun_Mount_L / _R in the model,
## and call DoorGunner.install(model). DoorGuns then finds every DoorGunner under the model.
##
## Node names the module looks for under itself (any suffix):
##   DoorGun_Yaw*      turns the gun left/right (local Y)
##   DoorGun_Pitch*    tilts it up/down (local X), parent of the parts below
##   DoorGun_Barrels*  six-barrel cluster, spins about local Z
##   DoorGun_Flash*    muzzle flash, shown only while firing
##   DoorGunner_Rig*   the seated gunner (a Skeleton3D under it with Head, UpperArm.L ...)

const SCENES := {
	"L": "res://scenes/gunners/door_gunner_left.tscn",
	"R": "res://scenes/gunners/door_gunner_right.tscn",
}
## Beyond this distance from the camera the gunner's body is not re-posed (too small to see).
const POSE_RANGE := 150.0
const ROUNDS_PER_GUN := 3000
const FIRE_RATE := 50.0             # rounds per second (3000 rpm)
const SPIN_UP_TIME := 0.35          # seconds from rest to full barrel speed
const BARREL_REVS := 8.0            # visual barrel revolutions per second at full speed
const AIM_SENSITIVITY := 0.0035     # radians per pixel of swipe
## Gun frame (Godot axes, pitch node): grips sit 0.30 m behind the pivot, 0.075 m up.
const GRIP_L := Vector3(-0.09, 0.075, 0.30)
const GRIP_R := Vector3(0.09, 0.075, 0.30)
const MUZZLE := Vector3(0.0, 0.06, -0.72)
const EYE := Vector3(0.0, 0.30, 0.50)     # eye in the gun's frame when there is no gunner rig
const HEAD_EYE_UP := 0.10                   # eyes above the head bone
const HEAD_EYE_FWD := 0.09                  # and toward the gun
## Render layer the gunner's body moves to while you look through his eyes. Cameras leave it
## out (see FIRST_PERSON_HIDDEN in HeliCamera), so you never see the inside of his head or
## chest; his forearms and hands stay in view on the grips.
const BODY_HIDDEN_LAYER := 1 << 19
## How much of the gun's turn the gunner follows with his chest and head (third-person look).
const CHEST_FOLLOW := 0.45
const HEAD_FOLLOW := 0.35

@export var side := "L"
## The weapon's numbers. The defaults are the M134; configure() sets an M60 or a DShK.
var weapon := "m134"
var fire_rate := FIRE_RATE
## The cartridge (Ballistics.ROUNDS) and its muzzle velocity from this gun's barrel.
var round_id := "762x51"
var muzzle_velocity := 869.0         # M134's 22" barrels
var rounds_per_gun := ROUNDS_PER_GUN
var muzzle := MUZZLE
var spin_up_time := SPIN_UP_TIME
var barrel_revs := BARREL_REVS
var spread := 0.002
## Stowed: swung in along the cabin wall (the cabin door is shut). It cannot fire or aim.
var stowed := false
var stow_yaw := 0.0
var stow_pitch := 0.0                # radians, for a gun too long to lie level
var stow_in := 0.0                   # metres the whole mount is drawn in from the sill first
var _mount_at := Vector3.INF
## The man at the gun: 0 = fit, 1 = wounded (unsteady aim, a hand on the wound), 2 = dead (slumped
## over, the gun hangs). `busy`: he has other work (the front-seater flying for a dead pilot).
var crew_state := 0
var busy := false
var _wound := 0.0                    # 0..1 how far he is into the wounded pose
var _slump := 0.0                    # 0..1 and into the dead one
var _slump_v := 0.0
var _pose_t := 0.0
var _jolt := 0.0
const WOUNDED_SPREAD := 3.0
const WOUNDED_SWAY := 0.014          # rad the barrels wander
var _stow_amount := 0.0
@export var yaw_limits_deg := Vector2(-45.0, 45.0)
@export var pitch_limits_deg := Vector2(-45.0, 15.0)

var yaw_node: Node3D
var pitch_node: Node3D
var barrels: Node3D
var flash: Node3D
var _flash_size := 1.0
var skeleton: Skeleton3D
var body: MeshInstance3D           # the gunner's whole mesh
var fp_arms: MeshInstance3D        # forearms and hands only, shown in first person
var man: CrewMan                   # the man drawn in the simple rig's place (body and fp_arms are then his)
var yaw_base := Quaternion.IDENTITY
var pitch_base := Quaternion.IDENTITY
var barrel_base := Quaternion.IDENTITY
var yaw := 0.0
var pitch := 0.0
var yaw_limits := Vector2(deg_to_rad(-45.0), deg_to_rad(45.0))
var pitch_limits := Vector2(deg_to_rad(-45.0), deg_to_rad(15.0))
var ammo := ROUNDS_PER_GUN
var spin := 0.0                 # 0..1 barrel speed
var spin_phase := 0.0
var shot_timer := 0.0
var firing := false
var shots_fired := 0
var arms := {}                  # "L"/"R" -> [upper, fore, hand] bone ids
var head_bone := -1
var chest_bone := -1
var spine_bone := -1
var first_person := false
## Eye in the yaw node's frame: where the gunner's eyes are with the gun centred. The eye
## turns with the gun (the gunner leans with it) but does not tilt up and down with it, so the
## gun's back end never swings into the view when you aim low.
var eye_in_yaw := Vector3.INF
var eye_pitch_follow := 1.0
## Eye fixed in the model frame (the gunner's head), when the gun is far from him: the Mi-24A's
## nose gun is worked from the front seat by remote linkage. The view still follows the gun.
var fixed_eye := Vector3.INF
var _ready_done := false
var _rng := RandomNumberGenerator.new()


## Puts a gunner module at each mount point of `model`. A mount is a GunnerMount_<side> node,
## or the glb's own DoorGun_Mount_<side> (whose gun and gunner are then replaced by the module).
## Sides that already have a DoorGunner are left alone. Returns the modules it added.
static func install(model: Node3D, sides := ["L", "R"]) -> Array[DoorGunner]:
	var added: Array[DoorGunner] = []
	var have := {}
	for g in model.find_children("*", "DoorGunner", true, false):
		have[(g as DoorGunner).side] = true
	for s: String in sides:
		if have.has(s) or not ResourceLoader.exists(SCENES[s]):
			continue
		var mount := model.find_child("GunnerMount_" + s, true, false) as Node3D
		var at: Transform3D
		if mount:
			at = _in_frame(model, mount)
		else:
			var glb_mount := model.find_child("DoorGun_Mount_" + s, true, false) as Node3D
			if glb_mount == null:
				continue
			at = _in_frame(model, glb_mount)
			_remove_glb_parts(model, s)
		var g := (load(SCENES[s]) as PackedScene).instantiate() as DoorGunner
		g.name = "DoorGunner_" + s
		g.transform = at
		model.add_child(g)
		g.setup()
		added.append(g)
	return added


## Turns the glb's own gun and gunner for one side into a module, in place: the nodes are moved
## under a new DoorGunner at the mount. Used by the module builder, and as a fallback when the
## ready-made scenes are missing.
static func extract(model: Node3D, s: String) -> DoorGunner:
	var glb_mount := model.find_child("DoorGun_Mount_" + s, true, false) as Node3D
	if glb_mount == null:
		return null
	var g := DoorGunner.new()
	g.side = s
	g.name = "DoorGunner_" + s
	g.transform = _in_frame(model, glb_mount)
	var yaw := model.find_child("DoorGun_Yaw_" + s, true, false) as Node3D
	var extras = yaw.get_meta("extras", {}) if yaw else {}
	if extras is Dictionary and extras.has("yaw_min_deg"):
		g.yaw_limits_deg = Vector2(extras["yaw_min_deg"], extras["yaw_max_deg"])
	if extras is Dictionary and extras.has("pitch_min_deg"):
		g.pitch_limits_deg = Vector2(extras["pitch_min_deg"], extras["pitch_max_deg"])
	model.add_child(g)
	for part_name in ["DoorGun_Mount_" + s, "DoorGunner_Rig_" + s]:
		var part := model.find_child(part_name, true, false) as Node3D
		if part:
			var keep := g.transform.affine_inverse() * _in_frame(model, part)
			part.get_parent().remove_child(part)
			g.add_child(part)
			part.transform = keep
	g.setup()
	return g


static func _in_frame(model: Node3D, n: Node3D) -> Transform3D:
	var t := Transform3D.IDENTITY
	var cur: Node = n
	while cur and cur != model:
		if cur is Node3D:
			t = (cur as Node3D).transform * t
		cur = cur.get_parent()
	return t


static func _remove_glb_parts(model: Node3D, s: String) -> void:
	for part_name in ["DoorGun_Mount_" + s, "DoorGunner_Rig_" + s]:
		var part := model.find_child(part_name, true, false)
		if part:
			part.get_parent().remove_child(part)
			part.free()


func _ready() -> void:
	setup()
	if _ready_done and eye_in_yaw == Vector3.INF:
		_pose(true)       # set up out of the tree: the eye needs global transforms


## Finds the parts and gets the station ready. Safe to call more than once.
func setup() -> void:
	if _ready_done:
		return
	yaw_node = find_child("DoorGun_Yaw*", true, false) as Node3D
	pitch_node = find_child("DoorGun_Pitch*", true, false) as Node3D
	barrels = find_child("DoorGun_Barrels*", true, false) as Node3D
	flash = find_child("DoorGun_Flash*", true, false) as Node3D
	var rig := find_child("DoorGunner_Rig*", true, false)
	if rig is Skeleton3D:
		skeleton = rig
	elif rig:
		var sks := rig.find_children("*", "Skeleton3D", true, false)
		skeleton = sks.front() if not sks.is_empty() else null
	if yaw_node == null or pitch_node == null:
		return
	_ready_done = true
	yaw_limits = Vector2(deg_to_rad(yaw_limits_deg.x), deg_to_rad(yaw_limits_deg.y))
	pitch_limits = Vector2(deg_to_rad(pitch_limits_deg.x), deg_to_rad(pitch_limits_deg.y))
	yaw_base = yaw_node.quaternion
	pitch_base = pitch_node.quaternion
	if barrels:
		barrel_base = barrels.quaternion
	if flash:                            # the model's own stars are replaced by Fx's
		flash.get_parent().remove_child(flash)
		flash.queue_free()
	_flash_size = 1.5 * (Fx.calibre(round_id) / 7.62) ** 0.7
	flash = Fx.flash_node(_flash_size, true)
	flash.name = "DoorGun_FlashFx"
	flash.position = muzzle
	flash.visible = false
	pitch_node.add_child(flash)
	if skeleton:
		head_bone = skeleton.find_bone("Head")
		chest_bone = skeleton.find_bone("Chest")
		spine_bone = skeleton.find_bone("Spine")
		for hand in ["L", "R"]:
			var ids := [_bone("UpperArm", hand), _bone("Forearm", hand), _bone("Hand", hand)]
			if not ids.has(-1):
				arms[hand] = ids
		for m in skeleton.find_children("*", "MeshInstance3D", true, false):
			if (m as MeshInstance3D).skin:
				body = m
				break
		if body and fp_arms == null:
			fp_arms = _arms_only_mesh(body)
		if body and body.mesh is ArrayMesh:
			body.mesh = AircraftJoin.one_piece(body.mesh)     # eight materials, one draw call
	if body == null and get_parent():
		# a static (unrigged) gunner mesh beside the gun, like the Gazelle's: still hide it in
		# first person so his head doesn't fill the view
		var ms := get_parent().find_children("DoorGunner_" + side, "MeshInstance3D", true, false)
		if not ms.is_empty():
			body = ms[0]
	if is_inside_tree():
		_pose(true)


func _bone(base: String, hand: String) -> int:
	for n in [base + "." + hand, base + "_" + hand, base + hand]:
		var i := skeleton.find_bone(n)
		if i != -1:
			return i
	return -1


## Use another weapon's numbers: {fire_rate, rounds, muzzle, spread, spin_up, round, velocity}. Works out which
## way the gun swings in to stow along the cabin wall (toward the nose; `stow` {"in", "aft", "pitch_deg"}).
func configure(kind: String, g: Dictionary) -> void:
	weapon = kind
	fire_rate = g.get("fire_rate", fire_rate)
	round_id = g.get("round", round_id)
	muzzle_velocity = g.get("velocity", Ballistics.velocity(round_id))
	rounds_per_gun = g.get("rounds", rounds_per_gun)
	muzzle = g.get("muzzle", muzzle)
	spread = g.get("spread", spread)
	spin_up_time = g.get("spin_up", spin_up_time)
	# per-side aim limits in degrees (the Gazelle's guns stop short of the open door and the HOT)
	var yl: Dictionary = g.get("yaw_limits", {})
	if yl.has(side):
		yaw_limits_deg = yl[side]
		yaw_limits = Vector2(deg_to_rad(yaw_limits_deg.x), deg_to_rad(yaw_limits_deg.y))
	if g.has("pitch_limits"):
		pitch_limits_deg = g["pitch_limits"]
		pitch_limits = Vector2(deg_to_rad(pitch_limits_deg.x), deg_to_rad(pitch_limits_deg.y))
	fixed_eye = g.get("eye", Vector3.INF)
	var st: Dictionary = g.get("stow", {})
	stow_pitch = deg_to_rad(st.get("pitch_deg", 0.0))
	stow_in = st.get("in", 0.0)
	barrel_revs = 0.0 if spin_up_time <= 0.0 else barrel_revs
	ammo = rounds_per_gun
	if yaw_node and is_inside_tree() and get_parent_node_3d():
		var model_inv := get_parent_node_3d().global_transform.affine_inverse()
		var yaw_parent := yaw_node.get_parent_node_3d().global_transform
		var best := -INF
		for a in [deg_to_rad(80.0), deg_to_rad(-80.0)]:
			var t := yaw_parent * Transform3D(Basis(yaw_base * Quaternion(Vector3.UP, a)), yaw_node.position)
			var tip := model_inv * (t * (Transform3D(Basis(pitch_base), pitch_node.position) * Vector3(0, 0, -1.0)))
			if -tip.z > best:
				best = -tip.z
				stow_yaw = a
		if st.get("aft", false):
			stow_yaw = -stow_yaw


func is_ready() -> bool:
	return _ready_done


## Somebody able to fire it.
func manned() -> bool:
	return crew_state < 2 and not busy


## He was hit just now.
func jolt() -> void:
	_jolt = 1.0


## Swipe on screen turns the gun. Swipe right aims right, up aims up.
func aim(delta_px: Vector2) -> void:
	if stowed:
		return
	yaw = clampf(yaw - delta_px.x * AIM_SENSITIVITY, yaw_limits.x, yaw_limits.y)
	pitch = clampf(pitch - delta_px.y * AIM_SENSITIVITY, pitch_limits.x, pitch_limits.y)


func rearm() -> void:
	ammo = rounds_per_gun


## Barrel direction (unit vector, the yaw node's parent frame turned by yaw_base) for the angles
## y / p: what point_at solves for.
func _barrel_dir(y: float, p: float) -> Vector3:
	return Basis(Quaternion(Vector3.UP, y)) * (Basis(pitch_base) * (Basis(Quaternion(Vector3.RIGHT, p)) * Vector3.FORWARD))


## The yaw and pitch that point the barrels along `dir` (world), ignoring the aim limits.
func angles_for(dir: Vector3) -> Vector2:
	var parent := yaw_node.get_parent_node_3d()
	var pb := parent.global_basis.orthonormalized() if parent else Basis.IDENTITY
	var d := (Basis(yaw_base).inverse() * (pb.inverse() * dir)).normalized()
	var y := atan2(-d.x, -d.z)
	var p := asin(clampf(d.y, -1.0, 1.0))
	# pitch_base may lean the gun a little: a few corrections home in on the exact angles
	for i in 4:
		var f := _barrel_dir(y, p)
		y += wrapf(atan2(-d.x, -d.z) - atan2(-f.x, -f.z), -PI, PI)
		p += asin(clampf(d.y, -1.0, 1.0)) - asin(clampf(f.y, -1.0, 1.0))
	return Vector2(wrapf(y, -PI, PI), p)


## Swing the gun towards `dir` (world) at up to `rate` rad/s, inside its limits (the gunner
## sight laying the gun for him). Returns true when `dir` is inside the gun's arc.
func slew_to(dir: Vector3, dt: float, rate: float) -> bool:
	if not _ready_done or stowed:
		return false
	var a := angles_for(dir)
	var inside := a.x >= yaw_limits.x and a.x <= yaw_limits.y and a.y >= pitch_limits.x and a.y <= pitch_limits.y
	yaw = move_toward(yaw, clampf(a.x, yaw_limits.x, yaw_limits.y), rate * dt)
	pitch = move_toward(pitch, clampf(a.y, pitch_limits.x, pitch_limits.y), rate * dt)
	return inside


## Where the barrels point now (world).
func barrel_dir() -> Vector3:
	var parent := yaw_node.get_parent_node_3d()
	var pb := parent.global_basis.orthonormalized() if parent else Basis.IDENTITY
	return (pb * (Basis(yaw_base) * _barrel_dir(yaw, pitch))).normalized()


## Where the rounds leave the gun (world), with the gun at its current angles.
func muzzle_point() -> Vector3:
	var parent := yaw_node.get_parent_node_3d()
	var pt := parent.global_transform if parent else Transform3D.IDENTITY
	var yt := Transform3D(Basis(yaw_base * Quaternion(Vector3.UP, yaw)), yaw_node.position)
	var ptt := Transform3D(Basis(pitch_base * Quaternion(Vector3.RIGHT, pitch)), pitch_node.position)
	return pt * (yt * (ptt * muzzle))


## Looking through the gunner's eyes (or not). In first person his body goes to
## BODY_HIDDEN_LAYER and only his forearms and hands are drawn.
func set_first_person(on: bool) -> void:
	first_person = on
	if body:
		body.layers = BODY_HIDDEN_LAYER if on else 1
	if fp_arms:
		fp_arms.visible = on


## First person through the gunner's eyes, looking along the barrels.
func eye_transform() -> Transform3D:
	var t := pitch_node.global_transform.orthonormalized()
	if fixed_eye != Vector3.INF and get_parent_node_3d():
		return Transform3D(t.basis, get_parent_node_3d().global_transform * fixed_eye)
	if eye_in_yaw != Vector3.INF:
		var rest := Transform3D(Basis(pitch_base), pitch_node.position)
		var follow := Transform3D(Basis(pitch_base * Quaternion(Vector3.RIGHT, pitch * eye_pitch_follow)), pitch_node.position)
		return Transform3D(t.basis, yaw_node.global_transform * (follow * (rest.affine_inverse() * eye_in_yaw)))
	return Transform3D(t.basis, t * EYE)


## Advance spin-up, firing, barrels, flash and the gunner's pose. `trigger` is whether this
## gun's trigger is held; heli_vel is the aircraft's velocity so the rounds leave with it.
func update(dt: float, trigger: bool, heli_vel: Vector3, bullets: Bullets) -> void:
	if not _ready_done or not is_inside_tree():
		return
	firing = trigger and ammo > 0
	firing = firing and not stowed and _stow_amount < 0.01 and manned()
	_pose_t += dt
	_jolt = move_toward(_jolt, 0.0, dt / 0.45)
	_wound = move_toward(_wound, 1.0 if crew_state == 1 else 0.0, dt / 0.5)
	if crew_state == 2:                  # sinks back from the gun, bounces a little; the muzzle drops
		_slump_v += ((1.0 - _slump) * 22.0 - _slump_v * 5.0) * minf(dt, 0.05)
		_slump = clampf(_slump + _slump_v * minf(dt, 0.05), 0.0, 1.15)
		if not stowed:
			pitch = move_toward(pitch, maxf(pitch_limits.x, -0.22), dt * 0.4)
	else:
		_slump = move_toward(_slump, 0.0, dt / 0.5)
		_slump_v = 0.0
	var sway := Vector2(sin(_pose_t * 2.3) + 0.5 * sin(_pose_t * 5.1), sin(_pose_t * 1.7 + 1.0) + 0.5 * sin(_pose_t * 4.3)) \
			* WOUNDED_SWAY * _wound
	if spin_up_time <= 0.0:
		spin = 1.0 if firing else 0.0
	else:
		spin = move_toward(spin, 1.0 if firing else 0.0, dt / (spin_up_time if firing else 1.2))
	spin_phase = fposmod(spin_phase + spin * barrel_revs * dt, 1.0)
	_stow_amount = move_toward(_stow_amount, 1.0 if stowed else 0.0, dt / 1.2)
	var k := smoothstep(0.0, 1.0, _stow_amount)
	yaw_node.quaternion = yaw_base * Quaternion(Vector3.UP, lerpf(yaw + sway.x, stow_yaw, k))
	pitch_node.quaternion = pitch_base * Quaternion(Vector3.RIGHT, lerpf(pitch + sway.y, stow_pitch, k))
	if stow_in > 0.0:
		var mount := yaw_node.get_parent_node_3d()
		if _mount_at == Vector3.INF:
			_mount_at = mount.position
		mount.position = _mount_at + mount.basis.z * stow_in * k
	if barrels:
		barrels.quaternion = barrel_base * Quaternion(Vector3.BACK, spin_phase * TAU)

	var shooting := firing and spin > 0.98
	if shooting:
		shot_timer += dt
		var at := pitch_node.global_transform * muzzle
		var dir := -pitch_node.global_basis.z.normalized()
		while shot_timer >= 1.0 / fire_rate and ammo > 0:
			shot_timer -= 1.0 / fire_rate
			ammo -= 1
			shots_fired += 1
			if bullets:
				# about 2 mils of dispersion, like a pintle-mounted minigun
				var wide := spread * (WOUNDED_SPREAD if crew_state == 1 else 1.0)
				var off := Vector3(_rng.randfn(0.0, wide), _rng.randfn(0.0, wide), _rng.randfn(0.0, wide))
				bullets.fire(at, (dir + off).normalized(), heli_vel, shots_fired % 5 == 0, round_id, muzzle_velocity)
	else:
		shot_timer = 0.0
	if flash:
		flash.visible = shooting and _rng.randf() > 0.25
		if flash.visible:
			flash.scale = Vector3.ONE * _flash_size * _rng.randf_range(0.75, 1.15)
	# the gunner's arms and head (an IK per arm): not worth it where nobody can make him out
	var cam := get_viewport().get_camera_3d()
	if cam == null or cam.global_position.distance_squared_to(pitch_node.global_position) < POSE_RANGE * POSE_RANGE:
		_pose(false)
		if man:
			man.update(dt, Vector3.UP)


## The gunner's pose: chest and head turn with the gun, hands stay on the grips.
## `rest_eye` also records where his eyes are with the gun centred.
func _pose(rest_eye: bool) -> void:
	if rest_eye:
		yaw_node.quaternion = yaw_base
		pitch_node.quaternion = pitch_base
	if skeleton == null:
		return
	var sk := skeleton
	for b in [chest_bone, head_bone, spine_bone]:
		if b >= 0:
			sk.set_bone_pose_rotation(b, sk.get_bone_rest(b).basis.get_rotation_quaternion())
	if rest_eye and head_bone >= 0:
		var head := sk.global_transform * sk.get_bone_global_pose(head_bone).origin
		var t := pitch_node.global_transform.orthonormalized()
		var fwd := -t.basis.z
		var flat := Vector3(fwd.x, 0.0, fwd.z).normalized() if Vector2(fwd.x, fwd.z).length() > 0.01 else fwd
		var eye := head + t.basis.y.normalized() * HEAD_EYE_UP + flat * HEAD_EYE_FWD
		eye_in_yaw = yaw_node.global_transform.affine_inverse() * eye
	# turn about the gun's yaw axis and tilt about its pitch axis, in skeleton space
	var to_sk := sk.global_transform.affine_inverse().basis
	var up_axis := (to_sk * yaw_node.get_parent_node_3d().global_basis.y).normalized() \
			if yaw_node.get_parent_node_3d() else Vector3.UP
	var side_axis := (to_sk * yaw_node.global_basis.x).normalized()
	var follow := 1.0 - clampf(_slump, 0.0, 1.0)
	if not rest_eye and _hurt() > 0.0:
		_bend_hurt(up_axis, side_axis)
	_turn_bone(chest_bone, Basis(up_axis, yaw * CHEST_FOLLOW * follow) * Basis(side_axis, pitch * CHEST_FOLLOW * 0.5 * follow))
	_turn_bone(head_bone, Basis(up_axis, yaw * HEAD_FOLLOW * follow) * Basis(side_axis, pitch * HEAD_FOLLOW * follow))
	_pose_arms()


func _hurt() -> float:
	return maxf(maxf(_wound, _slump), _jolt)


## Wounded: hunched over, breathing hard, a stab of pain now and then. Dead: sunk back from
## the gun and to the side in his straps, chin on his chest. A hit throws him back first.
func _bend_hurt(up_axis: Vector3, side_axis: Vector3) -> void:
	var pain := pow(maxf(0.0, sin(_pose_t * 1.3)), 24.0)
	var breath := sin(_pose_t * 3.1)
	var jerk := sin(_jolt * PI) * 0.35
	var fwd := _slump * 0.30 - _wound * (0.16 + 0.02 * breath + 0.08 * pain) + jerk
	var roll := -_slump * 0.34 - _wound * 0.08
	var ahead := up_axis.cross(side_axis).normalized()
	_turn_bone(spine_bone, Basis(ahead, roll) * Basis(side_axis, fwd))
	_turn_bone(chest_bone, Basis(ahead, roll * 0.4) * Basis(side_axis, fwd * 0.6 - _slump * 0.40))
	_turn_bone(head_bone, Basis(ahead, roll * 0.5) * Basis(side_axis, -_slump * 0.8 - _wound * (0.25 + 0.2 * pain)))


## Where a hurt man's hand goes instead of the grip (skeleton space).
func _hurt_hand(hand: String, grip: Vector3, shoulder: Vector3) -> Vector3:
	var sk := skeleton
	var to_sk := sk.global_transform.affine_inverse().basis
	var up := (to_sk * yaw_node.get_parent_node_3d().global_basis.y).normalized()
	var fwd := (to_sk * -(yaw_node.get_parent_node_3d().global_basis * Basis(yaw_base)).z).normalized()
	var out := grip
	if _wound > 0.0 and hand == "L" and not first_person:
		var chest := sk.get_bone_global_pose(chest_bone).origin if chest_bone >= 0 else shoulder
		out = out.lerp(chest + fwd * 0.17 - up * 0.10, smoothstep(0.0, 1.0, _wound))
	if _slump > 0.0:
		out = out.lerp(shoulder - up * 0.52 + fwd * 0.10, clampf(_slump, 0.0, 1.0))
	return out


## Rotate a bone by `rot` (skeleton space) on top of its rest pose.
func _turn_bone(b: int, rot: Basis) -> void:
	if b < 0:
		return
	var sk := skeleton
	var parent := sk.get_bone_parent(b)
	var pb := sk.get_bone_global_pose(parent).basis if parent != -1 else Basis.IDENTITY
	var g := rot * sk.get_bone_global_pose(b).basis
	sk.set_bone_pose_rotation(b, (pb.inverse() * g).get_rotation_quaternion())


## Keep the gunner's hands on the grips: a two-bone IK per arm that keeps the elbow bent
## the way the rest pose bends it.
func _pose_arms() -> void:
	var sk := skeleton
	if arms.is_empty():
		return
	var to_sk := sk.global_transform.affine_inverse()
	for hand in arms:
		var ids: Array = arms[hand]
		var upper: int = ids[0]
		var fore: int = ids[1]
		var hnd: int = ids[2]
		sk.set_bone_pose_rotation(upper, sk.get_bone_rest(upper).basis.get_rotation_quaternion())
		sk.set_bone_pose_rotation(fore, sk.get_bone_rest(fore).basis.get_rotation_quaternion())
		var grip := GRIP_L if hand == "L" else GRIP_R
		var target := to_sk * (pitch_node.global_transform * grip)
		var gu := sk.get_bone_global_pose(upper)
		var gf := sk.get_bone_global_pose(fore)
		var gh := sk.get_bone_global_pose(hnd)
		var s := gu.origin
		if _wound > 0.0 or _slump > 0.0:
			target = _hurt_hand(hand, target, s)
		var e0 := gf.origin
		var h0 := gh.origin
		var a := s.distance_to(e0)
		var b := e0.distance_to(h0)
		var to_t := target - s
		var dist := clampf(to_t.length(), 0.01, a + b - 0.001)
		var dir := to_t.normalized()
		var bend := (e0 - s) - dir * (e0 - s).dot(dir)
		if bend.length() < 0.0001:
			bend = Vector3.DOWN
		bend = bend.normalized()
		var x := (a * a - b * b + dist * dist) / (2.0 * dist)
		var hgt := sqrt(maxf(a * a - x * x, 0.0))
		var elbow := s + dir * x + bend * hgt
		# upper arm
		var q1 := _arc(e0 - s, elbow - s)
		var parent_u := sk.get_bone_parent(upper)
		var pb := sk.get_bone_global_pose(parent_u).basis if parent_u != -1 else Basis.IDENTITY
		var new_u := Basis(q1) * gu.basis
		sk.set_bone_pose_rotation(upper, (pb.inverse() * new_u).get_rotation_quaternion())
		# forearm
		gf = sk.get_bone_global_pose(fore)
		gh = sk.get_bone_global_pose(hnd)
		var q2 := _arc(gh.origin - gf.origin, s + dir * dist - gf.origin)
		var new_f := Basis(q2) * gf.basis
		var gu2 := sk.get_bone_global_pose(upper)
		sk.set_bone_pose_rotation(fore, (gu2.basis.inverse() * new_f).get_rotation_quaternion())


func _arc(from: Vector3, to: Vector3) -> Quaternion:
	if from.length() < 1e-6 or to.length() < 1e-6:
		return Quaternion.IDENTITY
	var f := from.normalized()
	var t := to.normalized()
	if f.dot(t) > 0.999999:
		return Quaternion.IDENTITY
	return Quaternion(f, t)


## A copy of the gunner's mesh with only the triangles skinned to the forearms and hands, on
## the same skeleton, for the first-person view. Hidden until set_first_person(true).
func _arms_only_mesh(src: MeshInstance3D) -> MeshInstance3D:
	var keep := {}
	for i in skeleton.get_bone_count():
		var n := skeleton.get_bone_name(i)
		if n.begins_with("Forearm") or n.begins_with("Hand"):
			keep[i] = true
	if keep.is_empty() or not (src.mesh is ArrayMesh):
		return null
	# skin bind index -> skeleton bone
	var bind_bone := {}
	for i in src.skin.get_bind_count():
		var bone := src.skin.get_bind_bone(i)
		if bone < 0:
			bone = skeleton.find_bone(src.skin.get_bind_name(i))
		bind_bone[i] = bone
	var out := ArrayMesh.new()
	var src_mesh := src.mesh as ArrayMesh
	for si in src_mesh.get_surface_count():
		var arr := src_mesh.surface_get_arrays(si)
		var bones: PackedInt32Array = arr[Mesh.ARRAY_BONES] if arr[Mesh.ARRAY_BONES] != null else PackedInt32Array()
		var weights: PackedFloat32Array = arr[Mesh.ARRAY_WEIGHTS] if arr[Mesh.ARRAY_WEIGHTS] != null else PackedFloat32Array()
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		if bones.is_empty() or verts.is_empty():
			continue
		var per := bones.size() / verts.size()
		var vkeep := PackedByteArray()
		vkeep.resize(verts.size())
		for v in verts.size():
			var best := 0
			for k in per:
				if weights[v * per + k] > weights[v * per + best]:
					best = k
			vkeep[v] = 1 if keep.has(bind_bone.get(bones[v * per + best], -1)) else 0
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			idx.resize(verts.size())
			for v in verts.size():
				idx[v] = v
		var new_idx := PackedInt32Array()
		for t in range(0, idx.size() - 2, 3):
			if vkeep[idx[t]] and vkeep[idx[t + 1]] and vkeep[idx[t + 2]]:
				new_idx.append_array([idx[t], idx[t + 1], idx[t + 2]])
		if new_idx.is_empty():
			continue
		arr[Mesh.ARRAY_INDEX] = new_idx
		var flags := src_mesh.surface_get_format(si) & ~Mesh.ARRAY_FORMAT_INDEX
		flags = flags & (Mesh.ARRAY_FLAG_USE_8_BONE_WEIGHTS | Mesh.ARRAY_FLAG_USE_DYNAMIC_UPDATE)
		out.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr, [], {}, flags)
		var mat := src.get_active_material(si)
		out.surface_set_material(out.get_surface_count() - 1, mat)
	if out.get_surface_count() == 0:
		return null
	var mi := MeshInstance3D.new()
	mi.name = "FirstPersonArms"
	mi.mesh = out
	mi.skin = src.skin
	mi.transform = src.transform
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.visible = false
	src.get_parent().add_child(mi)
	mi.skeleton = mi.get_path_to(skeleton)
	return mi
