class_name RotorModel
extends RefCounted
## The aerodynamics of a helicopter's main rotor (plain math, no engine code): blade element and momentum
## theory, with the air the rotor pulls down through itself (the inflow) as a state of its own.
##
## What a pilot feels comes out of it by itself: less lever in ground effect, translational lift, the power
## curve with its lowest point at 60 to 80 kt, a climb limited by the engines and the gearbox, a rotor that
## slows down when more is asked than they give, thin air higher up, and autorotation (air from below drives
## the blades). Sources: Leishman, Principles of Helicopter Aerodynamics; the UH-60A's drag after Yeo, Bousman
## and Johnson (35.1 sq ft); blades, tip speeds and powers are the aircraft's published ones.
## SI units.

const RHO0 := 1.225
const LIFT_SLOPE := 5.73             # of a blade section, per rad
const INDUCED := 1.15                # real inflow costs this much more than the ideal one
const OVERTORQUE := 1.25             # nothing but the engines stops a pilot from pulling more than 100 %, up to here
const DOWNLOAD := 0.03               # of the lift in a hover pushes down on the fuselage

# The aircraft (AircraftDef.flight["rotor"]); these are the UH-60A's.
var blades := 4
var chord := 0.527
var radius := 8.18
var tip_speed := 221.0
var lock := 8.0                      # lift against blade inertia: a low one means heavy blades that keep turning
## Turning moment the hub gives with no lift on the rotor, as a share of the whole: 0 for a two-blade seesaw
## (Huey: no lift, no control), about 0.35 for hinged blades, 0.7 and more for a stiff hub (Bo 105).
var hub := 0.35
var tandem := false
var flat_plate := 3.26               # m^2, drag area nose on
var engine_kw := 2326.0              # all engines, sea level
var gearbox_kw := 2109.0             # what the transmission may take: 100 % torque
var wing := 0.0                      # share of the weight that stub wings carry at top speed

# Worked out from them.
var area := 210.0                    # discs, m^2
var solidity := 0.082
var omega := 27.0                    # rad/s at 100 %
var spin := 10000.0                  # the turning parts' moment of inertia, kg m^2
var low_pitch := 0.04                # blade angle at 75 % radius with the lever down, rad
var high_pitch := 0.27
var hover_w := 1.4e6                 # shaft power in a hover at the reference weight

# State.
var inflow := -1.0                   # m/s down through the disc, on top of the aircraft's own motion; < 0: not known yet
var thrust := 0.0
var needs_w := 0.0                   # shaft power it takes now (negative: the air drives it)
var loading := 0.0                   # blade loading over what the blades can carry: 1 = stalled


## `ratio`: hover lever = 1 / ratio at this weight, so each aircraft keeps its own feel of the lever.
func setup(d: Dictionary, r: float, two: bool, weight: float, ratio: float) -> void:
	for k: String in d:
		set(k, d[k])
	radius = r
	tandem = two
	area = PI * r * r * (1.8 if two else 1.0)
	solidity = blades * chord * r * (2.0 if two else 1.0) / area
	omega = tip_speed / r
	spin = blades * (2.0 if two else 1.0) * RHO0 * LIFT_SLOPE * chord * pow(r, 4.0) / lock * 1.1
	# the lowest pitch is rigged as on the real one: lever down at 75 kt the air holds the rotor at 102 %
	var v := 38.0
	var vt := tip_speed * 1.02
	var c := weight / (RHO0 * area * vt * vt * solidity)
	var vi := steady_inflow(weight, 0.0, v, RHO0)
	var up := -(INDUCED * vi + _profile(c, v / vt, vt, RHO0) * 1.15 / weight)
	low_pitch = _pitch_for(c, (up + vi) / vt, v / vt)
	var lift := weight / (1.0 - DOWNLOAD)
	vi = steady_inflow(lift, 0.0, 0.0, RHO0)
	c = lift / (RHO0 * area * tip_speed * tip_speed * solidity)
	high_pitch = low_pitch + (_pitch_for(c, vi / tip_speed, 0.0) - low_pitch) * ratio
	hover_w = power_for(lift, 1.0, 0.0, 0.0, RHO0)
	inflow = -1.0


## Blade angle that gives blade loading `c` at inflow ratio `lam` and advance ratio `mu`.
func _pitch_for(c: float, lam: float, mu: float) -> float:
	return 3.0 * (2.0 * c / LIFT_SLOPE + lam * 0.5) / (1.0 + 1.5 * mu * mu)


## What it takes to drag the blades round through the air, W: more the harder they lift.
func _profile(c: float, mu: float, vt: float, rho: float) -> float:
	var a := 6.0 * absf(c) / LIFT_SLOPE
	var cd := 0.0087 - 0.0216 * a + 0.4 * a * a
	return solidity * cd / 8.0 * (1.0 + 1.55 * mu * mu) * rho * area * vt * vt * vt


## Share of the inflow left when the ground stops the air under the disc (Cheeseman and Bennett).
func _ground(hub_height: float, across: float) -> float:
	var k := radius / (4.0 * maxf(hub_height, radius * 0.35))
	var m := across / 12.0
	return 1.0 - k * k / (1.0 + m * m)


## The inflow that carries `lift` at a steady climb `up` (m/s along the shaft) and `across` the disc.
func steady_inflow(lift: float, up: float, across: float, rho: float) -> float:
	if lift <= 0.0:
		return 0.0
	var vh := sqrt(lift / (2.0 * rho * area))
	var vi := vh / sqrt(sqrt(1.0 + pow(across / vh, 4.0) * 0.25) + across * across / (vh * vh) * 0.5)
	for i in 6:
		vi = lerpf(vi, _momentum(vh, vi, up, across), 0.6)
	return vi


