class_name HeliFlightModel
extends RefCounted
## Engine-independent helicopter flight model (plain math, no scene nodes), so it ports
## to Unity or another engine later as-is.
##
## Axes follow Godot: -Z is forward (the nose), +Y is up, +X is right. Units are SI.
## The model's origin sits on the wheel contact plane, so "on the ground" is pos.y == ground.

const G := 9.81
const KT := 1.94384        # m/s -> knots
const FT := 3.28084        # m -> feet

# Airframe, loosely after a UH-60 at a light combat weight, tuned for a phone.
var mass := 7500.0
var max_thrust_ratio := 2.0          # where the lever stands in a hover at `mass`: 1 / this
var spool_up_time := 9.0             # seconds from rest to full rotor RPM
var spool_down_time := 16.0
var pitch_rate := 1.0                # rad/s at full cyclic
var roll_rate := 1.6
var yaw_rate := 1.1
var response := 3.0                  # how quickly rates follow the stick
var rotor_diameter := 16.4
var thrust_lag := 0.25               # seconds for the blades' pitch to follow the collective, and the disc to cone
var max_ang_accel := Vector3(2.2, 1.6, 3.5)   # rad/s^2 the rotor can produce in pitch, yaw, roll
var flapback := 0.010                # nose-up tendency per m/s of forward speed (rad/s)
var torque_kick := 0.6               # rad/s of yaw per unit of collective above the hover setting
## Which way the main rotor turns seen from above. American rotors turn anticlockwise: the
## torque swings the nose right as the collective comes up (left pedal to hold it). Russian and
## French rotors turn clockwise, so their nose swings left (right pedal).
var rotor_clockwise := false
## The blades, the engines and the drag: RotorModel's settings (AircraftDef.flight["rotor"]). The defaults are a UH-60A.
var rotor := {}
var aero := RotorModel.new()
var turbulence := 1.0                # 0 = still air
var gust_response := 1.0             # how much this airframe is thrown about by gusts (light = more)
## The speed it may fly, knots: ASSIST brings the nose up as it gets there (what the drag and the engines
## allow is the rotor model's business), and past it the retreating blade stalls and the ride gets rough.
var top_speed_kt := 140.0
var wind := Vector3.ZERO             # steady wind, m/s (world); the game's Weather sets it

# Inputs, written by whoever owns the model (touch controls, keyboard, AI).
var collective := 0.0                # 0 = lever full down, 1 = full up
var cyclic := Vector2.ZERO           # x: +1 right roll, y: +1 forward (nose down)
var pedals := 0.0                    # +1 right pedal (nose right)
var engine_on := false
var assist := true                   # attitude mode with auto-level (off = rate mode)
var max_assist_pitch := 25.0         # degrees of nose-down at full forward stick in assist
var max_assist_bank := 40.0
## ASSIST: AGILE - still attitude mode with auto-level and heading hold, but the stick reaches
## much steeper angles (nose well down for a gun run, steep banks) and the aircraft gets there
## quicker. max_assist_pitch still sets the drag (top speed), so cruise is unchanged.
## The AGILE angles are each aircraft's own (AircraftDef: agile_pitch / agile_bank), roughly what
## crews fly it at in hard manoeuvring: the Mi-8 is held to about 45 deg of bank, a Little Bird
## goes past 70; 0 = work them out from the assist angles.
var agile := false
var agile_pitch := 0.0
var agile_bank := 0.0
## ASSIST OFF (rate mode) stability augmentation: with the stick centred the aircraft rolls and
## pitches gently back toward level (rad/s per rad off level), so a tilt held a moment too long
## doesn't keep rolling it over, and the heading is held in the hover like in assist.
const RATE_SAS := 0.3
## ASSIST ON for a player: the stick asks for a speed as much as for an attitude, and the nose comes up as it is
## reached (like the speed hold of a modern flight control computer). Without it a real, slippery helicopter
## would run on to its top speed however little the phone is tilted. The computer's pilots do that themselves.
var speed_hold := false

# State.
var pos := Vector3.ZERO
var vel := Vector3.ZERO
var basis := Basis.IDENTITY
var ang_vel := Vector3.ZERO          # body rates: x pitch (nose up +), y yaw (left +), z roll (left +)
var rpm := 0.0                       # rotor speed, 0..1 of nominal
var on_ground := true
var in_vortex_ring := false          # settling with power: read by the HUD
## The dangerous side of the rotor, for a player at the controls (Helicopter sets it): a vortex ring
## that builds up and then takes the lift away however far the lever is pulled, and a retreating blade
## that stalls and rolls the aircraft. Off for the computer's pilots, who keep the mild versions.
var dangers := false
var vortex := 0.0                    # 0..1, how far the vortex ring has built up
var blade_stall := 0.0               # 0..1, how much of the retreating side has stalled
var in_blade_stall := false          # read by the HUD, the voice and the vibration
var torque := 0.0                    # what the gearbox carries, share of its limit: the torque gauges
var shaft_w := 0.0                   # power the engines give the rotor now, W
var load_g := 1.0                    # what the pilot feels, g
## Wrecked: it can't fly any more (rotor gone, airframe broken). The physics keeps running, so
## a wreck slides and rolls to a stop; restarting is up to the player.
var crashed := false
var crash_reason := ""
## Off the wheels: bounced, tipping, sliding on its side or belly. Contact points on the airframe
## push against the ground (rigid body) instead of the normal sit-on-the-gear handling.
var tumbling := false
var main_rotor_struck := false       # blades hit the ground: no lift, the rotor stops
var tail_rotor_struck := false
var gear_collapsed := false          # a crash landing flattened the gear: it sits on its belly
var legs_flat := false               # and a crash broke the legs off flat against it
var gear_up := false                 # retractable gear raised (or on its way): lands on its belly too
## Things that happened on contact since the last pop_impacts(): [{text, level (1 caution,
## 2 warning), part (gear, fuselage, main_rotor, tail_rotor), speed (m/s), crash (bool: a crash
## landing the player is told about)}].
var impacts: Array = []
## Hits hard enough to bend the airframe, since the last pop_blows(): [where on it (model frame), the
## way the surface pushed back (model frame), speed (m/s), the slide along it (model frame), part].
var blows: Array = []
const BEND_SPEED := 5.0              # m/s from which metal bends (wheels: once they collapse)
var _crumple := PackedVector3Array() # how far each contact point has been pushed in
var _blow_at := {}                   # part -> [time, speed] of its last blow

## Rotor speed the engines hold, 0..1: below 1 with the power levers back at ground idle (FullPit).
var governor := 1.0

# Damage hooks, written every step by HeliDamageModel (or anything else). Undamaged values are
# the defaults, so the flight model flies exactly as before without a damage model.
var power_available := 1.0           # fraction of full engine power (0 = both engines out)
var rotor_thrust_scale := 1.0        # main rotor lift (damaged blades lift less)
var rotor_brake := 0.0               # extra rotor RPM loss per second (seized transmission)
var yaw_authority := 1.0             # tail rotor effectiveness, scales the pedals
var tail_rotor_lost := false         # nothing opposes the main rotor torque: the nose swings right
var tail_off := false                # the whole tail boom is gone: no fin either, and the nose drops
var tail_off_pitch := 0.45           # rad/s of nose-down the lost tail weight asks for
var torque_yaw_rate := 2.2           # rad/s of yaw at full power with the tail rotor gone
var control_authority := 1.0         # pitch and roll response (wounded pilot, hydraulics)
var control_noise := 0.0             # uncommanded shaking of the attitude, 0..1
## Hydraulics lost (boost off): how quickly the attitude follows the stick, as a share of the
## normal response (heavy controls lag), and the attitude hold of assist goes with it.
var control_lag := 1.0
## Tail rotor pitch control jammed (cable or servo shot through): the pedals do nothing and the
## blades stay at the pitch they had, so the yaw now changes with the power: less collective
## swings the nose one way, more the other. Forward speed and the fin straighten it.
var pedals_jammed := false
## The pedal position the tail rotor blades are stuck at (read by the flight model while jammed).
var jammed_pedals := 0.0
## Something hanging under it (SlingLoad): the pull on the aircraft, N (world), and its turning moment,
## N m (body axes).
var ext_force := Vector3.ZERO
var ext_moment := Vector3.ZERO
var _noise_t := 0.0
var _droop := 0.0                    # how far ASSIST lets the lever's pull down to save the rotor speed
var _thrust_frac := 0.0              # lagged collective actually acting on the rotor
var _last_collective := 0.0
var _torque_yaw := 0.0
var _gust_t := 0.0
var _last_wind := Vector3.ZERO
var _heading_hold := INF
var _blade_stall := 0.0              # 0..1, past the top speed: read by the attitude shake
var _air_time := 0.0
var _last_impact_t := -10.0
var _t := 0.0

