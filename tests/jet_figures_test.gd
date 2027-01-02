extends SceneTree
## The jets' performance against the figures of the real ones and of DCS. First as the flight model works it out, then
## flown: godot --headless --fixed-fps 60 --path . --script res://tests/jet_figures_test.gd [-- id ...]

const Probe := preload("res://tools/plane_probe.gd")
const DT := 1.0 / 60.0

## The g held in a level turn, full power and no weapons: [aircraft, kg, Mach, height m, g, how near it has to be, from].
const HELD := [
	["f15", 16780.0, 0.4, 0.0, 4.1, 0.35, "DCS F-15C manual, figure 82"],
	["f15", 16780.0, 0.5, 0.0, 5.4, 0.35, "the same"],
	["f15", 16780.0, 0.6, 0.0, 6.9, 0.4, "the same"],
	["f15", 16780.0, 0.7, 0.0, 8.5, 0.5, "the same"],
	["f15", 16780.0, 0.8, 3048.0, 7.5, 0.6, "the same"],
	["f15", 16780.0, 0.92, 3048.0, 8.5, 0.7, "the same"],
	["f15", 16780.0, 1.1, 3048.0, 6.8, 0.7, "the same"],
	["f15", 16780.0, 0.92, 6096.0, 6.1, 0.6, "the same"],
	["f15", 16780.0, 0.95, 9144.0, 4.2, 0.6, "the same"],
	["f16", 9979.0, 0.69, 0.0, 8.85, 0.35, "flown in DCS, clean, 840 km/h (ED forum, topic 280462)"],
	["f16", 11793.0, 0.81, 0.0, 9.0, 0.5, "HAF manual, drag index 50 (the same topic)"],
	["mig29", 13000.0, 0.58, 750.0, 6.4, 0.5, "flown in DCS at 700 km/h (ED forum, topic 381939)"],
	["mig29", 13000.0, 0.65, 0.0, 8.0, 0.6, "round in 18 s at 800 km/h (ED forum, topic 384903)"],
	["rf4", 19400.0, 0.5, 0.0, 4.2, 0.4, "F-4E manual, as read in the ED forum, topic 292414"],
	["rf4", 19400.0, 0.77, 0.0, 6.9, 0.5, "the same"],
	["mig21", 7500.0, 0.8, 1000.0, 6.3, 0.5, "the bis holds 6.6 (ED forum, topic 135126), the SM has a tenth less thrust"],
	["mig23", 13500.0, 0.8, 1000.0, 6.3, 0.6, "13.4 deg/s, wings at 45 degrees (ED forum, topic 36144)"],
	["f104", 8600.0, 0.6, 0.0, 5.0, 0.5, "F-104C, TAC report (ED forum, topic 332799)"],
]
## The hardest turn, flaps up: [aircraft, kg, deg/s, +-, kt, +-, from].
const HARDEST := [
	["f15", 16780.0, 24.0, 2.0, 400.0, 40.0, "corner 350 to 425 kt, 23 deg/s (ED forum, topic 121614)"],
	["mig29", 14445.0, 26.0, 1.8, 370.0, 30.0, "9 g at Mach 0.55 to 0.6 (ED forum, topic 381939)"],
	["rf4", 17000.0, 19.0, 2.5, 420.0, 40.0, "corner at 420 kt (Rasimus, Bush)"],
	["f104", 8600.0, 15.0, 2.0, 420.0, 80.0, "15 deg/s (Andy Bush)"],
	["mig21", 7500.0, 21.0, 3.0, 430.0, 50.0, "corner at 430 kt (ED forum, topic 115912)"],
]
var fails := 0


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok: fails += 1


func _init() -> void:
	var ids := OS.get_cmdline_user_args()
	for c: Array in HELD:
		if not ids.is_empty() and c[0] not in ids: continue
		var g: float = Probe.held(Probe.jet(c[0], c[1]), c[2], c[3])
		_check("%s holds %.1f g at Mach %.2f, %d m (%.1f: %s)" % [c[0], g, c[2], c[3], c[4], c[6]], absf(g - float(c[4])) <= float(c[5]))
	for c: Array in HARDEST:
		if not ids.is_empty() and c[0] not in ids: continue
		var t: Array = Probe.hardest(Probe.jet(c[0], c[1]))
		_check("%s turns %.1f deg/s at the most, at %d kt with %.1f g (%d at %d: %s)" % [c[0], t[0], t[1], t[2], c[2], c[4], c[6]],
			absf(t[0] - float(c[2])) <= float(c[3]) and absf(t[1] - float(c[4])) <= float(c[5]))
	quit(1 if fails > 0 else 0)
