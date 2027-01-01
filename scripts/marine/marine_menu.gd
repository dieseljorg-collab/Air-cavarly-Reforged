class_name MarineMenu
extends RowPicker
## MARINE on the main menu: pick the Marine's class (one row each, drag to scroll), the
## transport that carries the squad and how it puts them in (LAND or FAST-ROPE), then START.
## Emits pressed("pick:<class>"), "transport", "insert", "start" and "close"; the title screen
## acts on them (MarineDirector's static settings).


func _init() -> void:
	title = "MARINE: CHOOSE YOUR CLASS"
	count_word = "CLASSES"
	side = ""          # no NATO and RUSSIAN tabs over them


func rows() -> Array:
	var out := []
	for id: String in MarineClass.ORDER:
		var c := MarineClass.get_class_def(id)
		var cur := id == MarineDirector.class_id
		out.append({"id": id, "name": "%s   -   %s" % [c["name"], c["weapon"]], "role": c["text"], "enabled": true,
			"current": cur, "status": "SELECTED" if cur else "", "status_color": AMBER})
	return out


func open() -> void:
	super()
	footer = ""


func _footer_h() -> float:
	return clampf(size.y * 0.13, 70.0, 96.0)


func _layout() -> void:
	super()
	# BACK is placed by the picker; START, TRANSPORT and INSERT go beside it
	var p := _panel_rect()
	var bh := _footer_h() - 22.0
	var y := p.end.y - 11.0 - bh
	var x := p.position.x + 18.0
	var tw := clampf(p.size.x * 0.3, 200.0, 290.0)
	buttons.append(["transport", "RIDE: " + AircraftDef.display_name_of(MarineDirector.transport_id), Rect2(x, y, tw, bh), false])
	x += tw + 10.0
	var iw := clampf(p.size.x * 0.22, 160.0, 220.0)
	buttons.append(["insert", {"land": "INSERT: LAND", "rope": "INSERT: FAST-ROPE", "para": "INSERT: PARACHUTE"}[MarineDirector.insert_mode], Rect2(x, y, iw, bh), false])
	x += iw + 10.0
	buttons.append(["start", "START", Rect2(x, y, p.end.x - 18.0 - 180.0 - 10.0 - x, bh), true])


static func next_transport(id: String) -> String:
	var list: Array = []
	for t: String in MarineDirector.TRANSPORTS:
		if AircraftDef.by_id(t).available():
			list.append(t)
	if list.is_empty():
		return AircraftDef.DEFAULT
	return list[(list.find(id) + 1) % list.size()]