## Moments of inertia about the body axes (pitch, yaw, roll), kg m^2, after a UH-60.
var inertia := Vector3(52000.0, 50000.0, 8600.0)
var MAIN_ROTOR_CENTER := Vector3(0.0, 3.45, 0.0)
var MAIN_ROTOR_RADIUS := 8.18
var TAIL_ROTOR_CENTER := Vector3(0.4, 3.5, 10.0)
var TAIL_ROTOR_RADIUS := 1.68
## Tandem rotors (Chinook): a second main rotor disc (same radius) and no tail rotor to strike.
var MAIN_ROTOR_CENTER_2 := Vector3.ZERO
var TANDEM := false
## Where the airframe touches the ground, in the model frame: [point, kind]. Wheels (or skid
## ends) first: the first GEAR_COUNT entries are the landing gear.
var GEAR_COUNT := 3
var CONTACTS: Array = [
	[Vector3(-1.3, 0.0, -1.25), "gear"], [Vector3(1.3, 0.0, -1.25), "gear"], [Vector3(0.0, 0.0, 7.6), "gear"],
	[Vector3(0.0, 0.6, -4.5), "fuselage"],
	[Vector3(-1.15, 0.5, -3.2), "fuselage"], [Vector3(1.15, 0.5, -3.2), "fuselage"],
	[Vector3(-1.15, 0.5, 2.8), "fuselage"], [Vector3(1.15, 0.5, 2.8), "fuselage"],
	[Vector3(-1.15, 2.2, -2.6), "fuselage"], [Vector3(1.15, 2.2, -2.6), "fuselage"],
	[Vector3(-1.0, 2.5, 1.8), "fuselage"], [Vector3(1.0, 2.5, 1.8), "fuselage"],
	[Vector3(0.0, 3.7, 0.0), "fuselage"],
	[Vector3(0.0, 1.2, 9.6), "tail"], [Vector3(0.07, 4.0, 9.4), "tail"],
	[Vector3(-2.2, 1.3, 9.0), "tail"], [Vector3(2.2, 1.3, 9.0), "tail"],
]
const CONTACT_K := 300000.0          # N/m per point
const CONTACT_C := 27000.0           # N s/m per point
const CONTACT_MU := 0.55
## Springs and dampers that much stiffer, for an aircraft far heavier than a helicopter (PlaneFlightModel).
var contact_scale := 1.0
## How far below the wheels' ground line the origin sits when it lies on its belly, m.
var belly_drop := 0.35
## Speed into the ground, m/s: a hard landing, the gear collapses, wrecked.
var gear_limits := [3.5, 7.0, 11.0]

## Height of the terrain under a world position. Replace with a real terrain query. Water
## counts as the surface here (ground effect, radar altitude, rotor strikes on the water).
var ground_height: Callable = func(_p: Vector3) -> float: return 0.0
## Solid ground under the water (the river bed), for the wheels and the airframe. Unset: the
## same as ground_height (no water).
var bed_height: Callable
## The water surface height; -INF for none. Below it (over the bed) the airframe floats a little,
## drags heavily and sinks; water over the cabin floor floods it.
var water_level := -INF
## Things standing on the ground that the airframe and the rotors can hit: buildings, walls,
## towers, trees. Called with (centre, radius), returns [[AABB, kind], ...]; kind "solid"
## (masonry, hesco), "trunk" (a tree trunk) or "foliage" (a tree crown: soft to the airframe,
## deadly to the blades).
var obstacles: Callable
## The hardest hit (m/s into the surface) since the last reset: how rough the crash was on the
## people inside.
var worst_impact := 0.0
var ditched := false                 # came down in water deep enough to flood the cabin
var _near: Array = []                # obstacles near the aircraft this step
var _prev_pos := Vector3.ZERO
var _prev_basis := Basis.IDENTITY
var _hit_r := Vector3.ZERO           # and where on the airframe (model frame)
var _hit_probe: Array = []           # [depth, normal, surface] of the last _first_contact() hit


func _init() -> void:
	calibrate()


## Works the rotor out of the aircraft's numbers: after any of them change.
func calibrate() -> void:
	aero = RotorModel.new()
	if MAIN_ROTOR_RADIUS > 0.0:
		aero.setup(rotor, rotor_diameter * 0.5, TANDEM, mass * G, max_thrust_ratio)


func reset(at: Vector3, heading_deg: float = 0.0) -> void:
	aero.inflow = -1.0
	_droop = 0.0
	torque = 0.0
	shaft_w = 0.0
	load_g = 1.0
	pos = at
	vel = Vector3.ZERO
	ang_vel = Vector3.ZERO
	basis = Basis(Vector3.UP, deg_to_rad(-heading_deg))
	on_ground = true
	crashed = false
	crash_reason = ""
	collective = 0.0
	_thrust_frac = 0.0
	_last_collective = 0.0
	_torque_yaw = 0.0
	_heading_hold = INF
	in_vortex_ring = false
	vortex = 0.0
	blade_stall = 0.0
	in_blade_stall = false
	tumbling = false
	main_rotor_struck = false
	tail_rotor_struck = false
	gear_collapsed = false
	legs_flat = false
	worst_impact = 0.0
	ditched = false
	_near = []
	_prev_pos = pos
	_prev_basis = basis
	impacts.clear()
	straighten()
	_air_time = 0.0
	ext_force = Vector3.ZERO
	ext_moment = Vector3.ZERO
	clear_damage()


## Back to an undamaged aircraft.
func clear_damage() -> void:
	power_available = 1.0
	rotor_thrust_scale = 1.0
	rotor_brake = 0.0
	yaw_authority = 1.0
	tail_rotor_lost = false
	tail_off = false
	control_authority = 1.0
	control_noise = 0.0
	control_lag = 1.0
	pedals_jammed = false
	jammed_pedals = 0.0


## What happened on contact since the last call (see `impacts`).
func pop_impacts() -> Array:
	var out := impacts.duplicate()
	impacts.clear()
	return out


func pop_blows() -> Array:
	var out := blows.duplicate()
	blows.clear()
	return out


## The dents beaten out again.
func straighten() -> void:
	blows.clear()
	_crumple.clear()
	_blow_at.clear()


## How far (m) a hit at `speed` m/s pushes the skin in.
static func crumple_depth(speed: float) -> float:
	return clampf((speed - 3.5) * 0.045, 0.05, 0.65)


## The airframe hit something at `r` (model frame) with `speed`; `n`, `slide`: world frame.
func _note_blow(part: String, surface: String, r: Vector3, n: Vector3, slide: Vector3, speed: float) -> void:
	if surface == "water" or surface == "foliage" or surface == "" or speed < (float(gear_limits[1]) if part == "gear" else BEND_SPEED):
		return
	var last: Array = _blow_at.get(part, [-10.0, 0.0])
	if _t - float(last[0]) < 0.5 and speed < float(last[1]) * 1.25:
		return
	_blow_at[part] = [_t, speed]
	var to_body := basis.inverse()
	var nb := (to_body * n).normalized()
	if nb.y > 0.5 and speed > float(gear_limits[2]) * (1.0 if part == "gear" else 0.8):
		legs_flat = true
		gear_collapsed = true
	blows.append([r, nb, speed, to_body * slide, part])
	if part == "gear":
		return
	# the points near it are pushed in as well, so the wreck lies lower and the metal takes up the blow
	if _crumple.size() != CONTACTS.size():
		_crumple.resize(CONTACTS.size())
	for i in range(GEAR_COUNT, CONTACTS.size()):
		var d := (CONTACTS[i][0] as Vector3).distance_to(r)
		var p := _crumple[i] + nb * crumple_depth(speed) * (1.0 - smoothstep(0.5, 2.0, d))
		_crumple[i] = p.limit_length(0.6)


