class_name RaidDirector
extends Node
## A night raid on the Germany map (mission key `raid`): the helicopter puts a special forces team down in the dark a
## good walk from a Soviet position, the team goes there on its own, does the job (charges on the launchers, or
## pictures of the maps in a command post) and walks to another landing zone, where it has to be picked up before
## the sun is up. An aircraft that comes too near is heard (ReconWatch), and a fight that lasts is too: then the
## alarm goes and more soldiers come.

## What the target is made of: vehicles [kind, x, z from the middle], what the team does there and how long it takes,
## whether it blows up afterwards.
const TARGETS := {
	"scud": {"vehicles": [["scud", -17.0, 0.0], ["scud", 17.0, 4.0], ["ural", 2.0, 30.0], ["zu23", -8.0, -52.0]],
		"job": "SETTING CHARGES", "time": 35.0, "charges": true},
	"hq": {"vehicles": [["btr70", -16.0, 6.0], ["btr70", 15.0, 9.0], ["ural", 2.0, -17.0], ["brdm2", 24.0, -22.0]],
		"job": "PHOTOGRAPHING THE MAPS", "time": 45.0, "charges": false},
}
const GUARDS := ["rifleman", "machine_gunner", "rifleman", "rifleman", "rifleman", "sniper", "rifleman", "machine_gunner"]
const CALLED := ["rifleman", "machine_gunner", "rifleman", "rpg", "rifleman", "rifleman"]
const NIGHT_EYES := 0.35             # how far the guards see in the dark, share of a day
const ALERT_EYES := 0.6              # with flares and searchlights up
const AT_WORK := 24.0                # m from the middle: near enough to do the job
const CLEAR := 70.0                  # and no guard still fighting this near
const LOUD := 25.0                   # s of fighting until somebody has raised the alarm
const FUSE := 60.0                   # s from the last charge to the bang, or as soon as the team is SAFE away
const SAFE := 160.0
const HELP_FROM := 430.0             # m away, where the others sleep
const HELP_AFTER := 25.0
const FIRST_LIGHT := 0.68            # share of the night after which the sky begins to pale
const TEAM_SKILL := 2.2
const GUARD_SKILL := 0.6             # they shoot at shadows

signal alarm_raised

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var night: NightWorld
var watch := ReconWatch.new()
var target: Vector3
var pickup: Vector3
var vehicles: Array[VehicleBrain] = []
var guards: Array[SoldierBrain] = []
## "in" before the team is down, "go" to the target, "work", "out" to the pickup place.
var phase := "in"
var progress := 0.0
var alarm := false
var dawn := 1200.0                   # s after the start
var time := 0.0
var _kind: Dictionary
var _look_t := 0.0
var _order_t := 0.0
var _patrol_t := 5.0
var _loud := 0.0
var _stuck := 0.0
var _nearest := INF
var _help_in := -1.0
var _fuse := -1.0
var _chase_in := -1.0
var _light := 0.0
var _rng := RandomNumberGenerator.new()


func setup(cfg: Dictionary, h: Helicopter, b: Battlefield, c: TouchControls) -> void:
	heli = h
	battle = b
	controls = c
	_rng.randomize()
	_kind = TARGETS[cfg["target"]]
	target = _on_ground(cfg["at"])
	pickup = _on_ground(cfg["pickup"])
	dawn = float(cfg.get("dawn", 1200.0))
	var pool := battle.motor_pool
	for e: Array in _kind["vehicles"]:
		var at := _on_ground(Vector2(target.x + float(e[1]), target.z + float(e[2])))
		var v := VehicleBrain.new(pool.vehicles.size(), SoldierBrain.ENEMY, e[0], at, PI * 0.5 + _rng.randf_range(-0.3, 0.3))
		pool._add(v)
		(pool.views[v.id] as VehicleView).sync(0.0)
		vehicles.append(v)
	for i in GUARDS.size():
		var a := TAU * i / GUARDS.size() + _rng.randf_range(-0.3, 0.3)
		var p := target + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(20.0, 46.0)
		guards.append(_man(GUARDS[i], p, "Guard %d" % (i + 1)))
	SoldierBrain.enemy_eyes = NIGHT_EYES
	for s in _team():
		s.skill = TEAM_SKILL


func _exit_tree() -> void:
	SoldierBrain.enemy_eyes = 1.0


func _on_ground(p: Vector2) -> Vector3:
	return Vector3(p.x, battle.ground_y(Vector3(p.x, 0, p.y)), p.y)


func _man(role: String, at: Vector3, tag: String) -> SoldierBrain:
	at = CombatMath.clear_spot(at, battle.obstacles, 0.8)
	at.y = battle.ground_y(at)
	var b := battle.enlist(SoldierBrain.ENEMY, role, at, tag)
	b.guard_post = at
	b.skill *= GUARD_SKILL
	b.guard_facing = atan2(-(at - target).x, -(at - target).z)
	b.facing = b.guard_facing
	return b


