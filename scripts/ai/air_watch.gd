class_name AirWatch
extends RefCounted
## Which men on the ground have the aircraft in sight. Nobody shoots at one he has not noticed, and noticing takes a
## moment: under a second close by, several far off or against the trees. A helicopter is heard, so they look the
## right way; where it is they still have to see. Radars (VehicleBrain.has_radar) do not ask.

const NOTICE := Vector2(0.3, 5.0)        # s, close by and at the far end of the eye's reach
const HEARD := 1800.0                    # m, a helicopter
const LOOK := Vector2(0.25, 0.45)        # s between two looks, close by and past FAR
const FAR := 700.0
const FORGETS := 8.0                     # s
const KEEPS := 1.5                       # s he follows it after he lost it behind something
const POINTED := 2.0                     # times quicker once somebody has it and shouts
const CLEARED := 60.0                    # m, guns and missile teams set up where no tree stands in the way

var now := 0.0                           # its own clock: EnemyMissiles.step
var _eyes := {}                          # man's id, aircraft -> [level, next look, last look, last seen]
var _shout := {}                         # aircraft -> when one of them last had it in sight


func sees(b: SoldierBrain, h: Helicopter, obstacles: Array[AABB]) -> bool:
	var t := now
	var key := Vector2i(b.id, h.get_instance_id() & 0x7fffffff)
	var e: Array = _eyes.get(key, [])
	if e.is_empty():
		if _eyes.size() > 1500:
			_eyes.clear()
		e = [0.0, t, t, -INF]
		_eyes[key] = e
	if t >= float(e[1]):
		var eye := b.pos + Vector3(0, CombatMath.EYE_STANDING, 0)
		var at := h.aim_point()
		var d := eye.distance_to(at)
		var dt := clampf(t - float(e[2]), 0.02, 0.6)
		e[2] = t
		e[1] = t + (LOOK.x if d < FAR else LOOK.y) * (0.85 + 0.04 * (b.id & 7))
		var post := b.manpads != "" or (b.vehicle != null and b.vehicle.is_static())
		var far := Sight.air_reach(eye, h, obstacles, CLEARED if post else 14.0)
		if d < far * (Sight.KEEP if float(e[0]) >= 1.0 else 1.0):
			var heard := h.fm.engine_on and d < HEARD and not (h.def and h.def.plane)
			var q := clampf(d / far, 0.0, 1.0)
			var quick := 1.0 if heard else Sight.ahead(b, at)
			if t - float(_shout.get(key.y, -INF)) < 3.0:
				quick *= POINTED
			e[0] = minf(1.0, float(e[0]) + dt / lerpf(NOTICE.x, NOTICE.y, q * q) * quick)
			if float(e[0]) >= 1.0:
				e[3] = t
				_shout[key.y] = t
		else:
			e[0] = maxf(0.0, float(e[0]) - dt / FORGETS)
	return float(e[0]) > 0.5 and t - float(e[3]) < KEEPS
