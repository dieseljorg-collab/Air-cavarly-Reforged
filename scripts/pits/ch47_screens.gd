class_name Ch47Screens
extends PitScreens.Painter
## The Chinook's two displays, its navigation computer and the radios' windows. Their places on the
## sheet are the regions in tools/pits/ch47_layout.py.

const WHITE := Color(0.92, 0.96, 0.96)
const GREEN := Color(0.35, 1.0, 0.45)
const AMBER := Color(1.0, 0.72, 0.2)
const RED := Color(1.0, 0.28, 0.22)
const CYAN := Color(0.4, 0.9, 1.0)
const PINK := Color(1.0, 0.45, 1.0)
const GREY := Color(0.5, 0.56, 0.58)
const WIDE := Vector2(320, 258)

var s: Ch47Systems
var _dim := 1.0


static func sheet_size() -> Vector2i:
	return Vector2i(640, 448)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 448), Color(0.006, 0.008, 0.012))
	if s == null or heli == null:
		return
	if s.displays():
		var order := [0, 1] if s.mfd["c"] == "map" else [1, 0]      # a map's names may reach past its edge
		for n: int in order:
			var sd: String = "cp"[n]
			_dim = s.dim[sd]
			draw_set_transform(Vector2(n * 320, 0))
			draw_rect(Rect2(Vector2.ZERO, WIDE), Color(0.006, 0.008, 0.012))
			match String(s.mfd[sd]):
				"hsi": _hsi()
				"nav": _nav()
				"sys": _sys()
				"map": map(Rect2(Vector2.ZERO, WIDE), s.km[sd], _dim, s.goal())
		_dim = 1.0
		draw_set_transform(Vector2(0, 260))
		draw_rect(Rect2(0, 0, 640, 188), Color(0.006, 0.008, 0.012))
		_cdu()
		draw_set_transform(Vector2.ZERO)
	_windows()


func c(col: Color) -> Color:
	return Color(col.r * _dim, col.g * _dim, col.b * _dim)


func right(at: Vector2, w: String, fs: int, col: Color) -> void:
	put(at - Vector2(font.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 0), w, fs, col)


func _gs() -> int:
	return roundi(Vector2(heli.fm.vel.x, heli.fm.vel.z).length() * HeliFlightModel.KT)


func _eta(m: float) -> String:
	var v := Vector2(heli.fm.vel.x, heli.fm.vel.z).length()
	return "--:--" if v < 5.0 else "%02d:%02d" % [int(m / v / 60.0), int(fmod(m / v, 60.0))]


# --- the big displays ------------------------------------------------------------------------------------
## The compass: heading at the top, the course arrow of the source picked at HSI MODE SELECT, the
## bearing needle, distance and the heights held.
func _hsi() -> void:
	var hub := Vector2(160, 138)
	var r := 92.0
	var hdg: float = s.air["hdg"]
	var up := s.gyro > 3.0
	draw_arc(hub, r, 0, TAU, 60, c(WHITE), 1.5)
	if up:
		for k in 72:
			var d := Vector2.from_angle(deg_to_rad(k * 5.0 - hdg - 90.0))
			draw_line(hub + d * (r - (10.0 if k % 2 == 0 else 5.0)), hub + d * r, c(WHITE), 1.5 if k % 2 == 0 else 1.0)
		for k in 12:
			var d := Vector2.from_angle(deg_to_rad(k * 30.0 - hdg - 90.0))
			var w: String = {0: "N", 3: "E", 6: "S", 9: "W"}.get(k, str(k * 3))
			centre(hub + d * (r - 20.0) + Vector2(0, 5), w, 15, c(WHITE))
	else:
		centre(hub + Vector2(0, -20), "ALIGNING", 20, c(AMBER))
	draw_colored_polygon(PackedVector2Array([hub + Vector2(-6, -r - 10), hub + Vector2(6, -r - 10), hub + Vector2(0, -r)]), c(AMBER))
	centre(Vector2(160, 26), "%03d" % (roundi(hdg) % 360), 21, c(WHITE))
	var co := s.course()
	if co[0] and up:
		var d := Vector2.from_angle(deg_to_rad(float(co[1]) - hdg - 90.0))
		var n := d.orthogonal()
		draw_line(hub - d * 62, hub + d * 62, c(PINK), 3.5)
		draw_colored_polygon(PackedVector2Array([hub + d * 74, hub + d * 58 + n * 8, hub + d * 58 - n * 8]), c(PINK))
	var br := s.bearing()
	if br[0] and up:
		var d := Vector2.from_angle(deg_to_rad(float(br[1]) - hdg - 90.0))
		var n := d.orthogonal() * 3.5
		for q: Vector2 in [n, -n]: draw_line(hub - d * 84 + q, hub + d * 84 + q, c(CYAN), 1.6)
		draw_colored_polygon(PackedVector2Array([hub + d * 92, hub + d * 78 + n * 2, hub + d * 78 - n * 2]), c(CYAN))
	for q: Array in [[Vector2(0, -9), Vector2(0, 9)], [Vector2(-9, -1), Vector2(9, -1)], [Vector2(-4, 8), Vector2(4, 8)]]:
		draw_line(hub + q[0], hub + q[1], c(WHITE), 2.5)
	if s.held("af_hdg") and up:                    # the bug
		var d := Vector2.from_angle(deg_to_rad(s.hold_hdg - hdg - 90.0))
		draw_line(hub + d * (r - 1), hub + d * (r + 8), c(AMBER), 9.0)
	put(Vector2(6, 22), "CRS " + s.crs, 16, c(PINK))
	if co[0]:
		put(Vector2(6, 41), "%03d" % (roundi(co[1]) % 360), 17, c(PINK))
		if float(co[2]) >= 0.0: put(Vector2(6, 60), "%.1f KM" % (float(co[2]) / 1000.0), 17, c(PINK))
	else: put(Vector2(6, 41), "NO SIGNAL" if s.crs != "INS" else "ALIGN", 15, c(AMBER))
	right(Vector2(314, 22), "BRG " + s.brg, 16, c(CYAN))
	right(Vector2(314, 41), "%.1f KM" % (float(br[2]) / 1000.0) if br[0] else "NO SIGNAL", 17 if br[0] else 15, c(CYAN if br[0] else AMBER))
	put(Vector2(6, 250), "GS %d KT" % _gs(), 17, c(WHITE))
	right(Vector2(314, 250), "R %d FT" % (roundi(float(s.air["agl"]) / 2.0) * 2), 17, c(GREEN))
	for q: Array in [["af_baro", "BARO", "alt"], ["af_rad", "RAD", "agl"]]:
		if s.held(q[0]):
			var off := s.hold_ft - float(s.air[q[2]])
			right(Vector2(314, 212 if q[0] == "af_baro" else 230), "%s %s" % [q[1], "HELD" if absf(off) < 20.0 else ("UP %d" if off > 0.0 else "DOWN %d") % absi(roundi(off))], 15, c(GREEN if absf(off) < 20.0 else AMBER))


