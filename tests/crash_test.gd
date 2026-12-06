extends SceneTree
## Headless check of crashes and rotor strikes: godot --headless --path . --script res://tests/crash_test.gd
const DT := 1.0 / 60.0
var flat := func(_p: Vector3) -> float: return 0.0

func _init() -> void:
	var fails := 0
	# a gentle landing: no fuss, back on the wheels
	var r := _drop(Vector3(0, -1.0, 0.5), 3.0, 4.0, 0.3)
	fails += _check("gentle landing: no events (%s), settled on the wheels" % str(r.events), r.events.is_empty() and not r.fm.tumbling and r.fm.on_ground and not r.fm.crashed)
	# flaring a little on touchdown: the tail wheel goes down first, no fuss
	r = _drop(Vector3(0, -1.2, -1.0), 0.0, 9.0, 0.3)
	fails += _check("tail wheel first at 9 deg nose up: no events (%s), settled" % _texts(r.events), r.events.is_empty() and not r.fm.tumbling and r.fm.on_ground)
	# a firm one
	r = _drop(Vector3(0, -5.0, 0), 0.0, 0.0, 0.45)
	fails += _check("5 m/s: HARD LANDING, still fine (%s)" % _texts(r.events), _texts(r.events) == "HARD LANDING" and not r.fm.crashed and not r.fm.gear_collapsed)
	# a crash landing: gear gone, but it can still fly
	r = _drop(Vector3(0, -9.0, 0), 0.0, 0.0, 0.45)
	fails += _check("9 m/s: crash landing, gear collapsed, not wrecked (%s)" % _texts(r.events), r.fm.gear_collapsed and not r.fm.crashed and _crash_events(r.events) == 1)
	var fm: HeliFlightModel = r.fm
	fm.collective = 0.75
	_run(fm, 4.0)
	fails += _check("and it can still lift off (%.1f m)" % fm.pos.y, fm.pos.y > 3.0 and not fm.tumbling)
	# far too hard: wrecked, but nothing freezes; it slides on and stops by itself
	r = _drop(Vector3(0, -14.0, -16.0), 0.0, 0.0, 0.45, 0.2)
	var moving: float = r.fm.vel.length()
	fails += _check("14 m/s down at 30 kt: wrecked (%s)" % r.fm.crash_reason, r.fm.crashed)
	fails += _check("the wreck keeps sliding after the hit (%.1f m/s)" % moving, moving > 2.0)
	_run(r.fm, 10.0)
	fails += _check("and comes to rest (%.2f m/s)" % r.fm.vel.length(), r.fm.vel.length() < 0.3)
	# landing banked and drifting sideways with the rotor turning: it rolls over, the blades hit
	r = _drop(Vector3(-7.0, -2.0, 0), 25.0, 0.0, 0.45, 5.0)
	fails += _check("rolled in sideways: MAIN ROTOR STRIKE (%s)" % _texts(r.events), _texts(r.events).contains("MAIN ROTOR STRIKE") and r.fm.crashed and r.fm.main_rotor_struck)
	fails += _check("the rotor stops after the strike (%d%%)" % int(r.fm.rpm * 100), r.fm.rpm < 0.05)
	# flaring hard close to the ground: the tail rotor hits
	var t := _flying(Vector3(0, 0.8, 0), flat)
	t.basis = Basis(Vector3.RIGHT, deg_to_rad(20.0))
	var ev := _collect(t, 1.0)
	fails += _check("20 deg flare at 3 ft: TAIL ROTOR STRIKE (%s)" % _texts(ev), _texts(ev).contains("TAIL ROTOR STRIKE") and t.tail_rotor_struck)
	# hovering sideways into a hillside: the blade tips hit it
	var hill := func(p: Vector3) -> float: return maxf(0.0, (p.x - 6.0) * 1.2)
	var h := _flying(Vector3(0, 6.0, 0), hill)
	h.vel = Vector3(3.0, 0, 0)
	ev = _collect(h, 5.0)
	fails += _check("drifting into a hill: MAIN ROTOR STRIKE (%s)" % _texts(ev), _texts(ev).contains("MAIN ROTOR STRIKE") and h.crashed)
	print("FAILURES: %d" % fails)
	quit(1 if fails else 0)


## Arrive at the ground from just above it with a velocity and a bank/pitch, rotor turning.
func _drop(v: Vector3, bank_deg: float, pitch_deg: float, collective: float, seconds := 3.0) -> Dictionary:
	var fm := _flying(Vector3(0, 0.15 - v.y * DT * 2.0, 0), flat)
	fm.vel = v
	fm.basis = Basis(Vector3.BACK, deg_to_rad(-bank_deg)) * Basis(Vector3.RIGHT, deg_to_rad(pitch_deg))
	fm.collective = collective
	fm._thrust_frac = collective
	var events := _collect(fm, seconds)
	return {"fm": fm, "events": events}


func _flying(at: Vector3, ground: Callable) -> HeliFlightModel:
	var fm := HeliFlightModel.new()
	fm.ground_height = ground
	fm.turbulence = 0.0
	fm.reset(at)
	fm.engine_on = true
	fm.rpm = 1.0
	fm.on_ground = false
	fm.collective = 0.5
	fm._thrust_frac = 0.5
	return fm


func _collect(fm: HeliFlightModel, seconds: float) -> Array:
	var out := []
	for i in int(seconds / DT):
		fm.step(DT)
		out.append_array(fm.pop_impacts())
	return out


func _run(fm: HeliFlightModel, seconds: float) -> void:
	_collect(fm, seconds)


func _texts(events: Array) -> String:
	var t := PackedStringArray()
	for e: Dictionary in events:
		t.append(e["text"])
	return ", ".join(t)


func _crash_events(events: Array) -> int:
	var n := 0
	for e: Dictionary in events:
		if e["crash"]:
			n += 1
	return n


func _check(what: String, ok: bool) -> int:
	print(("PASS  " if ok else "FAIL  ") + what)
	return 0 if ok else 1
