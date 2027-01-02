class_name JetWeapons
extends RefCounted
## What a jet's pilot shoots with: one FIRE button and one WEAPON button that goes through what it carries (gun,
## bombs, Mavericks, the kinds of air missile). Missiles look for their target by themselves: with one of them picked the
## seeker takes whatever is nearest to the nose, and once it has a lock, FIRE sends it off. Nothing is written on the
## screen about it: the seeker's tone and the box on the head-up display tell the pilot.
##   air missiles  AircraftDef.air_missiles, flown by EnemyMissiles (`air`), the same as the computer's fighters fire
##   Maverick, Kh-29T  AircraftDef.missile_kind, flown by HeliMissiles; they follow their own vehicle, nobody has to steer
## Targets are always the other side's, whichever side the player is on: world.gd gives `prey` and `vehicles`.

## The pictures of the place `at` are safe; `seen` = the enemy vehicles on them.
signal photos_home(at: Vector3, seen: Array)
signal photo_taken

const NAMES := {"gun": "GUN", "bomb": "BOMBS", "agm65": "MAVERICK", "kh29": "KH-29T", "aim9": "AIM-9", "aim7": "AIM-7", "r60": "R-60", "r27": "R-27", "r23": "R-23", "camera": "CAMERA"}
## A picture shows what stands within `half` metres of the place under the aircraft; it has to fly between these heights
## and not lean over more than `bank` degrees. The pictures count once they are `away` metres from there, or on the ground.
const PHOTO := {"half": 420.0, "low": 60.0, "high": 1200.0, "bank": 35.0, "gap": 0.7, "away": 4200.0}
## The missiles that look for a vehicle: what each one's seeker sees.
const GROUND := {"agm65": {"reach": Vector2(500.0, 7000.0), "cone": 0.30, "lock_time": 1.2},
	"kh29": {"reach": Vector2(700.0, 8000.0), "cone": 0.28, "lock_time": 1.4}}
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
var film := 0
var photos: Array = []               # [place, vehicles] of the pictures not yet home
var _look_t := 0.0
var _again := 0.0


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
	if d.cameras > 0: carried.append("camera")
	photos.clear()
	for m: Array in d.air_missiles:
		if m[0] not in carried: carried.append(m[0])
	rearm()


## The jets have it; the helicopters keep a button for each weapon.
static func fitted_on(d: AircraftDef) -> bool:
	return d.plane and bool((d.flight.get("plane", {}) as Dictionary).get("jet", false))


func rearm() -> void:
	film = heli.def.cameras if heli else 0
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
		"agm65", "kh29": return heli.missiles.left
		"camera": return film
	return missiles.filter(func(m: Array) -> bool: return m[0] == (id if id != "" else current())).size()


func seeks() -> bool:
	return current() not in ["", "gun", "bomb", "camera"]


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
	if current() == "camera":
		return _photograph()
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
		return "%s: NO LOCK, POINT THE NOSE AT %s" % [what, "A VEHICLE" if id in GROUND else "AN AIRCRAFT"]
	_again = 0.8
	if id in GROUND:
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
		air.launch(from, heli.fm.vel, id, h, holds.bind(h.get_instance_id()) if is_radar(id) else Callable(), node)
		break
	return ""


## The cameras under the aircraft: "" or why there is no picture.
func _photograph() -> String:
	if _again > 0.0 or film <= 0 or heli.fm.on_ground:
		return ""
	if heli.missiles_safe != "":                # a full cockpit's camera switches
		return heli.missiles_safe
	var h := heli.fm.radar_alt_ft() / 3.281
	if h < float(PHOTO["low"]) or h > float(PHOTO["high"]):
		return "CAMERAS: FLY BETWEEN 200 AND 4,000 FT OVER IT"
	if absf(heli.fm.bank_deg()) > float(PHOTO["bank"]):
		return "CAMERAS: WINGS LEVEL"
	_again = PHOTO["gap"]
	film -= 1
	var at := heli.fm.pos
	var seen: Array = []
	for v: VehicleBrain in (vehicles.call() if vehicles.is_valid() else []):
		if not v.destroyed and Vector2(v.pos.x - at.x, v.pos.z - at.z).length() < float(PHOTO["half"]):
			seen.append(v)
	# one place, however many pictures of it
	for p: Array in photos:
		if (p[0] as Vector3).distance_to(at) < float(PHOTO["half"]) * 1.5:
			for v: VehicleBrain in seen:
				if v not in p[1]: p[1].append(v)
			photo_taken.emit()
			return ""
	photos.append([at, seen])
	photo_taken.emit()
	return ""