func step(dt: float) -> void:
	_t += dt
	_prev_pos = pos
	_prev_basis = basis
	_gather_near(dt)
	var weight := mass * G
	var gh: float = ground_height.call(pos)
	var height := pos.y - gh
	var air := vel - _wind_at(dt)
	var vb := basis.inverse() * air
	var across := Vector2(vb.x, vb.z).length()
	var rho := air_density()
	var power := power_available if engine_on else 0.0
	if governor < 1.0 and rpm > governor + 0.01:
		power = 0.0                       # levers at idle: the rotor coasts down to what they hold
	var freewheel := 1.0 - minf(power * 2.0, 1.0)

	# --- thrust ----------------------------------------------------------------------------
	# the blades take a moment to change pitch, and the air through the disc another (RotorModel)
	_thrust_frac = lerpf(_thrust_frac, collective, 1.0 - exp(-dt / (thrust_lag * 0.6)))
	# ASSIST with the engines whole: pulled past what they give, it holds some of the lever back
	# before the rotor slows down much
	var guard := smoothstep(0.6, 0.95, power) if assist and not on_ground else 0.0
	_droop = lerpf(_droop, clampf((minf(governor, 1.0) - 0.02 - rpm) * 9.0, 0.0, 0.6) * guard, 1.0 - exp(-dt * 5.0))
	var hub_height := height + MAIN_ROTOR_CENTER.y
	var thrust := aero.step(dt, _thrust_frac * (1.0 - _droop), rpm, vb.y, across, rho, hub_height, rotor_thrust_scale)
	_turn_rotor(dt, power, rho)
	var authority := clampf((rpm - 0.35) / 0.65, 0.0, 1.0)
	if main_rotor_struck or crashed:
		thrust = 0.0
		authority = 0.0
	# the wash pushes down on the fuselage until it is blown behind it
	thrust *= 1.0 - RotorModel.DOWNLOAD * (1.0 - smoothstep(5.0, 15.0, across))
	# vortex ring state: sinking into your own downwash with power on and little forward speed
	# (over about 800 ft/min down, under about 15 kt) the rotor loses lift and shudders
	var sink := -air.y
	var horiz := Vector2(air.x, air.z).length()
	var vrs := smoothstep(3.5, 7.0, sink) * (1.0 - smoothstep(5.0, 9.0, horiz)) * smoothstep(0.25, 0.4, _thrust_frac)
	if dangers:
		vrs = _build_vortex(dt, sink, horiz, height, 1.0 - freewheel)
		in_vortex_ring = vortex > 0.2 and not on_ground
		# the blades churn their own downwash: more pitch only feeds the ring, so the lift stays
		# under half of what holds the aircraft up until it flies out sideways, or falls so fast that the
		# air comes up through the disc again (some 3,500 ft/min)
		var churned := minf(thrust * 0.6, lerpf(VORTEX_LIFT, 1.0, smoothstep(0.8, 1.6, sink / downwash())) * (weight - minf(ext_force.y, 0.0)))
		thrust = lerpf(thrust, minf(thrust, churned), vrs)
	else:
		in_vortex_ring = vrs > 0.3 and not on_ground      # (the lost lift is in the inflow already)

	# retreating blade stall (dangers): some of the lift goes, more of it on a tandem, which has a
	# stalled side on each rotor and so sinks instead of rolling
	var load := thrust / maxf(weight, 1.0)
	thrust *= 1.0 - blade_stall * (0.35 if TANDEM else 0.25)
	# with no lift on it a hinged rotor hardly turns the aircraft, a seesaw (Huey, Cobra) not at all
	if not on_ground:
		authority *= clampf(aero.hub + (1.0 - aero.hub) * load, 0.05, 1.0)

	var up := basis.y
	var force := up * thrust + Vector3.DOWN * weight

	# stub wings: they carry more the faster it flies, less with the nose down
	if aero.wing > 0.0 and vb.z < -1.0:
		var fast := -vb.z / (top_speed_kt / KT)
		force += up * aero.wing * weight * fast * fast * clampf(1.0 + 3.0 * atan2(-vb.y, -vb.z), 0.0, 1.8)

	# --- drag in body axes -----------------------------------------------------------------
	# the published drag area nose on (three times that flying backwards), the fuselage's side and plan,
	# and the turning blades themselves
	var q := 0.5 * rho
	var size := aero.radius * aero.radius * (1.5 if TANDEM else 1.0)
	var drag_b := Vector3(-q * 0.42 * size * vb.x * absf(vb.x), -q * 0.35 * size * vb.y * absf(vb.y) * (1.0 - smoothstep(10.0, 25.0, across) * 0.7),
		-q * aero.flat_plate * (1.0 if vb.z < 0.0 else 3.0) * vb.z * absf(vb.z))
	if across > 0.1:
		var blade := aero.blade_drag(rpm, across, rho) / across
		drag_b.x -= vb.x * blade
		drag_b.z -= vb.z * blade
	# past the top speed the advancing blades near the speed of sound and the retreating ones stall
	var over := maxf(-vb.z - top_speed_kt / KT, 0.0)
	drag_b.z += q * aero.flat_plate * over * over * 6.0
	if dangers:
		_stall_blades(dt, Vector2(vb.y, vb.z).length() if vb.z < 0.0 else 0.0, load)
	else:
		_blade_stall = smoothstep(4.0, 12.0, over)
	# the tail rotor holds the nose straight by pushing the whole aircraft sideways: ASSIST leans against it,
	# without it a Black Hawk drifts to the right until you hold about three degrees of left bank
	if not assist and not TANDEM and not tail_rotor_lost and not tail_rotor_struck and not on_ground:
		drag_b.x -= _torque_sign() * shaft_w / (aero.omega * maxf(rpm, 0.5)) / maxf(TAIL_ROTOR_CENTER.z, 3.0) * (1.0 - 0.6 * smoothstep(20.0, 45.0, across))
	force += basis * drag_b + ext_force

	vel += force / mass * dt
	load_g = lerpf(load_g, force.dot(up) / weight + up.y, 1.0 - exp(-dt * 8.0))

	# --- attitude --------------------------------------------------------------------------
	var fwd := -basis.z
	var right := basis.x
	var pitch := asin(clampf(fwd.y, -1.0, 1.0))        # nose up +
	var bank := -asin(clampf(right.y, -1.0, 1.0))      # right wing down +

	var target: Vector3
	if assist:
		# attitude mode: the stick sets a pitch and bank angle, and letting go levels the aircraft
		var want_pitch := -cyclic.y * deg_to_rad(assist_pitch_limit())
		if want_pitch < 0.0:
			want_pitch = maxf(want_pitch, -_nose_down_for_speed(-vb.z))
		var want_bank := cyclic.x * deg_to_rad(assist_bank_limit())
		# how hard the attitude is chased: a slow airframe (low response) chased as hard as a quick
		# one overshot the angle asked for by 15-20 % and rocked back past level on release, which
		# felt wobbly rather than heavy; scaling the gain keeps them all equally well damped
		var att_gain := minf(2.2, 0.65 * response) * (1.15 if agile else 1.0)
		target = Vector3((want_pitch - pitch) * att_gain, -pedals * yaw_rate, -(want_bank - bank) * att_gain)
		target.x = clampf(target.x, -pitch_rate, pitch_rate)
		target.z = clampf(target.z, -roll_rate, roll_rate)
	else:
		# rate mode: the stick sets how fast the aircraft pitches and rolls, like the real thing
		target = Vector3(-cyclic.y * pitch_rate, -pedals * yaw_rate, -cyclic.x * roll_rate)
		# a light hand on it (SAS): drifts back toward level, faster the further it is off
		target.x -= pitch * RATE_SAS
		target.z += bank * RATE_SAS
	var hold := control_authority * (1.0 - 0.45 * blade_stall) * (1.0 - 0.35 * vortex)
	target.x *= hold
	target.z *= hold
	if blade_stall > 0.0:
		# the retreating side stops lifting; a quarter turn later the disc tips back and to that side:
		# nose up, rolling left on an anticlockwise rotor, right on a clockwise one
		target.x += STALL_PITCH * blade_stall
		if not TANDEM:
			target.z -= STALL_ROLL * blade_stall * _torque_sign()
	if pedals_jammed:
		# the pedals do nothing: the blades stay where they were when the control went. In fast
		# flight the fin and the airflow straighten the nose, so a jammed pedal matters less there
		target.y = -jammed_pedals * yaw_rate * (1.0 - 0.7 * smoothstep(15.0, 45.0, maxf(-vb.z, 0.0)))
	target.y *= 0.0 if tail_rotor_struck else yaw_authority
	# coordinated turn and weathervaning once moving
	var fwd_speed := maxf(-vb.z, 0.0)
	var turn_blend := smoothstep(12.0, 25.0, fwd_speed)
	target.y += -G * tan(clampf(bank, -1.2, 1.2)) / maxf(fwd_speed, 12.0) * turn_blend
	target.y += -vb.x * 0.04 * turn_blend
	target *= authority
	# flapback: the advancing blade lifts more, tipping the disc and the nose up with speed;
	# assist trims it out, in rate mode you hold a little forward stick at cruise
	target.x += flapback * fwd_speed * authority * (0.15 if assist else 1.0)
	# torque reaction: the tail rotor is trimmed for the hover; more collective than that swings
	# the nose against the rotor's turn (right for an anticlockwise rotor, left for a clockwise
	# one) until the pedals, or assist's heading hold, catch it
	_last_collective = collective
	var pull := shaft_w / maxf(rpm, 0.5) / aero.hover_w      # torque, 1 in a hover
	# With the engines gone the main rotor stops pulling the nose round, but the tail rotor is
	# still pushing what it was trimmed for the hover: the nose kicks the way the blades turn
	# (left on a UH-60) until the pedals catch it
	var drive := minf(power * 2.0, 1.0)
	var trim := 0.5 if not (tail_rotor_lost or tail_rotor_struck) else 0.5 * drive
	_torque_yaw = (0.5 * pull - trim) * torque_kick * rpm * _torque_sign() * (1.0 - 0.75 * smoothstep(12.0, 35.0, fwd_speed))
	if on_ground:
		# wheels on the ground: tyre friction holds the nose against the small torque change
		# (flat pitch is far below the hover trim, which swung every parked or landed aircraft
		# round to the right); only the pedals turn it here
		_torque_yaw = 0.0
	target.y += _torque_yaw * authority
	# assist: hold the heading while the pedals are centred and the aircraft is slow. The heading
	# is caught once the yaw from the pedals has died away, not the moment they are let go:
	# catching it mid-turn dragged the nose back past where it stopped (a heavy one 15-20 deg)
	# (ASSIST OFF too: the yaw damper keeps a small turn or a collective change from winding up
	# into a spin in the hover)
	if absf(pedals) < 0.05 and fwd_speed < 12.0 and not on_ground and not tail_rotor_lost and not tail_rotor_struck \
			and not pedals_jammed:
		var hdg := atan2(basis.z.x, basis.z.z)
		if _heading_hold == INF and absf(ang_vel.y) < 0.12:
			_heading_hold = hdg
		# ASSIST OFF: only a yaw damper - the torque still swings the nose a few degrees before it
		# catches it, and the pedals are yours
		var hold_gain := 4.0 if assist else 1.0
		if _heading_hold != INF:
			target.y += clampf(wrapf(_heading_hold - hdg, -PI, PI) * hold_gain, -yaw_rate, yaw_rate) * authority * yaw_authority
		if assist:
			target.y -= _torque_yaw * authority * 0.8
	else:
		_heading_hold = INF
		if assist and absf(pedals) < 0.05 and not pedals_jammed and not tail_rotor_lost and not tail_rotor_struck:
			target.y -= _torque_yaw * authority * 0.8
	# gusts rock a light airframe more than a heavy one
	if not on_ground and turbulence > 0.0:
		var tg := _gust_t
		var rock := Vector3(sin(tg * 1.9 + 0.5) + 0.5 * sin(tg * 4.3), 0.4 * sin(tg * 1.3 + 2.0), sin(tg * 2.3 + 1.5) + 0.5 * sin(tg * 5.1))
		target += rock * 0.03 * minf(turbulence, 1.8) * gust_response * gust_response
	if _blade_stall > 0.0:
		var t3 := _t * 11.0
		target += Vector3(0.6 + 0.4 * sin(t3 * 1.1), 0.0, sin(t3 * 1.9)) * _blade_stall * 0.35
	if vrs > 0.0:
		var t2 := _gust_t * 9.0
		target += Vector3(sin(t2 * 1.3), 0.3 * sin(t2 * 0.7), sin(t2 * 1.7 + 1.0)) * vrs * 0.5
	# main rotor torque swings the nose round (right on an anticlockwise rotor) when the tail
	# rotor is gone; less with the power
	# off (autorotation) and in fast forward flight, where the tail fin keeps it straight
	if tail_rotor_lost or tail_rotor_struck:
		var twist := 0.5 * pull * rpm
		var fin := 0.0 if tail_off else 0.85 * smoothstep(15.0, 45.0, fwd_speed)
		target.y += torque_yaw_rate * twist * (1.0 - fin) * _torque_sign()
	if tail_off and not on_ground:
		# the centre of gravity jumps forward: the nose goes down and the cyclic can't hold it
		target.x -= tail_off_pitch
	if control_noise > 0.0:
		_noise_t += dt
		var t := _noise_t
		target += Vector3(sin(t * 2.3) + 0.5 * sin(t * 7.1), 0.6 * sin(t * 1.7 + 1.0), sin(t * 3.1 + 2.0) + 0.5 * sin(t * 6.3)) * control_noise * 0.6

	if on_ground and not tumbling:
		target.x = 0.0
		target.z = 0.0
		target.y *= 0.5
	# the airframe has inertia: rates move toward the target no faster than the rotor can push
	# (the tail rotor answers the pedals quicker than the disc tilts: yaw follows twice as fast)
	var resp := response * control_lag
	var want := ang_vel.lerp(target, 1.0 - exp(-dt * resp))
	want.y = lerpf(ang_vel.y, target.y, 1.0 - exp(-dt * resp * 2.0))
	# (in contact with the ground the airframe physics moves it; only the rotor's own authority acts)
	var step_max := max_ang_accel * dt * (authority if tumbling else maxf(authority, 0.2))
	ang_vel += Vector3(clampf(want.x - ang_vel.x, -step_max.x, step_max.x),
		clampf(want.y - ang_vel.y, -step_max.y, step_max.y),
		clampf(want.z - ang_vel.z, -step_max.z, step_max.z))

	ang_vel += ext_moment / inertia * dt
	if tumbling:
		_rigid_step(dt)
	else:
		_rotate(dt)
		pos += vel * dt
	_rotor_strikes()
	_check_flooded()

	# --- ground contact --------------------------------------------------------------------
	if tumbling:
		_leave_tumbling(dt)
		return
	if not on_ground:
		# touching down (or flying into a hill, a wall or a tree): the contact points take it from
		# the first touch until it sits still on its wheels, so a tilted, fast or hard arrival
		# tips, bounces and slides the way it would
		if _sweep_obstacles():
			return
		var hit := _first_contact(0)
		if hit >= 0:
			_start_tumbling(CONTACTS[hit][1], _hit_probe)
		return
	# sitting on the wheels
	gh = _solid_h(pos)
	var rest := gh - (leg_drop() if _on_belly() else 0.0)
	if pos.y <= rest:
		pos.y = rest
		vel.y = maxf(vel.y, 0.0)
	elif pos.y > rest + 0.05:
		on_ground = false
		return
	# the airframe touching anywhere but the wheels (tail on a slope): the contact points take over
	var touch := _first_contact(GEAR_COUNT)
	if touch >= 0:
		_start_tumbling(CONTACTS[touch][1], _hit_probe)
		return

	if on_ground:
		# wheels with brakes on: bleed off horizontal speed, settle level, keep heading
		var f := exp(-dt * 2.5)
		vel.x *= f
		vel.z *= f
		# sit on the slope: keep the heading, match the ground's tilt under the wheels
		var n := _ground_normal()
		var f2 := -basis.z
		f2 = (f2 - n * f2.dot(n)).normalized()
		if f2.length() < 0.5:
			f2 = Vector3.FORWARD
		var settled := Basis(n.cross(-f2).normalized(), n, -f2).orthonormalized()
		basis = Basis(basis.get_rotation_quaternion().slerp(settled.get_rotation_quaternion(), 1.0 - exp(-dt * 4.0)))
		# too steep to sit on, or skidding along fast: the airframe physics decides what happens
		if n.y < cos(deg_to_rad(18.0)) or Vector2(vel.x, vel.z).length() > 15.0:
			_start_tumbling("")


