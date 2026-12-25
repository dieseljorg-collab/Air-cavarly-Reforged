class_name AirframeKeeper
extends Node
## Brings the player's aircraft back as the last flight left it (AirframeLog): patches on the skin,
## worn parts, and writes down what this flight adds. Looks at the aircraft; only FobService calls
## into it, when the pilot leaves an aircraft in the hangar. Not in training, co-op or with the AI
## crew that flies the player as a Marine: those get an aircraft fresh from the workshop.

const SAVE_EVERY := 15.0

var heli: Helicopter
var airframes: AirframeLog
var controls: TouchControls
## The aircraft whose log is being kept, "" while he flies one that is only lent to him (his own of
## that type is still in the workshop).
var id := ""

var _lost := false               # it crashed: the next one is new
var _was_air := false
var _hits_seen := 0
var _save_t := SAVE_EVERY


func setup(h: Helicopter, l: AirframeLog, c: TouchControls = null) -> void:
	heli = h
	airframes = l
	controls = c
	heli.aircraft_changed.connect(put_on)
	heli.was_reset.connect(func() -> void:
		if _lost:
			put_on())
	put_on()


## Everything the log says onto the aircraft now flown.
func put_on() -> void:
	_lost = false
	_was_air = false
	_hits_seen = 0
	id = heli.def.id if airframes.hangar.is_ready(heli.def.id) else ""
	if id == "":
		return
	var f := airframes.frame(id)
	var d := heli.damage
	d.keep_wear = true
	d.wear = f.wear.duplicate()
	for z: HeliDamageModel.Zone in d.zones:
		z.hp = d.patched_hp(z)
	if heli.fx and heli.fx.marks:
		heli.fx.marks.clear()
		heli.fx.marks.put_on(f.patches)
	if controls and airframes.worth_asking(id):
		controls.show_message("%s: %s" % [heli.def.display_name.to_upper(), airframes.summary(id)], 4.0)


func _physics_process(dt: float) -> void:
	step(dt)


func step(dt: float) -> void:
	if id == "" or heli == null or _lost:
		return
	if heli.fm.crashed:
		_lost = true
		airframes.write_off(id)
		airframes.save()
		return
	var f := airframes.frame(id)
	var hits := heli.damage.rounds_hit
	if hits != _hits_seen:
		f.hits += maxi(0, hits - _hits_seen)       # (back to 0 when it has been patched up)
		_hits_seen = hits
	var air := not heli.fm.on_ground
	if air and not _was_air:
		f.flights += 1
	_was_air = air
	_save_t -= dt
	if _save_t <= 0.0:
		_save_t = SAVE_EVERY
		write()


## What the aircraft would be like for the next flight if this one ended now.
func write() -> void:
	if id == "" or _lost or heli == null or heli.damage == null:
		return
	var f := airframes.frame(id)
	f.wear = heli.damage.wear.duplicate()
	if heli.fx and heli.fx.marks:
		f.patches = heli.fx.marks.patches()
	airframes.save()


## The pilot leaves it in the hangar for a proper repair: seconds that takes.
func leave() -> float:
	if id == "":
		return 0.0
	var f := airframes.frame(id)
	f.wear = heli.damage.wear.duplicate()
	f.patches = heli.fx.marks.patches() if heli.fx and heli.fx.marks else []
	# what the ground crew has not got round to yet comes on top
	var t := Hangar.repair_seconds(heli.damage, f.patches.size())
	airframes.repair(id)
	airframes.hangar.park(id, t)
	id = ""
	airframes.save()
	return t


func _exit_tree() -> void:
	write()


func _notification(what: int) -> void:
	if what == NOTIFICATION_APPLICATION_PAUSED or what == NOTIFICATION_WM_CLOSE_REQUEST:
		write()                      # the phone may end the game without a word
