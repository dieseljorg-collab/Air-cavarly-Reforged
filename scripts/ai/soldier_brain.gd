class_name SoldierBrain
extends RefCounted
## The decision making for one infantry soldier, friendly or enemy. Plain data and logic, no
## scene nodes, so it ports to Unity as a plain C# class. A Soldier node only draws it.
##
## Friendly squad:  RIDING -> DISMOUNT -> REGROUP -> ADVANCE -> TAKE_COVER <-> ENGAGE
##                  and back aboard with BOARD.
## Enemies:         GUARD -> TAKE_COVER <-> ENGAGE (and back to GUARD when it is quiet).
##                  Insurgents can lose their nerve: FLEE (run off, then hang about out of the
##                  fight, `fled`) or SURRENDER (kneel, weapon dropped) when the squad is close.
##
## The brain talks to the battlefield through `world`, which must provide:
##   obstacles: Array[AABB], enemies_of(team), report_contact(team, brain), contacts(team),
##   find_cover(brain, threat, max_travel, want_closer), release_cover(brain), fire(brain, target),
##   order(team), formation_anchor(brain), movers(team), team_size(team), door_point(brain),
##   board_point(brain), ground_y(pos), wounded_near(brain, radius).
##
## Roles (ROLES): rifleman, machine gunner (long bursts, keeps heads down), RPG gunner
## (one rocket at a time, blast hurts everyone near the impact, also fires at the helicopter),
## sniper (sees and hits far, slow single shots) and medic (patches up wounded buddies in the
## field so they can fight again: TREAT state).

enum State { RIDING, DISMOUNT, REGROUP, ADVANCE, TAKE_COVER, ENGAGE, BOARD, GUARD, DEAD, WOUNDED, TREAT, MOUNT, IN_VEHICLE, SURRENDER, FLEE, JUMP }
const STATE_NAMES := ["riding", "dismount", "regroup", "advance", "take cover", "engage", "board", "guard", "dead", "wounded", "treating", "mounting up", "in vehicle", "surrendered", "fleeing", "parachuting"]

## Weapon and behaviour per role. mag: rounds per magazine; burst: rounds per burst (min, max);
## gap: seconds between rounds in a burst; rest: seconds between bursts; reload: seconds;
## skill: accuracy multiplier; view: metres they spot enemies at; falloff: see CombatMath.hit_chance;
## damage per hit (min, max); suppress: how much each round adds to the target's suppression;
## blast: radius of a rocket's blast (0 = bullets); speed: walking and running multiplier.
const ROLES := {
	"rifleman": {"mag": 30, "burst": [2, 4], "gap": 0.11, "rest": [0.6, 1.4], "reload": 2.6, "skill": 1.0,
		"view": 115.0, "falloff": 250.0, "damage": [30.0, 45.0], "suppress": 0.05, "blast": 0.0, "speed": 1.0},
	"machine_gunner": {"mag": 100, "burst": [6, 12], "gap": 0.075, "rest": [0.9, 1.8], "reload": 6.5, "skill": 0.7,
		"view": 130.0, "falloff": 260.0, "damage": [30.0, 45.0], "suppress": 0.14, "blast": 0.0, "speed": 0.85},
	"rpg": {"mag": 1, "burst": [1, 1], "gap": 0.5, "rest": [1.0, 2.0], "reload": 7.0, "skill": 0.9,
		"view": 140.0, "falloff": 300.0, "damage": [110.0, 140.0], "suppress": 0.6, "blast": 5.5, "speed": 0.9},
	"sniper": {"mag": 5, "burst": [1, 1], "gap": 0.5, "rest": [2.5, 4.5], "reload": 3.5, "skill": 1.5,
		"view": 220.0, "falloff": 700.0, "damage": [65.0, 95.0], "suppress": 0.2, "blast": 0.0, "speed": 1.0},
	"medic": {"mag": 30, "burst": [2, 3], "gap": 0.11, "rest": [0.8, 1.6], "reload": 2.6, "skill": 0.85,
		"view": 115.0, "falloff": 250.0, "damage": [30.0, 45.0], "suppress": 0.05, "blast": 0.0, "speed": 1.05},
}
const TREAT_TIME := 7.0          # seconds a medic needs to patch someone up
const TREAT_RANGE := 70.0        # metres a medic will go for a wounded buddy

const FRIENDLY := 0
const ENEMY := 1

const SPRINT := 4.6
const WALK := 2.3
const VIEW_RANGE := 115.0
const CONTACT_MEMORY := 20.0     # seconds a reported enemy position stays useful
const MAG_SIZE := 30
const WOUND_CHANCE := 0.5        # a "killing" hit leaves the soldier wounded instead, this often
                                 # (the "wound" of TEAM_TRAITS overrides it)