## The obstacles the aircraft could reach in this step, into _near.
func _gather_near(dt: float) -> void:
	_near = []
	if obstacles.is_valid():
		# only what reaches up to the lowest the airframe or the blades can be (level: the wheels)
		var reach := _reach() + vel.length() * dt + 1.0
		var lowest := pos.y - 1.5 - reach * (1.0 - clampf(basis.y.y, 0.0, 1.0)) + minf(vel.y * dt, 0.0)
		for o: Array in obstacles.call(pos, reach):
			if (o[0] as AABB).end.y > lowest:
				_near.append(o)


const VORTEX_LIFT := 0.45            # of the weight: all a rotor deep in the ring can hold
const STALL_ROLL := 1.1              # rad/s
const STALL_PITCH := 0.35            # rad/s

## The speed of the air the rotor pushes down in a hover, m/s: what a descent is measured against.
func downwash() -> float:
	var disc := PI * MAIN_ROTOR_RADIUS * MAIN_ROTOR_RADIUS * (1.8 if TANDEM else 1.0)
	return sqrt((mass * G - minf(ext_force.y, 0.0)) / (2.0 * 1.225 * disc))


## The vortex ring builds up over a second or two while the aircraft sinks into its own downwash with
## the power on (from about half the downwash speed: some 1,100 ft/min in a UH-60, under about 20 kt), and
## clears once it flies out of it or the lever is down. Close to the ground there is no room for one.
## Returns how much of the lift it takes, 0..1: the first third only shakes.
func _build_vortex(dt: float, sink: float, horiz: float, height: float, driven: float) -> float:
	var w := downwash()
	var feed := smoothstep(0.42, 0.7, sink / w) * (1.0 - smoothstep(0.6, 0.95, horiz / w)) \
			* smoothstep(0.12, 0.25, _thrust_frac) * smoothstep(0.3, 0.7, height / rotor_diameter) * driven
	if on_ground or tumbling or crashed or main_rotor_struck:
		feed = 0.0
	vortex = move_toward(vortex, feed, dt / (VORTEX_BUILDS if feed > vortex else VORTEX_CLEARS))
	return smoothstep(0.3, 1.0, vortex)


