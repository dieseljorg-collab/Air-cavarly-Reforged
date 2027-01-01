class_name RadarPicture
extends RefCounted
## Which of a set of radar vehicles can be heard from an aircraft, and what each is doing: the list for
## RadarDefence.hear. Plain logic; looks at the ground between them only every LOOK seconds.

const LOOK := 0.6

var _seen := {}                      # "aircraft:vehicle" -> [time it was looked at, sees it]


## `aimed_at`: brain id of a gunner -> the aircraft (key) his radar follows. `now`: seconds.
func of(key: int, at: Vector3, radars: Array, logic: EnemyAntiAir, aimed_at: Dictionary, obstacles: Array[AABB], now: float) -> Array:
	var out := []
	for v: VehicleBrain in radars:
		var g := v.gunner()
		if v.destroyed or g == null or not g.is_vehicle_gunner():
			continue
		var eye := v.pos + Vector3(0, 3.0, 0)
		if eye.distance_to(at) > RadarDefence.HEARD_AT:
			continue
		var level := RadarDefence.Level.SEARCH
		if logic.tracking.has(g.id) and int(aimed_at.get(g.id, 0)) == key:
			level = RadarDefence.Level.LOCK if logic.locked(g.id) else RadarDefence.Level.TRACK
		else:
			var k := "%d:%d" % [key, v.id]
			var s: Array = _seen.get(k, [-INF, false])
			if now - float(s[0]) > LOOK:
				s = [now, CombatMath.has_los(eye, at, obstacles)]
				_seen[k] = s
			if not s[1]:
				continue
		out.append({"id": v.id, "pos": v.pos, "tag": v.radar_tag(), "level": level})
	return out
