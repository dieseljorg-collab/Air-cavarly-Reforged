class_name MarineBrain
extends PilotBrain
## The player as a Marine in the squad (MarineDirector): a soldier of squad 0 who rides in the
## cabin like the others, gets out with them (the squad's own exit drill walks him through the
## door or down the rope), and on the ground is driven by the touch controls like the downed
## pilot (PilotBrain). His kit comes from his class (MarineClass).
##
## In the cabin, with the door open, he can shoot out of it with his own weapon (`door_open`,
## set by the director); `aboard_moving` spoils the aim while the aircraft manoeuvres.
## Marines wear plates and carry tourniquets: hits go through the body armour like the rest of
## the squad's, and a bad one puts him down and bleeding rather than dead.
##
## Engine-free like SoldierBrain.

const RIDE_RANGE := 1.4          # aiming out of the door reaches this much further (height)

var class_id := "rifleman"
var special := ""
var special_left := 0
## Set every frame by the director while he rides: the cabin door on his side is open.
var door_open := false
var aboard_moving := false
## Riding on (or in the back of) a ground vehicle: he shoots his own weapon from it (VehicleRide).
var rides_outside := false
## Corpsman at work: seconds left, and on whom (null = himself).
var heal_left := 0.0
var heal_target: SoldierBrain = null
## First aid kits beside the class special (the bailed-out pilot's survival vest).
var aid_kits := 0
var aiming := false
var kills := 0
## Enemies he has shot at lately (brain -> seconds left to count them if they fall).
var shot_at := {}
## Seconds left to show the hit marker / "ENEMY DOWN" (MarineControls).
var hit_flash := 0.0
var kill_flash := 0.0
## Where fire came from lately, for the red marks round the middle of the view (MarineControls):
## [{"from": Vector3, "t": seconds left, "hit": bool}].
var hits_from: Array[Dictionary] = []
const HIT_MARK_TIME := 1.6
## The M16A2's three-round burst: rounds fired of this one, and the finger's pause before the next.
const BURST_REST := 0.22
var _in_burst := 0
## The magazine was changed before it was empty: a round is still in the chamber, the bolt shut.
var chambered := false


func _init(p_id: int, at: Vector3, p_class := "rifleman") -> void:
	super(p_id, at)
	callsign = "You"
	set_class(p_class)


func set_class(id: String) -> void:
	class_id = id
	var c := MarineClass.get_class_def(id)
	set_role(MarineClass.role_of(id))
	skill = 1.3
	fire_gap = float(c["gap"])
	aim_range = float(c["range"])
	aim_cone = deg_to_rad(float(c["cone"]))
	speed_mul = float(c["speed"])
	special = c["special"]
	special_left = int(c["count"])
	aid_kits = int(c.get("aid", 0))
	mag = mag_size()
	spare = int(c["mags"]) * mag_size()


## Back at the base: full magazines and specials, health topped up.
func resupply() -> void:
	var c := MarineClass.get_class_def(class_id)
	mag = mag_size()
	spare = int(c["mags"]) * mag_size()
	special_left = int(c["count"])
	aid_kits = int(c.get("aid", 0))
	_reload = 0.0


func update(dt: float, world) -> void:
	if not trigger:
		_in_burst = 0
	if _reload <= 0.0:
		chambered = false
	_count_kills(dt)
	for h: Dictionary in hits_from:
		h["t"] = float(h["t"]) - dt
	hits_from = hits_from.filter(func(h: Dictionary) -> bool: return float(h["t"]) > 0.0)
	if jump:                               # both hands full until he is out of his harness
		trigger = false
		aiming = false
		target = null
		firing = false
		return
	if running and moving and state != State.RIDING:
		trigger = false                    # the weapon is across his chest at a run
	if state == State.RIDING or (state == State.IN_VEHICLE and rides_outside):
		_ride(dt, world)
		return
	# the squad's orders don't move him: whatever they set, he is the player's to drive
	if state in [State.REGROUP, State.ADVANCE, State.TAKE_COVER, State.ENGAGE, State.TREAT, State.MOUNT]:
		state = State.GUARD
		_has_goal = false
		has_cover = false
		world.release_cover(self)
	if heal_left > 0.0 and state == State.GUARD:
		_heal_step(dt, world)
		move = Vector2.ZERO
	if aiming:
		running = false
	_aim_on()
	super(dt, world)
	_aim_off()