## Somebody else flies it (an autopilot): no player's dangers.
func still_rotor_dangers() -> void:
	dangers = false
	vortex = 0.0
	blade_stall = 0.0
	in_vortex_ring = false
	in_blade_stall = false


const VORTEX_BUILDS := 2.2           # s
const VORTEX_CLEARS := 1.2


## The airspeed at which the retreating blade starts to stall, m/s: a little over the top speed in
## level flight, less when the blades work harder (hard turns, pulled lever, a load) or turn slower.
func stall_speed_now(load: float) -> float:
	return top_speed_kt / KT * (1.12 - 0.17 * clampf(load - 1.15, 0.0, 1.5)) * clampf(rpm, 0.6, 1.0)


func _stall_blades(dt: float, speed: float, load: float) -> void:
	var at := stall_speed_now(load)
	var want := smoothstep(1.0, 1.15, speed / at)
	if on_ground or tumbling or crashed or main_rotor_struck or rpm < 0.4:
		want = 0.0
	blade_stall = move_toward(blade_stall, want, dt / (1.0 if want > blade_stall else 0.6))
	in_blade_stall = blade_stall > 0.08
	# it shudders before it lets go
	_blade_stall = 0.0 if on_ground else maxf(blade_stall, 0.35 * smoothstep(0.97, 1.0, speed / at))


## The turning rotor: the engines give what it takes to hold the speed, up to what they and the gearbox can;
## short of that it slows down. With no engine the air coming up through it drives it, or it runs down.
func _turn_rotor(dt: float, power: float, rho: float) -> void:
	var have := aero.engine_limit(rho, power) * minf(rpm / 0.92, 1.0)
	var j := aero.spin * aero.omega * aero.omega
	shaft_w = 0.0
	if main_rotor_struck:
		rpm = move_toward(rpm, 0.0, dt * 1.2)    # what's left of the blades stops quickly
	elif power > 0.0 and on_ground and rpm < 0.85:
		shaft_w = minf(have * 0.5, maxf(aero.needs_w, 0.0) + j * rpm / spool_up_time)
		rpm = minf(rpm + dt / spool_up_time, governor)      # starting up
	elif power > 0.0:
		var asked := aero.needs_w + j * maxf(rpm, 0.2) * clampf((governor - rpm) * 2.5, -1.0 / 4.0, 1.0 / spool_up_time)
		shaft_w = clampf(asked, 0.0, have)
		rpm += (shaft_w - aero.needs_w) / (j * maxf(rpm, 0.2)) * dt
	else:
		var falls := aero.needs_w / (j * maxf(rpm, 0.2))
		rpm -= dt * (maxf(falls, 1.0 / spool_down_time) if on_ground else falls)
	rpm = clampf(rpm - rotor_brake * dt, 0.0, 1.12)
	torque = shaft_w / (maxf(rpm, 0.3) * aero.gearbox_kw * 1000.0)


## kg/m^3 at this height.
func air_density() -> float:
	return RotorModel.RHO0 * exp(-maxf(pos.y, 0.0) / 9200.0)


## Lever that carries `lift` N along the shaft, climbing at `climb` m/s: what the autopilots start from.
func lever_for(lift: float, climb := 0.0) -> float:
	var vb := basis.inverse() * (vel - _last_wind)
	var across := Vector2(vb.x, vb.z).length()
	var height := pos.y - float(ground_height.call(pos)) + MAIN_ROTOR_CENTER.y
	var up := climb * basis.y.y + vb.y - vel.y * basis.y.y
	return clampf(aero.lever_for(lift / maxf(rotor_thrust_scale, 0.2) / (1.0 - RotorModel.DOWNLOAD * (1.0 - smoothstep(5.0, 15.0, across))),
		rpm, up, across, air_density(), height), 0.0, 1.0)


## The torque it takes to go on as it does now: for an aircraft that is shown and not flown here (a replay, a
## friend's in co-op).
func steady_torque() -> float:
	if on_ground or not engine_on or rpm < 0.6 or MAIN_ROTOR_RADIUS <= 0.0:
		return 0.15 * rpm if engine_on else 0.0
	var vb := basis.inverse() * vel
	var height := pos.y - float(ground_height.call(pos)) + MAIN_ROTOR_CENTER.y
	var w := aero.power_for(mass * G, rpm, vb.y, Vector2(vb.x, vb.z).length(), air_density(), height)
	return clampf(w, 0.0, aero.engine_limit(air_density())) / (rpm * aero.gearbox_kw * 1000.0)


## The heaviest it can be and still hover with the power it has now, its wheels this high over the ground, kg.
func hover_mass(wheels := 1.0e4) -> float:
	return aero.hover_limit(air_density(), power_available, wheels + MAIN_ROTOR_CENTER.y) * rotor_thrust_scale / G


## The drag nose on at `v` m/s in level flight, N.
func drag_at(v: float) -> float:
	var rho := air_density()
	return 0.5 * rho * aero.flat_plate * v * v + aero.blade_drag(rpm, v, rho)