## How each side is trained and kitted. The squad are elite troops (Delta / Marine Raiders):
## plate carriers and helmets, many hours on the range, quick drills, good use of cover and
## tourniquets on every man. The insurgents have rifles and little else: no armour, little
## training, slow to react, and they stand up and spray for too long.
##   skill: own marksmanship range (times the role's skill); think: seconds between decisions;
##   aim: seconds to get a shot off after popping up; peek: seconds up shooting (exposed);
##   duck: seconds back down between peeks; recover: suppression shed per second;
##   pinned: suppression that keeps them down; armour: chance a bullet hits plate or helmet;
##   plate: damage let through a plate by a rifle round (heavier rounds get more through);
##   wound: chance a "killing" hit only wounds (body armour, trauma kit, fast first aid);
##   health: hit points.
##   spray: burst length multiplier (insurgents hold the trigger down); recoil: hit chance kept
##   for each further round of a burst (controlled pairs v full auto; machine guns on a bipod
##   lose a quarter as much); blind: chance, when pinned, to hold the rifle over the wall and
##   fire without looking (BLIND_HIT of the hit chance, but it still keeps heads down);
##   view: times the role's spotting range (rifle optics and NVGs v iron sights);
##   steady: how much of the suppression from bullets cracking past gets to them (blasts: all);
##   nerve: how much fear (losses close by, suppression, being alone, the enemy on top of them)
##   they take before they run or give up (5 or more = never); role_skill: the role's skill is
##   multiplied by this (an insurgent "sniper" is a man with an SVD, not a trained sniper).
const TEAM_TRAITS := {
	FRIENDLY: {"skill": [1.15, 1.35], "think": 0.2, "aim": [0.15, 0.35], "peek": [1.4, 2.6], "duck": [0.9, 1.8],
		"recover": 0.32, "pinned": 0.85, "armour": 0.55, "plate": 0.2, "wound": 0.7, "health": 100.0,
		"view": 1.1, "steady": 0.6, "spray": 1.0, "recoil": 0.92, "blind": 0.0, "nerve": [9.0, 9.0], "role_skill": {}},
	ENEMY: {"skill": [0.45, 0.75], "think": 0.45, "aim": [0.45, 1.0], "peek": [2.5, 4.5], "duck": [1.2, 2.6],
		"recover": 0.18, "pinned": 0.65, "armour": 0.0, "plate": 1.0, "wound": 0.4, "health": 100.0,
		"view": 1.0, "steady": 1.0, "spray": 1.6, "recoil": 0.75, "blind": 0.45, "nerve": [0.7, 1.7],
		"role_skill": {"sniper": 0.6, "rpg": 0.7, "machine_gunner": 0.85}},
}
## Soviet conscripts of 1988: drilled, helmeted, some with a vest, and under officers who keep them at it. What is
## not in here is as in TEAM_TRAITS[ENEMY]. See make_regular().
const REGULARS := {"skill": [0.7, 0.95], "think": 0.35, "aim": [0.3, 0.7], "peek": [1.8, 3.2], "duck": [1.0, 2.2],
	"recover": 0.25, "pinned": 0.75, "armour": 0.3, "plate": 0.35, "steady": 0.8, "spray": 1.2, "blind": 0.15, "nerve": [3.0, 9.0],
	"role_skill": {}}
const BLIND_HIT := 0.08          # blind fire keeps this much of the hit chance
const NERVE_RADIUS := 60.0       # comrades this close count when a fighter weighs his losses
const SURRENDER_RANGE := 35.0    # the squad this close: more give up than run
const FLEE_DISTANCE := Vector2(120.0, 180.0)   # metres a broken fighter runs before he stops
const BLEED_OUT := 180.0         # seconds a wounded soldier lasts without evacuation

var id := 0
var team := FRIENDLY
var callsign := ""
var is_leader := false
var slot := 0                    # place in the formation, 0 = leader
var skill := 1.0                 # accuracy multiplier
var role := "rifleman"           # a key of ROLES; set it with set_role()

var pos := Vector3.ZERO
var facing := 0.0                # yaw in radians, Godot convention: 0 looks down -Z
var health := 100.0
var state := State.GUARD
var crouched := false
var moving := false
## How hard this soldier is to spot, 0..1: cuts the range others see him at (a downed pilot
## lying low in the bushes, see PilotBrain; the men of a TownPost). His colours and the light: see Sight.
var concealment := 0.0
## What Sight last made of him, kept for a moment; and when his last shot showed (Sight.now).
var look_k := 1.0
var look_till := -INF
var look_at := Vector3.INF
var look_pose := -1
var flash_at := -INF
var firing := false              # true for a moment after each shot (muzzle flash)
var suppression := 0.0           # 0..1, from rounds landing close
var mag := MAG_SIZE
var nerve := 9.0                 # see TEAM_TRAITS "nerve"
## Ran from a fight: hangs about where he stopped, no longer counted as one of his position's
## defenders (so the flag can go up), but still fights if found.
var fled := false
var blind := false               # this round is fired blind (over the wall, not looking)
## What just happened to this fighter's nerve, for the battlefield to report: "", "flee", "surrender".
var news := ""

var target: SoldierBrain = null
var wounded := false             # stays true while riding, until treated back at the pad
var bleed := 0.0                 # seconds left before a wounded soldier dies
var carried_by: SoldierBrain = null
var carrying: SoldierBrain = null    # a wounded buddy this soldier is bringing to the helicopter
var patient: SoldierBrain = null     # the wounded buddy a medic is treating
var vehicle: VehicleBrain = null     # the vehicle we are getting into or riding in
var vehicle_seat := -1               # VehicleBrain.DRIVER, GUNNER or a passenger seat
var _treat_left := 0.0
var cover_spot := Vector3.ZERO
var has_cover := false
var guard_post := Vector3.ZERO
var guard_facing := 0.0
## A friendly who stays at guard_post (a team waiting for pickup) instead of following the squad.
## Cleared once they board.
var holds_post := false
## Campaign: one of the coalition garrison of a captured position (never picked up).
var garrison := false
## Insurgent marksman or RPG team that goes for aircraft (HeliHunters): "sniper", "rpg" or "".
## Better shots than the rest (their own skill, not the role's insurgent penalty).
var heli_hunter := ""
## Up on a roof or a ridge firing position: stays there (no running for cover, no moving up).
var perch := false
## In a foxhole or behind the sandbags of a prepared position (Defense mode): he fights from there.
var dug_in := false
## Hidden and waiting for an aircraft (EnemyLearning): holds his fire at it until the ambush is sprung.
var lies_in_wait := false
## Only a target to practise on: never fires (PracticeDirector).
var holds_fire := false
## Times how far he sees from the gun of a vehicle.
var eyes := 1.0
## Far from the camera he thinks less often (Battlefield.STEP_AWAY).
var sparing := false
## A soldier of an army, not an insurgent (REGULARS).
var regular := false
## The RPG gunner's loader (and the other way round): with him alive the launcher is reloaded faster.
var buddy: SoldierBrain = null
## A MANPADS gunner's missile type (Manpads.TYPES: "strela", "igla"), "" for everyone else.
var manpads := ""
## A jet's crewman on foot wears his flying suit: Airman's tone ("west", "raf", "east"), "" = a soldier.
var airman := ""
## Where this soldier last aimed at an aircraft (world), INF = never: a mounted AA gun's barrels
## follow it (VehicleView) while there is no ground target.
var air_aim := Vector3.INF

