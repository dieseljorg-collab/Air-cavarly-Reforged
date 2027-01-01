class_name WingmanPicker
extends RowPicker
## SETTINGS > AI WINGMEN > AIRCRAFT: which helicopter each AI wingman flies, and as what.
## First a row per wingman (callsign, aircraft, role; the ones past the AI WINGMEN count are
## shown as staying home). Tapping one lists every aircraft it could take; an aircraft that can
## both fight and carry troops (Huey, Mi-8, Hind...) is listed twice, as GUNSHIP and as LIFT.
## A lift wingman flies air assaults with its own squad (a Chinook takes 16).
## Emits pressed("close") when done.

var slot := -1                       # -1: the wingmen list; else choosing for that wingman


func _init() -> void:
	count_word = "CHOICES"


func open() -> void:
	slot = -1
	_titles()
	super()


func _titles() -> void:
	side = "" if slot < 0 else Sides.of_aircraft(Wingmen.fleet()[slot][0])     # no tabs over the three wingmen
	if slot < 0:
		title = "AI WINGMEN"
		footer = "Tap a wingman to choose its helicopter. A LIFT wingman flies air assaults with its own squad."
	else:
		title = "WINGMAN %s" % Wingmen.fleet()[slot][2]
		footer = "GUNSHIP: rocket and gun runs.  LIFT: lands its own squad short of the enemy."


func rows() -> Array:
	var out := []
	var fleet := Wingmen.fleet()
	if slot < 0:
		for i in fleet.size():
			var f: Array = fleet[i]
			var d := AircraftDef.by_id(f[0])
			var flying := i < GameSettings.wingmen
			out.append({"id": "slot%d" % i, "aircraft": f[0], "name": "%s  -  %s" % [f[2], d.display_name], "role": _role_line(d, f[1]),
				"enabled": true, "current": false, "status": "FLYING" if flying else "STAYS HOME",
				"status_color": AMBER if flying else DIM})
		return out
	var cur: Array = fleet[slot]
	for id: String in AircraftDef.ORDER:
		var d := AircraftDef.by_id(id)
		if not d.available() or Sides.of_aircraft(id) != side:
			continue
		for role: String in Wingmen.roles_for(d):
			var on: bool = cur[0] == id and cur[1] == role
			out.append({"id": "%s:%s" % [id, role], "aircraft": id, "name": "%s  -  %s" % [d.display_name, role.to_upper()],
				"role": _role_line(d, role), "enabled": true, "current": on,
				"status": "SELECTED" if on else "", "status_color": AMBER})
	return out


func _role_line(d: AircraftDef, role: String) -> String:
	if role == "lift":
		return "LIFT: air assaults with %d troops" % mini(d.seats.size(), Wingmen.LIFT_SQUAD_MAX)
	return Wingmen.ROLE_TEXT["gunship"]


## Rows say "pick:<id>": the picker handles them itself (the title screen only listens for
## "close").
func _on_pressed(id: String) -> void:
	super(id)
	if not id.begins_with("pick:"):
		return
	var what := id.substr(5)
	if slot < 0:
		slot = int(what.substr(4))
		_titles()
		scroll = 0.0
		var list := rows()
		for i in list.size():
			if list[i]["current"]:
				scroll_to_show(i * _row_h(), (i + 1) * _row_h())
		return
	var parts := what.split(":")
	GameSettings.set_wingman(slot, parts[0], parts[1])
	slot = -1
	_titles()
	scroll = 0.0


## BACK from an aircraft list goes to the wingmen; from the wingmen, out. Returns true when
## the picker should close.
func back() -> bool:
	if slot >= 0:
		slot = -1
		_titles()
		scroll = 0.0
		return false
	return true