func _nav() -> void:
	put(Vector2(10, 24), "NAVIGATION", 20, c(GREEN))
	if not s.nav_up():
		put(Vector2(10, 60), "INS POWER IS OFF", 18, c(AMBER))
		return
	var to := s.to_place(s.goal())
	put(Vector2(10, 50), "TO " + s.dest_name, 19, c(PINK))
	put(Vector2(10, 72), "%03d   %.1f KM   %s" % [roundi(to[0]) % 360, float(to[1]) / 1000.0, _eta(to[1])], 18, c(PINK))
	draw_line(Vector2(8, 82), Vector2(312, 82), c(GREY), 1.0)
	var n := 0
	for z: Dictionary in MapLayout.LANDING_ZONES.slice(0, 7):
		var p := s.to_place(Vector3(z["center"].x, 0, z["center"].y))
		var y := 104 + n * 22
		var col := c(WHITE if n != s.lz else PINK)
		put(Vector2(10, y), String(z.get("name", "LZ")).to_upper().left(16), 16, col)
		right(Vector2(230, y), "%03d" % (roundi(p[0]) % 360), 16, col)
		right(Vector2(312, y), "%.1f" % (float(p[1]) / 1000.0), 16, col)
		n += 1


func _bar(x: float, w: String, x01: float, words: String, col: Color) -> void:
	var r := Rect2(x, 46, 20, 96)
	draw_rect(r, c(GREY), false, 1.2)
	var h := clampf(x01, 0.0, 1.0) * 94.0
	draw_rect(Rect2(x + 1, 141 - h, 18, h), c(col))
	centre(Vector2(x + 10, 40), w, 13, c(GREY))
	centre(Vector2(x + 10, 159), words, 15, c(WHITE))


func _sys() -> void:
	put(Vector2(10, 22), "SYSTEMS", 19, c(GREEN))
	for e in 2:
		var T := s.eng[e]
		var x := 16.0 + e * 150.0
		_bar(x, "N1", T.ng / 110.0, "%d" % roundi(T.ng), GREEN if T.ng < 105.0 else RED)
		_bar(x + 46, "TEMP", T.tgt / 1100.0, "%d" % roundi(T.tgt), GREEN if T.tgt < 815.0 else AMBER if T.tgt < 930.0 else RED)
		var tq: float = s.val["tq%d" % (e + 1)]
		_bar(x + 92, "TORQ", tq / 125.0, "%d" % roundi(tq), GREEN if tq < 100.0 else RED)
	draw_line(Vector2(158, 30), Vector2(158, 160), c(GREY), 1.0)
	right(Vector2(312, 22), "ROTOR %d %%" % roundi(float(s.air["rpm"]) * 100.0), 17, c(WHITE if float(s.air["rpm"]) > 0.95 else RED))
	var lb := float(s.air["fuel_kg"]) * PitSystems.LB
	var burn := heli.damage.burn_now * PitSystems.LB * 60.0
	put(Vector2(10, 184), "FUEL %d LB" % (roundi(lb / 10.0) * 10), 17, c(WHITE))
	put(Vector2(10, 204), "LASTS %s" % ("%d MIN" % int(lb / burn) if burn > 0.5 else "--"), 16, c(GREY))
	put(Vector2(10, 228), "FLARES %d" % int(s.air["flares"]), 16, c(WHITE))
	put(Vector2(10, 248), "RAMP / DOORS " + ("OPEN" if s.air["doors"] else "SHUT"), 16, c(AMBER if s.air["doors"] else GREEN))
	for q: Array in [["HYD 1", s.flt[0]], ["HYD 2", s.flt[1]], ["UTILITY", s.util], ["AFCS", s.stab_ok]]:
		var y := 184.0 + 20.0 * ["HYD 1", "HYD 2", "UTILITY", "AFCS"].find(q[0])
		put(Vector2(200, y), q[0], 16, c(GREY))
		right(Vector2(312, y), "OK" if q[1] else "OFF", 16, c(GREEN if q[1] else AMBER))


