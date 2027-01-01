class_name FootEscort
extends RefCounted
## Riflemen on foot beside an armoured vehicle, on both sides of the Defense mode: two files left and right of the
## hull, a little behind its nose, so that the armour covers them and they cover it. No scene nodes.

const WALKING := 3.2                 # m/s the armour keeps to while men walk beside it
const BESIDE := 2.6                  # m from the side of the hull to the nearest man
const FILE_GAP := 3.4                # m between two men of a file
const LEAD := 1.0                    # s of the vehicle's way they aim ahead


## Where man `k` belongs, with the enemy in the direction `toward`.
static func place(v: VehicleBrain, k: int, toward: Vector3) -> Vector3:
	var across := Vector3(-toward.z, 0, toward.x)
	var side := 1.0 if k % 2 == 0 else -1.0
	var row := k / 2
	return v.pos + across * side * (float(v.stat("width")) * 0.5 + BESIDE + row * 1.7) + toward * (1.2 - row * FILE_GAP)


## Keeps `s` in his place; who has somebody to shoot at fights on his own.
static func follow(s: SoldierBrain, v: VehicleBrain, k: int, toward: Vector3) -> void:
	if s.state != SoldierBrain.State.GUARD or s.target != null:
		return
	var to := place(v, k, toward) + v.forward() * v.speed * LEAD
	var far := Vector2(to.x - s.pos.x, to.z - s.pos.z).length()
	if far < 1.6:
		return
	to.y = CombatMath.ground_y(to.x, to.z)
	s.guard_post = to
	s.guard_facing = atan2(-toward.x, -toward.z)
	s._go(to, clampf(absf(v.speed) + far * 0.25, SoldierBrain.WALK, SoldierBrain.SPRINT))
