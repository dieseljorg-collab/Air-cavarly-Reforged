class_name ReconWatch
extends RefCounted
## Whether the enemy on the ground notices the player's aircraft on a reconnaissance or a raid. Plain logic with no
## scene nodes. A helicopter in the treetops is heard and seen a few hundred metres off, one in the open sky from
## kilometres away; being noticed takes some seconds, less the nearer it is.

const LOW := 10.0                    # m above the ground: as hidden as it gets
const HIGH := 90.0                   # and from here on it stands out against the sky
const RANGE := Vector2(900.0, 3200.0)   # m, how far it is noticed low and high
const TIME := 6.0                    # s of plain view at the far end of the range
const FORGET := 12.0                 # s until a half noticed aircraft is forgotten
const FAST := 60.0                   # m/s

## 0 nobody has an idea .. 1 seen.
var level := 0.0
var seen := false
## Somebody has a line of sight to it now, and is near enough.
var watched := false


## How far off an aircraft `agl` metres up at `speed` m/s is noticed. `sight`: how well they see (night, weather).
static func range_at(agl: float, speed: float, sight := 1.0) -> float:
	var k := clampf((agl - LOW) / (HIGH - LOW), 0.0, 1.0)
	return lerpf(RANGE.x, RANGE.y, k) * lerpf(0.8, 1.1, clampf(speed / FAST, 0.0, 1.0)) * sight


## One step. `nearest`: distance (m) of the nearest man or vehicle with a clear line to it, INF for none.
## True at the moment it is noticed.
func step(dt: float, nearest: float, reach: float) -> bool:
	watched = nearest < reach
	if watched:
		level = minf(1.0, level + dt / TIME * (1.0 + 2.0 * (1.0 - nearest / reach)))
	elif not seen:
		level = maxf(0.0, level - dt / FORGET)
	if level >= 1.0 and not seen:
		seen = true
		return true
	return false
