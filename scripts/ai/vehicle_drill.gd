class_name VehicleDrill
extends Node
## The Cold War vehicles on the Germany map while nobody fights there: the Soviet ones stand in a line
## on the east side of the ramp of Sickels Army Airfield, NATO's on the west side, and MENU > CREW >
## VEHICLE DRILL sets them going. Everything with an engine drives a lap down the ramp and back along
## the runway; the tanks, the BMP, the Marder and the Bradley stop there and fire at the hulks on the range, and so do
## the TOW and the Vulcan from their places. The Grad, the howitzers and the M109 and 2S3 fire at the empty fields 3 km south.
## The hulks stand there all the time: anyone may use them for target practice.

const WEST := PI * 0.5
const SOUTH := PI
## Kind and place. The launcher and the howitzer stand apart, with nothing behind them.
const LINE := [["t80bv", Vector2(112, -14)], ["bmp2", Vector2(112, -4)], ["ural", Vector2(112, 6)], ["uralfuel", Vector2(112, 15)],
	["sa8", Vector2(112, 24)], ["t64b", Vector2(112, -24)], ["bmp1", Vector2(112, -33)], ["t62", Vector2(112, -42)], ["akatsiya", Vector2(190, 32)], ["bm21", Vector2(150, 34)], ["d30", Vector2(150, 58)],
	["m2", Vector2(-140, -20)], ["m113", Vector2(-140, -10)], ["m35", Vector2(-140, 0)], ["m49", Vector2(-140, 10)],
	["leo2", Vector2(-140, 20)], ["marder", Vector2(-140, 30)], ["gepard", Vector2(-140, 40)], ["leo1", Vector2(-140, 50)],
	["m102", Vector2(-204, 12), SOUTH], ["m198", Vector2(-206, 34), SOUTH], ["m109", Vector2(-238, 40), SOUTH], ["m167", Vector2(-206, -16)], ["tow", Vector2(-206, 64)]]
## Ammunition pallets, fuel drums and two Humvees beside them, for the helicopters to carry (SlingOps)
const STORES := [["stores", Vector2(-160, -29)], ["stores", Vector2(-157.5, -29)], ["stores", Vector2(-155, -29)],
	["stores", Vector2(-160, -26)], ["stores", Vector2(-157.5, -26)], ["stores", Vector2(-155, -26)],
	["bladder", Vector2(-151, -29)], ["bladder", Vector2(-148.5, -29)],
	["bladder", Vector2(-151, -26)], ["bladder", Vector2(-148.5, -26)],
	["humvee", Vector2(-160, -46)], ["humvee", Vector2(-160, -56)]]
const STINGER := Vector2(-206, -30)           # the Stinger team, watching the sky to the east
## The hulks: kind, place, yaw. Open fields 900 m south-west of the runway.
const HULKS := [["t72", Vector2(-790, 540), 0.9], ["btr70", Vector2(-742, 590), -0.6], ["ural", Vector2(-815, 588), 2.4],
	["bmp2", Vector2(-870, 622), -1.1], ["brdm2", Vector2(-700, 648), 0.4], ["btr70", Vector2(-905, 560), 1.9]]
const IMPACT := Vector2(-500, 3200)           # where the rockets and shells come down: no house within 500 m
const AWAY := 6.0                             # m from its place: it takes no part in the drill
const FIRE_TANK := Vector2(0, 128)            # on the south edge of the runway
const FIRE_BMP := Vector2(-43, 129)
const FIRE_T64 := Vector2(-84, 130)
const FIRE_BMP1 := Vector2(-125, 133)
const FIRE_T62 := Vector2(-163, 134)
const FIRE_M2 := Vector2(5, 127)
const FIRE_MARDER := Vector2(35, 127)
const FIRE_LEO := Vector2(65, 127)
const FIRE_LEO1 := Vector2(-28, 128)
const PACE := 13.0                            # m/s, all alike: nobody runs into the one before him
const NATO_FIRST := 57.0                      # s the Soviet ones wait, or they meet on the runway or the ramp

var bf: Battlefield
var pool: MotorPool
var controls: TouchControls
var line := {}                       # kind -> VehicleBrain
var hulks: Array[VehicleBrain] = []
var _plans := {}                     # vehicle id -> steps still to do: [name, value]
var _wait := {}                      # vehicle id -> seconds


