class_name CsarDirector
extends Node
## Random CSAR situations in free flight and the campaign: now and then a friendly helicopter
## goes down somewhere in the province (open ground 1.6-3.5 km from the base, clear of the enemy
## positions) and its crew radio a MAYDAY (see CsarSite). One at a time; the next one comes a
## while after the last is over. Off in missions and co-op.

const FIRST := Vector2(150.0, 300.0)     # s before the first one
const NEXT := Vector2(420.0, 720.0)      # s after one is over before the next
const RANGE := Vector2(1600.0, 3500.0)   # metres from the base
const CLEAR_OF_SITES := 450.0
const CALLSIGNS := ["DUSTER 2-1", "REAPER 1-4", "BLACKJACK 3-2", "STALKER 2-6", "HAWK 1-1", "VIPER 3-1"]

var battle: Battlefield
var heli: Helicopter
var controls: TouchControls
var hud: RadioMarkHud
var site: CsarSite
var next_t := 0.0
var rng := RandomNumberGenerator.new()
var count := 0


func setup(b: Battlefield, h: Helicopter, c: TouchControls, p_hud: RadioMarkHud) -> void:
	battle = b
	heli = h
	controls = c
	hud = p_hud
	rng.randomize()
	next_t = rng.randf_range(FIRST.x, FIRST.y)
	if hud:
		hud.sources.append(_marks)


func _marks() -> Array:
	return site.hud_marks() if site and is_instance_valid(site) else []


func _physics_process(dt: float) -> void:
	if battle == null or get_tree().paused:
		return
	if site and is_instance_valid(site) and not site.done:
		return
	next_t -= dt
	if next_t <= 0.0:
		start_event()


## A crash now, at `at` (or a random spot). `callsign`: whose crew it is (an AI wingman shot
## down); none = one of CALLSIGNS.
func start_event(at := Vector2.INF, callsign := "") -> CsarSite:
	if at == Vector2.INF:
		at = pick_spot()
	if site and is_instance_valid(site) and site.done:
		site.queue_free()       # the old wreck goes (it is long out of sight by now)
	site = CsarSite.new()
	site.name = "CSAR_%d" % count
	site.callsign = callsign if callsign != "" else CALLSIGNS[count % CALLSIGNS.size()]
	site.group = "Crew %d" % count
	count += 1
	add_child(site)
	var wounded := rng.randi_range(1, 3)
	var hunters := rng.randi_range(4, 7)
	site.setup(battle, heli, controls, at, 4, wounded, hunters, rng.randf_range(550.0, 800.0))
	site.finished.connect(func(_r: int, _l: int) -> void: next_t = rng.randf_range(NEXT.x, NEXT.y))
	return site


## Open ground in the province, away from the enemy positions and the base.
func pick_spot() -> Vector2:
	var best := Vector2(1800, 900)
	for tries in 60:
		var a := rng.randf() * TAU
		var r := rng.randf_range(RANGE.x, RANGE.y)
		var p := MapLayout.FOB + Vector2(cos(a), sin(a)) * r
		if absf(p.x) > 5500.0 or absf(p.y) > 5500.0:
			continue
		var ok := not (MapLayout.desert() and GulfLayout.near_fire(p))
		for s in MapLayout.SITES:
			if (s["center"] as Vector2).distance_to(p) < CLEAR_OF_SITES:
				ok = false
				break
		for v in MapLayout.VILLAGES:
			if (v["center"] as Vector2).distance_to(p) < float(v["radius"]) + 150.0:
				ok = false
				break
		if not ok:
			continue
		# not in the river, not on a cliff
		var h := CombatMath.ground_y(p.x, p.y)
		if h <= Terrain.WATER_LEVEL + 0.5:
			continue
		var slope := absf(CombatMath.ground_y(p.x + 8.0, p.y) - h) + absf(CombatMath.ground_y(p.x, p.y + 8.0) - h)
		if slope > 3.0:
			continue
		return p
	return best
