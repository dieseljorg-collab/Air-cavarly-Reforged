class_name PitChecklist
extends RefCounted
## Leads through a cockpit's cold start: which step is next, and whether it is done. The steps
## themselves come from the cockpit's systems (PitSystems.steps).

var s: PitSystems
var list: Array = []
var at := 0
var did := {}                             # controls used since the step began


func _init(systems: PitSystems) -> void:
	s = systems
	list = s.steps()


func over() -> bool:
	return at >= list.size()


func control() -> String:
	return "" if over() else list[at][1]


func used(id: String) -> void:
	did[id] = true


func restart() -> void:
	at = 0
	did.clear()


func finish() -> void:
	at = list.size()


## True when a step was just finished.
func update() -> bool:
	if over() or not _done(list[at]):
		return false
	at += 1
	did.clear()
	return true


func words() -> String:
	if over():
		return "READY. The rotor is at 100 % and both generators are on."
	return String(list[at][0]) + s.step_note(list[at][3])


func _done(st: Array) -> bool:
	match String(st[3]):
		"": return absf(s.sw.get(st[1], -9.0) - float(st[2])) < 0.02
		"did": return did.has(st[1])
	return s.step_done(st[3])