# dismounting: the path out of the helicopter, refreshed by the battlefield (world space)
var exit_path: Array[Vector3] = []
var exit_delay := 0.0
# fast-roping: the exit path is in the helicopter's frame (it drifts in the hover), then the
# soldier slides down the rope hanging from rope_anchor to the ground
var exit_local := false
var exit_frame := Transform3D.IDENTITY     # helicopter transform, refreshed every frame
var rope_anchor := Vector3.ZERO            # helicopter frame
var fast_rope := false
var on_rope := false
const ROPE_SPEED := 4.5                    # m/s down the rope
const ROPE_REACH := 0.45                   # s to grab the rope and swing out onto it
const JUMP_UP := 0.9                       # m/s of spring off the sill
const LAND_TIME := 0.34                    # s taking the landing in the knees
## How far into the grab onto the rope he is (0..1, 1 = sliding).
var rope_grab := 1.0
## Jumping down out of the door: seconds in the air so far, -1 = not jumping. The jump lasts hop_time.
var hop := -1.0
var hop_time := 0.5
## Seconds left bending his knees after a jump or the bottom of the rope.
var land_left := 0.0
var exit_jump := false
## His parachute jump (ParaDrop), from his seat in the aircraft until he is out of the harness.
var jump: ParaJump
## PICK UP was pressed while he was still on his way out: he turns round once he is on the ground.
var called_back := false
var low_seat := false           # no room to stand up in this cabin: he slides off the seat
var low_roof := false           # he can stand up in there, but only bent double
var _hop_from := Vector3.ZERO
var _hop_to := Vector3.ZERO

var _goal := Vector3.ZERO        # where we are walking to
var _has_goal := false
var _goal_speed := WALK
var _waypoint := Vector3.ZERO    # detour around an obstacle on the way to _goal
var _has_waypoint := false
var _replan := 0.0
var _think := 0.0
var _no_target_time := 0.0
var _burst_left := 0
var _burst_n := 0                # rounds fired so far in this burst
var _blind_left := 0             # rounds left in a blind burst
var _last_target: SoldierBrain = null
var _shot_cd := 0.0
var _peek_time := 0.0            # >0: standing up to shoot; <0: ducked
var _reload := 0.0
var _bound_cd := 0.0             # wait before moving up to the next cover
var _flash := 0.0
var _stuck_time := 0.0
var _stuck_dist := INF
var _clock := 0.0
var _aware := {}                 # enemy's id -> [how far he has noticed him (1: seen), when he last looked]
## Seconds until a man he lost from sight is new to him again.
const FORGETS := 8.0
var _threat_hint := Vector3.ZERO     # where shots came from, before we saw anyone
var _has_threat_hint := false
var _hint_age := 0.0
## s until he stops worrying about shots from somebody he never saw (else he would lie there for ever).
const HINT_MEMORY := 25.0
var _rng := RandomNumberGenerator.new()


func _init(p_id: int, p_team: int, at: Vector3) -> void:
	id = p_id
	team = p_team
	pos = at
	guard_post = at
	_rng.seed = p_id * 7919 + 13
	_think = _rng.randf() * 0.3        # spread the thinking across frames
	skill = skill_roll(team, _rng)
	health = max_health()
	nerve = _trait_range("nerve")


## A soldier's own marksmanship (times the role's skill).
static func skill_roll(t: int, rng: RandomNumberGenerator) -> float:
	var r: Array = TEAM_TRAITS[t]["skill"]
	return rng.randf_range(r[0], r[1])


## This soldier's side's training and kit (TEAM_TRAITS).
func team_trait(key: String) -> Variant:
	return REGULARS[key] if regular and REGULARS.has(key) else TEAM_TRAITS[team][key]


## Make this one of the Soviet Army's (before he is drawn: Soldier dresses him by it).
func make_regular() -> void:
	regular = true
	skill = _trait_range("skill")
	nerve = _trait_range("nerve")


func _trait_range(key: String) -> float:
	var r: Array = team_trait(key)
	return _rng.randf_range(r[0], r[1])


## Accuracy of an aimed shot: own marksmanship x the role's x how well this side trains the role.
func aim_skill() -> float:
	if heli_hunter != "":
		return skill * float(stat("skill"))
	var rs: Dictionary = team_trait("role_skill")
	return skill * float(stat("skill")) * float(rs.get(role, 1.0))


## How much of the hit chance the next round of a burst keeps (recoil, holding the trigger down).
func burst_aim() -> float:
	var n := float(_burst_n)
	if role == "machine_gunner" or is_vehicle_gunner():
		n *= 0.25
	return pow(float(team_trait("recoil")), n)


## Fighting or on the run with a weapon: not down, not given up, not running away.
func fighting() -> bool:
	return alive() and state != State.FLEE


func max_health() -> float:
	return float(TEAM_TRAITS[team]["health"])


## What a bullet hit of `damage` actually does: with body armour, some hits land on the plate or
## helmet and only bruise (a heavy round, `damage` over 60, gets more through; over 100 it is
## not a rifle bullet and the plate does not matter). Blasts: armour stops some fragments.
func armour_hit(damage: float, blast := false) -> float:
	var a := float(team_trait("armour"))
	if a <= 0.0 or damage > 100.0:
		return damage
	if blast:
		return damage * (1.0 - 0.4 * a)
	if _rng.randf() < a:
		var let_through := float(team_trait("plate"))
		if damage > 60.0:
			let_through = minf(1.0, let_through * 2.5)
		return damage * let_through
	return damage


func set_role(r: String) -> void:
	if not ROLES.has(r):
		r = "rifleman"
	role = r
	mag = mag_size()


func stat(key: String) -> Variant:
	return ROLES[role][key]


## The cartridge this soldier fires (Ballistics.ROUNDS): NATO for us, Warsaw Pact for the enemy,
## the mounted gun's for a vehicle gunner.
func round_id() -> String:
	if is_vehicle_gunner():
		return String(vehicle.stat("gun_round"))
	if team == FRIENDLY:
		match role:
			"sniper": return "762x51"
			"rpg": return "at4"
			_: return "556x45"
	match role:
		"machine_gunner", "sniper": return "762x54r"
		"rpg": return "pg7v"
	return "762x39"


func mag_size() -> int:
	return int(ROLES[role]["mag"])


## How far the enemy's men on foot see, share of a day (RaidDirector: a night raid).
static var enemy_eyes := 1.0


func view_range() -> float:
	if is_vehicle_gunner():
		return float(vehicle.stat("gun_view")) * eyes     # up high on a mounted gun
	return float(ROLES[role]["view"]) * float(team_trait("view")) * (enemy_eyes if team == ENEMY else 1.0)


