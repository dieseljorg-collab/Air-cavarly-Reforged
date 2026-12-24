class_name VehicleDrill
extends Node
## The Cold War vehicles on the Germany map while nobody fights there: they stand in a line on the
## ramp of Sickels Army Airfield, and MENU > CREW > VEHICLE DRILL sets them going. The tank, the
## BMP and the trucks drive down the ramp and back along the runway; the tank and the BMP stop there
## and fire at the hulks on the range, the Grad and the howitzer at the empty fields 3 km south.
## The hulks stand there all the time: anyone may use them for target practice.

const WEST := PI * 0.5
## Kind and place. The launcher and the howitzer stand apart, with nothing behind them.
const LINE := [["t80bv", Vector2(112, -20)], ["bmp2", Vector2(112, -10)], ["ural", Vector2(112, 0)], ["uralfuel", Vector2(112, 10)],
	["bm21", Vector2(150, 34)], ["d30", Vector2(150, 58)]]
## The hulks: kind, place, yaw. Open fields 900 m south-west of the runway.
const HULKS := [["t72", Vector2(-790, 540), 0.9], ["btr70", Vector2(-742, 590), -0.6], ["ural", Vector2(-815, 588), 2.4]]
const IMPACT := Vector2(-500, 3200)           # where the rockets and shells come down: no house within 500 m
const FIRE_TANK := Vector2(-60, 128)          # on the south edge of the runway
const FIRE_BMP := Vector2(-125, 133)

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
		line[l[0]] = _park(l[0], l[1], WEST, SoldierBrain.FRIENDLY)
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


func start() -> void:
	if running():
		bf._say("THE DRILL IS STILL RUNNING", 2.5)
		return
	for v: VehicleBrain in hulks + line.values():
		pool.restore(v)
	bf._say("VEHICLE DRILL: KEEP CLEAR OF THE FIELDS SOUTH OF THE RUNWAY", 5.0)
	var i := 0
	for kind: String in ["ural", "uralfuel", "t80bv", "bmp2"]:        # the trucks don't stop, so they go first
		var v: VehicleBrain = line[kind]
		var stop: Vector2 = {"t80bv": FIRE_TANK, "bmp2": FIRE_BMP}.get(kind, Vector2.INF)
		var home := Vector2(v.home.x, v.home.z)
		var out := [Vector2(90, home.y), Vector2(86, 62), Vector2(-160, 62), Vector2(-190, 82), Vector2(-188, 122), Vector2(-165, 130)]
		var back := [Vector2(150, 106), Vector2(180, 92), Vector2(174, 55), Vector2(162, home.y), home]
		var plan := [["wait", i * 5.0]]
		if stop != Vector2.INF:
			plan.append_array([["drive", out + [stop]], ["lay", hulks[i - 2]], ["wait", 6.0], ["fire", hulks[i - 2]], ["wait", 9.0], ["fire", hulks[2]], ["wait", 8.0], ["lay", null], ["drive", back]])
		else:
			plan.append(["drive", out + back])
		_plans[v.id] = plan
		i += 1
	_plans[line["bm21"].id] = [["wait", 14.0], ["salvo", 40]]
	_plans[line["d30"].id] = [["wait", 3.0], ["salvo", 5]]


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
			if prey.destroyed:
				pass
			elif VehicleBrain.KINDS[v.kind].has("missile"):
				pool.ground_fire.fire_missile(v, prey, 1.0)
			else:
				pool.ground_fire.fire_cannon(v, prey)
		"salvo":
			if not _wait.has(v.id):
				_wait[v.id] = 1.0
				pool.ground_fire.fire_mission(v, Vector3(IMPACT.x, 0, IMPACT.y), int(value))
				return
			if pool.ground_fire.missions.has(v.id):
				return
			_wait.erase(v.id)
	plan.pop_front()
