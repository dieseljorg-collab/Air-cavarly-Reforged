class_name DoorGuns
extends RefCounted
## The door-gun stations on one helicopter: which one the player is on, the trigger, and the
## first-person view. Each station is a DoorGunner module (scripts/gunners/door_gunner.gd).
##
## DoorGuns.new(model) puts the ready-made gunner modules on the model's mount points
## (DoorGunner.install), then uses every DoorGunner under the model. If the module scenes are
## missing it falls back to turning the model's own DoorGun_* / DoorGunner_Rig_* parts into
## modules.

const SIDES := ["L", "R"]
# kept here too for older callers
const ROUNDS_PER_GUN := DoorGunner.ROUNDS_PER_GUN
const AIM_SENSITIVITY := DoorGunner.AIM_SENSITIVITY
const GRIP_L := DoorGunner.GRIP_L
const GRIP_R := DoorGunner.GRIP_R

var guns := {}                      # "L"/"R" -> DoorGunner
## Which gun the player is on: "" (flying), "L" or "R".
var station := ""
var trigger := false
var bullets: Bullets
## HUD names per station ("L" -> "NOSE" on the Mi-24A, whose one gun uses the left station).
var labels := {"L": "LEFT", "R": "RIGHT"}
## The gun the gunner sight lays and fires (the Mi-24A's nose gun), "" = none; it fires while
## sight_trigger is held, whatever station the player is on.
var sight_side := ""
var sight_trigger := false
## The AI crew on the guns the player is not on (CrewGunners), or null for none.
var crew: CrewGunners
## The helicopter turns this off when the crew can't fight (crashed).
var crew_allowed := true
## The aircraft's attitude, for the crew (manoeuvring spoils their aim). Set by the helicopter.
var heli_basis := Basis.IDENTITY
## The player's gunner sight is up and laying sight_side: the crew keep off that gun.
var sight_busy := false
## Guns somebody else works: side -> [yaw, pitch, firing]. In co-op that is another player in this
## aircraft, or, in a gunner's own game, everybody but him. They only aim and flash here; their
## rounds come over the network. `taken` names the player on each (side, or "S" for the sight).
var feeds := {}
var taken := {}
## What the guns in `feeds` are seen to fire (tracers without effect), or null.
var copies: Bullets
## Rounds fired from here so far, per side (CoopCrew tells the pilot's game).
var spent := {"L": 0, "R": 0}


func _init(model: Node3D, def: AircraftDef = null) -> void:
	var kind := def.door_gun if def else "m134"
	if kind == "none":
		return      # no door guns (the troop-carrying Gazelle hides its door-gun fit)
	if kind == "m134":
		DoorGunner.install(model)
	for n in model.find_children("*", "DoorGunner", true, false):
		var g := n as DoorGunner
		g.setup()
		if g.is_ready():
			guns[g.side] = g
	for s in SIDES:
		if not guns.has(s):
			var g := DoorGunner.extract(model, s)
			if g and g.is_ready():
				guns[s] = g
	if kind != "m134":
		for g: DoorGunner in guns.values():
			g.configure(kind, def.gun)
	if def and def.gun.has("labels"):
		labels.merge(def.gun["labels"], true)


func available() -> bool:
	return not guns.is_empty()


func current() -> DoorGunner:
	return guns.get(station)


## Cycle flying -> left gun -> right gun -> flying. Returns the new station.
func next_station() -> String:
	var order := [""]
	for s in SIDES:
		if _free(s):
			order.append(s)
	set_station(order[(order.find(station) + 1) % order.size()])
	return station


## Whether the player can go to this gun now.
func _free(s: String) -> bool:
	return guns.has(s) and not taken.has(s) and not (guns[s] as DoorGunner).stowed and (guns[s] as DoorGunner).manned()


func set_station(s: String) -> void:
	station = s if _free(s) else ""
	if station == "":
		trigger = false
	for side in guns:
		(guns[side] as DoorGunner).set_first_person(side == station)


## Swipe on screen moves the gun of the current station.
func aim(delta_px: Vector2) -> void:
	var g := current()
	if g:
		g.aim(delta_px)


## Whether the AI crew is on this gun right now.
func crew_on(side: String) -> bool:
	return crew != null and crew_allowed and side != station and crew.manning(side)


func rearm() -> void:
	for g: DoorGunner in guns.values():
		g.rearm()


## The gunner's eye at the current station, looking along the barrels.
func eye_transform() -> Transform3D:
	var g := current()
	return g.eye_transform() if g else Transform3D.IDENTITY


func update(dt: float, heli_vel: Vector3) -> void:
	var ai := {}
	if crew and crew_allowed:
		var skip := [station] + feeds.keys()
		if sight_busy or sight_trigger:
			skip.append(sight_side)
		ai = crew.update(dt, guns, skip, heli_basis, heli_vel)
	for side in guns:
		var g: DoorGunner = guns[side]
		if side == station and (not g.manned() or taken.has(side)):
			set_station("")              # the man whose eyes you look through was killed
		if g.first_person != (side == station):
			g.set_first_person(side == station)
		var mine: bool = side == station or ((sight_busy or sight_trigger) and side == sight_side)
		if feeds.has(side) and not mine:
			_follow(g, feeds[side], dt, heli_vel)
			continue
		var t: bool = (trigger and side == station) or (sight_trigger and side == sight_side) \
				or bool(ai.get(side, false))
		var before := g.ammo
		g.update(dt, t, heli_vel, bullets)
		spent[side] = int(spent.get(side, 0)) + before - g.ammo


## A gun in somebody else's hands: it swings to where he points it. His game counts the rounds.
func _follow(g: DoorGunner, feed: Array, dt: float, heli_vel: Vector3) -> void:
	var k := 1.0 - exp(-dt * 18.0)
	g.yaw = lerpf(g.yaw, feed[0], k)
	g.pitch = lerpf(g.pitch, feed[1], k)
	var left := g.ammo
	g.ammo = g.rounds_per_gun
	g.update(dt, feed[2], heli_vel, copies)
	g.ammo = left


## Swing a gun in along the cabin wall (its door is shut) or back out. Leaves the station.
func set_stowed(s: String, on: bool) -> void:
	if not guns.has(s):
		return
	var g: DoorGunner = guns[s]
	if g.stowed == on:
		return
	g.stowed = on
	if on and station == s:
		set_station("")