## ASSIST: the nose-down angle (rad) that still suits the speed: that which holds the speed asked for,
## and more the further it is from it.
func _nose_down_for_speed(v: float) -> float:
	var top := top_speed_kt / KT * (1.1 if agile else 1.0)
	if speed_hold and not agile:
		var full := deg_to_rad(max_assist_pitch)
		top *= sqrt(tan(clampf(cyclic.y, 0.0, 1.0) * full) / tan(full))
	return maxf(atan(drag_at(top) / (mass * G)) + (top - v) * (0.03 if agile else 0.022), 0.0)


## Steady wind plus gusts (turbulence 0 = still air). Both grow with height: near the ground
## the wind is slowed by friction (about half at the wheels, full from 60 m up), and the gusts
## fade more, so a landing is steadier than flight at height.
func _wind_at(dt: float) -> Vector3:
	_gust_t += dt
	var t := _gust_t
	var h := clampf((pos.y - float(ground_height.call(pos))) / 60.0, 0.0, 1.0)
	var gust := Vector3(sin(t * 0.37) + 0.5 * sin(t * 1.13 + 2.0), 0.35 * sin(t * 0.71 + 1.0), sin(t * 0.29 + 4.0) + 0.5 * sin(t * 0.97))
	# stronger winds gust harder (about a third of the wind speed in a storm)
	var gust_size := 1.6 + 0.12 * Vector2(wind.x, wind.z).length()
	_last_wind = wind * (0.5 + 0.5 * h) + gust * gust_size * gust_response * turbulence * (0.2 + 0.8 * h)
	return _last_wind


## The wind (with gusts) acting on the aircraft at the last step, m/s world: for the HUD and
## the dust, which drift with it.
func wind_now() -> Vector3:
	return _last_wind


func _ground_normal() -> Vector3:
	var d := 2.0
	var hx: float = _solid_h(pos + Vector3(d, 0, 0)) - _solid_h(pos - Vector3(d, 0, 0))
	var hz: float = _solid_h(pos + Vector3(0, 0, d)) - _solid_h(pos - Vector3(0, 0, d))
	return Vector3(-hx, 2.0 * d, -hz).normalized()


## The aircraft can't fly any more. It keeps moving: the wreck slides and rolls to a stop.
func _crash(reason: String) -> void:
	if crashed:
		return
	crashed = true
	crash_reason = reason
	engine_on = false


func _impact(text: String, level: int, part: String, speed: float, crash: bool, surface := "ground") -> void:
	impacts.append({"text": text, "level": level, "part": part, "speed": speed, "crash": crash, "surface": surface})


## +1 where more torque turns the nose left (yaw left is +): a clockwise rotor; -1 anticlockwise.
func _torque_sign() -> float:
	return 1.0 if rotor_clockwise else -1.0


func _rotate(dt: float) -> void:
	basis = basis * Basis(Vector3.RIGHT, ang_vel.x * dt)
	basis = basis * Basis(Vector3.UP, ang_vel.y * dt)
	basis = basis * Basis(Vector3.BACK, ang_vel.z * dt)
	basis = basis.orthonormalized()


# --- airframe on the ground: contact points, rotor strikes ---------------------------------
func _contact_point(i: int) -> Vector3:
	var p: Vector3 = CONTACTS[i][0]
	if _on_belly() and i < GEAR_COUNT:
		p.y += leg_drop()
	elif i < _crumple.size():
		p += _crumple[i]
	return p


## How much lower than its wheels it lies on its belly: the legs folded up part of the way, or
## flattened altogether.
func leg_drop() -> float:
	if not legs_flat:
		return belly_drop
	var belly := INF
	for i in range(GEAR_COUNT, CONTACTS.size()):
		belly = minf(belly, (CONTACTS[i][0] as Vector3).y)
	return maxf(belly_drop, belly) if belly < INF else belly_drop


func _on_belly() -> bool:
	return gear_collapsed or gear_up


## The first contact point from `first` on that is in the ground, the water or an obstacle, or
## -1. What it touched is left in _hit_probe.
func _first_contact(first: int) -> int:
	for i in range(first, CONTACTS.size()):
		if tail_off and CONTACTS[i][1] == "tail":
			continue
		var pr := _probe(pos + basis * _contact_point(i))
		if pr[0] > 0.0:
			_hit_probe = pr
			_hit_r = _contact_point(i)
			return i
	return -1


## `probe`: what was hit ([depth, normal, surface], see _probe); empty = the ground below.
func _start_tumbling(part: String, probe: Array = []) -> void:
	if tumbling:
		return
	tumbling = true
	on_ground = true
	_air_time = 0.0
	if part != "":
		var n: Vector3 = probe[1] if probe.size() == 3 else Vector3.UP
		var surface: String = probe[2] if probe.size() == 3 else "ground"
		var vn := minf(vel.dot(n), 0.0)
		var hit := _hit_part(part, surface, n)
		var slide := vel - n * vel.dot(n)
		var hs := _hit_speed(hit, vn, slide.length())
		if probe.size() == 3:
			_note_blow(hit, surface, _hit_r, n, slide, hs)
		_classify_hit(hit, hs, surface)


## How the airframe meets a surface: the wheels only soak up a hit from below; anything coming
## at them sideways (a wall) hits the airframe. Water and tree crowns are their own kind.
func _hit_part(part: String, surface: String, n: Vector3) -> String:
	if surface == "water" or surface == "foliage":
		return surface
	if part == "gear" and n.y < 0.7:
		return "fuselage"
	return part


## How hard a hit is: the speed into the ground; the wheels and their struts soak up only that,
## while the airframe hitting first also digs in with the speed along the ground.
func _hit_speed(part: String, vn: float, vt: float) -> float:
	if part == "gear" or part == "water":
		return maxf(-vn, 0.0)
	if part == "foliage":
		return sqrt(vn * vn + vt * vt)        # branches whip past whichever way it goes through
	return sqrt(vn * vn + 0.25 * vt * vt) if vn < 0.0 else 0.0


## How bad a hit is. The gear (crashworthy, like the real one) takes up to about 11 m/s
## (2200 ft/min) without wrecking the aircraft; the bare airframe about 9 m/s.
func _classify_hit(part: String, speed: float, surface := "ground") -> void:
	worst_impact = maxf(worst_impact, speed)
	if _t - _last_impact_t < 0.4:
		return
	if part == "water":
		# ditching: water is soft at a walk and like concrete fast; the river floods the cabin anyway
		if speed > 14.0:
			_last_impact_t = _t
			_impact("CRASHED: hit the water at %d kt" % int(speed * KT), 2, "fuselage", speed, true, surface)
			_crash("Hit the water at %d kt" % int(speed * KT))
		elif speed > 5.0:
			_last_impact_t = _t
			_impact("HIT THE WATER", 1, "fuselage", speed, false, surface)
		return
	if part == "foliage":
		# skimming the treetops: branches bend and break, but fast they tear the skin
		if speed > 30.0:
			_last_impact_t = _t
			_impact("CRASHED: flew into the trees", 2, "fuselage", speed, true, surface)
			_crash("Flew into the trees at %d kt" % int(speed * KT))
		elif speed > 8.0:
			_last_impact_t = _t
			_impact("BRANCHES HIT THE AIRFRAME", 1, "fuselage", speed, false, surface)
		return
	if surface == "solid" or surface == "trunk":
		var what := "a tree" if surface == "trunk" else "a building"
		if speed > 9.0:
			_last_impact_t = _t
			_impact("CRASHED: hit %s at %d kt" % [what, int(speed * KT)], 2, "fuselage", speed, true, surface)
			_crash("Flew into %s at %d kt" % [what, int(speed * KT)])
		elif speed > 4.0:
			_last_impact_t = _t
			_impact("AIRFRAME HIT %s" % what.to_upper(), 2 if speed > 6.5 else 1, part, speed, speed > 6.5, surface)
		return
	var limits: Array = gear_limits if part == "gear" else [3.5, 7.0, 9.0]
	if speed > limits[2]:
		_last_impact_t = _t
		_impact("CRASHED: hit the ground at %d ft/min" % int(speed * FT * 60.0), 2, "fuselage", speed, true)
		_crash("Hit the ground at %d ft/min" % int(speed * FT * 60.0))
	elif speed > limits[1]:
		_last_impact_t = _t
		if part == "gear" and not gear_collapsed:
			gear_collapsed = true
			_impact("CRASH LANDING: landing gear collapsed", 2, "gear", speed, true)
		else:
			_impact("CRASH LANDING", 2, part, speed, true)
	elif speed > limits[0]:
		_last_impact_t = _t
		_impact("HARD LANDING" if part == "gear" else "AIRFRAME HIT THE GROUND", 1, part, speed, false)


