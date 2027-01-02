class_name FighterJet
extends AttackJet
## A fighter and its pilot: the F-15C and the MiG-29. It attacks nothing on the ground; it looks for whatever the other
## side has in the air (AirStrike.prey) round `strike.focus`.
##   patrol  - to the place and in circles over it
##   hunt    - after one of them: radar missiles from far off, infrared ones from closer, then the gun
##   egress  - home after a while, hurt, out of weapons, or when nothing is left to do
##   falling, dead - as AttackJet
## Its radar does not find what flies slowly between the trees, so a helicopter near the ground is only in danger from
## the infrared missiles and the gun, and it hears the radar on its warning receiver.

const HIGH := 750.0                  # m over the ground on patrol
const FAST := 235.0                  # m/s
const CIRCLE := 2600.0
const LEASH := 10000.0               # m from the focus it still goes after somebody
const STAY := 170.0                  # s it has fuel for
const NOTHING := 50.0                # s without anybody to hunt until it goes home
const CLUTTER := Vector2(120.0, 65.0)     # under this height (m) and this speed (m/s) the radar loses it
const RADAR_SEES := 1.15             # rad off the nose
const AGAIN := 5.0                   # s between two of its missiles
const HELI_AGAIN := 16.0             # and at a helicopter: time to break away and throw flares
const GUN_FROM := 1000.0
const FLOOR_AIR := 75.0
const FIGHT_FROM := 6500.0           # m: closer to an aeroplane than that it manoeuvres with all it has
const FIGHT_FLOOR := 160.0
const BEHIND := 1900.0               # m: somebody with his nose on it there has to be shaken off

var level := RadarDefence.Level.SEARCH
var fired := 0
var _lock := 0.0
var _since := 0.0                    # s since the last missile
var _bored := 0.0
var _skill := 0.8                    # how much of its aircraft the pilot uses
var _age := 0.0
var _nodes: Array = []               # [kind, node or null], the ones still on their rails


func arm() -> void:
	cruise = FAST
	pilot.body = PilotG.new()
	_skill = randf_range(0.72, 0.9)
	_since = AGAIN
	for m: Array in heli.def.air_missiles:
		_nodes.append([m[0], heli.model.find_child(m[1], true, false) as Node3D])


func missiles_left() -> int:
	return _nodes.size()


func think(dt: float) -> void:
	_t += dt
	_age += dt
	_since += dt
	var fm := heli.fm as PlaneFlightModel
	heli.ai_cannon_trigger = false
	if not _flies(fm):
		return
	if state in ["ingress", "break"]:
		set_state("patrol")
	if state != "egress" and (hurt() or _age > STAY or (_nodes.is_empty() and heli.cannon.ammo < 30)):
		set_state("egress")
	level = RadarDefence.Level.SEARCH
	if state == "egress":
		target = null
		pilot.fly_to(strike.exit_point(), cruise + 25.0, LOW * 2.0)
		if _flat(fm.pos - strike.focus) > strike.GONE:
			gone = true
	elif heli.incoming_missile_m < 2600.0:
		_dodge(fm)
	else:
		_hunt(fm, dt)
	_steer(fm, dt)


## Across the missile's way and down: it has to turn hardest then. The flares go by themselves.
func _dodge(fm: PlaneFlightModel) -> void:
	var to := heli.incoming_missile_at - fm.pos
	var side := Vector3(to.x, 0, to.z).normalized().cross(Vector3.UP)
	if side.dot(fm.vel) < 0.0:
		side = -side
	if heli.incoming_missile_m < 1700.0 and fm.jet:
		# the last seconds: into it and across, as hard as it goes, or the missile turns with it
		var at := Vector3(to.x, 0, to.z).normalized()
		pilot.fight(fm.pos + (side + at * 0.35).normalized() * 3000.0, cruise + 60.0, FIGHT_FLOOR, 1.0)
	else:
		pilot.fly_to(fm.pos + side * 3000.0, cruise + 30.0, 180.0)


