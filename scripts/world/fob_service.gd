class_name FobService
extends Node
## The ground crew at the forward operating base. Land anywhere on the FOB's pads and sit still
## for a moment (rotors may keep turning: a hot turnaround) and they:
##   - repair the aircraft zone by zone (fires out and leaks patched at once), refuel it,
##   - reload the door guns and the rocket pods and replace used engine fire bottles,
##   - send replacements from the barracks for squad members killed in action, and call back
##     any of the squad standing around the base.
## Lifting off stops the work; whatever was done stays done. Works the same for every aircraft:
## it only talks to Helicopter (damage model, guns, rockets) and Battlefield.

## How close to the middle of the base you must land (covers the main pad and the two beside it).
const RADIUS := 100.0
## Seconds on the ground, still, before the crew comes out.
const SETTLE := 2.0
## A zone shot to nothing is whole again after this long; light damage takes a few seconds.
const REPAIR_TIME := 25.0
## Empty tanks to full.
const REFUEL_TIME := 20.0
## Ammunition boxes and rockets loaded after this long.
const REARM_TIME := 6.0

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var center := Vector3.ZERO

var active := false
var _landed_t := 0.0
var _work_t := 0.0
var _repaired := false
var _rearmed := false
var _needed_repair := false
var _needed_rearm := false


func setup(h: Helicopter, b: Battlefield, c: TouchControls) -> void:
	heli = h
	battle = b
	controls = c
	center = Vector3(MapLayout.FOB.x, 0.0, MapLayout.FOB.y)


func in_area() -> bool:
	var p := heli.global_position
	return Vector2(p.x - center.x, p.z - center.z).length() <= RADIUS


func _physics_process(dt: float) -> void:
	if heli == null:
		return
	step(dt)


## One step of the crew's work (public so tests can drive it).
func step(dt: float) -> void:
	if not heli.is_landed() or not in_area():
		if active:
			active = false
			if not (_repaired and _rearmed):
				_say("FOB: GROUND CREW CLEAR, SERVICE STOPPED", 2.0)
		_landed_t = 0.0
		_set_line("")
		return
	_landed_t += dt
	if _landed_t < SETTLE:
		return
	if not active:
		_begin()
	_work_t += dt
	if not _rearmed and _work_t >= REARM_TIME:
		_rearmed = true
		heli.guns.rearm()
		heli.rockets.rearm()
		heli.cannon.rearm()
		heli.missiles.rearm()
		var bottles := heli.damage.refill_extinguishers()
		if _needed_rearm:
			_say("FOB: REARMED" + (", FIRE BOTTLES REPLACED" if bottles else ""), 1.5)
	if not _repaired:
		_repaired = heli.damage.repair_step(dt, 1.0 / REPAIR_TIME, 1.0 / REFUEL_TIME)
		if _repaired:
			heli.restore_blades()
			if _needed_repair:
				_say("FOB: REPAIRED AND REFUELLED", 2.0)
	if _repaired and _rearmed:
		_set_line("FOB  ready to go")
	else:
		_set_line("FOB  repair %d%%  fuel %d%%" % [
			int(heli.damage.integrity() * 100.0),
			int(100.0 * heli.damage.fuel / maxf(1.0, heli.damage.fuel_capacity))])


func _begin() -> void:
	active = true
	_work_t = 0.0
	_needed_repair = heli.damage.integrity() < 0.999 or heli.damage.fuel < heli.damage.fuel_capacity * 0.98
	_needed_rearm = _ammo_low()
	_repaired = false
	_rearmed = false
	var parts := PackedStringArray()
	if _needed_repair:
		parts.append("REPAIR AND FUEL")
	if _needed_rearm:
		parts.append("REARM")
	var sent := [0, 0]
	if battle:
		sent = battle.replenish_squad(center, RADIUS + 60.0)
	if sent[0] > 0:
		parts.append("%d REPLACEMENT%s" % [sent[0], "" if sent[0] == 1 else "S"])
	if sent[1] > 0:
		parts.append("%d BOARDING" % sent[1])
	if not parts.is_empty():
		_say("FOB: " + ", ".join(parts), 3.0)


func _ammo_low() -> bool:
	for g: DoorGunner in heli.guns.guns.values():
		if g.ammo < g.rounds_per_gun:
			return true
	if heli.damage.bottles_left < heli.damage.bottle_names.size():
		return true
	if heli.rockets.has_rockets() and heli.rockets.left < heli.def.rockets_per_pod * heli.def.rocket_muzzles.size():
		return true
	if heli.cannon and heli.cannon.ammo < heli.cannon.rounds:
		return true
	if heli.missiles and heli.missiles.left < heli.def.missile_muzzles.size():
		return true
	return false


func _set_line(t: String) -> void:
	if battle:
		battle.status_extra = t


func _say(t: String, seconds: float) -> void:
	if controls:
		controls.show_message(t, seconds)
	else:
		print("[fob] ", t)
