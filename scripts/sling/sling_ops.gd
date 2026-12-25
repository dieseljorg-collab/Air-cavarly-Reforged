class_name SlingOps
extends Node3D
## Sling loads: MENU > CREW > SLING LOAD picks what to lift (yellow smoke marks it), a soldier waits
## beside it and hooks it up once the helicopter has stood still over it for a few seconds, and RELEASE
## opens the hook. Any vehicle or gun whose kind is in SlingGear.LOADS will do, if this aircraft has a
## hook and the load is within its limit. SlingLoad is the physics, SlingGear the sling you see.
##
## AUTO HOVER near the load brings the aircraft over it, holds it there while the soldier works, and
## then lifts the load clear. Swing too hard for too long and the crew chief cuts the cable; set the load
## down too hard and it breaks. A broken one is replaced at the base after a while.

const PENDANT := 2.5                 # m of cable above the ring
const HOOK_SECONDS := 3.0
const REACH := 2.5                   # m the hook may be off to the side
const STEADY := 1.5                  # m/s
const AID_RANGE := 40.0              # m: from here the hover box shows the load
const GUIDE_RANGE := 15.0            # m: from here AUTO HOVER goes over it by itself
const CLEAR := 3.0                   # m under the load after AUTO HOVER lifted it
const LIFT_SPEED := 0.8              # m/s it lifts with
const SWING_CARE := deg_to_rad(30.0)
const SWING_RED := deg_to_rad(45.0)
const SWING_CUT := deg_to_rad(70.0)
const RED_SECONDS := 4.0             # in the red this long, the cable is cut
const SOFT := 3.5                    # m/s it may hit the ground with
const HARD := 7.5                    # m/s that wrecks it
const AGAIN_SECONDS := 2.5           # to press RELEASE a second time with the load in the air
const LOW := 3.0                     # m: from this height one press lets go
const REPLACE_AFTER := 45.0
const SMOKE_RANGE := 1500.0

## `kind` stands on the ground again, let go of, at `at`; `intact` unless it broke.
signal delivered(v: VehicleBrain, at: Vector3, intact: bool)

var heli: Helicopter
var battle: Battlefield
var pool: MotorPool
var controls: TouchControls
var drill: VehicleDrill
var audio: GameAudio
var ground: Callable
var obstacles: Callable

var picked: VehicleBrain             # what to lift next
var by_hand := false                 # picked in the menu, not by hovering over it
var load: SlingLoad                  # hanging, or falling after it was let go
var body: VehicleBrain               # the vehicle that is `load`
var gear: SlingGear
var crewman: Soldier

var _hook_t := 0.0
var _red_t := 0.0
var _care_t := 0.0
var _again := 0.0
var _down := false                   # it stood on the ground at the last step
var _lifting := false                # AUTO HOVER is lifting it
var _guiding := false
var _stepped := false
var _just_left: VehicleBrain         # let go of: not hooked up again until you have moved off
var _smoke_t := 0.0
var _broken := {}                    # vehicle id -> seconds until it is replaced
var _tracks := {}                    # vehicle id -> [[time, frame, hooked], ...] for the replay


func setup(h: Helicopter, b: Battlefield, c: TouchControls, d: VehicleDrill, a: GameAudio, p_obstacles := Callable()) -> void:
	heli = h
	battle = b
	pool = b.motor_pool
	controls = c
	drill = d
	audio = a
	obstacles = p_obstacles
	ground = func(p: Vector3) -> float: return float(heli.fm.bed_height.call(p) if heli.fm.bed_height.is_valid() else heli.fm.ground_height.call(p))
	gear = SlingGear.new()
	add_child(gear)
	var man := SoldierBrain.new(9001, SoldierBrain.FRIENDLY, Vector3.ZERO)
	man.set_role("rifleman")
	crewman = Soldier.new(man)
	crewman.visible = false
	add_child(crewman)
	heli.load_step = _step
	heli.was_reset.connect(_on_reset)
	heli.aircraft_changed.connect(_on_aircraft)
	controls.action.connect(func(id: String) -> void:
		if id == "sling":
			pick_next()
		elif id == "release":
			release())
	_on_aircraft()


func _on_aircraft() -> void:
	if hanging():
		_let_go()
	if picked and not _fits(picked):
		_pick(null, false)
	if heli.def.hook_limit > 0.0:
		controls.hidden_buttons.erase("sling")
	else:
		controls.hidden_buttons["sling"] = true
	_labels()


