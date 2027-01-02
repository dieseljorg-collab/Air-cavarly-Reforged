class_name JetPilot
extends RefCounted
## Flies an aeroplane (PlaneFlightModel in ASSIST) by its controls, as a player would: AttackJet tells it where
## to. Plain math on the flight model, so it goes with that to another engine.
##   fly_to   to a point at `speed`, `height` over the highest ground ahead
##   chase    at a point in the air, its height too, but never lower than `height` over the ground ahead
##   fight    against another aeroplane: it rolls its lift onto the point and pulls, as a player does in ASSIST AGILE, with
##            all the g that the wing, the structure and its pilot give, and keeps its speed up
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
var foe := INF
var skill := 0.85
var body: PilotG                     # a fighter pilot's: he blacks out like the player. null = no g on him
var over := 0.0                      # attack without an impact: aim this far over the target


func fly_to(p: Vector3, v: float, agl: float) -> void:
	mode = "fly"
	target = p
	speed = v
	height = agl


func chase(p: Vector3, v: float, agl: float) -> void:
	fly_to(p, v, agl)
	mode = "chase"


## Turn as hard as it takes to point at `p`. `skill` 0..1: how much of the aircraft it uses.
## `foe_speed`: how fast he is; who has speed to spare over him may spend it on the turn.
func fight(p: Vector3, v: float, agl: float, how_good := 0.85, foe_speed := INF) -> void:
	chase(p, v, agl)
	mode = "fight"
	skill = how_good
	foe = foe_speed


func attack(p: Vector3, v: float) -> void:
	mode = "attack"
	target = p
	speed = v


func step(fm: PlaneFlightModel, dt: float) -> void:
	fm.assist = true
	if body:
		body.step(fm.load_g, dt)
	if mode == "fight" or (fm.agile and fm.jet and _askew(fm)):
		_fight(fm)
		return
	if fm.free_roll:
		fm.free_roll = false            # or the plain steering would roll it round and round
	fm.agile = false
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
	# sinking below the path it wants: the wing has to lift first, then turn
	bank *= 1.0 - 0.65 * smoothstep(0.05, 0.17, want - path)
	fm.cyclic = Vector2(bank / full, clampf(-want / deg_to_rad(fm.climb_angle), -1.0, 1.0))
	fm.pedals = 0.0
	fm.collective = clampf(0.55 + (speed - v) * 0.05, 0.0, 1.0)


const CORNER_SPARE := 0.85           # share of the speed of its hardest turn under which it saves speed

## Still steep or on its side: levelled out before the plain steering takes over.
func _askew(fm: PlaneFlightModel) -> bool:
	return fm.basis.y.y < 0.35 or absf(fm.basis.z.y) > 0.6


func _fight(fm: PlaneFlightModel) -> void:
	fm.free_roll = true
	fm.agile = true
	fm.pedals = 0.0
	var g := HeliFlightModel.G
	var v := maxf(fm.vel.length(), 30.0)
	var way := fm.vel / v
	var to := (target - fm.pos).normalized() if mode == "fight" else Vector3(way.x, 0.0, way.z).normalized()
	var limit := fm.g_limit()
	# the speed of its hardest turn: below it, it pulls no more than it can hold, or it ends up slow and helpless
	var wing := fm.g_wing(v)
	var corner := v * sqrt(limit / maxf(wing, 0.5))
	var most := minf(limit, wing * 0.93) * skill
	most *= lerpf(0.4, 1.0, maxf(smoothstep(CORNER_SPARE * 0.7, CORNER_SPARE, v / corner), smoothstep(15.0, 45.0, v - foe)))
	if body:
		most = minf(most, lerpf(4.5, 12.0, smoothstep(0.35, 0.7, body.oxygen)))
		if not body.awake():
			fm.cyclic = Vector2.ZERO
			return
	most = maxf(most, 1.2)
	# the ground: room to pull out of this dive, over the highest place ahead
	var top := -INF
	for i in range(0, 6):
		top = maxf(top, float(fm.ground_height.call(fm.pos + Vector3(fm.vel.x, 0, fm.vel.z) * (LOOK_AHEAD * i / 5.0))))
	var room := fm.pos.y - top - height
	var down := clampf(-way.y, 0.0, 1.0)
	var needs := v * v / (g * maxf(most * 0.8 - 1.0, 0.8)) * (1.0 - sqrt(1.0 - down * down)) + v * down * 1.3
	var low := room < needs
	if low:
		to = Vector3(way.x, 0.0, way.z).normalized() + Vector3.UP * clampf(0.15 - room / 400.0, 0.12, 0.5)
		to = to.normalized()
	elif to.y < 0.0:
		to.y = maxf(to.y, -clampf(room / (v * 3.0), 0.0, 1.0))
		to = to.normalized()
	# the pull that turns the flight path to that point, and holds the weight
	var side := to - way * way.dot(to)
	var off := way.angle_to(to)
	var pull := (side.normalized() if side.length() > 0.001 else Vector3.ZERO) * minf(off * 1.6 * v / g, most)
	pull += Vector3.UP - way * way.y
	pull = pull.limit_length(most)
	# roll the back of the aircraft towards it
	var up := fm.basis.y - way * way.dot(fm.basis.y)
	var roll := up.normalized().signed_angle_to(pull.normalized(), way) if pull.length() > 0.15 and up.length() > 0.01 else 0.0
	var gain := 3.2 / (fm.roll_rate * PlaneFlightModel.ROLL_ROUND)
	var bite := clampf((pull.length() - 0.15) * 2.0, 0.0, 1.0)
	fm.cyclic.x = clampf(roll * gain * bite, -1.0, 1.0)
	var along := pull.length() * maxf(cos(roll), 0.0)
	if absf(roll) > 1.2:
		along = minf(along, 1.0)
	var rest := cos(asin(clampf(way.y, -1.0, 1.0))) * cos(deg_to_rad(fm.bank_deg()))
	fm.cyclic.y = clampf(-(along - rest) / maxf(limit - 1.0, 1.0), -1.0, 0.4)
	# far off his nose it wants the speed of its hardest turn, no more; then to run him down
	var aim := minf(speed, corner * 1.05) if off > 0.5 and mode == "fight" else speed
	fm.collective = clampf(0.75 + (aim - v) * 0.03 + (maxf(pull.length() - 2.0, 0.0) * 0.15 if v < aim + 10.0 else 0.0), 0.05, 1.0)
	fm.air_brake_target = 1.0 if v > aim + 60.0 and not low else 0.0