## AIM (down the sights): the weapon goes for what is in the middle of a narrower view, further
## out, with a steadier hand; the feet go slower. The marksman's scope reaches furthest.
const AIM_CONE_SHARE := 0.4
const AIM_SKILL := 1.3
const AIM_SPEED := 0.5

func _aim_on() -> void:
	var c := MarineClass.get_class_def(class_id)
	aim_cone = deg_to_rad(float(c["cone"]))
	aim_range = float(c["range"])
	speed_mul = float(c["speed"])
	skill = 1.3
	if not aiming:
		return
	aim_cone *= AIM_CONE_SHARE
	aim_range *= 1.5 if class_id == "marksman" else 1.25
	speed_mul *= AIM_SPEED
	skill *= AIM_SKILL


func _aim_off() -> void:
	if not aiming:
		return
	var c := MarineClass.get_class_def(class_id)
	aim_cone = deg_to_rad(float(c["cone"]))
	aim_range = float(c["range"])
	speed_mul = float(c["speed"])
	# the steadier hand stays on for the shots fired this frame; take it off now
	skill = 1.3


## In the cabin: shooting out of the open door at what is in view.
func _ride(dt: float, world) -> void:
	moving = aboard_moving
	crouched = true
	concealment = 0.0
	_flash -= dt
	firing = _flash > 0.0
	noise = maxf(0.0, noise - dt)
	_gap -= dt
	if _reload > 0.0:
		_reload -= dt
		if _reload <= 0.0:
			var take := mini(mag_size(), spare)
			spare -= take
			mag = take
	if not door_open:
		target = null
		return
	_aim_on()
	aim_range *= RIDE_RANGE
	target = _aim_target(world)
	if trigger:
		_shoot(world)
	_aim_off()
	aim_range = float(MarineClass.get_class_def(class_id)["range"])


func _shoot(world) -> void:
	if target and _gap <= 0.0 and _reload <= 0.0 and mag > 0:
		shot_at[target] = 3.0
	var before := shots
	super(world)
	var n := int(MarineClass.get_class_def(class_id).get("burst", 0))
	if shots > before and n > 0:
		_in_burst += 1
		if _in_burst >= n:
			_in_burst = 0
			_gap = BURST_REST


## Rounds in one magazine of his class's weapon.
func mag_size() -> int:
	return int(MarineClass.get_class_def(class_id).get("mag", super()))


## An enemy he was shooting at went down within a few seconds: his.
## Battlefield: one of his rounds hit `t` (`killed`: it put him down).
func landed_hit(t: SoldierBrain, killed: bool) -> void:
	hit_flash = 0.25
	if killed and not shot_at.has(t):
		shot_at[t] = 0.5      # counted next frame like the rest


func _count_kills(dt: float) -> void:
	hit_flash = maxf(0.0, hit_flash - dt)
	kill_flash = maxf(0.0, kill_flash - dt)
	for t: SoldierBrain in shot_at.keys():
		if not t.alive():
			kills += 1
			kill_flash = 1.6
			shot_at.erase(t)
			continue
		shot_at[t] = float(shot_at[t]) - dt
		if float(shot_at[t]) <= 0.0:
			shot_at.erase(t)


## RELOAD: a fresh magazine now (the part-used one goes back in a pouch, its rounds kept).
## Returns false when there is nothing to do.
func reload() -> bool:
	if _reload > 0.0 or spare <= 0 or mag >= mag_size() or state == State.DEAD or state == State.WOUNDED:
		return false
	chambered = mag > 0
	spare += mag
	mag = 0
	_reload = float(stat("reload"))
	return true


## 0..1 through a reload, -1 when not reloading (the view model's animation).
func reload_progress() -> float:
	if _reload <= 0.0:
		return -1.0
	return clampf(1.0 - _reload / maxf(float(stat("reload")), 0.1), 0.0, 1.0)


