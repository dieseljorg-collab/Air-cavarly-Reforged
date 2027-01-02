extends SceneTree
## Nobody left in the seats after bailing out, in every aircraft the player can fly:
##   godot --headless --path . --script res://tests/bail_out_seats_test.gd [-- id id ...]
## The people counted are the ones drawn, set_crew_out hides every part of them, set_crew_back shows
## them again.

const CREW := {"uh60": 4, "uh1b": 4, "uh1y": 4, "ch47": 4, "ch53": 2, "c130": 2, "a10": 1, "f16": 1, "f15": 1, "tornado": 2,
	"rf4": 2, "ah64": 2, "ah1z": 2, "bo105": 2, "mi8": 4, "mi17": 4, "gazelle": 2, "gazelle_dg": 4, "mi35": 2, "mig29": 1,
	"su24": 2, "su17": 1, "f104": 1, "mig21": 1, "mig23": 1, "ah6": 2, "mh6": 2}

var fails := 0


func _initialize() -> void:
	_main.call_deferred()


func _shown(h: Helicopter) -> Array:
	var out := []
	for m: MeshInstance3D in h.model.find_children("*", "MeshInstance3D", true, false):
		var n := String(m.name)
		if not m.is_visible_in_tree() or m.mesh == null:
			continue
		if RegEx.create_from_string("_Pilot(_[LR])?($|_Arm|_Leg)|_Gunner($|_Arm|_Leg)|^DoorGunner_[LR]$|^Airman(East)?$").search(n):
			out.append(n)
	return out


func _main() -> void:
	var ids := OS.get_cmdline_user_args()
	for id: String in (Array(ids) if not ids.is_empty() else AircraftDef.ORDER):
		var d := AircraftDef.by_id(id)
		if not d.available():
			continue
		var h := Helicopter.new()
		h.def = d
		root.add_child(h)
		await process_frame
		var who := h.people()
		var before := _shown(h)
		h.set_crew_out(who)
		var left := _shown(h)
		var ok := who.size() == int(CREW.get(id, 0)) and not before.is_empty() and left.is_empty() and h.people().is_empty()
		h.set_crew_back()
		var back := _shown(h)
		ok = ok and back == before and h.people() == who
		print("%s  %s: %d people %s, %d parts drawn, %s left after" % ["PASS" if ok else "FAIL", id, who.size(), who, before.size(), left])
		if not ok:
			fails += 1
		h.free()
	print("\n%s: %d failed" % ["OK" if fails == 0 else "FAILED", fails])
	quit(1 if fails > 0 else 0)
