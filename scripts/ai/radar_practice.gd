class_name RadarPractice
extends Node
## MENU > CREW > RADAR PRACTICE on the Germany map, while nobody fights there: two Shilkas and an SA-8 with
## their radars on stand in the fields round the airfield. They search, track and lock on to your aircraft
## by the same rules as in a battle (EnemyAntiAir) but fire blanks, so you can learn the warning
## tones and try flying low, chaff and the jammer. The button again ends it; so does shooting all three.

const PLACES := [["zsu234", Vector2(1900, 900)], ["zsu234", Vector2(-1900, -1500)], ["sa8", Vector2(-650, 2150)]]
const HEAR_EVERY := 0.2
const BURST_GAP := 1.4               # s without a round: the next one is a new burst

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var on := false
var radars: Array[VehicleBrain] = []
var bursts := 0                      # how often they would have fired at you
var logic := EnemyAntiAir.new(4)

var _picture := RadarPicture.new()
var _aimed_at := {}
var _time := 0.0
var _hear_t := 0.0
var _last_round := -INF


func setup(h: Helicopter, b: Battlefield, c: TouchControls) -> void:
	heli = h
	battle = b
	controls = c
	if controls:
		controls.hidden_buttons.erase("radar_drill")
		controls.action.connect(func(id: String) -> void:
			if id == "radar_drill":
				if on: stop()
				else: start())


func start() -> void:
	on = true
	bursts = 0
	_last_round = -INF
	if radars.is_empty():
		for p: Array in PLACES:
			_place(p[0], p[1])
	for v in radars:
		battle.motor_pool.restore(v)
		_man(v)
		_view(v).visible = true
	battle._say("RADAR PRACTICE: TWO SHILKAS AND AN SA-8 ROUND THE AIRFIELD, THEY FIRE BLANKS" if heli.radar.receiver
			else "RADAR PRACTICE: THIS AIRCRAFT HAS NO RADAR WARNING, LISTEN TO YOUR CREW", 5.0)
	_label()


func stop() -> void:
	on = false
	heli.radar.hear("practice", [])
	for v in radars:
		if v.gunner():
			logic.forget(v.gunner().id)
			v.seats[VehicleBrain.GUNNER] = null
		if not v.destroyed:
			v.destroyed = true          # out of the game until the next practice: nothing hits it or aims at it
			_view(v).visible = false
			_view(v).process_mode = Node.PROCESS_MODE_DISABLED
	battle._say("RADAR PRACTICE OVER: THEY FIRED AT YOU %d TIME%s" % [bursts, "" if bursts == 1 else "S"], 5.0)
	_label()


func _label() -> void:
	if controls:
		controls.labels["radar_drill"] = "END RADAR PRACTICE" if on else "RADAR PRACTICE"


func _view(v: VehicleBrain) -> VehicleView:
	return battle.motor_pool.views[v.id]


func _place(kind: String, p: Vector2) -> void:
	var pool := battle.motor_pool
	var v := VehicleBrain.new(pool.vehicles.size(), SoldierBrain.ENEMY, kind, Vector3(p.x, CombatMath.ground_y(p.x, p.y), p.y), atan2(p.x, p.y))
	v.drill = true
	pool._add(v)
	radars.append(v)


## A gunner of its own, who is no soldier of the battle.
func _man(v: VehicleBrain) -> void:
	var b := SoldierBrain.new(-100 - v.id, SoldierBrain.ENEMY, v.pos)
	b.set_role("machine_gunner")
	b.vehicle = v
	b.vehicle_seat = VehicleBrain.GUNNER
	v.seats[VehicleBrain.GUNNER] = b
	b.enter_vehicle()
	b.pos = v.seat_point(VehicleBrain.GUNNER)
	b.facing = v.heading


func _physics_process(dt: float) -> void:
	if not on:
		return
	_time += dt
	var up := radars.filter(func(v: VehicleBrain) -> bool: return not v.destroyed)
	if up.is_empty():
		stop()
		return
	var gunners := up.map(func(v: VehicleBrain) -> SoldierBrain: return v.gunner())
	var key := heli.get_instance_id()
	for b: SoldierBrain in gunners:
		b.firing = false
		_aimed_at[b.id] = key
	var fm := heli.fm
	if fm.crashed:
		heli.radar.hear("practice", [])
		return
	var shots := logic.update(dt, gunners, heli.aim_point(), fm.vel, not fm.on_ground, battle.obstacles, Vector3.INF, 0.0, heli.radar)
	for b: SoldierBrain in gunners:
		if logic.tracking.has(b.id):
			var to := heli.global_position - b.pos
			b.facing = atan2(-to.x, -to.z)
			b.air_aim = heli.global_position
		else:
			b.air_aim = Vector3.INF
	for shot: Dictionary in shots:
		var b: SoldierBrain = shot["shooter"]
		if shot.has("sam"):              # it only says that it would have
			bursts += 1
			battle._say("SA-8 MISSILE FROM %s: GET LOW, CHAFF" % RadarDefence.clock(fm.pos, fm.basis, b.pos), 2.5)
			continue
		b.firing = true
		battle.shot.emit(shot["from"], "machine_gunner", b.team)
		if _time - _last_round > BURST_GAP:
			bursts += 1
			if not heli.radar.hears():
				battle._say("BLANKS FROM %s: GET LOW" % RadarDefence.clock(fm.pos, fm.basis, b.pos), 2.0)
		_last_round = _time
	_hear_t -= dt
	if _hear_t <= 0.0:
		_hear_t = HEAR_EVERY
		heli.radar.hear("practice", _picture.of(key, heli.aim_point(), up, logic, _aimed_at, battle.obstacles, _time))
