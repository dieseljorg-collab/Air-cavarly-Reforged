class_name MarineCamera
extends EvadeCamera
## The Marine's view (MarineDirector). On foot it is the downed pilot's camera (EvadeCamera):
## first person by default, VIEW for over the shoulder. Aboard the aircraft:
##   - first person from his place in the cabin door, looking out (dragging looks round; the
##     view turns with the aircraft, as it would for a man sitting in it),
##   - at a door gun: along the barrels from the gunner's place (dragging swings the gun),
##   - VIEW: from outside, behind the aircraft.
## In a ground vehicle VehicleRide places it (hatch, sight, on the deck, from behind).
## AIM looks through the weapon's sight (MarineViewModel: the eye on the sight, the view as
## wide as the sight shows it); shots make the view climb and settle, and a magnified sight
## breathes with him (less crouched, more on the move).

var director: MarineDirector
## Looking round in the cabin, relative to the aircraft (radians, 0 = the nose).
var rel_yaw := -PI * 0.5
var rel_pitch := -0.12
var _zoom_fov := 70.0
var vm: MarineViewModel
var _climb := 0.0
var _shots_seen := 0
var _specials_seen := -1
var _last_look := Vector2.ZERO
var _sway_t := 0.0


## The Marine's own weapon instead of the pilot's carbine (EvadeCamera._build_gun).
func _build_gun() -> void:
	vm = MarineViewModel.new()
	vm.name = "ViewModel"
	add_child(vm)
	_gun = vm
	_flash = MeshInstance3D.new()        # the view model has its own flash


func _process(dt: float) -> void:
	var m := director.marine if director else null
	var yaw0 := yaw
	var pitch0 := pitch if not (director and director.aboard()) else rel_pitch
	var want_fov := 70.0 if first_person else 62.0
	if m:
		vm.set_class(m.class_id)
		if m.aiming and vm.ads > 0.5:
			want_fov = vm.sight_fov() if vm.overlay() != "" or vm.sight_def()["overlay"] == "" else 50.0
	var snap := vm.overlay() != "" and absf(_zoom_fov - want_fov) > 20.0
	_zoom_fov = want_fov if dt <= 0.0 or snap else lerpf(_zoom_fov, want_fov, 1.0 - exp(-dt * 12.0))
	_views(dt, m)
	if director and director.jumping():
		vm.visible = false
		return
	if m == null or vm.mesh == null:
		return
	# the shots: the weapon kicks, the view climbs and comes back down
	if m.shots != _shots_seen:
		if m.shots > _shots_seen:
			vm.shot()
			_climb = minf(_climb + vm.climb() * (0.6 if m.crouched else 1.0), 0.12)
		_shots_seen = m.shots
	if _specials_seen >= 0 and m.special_left < _specials_seen:
		vm.lower_for(0.8)                  # threw / fired / used the special
	_specials_seen = m.special_left
	if m.heal_left > 0.0:
		vm.lower_for(0.2)
	_climb = move_toward(_climb, 0.0, dt * (0.12 + _climb * 4.0))
	var aboard := director.aboard()
	var ride := director.ride if director.ride and director.ride.riding() else null
	var look := Vector2(wrapf(yaw - yaw0, -PI, PI), (pitch if not aboard else rel_pitch) - pitch0) / SENS
	vm.visible = first_person and director.on_gun == "" and vm.overlay() == "" and m.state != SoldierBrain.State.WOUNDED \
		and (aboard or aircraft == null)
	if ride:
		vm.visible = ride.post == "rider" and not ride.outside and vm.overlay() == "" and m.door_open
	vm.empty = m.mag == 0 and not m.chambered
	vm.step(dt, m.aiming, m.moving and not aboard and ride == null, m.running and not aboard, m.crouched, look, m.reload_progress())
	# the view: the climb, and a magnified sight breathing
	var extra := Basis(Vector3.RIGHT, _climb)
	if vm.overlay() != "":
		_sway_t += dt
		var amp := 0.0025 * (10.0 / maxf(vm.sight_fov(), 5.0))
		amp *= 0.45 if m.crouched else 1.0
		amp *= 2.5 if m.moving else 1.0
		amp = minf(amp, 0.012)
		extra = extra * Basis(Vector3.UP, sin(_sway_t * 0.9) * amp) * Basis(Vector3.RIGHT, sin(_sway_t * 1.7 + 0.6) * amp * 0.7)
	if (first_person if ride == null else ride.post == "rider" and not ride.outside) and director.on_gun == "":
		global_basis = global_basis * extra


func _views(dt: float, _m: MarineBrain) -> void:
	if director and director.jumping():
		director.para.view(self, dt)
		return
	if director and director.aboard():
		var h := director.heli
		if director.on_gun != "":
			_gun_view(dt, h)
		elif first_person:
			_seat_view(dt, h)
		else:
			_chase_view(dt, h)
		return
	if director and director.ride and director.ride.riding():
		director.ride.view(self, dt)
		return
	if aircraft != null and director and director.watches_aircraft():
		_place(dt)
		return
	if aircraft != null:
		aircraft = null
	_hide_neighbours(false)
	_place(dt)
	_hide_close()
	fov = _zoom_fov