## Back at the base: what hung on the hook goes back to its place too.
func _on_reset() -> void:
	if load == null:
		return
	var v := body
	load = null
	_free_body()
	_send_home(v)


func hanging() -> bool:
	return load != null and load.hooked


# --- what to lift -------------------------------------------------------------------------------
func _fits(v: VehicleBrain) -> bool:
	return SlingGear.can(v.kind) and not v.destroyed and v.team == SoldierBrain.FRIENDLY and not v.slung \
		and float(SlingGear.LOADS[v.kind]["kg"]) <= heli.def.hook_limit and v.occupants().is_empty() \
		and v.parked() and not (drill and drill.busy(v))


## The nearest of each kind this aircraft can lift, nearest first.
func choices() -> Array[VehicleBrain]:
	var best := {}
	for v in pool.vehicles:
		if _fits(v) and (not best.has(v.kind) or _far(v) < _far(best[v.kind])):
			best[v.kind] = v
	var out: Array[VehicleBrain] = []
	out.assign(best.values())
	out.sort_custom(func(a: VehicleBrain, b: VehicleBrain) -> bool: return _far(a) < _far(b))
	return out


func _far(v: VehicleBrain) -> float:
	return Vector2(v.pos.x - heli.fm.pos.x, v.pos.z - heli.fm.pos.z).length()


## The menu's button: the next kind of load, and none after the last.
func pick_next() -> void:
	if hanging():
		controls.show_message("SET DOWN THE %s FIRST" % SlingGear.LOADS[body.kind]["name"], 2.0)
		return
	var all := choices()
	if all.is_empty():
		controls.show_message("NOTHING HERE THAT THIS HELICOPTER CAN LIFT", 2.5)
		return
	var at := -1
	if picked and by_hand:
		for i in all.size():
			if all[i].kind == picked.kind:
				at = i
	if at + 1 >= all.size():
		_pick(null, false)
		controls.show_message("SLING LOAD: NONE", 1.5)
		return
	_just_left = null
	_pick(all[at + 1], true)
	controls.show_message("LIFT THE %s: YELLOW SMOKE, %d M AT %03d" % [SlingGear.label(picked.kind), int(_far(picked)), _bearing(picked.pos)], 3.5)


func _pick(v: VehicleBrain, hand: bool) -> void:
	if picked and picked != v and picked != body and pool.views.has(picked.id):
		SlingGear.fold(pool.views[picked.id], picked.kind, false)
	picked = v
	by_hand = hand and v != null
	_hook_t = 0.0
	_smoke_t = 0.0
	_guiding = false
	heli.hook_aid = {}
	if v:
		SlingGear.fold(pool.views[v.id], v.kind, true)
	_labels()


func _bearing(p: Vector3) -> int:
	return int(fposmod(rad_to_deg(atan2(p.x - heli.fm.pos.x, heli.fm.pos.z - p.z)), 360.0))


func _labels() -> void:
	var v := body if hanging() else (picked if by_hand else null)
	controls.labels["sling"] = "SLING LOAD: " + (SlingGear.label(v.kind) if v else "NONE")
	if hanging():
		controls.weapon_buttons["release"] = {"label": "RELEASE", "count": -1, "offset": Vector2(-2.3, 0.0), "hue": Color(1.0, 0.72, 0.2)}
	else:
		controls.weapon_buttons.erase("release")
		controls.weapon_trigger.erase("release")


# --- every step -----------------------------------------------------------------------------------
## Before the flight model's step (Helicopter.load_step).
func _step(dt: float) -> void:
	_stepped = true
	if load:
		_carry(dt)
	else:
		_look_for_hook(dt)


func _physics_process(dt: float) -> void:
	if heli == null:
		return
	if load and not _stepped:             # an AI crew has the aircraft: it flies without the load
		_let_go()
		_carry(dt)
	_stepped = false
	_again = maxf(_again - dt, 0.0)
	_replace_broken(dt)
	_smoke(dt)
	_walk(dt)
	_status()


## The ring on top of a load that waits for the hook.
func _ring_at(v: VehicleBrain) -> Vector3:
	var spec: Dictionary = SlingGear.LOADS[v.kind]
	return _frame_of(v) * Vector3(0, spec["top"], (spec["cg"] as Vector3).z)


