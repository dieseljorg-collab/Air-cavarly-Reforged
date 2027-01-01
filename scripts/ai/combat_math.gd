class_name CombatMath
extends RefCounted
## Plain geometry for the infantry AI: line of sight, cover and hit chance.
## No scene nodes, so it ports to Unity as-is (AABB = Bounds, Vector3 = Vector3).
##
## Obstacles are axis-aligned boxes (buildings, walls, sandbags, crates). Heights matter:
## a crouched soldier's chest (0.8 m) is hidden behind a 1 m sandbag wall, a standing
## one's (1.35 m) is not, so soldiers duck to hide and stand up to shoot.

const EYE_STANDING := 1.6
const EYE_CROUCHED := 1.0
const CHEST_STANDING := 1.35
const CHEST_CROUCHED := 0.8

## The ground, if it is not flat: any object with height(x, z) -> float and
## clear_line(a, b) -> bool (a Terrain). Hills then block sight and fire too.
static var ground: Object = null


static func ground_y(x: float, z: float) -> float:
	return ground.height(x, z) if ground else 0.0


## True if the segment a -> b passes through no obstacle.
static func has_los(a: Vector3, b: Vector3, obstacles: Array[AABB]) -> bool:
	for box in obstacles:
		if segment_hits_box(a, b, box):
			return false
	if ground and not ground.clear_line(a, b):
		return false
	return true


## Slab test: does the segment a -> b touch the box?
static func segment_hits_box(a: Vector3, b: Vector3, box: AABB) -> bool:
	var d := b - a
	var t0 := 0.0
	var t1 := 1.0
	for i in 3:
		var lo := box.position[i]
		var hi := box.end[i]
		if absf(d[i]) < 1e-6:
			if a[i] < lo or a[i] > hi:
				return false
		else:
			var ta := (lo - a[i]) / d[i]
			var tb := (hi - a[i]) / d[i]
			if ta > tb:
				var tmp := ta
				ta = tb
				tb = tmp
			t0 = maxf(t0, ta)
			t1 = minf(t1, tb)
			if t0 > t1:
				return false
	return true


## Chance that one round from `shooter` hits a target at `dist` metres.
## exposure: 1 = in the open, about 0.45 = head and shoulders over cover.
## `falloff`: metres over which the chance drops by 0.6 (longer for a scoped rifle).
static func hit_chance(dist: float, exposure: float, shooter_moving: bool, suppression: float, skill: float, falloff := 250.0) -> float:
	var base := clampf(0.6 - dist / falloff, 0.08, 0.6) * skill
	if shooter_moving:
		base *= 0.45
	base *= 1.0 - 0.6 * clampf(suppression, 0.0, 1.0)
	return base * exposure


## How much harder the bullet's flight makes a hit at `dist` (1 = no harder): the round drops
## g t^2 / 2 on the way and the shooter holds over by a guessed range (off by about
## `range_error` / skill), and a moving target walks `target_speed` * t while it flies (they lead
## it, roughly). Both misses grow with the square / the time of flight, so long shots with slow
## rounds at moving targets get hard fast. `round_id`: see Ballistics.ROUNDS.
static func ballistic_factor(dist: float, round_id: String, skill: float, target_speed := 0.0, range_error := 0.12) -> float:
	var t := Ballistics.flight_time(round_id, dist)
	var drop := 0.5 * Ballistics.GRAVITY * t * t
	var hold_err := drop * range_error / maxf(skill, 0.3)
	var lead_err := target_speed * t * 0.25
	var err2 := hold_err * hold_err + lead_err * lead_err
	return 1.0 / (1.0 + err2 / (0.45 * 0.45))     # 0.45 m: about half a man's chest


## How much of a target standing or crouching at `target` is visible from `eye`.
## Returns 0 (hidden), 0.45 (only head and shoulders, the chest is behind cover) or 1.
static func exposure(eye: Vector3, target: Vector3, crouched: bool, obstacles: Array[AABB]) -> float:
	var chest := target + Vector3(0, CHEST_CROUCHED if crouched else CHEST_STANDING, 0)
	if has_los(eye, chest, obstacles):
		return 1.0
	var head := target + Vector3(0, (EYE_CROUCHED if crouched else EYE_STANDING) + 0.1, 0)
	if has_los(eye, head, obstacles):
		return 0.45
	return 0.0