## Able to fight or move: not dead, not lying wounded and not given up.
func alive() -> bool:
	return state != State.DEAD and state != State.WOUNDED and state != State.SURRENDER


func is_dead() -> bool:
	return state == State.DEAD


func state_name() -> String:
	return STATE_NAMES[state]


func on_ground() -> bool:
	return state != State.RIDING and state != State.DISMOUNT and state != State.IN_VEHICLE and state != State.JUMP


## Manning a vehicle's gun: exposed in the hatch, so enemies can shoot at us.
func is_vehicle_gunner() -> bool:
	return state == State.IN_VEHICLE and vehicle_seat == VehicleBrain.GUNNER and vehicle != null and vehicle.armed()


## Time since his last step (Battlefield steps soldiers far from the camera less often).
var owed := 0.0


# --- called by the battlefield ------------------------------------------------------------
func update(dt: float, world) -> void:
	if state == State.WOUNDED:
		moving = false
		firing = false
		bleed -= dt
		if bleed <= 0.0:
			_die()
		elif carried_by:
			pos = carried_by.pos
			facing = carried_by.facing
		return
	if state == State.DEAD or state == State.RIDING or state == State.JUMP:
		moving = false
		firing = false
		return
	if state == State.SURRENDER:
		moving = false
		firing = false
		crouched = true
		return
	_flash -= dt
	firing = _flash > 0.0
	suppression = maxf(0.0, suppression - dt * float(team_trait("recover")))
	_clock += dt
	_shot_cd -= dt
	_bound_cd -= dt
	_hint_age += dt
	if _reload > 0.0:
		_reload -= dt
		if _reload <= 0.0:
			mag = mag_size()

	if state == State.DISMOUNT:
		_dismount(dt, world)
		return
	if state == State.IN_VEHICLE:
		moving = false
		crouched = false
		if is_vehicle_gunner():
			_think -= dt
			if _think <= 0.0:
				_think = float(team_trait("think"))
				_perceive(world)
			_vehicle_gun(dt, world)
		return

	_think -= dt
	if _think <= 0.0:
		_think = float(team_trait("think"))
		_perceive(world)
		_decide(world)

	match state:
		State.ENGAGE:
			_engage(dt, world)
		State.FLEE:
			crouched = false
			if _has_goal:
				_walk(dt, world)
			else:
				# far enough: lie low here, out of the fight
				fled = true
				guard_post = pos
				_set_state(State.GUARD)
		State.TREAT:
			_treat(dt, world)
		State.GUARD:
			crouched = lies_in_wait
			if _has_goal:
				_walk(dt, world)
			else:
				facing = lerp_angle(facing, guard_facing, 1.0 - exp(-dt * 2.0))
		_:
			_walk(dt, world)


## A round passed close or hit. `from` is where it came from. `blast`: fragments, not a bullet
## (body armour stops fewer of them).
func on_shot_at(from: Vector3, hit: bool, damage: float, blast := false) -> void:
	if state == State.DEAD:
		return
	if blast:
		suppression = minf(1.0, suppression + (0.35 if hit else 0.12))
	else:
		suppress(0.35 if hit else 0.12)
	if hit:
		damage = armour_hit(damage, blast)
		health -= damage
		if health <= 0.0:
			if state == State.WOUNDED or state == State.RIDING or damage > 200.0 or _rng.randf() > float(team_trait("wound")):
				_die()
			else:
				_wound()
			return
	if state == State.WOUNDED or state == State.SURRENDER:
		return
	if state == State.GUARD or state == State.REGROUP or state == State.ADVANCE:
		_threat_hint = from
		_has_threat_hint = true
		_hint_age = 0.0


## Bullets cracking close: adds to suppression, less for steady, trained troops.
func suppress(amount: float) -> void:
	suppression = minf(1.0, suppression + amount * float(team_trait("steady")))


## Wounded from the start (missions): down and bleeding, `seconds` to get them to the pad.
func wound(seconds: float = BLEED_OUT) -> void:
	_wound()
	bleed = seconds


func _wound() -> void:
	health = 1.0
	state = State.WOUNDED
	wounded = true
	bleed = BLEED_OUT
	moving = false
	firing = false
	crouched = true
	target = null
	patient = null
	_drop_carry()


func _die() -> void:
	health = 0.0
	state = State.DEAD
	moving = false
	firing = false
	carried_by = null
	patient = null
	_drop_carry()


func _drop_carry() -> void:
	if carrying:
		carrying.carried_by = null
		carrying = null


## Treated at base: back to full health (while riding).
func heal() -> void:
	health = max_health()
	wounded = false
	bleed = 0.0


## Patched up by a medic in the field: on their feet with half their health, fighting again.
func patch_up() -> void:
	if state != State.WOUNDED:
		return
	health = 50.0
	wounded = false
	bleed = 0.0
	carried_by = null
	crouched = true
	_set_state(State.REGROUP)


## Start getting out: along the exit path after `delay` seconds. With `jump` the step down from the
## door to the ground is a jump off the sill (off for a ramp, or climbing out of a wreck).
func start_dismount(path: Array[Vector3], delay: float, jump := false) -> void:
	exit_jump = jump
	called_back = false
	exit_path = path
	exit_delay = delay
	exit_local = false
	fast_rope = false
	rope_grab = 1.0
	hop = -1.0
	land_left = 0.0
	state = State.DISMOUNT
	crouched = true


## Fast-rope out of a hover: `path` (helicopter frame) to the door, then down the rope at `anchor`.
func start_fast_rope(path: Array[Vector3], anchor: Vector3, delay: float) -> void:
	start_dismount(path, delay)
	exit_local = true
	fast_rope = true
	rope_anchor = anchor


## Still in the cabin (has not reached the rope): can be called back if the hover is lost.
func can_cancel_exit() -> bool:
	return state == State.DISMOUNT and fast_rope and not on_rope


func start_board() -> void:
	if not on_ground() or not alive():
		return
	called_back = false
	_set_state(State.BOARD)
	has_cover = false
	target = null
	patient = null


## Bring a wounded buddy along when boarding.
func carry(w: SoldierBrain) -> void:
	carrying = w


## The helicopter left before we got in: put down whoever we carry and look after ourselves.
func abort_board() -> void:
	_drop_carry()
	_set_state(State.REGROUP)


