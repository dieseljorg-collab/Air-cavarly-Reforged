class_name AirframeLog
extends RefCounted
## What each of the player's aircraft has been through. An aircraft shot up in one flight is only
## patched up for the next: the plates over its bullet holes stay, and so does part of the wear on
## what was hit (HeliDamageModel.wear), until the player sends it to the workshop for a proper
## repair. That takes minutes (Hangar), and meanwhile he flies something else. An aircraft lost in a
## crash is replaced by a new one. Plain data and rules, saved as JSON.

## Worn parts from this on are worth asking the player about before a flight.
const WORTH_ASKING := 0.05

static var save_path := "user://airframes.json"
static var _current: AirframeLog


class Frame:
	var wear := {}               # zone id -> share of its hit points a field repair can't give back
	var patches: Array = []      # DamageMarks.patches()
	var hits := 0                # rounds that struck it since the last proper repair
	var flights := 0             # flights since then

	func is_new() -> bool:
		return wear.is_empty() and patches.is_empty()

	func to_dict() -> Dictionary:
		return {"wear": wear, "patches": patches, "hits": hits, "flights": flights}

	static func from_dict(d: Dictionary) -> Frame:
		var f := Frame.new()
		if d.get("wear") is Dictionary:
			for z: String in d["wear"]:
				f.wear[z] = clampf(float(d["wear"][z]), 0.0, HeliDamageModel.MAX_WEAR)
		if d.get("patches") is Array:
			f.patches = (d["patches"] as Array).filter(func(p: Variant) -> bool: return _patch_ok(p))
		f.hits = maxi(0, int(d.get("hits", 0)))
		f.flights = maxi(0, int(d.get("flights", 0)))
		return f

	static func _patch_ok(p: Variant) -> bool:
		if not (p is Array) or p.size() != 6:
			return false
		for i in [2, 3, 4]:
			if not (p[i] is Array) or p[i].size() != 3:
				return false
		return true


var frames := {}                 # aircraft id -> Frame
## The workshop at the base: which aircraft are in it and for how long still.
var hangar := Hangar.new()
var _ticks := -1.0


## The one log of the game, read from the phone the first time.
static func current() -> AirframeLog:
	if _current == null:
		_current = load_or_new()
	return _current


## Tests: start from a clean one.
static func use(l: AirframeLog) -> void:
	_current = l


func frame(id: String) -> Frame:
	if not frames.has(id):
		frames[id] = Frame.new()
	return frames[id]


## A damage model of `id` as it stands after its last flight.
func model_of(id: String) -> HeliDamageModel:
	var d := HeliDamageModel.from_file(AircraftDef.by_id(id).damage_path)
	d.keep_wear = true
	d.wear = frame(id).wear.duplicate()
	d.reset()
	return d


## Whether to ask before a flight: something on it is worn enough to matter.
func worth_asking(id: String) -> bool:
	for w: float in frame(id).wear.values():
		if w >= WORTH_ASKING:
			return true
	return false


## Seconds a proper repair takes. A few holes to close take a little while too.
func repair_seconds(id: String) -> float:
	var f := frame(id)
	return 0.0 if f.is_new() else maxf(Hangar.repair_seconds(model_of(id), f.patches.size()), Hangar.MIN_TIME)


## Into the workshop: as good as new once it comes out.
func repair(id: String) -> float:
	var t := repair_seconds(id)
	hangar.park(id, t)
	frames.erase(id)
	return t


## It crashed: a new one is delivered.
func write_off(id: String) -> void:
	frames.erase(id)


## A few words on how it is, "" for one with nothing wrong.
func summary(id: String) -> String:
	if not hangar.is_ready(id):
		return "IN THE WORKSHOP " + MenuCanvas.clock(hangar.seconds_left(id))
	var f := frame(id)
	var parts := PackedStringArray()
	if not f.patches.is_empty():
		parts.append("%d PATCH%s" % [f.patches.size(), "" if f.patches.size() == 1 else "ES"])
	var worn := 0
	for w: float in f.wear.values():
		worn += int(w >= WORTH_ASKING)
	if worn > 0:
		parts.append("%d WORN PART%s" % [worn, "" if worn == 1 else "S"])
	return ", ".join(parts)


## `id`, or while that is in the workshop another helicopter of the same side that isn't
## (`not_here`: aircraft this game mode does without).
func ready_or_other(id: String, not_here: Array = []) -> String:
	if hangar.is_ready(id):
		return id
	for same_side in [true, false]:
		for o: String in [AircraftDef.DEFAULT] + Array(AircraftDef.ORDER):
			var d := AircraftDef.by_id(o)
			if d.available() and not d.plane and o not in not_here and hangar.is_ready(o) \
					and (Sides.of_aircraft(o) == Sides.of_aircraft(id) or not same_side):
				return o
	return id


## The workshop goes on working while the menus are open (in a flight FobService counts the time).
func tick() -> void:
	var now := Time.get_ticks_msec() / 1000.0
	if _ticks >= 0.0 and now - _ticks < 1.0:
		hangar.update(now - _ticks)
	_ticks = now


# --- the save file ------------------------------------------------------------------------------
func to_dict() -> Dictionary:
	var out := {"version": 1, "frames": {}, "repair_left": hangar.repair_left, "saved_at": Time.get_unix_time_from_system()}
	for id: String in frames:
		var f: Frame = frames[id]
		if not f.is_new():
			out["frames"][id] = f.to_dict()
	return out


## Tests run the game from a script: they leave the player's file alone unless they name one.
static func _saves() -> bool:
	return save_path != "user://airframes.json" or Engine.get_main_loop().get_script() == null


func save() -> bool:
	if not _saves():
		return false
	var f := FileAccess.open(save_path, FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(to_dict()))
	return true


static func load_or_new() -> AirframeLog:
	var l := AirframeLog.new()
	if not _saves() or not FileAccess.file_exists(save_path):
		return l
	var d: Variant = JSON.parse_string(FileAccess.get_file_as_string(save_path))
	if not (d is Dictionary):
		return l
	if d.get("frames") is Dictionary:
		for id: String in d["frames"]:
			if d["frames"][id] is Dictionary and AircraftDef.ORDER.has(id):
				l.frames[id] = Frame.from_dict(d["frames"][id])
	# the workshop kept working while the game was closed
	var away := maxf(0.0, Time.get_unix_time_from_system() - float(d.get("saved_at", 0.0)))
	if d.get("repair_left") is Dictionary:
		for id: String in d["repair_left"]:
			if AircraftDef.ORDER.has(id):
				l.hangar.park(id, minf(float(d["repair_left"][id]), Hangar.MAX_TIME) - away)
	return l
