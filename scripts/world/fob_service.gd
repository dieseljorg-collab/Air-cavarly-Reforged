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
##
## The hangar: landed here, MENU > SWAP AIRCRAFT lets the pilot leave this aircraft with the
## crew and take another (a transport for an insertion, rockets for an attack). The one left
## behind is repaired in the hangar for as long as its damage takes (Hangar.repair_seconds: a
## heavy fuel leak about 2 minutes) and can't be taken out again until it is done.
##
## The repair here is a field repair: on the player's own aircraft (AirframeKeeper) the holes get
## patches and worn parts stay worn. The one left in the hangar is repaired properly.
##
## More troops: landed here, MENU > CREW > REQUEST TROOPS sends a fresh fire team of four from
## the barracks to empty seats, as often as there are seats (a Chinook takes 28).

## How close to the middle of the base you must land (covers the main pad and the two beside it).
const RADIUS := 100.0
## An aeroplane may stop this far out, or anywhere on the runway and its taxiway.
const PLANE_RADIUS := 340.0
## Seconds on the ground, still, before the crew comes out.
const SETTLE := 2.0
## A zone shot to nothing is whole again after this long; light damage takes a few seconds.
const REPAIR_TIME := 25.0
## Empty tanks to full.
const REFUEL_TIME := 20.0
## Ammunition boxes and rockets loaded after this long.
const REARM_TIME := 6.0

## The ground crew finished rearming (night: the illumination flares are reloaded too).
signal rearmed

var heli: Helicopter
var battle: Battlefield
var controls: TouchControls
var center := Vector3.ZERO
## The aircraft parked here and how long each still needs in the hangar.
var hangar := Hangar.new()
## Takes the pilot into another aircraft: (aircraft id) -> void. Unset (co-op): no swapping.
var swap_to: Callable
## Keeps the log of the player's aircraft (unset: every repair makes it as good as new).
var keeper: AirframeKeeper
## Aircraft this game mode does without.
var not_here: Array = []
## How many REQUEST TROOPS sends.
var team_size := 4
var _panel: HangarPanel
var _layer: CanvasLayer

var active := false
var _landed_t := 0.0
var _work_t := 0.0
var _repaired := false
var _rearmed := false
var _needed_repair := false
var _needed_rearm := false


func setup(h: Helicopter, b: Battlefield, c: TouchControls, layer: CanvasLayer = null) -> void:
	heli = h
	battle = b
	controls = c
	_layer = layer
	center = Vector3(MapLayout.FOB.x, 0.0, MapLayout.FOB.y)
	if controls:
		controls.action.connect(func(id: String) -> void:
			if id == "hangar":
				open_hangar()
			elif id == "troops":
				request_troops())


## Whether the pilot can change aircraft now: landed and still at the base, nothing burning.
func can_swap() -> bool:
	return swap_to.is_valid() and heli.is_landed() and in_area() and not heli.fm.crashed \
		and not heli.damage.any_fire()


## Whether the pilot can ask for more troops now: landed at the base in an aircraft with seats.
func can_request_troops() -> bool:
	return battle != null and heli.def != null and not heli.def.seats.is_empty() and heli.is_landed() \
		and in_area() and not heli.fm.crashed


## MENU > REQUEST TROOPS: a fire team walks out of the barracks to the empty seats. Returns how
## many were sent (-1: asked the co-op host).
func request_troops() -> int:
	if not can_request_troops():
		_say("LAND AT THE BASE TO PICK UP TROOPS", 2.0)
		return 0
	var n := battle.request_troops(maxi(team_size, Airlift.STICK) if heli.def.para_doors else team_size)      # a stick for the Hercules
	if n >= 0:
		_say(troops_message(n, battle.free_seats(), heli.def.seats.size()), 3.0)
	return n


## What the pilot is told after asking for `sent` troops, with `free` of `seats` seats left.
static func troops_message(sent: int, free: int, seats: int) -> String:
	if sent <= 0:
		return "FOB: NO EMPTY SEATS" if free <= 0 else "FOB: NO TROOPS SENT"
	return "FOB: %d TROOP%s ON THE WAY, %d OF %d SEATS FILLED" % [sent, "" if sent == 1 else "S", seats - free, seats]


## The aircraft the pilot could take: [{id, name, role, ready, seconds, current}].
func choices() -> Array:
	var out := []
	for id: String in AircraftDef.ORDER:
		var d := AircraftDef.by_id(id)
		if id in not_here or not d.available() :
			continue
		out.append({"id": id, "name": d.display_name, "role": d.role_text(), "ready": hangar.is_ready(id),
			"seconds": hangar.seconds_left(id), "worn": keeper != null and keeper.airframes.worth_asking(id), "current": heli.def and heli.def.id == id})
	return out