func set_riding() -> void:
	state = State.RIDING
	holds_post = false
	carried_by = null
	carrying = null
	target = null
	patient = null
	has_cover = false
	_has_goal = false
	crouched = true
	moving = false
	suppression = 0.0
	mag = mag_size()
	_reload = 0.0


# --- perception and decisions ------------------------------------------------------------
func _eye() -> Vector3:
	return pos + Vector3(0, CombatMath.EYE_CROUCHED if crouched else CombatMath.EYE_STANDING, 0)


## Could he make him out from here (Sight)? Whether he has noticed him: `_perceive`.
func can_see(other: SoldierBrain, obstacles: Array[AABB]) -> bool:
	if pos.distance_to(other.pos) > Sight.reach(self, other) * (Sight.KEEP if target == other else 1.0):
		return false
	return CombatMath.exposure(_eye(), other.pos, other.crouched, obstacles) > 0.0


func _perceive(world) -> void:
	if _hint_age > HINT_MEMORY:
		_has_threat_hint = false
	# keep the current target while we can still see it, else take the nearest visible enemy
	if target and (not target.alive() or not can_see(target, world.obstacles)):
		target = null
	# a TOW crew has nothing for men on foot: it looks for armour only
	var armour_only: bool = is_vehicle_gunner() and VehicleBrain.KINDS[vehicle.kind].has("missile_only")
	var best_d := INF
	var most := view_range() * Sight.MOST
	for e in world.enemies_of(team):
		var d := pos.distance_to(e.pos)
		if d > most:
			continue
		if can_see(e, world.obstacles) and _noticed(e, world):
			world.report_contact(team, e)
			if armour_only and not (e.is_vehicle_gunner() and e.vehicle.enclosed()):
				continue
			if target == null and d < best_d:
				best_d = d
				target = e


## Another look at `e`, who is in plain view: true once he has taken in what it is. Quicker the closer, when he faces
## that way, when the other fires, and when one of his own side has called him out.
func _noticed(e: SoldierBrain, world) -> bool:
	var a: Array = _aware.get(e.id, [])
	if a.is_empty():
		a = [0.0, _clock - float(team_trait("think"))]
		_aware[e.id] = a
	var gap := _clock - float(a[1])
	a[1] = _clock
	if gap > 1.0:
		a[0] = maxf(0.0, float(a[0]) - gap / FORGETS)
		gap = float(team_trait("think"))
	if float(a[0]) < 1.0:
		var help := 1.0
		if Sight.flashing(e):
			help = 4.0
		elif (world.contacts(team) as Dictionary).has(e.id):
			help = 3.0
		a[0] = minf(1.0, float(a[0]) + Sight.notice(gap, self, e.pos, Sight.reach(self, e), help))
	return float(a[0]) >= 1.0


## The enemy position to worry about: who we see, else the nearest the team knows of.
func _threat(world) -> Variant:
	if target:
		return target.pos
	var best: Variant = null
	var best_d := INF
	var known: Dictionary = world.contacts(team)
	for k in known:
		var p: Vector3 = known[k]
		var d := pos.distance_to(p)
		if d < best_d and d < view_range() + 20.0:
			best_d = d
			best = p
	if best == null and _has_threat_hint:
		best = _threat_hint
	return best


func _decide(world) -> void:
	var threat: Variant = _threat(world)
	if state == State.FLEE:
		# caught up with on the run: hands up
		if threat != null and pos.distance_to(threat) < 12.0:
			_surrender(world)
		return
	if threat != null and nerve < 5.0 and state in [State.GUARD, State.TAKE_COVER, State.ENGAGE] and _breaks(world, threat):
		return
	if role == "medic" and team == FRIENDLY and state in [State.REGROUP, State.ADVANCE, State.TAKE_COVER, State.ENGAGE]:
		# a buddy down nearby comes first, unless we are pinned or someone is right on top of us
		var close_enemy: bool = target != null and pos.distance_to(target.pos) < 25.0
		if suppression < 0.6 and not close_enemy:
			var w: SoldierBrain = world.wounded_near(self, TREAT_RANGE)
			if w:
				world.release_cover(self)
				has_cover = false
				patient = w
				_treat_left = TREAT_TIME
				_set_state(State.TREAT)
				return
	match state:
		State.REGROUP, State.ADVANCE, State.GUARD:
			if threat != null and dug_in and pos.distance_to(guard_post) > 3.0 and state == State.GUARD and _has_goal:
				return                       # still on his way to his foxhole
			if threat != null and (perch or dug_in):
				_set_state(State.ENGAGE)     # up on the roof or the ridge, or dug in: fight from here
				has_cover = dug_in
				return
			if threat != null:
				_take_cover_from(threat, world, 30.0, false)
				return
			if state == State.REGROUP and holds_post:
				_set_state(State.GUARD)
				_go(guard_post, WALK)
				return
			if state == State.REGROUP:
				var anchor: Vector3 = world.formation_anchor(self)
				_go(anchor, WALK if pos.distance_to(anchor) < 15.0 else SPRINT)
				crouched = not moving
				if world.order_of(self) == "advance":
					_set_state(State.ADVANCE)
			elif state == State.ADVANCE:
				if world.order_of(self) == "regroup":
					_set_state(State.REGROUP)
					return
				var a: Vector3 = world.formation_anchor(self)
				_go(a, WALK if pos.distance_to(a) < 10.0 else SPRINT)
				crouched = false
		State.TAKE_COVER:
			if not _has_goal:
				_set_state(State.ENGAGE)
		State.ENGAGE:
			if threat == null:
				_no_target_time += 0.3
				if _no_target_time > 6.0:
					# all quiet
					world.release_cover(self)
					has_cover = false
					_has_threat_hint = false
					if team == FRIENDLY:
						_set_state(State.REGROUP)
					else:
						_set_state(State.GUARD)
						_go(guard_post, WALK)
				return
			if target == null:
				_no_target_time += 0.3
				# we know where they are but cannot see them from here: move up
				if not perch and not dug_in and _no_target_time > 4.0 and _bound_cd <= 0.0 and world.movers_of(self) < maxi(1, world.team_size_of(self) / 2):
					_take_cover_from(threat, world, 35.0, true)
			else:
				_no_target_time = 0.0
				# friendlies bound forward from cover to cover while the others shoot
				var far: bool = pos.distance_to(target.pos) > 30.0
				if team == FRIENDLY and not dug_in and far and suppression < 0.3 and _bound_cd <= 0.0 \
						and world.movers_of(self) < maxi(1, world.team_size_of(self) / 2):
					_take_cover_from(target.pos, world, 25.0, true)
		State.TREAT:
			if patient == null or patient.state != State.WOUNDED or patient.carried_by != null:
				patient = null
				_set_state(State.REGROUP)
		State.MOUNT:
			crouched = false
			if vehicle == null or vehicle.destroyed:
				vehicle = null
				_set_state(State.REGROUP if team == FRIENDLY else State.GUARD)
				return
			_go(vehicle.door_point(vehicle_seat), SPRINT)
		State.BOARD:
			crouched = false
			if carrying and carrying.state == State.WOUNDED and carrying.carried_by != self:
				# fetch the wounded buddy first
				if pos.distance_to(carrying.pos) < 1.2:
					carrying.carried_by = self
				else:
					_go(carrying.pos, SPRINT)
					return
			elif carrying and carrying.state != State.WOUNDED:
				carrying = null       # died meanwhile
			var door: Vector3 = world.board_point(self)
			_go(door, WALK if carrying else SPRINT)