func setup(p_bf: Battlefield, p_controls: TouchControls) -> void:
	bf = p_bf
	pool = bf.motor_pool
	controls = p_controls
	for l: Array in LINE:
		line[l[0]] = _park(l[0], l[1], l[2] if l.size() > 2 else WEST, SoldierBrain.FRIENDLY)
	for s: Array in STORES:
		_park(s[0], s[1], WEST, SoldierBrain.FRIENDLY)
	bf.post_stinger(Vector3(STINGER.x, 0, STINGER.y), -WEST)
	for h: Array in HULKS:
		hulks.append(_park(h[0], h[1], h[2], SoldierBrain.ENEMY))
	if controls:
		controls.hidden_buttons.erase("drill")
		controls.action.connect(func(id: String) -> void:
			if id == "drill":
				start())


func _park(kind: String, at: Vector2, yaw: float, team: int) -> VehicleBrain:
	var v := VehicleBrain.new(pool.vehicles.size(), team, kind, Vector3(at.x, CombatMath.ground_y(at.x, at.y), at.y), yaw)
	v.drill = true
	pool._add(v)
	return v


func running() -> bool:
	return not _plans.is_empty()


## It still has something to do in the drill.
func busy(v: VehicleBrain) -> bool:
	return _plans.has(v.id)


func start() -> void:
	if running():
		bf._say("THE DRILL IS STILL RUNNING", 2.5)
		return
	for v: VehicleBrain in pool.vehicles.filter(func(x: VehicleBrain) -> bool: return x.drill and not x.slung and not x.player):
		pool.restore(v)
	bf._say("VEHICLE DRILL: KEEP CLEAR OF THE FIELDS SOUTH OF THE RUNWAY", 5.0)
	_send_nato()
	var i := 0
	for kind: String in ["ural", "uralfuel", "sa8", "t80bv", "bmp2", "t64b", "bmp1", "t62"]:        # the trucks don't stop, so they go first
		var v: VehicleBrain = line[kind]
		var stop: Vector2 = {"t64b": FIRE_T64, "t62": FIRE_T62, "bmp1": FIRE_BMP1, "t80bv": FIRE_TANK, "bmp2": FIRE_BMP}.get(kind, Vector2.INF)
		var home := Vector2(v.home.x, v.home.z)
		var out := [Vector2(90, home.y), Vector2(86, 62), Vector2(-160, 62), Vector2(-190, 82), Vector2(-188, 122), Vector2(-165, 130)]
		var back := [Vector2(150, 106), Vector2(180, 92), Vector2(174, 55), Vector2(162, home.y), home]
		var plan := [["wait", NATO_FIRST + i * 5.0 + (6.5 if i > 4 else 0.0)]]      # the last ones let the Marder cross
		if stop != Vector2.INF:
			var prey := hulks[(i - 3) % 2]
			plan.append_array([["drive", out + [stop]], ["lay", prey], ["wait", 6.0], ["fire", prey], ["wait", 9.0], ["shell" if kind == "bmp1" else "fire", hulks[2]], ["wait", 8.0], ["lay", null], ["drive", back]])
		else:
			plan.append(["drive", out + back])
		_plans[v.id] = plan
		i += 1
	_send_guns()
	for v: VehicleBrain in line.values():
		v.speed_cap = PACE
		# a helicopter has it, or put it down elsewhere, or the player is in it or has left it with a crew
		if v.slung or v.player or not v.drill or v.pos.distance_to(v.home) > AWAY:
			_plans.erase(v.id)
			v.speed_cap = INF


func _send_guns() -> void:
	_plans[line["bm21"].id] = [["wait", 14.0], ["salvo", 40]]
	_plans[line["d30"].id] = [["wait", 3.0], ["salvo", 5]]
	_plans[line["m102"].id] = [["wait", 8.0], ["salvo", 6]]
	_plans[line["m198"].id] = [["wait", 11.0], ["salvo", 4]]
	_plans[line["m109"].id] = [["wait", 18.0], ["salvo", 4]]
	_plans[line["akatsiya"].id] = [["wait", 6.0], ["salvo", 4]]
	_plans[line["tow"].id] = [["wait", 20.0], ["lay", hulks[5]], ["wait", 4.0], ["fire", hulks[5]], ["wait", 12.0], ["lay", null]]
	_plans[line["m167"].id] = [["wait", 38.0], ["lay", hulks[4]], ["wait", 5.0], ["burst", hulks[4]], ["wait", 5.0], ["lay", null]]


