extends SceneTree
## Live cockpit instruments (CockpitPages):
##   godot --headless --path . --script res://tests/cockpit_pages_test.gd
## The glass cockpits' screens get the live page atlas, the round dials get needles, and the
## needles read what the aircraft does.

var fails := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(what: String, ok: bool) -> void:
	print(("ok   " if ok else "FAIL ") + what)
	if not ok:
		fails += 1


func _heli(id: String) -> Helicopter:
	var h := Helicopter.new()
	h.def = AircraftDef.by_id(id)
	h.spawn = Vector3(0, 60, 0)
	root.add_child(h)
	var tc := TouchControls.new()
	root.add_child(tc)
	h.attach_controls(tc)
	h.fm.reset(Vector3(0, 60, 0))
	return h


func _run() -> void:
	# [live page atlases, needles]: the imported cockpits get theirs laid over the painted panel
	var want := {"ah64": [1, 0], "ah1z": [1, 0], "uh1y": [1, 0], "mi35": [1, 10], "uh1b": [0, 11],
		"uh60": [0, 12], "ch47": [1, 17], "ch53": [0, 16], "mi8": [0, 15], "mi17": [1, 1], "gazelle": [0, 9], "bo105": [0, 8], "ah6": [1, 5]}
	for id in want:
		var h := _heli(id)
		var p := CockpitPages.new()
		root.add_child(p)
		p.attach(h)
		var n_scr: int = p._screens.size()
		var n_dial: int = p._needles.size()
		_check("%s: %d live screen atlas (want %d), %d needles (want at least %d)" % [id, n_scr, want[id][0], n_dial, want[id][1]],
			n_scr == want[id][0] and n_dial >= want[id][1])
		if id == "mi35":
			h.fm.vel = -h.fm.basis.z * 51.4          # 100 kt
			var a := p.dial_angle("airspeed")
			_check("airspeed needle at 100 kt halfway round the dial", absf(rad_to_deg(a) - 90.0) < 3.0)
			h.fm.rpm = 1.0
			h.fm.engine_on = true
			h.fm.collective = 0.5
			h.fm.on_ground = false
			h.fm.torque = h.fm.steady_torque()
			_check("torque reads with the rotor pulling", p.torque() > 0.25)
		if id == "uh1b":
			# painted faces with their own scales: the needle points at the number
			var at := func(kind: String) -> float:
				for q in p._needles:
					if q["kind"] == kind:
						return fposmod(90.0 - rad_to_deg(p.needle_angle(q)), 360.0)      # clockwise from the top
				return -1.0
			h.fm.vel = -h.fm.basis.z * 41.16         # 80 kt: the dial's six o'clock
			_check("80 kt at six o'clock (%.0f)" % at.call("airspeed"), absf(at.call("airspeed") - 180.0) < 3.0)
			_check("level flight: vertical speed at nine o'clock (%.0f)" % at.call("vsi"), absf(at.call("vsi") - 270.0) < 3.0)
			h.fm.rpm = 1.0
			_check("6600 rpm on the 0-70 scale (%.0f)" % at.call("rpm"), absf(at.call("rpm") - fposmod(215.0 + 290.0 * 66.0 / 70.0, 360.0)) < 2.0)
		p.queue_free()
		h.queue_free()
	for id in ["uh60", "ch47", "uh1b", "mi8", "mi17", "gazelle", "bo105", "littlebird"]:
		_check("measured panel for " + id, not CockpitPages.overlay_data(id).is_empty())
	print("cockpit pages test: ", "all passed" if fails == 0 else "%d FAILED" % fails)
	quit(1 if fails else 0)