## Weigh the fight: comrades down close by, rounds cracking past, nobody left beside him, the
## enemy right on top of him. Once some of his side are down and the fear passes his nerve he
## gives up (the squad close) or runs. Nobody breaks before the first of his side goes down.
func _breaks(world, threat: Vector3) -> bool:
	var c: Vector2i = world.comrades_down(self, NERVE_RADIUS)     # x: down, y: still fighting
	if c.x == 0 and not fled:
		return false
	var lost := float(c.x) / maxf(1.0, float(c.x + c.y))
	var fear := lost * 0.9 + suppression * 0.35
	if c.y == 0:
		fear += 0.25          # on his own
	var d := pos.distance_to(threat)
	if d < SURRENDER_RANGE:
		fear += 0.2
	if health < max_health() * 0.6:
		fear += 0.15
	if fled:
		fear += 0.2           # ran once already
	if fear <= nerve:
		return false
	if d < SURRENDER_RANGE and _rng.randf() < 0.65:
		_surrender(world)
	else:
		_flee(world, threat)
	return true


func _surrender(world) -> void:
	world.release_cover(self)
	has_cover = false
	target = null
	_set_state(State.SURRENDER)
	moving = false
	crouched = true
	news = "surrender"


func _flee(world, threat: Vector3) -> void:
	world.release_cover(self)
	has_cover = false
	target = null
	var away := pos - threat
	away.y = 0.0
	if away.length() < 0.1:
		away = Vector3(_rng.randf_range(-1, 1), 0, _rng.randf_range(-1, 1))
	away = away.normalized().rotated(Vector3.UP, _rng.randf_range(-0.6, 0.6))
	_set_state(State.FLEE)
	_go(pos + away * _rng.randf_range(FLEE_DISTANCE.x, FLEE_DISTANCE.y), SPRINT)
	news = "flee"


func _take_cover_from(threat: Vector3, world, max_travel: float, closer: bool) -> void:
	world.release_cover(self)
	var spot: Variant = world.find_cover(self, threat, max_travel, closer)
	_bound_cd = _rng.randf_range(5.0, 9.0)
	_no_target_time = 0.0
	if spot == null and closer and pos.distance_to(threat) > 35.0:
		# open ground and they are still far: rush forward, then look again
		has_cover = false
		var fwd := threat - pos
		fwd.y = 0.0
		_set_state(State.TAKE_COVER)
		_go(pos + fwd.normalized() * minf(_rng.randf_range(12.0, 22.0), fwd.length() - 25.0), SPRINT)
		return
	if spot == null:
		# nothing nearby: get down where we are and fight
		has_cover = false
		_has_goal = false
		_set_state(State.ENGAGE)
		return
	if closer and pos.distance_to(spot) < 3.0:
		# no better cover closer in: stay and keep shooting, unless we outnumber them,
		# then rush straight at them instead of sitting here
		if world.team_size_of(self) <= world.contacts(team).size():
			has_cover = pos.distance_to(spot) < 1.0
			_set_state(State.ENGAGE)
			return
		world.release_cover(self)
		has_cover = false
		var dir := threat - pos
		dir.y = 0.0
		_set_state(State.TAKE_COVER)
		_go(pos + dir.normalized() * minf(15.0, dir.length() - 8.0), SPRINT)
		return
	cover_spot = spot
	has_cover = true
	_set_state(State.TAKE_COVER)
	_go(spot, SPRINT)


func _set_state(s: int) -> void:
	state = s
	_has_goal = false
	_has_waypoint = false
	_peek_time = -_rng.randf_range(0.3, 1.0)
	_no_target_time = 0.0


# --- actions -----------------------------------------------------------------------------
func _engage(dt: float, world) -> void:
	moving = false
	var aim_at: Variant = target.pos if target else _threat(world)
	if aim_at != null:
		var d: Vector3 = aim_at - pos
		facing = lerp_angle(facing, atan2(-d.x, -d.z), 1.0 - exp(-dt * 8.0))
	if mag <= 0 and _reload <= 0.0:
		_reload = float(stat("reload"))
	# ducked (negative) or up shooting (positive)
	if target:
		_last_target = target
	if _peek_time < 0.0:
		crouched = true
		_peek_time += dt
		if _blind_left > 0:
			_blind_fire(world)
		if _peek_time >= 0.0:
			if _reload > 0.0 or suppression > float(team_trait("pinned")):
				_peek_time = -_rng.randf_range(0.5, 1.2)       # stay down
				# insurgents pinned down: rifle over the wall, a burst without looking
				if _reload <= 0.0 and mag > 0 and _rng.randf() < float(team_trait("blind")) \
						and _last_target != null and _last_target.alive():
					_blind_left = _rng.randi_range(4, 9)
					_burst_n = 0
			else:
				_peek_time = _trait_range("peek")
				_burst_left = 0
				_shot_cd = _trait_range("aim")                    # time to aim
		return
	# no cover: fight crouched (the hard part of the soldier is not hidden, just smaller)
	crouched = not has_cover
	_peek_time -= dt
	if _peek_time <= 0.0:
		_peek_time = -_trait_range("duck") * (1.0 + suppression)
		return
	if target == null or _reload > 0.0 or _shot_cd > 0.0:
		return
	if _burst_left <= 0:
		var b: Array = stat("burst")
		_burst_left = maxi(1, roundi(_rng.randi_range(b[0], b[1]) * float(team_trait("spray")))) if int(b[1]) > 1 else 1
		_burst_n = 0
	world.fire(self, target)
	mag -= 1
	_flash = 0.06
	_burst_left -= 1
	_burst_n += 1
	var rest: Array = stat("rest")
	_shot_cd = float(stat("gap")) if _burst_left > 0 else _rng.randf_range(rest[0], rest[1])


