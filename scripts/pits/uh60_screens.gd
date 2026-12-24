class_name Uh60Screens
extends PitScreens.Painter
## The Black Hawk's displays: radar warning scope, weather scope, moving map, navigation computer
## and the two radio windows. Their places on the sheet are the regions in tools/pits/uh60_layout.py.

const GREEN := Color(0.35, 1.0, 0.45)
const AMBER := Color(1.0, 0.7, 0.2)
const RWR_KM := 8.0

var s: Uh60Systems


func _draw() -> void:
	draw_rect(Rect2(0, 0, 512, 512), Color(0.008, 0.012, 0.01))
	if s == null or heli == null:
		return
	_rwr(Rect2(0, 0, 256, 256))
	_storm(Rect2(256, 0, 256, 256))
	if s.ac:
		if s.map_page == "MAP": map(Rect2(0, 256, 256, 192), s.map_km, s.map_dim, s.goal())
		else: _plan(Rect2(0, 256, 256, 192))
		_fms(Rect2(256, 256, 256, 128))
	if s.dc and not s.is_at("vhf_mode", "OFF"):
		centre(Vector2(384, 409), "%d%d%d.%s" % [1, s.at("vhf_2"), s.at("vhf_3"), ["000", "250", "500", "750"][clampi(s.at("vhf_4"), 0, 3)]], 25, AMBER)
	if s.dc and not s.is_at("fm1_mode", "OFF"):
		var f := s.fm1_typed.rpad(5, "-")
		if s.fm1_typed == "":
			f = "%05d" % s.fm1_set[clampi(s.at("fm1_pre"), 0, 6)]
		centre(Vector2(384, 441), f.left(2) + "." + f.right(3), 25, AMBER)


func _rwr(r: Rect2) -> void:
	if not (s.dc and s.on("rwr_pwr")):
		return
	var c := r.get_center()
	var g := GREEN * lerpf(0.35, 1.0, s.knob("rwr_int"))
	for k in 12:
		var a := k * TAU / 12.0
		var d := Vector2(sin(a), -cos(a))
		draw_line(c + d * 104, c + d * (118 if k % 3 == 0 else 112), g, 2.0)
	draw_arc(c, 36, 0, TAU, 32, g * 0.5, 1.5)
	draw_line(c + Vector2(-7, 0), c + Vector2(7, 0), g, 2.0)
	draw_line(c + Vector2(0, -7), c + Vector2(0, 7), g, 2.0)
	var src := heli._contact_source
	if src.is_valid():
		for ct: Dictionary in src.call(heli.fm.pos, RWR_KM * 1000.0):
			var node: Object = ct["node"]
			var tag := ""
			if ct["air"]: tag = "H"
			elif node is VehicleBrain and (node as VehicleBrain).has_radar(): tag = "23"
			if tag == "":
				continue                       # only what has a radar shows up
			var to := s.to_place(ct["pos"])
			var a := deg_to_rad(float(to[0]) - heli.fm.heading_deg())
			var p := c + Vector2(sin(a), -cos(a)) * (28.0 + 70.0 * clampf(float(to[1]) / (RWR_KM * 1000.0), 0.0, 1.0))
			centre(p + Vector2(0, 8), tag, 24, g)
	if s.air["missile"] and fmod(s.t, 0.4) < 0.25:
		centre(c + Vector2(0, 70), "MISSILE", 26, g)


func _storm(r: Rect2) -> void:
	if not s.ac:
		return
	var c := r.position + Vector2(128, 200)
	var g := Color(0.35, 0.85, 0.5)
	for k in [1, 2, 3]:
		draw_arc(c, 52.0 * k, -PI * 0.86, -PI * 0.14, 32, g * 0.5, 1.5)
	draw_line(c, c + Vector2(0, -160), g * 0.4, 1.0)
	centre(r.position + Vector2(128, 34), "%03d" % (roundi(heli.fm.heading_deg()) % 360), 24, g)
	centre(r.position + Vector2(128, 226), "HDG   75 NM", 18, g)


func _line(r: Rect2, n: int, left: String, right := "", col := GREEN) -> void:
	var y := r.position.y + 21 + n * 20
	put(Vector2(r.position.x + 8, y), left, 19, col)
	if right != "":
		put(Vector2(r.end.x - 8 - font.get_string_size(right, HORIZONTAL_ALIGNMENT_LEFT, -1, 19).x, y), right, 19, col)