## Rigid-body step: the rotor's forces were already added to vel; now the ground pushes back on
## every contact point (spring, damper, friction), in small substeps for stability.
func _rigid_step(dt: float) -> void:
	var n_sub := 4
	var h := dt / n_sub
	var worst := {}
	var worst_at := {}                       # the same -> [where on it, normal, slide]
	var any := false
	for _s in n_sub:
		var force := Vector3.ZERO
		var torque := Vector3.ZERO           # body frame
		for i in CONTACTS.size():
			if tail_off and CONTACTS[i][1] == "tail":
				continue                     # broken off
			var r := _contact_point(i)
			var w := pos + basis * r
			var pr := _probe(w)
			var depth: float = pr[0]
			if depth <= 0.0:
				continue
			any = true
			var n: Vector3 = pr[1]
			var surface: String = pr[2]
			var vp := vel + basis * ang_vel.cross(r)
			var vn := vp.dot(n)
			# remember the hardest hit of each part on each surface this step
			var kind: String = CONTACTS[i][1]
			var part := _hit_part(kind, surface, n)
			var hs := _hit_speed(part, vn, (vp - n * vn).length())
			var wkey := part + "/" + surface
			if hs > float(worst.get(wkey, 0.0)):
				worst[wkey] = hs
				worst_at[wkey] = [r, n, vp - n * vn]
			if surface == "water" or surface == "foliage":
				# water: a little buoyancy (it sinks: the cabin floods) and heavy drag; a tree
				# crown: springy branches that drag at the airframe and give way
				var soft := Vector3.ZERO
				if surface == "water":
					soft = n * mass * G * 0.035 * minf(depth, 1.0) - vp * mass * 0.09
				else:
					soft = n * maxf(CONTACT_K * 0.04 * minf(depth, 1.5) - CONTACT_C * 0.08 * vn, 0.0) - vp * 900.0 * contact_scale
				force += soft
				torque += r.cross(basis.inverse() * soft)
				continue
			var fn := contact_scale * maxf(CONTACT_K * minf(depth, 0.6) - CONTACT_C * vn, 0.0)
			var vt := vp - n * vn
			var ft := Vector3.ZERO
			var mu := CONTACT_MU * (0.6 if kind == "gear" and not _on_belly() else 1.0)
			if vt.length() > 0.001:
				ft = -vt.normalized() * minf(mu * fn, vt.length() * 40000.0 * contact_scale)
			var f := n * fn + ft
			force += f
			torque += r.cross(basis.inverse() * f)
		vel += force / mass * h
		ang_vel += Vector3(torque.x / inertia.x, torque.y / inertia.y, torque.z / inertia.z) * h
		# the ground scrapes energy out of the spin
		if any:
			ang_vel *= exp(-h * 0.6)
		_rotate(h)
		pos += vel * h
	on_ground = any
	for wkey: String in worst:
		var bits := wkey.split("/")
		var w: Array = worst_at[wkey]
		_note_blow(bits[0], bits[1], w[0], w[1], w[2], worst[wkey])
		_classify_hit(bits[0], worst[wkey], bits[1])


## Back on the wheels and still, or flying again.
func _leave_tumbling(dt: float) -> void:
	if not on_ground:
		_air_time += dt
		if _air_time > 0.25 and not crashed:
			tumbling = false
		return
	_air_time = 0.0
	# a wreck stays where it lands; on its side or upside down nothing more will fly
	if basis.y.y < 0.35 and vel.length() < 3.0:
		_crash("Rolled over")
	if crashed:
		return
	var wheels := 0
	for i in 3:
		var w := pos + basis * _contact_point(i)
		if w.y < _solid_h(w) + 0.05:
			wheels += 1
	var n := _ground_normal()
	if wheels == 3 and vel.length() < 0.6 and ang_vel.length() < 0.25 and basis.y.dot(n) > 0.95 and n.y > cos(deg_to_rad(16.0)):
		tumbling = false          # sitting on its wheels: back to normal ground handling
		on_ground = true


## The blade tips (every 30 degrees round the disc) and the tail rotor's rim: any of them in the
## ground while turning is a rotor strike.
func _rotor_strikes() -> void:
	if rpm < 0.15:
		return
	var discs: Array[Vector3] = [MAIN_ROTOR_CENTER]
	if TANDEM:
		discs.append(MAIN_ROTOR_CENTER_2)
	if not main_rotor_struck:
		for k in 12 * discs.size():
			var a := TAU * k / 12.0
			var tip: Vector3 = discs[k / 12] + Vector3(cos(a), 0.0, sin(a)) * MAIN_ROTOR_RADIUS
			var w := pos + basis * tip
			var what := ""
			if w.y < float(ground_height.call(w)):
				what = "water" if w.y < water_level and _solid_h(w) < water_level else "ground"
			else:
				# the blade, not just its tip: a wall or a tree can be under the middle of the disc
				for f in [1.0, 0.75, 0.5]:
					var bw: Vector3 = pos + basis * (discs[k / 12] + Vector3(cos(a), 0.0, sin(a)) * MAIN_ROTOR_RADIUS * f)
					what = _obstacle_at(bw)
					if what != "":
						break
			if what != "":
				main_rotor_struck = true
				var txt := {"ground": "", "water": ": BLADES HIT THE WATER", "foliage": ": BLADES HIT A TREE",
					"trunk": ": BLADES HIT A TREE", "solid": ": BLADES HIT A BUILDING"}
				_impact("MAIN ROTOR STRIKE" + str(txt[what]), 2, "main_rotor", rpm, true, what)
				_crash("Main rotor strike" + str(txt[what]).to_lower().replace(": blades", ", blades"))
				# the blades dig in: a violent kick against the rotor's turn and away from the hit
				ang_vel += Vector3(0.0, 1.8 * rpm, 0.0) + basis.inverse() * (basis * tip).normalized().cross(Vector3.UP) * 1.2 * rpm
				_start_tumbling("main_rotor")
				break
	if not tail_rotor_struck and not tail_off and not TANDEM:
		for k in 8:
			var a := TAU * k / 8.0
			var rim := TAIL_ROTOR_CENTER + Vector3(0.0, cos(a), sin(a)) * TAIL_ROTOR_RADIUS
			var w := pos + basis * rim
			if w.y < float(ground_height.call(w)) or _obstacle_at(w) != "":
				tail_rotor_struck = true
				tail_rotor_lost = true
				_impact("TAIL ROTOR STRIKE", 2, "tail_rotor", rpm, true)
				break


func _normal_at(p: Vector3) -> Vector3:
	var d := 1.0
	var hx: float = _solid_h(p + Vector3(d, 0, 0)) - _solid_h(p - Vector3(d, 0, 0))
	var hz: float = _solid_h(p + Vector3(0, 0, d)) - _solid_h(p - Vector3(0, 0, d))
	return Vector3(-hx, 2.0 * d, -hz).normalized()


# --- obstacles and water --------------------------------------------------------------------
## Solid ground (the river bed under water).
func _solid_h(p: Vector3) -> float:
	return float(bed_height.call(p)) if bed_height.is_valid() else float(ground_height.call(p))


## How far the airframe can reach from its origin: the rotor tips, the tail, the nose.
func _reach() -> float:
	var r := MAIN_ROTOR_CENTER.length() + MAIN_ROTOR_RADIUS
	r = maxf(r, TAIL_ROTOR_CENTER.length() + TAIL_ROTOR_RADIUS)
	if TANDEM:
		r = maxf(r, MAIN_ROTOR_CENTER_2.length() + MAIN_ROTOR_RADIUS)
	for c in CONTACTS:
		r = maxf(r, (c[0] as Vector3).length())
	return r