func _frame_of(v: VehicleBrain) -> Transform3D:
	return Transform3D((pool.views[v.id] as Node3D).global_transform.basis.orthonormalized(), v.pos)


func _look_for_hook(dt: float) -> void:
	var fm := heli.fm
	if fm.crashed or heli.def.hook_limit <= 0.0:
		heli.hook_aid = {}
		return
	if picked and not _fits(picked):
		_pick(null, false)
	var hook := fm.pos + fm.basis * heli.def.hook
	if _just_left and Vector2(_just_left.pos.x - hook.x, _just_left.pos.z - hook.z).length() > GUIDE_RANGE:
		_just_left = null
	if not by_hand and not fm.on_ground:
		_notice(hook)
	if picked == null:
		return
	var ring := _ring_at(picked)
	var spec: Dictionary = SlingGear.LOADS[picked.kind]
	var to := ring - hook
	var flat := Vector2(to.x, to.z).length()
	if fm.on_ground or flat > AID_RANGE or -to.y > AID_RANGE:
		heli.hook_aid = {}
		_hook_t = 0.0
		_guiding = false
		return
	var most := PENDANT + float(spec["apex"]) - float(spec["top"]) - 0.2        # cable and legs together
	_guide(ring, hook, most)
	var f := Vector2(-fm.basis.z.x, -fm.basis.z.z).normalized()
	var off := Vector2(Vector2(to.x, to.z).dot(Vector2(-f.y, f.x)), Vector2(to.x, to.z).dot(f))
	var reach := flat < REACH and -to.y > 0.2 and -to.y < most
	var steady := fm.vel.length() < STEADY
	if reach and steady:
		_hook_t += dt
	else:
		_hook_t = maxf(_hook_t - dt * 2.0, 0.0)
	heli.hook_aid = {"off": off, "in_reach": reach, "done": _hook_t / HOOK_SECONDS, "text": _talk(off, -to.y, most, reach, steady)}
	if _hook_t >= HOOK_SECONDS:
		_hook_up()


## Hovering low over something it can lift picks it without the menu.
func _notice(hook: Vector3) -> void:
	if picked and _far(picked) < GUIDE_RANGE * 1.5:
		return
	var near: VehicleBrain = null
	if heli.fm.vel.length() < 6.0 and heli.fm.radar_alt_ft() < 80.0:
		for v in pool.vehicles:
			if _far(v) < GUIDE_RANGE and v != _just_left and _fits(v) and (near == null or _far(v) < _far(near)):
				near = v
	if near != picked:
		_pick(near, false)


## The crew chief at the hook, talking the pilot over the load.
func _talk(off: Vector2, over: float, most: float, reach: bool, steady: bool) -> String:
	if reach:
		return "HOLD IT THERE: HOOKING UP" if steady else "HOLD IT STEADY"
	var say := PackedStringArray()
	if absf(off.y) > 1.0:
		say.append("%s %d" % ["FORWARD" if off.y > 0.0 else "BACK", roundi(absf(off.y))])
	if absf(off.x) > 1.0:
		say.append("%s %d" % ["RIGHT" if off.x > 0.0 else "LEFT", roundi(absf(off.x))])
	if over > most:
		say.append("DOWN %d" % ceili(over - most * 0.7))
	elif over < 0.2:
		say.append("UP %d" % ceili(1.0 - over))
	return "LOAD: " + ", ".join(say) + " M"


## AUTO HOVER takes the crew chief's word for where to stand.
func _guide(ring: Vector3, hook: Vector3, most: float) -> void:
	var hover := heli.hover
	if not hover.engaged or controls.sight_mode or Vector2(ring.x - hook.x, ring.z - hook.z).length() > GUIDE_RANGE:
		_guiding = false
		return
	if not _guiding:
		_guiding = true
		controls.show_message("AUTO HOVER: GOING OVER THE %s" % SlingGear.LOADS[picked.kind]["name"], 2.5)
	var arm := Basis(Vector3.UP, heli.fm.basis.get_euler().y) * heli.def.hook
	hover.target_pos = Vector3(ring.x - arm.x, hover.target_pos.y, ring.z - arm.z)
	hover.target_height = ring.y + most * 0.6 - heli.def.hook.y - float(heli.fm.ground_height.call(heli.fm.pos))