## One round of a blind burst from behind cover (still crouched, not exposed).
func _blind_fire(world) -> void:
	if _shot_cd > 0.0 or mag <= 0 or _last_target == null or not _last_target.alive() or float(stat("blast")) > 0.0:
		if mag <= 0 or _last_target == null or not _last_target.alive():
			_blind_left = 0
		return
	blind = true
	world.fire(self, _last_target)
	blind = false
	mag -= 1
	_flash = 0.06
	_blind_left -= 1
	_burst_n += 1
	_shot_cd = float(stat("gap"))


## On a vehicle's gun: no ducking, just traverse onto the target and fire long bursts (a tank gun:
## one shell, then the loader needs his time).
func _vehicle_gun(dt: float, world) -> void:
	var aim_at: Variant = target.pos if target else null
	if aim_at != null:
		var d: Vector3 = aim_at - pos
		facing = lerp_angle(facing, atan2(-d.x, -d.z), 1.0 - exp(-dt * 4.0))
	if mag <= 0 and _reload <= 0.0:
		_reload = 5.0
	if target == null or _reload > 0.0 or _shot_cd > 0.0:
		return
	var cannon := vehicle.cannon()
	if not cannon.is_empty():
		# the turret has to be on the target before a tank gun fires
		if absf(angle_difference(facing, atan2(pos.x - target.pos.x, pos.z - target.pos.z))) > 0.06:
			return
		_burst_n = 0
		world.fire(self, target)
		_flash = 0.12
		_shot_cd = _rng.randf_range(cannon["rest"].x, cannon["rest"].y)
		return
	if _burst_left <= 0:
		_burst_left = _rng.randi_range(6, 12)
		_burst_n = 0
	world.fire(self, target)
	mag -= 1
	_flash = 0.06
	_burst_left -= 1
	_burst_n += 1
	_shot_cd = 0.08 if _burst_left > 0 else _rng.randf_range(0.8, 1.6)


## Walk to `v`'s door for `seat` and wait there; the motor pool puts us in.
func start_mount(v: VehicleBrain, seat: int) -> void:
	vehicle = v
	vehicle_seat = seat
	has_cover = false
	target = null
	_set_state(State.MOUNT)


## In the seat. The gunner gets a belt-fed gun with a big box of ammunition.
func enter_vehicle() -> void:
	state = State.IN_VEHICLE
	_has_goal = false
	moving = false
	crouched = false
	if vehicle_seat == VehicleBrain.GUNNER:
		mag = 200


## Out of the vehicle, standing at `at`, ready to fight.
func leave_vehicle(at: Vector3) -> void:
	pos = at
	vehicle = null
	vehicle_seat = -1
	mag = mag_size()
	_set_state(State.REGROUP if team == FRIENDLY else State.GUARD)
	if team == ENEMY:
		guard_post = at


## Medic: run to the patient, kneel and work on them, then they get up and fight again.
func _treat(dt: float, world) -> void:
	if patient == null:
		return
	if pos.distance_to(patient.pos) > 1.3:
		_go(patient.pos, SPRINT)
		_walk(dt, world)
		crouched = false
		return
	_has_goal = false
	moving = false
	crouched = true
	var d := patient.pos - pos
	facing = atan2(-d.x, -d.z)
	_treat_left -= dt * (1.0 - 0.5 * suppression)
	if _treat_left <= 0.0:
		patient.patch_up()
		patient = null
		_set_state(State.REGROUP)


## Out of the aircraft: up from the seat, stooped to the door, a jump down to the ground (or onto the
## rope and down it), knees taking the landing, then running clear.
func _dismount(dt: float, world) -> void:
	moving = false
	if exit_delay > 0.0:
		exit_delay -= dt
		return
	if land_left > 0.0:
		land_left -= dt
		return
	if hop >= 0.0:
		hop += dt
		if hop < hop_time:
			var k := hop / hop_time
			pos = _hop_from.lerp(_hop_to, k)
			pos.y = _hop_from.y + JUMP_UP * hop - 4.905 * hop * hop
			return
		pos = _hop_to
		hop = -1.0
		land_left = LAND_TIME
		return
	if exit_path.is_empty():
		if fast_rope:
			# hands on the rope, slide down under the drifting helicopter
			crouched = false
			var a := exit_frame * rope_anchor
			var inward := exit_frame.origin - a
			if not on_rope:
				on_rope = true
				rope_grab = 0.0
				_hop_from = exit_frame.affine_inverse() * pos
			# he turns to face the aircraft as he swings out onto it
			facing = lerp_angle(facing, atan2(-inward.x, -inward.z), minf(1.0, dt * 7.0))
			if rope_grab < 1.0:
				rope_grab = minf(1.0, rope_grab + dt / ROPE_REACH)
				var from := exit_frame * _hop_from
				var k := smoothstep(0.0, 1.0, rope_grab)
				pos = from.lerp(Vector3(a.x, minf(from.y, a.y) - 0.25, a.z), k)
				return
			pos = Vector3(a.x, minf(pos.y, a.y) - ROPE_SPEED * dt, a.z)
			var gy: float = world.ground_y(pos)
			if pos.y > gy:
				return
			pos.y = gy
			on_rope = false
			fast_rope = false
			land_left = LAND_TIME
			return
		_set_state(State.REGROUP)
		crouched = false
		return
	var p: Vector3 = exit_frame * exit_path[0] if exit_local else exit_path[0]
	var to := p - pos
	if to.length() > 0.05 and Vector2(to.x, to.z).length() > 0.05:
		facing = lerp_angle(facing, atan2(-to.x, -to.z), minf(1.0, dt * 12.0))
	if exit_jump and not exit_local and to.y < -0.2 and p.y < world.ground_y(p) + 0.15:
		# the last step is down out of the door: jump it
		_hop_from = pos
		_hop_to = p
		hop = 0.0
		hop_time = (JUMP_UP + sqrt(JUMP_UP * JUMP_UP + 19.62 * -to.y)) / 9.81
		exit_path.remove_at(0)
		crouched = false
		return
	# stooped in the cabin, running once he is on the ground
	var inside: bool = exit_local or pos.y > world.ground_y(pos) + 0.25
	var step := (2.2 if inside else SPRINT) * dt
	if to.length() <= step:
		pos = p
		exit_path.remove_at(0)
	else:
		pos += to.normalized() * step
	moving = true
	crouched = inside


