class_name MarineCamera
extends EvadeCamera
## The Marine's view (MarineDirector). On foot it is the downed pilot's camera (EvadeCamera):
## first person by default, VIEW for over the shoulder. Aboard the aircraft:
##   - first person from his place in the cabin door, looking out (dragging looks round; the
##     view turns with the aircraft, as it would for a man sitting in it),
##   - at a door gun: along the barrels from the gunner's place (dragging swings the gun),
##   - VIEW: from outside, behind the aircraft.
## The marksman's ZOOM narrows the view.

var director: MarineDirector
## Looking round in the cabin, relative to the aircraft (radians, 0 = the nose).
var rel_yaw := -PI * 0.5
var rel_pitch := -0.12
var _zoom_fov := 70.0


func _process(dt: float) -> void:
	var m := director.marine if director else null
	var want_fov := 70.0 if first_person else 62.0
	if m and m.aiming:
		want_fov = 24.0 if m.class_id == "marksman" else 46.0
	_zoom_fov = lerpf(_zoom_fov, want_fov, 1.0 - exp(-dt * 10.0)) if dt > 0.0 else want_fov
	if director and director.aboard():
		var h := director.heli
		if director.on_gun != "":
			_gun_view(dt, h)
		elif first_person:
			_seat_view(dt, h)
		else:
			_chase_view(dt, h)
		return
	if aircraft != null:
		aircraft = null
	_place(dt)
	fov = _zoom_fov
	if _gun:
		_gun.visible = first_person and brain != null and brain.state != SoldierBrain.State.WOUNDED and not _scoped()
		_aim_gun(dt)


## In the door: the eye sits by the door sill, the view in the aircraft's frame.
func _seat_view(dt: float, h: Helicopter) -> void:
	var d := controls.take_look_delta() if controls else Vector2.ZERO
	rel_yaw -= d.x * SENS * (_zoom_fov / 70.0)
	rel_pitch = clampf(rel_pitch - d.y * SENS * (_zoom_fov / 70.0), -1.3, 0.9)
	var x := h.global_transform
	global_position = x * director.door_eye()
	global_basis = x.basis * Basis(Vector3.UP, rel_yaw) * Basis(Vector3.RIGHT, rel_pitch)
	fov = _zoom_fov
	near = 0.05
	_hide_body(true)
	if _gun:
		_gun.visible = not _scoped()
		_gun.position = GUN_AT
		_aim_gun(dt)
		_flash.visible = brain != null and brain.firing
	yaw = _world_yaw()
	pitch = rel_pitch


## At the door gun: the gun's own eye; drags swing the gun (DoorGuns.aim).
func _gun_view(_dt: float, h: Helicopter) -> void:
	var d := controls.take_look_delta() if controls else Vector2.ZERO
	if d != Vector2.ZERO:
		h.guns.aim(d)
	global_transform = h.guns.eye_transform()
	fov = 70.0
	near = 0.05
	_hide_body(true)
	if _gun:
		_gun.visible = false
	yaw = _world_yaw()


## VIEW from outside while aboard: behind and above the aircraft, dragging orbits.
func _chase_view(dt: float, h: Helicopter) -> void:
	var d := controls.take_look_delta() if controls else Vector2.ZERO
	yaw -= d.x * SENS
	pitch = clampf(pitch - d.y * SENS, -1.0, 0.5)
	var t := h.global_transform
	var hy := atan2(-(-t.basis.z).x, -(-t.basis.z).z)
	var a := hy + yaw
	var dir := Vector3(sin(a), 0.0, cos(a)) * cos(pitch) + Vector3(0, -sin(pitch), 0)
	var focus := t.origin + Vector3(0, 2.0, 0)
	var pos := focus + dir * 22.0 + Vector3(0, 4.0, 0)
	if ground.is_valid():
		pos.y = maxf(pos.y, float(ground.call(pos)) + 1.5)
	global_position = global_position.lerp(pos, 1.0 - exp(-dt * 8.0)) if dt > 0.0 and global_position.distance_to(pos) < 60.0 else pos
	look_at(focus, Vector3.UP)
	fov = 62.0
	near = 0.1
	_hide_body(false)
	if _gun:
		_gun.visible = false


## Aiming down the sights: the rifle comes in under the middle of the view, the red dot on top
## of the sight where you look (MarineControls draws the dot).
const GUN_AIMED := Vector3(0.0, -0.15, -0.34)
var _aim_k := 0.0

func _aim_gun(dt: float) -> void:
	var m := director.marine if director else null
	var want := 1.0 if m and m.aiming else 0.0
	_aim_k = move_toward(_aim_k, want, dt * 6.0) if dt > 0.0 else want
	_gun.position = _gun.position.lerp(GUN_AIMED, _aim_k)


func _scoped() -> bool:
	var m := director.marine if director else null
	return m != null and m.aiming and m.class_id == "marksman" and _aim_k > 0.9


## Which way the camera looks, as a yaw in the world (0 = -Z).
func _world_yaw() -> float:
	var f := -global_basis.z
	return atan2(-f.x, -f.z)


## Out of the aircraft: carry on from where the cabin view looked.
func leave_aircraft() -> void:
	yaw = _world_yaw()
	pitch = clampf(rel_pitch, -0.6, 0.4)
	_apply_view()
