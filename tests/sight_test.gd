extends SceneTree
## Enemies see with their eyes (Sight, AirWatch): godot --headless --path . --script res://tests/sight_test.gd
## Camouflage against the ground behind, standing still or moving, woods and smoke, the dark, looking the other way,
## the flash of a shot, and aircraft against the sky or down in front of a wood.

const DT := 0.2

var fails := 0
var w: Node3D
var battle: Battlefield
var g: GermanyData
var none: Array[AABB] = []
var _id := 900000


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("PASS  " if ok else "FAIL  ") + what)
	if not ok:
		fails += 1


func _main() -> void:
	await process_frame
	GameSettings.ensure_loaded()
	GameSettings.weather_id = "clear"
	GameSettings.time_id = "day"
	w = load("res://scenes/main.tscn").instantiate()
	root.add_child(w)
	current_scene = w
	w.process_mode = Node.PROCESS_MODE_DISABLED
	await process_frame
	battle = w.find_children("*", "Battlefield", true, false)[0]
	g = (CombatMath.ground as Terrain).germany
	_men()
	_between()
	_dark()
	_shots()
	_aircraft()
	_winter()
	print("sight_test: %s" % ("ALL PASS" if fails == 0 else "%d FAILED" % fails))
	quit(1 if fails > 0 else 0)


func _man(team: int, at: Vector3) -> SoldierBrain:
	_id += 1
	var b := SoldierBrain.new(_id, team, at)
	b.pos.y = CombatMath.ground_y(at.x, at.z)
	b.state = SoldierBrain.State.GUARD
	return b


## A stretch of `n` m going east with nothing but `cover` on it, in plain view from end to end.
func _stretch(cover: int, n: float) -> Vector3:
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for k in 60000:
		var p := Vector3(rng.randf_range(-9000, 9000), 0, rng.randf_range(-9000, 9000))
		var ok := true
		for i in 13:
			ok = ok and g.cover_at(p.x + n * i / 12.0, p.z) == cover
			if not ok:
				break
		if not ok:
			continue
		p.y = CombatMath.ground_y(p.x, p.z)
		var q := p + Vector3(n, 0, 0)
		q.y = CombatMath.ground_y(q.x, q.z)
		if CombatMath.has_los(p + Vector3(0, 1.6, 0), q + Vector3(0, 1.2, 0), none):
			return p
	push_error("no such place")
	return Vector3.ZERO


## Seconds until `by` has taken in `b` (Sight.notice), 99: not at all.
func _seconds(by: SoldierBrain, b: SoldierBrain) -> float:
	var level := 0.0
	var far := Sight.reach(by, b)
	if by.pos.distance_to(b.pos) > far:
		return 99.0
	for i in 400:
		level += Sight.notice(DT, by, b.pos, far)
		if level >= 1.0:
			return (i + 1) * DT
	return 99.0


func _men() -> void:
	var at := _stretch(GermanyData.Cover.OPEN, 80.0)
	var by := _man(SoldierBrain.ENEMY, at)
	var us := _man(SoldierBrain.FRIENDLY, at + Vector3(60, 0, 0))
	by.facing = -PI * 0.5           # east
	var still := Sight.reach(by, us)
	us.moving = true
	var moving := Sight.reach(by, us)
	us.moving = false
	us.crouched = true
	var low := Sight.reach(by, us)
	us.crouched = false
	_check("in a field a man is made out at %.0f m, moving at %.0f, crouched at %.0f" % [still, moving, low], moving > still * 1.2 and low < still)
	var front := _seconds(by, us)
	by.facing = PI * 0.5
	var back := _seconds(by, us)
	_check("60 m off: noticed after %.1f s ahead, %.1f s behind his back" % [front, back], front < 4.0 and back > front * 3.0)
	us.pos = at + Vector3(10, 0, 0)
	by.facing = -PI * 0.5
	_check("at 10 m it takes him no time (%.1f s)" % _seconds(by, us), _seconds(by, us) < 0.8)