## Candidate cover spots around low obstacles: points 0.7 m off each face of every box that
## is short enough to shoot over (or a corner of a tall one, to lean out from).
static func cover_spots(obstacles: Array[AABB]) -> PackedVector3Array:
	var out := PackedVector3Array()
	for box in obstacles:
		var c := box.get_center()
		var y := box.position.y
		var hx := box.size.x * 0.5 + 0.7
		var hz := box.size.z * 0.5 + 0.7
		if box.size.y < 1.6:
			# along each long face, every 1.5 m
			var nx := maxi(1, int(box.size.x / 1.5))
			var nz := maxi(1, int(box.size.z / 1.5))
			for i in nx:
				var x := box.position.x + (i + 0.5) * box.size.x / nx
				out.append(Vector3(x, y, c.z - hz))
				out.append(Vector3(x, y, c.z + hz))
			for i in nz:
				var z := box.position.z + (i + 0.5) * box.size.z / nz
				out.append(Vector3(c.x - hx, y, z))
				out.append(Vector3(c.x + hx, y, z))
		else:
			# tall: the four corners
			for sx in [-1.0, 1.0]:
				for sz in [-1.0, 1.0]:
					out.append(Vector3(c.x + sx * (hx - 0.3), y, c.z + sz * (hz - 0.3)))
	# drop spots that land inside or against another obstacle
	var ok := PackedVector3Array()
	for p in out:
		var free := true
		for box in obstacles:
			var g := box.grow(0.45)
			if p.x > g.position.x and p.x < g.end.x and p.z > g.position.z and p.z < g.end.z:
				free = false
				break
		if free:
			p.y = ground_y(p.x, p.z)
			ok.append(p)
	return ok


## Score a cover spot for a soldier at `from` hiding from `threat` (lower is better, INF = useless).
## It must hide the crouched soldier from the threat but still let them shoot standing.
static func score_cover(spot: Vector3, from: Vector3, threat: Vector3, obstacles: Array[AABB],
		max_travel: float, want_closer: bool) -> float:
	var travel := Vector2(spot.x - from.x, spot.z - from.z).length()
	if travel > max_travel:
		return INF
	var threat_eye := threat + Vector3(0, EYE_STANDING, 0)
	if exposure(threat_eye, spot, true, obstacles) > 0.0:
		return INF                         # does not hide us
	var eye := spot + Vector3(0, EYE_STANDING, 0)
	var threat_chest := threat + Vector3(0, CHEST_STANDING, 0)
	var can_shoot := has_los(eye, threat_chest, obstacles)
	var dist_threat := Vector2(spot.x - threat.x, spot.z - threat.z).length()
	var score := travel
	if not can_shoot:
		score += 25.0                      # safe, but useless for fighting back
	if dist_threat < 12.0:
		score += 40.0                      # too close to the enemy
	if want_closer:
		score += dist_threat * 0.6         # advancing: prefer cover nearer the enemy
	return score


## The free spot nearest to `p` to put something down: out of the house it is in, and when that is pushed up
## against others (a row of houses), out of them all. For placing things, not for every step.
static func clear_spot(p: Vector3, obstacles: Array[AABB], radius: float) -> Vector3:
	var near: Array[AABB] = []
	var area := AABB(p - Vector3(50, 500, 50), Vector3(100, 1000, 100)).grow(radius)
	for box in obstacles:
		if area.intersects(box):
			near.append(box)
	var at := p
	for k in 3:
		var next := push_out(at, near, radius)
		if next == at:
			return at
		at = next
	for r in range(2, 41, 2):
		for k in 12:
			var q := p + Vector3(cos(k * TAU / 12.0), 0, sin(k * TAU / 12.0)) * r
			if push_out(q, near, radius) == q:
				return q
	return at


## Push `p` out of any obstacle (inflated by `radius`) along the shortest axis.
static func push_out(p: Vector3, obstacles: Array[AABB], radius: float) -> Vector3:
	for box in obstacles:
		var b := box.grow(radius)
		if p.x > b.position.x and p.x < b.end.x and p.z > b.position.z and p.z < b.end.z \
				and b.position.y < p.y + 1.0 and b.end.y > p.y + 0.3:
			var dx_lo := p.x - b.position.x
			var dx_hi := b.end.x - p.x
			var dz_lo := p.z - b.position.z
			var dz_hi := b.end.z - p.z
			var m := minf(minf(dx_lo, dx_hi), minf(dz_lo, dz_hi))
			if m == dx_lo: p.x = b.position.x
			elif m == dx_hi: p.x = b.end.x
			elif m == dz_lo: p.z = b.position.z
			else: p.z = b.end.z
	return p
