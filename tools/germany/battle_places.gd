extends SceneTree
## Looks for the places of the fighting round Sickels (scripts/world/germany_battle.gd): in each village on the list the
## spot for the flag, a landing zone short of it, hilltops for the outposts, level fields for the heliports, and the
## training grounds near the pad. Prints them; the table is copied into the script by hand.
## godot --headless --path . --script res://tools/germany/battle_places.gd

const VILLAGES := ["Haimbach", "Niederrode", "Johannesberg", "Maberzell", "Harmerz", "Oberrode", "Besges", "Bronnzell", "Gläserzell",
	"Giesel", "Bimbach", "Kämmerzell", "Edelzell", "Pilgerzell", "Lehnerz", "Dietershan", "Dirlos", "Kerzell", "Steinau", "Margretenhaun"]
## Towns with a heliport beside them.
const AIR := ["Bimbach", "Pilgerzell", "Kerzell", "Steinau"]

var t: Terrain
var rng := RandomNumberGenerator.new()


func _initialize() -> void:
	MapLayout.use(false)
	t = Terrain.new()
	MapLayout.apply(t)
	t.prepare()
	rng.seed = 7
	for v: Dictionary in MapLayout.VILLAGES if OS.get_cmdline_user_args().is_empty() else []:
		if v["name"] in VILLAGES:
			_village(v["name"], v["center"])
	print("--- hilltops")
	_hills()
	print("--- the position north of the base: open round it and on the field before it")
	for p in FieldFinder.find(t, Vector2(0, -1200), 900.0, 400, 50.0, 30.0, rng):
		var field := p - p.normalized() * 130.0
		if p.length() > 1110.0 and p.length() < 1700.0 and FieldFinder.open(t, field, 75.0):
			print("objective %s r %.0f slope %.1f, field %.1f" % [p.round(), p.length(), _slope(p, 30.0), _slope(field, 60.0)])
	print("--- near the pad")
	for what: Array in [["VIPER", Vector2(0, -900), 500.0, 42.0], ["FALCON", Vector2(900, -300), 700.0, 42.0],
			["OBJECTIVE", Vector2(0, -1250), 900.0, 60.0], ["OBJECTIVE", Vector2(-900, 900), 500.0, 60.0], ["RANGE", Vector2(0, 1050), 600.0, 70.0]]:
		for p in FieldFinder.find(t, what[1], what[2], 4, what[3], 80.0, rng):
			print("%s %s r %.0f h %.1f" % [what[0], p.round(), p.length(), t.height(p.x, p.y)])
	quit()


func _village(name: String, c: Vector2) -> void:
	var best := Vector2.INF
	var score := -INF
	for try in 1500:
		var p := c + Vector2.from_angle(rng.randf() * TAU) * 260.0 * sqrt(rng.randf())
		if p.length() < 1130.0 or not t.germany.cover_at(p.x, p.y) in [GermanyData.Cover.OPEN, GermanyData.Cover.TOWN]:
			continue
		var near := GermanyTowns.boxes(t, p, 90.0)
		var clear := INF
		for b in near:
			clear = minf(clear, Vector2(maxf(absf(p.x - b.get_center().x) - b.size.x * 0.5, 0.0), maxf(absf(p.y - b.get_center().z) - b.size.z * 0.5, 0.0)).length())
		if clear < 9.0:
			continue
		var s := minf(near.size(), 30) + minf(clear, 16.0) * 0.5 - p.distance_to(c) * 0.03 - _slope(p, 30.0) * 3.0
		if s > score:
			score = s
			best = p
	var lz := Vector2.INF
	score = INF
	for p in FieldFinder.find(t, best, 480.0, 40, 30.0, 30.0, rng):
		var d := p.distance_to(best)
		if d < 220.0 or p.length() < 1070.0:
			continue
		var s := absf(d - 320.0) * 0.5 + absf(angle_difference((p - best).angle(), (-best).angle())) * 60.0 + _slope(p, 20.0) * 20.0
		if s < score:
			score = s
			lz = p
	print("%s flag %s houses %d slope %.1f | LZ %s %.0f m, slope %.1f" % [name, best.round(), GermanyTowns.boxes(t, best, 90.0).size(), _slope(best, 30.0), lz.round(), lz.distance_to(best), _slope(lz, 20.0)])
	if name in AIR:
		var found := FieldFinder.find(t, best, 700.0, 30, 62.0, 40.0, rng)
		found.sort_custom(func(a: Vector2, b: Vector2) -> bool: return _slope(a, 50.0) < _slope(b, 50.0))
		for p in found.slice(0, 3):
			print("   heliport %s %.0f m, slope %.1f" % [p.round(), p.distance_to(best), _slope(p, 50.0)])


## The most the ground differs in height from the middle, m, `r` m out.
func _slope(p: Vector2, r: float) -> float:
	var out := 0.0
	for k in 8:
		var q := p + Vector2.from_angle(k * TAU / 8.0) * r
		out = maxf(out, absf(t.height(q.x, q.y) - t.height(p.x, p.y)))
	return out


func _hills() -> void:
	for x in range(-7000, 9001, 250):
		for z in range(-8500, 7001, 250):
			var p := Vector2(x, z)
			if p.length() < 1400.0 or p.length() > 8000.0 or t.germany.cover_at(x, z) != GermanyData.Cover.OPEN:
				continue
			var h := t.germany.far_height(x, z)
			var top := true
			for k in 12:
				var q := p + Vector2.from_angle(k * TAU / 12.0) * 450.0
				top = top and t.germany.far_height(q.x, q.y) < h - 2.5
			if top:
				for o in FieldFinder.find(t, p, 160.0, 1, 30.0, 10.0, rng):
					print("hill %s %.0f m out, %d m above the sea, slope %.1f" % [o.round(), o.length(), int(t.height(o.x, o.y) + 304.0), _slope(o, 25.0)])