## The most this aircraft can get off the ground now, with the hover's margin, kg.
func can_lift() -> float:
	var fm := heli.fm
	return fm.lift_mass * fm.max_thrust_ratio * 0.88 * fm.rotor_thrust_scale * minf(fm.power_available, 1.0) - fm.mass


func _hook_up() -> void:
	var spec: Dictionary = SlingGear.LOADS[picked.kind]
	_hook_t = 0.0
	if can_lift() < float(spec["kg"]):
		controls.show_message("%s: NOT ENOUGH POWER TO LIFT IT NOW" % SlingGear.label(picked.kind), 3.0)
		_just_left = picked
		_pick(null, false)
		return
	body = picked
	load = SlingLoad.new()
	load.pendant = PENDANT
	load.setup(spec, _frame_of(body))
	body.slung = true
	_down = true
	_red_t = 0.0
	_care_t = 0.0
	_lifting = heli.hover.engaged
	picked = null
	by_hand = false
	_guiding = false
	heli.hook_aid = {}
	_labels()
	_sound("bh_door_close", 1.5)
	controls.show_message("%s HOOKED UP: %s" % [SlingGear.LOADS[body.kind]["name"], "AUTO HOVER LIFTS IT" if _lifting else "CLIMB STRAIGHT UP, GENTLY"], 3.0)


func _carry(dt: float) -> void:
	var fm := heli.fm
	load.step(dt, fm, heli.def.hook, ground, obstacles)
	for speed in load.hits:
		_struck(speed)
	load.hits.clear()
	var xf := load.frame()
	body.pos = xf.origin
	body.heading = load.yaw
	if load.broke:
		load.broke = false
		_let_go()
		_warn("THE SLING BROKE")
	elif not load.hooked:
		if load.on_ground and load.vel.length() < 0.3:
			_landed()
		return
	else:
		_watch(dt)


## A load on the hook: the swing, the ground, the aircraft itself.
func _watch(dt: float) -> void:
	var fm := heli.fm
	if fm.crashed or body.destroyed:
		_let_go()
		return
	var low := load.hook_at.y < load.pos.y - load.cg.y + float(SlingGear.LOADS[body.kind]["top"])
	if load.on_ground and (low or heli.is_landed()):
		_let_go()
		controls.show_message("HOOK OPENED", 2.0)
		return
	if load.on_ground != _down:
		_down = load.on_ground
		if _down and not _lifting:       # on a slope a load rocks onto its wheels again as the cable tightens
			controls.show_message("LOAD ON THE GROUND: PRESS RELEASE", 3.0)
	if _lifting:
		if not heli.hover.engaged:
			_lifting = false
		else:
			var h := heli.hover
			var want := CLEAR + load.cg.y + load.length() - heli.def.hook.y
			h.target_height = move_toward(h.target_height, want, LIFT_SPEED * dt)
			if h.target_height >= want - 0.01:
				_lifting = false
	var a := load.swing()
	_care_t -= dt
	if a > SWING_RED:
		_red_t += dt
		if _care_t <= 0.0:
			_care_t = 1.0
			controls.show_message("LOAD SWINGING HARD: LEVEL OUT, SLOW DOWN", 1.5)
		if _red_t > RED_SECONDS or a > SWING_CUT:
			_let_go()
			_warn("THE CREW CHIEF CUT THE CABLE")
	else:
		_red_t = maxf(_red_t - dt, 0.0)
		if a > SWING_CARE and _care_t <= 0.0:
			_care_t = 4.0
			controls.show_message("LOAD SWINGING: FLY SMOOTHLY", 2.0)


func _warn(text: String) -> void:
	controls.show_message(text, 3.5)


## It struck the ground, a wall or a trunk at `speed`.
func _struck(speed: float) -> void:
	if speed > 1.0:
		_sound("hit_metal_1", 1.0, load.pos)
	if speed <= SOFT or body.destroyed:
		return
	body.health -= float(body.stat("health")) * (speed - SOFT) / (HARD - SOFT)
	if body.health <= 0.0:
		body.health = 0.0
		body.destroyed = true
		pool._destroyed(body)
		_broken[body.id] = REPLACE_AFTER
	else:
		controls.show_message("%s DAMAGED: SET DOWN TOO HARD" % SlingGear.LOADS[body.kind]["name"], 2.5)