## The special (MarineClass) at `at` (a point on the ground or an enemy). Returns what to tell
## the player ("" = done quietly).
func use_special(world, at: Vector3) -> String:
	if not alive() or state == State.WOUNDED:
		return ""
	match special:
		"zoom":
			aiming = not aiming
			return ""
		"heal":
			return _start_heal(world)
	if special_left <= 0:
		return "NO %s LEFT" % ("GRENADES" if special != "rocket" else "ROCKETS")
	if (state == State.RIDING or state == State.IN_VEHICLE) and special == "frag":
		return "NOT FROM THE %s" % ("AIRCRAFT" if state == State.RIDING else "VEHICLE")
	var w: Dictionary = MarineClass.FRAG
	var rid := "frag"
	if special == "launcher":
		w = MarineClass.LAUNCHER
		rid = "40mm"
	elif special == "rocket":
		w = MarineClass.ROCKET
		rid = "pg7v"
	var eye := _eye()
	var to := at - eye
	if to.length() > float(w["reach"]):
		at = eye + to.normalized() * float(w["reach"])
		at.y = world.ground_y(at)
	special_left -= 1
	shots += 1
	_flash = 0.1
	noise = NOISE_TIME
	var dist := eye.distance_to(at)
	var who := "marine " + special
	var radius := float(w["radius"])
	var dmg := float(w["damage"])
	var from := pos
	if special == "rocket":
		world.rocket.emit(eye, team)
	else:
		world.shot.emit(eye, "rifleman", team)
	if special != "frag":
		world._spawn_tracer(eye + (at - eye).normalized() * 0.8, at, rid)
	world._in_flight.append([0.4 + dist / float(w["speed"]), func() -> void: world.blast_at(at, radius, dmg, from, who)])
	world.report_contact(ENEMY, self)
	return ""


## AID: one of the kits in the vest, on the wounded man beside him or on himself.
func first_aid(world) -> String:
	if not alive() or state == State.WOUNDED or heal_left > 0.0:
		return ""
	return _start_heal(world)


func _kits() -> int:
	return special_left if special == "heal" else aid_kits


## Somebody a kit would help: himself, or a man down beside him.
func aid_needed(world) -> bool:
	return health < max_health() * 0.95 or _man_down(world) != null


func _man_down(world) -> SoldierBrain:
	var best: SoldierBrain = null
	for s: SoldierBrain in world.soldiers:
		if s == self or s.team != team or s.state != State.WOUNDED or s.carried_by:
			continue
		if s.pos.distance_to(pos) < MarineClass.HEAL_REACH and (best == null or s.pos.distance_to(pos) < best.pos.distance_to(pos)):
			best = s
	return best


func _start_heal(world) -> String:
	if _kits() <= 0:
		return "TRAUMA KIT EMPTY"
	if state == State.RIDING:
		return "NOT IN THE AIRCRAFT"
	if state == State.IN_VEHICLE:
		return "GET OUT FIRST"
	var best := _man_down(world)
	if best == null and health >= max_health() * 0.95:
		return "NOBODY DOWN WITHIN %d M" % int(MarineClass.HEAL_REACH)
	heal_target = best
	heal_left = MarineClass.HEAL_TIME
	return "PATCHING UP %s" % best.callsign.to_upper() if best else "PATCHING YOURSELF UP"


func _heal_step(dt: float, _world) -> void:
	heal_left -= dt * (1.0 - 0.5 * suppression)
	if heal_target and (heal_target.state != State.WOUNDED or heal_target.pos.distance_to(pos) > MarineClass.HEAL_REACH + 1.0):
		heal_left = 0.0
		heal_target = null
		return
	if heal_left > 0.0:
		return
	if special == "heal":
		special_left -= 1
	else:
		aid_kits -= 1
	if heal_target:
		heal_target.patch_up()
		heal_target = null
	else:
		health = minf(max_health(), health + MarineClass.SELF_HEAL)


## Hit: plates and helmet first, like every Marine; a bad hit puts him down (bleeding, the
## corpsman or a pickup can save him) rather than killing him outright.
func on_shot_at(from: Vector3, hit: bool, damage: float, blast := false) -> void:
	if state == State.DEAD:
		return
	suppression = minf(1.0, suppression + (0.3 if hit else 0.08) * (0.6 if not blast else 1.0))
	if hit or pos.distance_to(from) < 400.0:
		if hits_from.size() > 6:
			hits_from.pop_front()
		hits_from.append({"from": from, "t": HIT_MARK_TIME if hit else HIT_MARK_TIME * 0.5, "hit": hit})
	if not hit:
		return
	damage = armour_hit(damage, blast)
	health -= damage
	heal_left = 0.0
	if health > 0.0:
		return
	if state == State.WOUNDED or damage > 200.0:
		_die()
	else:
		var riding := state == State.RIDING
		_wound()
		bleed = DOWN_BLEED
		wounded = true
		if riding:
			state = State.RIDING          # hurt in the cabin: stays in his seat
