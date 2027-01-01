extends SceneTree
## The NATO and Russian lists: godot --headless --path . --script res://tests/sides_test.gd

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _check(what: String, ok: bool, detail := "") -> void:
	print("%s  %s%s" % ["ok  " if ok else "FAIL", what, "  (%s)" % detail if detail != "" else ""])
	if not ok:
		fails += 1


func _ids(pk: AircraftPicker) -> Array:
	return pk.rows().map(func(r: Dictionary) -> String: return r["id"])


func _main() -> void:
	GameSettings.ensure_loaded()
	var was := GameSettings.aircraft_id
	_check("every Russian vehicle in the list exists", Sides.RUSSIAN_VEHICLES.all(func(k: String) -> bool: return VehicleBrain.KINDS.has(k)))
	_check("tanks are sorted", Sides.of_vehicle("t80bv") == Sides.RUSSIAN and Sides.of_vehicle("m1a1") == Sides.NATO)
	GameSettings.aircraft_id = "mi35"
	var pk := AircraftPicker.new()
	root.add_child(pk)
	await process_frame
	pk.open()
	_check("it opens on the list of the aircraft you have", pk.side == Sides.RUSSIAN and "mi35" in _ids(pk))
	var russian := _ids(pk)
	pk._on_pressed("side:nato")
	var nato := _ids(pk)
	print("  NATO ", nato, "\n  RUSSIAN ", russian)
	_check("no aircraft is in both", not nato.any(func(id: String) -> bool: return id in russian))
	var all := AircraftDef.ORDER.filter(func(id: String) -> bool: return AircraftDef.by_id(id).available())
	_check("and none is missing", nato.size() + russian.size() == all.size(), "%d + %d of %d" % [nato.size(), russian.size(), all.size()])
	_check("the Hips and the Hind are Russian, the Gazelle is NATO", ["mi8", "mi17", "mi35"].all(func(id: String) -> bool: return id in russian) and "gazelle" in nato)
	pk.side = Sides.NATO
	var sorted := 0
	for k: String in ["attack", "transport", "plane"]:
		pk._on_pressed("kind:" + k)
		sorted += pk.shown().size()
		_check("%s: only that kind, and one of them is looked at" % k, pk.shown().size() > 0 and pk.shown().all(func(r: Dictionary) -> bool: return AircraftDef.by_id(r["id"]).kind() == k)
			and pk.shown().any(func(r: Dictionary) -> bool: return r["id"] == pk.looking))
	_check("every aircraft has a kind", sorted == nato.size())
	var bare := all.filter(func(id: String) -> bool: return AircraftPictures.of(id) == null)
	_check("every aircraft has its picture (else run tools/aircraft_pictures.gd)", bare.is_empty(), ", ".join(bare))
	for id: String in all:
		print("  %-12s %-10s %s" % [id, AircraftDef.by_id(id).kind(), ", ".join(AircraftDef.by_id(id).arms())])
		_check("%s: what it carries is named" % id, Array(AircraftDef.by_id(id).arms()).all(func(a: String) -> bool: return not a.contains("  ") and not a.begins_with(" ") and not a.ends_with(" ")))
	pk.free()
	GameSettings.aircraft_id = was
	print("FAILURES: %d" % fails)
	quit(1 if fails > 0 else 0)
