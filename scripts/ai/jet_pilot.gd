class_name JetPilot
extends RefCounted
## Flies an aeroplane (PlaneFlightModel in ASSIST) by its controls, as a player would: AttackJet tells it where
## to. Plain math on the flight model, so it goes with that to another engine.
##   fly_to   to a point at `speed`, `height` over the highest ground ahead
##   chase    at a point in the air, its height too, but never lower than `height` over the ground ahead
##   attack   the weapon's fall is laid on `target`: `impact` is where it would strike now

const LOOK_AHEAD := 9.0              # s
const BANK_GAIN := 4.0
const AIM_GAIN := 10.0               # attack: bank per angle between the strike and the target
const DIVE_GAIN := 2.5
const MAX_CLIMB := deg_to_rad(28.0)
const MAX_DIVE := deg_to_rad(26.0)

var mode := "fly"
var target := Vector3.ZERO
var speed := 180.0                   # m/s
var height := 120.0
var impact := Vector3.INF            # attack: where it would strike; INF = not known yet, fly at the target
var over := 0.0                      # attack without an impact: aim this far over the target


func fly_to(p: Vector3, v: float, agl: float) -> void:
	mode = "fly"
	target = p
	speed = v
	height = agl


func chase(p: Vector3, v: float, agl: float) -> void:
	fly_to(p, v, agl)
	mode = "chase"


func attack(p: Vector3, v: float) -> void:
	mode = "attack"
	target = p
	speed = v


func step(fm: PlaneFlightModel, dt: float) -> void:
	fm.assist = true
	var v := maxf(fm.vel.length(), 30.0)
	var to := target - fm.pos
	var flat := Vector2(to.x, to.z).length()
	var way := Vector2(fm.vel.x, fm.vel.z)
	var path := asin(clampf(fm.vel.y / v, -1.0, 1.0))
	var want: float                                # the climb angle
	var err: float                                 # how far to turn, + to the right
	if mode == "attack":
		var aim := Vector2(to.x, to.z)
		if impact != Vector3.INF:
			var hit := impact - fm.pos
			# lay the strike on the target: turn and dive by the angles between them
			err = Vector2(hit.x, hit.z).angle_to(aim)
			var e_hit := atan2(hit.y, Vector2(hit.x, hit.z).length())
			want = path + (atan2(to.y, flat) - e_hit) * DIVE_GAIN
		else:
			err = way.angle_to(aim)
			want = atan2(to.y + over, flat)
		want = clampf(want, -MAX_DIVE, MAX_CLIMB)
	else:
		err = way.angle_to(Vector2(to.x, to.z)) if flat > 50.0 else 0.0
		var top := -INF
		for i in range(0, 7):
			top = maxf(top, float(fm.ground_height.call(fm.pos + Vector3(fm.vel.x, 0, fm.vel.z) * (LOOK_AHEAD * i / 6.0))))
		want = clampf((top + height - fm.pos.y) / (v * 4.0), -0.22, MAX_CLIMB)
		if mode == "chase":
			want = clampf(maxf(want, atan2(to.y, maxf(flat, 1.0))), -MAX_DIVE, MAX_CLIMB)
	var full := deg_to_rad(fm.assist_bank_limit())
	var bank := clampf(err * (AIM_GAIN if mode == "attack" else BANK_GAIN), -full, full)
	fm.cyclic = Vector2(bank / full, clampf(-want / deg_to_rad(fm.climb_angle), -1.0, 1.0))
	fm.pedals = 0.0
	fm.collective = clampf(0.55 + (speed - v) * 0.05, 0.0, 1.0)
