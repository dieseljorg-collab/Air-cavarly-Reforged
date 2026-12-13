class_name FuelPlan
extends RefCounted
## Fuel use and planning, with no engine code in it (only maths on plain numbers), so it moves
## to another engine as it is.
##
## Burn: an aircraft's `fuel_burn_kg_s` (data/damage/*.json) is what its engines use pulling
## hover/cruise power. The engines use less at flight idle on the ground and more with the lever
## pulled all the way up: `burn_factor` scales it by the collective actually acting on the rotor.
##
## Game scale: real tanks last two hours or more, far longer than a game is played, so by default
## the engines drink `SCALES["game"]` times faster (a Black Hawk at cruise lasts about 23 minutes,
## a Little Bird about 11). The player can pick REALISTIC (real rate) or OFF in SETTINGS.
## Leaks through bullet holes are not scaled: they are already sized for the game.
##
## Bingo: the fuel it takes to fly back to the base at cruise speed, plus a reserve. Below it,
## the HUD and the caution panel say BINGO FUEL: turn for home now or land somewhere.

## Settings id -> how many times faster than real the engines burn.
const SCALES := {"game": 6.0, "realistic": 1.0, "off": 0.0}
const ORDER := ["game", "realistic", "off"]
const DEFAULT := "game"
const NAMES := {"game": "GAME", "realistic": "REALISTIC", "off": "OFF"}

## Fraction of cruise burn at flight idle (lever down, rotor at speed).
const IDLE := 0.25
## Fraction of cruise burn with the lever full up.
const MAX := 1.6
## Collective that counts as cruise/hover power for the burn (most aircraft hover near 0.5-0.6).
const CRUISE_COLLECTIVE := 0.55
## Bingo reserve: this many seconds of cruise burn, but never less than RESERVE_FRACTION of the
## tanks (above FUEL LOW, so BINGO always comes first).
const RESERVE_S := 90.0
const RESERVE_FRACTION := 0.15
## The way home takes longer than a straight line at cruise (climbs, wind, dodging fire).
const TRIP_MARGIN := 1.3
## The way home is flown at this fraction of the aircraft's top speed.
const CRUISE_OF_TOP := 0.8
## Fuel loads the pilot can ask the ground crew for (fraction of full tanks).
const LOADS := [1.0, 0.75, 0.5]

## The burn rate multiplier in use (set from GameSettings when a game starts).
static var scale := 6.0


## How many times its cruise burn the engines use now. `collective` 0..1, `rpm` 0..1 of nominal,
## `power` 0..1 of full engine power available (0: the engines give nothing, so they burn nothing).
static func burn_factor(collective: float, rpm: float, power: float) -> float:
	if power <= 0.0:
		return 0.0
	var load := clampf(collective, 0.0, 1.0) * clampf(rpm, 0.0, 1.05)
	var f := lerpf(IDLE, 1.0, minf(load / CRUISE_COLLECTIVE, 1.0))
	if load > CRUISE_COLLECTIVE:
		f = lerpf(1.0, MAX, (load - CRUISE_COLLECTIVE) / (1.0 - CRUISE_COLLECTIVE))
	# with an engine out the other one runs harder, but there is less of it: the burn follows power
	return f * clampf(power, 0.0, 1.0)


## Seconds until the tanks run dry at `burn_kg_s` (INF while nothing is burning).
static func endurance_s(fuel_kg: float, burn_kg_s: float) -> float:
	if burn_kg_s <= 0.000001:
		return INF
	return maxf(fuel_kg, 0.0) / burn_kg_s


## Fuel (kg) it takes to fly `distance_m` home at `cruise_ms` burning `cruise_burn_kg_s`, plus
## the reserve. 0 when fuel isn't being burnt at all (OFF).
static func bingo_kg(distance_m: float, cruise_ms: float, cruise_burn_kg_s: float, capacity_kg: float) -> float:
	if cruise_burn_kg_s <= 0.0:
		return 0.0
	var trip := maxf(distance_m, 0.0) / maxf(cruise_ms, 1.0) * TRIP_MARGIN * cruise_burn_kg_s
	var reserve := maxf(RESERVE_S * cruise_burn_kg_s, RESERVE_FRACTION * capacity_kg)
	return trip + reserve


## m:ss (or h:mm:ss) for the fuel readout; "--:--" when nothing burns.
static func clock(seconds: float) -> String:
	if seconds == INF or seconds > 359999.0:
		return "--:--"
	var s := int(seconds)
	if s >= 3600:
		return "%d:%02d:%02d" % [s / 3600, (s / 60) % 60, s % 60]
	return "%d:%02d" % [s / 60, s % 60]


## The next fuel load after `load` (100 -> 75 -> 50 -> 100 %).
static func next_load(load: float) -> float:
	for i in LOADS.size():
		if absf(LOADS[i] - load) < 0.01:
			return LOADS[(i + 1) % LOADS.size()]
	return LOADS[0]