## `n` men from `from` run to `to`.
func _send(from: Vector3, to: Vector3, tag: String) -> void:
	for i in CALLED.size():
		var b := _man(CALLED[i], from + Vector3(_rng.randf_range(-12, 12), 0, _rng.randf_range(-12, 12)), "%s %d" % [tag, i + 1])
		var post := to + Vector3(_rng.randf_range(-16, 16), 0, _rng.randf_range(-16, 16))
		post.y = battle.ground_y(post)
		b.guard_post = post
		b._go(post, SoldierBrain.SPRINT)
		guards.append(b)


func _team() -> Array:
	return battle.soldiers.filter(func(s: SoldierBrain) -> bool: return battle.group_of.get(s.id, "") == "squad" and not s.is_dead())


# --- for MissionLogic and the HUD ---------------------------------------------------------------------------------------
func note() -> String:
	if progress > 0.0:
		return "%s %d%%" % [String(_kind["job"]).to_lower(), int(progress * 100.0)]
	var lead := battle.leader_of(battle.local_squad())
	return "team %d m from the target" % int(_flat(lead.pos, target)) if lead else "put the team down again"


func seconds_left() -> float:
	return maxf(0.0, dawn - time)


func hud_marks() -> Array:
	var out := []
	if phase != "out":
		out.append({"at": target, "label": "TARGET", "colour": ReconDirector.RED})
	var lead := battle.leader_of(battle.local_squad())
	if lead:
		out.append({"at": lead.pos, "label": "TEAM", "colour": Color(0.45, 0.85, 1.0)})
	return out


## The bar under the sky: the clock.
func clock() -> String:
	return "DAWN IN %s" % MenuCanvas.clock(seconds_left()) if seconds_left() > 0.0 else "DAYLIGHT"


# --- every frame --------------------------------------------------------------------------------------------------------
static func _flat(a: Vector3, b: Vector3) -> float:
	return Vector2(a.x - b.x, a.z - b.z).length()


## The team is on the ground at its landing zone (MissionLogic says so): off it goes.
func go() -> void:
	if phase != "in":
		return
	phase = "go"
	controls.show_message("TEAM: WE ARE ON OUR WAY. BACK OFF AND STAY OUT OF EARSHOT", 5.0)


func _physics_process(dt: float) -> void:
	time += dt
	_dawn()
	_look_t -= dt
	if _look_t <= 0.0:
		_look_t = 0.25
		_listen(0.25)
	_order_t -= dt
	if _order_t <= 0.0:
		_order_t = 1.0
		_lead_on()
		_mend()
	_patrol(dt)
	if phase == "go" or phase == "work":
		_work(dt)
	if _help_in > 0.0:
		_help_in -= dt
		if _help_in <= 0.0:
			_send(target + _away() * HELP_FROM, target, "Reserve")
			controls.show_message("TEAM: MORE OF THEM ARE COMING", 3.5)
	if _fuse > 0.0:
		_fuse -= dt
		if _fuse <= 0.0 or _team().all(func(s: SoldierBrain) -> bool: return s.pos.distance_to(target) > SAFE or not s.on_ground()):
			_fuse = -1.0
			_blow_up()
	if _chase_in > 0.0:
		_chase_in -= dt
		if _chase_in <= 0.0:
			_send(target + _away() * HELP_FROM * 0.6, pickup, "Patrol")
			controls.show_message("TEAM: THEY ARE COMING AFTER US. HURRY!", 4.0)


## From the target, away from the pickup place.
func _away() -> Vector3:
	var d := target - pickup
	d.y = 0.0
	return d.normalized()


func _raise() -> void:
	if alarm:
		return
	alarm = true
	for v in vehicles:                     # the anti-aircraft gun's crew is out of its tent
		if v.is_static() and not v.destroyed:
			battle.motor_pool.man(v, ["rifleman", "machine_gunner"], String(v.stat("name")))
	_help_in = HELP_AFTER
	SoldierBrain.enemy_eyes = ALERT_EYES
	controls.show_message("THE ALARM IS OUT", 4.0)
	alarm_raised.emit()


func _listen(dt: float) -> void:
	var at := heli.global_position
	var up := heli.fm.radar_alt_ft() / HeliFlightModel.FT
	var weather := Weather.current.enemy_range() if Weather.current else 1.0
	var reach := ReconWatch.range_at(up, heli.fm.vel.length(), (night.enemy_range(heli) if night else 1.0) * weather)
	var near := INF
	var fighting := false
	for g in guards:
		if not g.alive():
			continue
		fighting = fighting or g.target != null      # (their own shots: the team's guns are silenced)
		var d := g.pos.distance_to(at)
		if heli.fm.engine_on and d < minf(near, reach) and (CombatMath.ground as Terrain).clear_line(g.pos + Vector3(0, 1.7, 0), at + Vector3(0, 2, 0)):
			near = d
	if watch.step(dt, near, reach):
		_raise()
	if fighting:
		_loud += dt
		if _loud > LOUD:
			_raise()


