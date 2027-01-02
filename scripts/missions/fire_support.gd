class_name FireSupport
extends Node
## The artillery a scout helicopter calls: six M198 howitzers on our side of the border, really there and really
## firing (GroundFire). The ARTY button in the gunner's sight calls them onto the laser dot:
##  - high explosive: every gun fires ROUNDS shells at what stands there. The crew corrects the fire while it keeps
##    the sight on the target; without that the shells spread out.
##  - laser-guided (Copperhead) when the dot is on an armoured vehicle: one round that flies to whatever the laser
##    is on when it comes down. Nothing under the laser then, and it misses.
## After both are used up the battery gets more after a while, so a mission can always go on.

signal called(what: String)

const GUNS := 6
const GAP := 42.0                    # m between guns
const TOO_CLOSE := 300.0             # m: nobody calls shells down on himself
const SPLASH := 5.0                  # s of warning before the first shell
const RELOAD := 18.0                 # s between fire missions
const RESUPPLY := 150.0
const MORE := Vector2i(2, 4)         # fire missions and guided rounds a resupply brings
const GROUP := 130.0                 # m: vehicles this near the dot are one target
## High explosive, in place of the howitzer's own numbers (KINDS "artillery"): survey, weather and an observer who
## corrects make it tight. Without him it is `UNSEEN_SPREAD` times wider.
const HE := {"rounds": 3, "gap": 7.0, "rest": 5.0, "spread": 0.0011, "blast": 18.0, "damage": 420.0, "burst": 2.4}
const UNSEEN_SPREAD := 5.0
const GUIDED_DELAY := 4.0            # s to load, lay and fire
const GUIDED_GAP := 6.0              # s between guided rounds
const GUIDED_SPEED := 340.0
const GUIDED_REACH := 450.0          # m from the called point it can still turn to the laser
const GUIDED_HIT := 32.0             # damage inside the armour, before the calibre counts (VehicleBrain.take_round)
const ARMOUR := 7.0                  # mm of side plate from which a target needs a guided round

var battle: Battlefield
var heli: Helicopter
var guns: Array[VehicleBrain] = []
var he_left := 0
var guided_left := 0
var time := 0.0
## Guided rounds in the air: {t (s left), at}.
var rounds: Array = []
var fired := {"he": 0, "guided": 0, "hits": 0}
var _aim := Vector3.INF              # what the high explosive is falling on
var _first := 0.0                    # s until its first shell lands, and the last
var _last := 0.0
var _ready_in := 0.0
var _guided_in := 0.0
var _resupply := -1.0
var _splash_said := true


## The guns in a line at `at`, facing `toward`.
func setup(b: Battlefield, h: Helicopter, at: Vector2, toward: Vector2, he: int, guided: int) -> void:
	battle = b
	heli = h
	he_left = he
	guided_left = guided
	var dir := (toward - at).normalized()
	var side := Vector2(-dir.y, dir.x)
	for i in GUNS:
		var p := at + side * GAP * (i - (GUNS - 1) * 0.5) + dir * (6.0 if i % 2 == 0 else -6.0)
		var v := b.motor_pool.post("m198", Vector3(p.x, 0, p.y), atan2(-dir.x, -dir.y), false)
		v.drill = true               # fires when we call, not at what others have seen
		guns.append(v)


func _physics_process(dt: float) -> void:
	time += dt
	_ready_in = maxf(0.0, _ready_in - dt)
	_guided_in = maxf(0.0, _guided_in - dt)
	_step_he(dt)
	_step_guided(dt)
	if he_left + guided_left == 0 and rounds.is_empty() and _aim == Vector3.INF:
		if _resupply < 0.0:
			_resupply = RESUPPLY
			_say("THUNDER 6: WE ARE OUT. MORE SHELLS IN %d SECONDS" % int(RESUPPLY), 4.0)
		_resupply -= dt
		if _resupply <= 0.0:
			_resupply = -1.0
			he_left = MORE.x
			guided_left = MORE.y
			_say("THUNDER 6: RELOADED AND READY", 3.0)


## The vehicle under the sight's laser dot, or null.
func lased() -> VehicleBrain:
	var s := heli.sight
	if s == null or not s.active or not s.on_vehicle:
		return null
	return s.target() as VehicleBrain


static func armoured(v: VehicleBrain) -> bool:
	return float((v.stat("armour") as Dictionary)["side"]) >= ARMOUR


## What the button would fire now: "guided" or "he".
func choice() -> String:
	var v := lased()
	if v and not v.destroyed and armoured(v) and guided_left > 0:
		return "guided"
	return "he"


## The button's two lines.
func label() -> PackedStringArray:
	if choice() == "guided":
		return PackedStringArray(["GUIDED", "%d s" % ceili(_guided_in) if _guided_in > 0.0 else "%d LEFT" % guided_left])
	if _aim != Vector3.INF:
		return PackedStringArray(["ARTY", "%d s" % ceili(_first) if _first > 0.0 else "FALLING"])
	if _ready_in > 0.0:
		return PackedStringArray(["ARTY", "LOADING"])
	return PackedStringArray(["ARTY", "%d LEFT" % he_left if he_left > 0 else ("%d s" % ceili(_resupply) if _resupply > 0.0 else "NO HE")])


## Seconds until the next guided round comes down, -1 for none.
func guided_eta() -> float:
	var t := -1.0
	for r: Dictionary in rounds:
		if t < 0.0 or float(r["t"]) < t:
			t = r["t"]
	return t


## Shells on the laser dot. "" when they are on their way, else why not.
func call_fire() -> String:
	var s := heli.sight
	if s == null or s.point == Vector3.INF:
		return "NO LASER DOT: AIM AT THE GROUND"
	return call_at(s.point, choice())