## One step of the momentum equation. Sinking into its own wash there is no steady flow to work it out
## from: measured values take its place (Leishman's fit).
func _momentum(vh: float, vi: float, up: float, across: float) -> float:
	var out := vh * vh / maxf(sqrt(across * across + (up + vi) * (up + vi)), vh * 0.35)
	var x := up / vh
	if x < 0.0:
		var slow := 1.0 - smoothstep(0.7, 1.4, across / vh)
		if slow > 0.0:
			var wash: float
			if x > -2.0:
				wash = vh * (1.0 - x * (1.125 + x * (1.372 + x * (1.718 + x * 0.655))))
			else:
				wash = vh * (-x * 0.5 - sqrt(maxf(x * x * 0.25 - 1.0, 0.0)))
			out = lerpf(out, wash, slow)
	return minf(out, vh * 2.2)


## One step: the lift, N, with the lever at 0..1. `up` and `across`: the aircraft's way through the air along
## the shaft and across it. `scale`: what is left of the lift of shot-up blades.
func step(dt: float, lever: float, rpm: float, up: float, across: float, rho: float, hub_height: float, scale: float) -> float:
	if rpm < 0.05:
		thrust = 0.0
		needs_w = 0.0
		loading = 0.0
		inflow = maxf(inflow, 0.0)
		return 0.0
	var vt := tip_speed * rpm
	var mu := minf(across / vt, 0.6)
	var ground := _ground(hub_height, across)
	var pitch := low_pitch + (high_pitch - low_pitch) * lever
	if inflow < 0.0:
		# just put here: the air under it as it would be after a while with this lever
		inflow = 0.0
		for i in 12:
			inflow = lerpf(inflow, steady_inflow(_lift(pitch, vt, mu, up + inflow * ground, rho) * scale, up, across, rho), 0.5)
	thrust = _lift(pitch, vt, mu, up + inflow * ground, rho) * scale
	var vh := sqrt(maxf(thrust, 0.0) / (2.0 * rho * area))
	var to := _momentum(vh, inflow, up, across) if vh > 0.1 else 0.0
	# the air has mass: the wash takes a moment to build (Pitt and Peters)
	inflow = lerpf(inflow, to, 1.0 - exp(-dt * 1.18 * (2.0 * maxf(inflow, 1.0) + absf(up) * 0.5 + across * 0.5) / radius * 2.0))
	var c := thrust / (rho * area * vt * vt * solidity)
	var drag := _profile(c, mu, vt, rho) * (1.0 + 2.5 * smoothstep(0.85, 1.05, loading))
	needs_w = _shaft(thrust * (up + INDUCED * inflow * ground), drag, across)
	return thrust


func _lift(pitch: float, vt: float, mu: float, through: float, rho: float) -> float:
	var c := LIFT_SLOPE * 0.5 * (pitch / 3.0 * (1.0 + 1.5 * mu * mu) - through / vt * 0.5)
	# the blades can only carry so much, less at speed where the retreating ones meet slow air
	var most := 0.17 - 0.12 * mu
	loading = absf(c) / most
	if loading > 0.8:
		c = signf(c) * most * (0.8 + 0.2 * tanh((loading - 0.8) / 0.2))
	return c * rho * area * vt * vt * solidity


## With the tail rotor, the gearbox and the generators on top.
func _shaft(lifting: float, drag: float, across: float) -> float:
	var p := lifting + drag
	var tail := 0.03 if tandem else lerpf(0.10, 0.04, smoothstep(8.0, 35.0, across))
	return p + maxf(p, 0.0) * tail + drag * 0.15


## The drag of the turning blades across the disc, N.
func blade_drag(rpm: float, across: float, rho: float) -> float:
	var vt := tip_speed * rpm
	return solidity * 0.01 / 4.0 * 1.5 * rho * area * vt * across


## Shaft power for a steady `lift`, W.
func power_for(lift: float, rpm: float, up: float, across: float, rho: float, hub_height := 1.0e4) -> float:
	var vt := tip_speed * rpm
	var c := lift / (rho * area * vt * vt * solidity)
	var vi := steady_inflow(lift, up, across, rho) * _ground(hub_height, across)
	return _shaft(lift * (up + INDUCED * vi), _profile(c, across / vt, vt, rho), across)


## Where the lever has to be for a steady `lift`: for the autopilots.
func lever_for(lift: float, rpm: float, up: float, across: float, rho: float, hub_height := 1.0e4) -> float:
	var vt := tip_speed * maxf(rpm, 0.3)
	var c := lift / (rho * area * vt * vt * solidity)
	var vi := steady_inflow(lift, up, across, rho) * _ground(hub_height, across)
	return (_pitch_for(c, (up + vi) / vt, across / vt) - low_pitch) / (high_pitch - low_pitch)


## Shaft power the engines can give through the gearbox at this air density, W.
func engine_limit(rho: float, share := 1.0) -> float:
	return minf(engine_kw * pow(rho / RHO0, 0.9) * share, gearbox_kw * OVERTORQUE) * 1000.0


## The most it can hold in a hover, N: `share` of the engines, the hub so high over the ground.
func hover_limit(rho: float, share := 1.0, hub_height := 1.0e4) -> float:
	var have := engine_limit(rho, share)
	var lo := 0.0
	var hi := 0.15 * rho * area * tip_speed * tip_speed * solidity
	for i in 14:
		var mid := (lo + hi) * 0.5
		if power_for(mid, 1.0, 0.0, 0.0, rho, hub_height) < have:
			lo = mid
		else:
			hi = mid
	return lo * (1.0 - DOWNLOAD)