func _hunt(fm: PlaneFlightModel, dt: float) -> void:
	var next := _pick_prey()
	if next != target:
		_lock = 0.0
	target = next
	if target == null:
		if state == "hunt":
			set_state("patrol")
		_bored += dt
		if _bored > NOTHING:
			set_state("egress")
			return
		var c := strike.focus
		var from := fm.pos - c
		if _flat(from) > CIRCLE * 1.8:
			pilot.fly_to(c, cruise, HIGH)
		else:                                # round and round, the wingman on the other side
			var a := atan2(from.z, from.x) + 0.7
			pilot.fly_to(c + Vector3(cos(a), 0, sin(a)) * CIRCLE, cruise * 0.85, HIGH)
		return
	_bored = 0.0
	if state != "hunt":
		set_state("hunt")
	var h: Helicopter = target
	var at := h.aim_point()
	var to := at - fm.pos
	var d := to.length()
	var nose := -fm.basis.z
	var off := nose.angle_to(to)
	var closing := maxf(cruise, 150.0)
	var foe := _on_my_tail(fm)
	if foe:
		# turn into him: he overshoots, or has to pull as hard
		pilot.fight(foe.fm.pos + foe.fm.vel * 0.5, cruise + 60.0, FIGHT_FLOOR, minf(_skill + 0.1, 1.0))
	elif h.def.plane and d < FIGHT_FROM:
		# lead him a little while far off, straight at him when close: that keeps it behind him
		pilot.fight(at + h.fm.vel * clampf(d / closing, 0.0, 5.0) * smoothstep(600.0, 2500.0, d) * 0.6, _speed_behind(h, d, off), FIGHT_FLOOR, _skill, h.fm.vel.length())
	else:
		pilot.chase(at + h.fm.vel * clampf(d / closing, 0.0, 6.0) * 0.6, _speed_for(h, d), FLOOR_AIR)
	if off < RADAR_SEES and d < LEASH and radar_sees(h):
		level = RadarDefence.Level.TRACK
	var kind := "" if strike.hold_fire else _missile_for(h, d, off)
	if kind == "":
		_lock = maxf(0.0, _lock - dt)
	else:
		_lock += dt
		if Manpads.type_of(kind).get("radar", false):
			level = RadarDefence.Level.LOCK
		if _lock > float(Manpads.type_of(kind)["lock_time"]) and _since > (HELI_AGAIN if not h.def.plane else AGAIN) \
				and strike.air_missiles.flying_at(h) == 0 and strike.line_clear(heli):
			_fire(kind, h)
	_gun(fm, h, d)


## Round the speed it turns best with, and no faster than the one ahead when it is close behind him.
func _speed_behind(h: Helicopter, d: float, off: float) -> float:
	return speed_behind(heli.fm, h.fm, d, off, cruise)


## Comes up on him with no more speed than it can lose before it gets there.
static func speed_behind(me: HeliFlightModel, he: HeliFlightModel, d: float, off: float, fast: float) -> float:
	var v := he.vel.length()
	if off < 0.6 and he.basis.z.dot(me.basis.z) > 0.3:
		return clampf(v + (d - 350.0) * 0.045, 130.0, maxf(fast + 60.0, v + 40.0))
	return maxf(fast + 25.0, v + 40.0) if d > 2500.0 else fast + 25.0


## The one close behind with his nose on it.
func _on_my_tail(fm: PlaneFlightModel) -> Helicopter:
	for one: Variant in strike.prey.call():
		if not strike.valid(one) or not one.def.plane or one.fm.on_ground:
			continue
		var from: Vector3 = fm.pos - one.fm.pos
		if from.length() < BEHIND and (-one.fm.basis.z).angle_to(from) < 0.35 and (-fm.basis.z).dot(from.normalized()) > 0.3:
			return one
	return null


## Not past a slow one: a helicopter is passed at the speed a jet can still turn with.
func _speed_for(h: Helicopter, d: float) -> float:
	return cruise if h.def.plane or d > 3500.0 else TURNING