## RELEASE. With the load high up it takes a second press, unless the aircraft is in trouble.
func release() -> void:
	if not hanging():
		return
	var trouble := heli.fm.power_available < 0.99 or not heli.fm.engine_on or heli.damage.any_fire() or load.swing() > SWING_CARE
	var up := load.pos.y - load.cg.y - float(ground.call(load.pos))
	if up > LOW and not trouble and _again <= 0.0:
		_again = AGAIN_SECONDS
		controls.show_message("PRESS RELEASE AGAIN TO DROP THE LOAD", AGAIN_SECONDS)
		return
	_let_go()


func _let_go() -> void:
	load.hooked = false
	_just_left = body
	_lifting = false
	_again = 0.0
	heli.fm.ext_force = Vector3.ZERO
	heli.fm.ext_moment = Vector3.ZERO
	_sound("bh_door_open", 1.6)
	_labels()


## Let go of and at rest: a vehicle on the ground like any other again.
func _landed() -> void:
	var v := body
	load = null
	_free_body()
	pool.moved(v)
	delivered.emit(v, v.pos, not v.destroyed)
	if not v.destroyed:
		controls.show_message("%s SET DOWN%s" % [SlingGear.LOADS[v.kind]["name"], place_name(v.pos)], 3.0)


func _free_body() -> void:
	body.slung = false
	SlingGear.fold(pool.views[body.id], body.kind, false)
	body = null
	heli.fm.ext_force = Vector3.ZERO
	heli.fm.ext_moment = Vector3.ZERO
	_labels()


## " AT POINT ALPHA", or "" out in the country.
static func place_name(p: Vector3) -> String:
	var at := Vector2(p.x, p.z)
	if at.distance_to(MapLayout.FOB) < 450.0:
		return " AT THE BASE"
	for z: Dictionary in MapLayout.LANDING_ZONES:
		if at.distance_to(z["center"]) < 400.0:
			return " AT " + String(z["name"]).to_upper()
	return ""


func _replace_broken(dt: float) -> void:
	for id: int in _broken.keys():
		_broken[id] = float(_broken[id]) - dt
		if float(_broken[id]) > 0.0:
			continue
		for v in pool.vehicles:
			if v.id == id and not v.slung and Vector2(v.home.x - heli.fm.pos.x, v.home.z - heli.fm.pos.z).length() > 30.0:
				_broken.erase(id)
				if v.destroyed:               # (the drill may have put it right already)
					_send_home(v)


func _send_home(v: VehicleBrain) -> void:
	pool.restore(v)
	v.pos = v.home
	v.heading = v.home_heading
	_tracks.erase(v.id)
	pool.moved(v)


func _sound(key: String, pitch: float, at := Vector3.INF) -> void:
	if audio:
		audio.play_at(key, heli.fm.pos if at == Vector3.INF else at, 0.0, pitch, false)


# --- marks and the man on the ground --------------------------------------------------------------
func _smoke(dt: float) -> void:
	if picked == null or not by_hand:
		return
	_smoke_t -= dt
	if _smoke_t <= 0.0 and _far(picked) < SMOKE_RANGE:
		_smoke_t = SmokeMarker.BURN
		var p := picked.pos + picked.right() * -9.0
		p.y = float(ground.call(p))
		SmokeMarker.pop(self, p, SmokeMarker.YELLOW)


## He stands beside the load, steps in under the hook when it comes, and out of the way afterwards.
func _walk(dt: float) -> void:
	var man := crewman.brain
	var v := picked
	if v == null:
		if body == null and _just_left == null or not crewman.visible:
			crewman.visible = false
			return
		v = body if body else _just_left
	var spec: Dictionary = SlingGear.LOADS[v.kind]
	var side := float((spec["half"] as Vector2).x)
	var to := v.pos + v.right() * (side + 5.0)
	if picked:
		var hooking := not heli.hook_aid.is_empty() and bool(heli.hook_aid["in_reach"])
		to = v.pos + v.right() * (side + (0.35 if hooking else 3.0)) + v.right().cross(Vector3.UP) * (spec["cg"] as Vector3).z
	elif not man.crouched and man.moving == false:
		to = man.pos
	if body and not _down:
		to = man.pos                      # it is on its way: he stays and watches
	if not crewman.visible or man.pos.distance_to(to) > 60.0:
		if _far(v) > 700.0:
			crewman.visible = false
			return
		man.pos = to
		crewman.visible = true
	var step := Vector3(to.x - man.pos.x, 0, to.z - man.pos.z)
	man.moving = step.length() > 0.15
	if man.moving:
		man.pos += step.limit_length(3.2 * dt)
		man.facing = lerp_angle(man.facing, atan2(-step.x, -step.z), 1.0 - exp(-dt * 10.0))
	else:
		var look := v.pos - man.pos
		man.facing = lerp_angle(man.facing, atan2(-look.x, -look.z), 1.0 - exp(-dt * 6.0))
	man.pos.y = float(ground.call(man.pos))
	man.crouched = not man.moving and body == null and picked != null and _hook_t > 0.0 and float(spec["top"]) < 1.6