# --- the navigation computer (256 x 184) ------------------------------------------------------------------
func _row(n: int, left: String, words := "", col := AMBER) -> void:
	var y := 22 + n * 32
	put(Vector2(8, y), left, 21, col)
	if words != "": right(Vector2(248, y), words, 21, col)


func _cdu() -> void:
	if not s.nav_up():
		_row(1, "INS POWER OFF", "", AMBER * 0.8)
		return
	var to := s.to_place(s.goal())
	match s.page:
		"LST":
			var all: Array = MapLayout.LANDING_ZONES
			for k in 4:
				if s.list_at + k < all.size():
					var z: Dictionary = all[s.list_at + k]
					var p := s.to_place(Vector3(z["center"].x, 0, z["center"].y))
					var y := 24 + k * 44                    # beside its key
					put(Vector2(8, y), "<" + String(z.get("name", "LZ")).to_upper().left(13), 20, PINK if s.lz == s.list_at + k else AMBER)
					right(Vector2(248, y), "%.1f" % (float(p[1]) / 1000.0), 20, AMBER)
			return
		"IPI":
			_row(0, "POSITION")
			_row(1, "GRID", Uh60Systems.to_grid(heli.fm.pos))
			_row(2, "ALT", "%d FT" % roundi(heli.fm.altitude_ft()))
			_row(3, "WIND", "%d KT" % roundi(Vector2(heli.fm.wind.x, heli.fm.wind.z).length() * HeliFlightModel.KT))
		"GPS":
			_row(0, "GPS", "4 SAT  3D")
			_row(1, "INS", "READY" if s.ins > 6.0 else "ALIGN")
			_row(2, "GS", "%d KT" % _gs())
			_row(3, "FUEL", "%d LB" % roundi(float(s.air["fuel_kg"]) * PitSystems.LB))
		_:
			_row(0, "TO", s.dest_name.left(15))
			_row(1, "BRG", "%03d" % (roundi(to[0]) % 360))
			_row(2, "DIST", "%.1f KM" % (float(to[1]) / 1000.0))
			_row(3, "TIME", _eta(to[1]))
	if s.bad_entry > 0.0: _row(4, "TYPE 6 FIGURES", "", RED)
	else: _row(4, "GRID", s.typed.rpad(6, "_"), AMBER if s.typed != "" else AMBER * 0.6)


# --- the radios' windows ----------------------------------------------------------------------------------
func _windows() -> void:
	if not s.dc:
		return
	if s.at("fm_mode") > 0:
		centre(Vector2(334, 286), s.fm_typed.rpad(5, "-") if s.fm_typed != "" else "%.3f" % (s.fm_khz / 1000.0), 20, RED)
	if s.at("vhf_mode") > 0:
		centre(Vector2(476, 286), s.vhf_typed.rpad(6, "-") if s.vhf_typed != "" else "%.3f" % (s.vhf_khz / 1000.0), 20, RED)
	if s.ac and s.on("vor_pwr"): centre(Vector2(308, 310), "%.2f" % (s.vor_10khz() / 100.0), 19, WHITE)
	if s.at("adf_mode") > 0: centre(Vector2(394, 310), "%d" % s.adf_khz, 19, GREEN)
	if s.ac and s.at("tcn_mode") > 0: centre(Vector2(476, 311), "%02dX" % s.tacan_channel(), 20, WHITE)
	if s.at("uhf_mode") > 0:
		centre(Vector2(316, 334), "%d%d.%d%s" % [22 + s.at("uhf_0"), s.at("uhf_1"), s.at("uhf_2"), ["00", "25", "50", "75"][clampi(s.at("uhf_3"), 0, 3)]], 19, GREEN)
	if s.at("hf_mode") > 0: centre(Vector2(438, 334), "CH %d   %.4f" % [s.at("hf_chan") + 1, 4.7215 + s.at("hf_chan") * 2.0335], 19, GREEN)