func open_hangar() -> void:
	if not can_swap():
		_say("LAND AT THE BASE TO CHANGE AIRCRAFT", 2.0)
		return
	if _panel or _layer == null:
		return
	_panel = HangarPanel.new()
	_panel.fob = self
	_layer.add_child(_panel)
	_panel.open()
	_panel.pressed.connect(func(id: String) -> void:
		if id == "close":
			close_hangar()
		elif id.begins_with("pick:"):
			var why := swap(id.substr(5))
			if why != "":
				_say(why, 2.0)
			else:
				close_hangar())
	if controls:
		controls.menu_open = false
	get_tree().paused = true


func close_hangar() -> void:
	if _panel:
		_panel.queue_free()
		_panel = null
	get_tree().paused = false


## Leave this aircraft with the crew and take `id`. Returns why not, or "" when done.
func swap(id: String) -> String:
	if not can_swap():
		return "LAND AT THE BASE TO CHANGE AIRCRAFT"
	if heli.def and heli.def.id == id:
		return "ALREADY IN IT"
	if not hangar.is_ready(id):
		return "%s STILL IN REPAIR: %s" % [AircraftDef.display_name_of(id), MenuCanvas.clock(hangar.seconds_left(id))]
	var old_id := heli.def.id
	var work := keeper.leave() if keeper else Hangar.repair_seconds(heli.damage)
	if keeper == null:
		hangar.park(old_id, work)
	swap_to.call(id)
	# start over: the crew looks the new aircraft over and sends the squad aboard
	active = false
	_landed_t = SETTLE
	if work > 0.0:
		_say("%s TO THE HANGAR: %s REPAIR. NOW IN THE %s" % [AircraftDef.display_name_of(old_id), MenuCanvas.clock(work), heli.def.display_name], 4.0)
	else:
		_say("NOW IN THE %s" % heli.def.display_name, 3.0)
	return ""


## Fuel (kg) it takes to fly back here from where the aircraft is, at cruise, with a reserve.
func bingo_kg() -> float:
	var d := heli.damage
	var p := heli.global_position
	var dist := maxf(0.0, Vector2(p.x - center.x, p.z - center.z).length() - RADIUS)
	var top_kt: float = float(heli.def.flight.get("top_speed_kt", 140.0)) if heli.def else 140.0
	var cruise := top_kt * FuelPlan.CRUISE_OF_TOP / HeliFlightModel.KT
	return FuelPlan.bingo_kg(dist, cruise, d.fuel_burn * FuelPlan.scale, d.fuel_capacity)


func in_area() -> bool:
	var p := heli.global_position
	if heli.def and heli.def.plane and GermanyLayout.on_runway(Vector2(p.x, p.z)):
		return true
	return Vector2(p.x - center.x, p.z - center.z).length() <= (PLANE_RADIUS if heli.def and heli.def.plane else RADIUS)


func _physics_process(dt: float) -> void:
	if heli == null:
		return
	step(dt)


## One step of the crew's work (public so tests can drive it).
func step(dt: float) -> void:
	hangar.update(dt)
	heli.damage.bingo = bingo_kg()
	if controls:
		if can_swap():
			controls.hidden_buttons.erase("hangar")
		else:
			controls.hidden_buttons["hangar"] = true
		if can_request_troops():
			controls.hidden_buttons.erase("troops")
			var seats := heli.def.seats.size()
			controls.labels["troops"] = "REQUEST TROOPS" if battle.mirror \
				else "REQUEST TROOPS %d/%d" % [seats - battle.free_seats(), seats]
		else:
			controls.hidden_buttons["troops"] = true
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
		heli.bombs.rearm()
		if heli.drag_chute.state == DragChute.GONE: heli.drag_chute.repack()
		heli.weapons.rearm()
		if heli.flares:
			heli.flares.rearm()
		heli.radar.chaff_left = heli.radar.chaff_capacity
		var bottles := heli.damage.refill_extinguishers()
		rearmed.emit()
		if _needed_rearm:
			_say("FOB: REARMED" + (", FIRE BOTTLES REPLACED" if bottles else ""), 1.5)
	if not _repaired:
		_repaired = heli.damage.repair_step(dt, 1.0 / REPAIR_TIME, 1.0 / REFUEL_TIME)
		if _repaired:
			heli.mended()
			if _needed_repair:
				_say("FOB: %s AND REFUELLED" % ("PATCHED UP" if heli.damage.keep_wear and not heli.damage.wear.is_empty() else "REPAIRED"), 2.0)
	if _repaired and _rearmed:
		_set_line("FOB  ready to go")
	else:
		_set_line("FOB  repair %d%%  fuel %d%%" % [
			int(heli.damage.integrity() * 100.0),
			int(100.0 * heli.damage.fuel / maxf(1.0, heli.damage.fuel_capacity))])


func _begin() -> void:
	active = true
	_work_t = 0.0
	var d := heli.damage
	_needed_repair = d.needs_repair() or absf(d.fuel - d.fuel_capacity * d.fuel_load) > d.fuel_capacity * 0.02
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
	if heli.drag_chute.state == DragChute.GONE:
		return true
	if heli.bombs.left < heli.bombs.capacity() or heli.weapons.missiles.size() < heli.def.air_missiles.size():
		return true
	if heli.flares and heli.flares.left < heli.flares.capacity:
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