## What the world point w is in: [depth (<= 0: clear), outward normal, surface ("ground",
## "water", "solid", "trunk", "foliage", or "")]. Inside an obstacle the nearest face (not the
## bottom) pushes it out; a solid one wins over a tree crown.
func _probe(w: Vector3) -> Array:
	var best: Array = []
	for o: Array in _near:
		var b: AABB = o[0]
		if w.x <= b.position.x or w.x >= b.end.x or w.z <= b.position.z or w.z >= b.end.z \
				or w.y <= b.position.y or w.y >= b.end.y:
			continue
		var d := b.end.y - w.y
		var n := Vector3.UP
		for f: Array in [[w.x - b.position.x, Vector3.LEFT], [b.end.x - w.x, Vector3.RIGHT],
				[w.z - b.position.z, Vector3.FORWARD], [b.end.z - w.z, Vector3.BACK]]:
			if f[0] < d:
				d = f[0]
				n = f[1]
		var kind: String = o[1]
		var soft_now: bool = best.size() == 3 and best[2] == "foliage"
		if best.is_empty() or (soft_now and kind != "foliage") or ((kind == "foliage") == soft_now and d > float(best[0])):
			best = [d, n, kind]
	if not best.is_empty():
		return best
	var g := _solid_h(w)
	if w.y < g:
		return [g - w.y, _normal_at(w), "ground"]
	if w.y < water_level:
		return [water_level - w.y, Vector3.UP, "water"]
	return [0.0, Vector3.UP, ""]


## The kind of obstacle the point is inside, or "".
func _obstacle_at(w: Vector3) -> String:
	for o: Array in _near:
		if (o[0] as AABB).has_point(w):
			return o[1]
	return ""


## Fast flight into a thin wall can carry a contact point clean through it between two steps:
## follow each point along its path, and stop the aircraft where the first one meets a solid
## obstacle (the contact physics takes it from there). True if it hit something.
func _sweep_obstacles() -> bool:
	if _near.is_empty() or pos.distance_to(_prev_pos) < 0.3:
		return false
	var first_t := 2.0
	var first_i := -1
	var first_n := Vector3.UP
	var first_kind := ""
	for i in CONTACTS.size():
		if tail_off and CONTACTS[i][1] == "tail":
			continue
		var r := _contact_point(i)
		var a := _prev_pos + _prev_basis * r
		var b := pos + basis * r
		for o: Array in _near:
			if o[1] == "foliage":
				continue
			var hit := _segment_entry(a, b, o[0])
			if not hit.is_empty() and float(hit[0]) < first_t:
				first_t = hit[0]
				first_n = hit[1]
				first_i = i
				first_kind = o[1]
	if first_i < 0:
		return false
	# back to where it touched, a hair outside
	pos = _prev_pos.lerp(pos, maxf(first_t - 0.02, 0.0))
	_hit_probe = [0.0, first_n, first_kind]
	_hit_r = _contact_point(first_i)
	_start_tumbling(CONTACTS[first_i][1], _hit_probe)
	return true


## Where the segment a -> b first enters the box: [t 0..1, the face's outward normal], or [] if
## it doesn't (or starts inside).
static func _segment_entry(a: Vector3, b: Vector3, box: AABB) -> Array:
	if box.has_point(a):
		return []
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	var n := Vector3.ZERO
	for ax in 3:
		var lo := box.position[ax]
		var hi := box.end[ax]
		if absf(d[ax]) < 1e-6:
			if a[ax] < lo or a[ax] > hi:
				return []
			continue
		var ta := (lo - a[ax]) / d[ax]
		var tb := (hi - a[ax]) / d[ax]
		var face := Vector3.ZERO
		face[ax] = -1.0
		if ta > tb:
			var tmp := ta
			ta = tb
			tb = tmp
			face[ax] = 1.0
		if ta > t0:
			t0 = ta
			n = face
		t1 = minf(t1, tb)
		if t0 > t1:
			return []
	if n == Vector3.ZERO:
		return []
	return [t0, n]


## Water over the cabin floor floods it, and the engines with it: the aircraft is lost.
func _check_flooded() -> void:
	if ditched or water_level == -INF:
		return
	var cabin := pos + basis * Vector3(0.0, 1.2, 0.0)
	if cabin.y < water_level and _solid_h(cabin) < water_level:
		ditched = true
		_impact("DITCHED: the cabin is flooding", 2, "fuselage", 0.0, true, "water")
		_crash("Ditched in the river")


# --- readouts for the instruments and HUD ------------------------------------------------
## Speed through the air (the wind counts), knots.
func airspeed_kt() -> float:
	return (vel - _last_wind).length() * KT

func altitude_ft() -> float:
	return pos.y * FT

func radar_alt_ft() -> float:
	return maxf(0.0, pos.y - float(ground_height.call(pos))) * FT

func vertical_speed_fpm() -> float:
	return vel.y * FT * 60.0

func heading_deg() -> float:
	var f := -basis.z
	return fposmod(rad_to_deg(atan2(f.x, -f.z)), 360.0)

func pitch_deg() -> float:
	return rad_to_deg(asin(clampf(-basis.z.y, -1.0, 1.0)))

func bank_deg() -> float:
	return rad_to_deg(-asin(clampf(basis.x.y, -1.0, 1.0)))

## Stabilator schedule like the real aircraft: trailing edge 40 deg down in the hover,
## streamlining to about -5 deg at cruise.
func stabilator_deg() -> float:
	return lerpf(40.0, -5.0, clampf((airspeed_kt() - 30.0) / 110.0, 0.0, 1.0))


## Take an aircraft's numbers (AircraftDef.flight): mass, rates, rotors, ground contacts.
## Everything an aircraft's flight dict can set (configure), rotor and contact geometry included.
const CONFIG_KEYS := ["mass", "max_thrust_ratio", "spool_up_time", "spool_down_time", "pitch_rate", "roll_rate",
		"yaw_rate", "response", "rotor_diameter", "thrust_lag", "torque_kick", "rotor_clockwise", "inertia", "rotor",
		"top_speed_kt", "max_assist_pitch", "max_assist_bank", "agile_pitch", "agile_bank", "max_ang_accel", "flapback",
		"gust_response", "MAIN_ROTOR_CENTER", "MAIN_ROTOR_RADIUS", "TAIL_ROTOR_CENTER", "TAIL_ROTOR_RADIUS", "MAIN_ROTOR_CENTER_2", "TANDEM", "CONTACTS", "GEAR_COUNT"]


func configure(d: Dictionary) -> void:
	for k in ["mass", "max_thrust_ratio", "spool_up_time", "spool_down_time", "pitch_rate", "roll_rate",
			"yaw_rate", "response", "rotor_diameter", "thrust_lag", "torque_kick", "rotor_clockwise", "inertia", "rotor",
			"top_speed_kt", "max_assist_pitch", "max_assist_bank", "agile_pitch", "agile_bank", "max_ang_accel", "flapback",
			"gust_response"]:
		if d.has(k):
			set(k, d[k])
	MAIN_ROTOR_CENTER = d.get("main_rotor_center", MAIN_ROTOR_CENTER)
	MAIN_ROTOR_RADIUS = d.get("main_rotor_radius", MAIN_ROTOR_RADIUS)
	TAIL_ROTOR_CENTER = d.get("tail_rotor_center", TAIL_ROTOR_CENTER)
	TAIL_ROTOR_RADIUS = d.get("tail_rotor_radius", TAIL_ROTOR_RADIUS)
	MAIN_ROTOR_CENTER_2 = d.get("main_rotor_center_2", Vector3.ZERO)
	TANDEM = d.get("tandem", false)
	calibrate()
	if d.has("contacts") and not (d["contacts"] as Array).is_empty():
		CONTACTS = d["contacts"]
		GEAR_COUNT = d.get("gear_count", 3)


## Pitch (degrees, nose down) full forward stick asks for in assist: steeper in AGILE.
func assist_pitch_limit() -> float:
	if not agile:
		return max_assist_pitch
	return agile_pitch if agile_pitch > 0.0 else minf(max_assist_pitch * 1.5, 40.0)


## Bank (degrees) full sideways stick asks for in assist: steeper in AGILE.
func assist_bank_limit() -> float:
	if not agile:
		return max_assist_bank
	return agile_bank if agile_bank > 0.0 else minf(max_assist_bank + 15.0, 60.0)