static func radar_sees(h: Helicopter) -> bool:
	var high := h.fm.pos.y - float(h.fm.ground_height.call(h.fm.pos))
	return high > CLUTTER.x or Vector2(h.fm.vel.x, h.fm.vel.z).length() > CLUTTER.y


## `target` may be freed any time: ask with this.
func is_after(h: Helicopter) -> bool:
	return is_instance_valid(target) and target == h


## The nearest one in the air nobody else is after; aeroplanes before helicopters.
func _pick_prey() -> Helicopter:
	var best: Helicopter = null
	var bd := INF
	for h: Variant in strike.prey.call():
		if not strike.valid(h) or not (h as Node3D).visible or h.fm.on_ground or h.fm.pos.distance_to(strike.focus) > LEASH:
			continue
		var d: float = h.fm.pos.distance_to(heli.fm.pos) + (0.0 if h.def.plane else 5000.0) - (1500.0 if h == target else 0.0)
		for j in strike.jets:
			if j != self and j is FighterJet and (j as FighterJet).is_after(h):
				d += 4000.0
		if d < bd:
			bd = d
			best = h
	return best


func _missile_for(h: Helicopter, d: float, off: float) -> String:
	for m: Array in _nodes:
		var t := Manpads.type_of(m[0])
		var reach: Vector2 = t["reach"]
		if h.def.plane:
			reach = Manpads.launch_zone(m[0], heli.fm.pos, heli.fm.vel, h.fm.pos, h.fm.vel)
		if d < reach.x or d > reach.y * (1.0 if h.def.plane else 0.75) or off > float(t["cone"]):
			continue
		if t.get("radar", false):
			if not radar_sees(h):
				continue
		elif h.fm.pos.y - float(h.fm.ground_height.call(h.fm.pos)) < Manpads.MIN_HEIGHT:
			continue
		return m[0]
	return ""


func _fire(kind: String, h: Helicopter) -> void:
	for i in _nodes.size():
		if _nodes[i][0] != kind:
			continue
		var node: Node3D = _nodes[i][1]
		_nodes.remove_at(i)
		var from := heli.fm.pos + heli.fm.basis * Vector3(0, 1.2, 0)
		if node:
			from = node.global_position
			node.visible = false
		var guide := guides.bind(h.get_instance_id()) if Manpads.type_of(kind).get("radar", false) else Callable()
		strike.air_missiles.launch(from, heli.fm.vel, kind, h, guide, node)
		fired += 1
		_lock = 0.0
		_since = 0.0
		return


## Its radar still lights up the aircraft with this key for a missile on its way there.
func guides(key: int) -> bool:
	var h := instance_from_id(key) as Helicopter
	if h == null or not alive() or state == "falling":
		return false
	return (-heli.fm.basis.z).angle_to(h.fm.pos - heli.fm.pos) < RADAR_SEES and radar_sees(h)


## Close behind it: the shells go where it will be.
func _gun(fm: PlaneFlightModel, h: Helicopter, d: float) -> void:
	if d > GUN_FROM or heli.cannon.ammo <= 0 or strike.hold_fire:
		return
	var from := heli.cannon.muzzle_transform().origin
	var speed := float(heli.def.fixed_gun["velocity"])
	var t := d / speed
	var lead := h.aim_point() + (h.fm.vel - fm.vel) * t + Vector3(0, 4.9 * t * t, 0)
	if h.def.plane and fm.jet:
		pilot.fight(lead, _speed_behind(h, d, 0.0), FIGHT_FLOOR * 0.8, _skill, h.fm.vel.length())
	else:
		pilot.chase(lead, _speed_for(h, d), FLOOR_AIR * 0.7)
	if d > 180.0 and (-fm.basis.z).angle_to(lead - from) < 0.012 + 6.0 / d and strike.line_clear(heli):
		heli.ai_cannon_trigger = true
		if _cd <= 0.0:
			_cd = 0.09
			strike.battle.shot.emit(from, "machine_gunner", strike.side)
	_cd = maxf(_cd - 1.0 / 30.0, 0.0)