func _between() -> void:
	var at := _stretch(GermanyData.Cover.CONIFER, 220.0)
	var a := at + Vector3(0, 1.6, 0)
	_check("through 80 m of spruces a little gets by, through 200 m nothing (%.2f, %.2f)" % [Sight.through(a, at + Vector3(80, 1.2, 0)), Sight.through(a, at + Vector3(200, 1.2, 0))],
		Sight.through(a, at + Vector3(80, 1.2, 0)) > 0.1 and Sight.through(a, at + Vector3(200, 1.2, 0)) == 0.0)
	at = _stretch(GermanyData.Cover.OPEN, 80.0)
	var by := _man(SoldierBrain.ENEMY, at)
	var us := _man(SoldierBrain.FRIENDLY, at + Vector3(50, 0, 0))
	var clear := Sight.reach(by, us)
	Sight.add_smoke(at + Vector3(25, 0, 0), 45.0)
	Sight.now += 5.0
	_check("smoke between them: %.0f m, then %.0f" % [clear, Sight.reach(by, us)], clear > 50.0 and Sight.reach(by, us) == 0.0)
	us.pos = at + Vector3(0, 0, 50)
	us.pos.y = CombatMath.ground_y(us.pos.x, us.pos.z)
	_check("but not past it", Sight.through(by.pos + Vector3(0, 1.6, 0), us.pos + Vector3(0, 1.2, 0)) > 0.9)
	Sight.now += 60.0
	us.pos = at + Vector3(50, 0, 0)
	_check("and it blows away", Sight.reach(by, us) > 50.0)


func _dark() -> void:
	var at := _stretch(GermanyData.Cover.OPEN, 80.0)
	var by := _man(SoldierBrain.ENEMY, at)
	var us := _man(SoldierBrain.FRIENDLY, at + Vector3(60, 0, 0))
	var day := Sight.reach(by, us)
	var was: Dictionary = Sight.night.t
	Sight.night.t = TimeOfDay.resolve("night")
	var dark := Sight.reach(by, us)
	us.flash_at = Sight.now
	var flash := Sight.reach(by, us)
	us.flash_at = -INF
	_check("by night %.0f m, not %.0f; his own shot shows him at %.0f" % [dark, day, flash], dark < day * 0.55 and flash > day)
	Sight.night.t = was


## A shot tells them about where, not exactly where.
func _shots() -> void:
	var us: SoldierBrain = battle.soldiers.filter(func(b: SoldierBrain) -> bool: return b.team == SoldierBrain.FRIENDLY)[0]
	battle.report_shot(SoldierBrain.ENEMY, us)
	var c: Dictionary = battle.contacts(SoldierBrain.ENEMY)
	var off: float = (c[us.id] as Vector3).distance_to(us.pos) if c.has(us.id) else 0.0
	for i in 12:
		battle.report_shot(SoldierBrain.ENEMY, us)
	var later: float = (battle.contacts(SoldierBrain.ENEMY)[us.id] as Vector3).distance_to(us.pos)
	_check("a shot heard: %.0f m out, after a dozen more %.0f m" % [off, later], off > 2.0 and later < off * 0.5)


func _aircraft() -> void:
	var h: Helicopter = w.get_node("BlackHawk")
	var at := _stretch(GermanyData.Cover.OPEN, 300.0)
	var b := _man(SoldierBrain.ENEMY, at)
	h.fm.engine_on = true
	h.fm.on_ground = false
	h.global_position = at + Vector3(600, 400, 0)
	var high := Sight.air_reach(at + Vector3(0, 1.6, 0), h, none)
	var watch := AirWatch.new()
	_check("nobody sees it the moment it turns up", not watch.sees(b, h, none))
	var s := 0.0
	while s < 20.0 and not watch.sees(b, h, none):
		watch.now += 0.1
		s += 0.1
	_check("600 m off in the sky: seen from %.0f m, noticed after %.1f s" % [high, s], high > 2000.0 and s < 3.0)
	h.global_position = at + Vector3(600, -500, 0)
	for i in 40:
		watch.now += 0.1
		watch.sees(b, h, none)
	_check("behind the hill he loses it", not watch.sees(b, h, none))
	_check("a dark aircraft stands out from the sky more than from a wood", Sight.contrast(Sight.TONES["aircraft"], Sight.WOOD) < 0.6)


func _winter() -> void:
	var at := _stretch(GermanyData.Cover.OPEN, 80.0)
	var by := _man(SoldierBrain.ENEMY, at)
	var us := _man(SoldierBrain.FRIENDLY, at + Vector3(60, 0, 0))
	Winter.on = true
	var white := Sight.reach(by, us)
	us = _man(SoldierBrain.FRIENDLY, at + Vector3(60, 0, 0))
	us.airman = "pilot"                # an airman has no white suit
	var green := Sight.reach(by, us)
	Winter.on = false
	_check("on snow: white suit %.0f m, green overalls %.0f m" % [white, green], green > white * 1.35)
	for id: String in ["snow_suit", "whitewash"]:
		var old := "us" if id == "snow_suit" else "green"
		_check("%s hides better on snow, worse on grass" % id, Sight.contrast(Sight.TONES[id], Sight.SNOW) < Sight.contrast(Sight.TONES[old], Sight.SNOW) * 0.6
			and Sight.contrast(Sight.TONES[id], Color(0.05, 0.06, 0.018)) > Sight.contrast(Sight.TONES[old], Color(0.05, 0.06, 0.018)))
