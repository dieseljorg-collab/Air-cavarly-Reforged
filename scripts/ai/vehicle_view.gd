class_name VehicleView
extends Node3D
## Draws a VehicleBrain with its model (models/vehicles/<kind>.glb, built by
## tools/vehicles/build_vehicles.gd): gun truck, M-ATV and pickup technical; or by
## tools/vehicles/import_sketchfab.py: the T-72M1 and Scud launcher; or by
## tools/shilka/build_zsu234.py: the ZSU-23-4; or by tools/coldwar/build.py: the 1988 vehicles, whose
## tracks run (track.gdshader) and which have a driver's place inside ("Open") that shows in place of
## the closed hatch, dark windows and canvas flap ("Shut") while the player sits there: open_up().
## The body follows the slope, the wheels turn, the turret follows the gunner and the gun lifts
## toward his target, a muzzle flash shows while he fires, and a destroyed vehicle becomes a
## burnt-out wreck.
##
## Each model is about 3-5k triangles in one body mesh (2 materials) plus the turret, gun and
## wheels, all sharing one small palette texture, so a vehicle costs ~10-20 draw calls.

const WHEEL_RADIUS := {"gun_truck": 0.47, "matv": 0.59, "technical": 0.365, "t72": 0.38, "scud": 0.8, "m1a1": 0.3175, "zsu234": 0.335}      # the others are measured
## How far up a gun points at an aircraft (rad), where it isn't the usual 0.6.
const MAX_ELEVATION := {"zu23": 1.45, "zsu234": 1.45, "bmp2": 1.29, "m2": 1.03, "m113": 0.9, "m167": 1.1, "leo2": 0.35, "marder": 1.0, "gepard": 1.45, "sa8": 0.35, "t64b": 0.24, "leo1": 0.35, "t62": 0.28, "bmp1": 0.52, "m109": 0.9, "akatsiya": 0.9}
const TRACK_SHADER := preload("res://scripts/ai/track.gdshader")
## A tank gun or howitzer firing rocks the vehicle back this far (rad) for about half a second.
const KICK := 0.022
## A searching radar dish turns this fast (rad/s).
const SWEEP := 1.3
## These have a second radar on the turret that follows the aircraft: the big one never stops going round.
const TWO_RADARS := ["gepard", "sa8"]

var v: VehicleBrain
var turret: Node3D:
	get: return _turret
var gun: Node3D:
	get: return _gun
var _model: Node3D
var _turret: Node3D
var _gun: Node3D
var _radar: Node3D                   # the dish's mount on the turret (turns), with the dish in it (tilts)
var _dish: Node3D
var _wheels: Array[Node3D] = []
var _wheel_r := 0.45                 # the road wheels'
var _wheel_rs := PackedFloat32Array()    # each wheel's
var _run := 0.0                      # metres driven
var _track: ShaderMaterial           # both tracks, where the model has them
var _track_run := Vector2.ZERO       # metres each has run: left, right
var _track_heading := INF
var _shoe := 0.15                    # length of one shoe
var _shot_seen := -INF
var _kick := 0.0
var _wrecked := false
var _open: Node3D                    # what only the player inside sees
var _shut: Node3D                    # and what it stands in for
var _flash: MeshInstance3D
var _dust_t := 0.0
var _dust_side := 1.0

static var _models := {}             # kind -> PackedScene (or null when missing)
static var _mats := {}
static var _shoes := {}              # kind -> length of a track shoe


static func _mat(key: String, col: Color, emissive := false) -> StandardMaterial3D:
	if not _mats.has(key):
		var m := StandardMaterial3D.new()
		m.albedo_color = col
		if emissive:
			m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		_mats[key] = m
	return _mats[key]


static func model_scene(kind: String) -> PackedScene:
	if not _models.has(kind):
		var path := "res://models/vehicles/%s.glb" % kind
		_models[kind] = load(path) if ResourceLoader.exists(path) else null
	return _models[kind]


func _init(p_v: VehicleBrain) -> void:
	v = p_v
	name = "%s_%d" % [v.kind, v.id]


