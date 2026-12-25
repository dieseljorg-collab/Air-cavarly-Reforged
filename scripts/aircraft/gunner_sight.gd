class_name GunnerSight
extends Node3D
## The gunner's sight camera (the Gazelle's roof camera). Press SIGHT to look through it:
## a steady, zoomable view with a crosshair in the middle. A laser dot sits wherever the
## crosshair points (ground, wall or vehicle), and the missiles fly to that dot.
##
## The view is steadied in world space, so the helicopter rocking in the hover doesn't shake
## it. It can swing up to MAX_REL_YAW either side of the nose; the AI pilot turns the nose
## towards where you look while you are in the sight (Helicopter._read_inputs).
##
## Lives in world space (top_level), as a child of the helicopter so it is freed with it.
## world.gd wires `ground_height` and `ray` (Battlefield.sight_ray).

const ZOOMS := [40.0, 14.0, 5.0]       # field of view per zoom step, degrees
const ZOOM_NAMES := ["1x", "3x", "8x"]
const MAX_RANGE := 5000.0              # how far the laser reaches
const STEP := 25.0                     # ray march step, metres
const MAX_REL_YAW := deg_to_rad(110.0)
const MIN_PITCH := -1.2
const MAX_PITCH := 0.35
const SENSITIVITY := 0.004             # rad per pixel of swipe at the widest zoom

var ground_height: Callable = func(_p: Vector3) -> float: return 0.0
## (from, to) -> [first point on a wall / building / vehicle or Vector3.INF, 1 wall or building /
## 2 vehicle, the vehicle (an object with `pos` and `destroyed`) or null]. Must not hurt anything.
var ray: Callable

var heli: Node3D
var eye := Vector3.ZERO        # model frame
var active := false
var yaw := 0.0                 # world heading of the view (0 = looking -Z)
var pitch := -0.08
var zoom := 0
## Fields of view (degrees) and their names, widest first. The default is a simple 1x/3x/8x; the
## Apache's TADS steps Wide / Medium / Narrow / Zoom as in its symbology (SightDisplay).
var zooms: Array = ZOOMS
var zoom_names: Array = ZOOM_NAMES
## The picture: false = TV (daylight colour), true = FLIR (thermal, white hot).
var flir := false
## Where the laser dot is now (world), or Vector3.INF when it points at the sky.
var point := Vector3.INF
var range_m := 0.0
var on_vehicle := false
## The spot the view stays locked on while you don't swipe, so it doesn't wander as the
## helicopter drifts or the pilot backs off. INF = just hold the angles (sky).
var hold := Vector3.INF
var _aimed := false
var _track: Object = null            # the vehicle the view follows, or null
var _track_offset := Vector3.ZERO
var _under: Object = null            # the vehicle the laser dot is on, or null

var _dot: MeshInstance3D


func setup(h: Node3D, sight_eye: Vector3) -> void:
	heli = h
	eye = sight_eye
	top_level = true
	_dot = MeshInstance3D.new()
	var m := SphereMesh.new()
	m.radius = 0.5
	m.height = 1.0
	m.radial_segments = 10
	m.rings = 5
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Color(1.0, 0.15, 0.1)
	mat.emission_enabled = true
	mat.emission = Color(1.0, 0.1, 0.05)
	mat.emission_energy_multiplier = 6.0
	mat.no_depth_test = true
	m.material = mat
	_dot.mesh = m
	_dot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dot.visible = false
	add_child(_dot)


## Which render layers the laser dot is drawn on (SightDisplay: only its own camera sees it).
func set_dot_layers(l: int) -> void:
	_dot.layers = l


func heli_heading() -> float:
	var f := -heli.global_transform.basis.z
	return atan2(-f.x, -f.z)


## Into the sight, looking where the nose points.
func enter() -> void:
	active = true
	yaw = heli_heading()
	pitch = -0.08
	hold = Vector3.INF
	_aimed = true
	_track = null


func leave() -> void:
	active = false
	_dot.visible = false


func cycle_zoom() -> String:
	zoom = (zoom + 1) % zooms.size()
	return zoom_names[zoom]


func fov() -> float:
	return zooms[zoom]


## Turn the view by a swipe (pixels). Slower when zoomed in, so the crosshair stays steady.
func aim(delta_px: Vector2) -> void:
	if delta_px.length_squared() < 1e-6:
		return
	_aimed = true
	var k := SENSITIVITY * fov() / ZOOMS[0]
	yaw -= delta_px.x * k
	pitch = clampf(pitch - delta_px.y * k, MIN_PITCH, MAX_PITCH)
	_clamp_yaw()