func call_at(at: Vector3, what: String) -> String:
	if Vector2(at.x - heli.global_position.x, at.z - heli.global_position.z).length() < TOO_CLOSE:
		return "TOO CLOSE TO US"
	for f in battle.soldiers:
		if f.team == SoldierBrain.FRIENDLY and f.alive() and f.on_ground() and f.pos.distance_to(at) < TOO_CLOSE:
			return "TOO CLOSE TO OUR OWN MEN"
	if not GroundFire.in_reach(guns[0], at):
		return "OUT OF THE GUNS' REACH"
	return _call_guided(at) if what == "guided" else _call_he(at)


func _call_he(at: Vector3) -> String:
	if _aim != Vector3.INF or _ready_in > 0.0:
		return "THE GUNS ARE BUSY"
	if he_left <= 0:
		return "NO SHELLS LEFT" if guided_left > 0 else "WAIT FOR MORE SHELLS"
	var prey := battle.motor_pool.vehicles.filter(func(v: VehicleBrain) -> bool:
		return v.team == SoldierBrain.ENEMY and not v.destroyed and v.pos.distance_to(at) < GROUP)
	var a: Dictionary = (guns[0].stat("artillery") as Dictionary).duplicate()
	a.merge(HE, true)
	_first = INF
	_last = 0.0
	for i in guns.size():
		var p: Vector3 = prey[i % prey.size()].pos if not prey.is_empty() else at
		if not battle.motor_pool.ground_fire.fire_mission(guns[i], p, int(HE["rounds"])):
			continue
		var m: Dictionary = battle.motor_pool.ground_fire.missions[guns[i].id]
		m["a"] = a
		var flight := float(GroundFire.solve(guns[i].pos, p, m["speed"])["time"])
		_first = minf(_first, float(m["cd"]) + flight)
		_last = maxf(_last, float(m["cd"]) + flight + float(HE["gap"]) * 1.1 * (int(HE["rounds"]) - 1))
	if _first == INF:
		return "THE GUNS ARE BUSY"
	he_left -= 1
	fired["he"] += 1
	_aim = at
	_splash_said = false
	_say("THUNDER 6: SHOT, %d SECONDS. KEEP THE SIGHT ON THEM" % roundi(_first), 4.0)
	called.emit("he")
	return ""


func _step_he(dt: float) -> void:
	if _aim == Vector3.INF:
		return
	_first -= dt
	_last -= dt
	# the observer corrects as long as he looks at it
	var s := heli.sight
	var watched := s != null and s.active and s.point != Vector3.INF and s.point.distance_to(_aim) < 250.0
	for g in guns:
		var m: Dictionary = battle.motor_pool.ground_fire.missions.get(g.id, {})
		if not m.is_empty():
			(m["a"] as Dictionary)["spread"] = float(HE["spread"]) * (1.0 if watched else UNSEEN_SPREAD)
	if not _splash_said and _first < SPLASH:
		_splash_said = true
		_say("THUNDER 6: SPLASH", 2.0)
	if _last < -1.0:
		_aim = Vector3.INF
		_ready_in = RELOAD
		_say("THUNDER 6: ROUNDS COMPLETE", 2.5)


func _call_guided(at: Vector3) -> String:
	if _guided_in > 0.0:
		return "LOADING THE NEXT GUIDED ROUND"
	if guided_left <= 0:
		return "NO GUIDED ROUNDS LEFT"
	guided_left -= 1
	_guided_in = GUIDED_GAP
	fired["guided"] += 1
	var g := guns[fired["guided"] % guns.size()]
	var t := GUIDED_DELAY + g.pos.distance_to(at) / GUIDED_SPEED * 1.08
	rounds.append({"t": t, "at": at, "said": false})
	battle._in_flight.append([GUIDED_DELAY, func() -> void:
		g.last_shot = Time.get_ticks_msec()
		battle.shot.emit(g.pos, "cannon", SoldierBrain.FRIENDLY)])
	_say("THUNDER 6: GUIDED ROUND, %d SECONDS. HOLD THE LASER ON IT" % roundi(t), 4.0)
	called.emit("guided")
	return ""


func _step_guided(dt: float) -> void:
	for r: Dictionary in rounds.duplicate():
		r["t"] = float(r["t"]) - dt
		if not r["said"] and float(r["t"]) < SPLASH:
			r["said"] = true
			_say("LASER ON THE TARGET!", 2.0)
		if float(r["t"]) <= 0.0:
			rounds.erase(r)
			_guided_lands(r["at"])


func _guided_lands(at: Vector3) -> void:
	var from := guns[0].pos
	var s := heli.sight
	var v := lased()
	if v and v.pos.distance_to(at) > GUIDED_REACH:
		v = null
	if v and not v.destroyed:
		fired["hits"] += 1
		battle.blast.emit(v.pos)
		battle._spawn_blast(v.pos + Vector3(0, 1, 0), 1.4, true)
		battle.motor_pool.round_hit(v, "atgm", 250.0, Vector3(0.05, -1.0, 0.05), GUIDED_HIT)
		if not v.destroyed:
			_say("HIT, BUT IT STILL STANDS", 2.5)
		return
	var to := at + Vector3(randf_range(-1, 1), 0, randf_range(-1, 1)).normalized() * randf_range(20.0, 45.0)
	if s and s.active and s.point != Vector3.INF and s.point.distance_to(at) < GUIDED_REACH:
		to = s.point
	else:
		_say("NO LASER: THE ROUND MISSED", 3.0)
	to.y = battle.ground_y(to)
	battle.blast_at(to, float(HE["blast"]) * 0.6, HE["damage"], from, "friendly artillery")


func _say(text: String, seconds: float) -> void:
	battle._say(text, seconds)