func _ready() -> void:
	_wheel_r = float(WHEEL_RADIUS.get(v.kind, 0.45))
	var scene := model_scene(v.kind)
	if scene:
		_model = scene.instantiate()
	else:
		_model = _placeholder()
	add_child(_model)
	_turret = _model.find_child("Turret", true, false) as Node3D
	_gun = _model.find_child("Gun", true, false) as Node3D
	_radar = _model.find_child("Radar", true, false) as Node3D
	_dish = _model.find_child("Dish", true, false) as Node3D
	_open = _model.find_child("Open", true, false) as Node3D
	_shut = _model.find_child("Shut", true, false) as Node3D
	open_up(false)
	if Winter.on:
		WinterPaint.whitewash(_model, v.kind)
	for c in _model.get_children():
		if c.name.begins_with("Wheel_"):
			_wheels.append(c)
			_wheel_rs.append(_wheel_r if WHEEL_RADIUS.has(v.kind) or not c is MeshInstance3D else (c as MeshInstance3D).get_aabb().size.y * 0.5)
	if not WHEEL_RADIUS.has(v.kind) and not _wheels.is_empty():
		_wheel_r = _wheel_rs[0]
	var track := _model.get_node_or_null("Track") as MeshInstance3D
	if track:
		_set_up_track(track)
	# the flash of a machine gun or autocannon; a tank gun's is Fx.cannon
	_flash = Fx.flash_node(1.2 * (Fx.calibre(String(v.stat("gun_round"))) / 7.62) ** 0.6 if v.cannon().is_empty() else 2.5)
	_flash.visible = false
	var muzzle := _model.find_child("Muzzle", true, false) as Node3D
	(muzzle if muzzle else self).add_child(_flash)


## The player sits in the driver's place, the cab or under the canvas: hatch open, inside shown.
func open_up(on: bool) -> void:
	on = on and not _wrecked
	if _open and _open.visible != on:
		_open.visible = on
		if _shut:
			_shut.visible = not on


## A box with a turret, for a kind without a model.
func _placeholder() -> Node3D:
	var root := Node3D.new()
	var L := float(v.stat("length"))
	var W := float(v.stat("width"))
	var H := float(v.stat("height"))
	var body := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = Vector3(W, H * 0.6, L)
	body.mesh = bm
	body.position.y = H * 0.5
	body.material_override = _mat("placeholder", Color(0.5, 0.48, 0.4))
	root.add_child(body)
	var t := Node3D.new()
	t.name = "Turret"
	t.position = Vector3(0, H * 0.85, float(v.stat("gun_z")))
	root.add_child(t)
	var g := Node3D.new()
	g.name = "Gun"
	t.add_child(g)
	var m := Node3D.new()
	m.name = "Muzzle"
	m.position = Vector3(0, 0, -1.2)
	g.add_child(m)
	return root


## A vehicle standing still keeps its place on the slope; beyond this from the camera its gun
## is too small to see it turn.
const IDLE_RANGE := 1200.0
var _placed := Vector4(INF, INF, INF, INF)      # position and heading as last laid on the ground


## In the air under a helicopter: SlingOps puts it where it hangs.
func hang(xf: Transform3D) -> void:
	_placed = Vector4(INF, INF, INF, INF)
	global_transform = xf


func sync(dt: float) -> void:
	if v.slung:
		_sync_parts(dt)
		return
	var here := Vector4(v.pos.x, v.pos.y, v.pos.z, v.heading)
	if here == _placed:
		if _wrecked:
			return
		if not v.destroyed:
			var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
			if cam and cam.global_position.distance_squared_to(v.pos) > IDLE_RANGE * IDLE_RANGE:
				_flash.visible = false
				return
	else:
		_placed = here
		_lay_on_slope()
	_sync_parts(dt)


func _lay_on_slope() -> void:
	# sit on the slope: pitch and roll from the ground under the wheels
	var f := v.forward()
	var r := v.right()
	var L := float(v.stat("length")) * 0.35
	var W := float(v.stat("width")) * 0.45
	var front := CombatMath.ground_y(v.pos.x + f.x * L, v.pos.z + f.z * L)
	var back := CombatMath.ground_y(v.pos.x - f.x * L, v.pos.z - f.z * L)
	var left := CombatMath.ground_y(v.pos.x - r.x * W, v.pos.z - r.z * W)
	var rt := CombatMath.ground_y(v.pos.x + r.x * W, v.pos.z + r.z * W)
	var pitch := atan2(front - back, L * 2.0)
	var roll := atan2(left - rt, W * 2.0)
	v.stance = Basis(Vector3.UP, v.heading) * Basis(Vector3.RIGHT, pitch) * Basis(Vector3.FORWARD, roll)
	global_transform = Transform3D(v.stance, v.pos)


