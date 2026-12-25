class_name JetWeapons
extends RefCounted
## What a jet's pilot shoots with: one FIRE button and one WEAPON button that goes through what it carries (gun,
## bombs, Mavericks, the kinds of air missile). Missiles look for their target by themselves: with one of them picked the
## seeker takes whatever is nearest to the nose, and once it has a LOCK, FIRE sends it off.
##   air missiles  AircraftDef.air_missiles, flown by EnemyMissiles (`air`), the same as the computer's fighters fire
##   Maverick      AircraftDef.missile_kind "agm65", flown by HeliMissiles; it follows its own vehicle, nobody has to steer
## Targets are always the other side's, whichever side the player is on: world.gd gives `prey` and `vehicles`.

const NAMES := {"gun": "GUN", "bomb": "BOMBS", "agm65": "MAVERICK", "aim9": "AIM-9", "aim7": "AIM-7", "r60": "R-60", "r27": "R-27"}
const GROUND := {"reach": Vector2(500.0, 7000.0), "cone": 0.30, "lock_time": 1.2}
const LOOK := 0.1                    # s between two looks round
const LET_GO := 1.25                 # how much further off the nose a target it already has may get
const RADAR := 1.1                   # rad off the nose where the radar still holds a target for its missile

var heli: Helicopter
var carried: Array[String] = []      # weapon ids, in the order the button goes
var picked := 0
var target: Variant = null           # Helicopter or VehicleBrain: what the seeker looks at
var lock := 0.0                      # 0..1: 1 = it has it
var missiles: Array = []             # [kind, node or null], the ones still on their rails
## () -> Array[Helicopter] of the other side in the air; () -> Array[VehicleBrain] of the other side
var prey: Callable
var vehicles: Callable
var air: EnemyMissiles
var _look_t := 0.0
var _again := 0.0
var _was_locked := false


func setup(h: Helicopter) -> void:
	heli = h
	carried.clear()
	picked = 0
	_drop_target()
	var d := h.def
	if not fitted_on(d):
		return
	if h.cannon.fitted(): carried.append("gun")
	if h.bombs.fitted(): carried.append("bomb")
	if h.missiles.has_missiles(): carried.append(d.missile_kind)
	for m: Array in d.air_missiles:
		if m[0] not in carried: carried.append(m[0])
	rearm()


## The jets have it; the helicopters keep a button for each weapon.
static func fitted_on(d: AircraftDef) -> bool:
	return d.plane and bool((d.flight.get("plane", {}) as Dictionary).get("jet", false))


func rearm() -> void:
	missiles.clear()
	for m: Array in (heli.def.air_missiles if not carried.is_empty() else []):
		var node := heli.model.find_child(m[1], true, false) as Node3D
		if node: node.visible = true
		missiles.append([m[0], node])
	_drop_target()


func fitted() -> bool:
	return not carried.is_empty()


func current() -> String:
	return carried[picked] if fitted() else ""


func title(id := "") -> String:
	return NAMES.get(id if id != "" else current(), "")


func left(id := "") -> int:
	match id if id != "" else current():
		"": return 0
		"gun": return heli.cannon.ammo
		"bomb": return heli.bombs.left
		"agm65": return heli.missiles.left
	return missiles.filter(func(m: Array) -> bool: return m[0] == (id if id != "" else current())).size()


func seeks() -> bool:
	return current() not in ["", "gun", "bomb"]


func locked() -> bool:
	return seeks() and lock >= 1.0 and _still_there(target)


## WEAPON: the next one it carries.
func next() -> void:
	if fitted(): pick(carried[(picked + 1) % carried.size()])


func pick(id: String) -> void:
	if id in carried:
		picked = carried.find(id)
		_drop_target()


## FIRE for what goes off one at a time (the gun fires while FIRE is held: Helicopter). Returns "" or why not.
func shoot() -> String:
	if not seeks() or _again > 0.0:
		return ""
	var id := current()
	var what := title()
	if heli.missiles_safe != "":
		return heli.missiles_safe
	if heli.fm.on_ground:
		return "%s: WEIGHT ON WHEELS" % what
	if left() <= 0:
		return "NO %s LEFT" % what
	if not locked():
		return "%s: NO LOCK, POINT THE NOSE AT %s" % [what, "A VEHICLE" if id == "agm65" else "AN AIRCRAFT"]
	_again = 0.8
	if id == "agm65":
		var v: VehicleBrain = target
		return heli.missiles.fire(func() -> Vector3: return v.pos + Vector3(0, 1.0, 0) if v else Vector3.INF)
	var h: Helicopter = target
	for i in missiles.size():
		if missiles[i][0] != id:
			continue
		var node: Node3D = missiles[i][1]
		missiles.remove_at(i)
		var from := heli.fm.pos + heli.fm.basis * Vector3(0, 1.2, 0)
		if node:
			from = node.global_position
			node.visible = false
		air.launch(from, heli.fm.vel, id, h, holds.bind(h.get_instance_id()) if is_radar(id) else Callable())
		break
	return ""