func _clamp_yaw() -> void:
	var h := heli_heading()
	yaw = h + clampf(wrapf(yaw - h, -PI, PI), -MAX_REL_YAW, MAX_REL_YAW)


## Point the view at a world spot (and lock it there).
func look_at_point(p: Vector3) -> void:
	var d := (p - heli.global_transform * eye).normalized()
	yaw = atan2(-d.x, -d.z)
	pitch = clampf(asin(clampf(d.y, -1.0, 1.0)), MIN_PITCH, MAX_PITCH)
	_clamp_yaw()
	hold = p
	_aimed = false
	_track = null
	var hit := cast(p - d * 3.0, d, 6.0)
	if hit[2] != null:
		_track = hit[2]
		_track_offset = p - (_track.get("pos") as Vector3)


func eye_transform() -> Transform3D:
	var b := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, pitch)
	return Transform3D(b, heli.global_transform * eye)


## The sight is stowed but its screen is watched from the gun station: it looks where the gun points.
func follow(dir: Vector3) -> void:
	yaw = atan2(-dir.x, -dir.z)
	pitch = clampf(asin(clampf(dir.normalized().y, -1.0, 1.0)), MIN_PITCH, MAX_PITCH)
	_track = null
	_aimed = false
	hold = Vector3.INF
	_clamp_yaw()
	_lase()


## Find the laser dot for this frame. Call once per frame while active.
func update() -> void:
	if not active or heli == null:
		return
	if _track != null:
		if not is_instance_valid(_track) or bool(_track.get("destroyed")):
			_track = null
		elif not _aimed:
			hold = (_track.get("pos") as Vector3) + _track_offset
	if not _aimed and hold != Vector3.INF:
		var d := (hold - heli.global_transform * eye).normalized()
		yaw = atan2(-d.x, -d.z)
		pitch = clampf(asin(clampf(d.y, -1.0, 1.0)), MIN_PITCH, MAX_PITCH)
	_clamp_yaw()
	var veh := _lase()
	if _aimed:
		hold = point            # lock on the new spot (INF when it points at the sky)
		_aimed = false
		_track = null
		if veh != null:
			_track = veh             # follow the vehicle as it drives
			_track_offset = point - (veh.get("pos") as Vector3)


## Puts the laser dot where the view points; returns the vehicle it is on, or null.
func _lase() -> Object:
	var xf := eye_transform()
	var hit := cast(xf.origin, -xf.basis.z)
	point = hit[0]
	on_vehicle = hit[1]
	var veh: Object = hit[2]
	_under = veh
	range_m = xf.origin.distance_to(point) if point != Vector3.INF else 0.0
	_dot.visible = point != Vector3.INF
	if _dot.visible:
		_dot.global_position = point
		# about the same size on screen whatever the range and zoom
		var s := clampf(range_m * tan(deg_to_rad(fov()) * 0.5) * 0.012, 0.15, 30.0)
		_dot.scale = Vector3.ONE * s
	return veh


## True while the view follows a vehicle.
func tracking() -> bool:
	return _track != null


## The vehicle under the laser dot (an object with `pos` and `destroyed`), or null.
func target() -> Object:
	return _under if active and on_vehicle and is_instance_valid(_under) else null


## Follow a ray from `from` along `dir`: [where it first touches the ground, a wall or a vehicle
## (or INF), true if that is a vehicle, the vehicle or null]. The ground is found by stepping along
## the ray (then halving the last step); walls and vehicles by `ray` up to that point.
func cast(from: Vector3, dir: Vector3, max_range := MAX_RANGE) -> Array:
	dir = dir.normalized()
	var end := from + dir * max_range
	var ground_hit := false
	var a := from
	var d := 0.0
	while d < max_range:
		var step := STEP if d > 200.0 else 5.0
		var b := from + dir * minf(d + step, max_range)
		if b.y <= float(ground_height.call(b)):
			var lo := a
			var hi := b
			for i in 12:
				var mid := (lo + hi) * 0.5
				if mid.y <= float(ground_height.call(mid)):
					hi = mid
				else:
					lo = mid
			end = hi
			ground_hit = true
			break
		a = b
		d += step
	if ray.is_valid():
		var r: Array = ray.call(from, end)
		if r[0] != Vector3.INF:
			return [r[0], int(r[1]) == 2, r[2]]
	return [end, false, null] if ground_hit else [Vector3.INF, false, null]