## The team's orders: on to the target, then on to the pickup place, unless it is getting in or out of the aircraft.
func _lead_on() -> void:
	if phase == "in":
		return
	var sq := battle.local_squad()
	if sq.boarding or sq.roping or sq.rope_pending or sq.drop_pending:
		return
	var lead := battle.leader_of(sq)
	if lead == null or not lead.on_ground():
		return
	var to := pickup if phase == "out" else target
	_unstick(lead, to)
	if _flat(lead.pos, to) > 9.0:
		sq.objective = to
		sq.order = "advance"
		sq.has_objective = true


## Held up for long although no guard is near: whoever still keeps their heads down (a gun crew far off) is dealt
## with, so that a team never lies in a ditch until dawn.
func _unstick(lead: SoldierBrain, to: Vector3) -> void:
	var d := _flat(lead.pos, to)
	if d < _nearest - 5.0 or d < AT_WORK or guards.any(func(g: SoldierBrain) -> bool: return g.alive() and g.pos.distance_to(lead.pos) < 150.0):
		_nearest = minf(_nearest, d)
		_stuck = 0.0
		return
	_stuck += 1.0
	if _stuck > 40.0:
		_stuck = 0.0
		for v in vehicles:
			for s: SoldierBrain in v.occupants():
				s.on_shot_at(lead.pos, true, 999.0)


## Nobody is left behind: once it is quiet round a wounded man, the others get him back on his feet.
func _mend() -> void:
	var team := _team()
	for w: SoldierBrain in team:
		if w.state != SoldierBrain.State.WOUNDED or w.carried_by != null:
			continue
		var quiet := not guards.any(func(g: SoldierBrain) -> bool: return g.alive() and g.pos.distance_to(w.pos) < CLEAR and g.target != null)
		w.set_meta("mend", float(w.get_meta("mend", 0.0)) + 1.0 if quiet else 0.0)
		if float(w.get_meta("mend")) > 10.0 and team.any(func(s: SoldierBrain) -> bool: return s != w and s.alive()):
			w.set_meta("mend", 0.0)
			w.patch_up()


## Now and then a guard walks to another corner.
func _patrol(dt: float) -> void:
	_patrol_t -= dt
	if _patrol_t > 0.0 or alarm:
		return
	_patrol_t = _rng.randf_range(4.0, 8.0)
	var g: SoldierBrain = guards[_rng.randi() % guards.size()]
	if not g.alive() or g.state != SoldierBrain.State.GUARD or g.target != null:
		return
	var a := _rng.randf() * TAU
	var p := target + Vector3(cos(a), 0, sin(a)) * _rng.randf_range(18.0, 50.0)
	p.y = battle.ground_y(p)
	g.guard_post = p
	g.guard_facing = atan2(-cos(a), -sin(a))
	g._go(p, SoldierBrain.WALK)


func _work(dt: float) -> void:
	var there := _team().any(func(s: SoldierBrain) -> bool: return s.alive() and s.on_ground() and _flat(s.pos, target) < AT_WORK)
	if not there:
		return
	phase = "work"
	if guards.any(func(g: SoldierBrain) -> bool: return g.fighting() and _flat(g.pos, target) < CLEAR):
		return
	if progress == 0.0:
		controls.show_message("TEAM: %s" % _kind["job"], 3.0)
	progress = minf(1.0, progress + dt / float(_kind["time"]))
	if progress >= 1.0:
		phase = "out"
		_nearest = INF
		if _kind["charges"]:
			_fuse = FUSE
			controls.show_message("TEAM: CHARGES SET. MOVING TO THE PICKUP PLACE", 4.0)
		else:
			_chase_in = 40.0
			controls.show_message("TEAM: WE HAVE THE MAPS. MOVING TO THE PICKUP PLACE", 4.0)


func _blow_up() -> void:
	for i in vehicles.size():
		var v := vehicles[i]
		if v.is_static():
			continue
		battle._in_flight.append([0.15 + i * 0.7, func() -> void:
			battle.blast_at(v.pos + Vector3(0, 1, 0), 15.0, 1600.0, v.pos, "friendly charges")
			battle._spawn_blast(v.pos + Vector3(0, 3, 0), 2.2, true)])
	_raise()
	_help_in = -1.0
	_chase_in = 15.0


## The sky pales towards the end; when the time is up it is day.
func _dawn() -> void:
	if night == null:
		return
	var k := clampf((time / dawn - FIRST_LIGHT) / (1.0 - FIRST_LIGHT), 0.0, 1.0)
	if k - _light >= 0.02 or (k >= 1.0 and _light < 1.0):
		if _light == 0.0:
			controls.show_message("FIRST LIGHT IN THE EAST", 4.0)
		_light = k
		night.set_dawn(k)