## What he is doing on his way out of an aircraft, for the other players' screens (co-op):
## [act, a, b], see the ACT_ constants of NetProto.
func exit_act() -> Array:
	if state != State.DISMOUNT:
		return [NetProto.ACT_NONE, 0.0, 0.0]
	if on_rope:
		return [NetProto.ACT_GRAB, rope_grab, 0.0] if rope_grab < 1.0 else [NetProto.ACT_ROPE, 0.0, 0.0]
	if exit_delay > 0.0:
		return [NetProto.ACT_SEAT, exit_delay, 0.0]
	if hop >= 0.0:
		return [NetProto.ACT_HOP, hop, hop_time]
	if land_left > 0.0:
		return [NetProto.ACT_LAND, land_left, 0.0]
	return [NetProto.ACT_NONE, 0.0, 0.0]


## Co-op client: take over the host's exit_act.
func mirror_act(act: int, a: float, b: float) -> void:
	exit_delay = a if act == NetProto.ACT_SEAT else 0.0
	hop = a if act == NetProto.ACT_HOP else -1.0
	hop_time = maxf(b, 0.1) if act == NetProto.ACT_HOP else hop_time
	land_left = a if act == NetProto.ACT_LAND else 0.0
	on_rope = act == NetProto.ACT_GRAB or act == NetProto.ACT_ROPE
	rope_grab = a if act == NetProto.ACT_GRAB else 1.0


## Co-op client: carry on with it until the host's next word (snapshots come 10 times a second).
func mirror_act_step(dt: float) -> void:
	exit_delay = maxf(0.0, exit_delay - dt)
	rope_grab = minf(1.0, rope_grab + dt / ROPE_REACH)
	if hop >= 0.0:
		hop += dt
		if hop >= hop_time:
			hop = -1.0
			land_left = LAND_TIME
	else:
		land_left = maxf(0.0, land_left - dt)


## Off to `p` (an order from outside the brain, like an RPG team going after a helicopter).
func move_to(p: Vector3, sprint := true) -> void:
	perch = false
	guard_post = p
	if state == State.ENGAGE or state == State.TAKE_COVER:
		_set_state(State.GUARD)
	_go(p, SPRINT if sprint else WALK)


## On the way somewhere (has a place to walk to).
func walking() -> bool:
	return _has_goal


func _go(p: Vector3, speed: float) -> void:
	if not _has_goal or _goal.distance_to(p) > 1.0:
		_replan = 0.0
		_stuck_time = 0.0
		_stuck_dist = INF
	_goal = p
	_goal_speed = speed
	_has_goal = true


func _walk(dt: float, world) -> void:
	if not _has_goal:
		moving = false
		return
	var flat := Vector3(_goal.x - pos.x, 0, _goal.z - pos.z)
	if flat.length() < 0.35:
		_has_goal = false
		moving = false
		return
	# not getting any closer for 2 s (wedged against something): stop here
	_stuck_time += dt
	if flat.length() < _stuck_dist - 0.3:
		_stuck_dist = flat.length()
		_stuck_time = 0.0
	elif _stuck_time > 2.0:
		_has_goal = false
		moving = false
		if has_cover and pos.distance_to(cover_spot) > 1.5:
			has_cover = false
		return
	_replan -= dt
	if _replan <= 0.0:
		_replan = 0.5
		_plan_detour(world.obstacles)
	var aim := _waypoint if _has_waypoint else _goal
	var to := Vector3(aim.x - pos.x, 0, aim.z - pos.z)
	if _has_waypoint and to.length() < 0.5:
		_has_waypoint = false
		_replan = 0.0
		return
	var speed := _goal_speed * float(stat("speed")) * (0.6 if crouched else 1.0) * (1.0 - 0.3 * suppression)
	var stepv := to.normalized() * minf(speed * dt, to.length())
	pos = CombatMath.push_out(pos + stepv, world.obstacles, 0.35)
	pos.y = world.ground_y(pos)
	facing = lerp_angle(facing, atan2(-to.x, -to.z), 1.0 - exp(-dt * 10.0))
	moving = true


## If an obstacle is in the way, head for its nearest corner that gets us around it.
func _plan_detour(obstacles: Array[AABB]) -> void:
	_has_waypoint = false
	var blocking: AABB
	var found := false
	var best_t := INF
	for box in obstacles:
		# test at knee height above the box's own base, so slopes do not matter
		var y := box.position.y + 0.5
		var a := Vector3(pos.x, y, pos.z)
		var b := Vector3(_goal.x, y, _goal.z)
		var g := box.grow(0.3)
		if g.has_point(b):
			continue      # the goal is right against it (cover): fine
		if CombatMath.segment_hits_box(a, b, g):
			var t := a.distance_to(g.get_center())
			if t < best_t:
				best_t = t
				blocking = g
				found = true
	if not found:
		return
	var best := INF
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			var c := blocking.get_center()
			var corner := Vector3(c.x + sx * (blocking.size.x * 0.5 + 0.9), pos.y, c.z + sz * (blocking.size.z * 0.5 + 0.9))
			if pos.distance_to(corner) < 0.7:
				continue      # standing on it already: go on to the next corner
			var cost := pos.distance_to(corner) + corner.distance_to(_goal)
			var ky := blocking.position.y + 0.8
			if not CombatMath.segment_hits_box(Vector3(pos.x, ky, pos.z), Vector3(corner.x, ky, corner.z), blocking.grow(-0.2)) and cost < best:
				best = cost
				_waypoint = corner
				_has_waypoint = true