func _way() -> String:
	return "GRID " + Uh60Systems.to_grid(s.dest) if s.dest is Vector3 else "BASE"


func _eta(m: float) -> String:
	var v := Vector2(heli.fm.vel.x, heli.fm.vel.z).length()
	return "--:--" if v < 5.0 else "%02d:%02d" % [int(m / v / 60.0), int(fmod(m / v, 60.0))]


func _fms(r: Rect2) -> void:
	var fm := heli.fm
	var to := s.to_place(s.goal())
	match s.page:
		"POS":
			_line(r, 0, "PRESENT POSITION")
			_line(r, 1, "GRID", Uh60Systems.to_grid(fm.pos))
			_line(r, 2, "ALT", "%d FT" % roundi(fm.altitude_ft()))
			_line(r, 3, "TRK / GS", "%03d / %d KT" % [roundi(rad_to_deg(atan2(fm.vel.x, -fm.vel.z)) + 360.0) % 360 if fm.vel.length() > 1.0 else roundi(fm.heading_deg()), roundi(Vector2(fm.vel.x, fm.vel.z).length() * HeliFlightModel.KT)])
			_line(r, 4, "GPS", "4 SAT  3D")
		"WPT":
			_line(r, 0, "STEER TO A GRID")
			_line(r, 1, "NOW", _way())
			_line(r, 2, "GRID", s.typed.rpad(6, "_") if s.bad_entry <= 0.0 else "6 FIGURES", GREEN if s.bad_entry <= 0.0 else AMBER)
			_line(r, 3, "6 figures, then ENT", "", GREEN * 0.7)
			_line(r, 4, "ENT alone: the base", "", GREEN * 0.7)
		"FLY":
			_line(r, 0, "FLY", _way())
			var off := wrapf(float(to[0]) - fm.heading_deg(), -180.0, 180.0)
			_line(r, 1, "TURN", "%s %d DEG" % ["LEFT" if off < 0.0 else "RIGHT", absi(roundi(off))] if absf(off) > 2.0 else "ON COURSE")
			_line(r, 2, "DIST", "%.1f KM" % (float(to[1]) / 1000.0))
			_line(r, 3, "TIME", _eta(to[1]))
			_line(r, 4, "WIND", "%d KT" % roundi(Vector2(fm.wind.x, fm.wind.z).length() * HeliFlightModel.KT))
		"TST":
			_line(r, 0, "SELF TEST")
			_line(r, 1, "CDU", "GO")
			_line(r, 2, "DOPPLER", "GO")
			_line(r, 3, "GYROS", "GO" if s.gyro > 6.0 else "ALIGN", GREEN if s.gyro > 6.0 else AMBER)
			_line(r, 4, "FUEL FLOW", "%d LB/HR" % roundi(heli.damage.burn_now * PitSystems.LB * 3600.0))
		_:
			_line(r, 0, "NAV", _way())
			_line(r, 1, "BRG", "%03d" % (roundi(to[0]) % 360))
			_line(r, 2, "DIST", "%.1f KM" % (float(to[1]) / 1000.0))
			_line(r, 3, "GS", "%d KT" % roundi(Vector2(fm.vel.x, fm.vel.z).length() * HeliFlightModel.KT))
			_line(r, 4, "TIME", _eta(to[1]))


func _plan(r: Rect2) -> void:
	var to := s.to_place(s.goal())
	draw_rect(r, Color(0.02, 0.04, 0.03))
	put(r.position + Vector2(10, 26), "FLIGHT PLAN", 20, GREEN)
	var n := 0
	for p: Array in [["STEER TO  " + _way(), to]] + MapLayout.LANDING_ZONES.slice(0, 5).map(func(z: Dictionary) -> Array:
			return [String(z.get("name", "LZ")).to_upper(), s.to_place(Vector3(z["center"].x, 0, z["center"].y))]):
		var y := r.position.y + 54 + n * 24
		put(Vector2(r.position.x + 10, y), String(p[0]).left(20), 15, AMBER if n == 0 else GREEN)
		put(Vector2(r.position.x + 172, y), "%03d  %.1f" % [roundi(p[1][0]) % 360, float(p[1][1]) / 1000.0], 15, AMBER if n == 0 else GREEN)
		n += 1