static func is_radar(id: String) -> bool:
	return Manpads.TYPES.has(id) and bool(Manpads.TYPES[id].get("radar", false))


## The radar still lights up this one for a missile on its way.
func holds(key: int) -> bool:
	var h := instance_from_id(key) as Helicopter
	if h == null or not is_instance_valid(heli) or heli.fm.crashed:
		return false
	return (-heli.fm.basis.z).angle_to(h.fm.pos - heli.fm.pos) < RADAR and FighterJet.radar_sees(h)


func step(dt: float) -> void:
	_again = maxf(0.0, _again - dt)
	if air and prey.is_valid() and (not air.logic.missiles.is_empty() or air.smoking()):
		air.step(dt, prey.call().filter(func(h: Variant) -> bool: return is_instance_valid(h) and not h.fm.crashed))
	if not fitted():
		return
	_look_t -= dt
	if _look_t > 0.0:
		return
	_look_t += LOOK
	_look(LOOK)


## The seeker's growl in the headset, 0..1.
func tone() -> float:
	return 0.0 if not seeks() or target == null else (1.0 if locked() else 0.25)


## Where the target is for the head-up display, degrees right and up of the nose from the pilot's eye; INF = none.
func target_spot() -> Vector2:
	if not seeks() or not _still_there(target):
		return Vector2.INF
	var d := heli.fm.basis.inverse() * (place(target) - heli.fm.pos) - heli.def.cockpit_eye
	return Vector2(rad_to_deg(atan2(d.x, -d.z)), rad_to_deg(atan2(d.y, Vector2(d.x, d.z).length())))


func _look(dt: float) -> void:
	if not seeks() or left() <= 0 or heli.fm.on_ground or heli.fm.crashed or heli.missiles_safe != "":
		_drop_target()
		return
	var now: Variant = _find()
	if now == null:
		_drop_target()
		return
	if not is_same(now, target):
		target = now
		lock = 0.0
	lock = minf(1.0, lock + dt / float(_seeker()["lock_time"]))
	if locked() and not _was_locked and heli.controls:
		heli.controls.show_message("%s LOCK: %s %.1f KM" % [title(), target_name(), distance() / 1000.0], 1.5)
	_was_locked = locked()


func _drop_target() -> void:
	target = null
	lock = 0.0
	_was_locked = false


func _seeker() -> Dictionary:
	return GROUND if current() == "agm65" else Manpads.type_of(current())


## What the seeker sees nearest to the nose; it keeps the one it has until that one leaves its view.
func _find() -> Variant:
	var t := _seeker()
	var reach: Vector2 = t["reach"]
	var cone := float(t["cone"])
	var ground := current() == "agm65"
	var list: Callable = vehicles if ground else prey
	if not list.is_valid():
		return null
	var best: Variant = null
	var least := INF
	var nose := -heli.fm.basis.z
	for one: Variant in list.call():
		if not _still_there(one):
			continue
		var to := place(one) - heli.fm.pos
		var d := to.length()
		var off := nose.angle_to(to)
		var mine := is_same(one, target)
		if d < reach.x * (0.7 if mine else 1.0) or d > reach.y or off > cone * (LET_GO if mine else 1.0):
			continue
		if is_radar(current()) and not FighterJet.radar_sees(one):
			continue
		var worth := off + d / reach.y * 0.1 - (cone * 0.5 if mine else 0.0)
		if worth < least and CombatMath.has_los(heli.fm.pos, place(one), []):
			least = worth
			best = one
	return best


static func _still_there(one: Variant) -> bool:
	if one is VehicleBrain:
		return not (one as VehicleBrain).destroyed
	return is_instance_valid(one) and one is Helicopter and (one as Helicopter).visible and not (one as Helicopter).fm.crashed


static func place(one: Variant) -> Vector3:
	return (one as VehicleBrain).pos + Vector3(0, 1.2, 0) if one is VehicleBrain else (one as Helicopter).aim_point()


func distance() -> float:
	return place(target).distance_to(heli.fm.pos) if _still_there(target) else 0.0


func target_name() -> String:
	if not _still_there(target):
		return ""
	if target is VehicleBrain:
		return String((target as VehicleBrain).kind).to_upper().replace("_", "-")
	return (target as Helicopter).def.display_name.split(" ")[0]


## For the line at the bottom of the screen.
func line() -> String:
	if not fitted():
		return ""
	var t := "WEAPON %s %d" % [title(), left()]
	if seeks() and left() > 0:
		if locked(): t += "   LOCK %s %.1f KM" % [target_name(), distance() / 1000.0]
		elif _still_there(target): t += "   LOCKING %s" % target_name()
		else: t += "   NO TARGET AHEAD"
	return t