func _sync_parts(dt: float) -> void:
	if _wrecked:
		return
	if v.speed != 0.0:
		_run += v.speed * dt
		for i in _wheels.size():
			_wheels[i].rotation.x = wrapf(-_run / _wheel_rs[i], -TAU, TAU)
	if _track:
		_run_track(dt)
	_rock(dt)
	var g := v.gunner()
	if v.lay != Vector2.INF:
		# GroundFire has the gun: cranked round and up at a steady rate (or the player: VehicleRide)
		var slew := (v.lay_rate if v.lay_rate > 0.0 else GroundFire.SLEW) * dt
		if _turret:
			_turret.rotation.y = rotate_toward(_turret.rotation.y, wrapf(v.lay.x - v.heading, -PI, PI), slew)
		if _gun:
			_gun.rotation.x = move_toward(_gun.rotation.x, v.lay.y, slew)
	elif (v.drill or not v.armed()) and _turret:
		# a launcher goes back to rest between missions
		_turret.rotation.y = rotate_toward(_turret.rotation.y, 0.0, GroundFire.SLEW * dt)
		if _gun:
			_gun.rotation.x = move_toward(_gun.rotation.x, 0.0, GroundFire.SLEW * dt)
	elif g and g.state == SoldierBrain.State.IN_VEHICLE:
		var k := 1.0 - exp(-dt * (4.0 if v.enclosed() else 8.0))     # a hand-cranked turret is slower
		if _turret:
			_turret.rotation.y = lerp_angle(_turret.rotation.y, wrapf(g.facing - v.heading, -PI, PI), k)
		if _gun:
			var elev := 0.0
			var max_elev := float(MAX_ELEVATION.get(v.kind, 0.6))
			if g.target and g.target.alive():
				var to := g.target.pos - g.pos
				elev = clampf(atan2(to.y + 0.8, Vector2(to.x, to.z).length()), -0.1, max_elev)
			elif g.air_aim != Vector3.INF:
				var to := g.air_aim - g.pos
				elev = clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.1, max_elev)
			_gun.rotation.x = lerpf(_gun.rotation.x, elev, k)
		if _radar:
			_turn_radar(dt, g, k)
	var big := Time.get_ticks_msec() - v.last_shot < 90.0
	# flicker while a machine gun runs
	_flash.visible = big or (g != null and v.lay == Vector2.INF and g.state == SoldierBrain.State.IN_VEHICLE and g.firing and not _flash.visible)
	if _flash.visible and _gun:
		Fx.gun_smoke(_flash.global_position, -_gun.global_basis.z.normalized(), 15.0 if v.armed() else 10.0)
	_raise_dust(dt)
	if v.destroyed and not _wrecked:
		_wreck()


func _set_up_track(track: MeshInstance3D) -> void:
	var m := track.mesh.surface_get_material(0) as BaseMaterial3D
	_track = ShaderMaterial.new()
	_track.shader = TRACK_SHADER
	_track.set_shader_parameter("albedo_tex", m.albedo_texture)
	_track.set_shader_parameter("orm_tex", m.roughness_texture)
	track.material_override = _track
	if not _shoes.has(v.kind):
		# on the straight run along the ground the next shoe is level, one length ahead
		var way: PackedVector2Array = track.mesh.surface_get_arrays(0)[Mesh.ARRAY_TEX_UV2]
		var most := 0.0
		for w in way:
			if absf(w.y) < 0.0005:
				most = maxf(most, w.x)
		_shoes[v.kind] = most
	_shoe = _shoes[v.kind]


## Each track runs at the speed of its own side: faster outside in a turn.
func _run_track(dt: float) -> void:
	var turn := 0.0 if _track_heading == INF else angle_difference(_track_heading, v.heading)
	_track_heading = v.heading
	if v.speed == 0.0 and turn == 0.0:
		return
	var half := turn * float(v.stat("width")) * 0.4
	_track_run += Vector2(v.speed * dt - half, v.speed * dt + half)
	_track.set_shader_parameter("phase", Vector2(fposmod(-_track_run.x / _shoe, 1.0), fposmod(-_track_run.y / _shoe, 1.0)))