## NATO's vehicles stand nearer the runway, so they are away before the Soviet ones come by.
func _send_nato() -> void:
	var i := 0
	for kind: String in ["m35", "m49", "gepard", "m113", "leo2", "marder", "m2", "leo1"]:
		var v: VehicleBrain = line[kind]
		var home := Vector2(v.home.x, v.home.z)
		var out := [Vector2(-168, home.y), Vector2(-178, 60), Vector2(-190, 82), Vector2(-188, 122), Vector2(-165, 130)]
		var back := [Vector2(150, 106), Vector2(180, 92), Vector2(172, 74), Vector2(150, 70), Vector2(-90, 68), Vector2(-104, home.y), home]
		var plan := [["wait", i * 4.0 + (3.0 if i > 1 else 0.0) + (2.0 if i > 3 else 0.0) + (9.0 if i > 6 else 0.0)]]      # the German ones stand nearer the corner
		if kind == "m2":
			plan.append_array([["drive", out + [FIRE_M2]], ["lay", hulks[3]], ["wait", 6.0], ["fire", hulks[3]], ["wait", 8.0],
				["lay", hulks[4]], ["wait", 2.0], ["burst", hulks[4]], ["wait", 5.0], ["lay", null], ["drive", back]])
		elif kind in ["leo2", "marder", "leo1"]:
			var prey := hulks[{"leo2": 2, "marder": 1, "leo1": 4}[kind]]
			plan.append_array([["drive", out + [{"leo2": FIRE_LEO, "marder": FIRE_MARDER, "leo1": FIRE_LEO1}[kind]]], ["lay", prey], ["wait", 6.0], ["fire", prey], ["wait", 20.0 if kind == "leo1" else 9.0],      # the Leopard 1 lets the Bradley go first
				["lay", null], ["drive", back]])
		else:
			plan.append(["drive", out + back])
		_plans[v.id] = plan
		i += 1


func _physics_process(dt: float) -> void:
	if _plans.is_empty():
		return
	for v: VehicleBrain in line.values():
		if _plans.has(v.id):
			_step(v, _plans[v.id], dt)
	if _plans.is_empty():
		bf._say("DRILL OVER", 2.5)


func _step(v: VehicleBrain, plan: Array, dt: float) -> void:
	if plan.is_empty() or v.destroyed:
		_plans.erase(v.id)
		v.speed_cap = INF
		v.lay = Vector2.INF
		return
	var what: String = plan[0][0]
	var value: Variant = plan[0][1]
	match what:
		"wait":
			_wait[v.id] = float(_wait.get(v.id, 0.0)) + dt
			if float(_wait[v.id]) < float(value):
				return
			_wait.erase(v.id)
		"drive":
			if not _wait.has(v.id):
				_wait[v.id] = 1.0
				var pts := []
				for p: Vector2 in value:
					pts.append(Vector3(p.x, CombatMath.ground_y(p.x, p.y), p.y))
				v.drive_route(pts)
				return
			if not v.arrived():
				return
			_wait.erase(v.id)
			v.stop()
		"lay":
			if value == null:
				v.lay = Vector2.INF
			else:
				var to := (value as VehicleBrain).pos - v.pos
				v.lay = Vector2(atan2(-to.x, -to.z), atan2(to.y - 0.8, Vector2(to.x, to.z).length()))
		"fire":
			var prey: VehicleBrain = value
			if prey.destroyed and v.cannon().is_empty():
				pass                     # a missile is not for a wreck; a shell may be
			elif VehicleBrain.KINDS[v.kind].has("missile") and not prey.destroyed:
				pool.ground_fire.fire_missile(v, prey, 1.0)
			else:
				pool.ground_fire.fire_cannon(v, prey)
		"shell":                         # out of its gun, whatever missiles it has
			pool.ground_fire.fire_cannon(v, value)
		"burst":
			var vulcan := v.kind == "m167"
			pool.ground_fire.fire_burst(v, value, 40 if vulcan else 8, 0.05 if vulcan else 0.3)
		"salvo":
			if not _wait.has(v.id):
				_wait[v.id] = 1.0
				pool.ground_fire.fire_mission(v, Vector3(IMPACT.x, 0, IMPACT.y), int(value))
				return
			if pool.ground_fire.missions.has(v.id):
				return
			_wait.erase(v.id)
	plan.pop_front()
