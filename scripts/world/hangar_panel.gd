class_name HangarPanel
extends AircraftPicker
## SWAP AIRCRAFT at the base: one row per aircraft with what it is for and whether it is ready
## or still in the hangar being repaired, in a list you drag up and down. Tap a ready one to take
## it. The game is paused while this is open (FobService opens and closes it).

var fob: FobService


func _ready() -> void:
	super()
	title = "HANGAR: CHANGE AIRCRAFT"
	footer = "The aircraft you leave is repaired properly in the hangar, for as long as its damage and wear take."


func current_aircraft() -> String:
	return fob.heli.def.id


func rows() -> Array:
	if fob == null:
		return []
	var out := []
	for c: Dictionary in fob.choices():
		if Sides.of_aircraft(c["id"]) != side:
			continue
		var status := "READY"
		var col := GOOD
		if c["current"]:
			status = "FLYING NOW"
			col = AMBER
		elif not c["ready"]:
			status = "IN REPAIR  " + MenuCanvas.clock(float(c["seconds"]))
			col = BAD
		elif c["worn"]:
			status = "WORN"
			col = AMBER
		out.append({"id": c["id"], "name": c["name"], "role": c["role"], "enabled": c["ready"],
			"current": c["current"], "status": status, "status_color": col})
	return out
