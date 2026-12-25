class_name Hangar
extends RefCounted
## The aircraft parked at the forward operating base. Landed on the FOB, the pilot can leave
## the aircraft they flew in with the ground crew and take another one (troop transport for an
## insertion, rockets for an attack run). The one they leave goes into the hangar for as long
## as its damage takes to fix (a heavy fuel leak about 2 minutes) and can't be taken out again
## until it is done. Plain data, no nodes, so it ports to Unity as a plain class.

## Seconds of work per system, for a part shot to nothing (light damage takes a share of it).
const WORK := {
	"structure": 90.0, "crew": 45.0, "engine": 150.0, "transmission": 180.0, "main_rotor": 160.0,
	"tail_rotor": 90.0, "tail_boom": 150.0, "fuel": 30.0, "cabin": 40.0,
}
const LIGHT_LEAK := 45.0         # a leaking cell patched (under 2 kg/s)
const HEAVY_LEAK := 90.0         # cells torn open: drained, replaced, refilled (about 2 min with the cell)
const HEAVY_LEAK_KG_S := 2.0
const FIRE := 90.0               # an engine bay that burned: cleaned, wiring and lines replaced
const SEIZED := 240.0            # a gearbox that ran dry
const TAIL_OFF := 300.0          # a new tail boom
const MAX_TIME := 480.0
const MIN_TIME := 8.0            # less than this is a walk-round: ready at once

## A part that was patched up in the field has to come out: this many times the work its wear is.
const WORN := 2.0
const PER_PATCH := 3.0           # a riveted patch drilled out and new skin let in
const PATCHES_MAX := 90.0

## Aircraft id -> seconds of repair left.
var repair_left := {}


## How long the crew needs to fix an aircraft in this state properly (0 = nothing worth fixing).
## `patches`: field patches on its skin.
static func repair_seconds(d: HeliDamageModel, patches := 0) -> float:
	if d == null:
		return 0.0
	# per system, the worst-hit parts set the work (two engines shot up take longer than one)
	var per := {}
	for z in d.zones:
		var missing := 1.0 - z.fraction()
		if d.keep_wear:
			missing += float(d.wear.get(z.id, 0.0)) * (WORN - 1.0)
		if missing <= 0.0:
			continue
		per[z.system] = float(per.get(z.system, 0.0)) + missing * float(WORK.get(z.system, 60.0))
	var t := 0.0
	for s in per:
		t += minf(float(per[s]), float(WORK.get(s, 60.0)) * 1.5)
	t += minf(patches * PER_PATCH, PATCHES_MAX)
	if d.fuel_leak > 0.0:
		t += HEAVY_LEAK if d.fuel_leak >= HEAVY_LEAK_KG_S else LIGHT_LEAK
	if d.any_fire():
		t += FIRE
	else:
		for z in d.zones:
			if z.fire_t > 0.0:
				t += FIRE           # it burned, even if it is out now
				break
	if d.seized:
		t += SEIZED
	if d.tail_separated:
		t += TAIL_OFF
	if t < MIN_TIME:
		return 0.0
	return minf(t, MAX_TIME)


## Park an aircraft with `seconds` of work to do.
func park(id: String, seconds: float) -> void:
	if seconds > 0.0:
		repair_left[id] = seconds
	else:
		repair_left.erase(id)


func update(dt: float) -> void:
	for id in repair_left.keys():
		repair_left[id] = float(repair_left[id]) - dt
		if repair_left[id] <= 0.0:
			repair_left.erase(id)


func is_ready(id: String) -> bool:
	return not repair_left.has(id)


func seconds_left(id: String) -> float:
	return float(repair_left.get(id, 0.0))