## The pictures come home once nobody there can stop them any more.
func _develop() -> void:
	if photos.is_empty() or heli.fm.crashed:
		return
	for i in range(photos.size() - 1, -1, -1):
		var p: Array = photos[i]
		if heli.fm.on_ground or heli.fm.pos.distance_to(p[0]) > float(PHOTO["away"]):
			photos.remove_at(i)
			photos_home.emit(p[0], p[1])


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
	_develop()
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
	return _degrees_to(place(target))


func _degrees_to(at: Vector3) -> Vector2:
	var d := heli.fm.basis.inverse() * (at - heli.fm.pos) - heli.def.cockpit_eye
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


func _drop_target() -> void:
	target = null
	lock = 0.0


func _seeker() -> Dictionary:
	return GROUND[current()] if current() in GROUND else Manpads.type_of(current())


## What the seeker sees nearest to the nose; it keeps the one it has until that one leaves its view.
func _find() -> Variant:
	var t := _seeker()
	var reach: Vector2 = t["reach"]
	var cone := float(t["cone"])
	var ground := current() in GROUND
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


## The gunsight against an aircraft close ahead: a shell fired now would pass through this place, moved back by what the
## target flies in the meantime. Lay it on the target and the shells hit. INF = nobody there.
const SIGHT_REACH := 1500.0
const SIGHT_CONE := 0.42

func lead_mark() -> Vector3:
	var h := gun_foe()
	if h == null or not heli.cannon.fitted():
		return Vector3.INF
	var fm := heli.fm
	var xf := heli.cannon.muzzle_transform()
	var p := xf.origin
	var v := -xf.basis.z * heli.cannon.velocity() + fm.vel
	var k := Ballistics.drag(heli.cannon.round_id())
	var t := 0.0
	while t < 4.0:
		v = Ballistics.step_velocity(v, k, 0.02)
		p += v * 0.02
		t += 0.02
		if p.distance_to(xf.origin) >= (h.aim_point() + h.fm.vel * t).distance_to(xf.origin):
			return p - h.fm.vel * t
	return Vector3.INF


## The aircraft the gun is meant for.
func gun_foe() -> Helicopter:
	var best: Helicopter = null
	var least := SIGHT_CONE
	for one: Variant in (prey.call() if prey.is_valid() else []):
		if not _still_there(one) or one.fm.on_ground:
			continue
		var to := place(one) - heli.fm.pos
		var off := (-heli.fm.basis.z).angle_to(to)
		if to.length() < SIGHT_REACH and off < least:
			least = off
			best = one
	return best


## Where that aircraft is from the seat (degrees right, up) and how far of the gunsight's reach (0..1), or INF.
func gun_box() -> Vector3:
	var h := gun_foe() if current() == "gun" and heli.cannon.ammo > 0 else null
	if h == null:
		return Vector3.INF
	var d := _degrees_to(place(h))
	return Vector3(d.x, d.y, clampf(heli.fm.pos.distance_to(h.fm.pos) / SIGHT_REACH, 0.0, 1.0))


## What the HUD's gun mark lies on: an aircraft's lead, or else the place on the ground.
func gun_mark() -> Vector3:
	var at := lead_mark()
	return at if at != Vector3.INF else heli.cannon.impact_point(heli.fm.vel, heli.fm.ground_height, 5.0)


## The locked target is where the missile gets to it even if it turns.
func in_zone() -> bool:
	if not locked() or not Manpads.TYPES.has(current()) or not (target is Helicopter):
		return false
	var h: Helicopter = target
	var zone := Manpads.launch_zone(current(), heli.fm.pos, heli.fm.vel, h.fm.pos, h.fm.vel)
	var d := distance()
	return d > zone.x and d < zone.y


## The places of all aircraft the jet's own radar could see, for its picture.
func echoes() -> Array[Vector3]:
	var out: Array[Vector3] = []
	if prey.is_valid():
		for one: Variant in prey.call():
			if _still_there(one) and FighterJet.radar_sees(one): out.append(place(one))
	return out


func distance() -> float:
	return place(target).distance_to(heli.fm.pos) if _still_there(target) else 0.0


func target_name() -> String:
	if not _still_there(target):
		return ""
	if target is VehicleBrain:
		return String((target as VehicleBrain).kind).to_upper().replace("_", "-")
	return (target as Helicopter).def.display_name.split(" ")[0]