func _rock(dt: float) -> void:
	if v.last_shot > _shot_seen:
		_shot_seen = v.last_shot
		_kick = 1.0
		_muzzle_blast()
	if _kick <= 0.0:
		return
	_kick = maxf(_kick - dt * 1.8, 0.0)
	if not VehicleBrain.KINDS[v.kind].has("cannon") and not VehicleBrain.KINDS[v.kind].has("artillery"):
		return                       # a machine gun or an autocannon doesn't rock it
	var a := wrapf(_turret.rotation.y, -PI, PI) if _turret else 0.0
	var lean := KICK * _kick * sin(_kick * PI * 3.0) * (0.35 if not v.armed() else 1.0)
	_model.rotation = Vector3(lean * cos(a), 0, -lean * sin(a))


## A big gun fires: how big, from the calibre (a 120 mm is 1). Launchers make their own fire (Fx.backblast).
func _muzzle_blast() -> void:
	var k: Dictionary = VehicleBrain.KINDS[v.kind]
	var howitzer: bool = k.has("artillery") and not (k["artillery"] as Dictionary).get("rocket", false)
	if not is_inside_tree() or not (k.has("cannon") or howitzer):
		return
	var aim := _gun if _gun else _turret
	var dir := -aim.global_basis.z.normalized() if aim else v.forward()
	var cal := Fx.calibre(String(v.stat("gun_round"))) if k.has("cannon") else 150.0
	Fx.cannon(_flash.global_position, dir, clampf(cal / 120.0, 0.5, 1.3))


## The dish goes round until the radar has an aircraft, then looks at it with the guns.
func _turn_radar(dt: float, g: SoldierBrain, k: float) -> void:
	if v.kind in TWO_RADARS:
		_radar.rotation.y = wrapf(_radar.rotation.y + SWEEP * 2.0 * dt, -PI, PI)
		return
	if g.air_aim == Vector3.INF:
		_radar.rotation.y = wrapf(_radar.rotation.y + SWEEP * dt, -PI, PI)
		_dish.rotation.x = lerpf(_dish.rotation.x, 0.1, k)
		return
	var to := g.air_aim - _dish.global_position
	_radar.rotation.y = lerp_angle(_radar.rotation.y, wrapf(atan2(-to.x, -to.z) - v.heading - _turret.rotation.y, -PI, PI), k)
	_dish.rotation.x = lerpf(_dish.rotation.x, clampf(atan2(to.y, Vector2(to.x, to.z).length()), -0.1, 1.3), k)


## Dust behind it when it drives (half of it off the roads would be right, but nobody can tell).
func _raise_dust(dt: float) -> void:
	_dust_t -= dt * absf(v.speed)
	if _dust_t > 0.0 or absf(v.speed) < 3.0:
		return
	_dust_t = 3.0                        # m from puff to puff
	_dust_side = -_dust_side
	Fx.track_dust(v.pos - v.forward() * signf(v.speed) * float(v.stat("length")) * 0.42 + v.right() * _dust_side * float(v.stat("width")) * 0.4, v.forward() * v.speed,
		clampf(float(v.stat("width")) / 2.8, 0.7, 1.3))


## Burnt out: everything black and rust, tyres gone, turret knocked askew.
func _wreck() -> void:
	_wrecked = true
	open_up(false)
	_model.rotation = Vector3.ZERO
	_flash.visible = false
	var burnt := _mat("wreck", Color(0.09, 0.08, 0.07))
	for n in _model.find_children("*", "MeshInstance3D", true, false):
		(n as MeshInstance3D).material_override = burnt
	for w in _wheels:
		w.scale = Vector3(1.0, 0.8, 0.8)       # tyres burnt down to the rims
	if _turret and VehicleBrain.KINDS[v.kind].has("era") and v.id % 2 == 0:
		# the ammunition ring under the turret goes: it lands beside the hull, upside down or not
		_turret.position = Vector3(float(v.stat("width")) * 0.5 + 1.0, 0.25, 1.4)
		_turret.rotation = Vector3(0.16, 1.1, -0.2)
	elif _turret:
		_turret.rotation.y += 0.6
		_turret.position.y -= 0.05
	if _gun:
		_gun.rotation.x = -0.12
	_model.position.y = -_wheel_r * 0.2
	_burn()


const BURNS := 150.0                     # s

## The wreck burns for a while, then smokes until it has burnt out.
func _burn() -> void:
	var fire := FxSource.new("wreck", Vector3(0, float(v.stat("height")) * 0.55, 0.3), clampf(float(v.stat("length")) / 6.5, 0.6, 1.2))
	fire.left = BURNS
	add_child(fire)
	fire.on = true
