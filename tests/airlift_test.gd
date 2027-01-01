extends SceneTree
## The AI Hercules on the Germany map: godot --headless --path . --script res://tests/airlift_test.gd [-- chute|heavy|roll|pass]
## Called with cargo it flies in, drops on the zone, lands or skims the highway strip, and goes home.

const DT := 1.0 / 30.0
const RUNS := {
	"chute": ["HUNFELD", 0], "heavy": ["WASSERKUPPE", 3], "roll": ["AUTOBAHN STRIP", 1], "pass": ["AUTOBAHN STRIP", 4]}
var fails := 0
var world: Node3D
var heli: Helicopter
var air: Airlift
var controls: TouchControls


func _initialize() -> void:
	GameSettings.ensure_loaded()
	GameSettings.with_enemies = false          # neither is saved
	GameSettings.aircraft_id = "uh60"
	MissionDirector.selected = ""
	world = load("res://scenes/main.tscn").instantiate()
	root.add_child(world)
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _run() -> void:
	for i in 3:
		await process_frame
	paused = true
	heli = world.get_node("BlackHawk")
	air = world.get_node("Airlift")
	controls = heli.controls
	_menu()
	var only := OS.get_cmdline_user_args()
	for id: String in RUNS:
		if only.is_empty() or id in only:
			_flight(id, RUNS[id][0], RUNS[id][1])
	print("FAILURES: ", fails)
	quit(1 if fails > 0 else 0)


func _menu() -> void:
	_check("a helicopter pilot can call one", not controls.hidden_buttons.has("airlift") and not controls.hidden_buttons.has("dropzone") and controls.hidden_buttons.has("cargo"))
	controls.action.emit("airlift")
	_check("not without a drop zone", air.chosen == -1)
	controls.action.emit("dropzone")
	controls.action.emit("airlift")
	controls.action.emit("airlift")
	_check("the second kind of cargo is chosen: " + controls.labels["airlift"], air.chosen == 1)
	for i in CargoOps.MANIFESTS.size():             # the paratroopers come after the cargo
		controls.action.emit("airlift")
	air.step(3.0)
	_check("after the last one: nothing, and no aircraft comes", air.chosen == -1 and air.flights.is_empty() and air.ready_planes() == Airlift.PLANES)


func _zone(name: String) -> Dictionary:
	for z: Dictionary in MapLayout.LANDING_ZONES:
		if z["name"] == name:
			return z
	return {}


func _flight(id: String, zone: String, m: int) -> void:
	print("== ", id)
	var got: Array = []
	var f := air.send(m, _zone(zone))
	f.ops.delivered.connect(func(v: VehicleBrain, at: Vector3, intact: bool) -> void: got.append([v, at, intact]))
	var fm := f.heli.wings()
	fm.turbulence = 0.6
	fm.wind = Vector3(4, 0, 3)
	var n := f.ops.hold.size()
	var low := INF
	var state := ""
	var t := 0.0
	var ground_hit := false
	while t < 420.0 and f in air.flights:
		if f.state in ["final", "pass", "roll", "off"] and int(t / DT) % 60 == 0:
			world.settle_map(fm.pos)         # with its trees and houses
		air.step(DT)
		f.heli._animate(DT)
		f.ops._physics_process(DT)
		t += DT
		var h: float = fm.pos.y - world.ground_height(fm.pos)
		if f.state in ["in", "drop", "out"]:
			low = minf(low, h)
		if f.state != state:
			state = f.state
			print("     %5.1f s %-6s %4.0f m up, %3.0f kt, %5.0f m to go" % [t, state, h, fm.airspeed_kt(), Vector2(f.to.x - fm.pos.x, f.to.z - fm.pos.z).length()], " ", fm.crash_reason)
	_check("it flew home again after %d s (%s)" % [int(t), fm.crash_reason], f not in air.flights and not fm.crashed)
	_check("never lower than %d m on the way" % int(low), low > 60.0)
	var c: Vector2 = f.zone["center"]
	var whole := got.filter(func(g: Array) -> bool: return g[2]).size()
	_check("%d of %d delivered, %d whole" % [got.size(), n, whole], got.size() == n and whole == n)
	var far := 0.0
	for g in got:
		far = maxf(far, Vector2(g[1].x, g[1].z).distance_to(c))
	_check("all within %d m of the zone" % int(far), far < (250.0 if id in ["chute", "heavy"] else 620.0))
	if id in ["roll", "pass"]:
		var a: Vector2 = GermanyLayout.strip["a"]
		var way := ((GermanyLayout.strip["b"] as Vector2) - a).normalized()
		var off := 0.0
		for g in got:
			off = maxf(off, absf((Vector2(g[1].x, g[1].z) - a).cross(way)))
		_check("on the concrete (%.1f m off the middle)" % off, off < 14.0)
	var gap := INF
	for i in got.size():
		for k in i:
			gap = minf(gap, (got[i][1] as Vector3).distance_to(got[k][1]))
	_check("none on top of another (%.1f m)" % gap, gap > 1.3)
	_check("one aircraft fewer until it is turned round", air.ready_planes() < Airlift.PLANES)
	air.step(Airlift.TURNAROUND + 1.0)
	_check("then both are ready", air.ready_planes() == Airlift.PLANES)