func _status() -> void:
	heli.load_line = ""
	heli.load_drop = 0.0
	heli.load_alert = false
	if hanging():
		var kt := float(SlingGear.LOADS[body.kind]["max_kt"])
		var up := maxf(load.pos.y - load.cg.y - float(ground.call(load.pos)), 0.0)
		heli.load_line = "LOAD %s   %d FT UP   SWING %d   MAX %d KT" % [SlingGear.label(body.kind), int(up * HeliFlightModel.FT), int(rad_to_deg(load.swing())), int(kt)]
		heli.load_drop = load.length() + load.cg.y
		heli.load_alert = load.on_ground or load.swing() > SWING_RED
	elif picked and by_hand:
		heli.load_line = "LOAD TO LIFT %s   %d M AT %03d" % [SlingGear.label(picked.kind), int(_far(picked)), _bearing(picked.pos)]


# --- drawing --------------------------------------------------------------------------------------
func _process(dt: float) -> void:
	if heli == null:
		return
	var man_seen := crewman.visible
	if man_seen:
		crewman.sync(dt, Transform3D.IDENTITY, false)
		if crewman._marker:
			crewman._marker.visible = false
	if load:
		# between two steps it carries on, as the aircraft does (Helicopter.glide)
		var xf := load.frame()
		var ahead := 0.0
		if BatterySaver.glides():
			ahead = Engine.get_physics_interpolation_fraction() / Engine.physics_ticks_per_second
		xf.origin += load.vel * ahead
		(pool.views[body.id] as VehicleView).hang(xf)
		if load.hooked:
			gear.lay(body.kind, xf, heli.global_transform * heli.def.hook, PENDANT)
		else:
			gear.lay(body.kind, xf, Vector3.INF, PENDANT)
	elif picked and _far(picked) < 300.0:
		gear.lay(picked.kind, _frame_of(picked), Vector3.INF, PENDANT)
	else:
		gear.visible = false


# --- replay ---------------------------------------------------------------------------------------
## Remember where the load is at `t` (ReplayDirector's clock).
func note(t: float) -> void:
	for id: int in _tracks.keys():
		if float(_tracks[id][-1][0]) < t - FlightRecorder.SECONDS - 5.0:
			_tracks.erase(id)
	if load == null:
		return
	if not _tracks.has(body.id):
		_tracks[body.id] = []
	var track: Array = _tracks[body.id]
	track.append([t, load.frame(), load.hooked])
	if float(track[0][0]) < t - FlightRecorder.SECONDS - 5.0:
		track.pop_front()


## Put every load where it was at `t`, on the hook of the replay's own aircraft.
func show_at(t: float, craft: Helicopter) -> void:
	gear.visible = false
	for id: int in _tracks:
		var track: Array = _tracks[id]
		var k := track.bsearch_custom([t], func(a: Array, b: Array) -> bool: return a[0] < b[0])
		var a: Array = track[clampi(k - 1, 0, track.size() - 1)]
		var b: Array = track[mini(k, track.size() - 1)]
		var xf: Transform3D = a[1]
		if b[0] > a[0] and t > a[0] and b[0] - a[0] < 0.5:
			xf = xf.interpolate_with(b[1], (t - a[0]) / (b[0] - a[0]))
		var view := pool.views[id] as VehicleView
		view.hang(xf)
		if a[2] and t >= a[0] and t - a[0] < 0.5:
			gear.lay(view.v.kind, xf, craft.global_transform * craft.def.hook, PENDANT)