## How far round from straight out of the door he can turn his head (radians): sitting in the
## doorway he looks out, along the side and down, not back into the cabin.
const DOOR_LOOK := 1.75

## In the door: the eye sits in the doorway, the view in the aircraft's frame.
func _seat_view(dt: float, h: Helicopter) -> void:
	var d := controls.take_look_delta() if controls else Vector2.ZERO
	var out := -PI * 0.5 * director.door_side
	rel_yaw -= d.x * SENS * (_zoom_fov / 70.0)
	rel_yaw = out + clampf(wrapf(rel_yaw - out, -PI, PI), -DOOR_LOOK, DOOR_LOOK)
	rel_pitch = clampf(rel_pitch - d.y * SENS * (_zoom_fov / 70.0), -1.3, 0.75)
	var x := h.global_transform
	global_position = x * director.door_eye()
	global_basis = x.basis * Basis(Vector3.UP, rel_yaw) * Basis(Vector3.RIGHT, rel_pitch)
	fov = _zoom_fov
	near = 0.05
	_hide_body(true)
	_hide_neighbours(true)
	yaw = _world_yaw()


## At the door gun: the gun's own eye; drags swing the gun (DoorGuns.aim).
func _gun_view(_dt: float, h: Helicopter) -> void:
	var d := controls.take_look_delta() if controls else Vector2.ZERO
	if d != Vector2.ZERO:
		h.guns.aim(d)
	global_transform = h.guns.eye_transform()
	fov = 70.0
	near = 0.05
	_hide_body(true)
	_hide_neighbours(true)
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
	_hide_neighbours(false)
	if _gun:
		_gun.visible = false


## Looking through a magnified sight (MarineControls draws the picture through the glass).
func _scoped() -> bool:
	return vm != null and vm.overlay() != ""


## Squad mates sitting right by his eye in the cabin would fill the view from the inside:
## hidden from this camera while they are that close (they still cast shadows).
const NEIGHBOUR_REACH := 1.15
var _hidden_mates := {}           # Soldier node -> true

func _hide_neighbours(on: bool) -> void:
	var want := {}
	if on and director and director.battle:
		var eye := global_position
		for s: SoldierBrain in director.battle.soldiers:
			if s == brain or s.state != SoldierBrain.State.RIDING:
				continue
			var n: Node3D = director.battle.nodes.get(s.id)
			if n and n.is_inside_tree() and n.global_position.distance_to(eye - Vector3(0, 0.5, 0)) < NEIGHBOUR_REACH + 0.5:
				want[n] = true
		# the aircraft's own door gunner at our door (the Mi-8's DShK sits right in it)
		if director.heli:
			for g: DoorGunner in director.heli.find_children("*", "DoorGunner", true, false):
				if g.body and not g.first_person and g.global_position.distance_to(eye) < NEIGHBOUR_REACH + 0.9:
					want[g.body] = g
	# untyped: a hidden gunner is gone after a change of aircraft at the hangar, and a typed loop
	# over a freed node is a script error that would freeze this camera
	for n in _hidden_mates.keys():
		if is_instance_valid(n) and not want.has(n):
			var g = _hidden_mates[n]
			if g is DoorGunner and is_instance_valid(g) and g.first_person:
				continue     # its own first person view keeps it hidden
			_set_layers(n, 1)
	for n: Node3D in want:
		if not _hidden_mates.has(n):
			_set_layers(n, DoorGunner.BODY_HIDDEN_LAYER)
	_hidden_mates = want


## On foot a man who stands where the camera is would fill the screen from the inside: not drawn.
func _hide_close() -> void:
	if director == null or director.battle == null:
		return
	var reach := 0.75 if first_person else 1.3
	for s: SoldierBrain in director.battle.soldiers:
		if s == brain or s.state == SoldierBrain.State.RIDING:
			continue
		if absf(s.pos.x - global_position.x) > reach or absf(s.pos.z - global_position.z) > reach or absf(s.pos.y + 0.9 - global_position.y) > 1.6:
			continue
		var n: Node3D = director.battle.nodes.get(s.id)
		if n and not _hidden_mates.has(n):
			_set_layers(n, DoorGunner.BODY_HIDDEN_LAYER)
			_hidden_mates[n] = true


func _set_layers(n: Node3D, layer: int) -> void:
	if n is GeometryInstance3D:
		(n as GeometryInstance3D).layers = layer
	for g: GeometryInstance3D in n.find_children("*", "GeometryInstance3D", true, false):
		g.layers = layer


## Which way the camera looks, as a yaw in the world (0 = -Z).
func _world_yaw() -> float:
	var f := -global_basis.z
	return atan2(-f.x, -f.z)


## Out of the aircraft: carry on from where the cabin view looked.
func leave_aircraft() -> void:
	yaw = _world_yaw()
	pitch = clampf(rel_pitch, -0.6, 0.4)
	_apply_view()
