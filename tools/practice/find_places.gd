extends SceneTree
## Looks for the fields of the practice fights (scripts/practice/practice_defs.gd): level open ground away from the
## Soviet positions and the towns, and for the vehicle duel two fields that see each other. Prints them; the tables are
## copied into the script by hand.
## godot --headless --path . --script res://tools/practice/find_places.gd
var t: Terrain
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	MapLayout.use(true)
	t = Terrain.new()
	MapLayout.apply(t)
	t.prepare()
	rng.seed = 11
	var free := func(p: Vector2) -> bool:
		return not MapLayout.SITES.any(func(s: Dictionary) -> bool: return p.distance_to(s["center"]) < 1100.0) \
			and p.distance_to(MapLayout.OBJECTIVE) > 900.0 and p.distance_to(Vector2(-800, 590)) > 700.0
	var found: Array[Vector2] = []
	for ring: Array in [["NEAR", 1700.0, 4000.0], ["FAR", 4500.0, 7000.0]]:
		var got := FieldFinder.find(t, Vector2.ZERO, ring[2], 8, 85.0, 1100.0, rng, found, func(p: Vector2) -> bool: return p.length() > ring[1] and free.call(p))
		found.append_array(got)
		for p in got:
			print("%s %s r %.0f seen %d" % [ring[0], p.round(), p.length(), FieldFinder.seen_from(t, p, 900.0, 40.0)])
	var n := 0
	for a in FieldFinder.find(t, Vector2.ZERO, 5000.0, 30, 70.0, 250.0, rng, [], free):
		if n >= 6 or a.length() < 1500.0:
			continue
		for k in 24:
			var b := a + Vector2.from_angle(k * TAU / 24.0) * 850.0
			if b.length() > 1300.0 and free.call(b) and FieldFinder.open(t, b, 45.0) and _sees(a, b):
				print("DUEL you %s them %s r %.0f" % [a.round(), b.round(), a.length()])
				n += 1
				break
	quit()


## Clear sight, open ground all the way, no house or road edge in between.
func _sees(a: Vector2, b: Vector2) -> bool:
	for i in range(1, 17):
		var p := a.lerp(b, i / 17.0)
		if t.germany.cover_at(p.x, p.y) not in [GermanyData.Cover.OPEN, GermanyData.Cover.BARE]:
			return false
	for side: float in [-60.0, 0.0, 60.0]:
		var off := (b - a).normalized().orthogonal() * side
		if not t.clear_line(Vector3(a.x, t.height(a.x, a.y) + 2.2, a.y), Vector3(b.x + off.x, t.height(b.x + off.x, b.y + off.y) + 1.8, b.y + off.y)):
			return false
	return true
