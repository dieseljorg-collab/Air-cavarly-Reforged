class_name TownPost
extends DefensePost
## The handful of men who hold a town on one of the three roads from the first minute, behind sandbags at the houses
## the Soviets reach first. No guns, no deliveries: they hold a column up, they do not stop a tank attack.
## (DefensePlan.towns, places and sandbags made by tools/germany/defense_routes.gd.)

const GARRISON := 6
const IN_FULDA := 8

## In a town they are hard to make out: a tank sees them from half as far, so it has to come up to the houses.
const HIDDEN := 0.5

var walls: Array = []                # Vector2 of each sandbag wall: two men behind it
var home_men := GARRISON


func _init(b: Battlefield, i: int) -> void:
	var p: Dictionary = DefensePlan.towns[i]
	super(b, i, p)
	town = true
	walls = p["walls"]
	home_men = IN_FULDA if name == "FULDA" else GARRISON
	garrison(home_men)


func hole_at(k: int) -> Vector3:
	var w: Vector2 = walls[k / 2 % walls.size()]
	return _on_ground(Vector3(w.x, 0, w.y) - toward * 1.1 + across * (0.9 if k % 2 == 0 else -0.9))


func take_man(s: SoldierBrain) -> void:
	super(s)
	s.concealment = HIDDEN


static func earthworks(p: Dictionary) -> Array:
	var f := facing_of(p)
	var wide := absf(f.z) > absf(f.x)
	return (p["walls"] as Array).map(func(w: Vector2) -> Array:
		return [_on_ground(Vector3(w.x, 0, w.y)), Vector3(4.2, 0.95, 0.7) if wide else Vector3(0.7, 0.95, 4.2)])


func has_room(_kind: String, _on_the_way := 0) -> bool:
	return false


## Nobody is near any more: they are only a number again. Not while one of them fights or lies wounded.
func sleep() -> void:
	if men.is_empty() or men.any(func(s: SoldierBrain) -> bool: return s.is_dead() or s.state != SoldierBrain.State.GUARD):
		return
	for s in men:
		waiting.append(s.role)
		battle.dismiss(s)
	men.clear()
