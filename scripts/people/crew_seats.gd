class_name CrewSeats
extends Node3D
## The real seats and the men in them, in the player's jet: they take the place of the plain figures in its model, which
## the computer's jets keep. Seen from outside only (AircraftDef.cockpit_hide); Ejection takes them out of here.

var seats: Array[EjectionSeat] = []
var men: Array[Airman] = []


## The model's simple figures and seats go first, before anything looks for them.
static func clear_plain(model: Node3D, def: AircraftDef) -> void:
	for n: String in def.ejection.get("plain", []):
		var old := model.find_child(n, true, false)
		if old:
			old.get_parent().remove_child(old)
			old.free()


## For an aircraft with AircraftDef.ejection; null for all the others.
static func fit(model: Node3D, def: AircraftDef) -> CrewSeats:
	if def.ejection.is_empty() or model == null:
		return null
	var c := CrewSeats.new()
	c.name = "CrewSeats"
	c.fill(def)
	model.add_child(c)
	return c


## A seat and a man in each place, also when the old ones have been shot out.
func fill(def: AircraftDef) -> void:
	for n in get_children():
		n.free()
	seats.clear()
	men.clear()
	for k in places(def).size():
		var s := EjectionSeat.new(def.ejection["seat"])
		s.transform = places(def)[k]
		add_child(s)
		seats.append(s)
		var man := Airman.new(def.ejection["tone"])
		s.add_child(man)
		man.play(String(def.ejection["sits"]) if k == 0 else "Seat_Nav", 0.0)
		man.at(3.7 * k)                            # they do not look about in step
		men.append(man)


## Where each seat stands in the aircraft's frame, the pilot's first.
static func places(def: AircraftDef) -> Array:
	var tilt := Basis(Vector3.RIGHT, deg_to_rad(float(def.ejection["tilt"])))
	var out := []
	for off: Vector3 in [Vector3.ZERO] + (def.ejection["others"] as Array):
		out.append(Transform3D(tilt, def.cockpit_eye + (def.ejection["seat_at"] as Vector3) + off))
	return out


## "pilot" 0, "copilot" 1 (who sits behind or beside him).
func man(seat: String) -> Airman:
	var k := 0 if seat == "pilot" else 1
	return men[k] if k < men.size() else null


func _process(dt: float) -> void:
	if is_visible_in_tree():
		for m in men:
			if m.get_parent() is EjectionSeat and m.visible:
				m.step(dt)
