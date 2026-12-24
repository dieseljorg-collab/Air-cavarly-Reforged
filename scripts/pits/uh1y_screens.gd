class_name Uh1yScreens
extends PitScreens.Painter
## The Venom's displays: four large ones that show any of six pages, and two small ones under them.
## Their places on the sheet are the regions in tools/pits/uh1y_layout.py.

const WHITE := Color(0.92, 0.96, 0.96)
const GREEN := Color(0.35, 1.0, 0.45)
const AMBER := Color(1.0, 0.72, 0.2)
const RED := Color(1.0, 0.28, 0.22)
const CYAN := Color(0.4, 0.9, 1.0)
const PINK := Color(1.0, 0.45, 1.0)
const GREY := Color(0.45, 0.5, 0.52)
const SKY := Color(0.10, 0.30, 0.62)
const EARTH := Color(0.36, 0.23, 0.12)
const RWR_KM := 8.0

var s: Uh1ySystems
var _k := ""                              # the display being drawn
var _dim := 1.0
var _green := false


static func sheet_size() -> Vector2i:
	return Vector2i(1024, 512)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 1024, 512), Color(0.006, 0.008, 0.01))
	if s == null or heli == null:
		return
	for n in 4:
		_k = "m%d" % (n + 1)
		if not s.alive(_k):
			continue
		_dim = float(s.dim[_k]) * s.knob("lt_disp")
		_green = s.green[_k]
		draw_set_transform(Vector2((n % 2) * 340, (n / 2) * 256))
		match String(s.page[_k]):
			"flt": _flt()
			"sys": _sys()
			"map": _map()
			"ew": _ew()
			"wpn": _wpn()
			"com": _com()
		_tabs()
	_green = false
	for n in 2:
		_k = "d%d" % (n + 1)
		if not s.alive(_k):
			continue
		_dim = float(s.dim[_k]) * s.knob("lt_disp")
		draw_set_transform(Vector2(684, n * 256))
		if s.standby[_k]: _standby()
		else: _engines()
	draw_set_transform(Vector2.ZERO)


## A colour as this display shows it: dimmed, or in the green for night goggles.
func c(col: Color) -> Color:
	if _green:
		var l := col.get_luminance()
		return Color(0.05 * l, 0.75 * l, 0.12 * l) * _dim
	return Color(col.r * _dim, col.g * _dim, col.b * _dim)


func right(at: Vector2, w: String, fs: int, col: Color) -> void:
	put(at - Vector2(font.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 0), w, fs, col)


## The names of the six pages under their keys; the one in view stands in a box.
func _tabs() -> void:
	for n in 6:
		var at := Vector2(31.5 + n * 54.6, 15)
		var here: bool = s.PAGES[n] == s.page[_k]
		if here: draw_rect(Rect2(at.x - 21, 1, 42, 18), c(GREEN))
		centre(at, String(s.PAGES[n]).to_upper(), 15, Color.BLACK if here else c(WHITE))


# --- pages of the large displays (336 x 252) --------------------------------------------------------------
func _flt() -> void:
	var a := s.air
	var at := Vector2(168, 98)
	_horizon(at, Vector2(92, 74), 3.0)
	# heading along the top of it
	var hdg: float = a["hdg"]
	draw_rect(Rect2(122, 22, 92, 16), Color.BLACK)
	for k in range(-3, 4):
		var tick := snappedf(hdg, 10.0) + k * 10.0
		var x := 168.0 + wrapf(tick - hdg, -180.0, 180.0) * 1.5
		if absf(x - 168.0) < 45.0: draw_line(Vector2(x, 38), Vector2(x, 33), c(WHITE), 1.5)
	centre(Vector2(168, 35), "%03d" % (roundi(hdg) % 360), 15, c(WHITE))
	_tape(Rect2(6, 28, 58, 140), float(a["ias"]), 10.0, 2.0, "%d", true)
	_tape(Rect2(272, 28, 58, 140), float(a["alt"]), 100.0, 0.2, "%d", false)
	put(Vector2(8, 184), "KTS", 13, c(GREY)); right(Vector2(330, 184), "FT", 13, c(GREY))
	# climb and descent beside the height
	var fpm := clampf(float(a["fpm"]), -2000.0, 2000.0)
	draw_line(Vector2(268, 98), Vector2(268, 98 - fpm * 0.03), c(GREEN), 4.0)
	right(Vector2(330, 202), "%+d" % (roundi(float(a["fpm"]) / 50.0) * 50), 14, c(GREEN))
	var ra: float = a["agl"]
	if ra < 1500.0: centre(Vector2(168, 162), "R %d" % (roundi(ra / 2.0) * 2), 19, c(AMBER if ra < 50.0 else GREEN))
	_compass(Vector2(168, 226), 46.0)
	var to := s.to_place(s.goal())
	put(Vector2(6, 214), s.dest_name.left(12), 14, c(PINK))
	put(Vector2(6, 231), "%03d  %.1f KM" % [roundi(to[0]) % 360, float(to[1]) / 1000.0], 14, c(PINK))
	put(Vector2(6, 248), "GS %d" % _gs(), 14, c(WHITE))
	right(Vector2(330, 231), "TQ %d %%" % roundi(maxf(s.val["tq1"], s.val["tq2"])), 14, c(WHITE))
	right(Vector2(330, 248), "NR %d %%" % roundi(float(a["rpm"]) * 100.0), 14, c(WHITE if float(a["rpm"]) > 0.95 else RED))
	if s.held("alt_hold"):
		var off := clampf((s.hold_ft - float(a["alt"])) * 0.2, -66.0, 66.0)
		draw_line(Vector2(262, 98 - off), Vector2(272, 98 - off), c(CYAN), 4.0)
	if s.held("hdg_hold"):
		var x := clampf(wrapf(s.hold_hdg - hdg, -180.0, 180.0) * 1.5, -44.0, 44.0)
		draw_line(Vector2(168 + x, 38), Vector2(168 + x, 44), c(CYAN), 5.0)


func _gs() -> int:
	return roundi(Vector2(heli.fm.vel.x, heli.fm.vel.z).length() * HeliFlightModel.KT)


## Sky, ground, pitch ladder and the aircraft's own mark, inside a box half `h` large.
func _horizon(at: Vector2, h: Vector2, px: float) -> void:
	var up := s.gyro > 4.0 and s.power
	var roll := deg_to_rad(-float(s.val["roll"]))
	var pitch: float = s.val["pitch"]
	var box := PackedVector2Array([at - h, at + Vector2(h.x, -h.y), at + h, at + Vector2(-h.x, h.y)])
	draw_colored_polygon(box, c(SKY))
	var n := Vector2(0, 1).rotated(roll)              # towards the ground
	var mid := at + n * pitch * px
	var ground := PackedVector2Array()
	for k in 4:                                       # the part of the box below the horizon
		var p := box[k]
		var q := box[(k + 1) % 4]
		var dp := (p - mid).dot(n)
		var dq := (q - mid).dot(n)
		if dp >= 0.0: ground.append(p)
		if dp * dq < 0.0: ground.append(p.lerp(q, dp / (dp - dq)))
	if ground.size() > 2: draw_colored_polygon(ground, c(EARTH))
	var along := n.orthogonal()
	var clip := Rect2(at - h, h * 2.0)
	for deg in range(-30, 31, 5):
		var m := at + n * (pitch - deg) * px
		var w := (h.x * 2.0 if deg == 0 else (26.0 if deg % 10 == 0 else 13.0))
		var bit := clip_line(m - along * w, m + along * w, clip)
		if bit.size() == 2: draw_line(bit[0], bit[1], c(WHITE), 1.5)
	draw_line(at + Vector2(-34, 0), at + Vector2(-12, 0), c(AMBER), 3.5)
	draw_line(at + Vector2(12, 0), at + Vector2(34, 0), c(AMBER), 3.5)
	draw_rect(Rect2(at - Vector2(2, 2), Vector2(4, 4)), c(AMBER))
	var slip := clampf(float(s.air["slip"]), -1.0, 1.0) * 20.0
	draw_rect(Rect2(at.x - 22, at.y + h.y - 9, 44, 8), Color.BLACK)
	draw_circle(Vector2(at.x + slip, at.y + h.y - 5), 3.6, c(WHITE))
	if not up:
		draw_rect(Rect2(at - Vector2(40, 12), Vector2(80, 24)), Color.BLACK)
		centre(at + Vector2(0, 7), "ALIGN", 20, c(AMBER))


## A strip of numbers that runs past the reading. px: pixels for one unit.
func _tape(r: Rect2, x: float, every: float, px: float, form: String, left: bool) -> void:
	draw_rect(r, c(Color(0.10, 0.13, 0.15)))
	var mid := r.get_center().y
	var n := floorf(x / every)
	for k in range(-5, 6):
		var v := (n + k) * every
		var y := mid + (x - v) * px
		if y < r.position.y + 8 or y > r.end.y - 4 or (left and v < 0.0) or absf(y - mid) < 15.0:
			continue
		var e := r.end.x if left else r.position.x
		draw_line(Vector2(e, y), Vector2(e + (-6 if left else 6), y), c(WHITE), 1.5)
		if left: right(Vector2(e - 9, y + 5), form % roundi(v), 13, c(WHITE))
		else: put(Vector2(e + 9, y + 5), form % roundi(v), 13, c(WHITE))
	draw_rect(Rect2(r.position.x, mid - 12, r.size.x, 24), Color.BLACK)
	draw_rect(Rect2(r.position.x, mid - 12, r.size.x, 24), c(WHITE), false, 1.5)
	centre(Vector2(r.get_center().x, mid + 7), form % roundi(x), 19, c(GREEN))


## The upper half of a compass, with the course to steer.
func _compass(at: Vector2, r: float) -> void:
	var hdg: float = s.air["hdg"]
	draw_arc(at, r, -PI, 0, 24, c(WHITE), 1.5)
	for k in 12:
		var a := deg_to_rad(k * 30.0 - hdg)
		var d := Vector2(sin(a), -cos(a))
		if d.y > 0.05: continue
		draw_line(at + d * r, at + d * (r - 6), c(WHITE), 1.5)
		if k % 3 == 0: centre(at + d * (r - 14) + Vector2(0, 5), ["N", "E", "S", "W"][k / 3], 14, c(WHITE))
	var b := deg_to_rad(float(s.to_place(s.goal())[0]) - hdg)
	var d := Vector2(sin(b), -cos(b))
	draw_line(at, at + d * r, c(PINK), 2.5)
	draw_colored_polygon(PackedVector2Array([at + d * (r + 5), at + d * (r - 7) + d.orthogonal() * 5, at + d * (r - 7) - d.orthogonal() * 5]), c(PINK))
	draw_line(at + Vector2(0, -8), at + Vector2(0, 8), c(WHITE), 2.0)
	draw_line(at + Vector2(-6, -1), at + Vector2(6, -1), c(WHITE), 2.0)


func _bar(at: Vector2, h: float, x: float, top: float, red: float, words: String, form := "%d") -> void:
	var col := RED if x > red else GREEN
	draw_rect(Rect2(at.x - 8, at.y - h, 16, h), c(Color(0.10, 0.13, 0.15)))
	var y := h * clampf(x / top, 0.0, 1.0)
	draw_rect(Rect2(at.x - 8, at.y - y, 16, y), c(col))
	var lim := at.y - h * red / top
	draw_line(Vector2(at.x - 11, lim), Vector2(at.x + 11, lim), c(RED), 2.0)
	centre(at + Vector2(0, 15), form % roundi(x), 14, c(col))
	if words != "": centre(at + Vector2(16, -h - 5), words, 13, c(GREY))


func _sys() -> void:
	var v := s.val
	for e in 2:
		var x := e * 32.0
		_bar(Vector2(24 + x, 130), 80, v["tq%d" % (e + 1)], 130, 112, "TORQUE" if e == 0 else "")
		_bar(Vector2(104 + x, 130), 80, s.eng[e].tgt, 950, 850, "MGT" if e == 0 else "")
		_bar(Vector2(184 + x, 130), 80, s.eng[e].ng, 110, 102, "NG" if e == 0 else "")
	_bar(Vector2(262, 130), 80, float(s.air["rpm"]) * 100.0, 120, 107, "")
	_bar(Vector2(304, 130), 80, maxf(s.eng[0].np, s.eng[1].np), 120, 107, "")
	centre(Vector2(262, 45), "NR", 13, c(GREY)); centre(Vector2(304, 45), "NP", 13, c(GREY))
	draw_line(Vector2(4, 152), Vector2(332, 152), c(GREY), 1.0)
	_row(0, "OIL", "%d  %d PSI" % [roundi(s.eng[0].oil_psi), roundi(s.eng[1].oil_psi)], s.warn.get("ENG1_OUT", false) or s.warn.get("ENG2_OUT", false))
	_row(1, "XMSN", "%d PSI  %d C" % [roundi(v["xm_psi"]), roundi(v["xm_c"])], s.warn.get("XMSN", false))
	_row(2, "HYD", "%d  %d" % [roundi(float(v["hyd1"]) / 50.0) * 50, roundi(float(v["hyd2"]) / 50.0) * 50], s.warn.get("HYD1", false) or s.warn.get("HYD2", false))
	_row(3, "FUEL", "%d LB" % (roundi(float(s.air["fuel_kg"]) * s.LB / 10.0) * 10), s.warn.get("FUELLOW", false))
	_row(4, "APU", "%d %%" % roundi(s.apu), false)
	# what is wrong, newest cautions in words
	var n := 0
	var names := {"ENG1_OUT": "ENG 1 OUT", "ENG2_OUT": "ENG 2 OUT", "ROTOR": "ROTOR RPM", "HYD1": "HYD 1", "HYD2": "HYD 2", "GEN1": "GEN 1", "GEN2": "GEN 2", "FUELLOW": "FUEL LOW", "SCAS": "SCAS OFF", "BRAKE": "ROTOR BRAKE", "MCFAIL": "MC FAIL"}
	for k: String in s.warn:
		if s.warn[k] and n < 10:
			var hot := k in ["ENG1_OUT", "ENG2_OUT", "ROTOR", "XMSN", "FUELLOW"]
			put(Vector2(172 + (n / 5) * 84, 170 + (n % 5) * 18), String(names.get(k, k)), 14, c(RED if hot else AMBER))
			n += 1
	if n == 0: put(Vector2(196, 192), "NO CAUTIONS", 16, c(GREEN))


func _row(n: int, a: String, b: String, bad: bool) -> void:
	put(Vector2(6, 170 + n * 18), a, 14, c(GREY))
	right(Vector2(160, 170 + n * 18), b, 14, c(AMBER if bad else GREEN))


func _map() -> void:
	map(Rect2(0, 20, 336, 210), float(s.km[_k]), _dim, s.goal())
	if _green: draw_rect(Rect2(0, 20, 336, 210), Color(0.0, 0.35, 0.05, 0.35))
	draw_rect(Rect2(0, 230, 336, 22), Color.BLACK)
	var to := s.to_place(s.goal())
	var v := Vector2(heli.fm.vel.x, heli.fm.vel.z).length()
	var eta := "%02d:%02d" % [mini(int(float(to[1]) / v / 60.0), 99), int(fmod(float(to[1]) / v, 60.0))] if v > 5.0 else "--:--"
	if s.bad_entry > 0.0: put(Vector2(6, 247), "NOT FOUND", 17, c(RED))
	elif s.typed != "": put(Vector2(6, 247), "> " + s.typed + "_", 17, c(CYAN))
	else: put(Vector2(6, 247), s.dest_name.left(13), 16, c(PINK))
	right(Vector2(330, 247), "%03d  %.1f KM  %s" % [roundi(to[0]) % 360, float(to[1]) / 1000.0, eta], 15, c(PINK))
	for n in 4:                                      # what the keys at its right side do
		right(Vector2(333, 40 + n * 48), ["OUT", "IN", "NEXT LZ", "BASE"][n], 13, c(CYAN))
	put(Vector2(6, 224), Uh60Systems.to_grid(heli.fm.pos), 14, c(WHITE))


func _ew() -> void:
	var at := Vector2(116, 136)
	var g := c(GREEN)
	draw_arc(at, 104, 0, TAU, 40, g * 0.6, 1.5)
	draw_arc(at, 46, 0, TAU, 28, g * 0.5, 1.5)
	for k in 12:
		var d := Vector2(sin(k * TAU / 12.0), -cos(k * TAU / 12.0))
		draw_line(at + d * 104, at + d * (94 if k % 3 == 0 else 99), g, 2.0)
	draw_line(at + Vector2(-7, 0), at + Vector2(7, 0), g, 2.0)
	draw_line(at + Vector2(0, -7), at + Vector2(0, 7), g, 2.0)
	var on := s.held("rwr") and s.cb("cb_apr39")
	var seen := 0
	var src := heli._contact_source
	if on and src.is_valid():
		for ct: Dictionary in src.call(heli.fm.pos, RWR_KM * 1000.0):
			var node: Object = ct["node"]
			var tag := ""
			if ct["air"]: tag = "H"
			elif node is VehicleBrain and (node as VehicleBrain).has_radar(): tag = "23"
			if tag == "": continue                    # only what has a radar shows up
			seen += 1
			var to := s.to_place(ct["pos"])
			var b := deg_to_rad(float(to[0]) - heli.fm.heading_deg())
			centre(at + Vector2(sin(b), -cos(b)) * (26.0 + 66.0 * clampf(float(to[1]) / (RWR_KM * 1000.0), 0.0, 1.0)) + Vector2(0, 7), tag, 21, c(AMBER))
	if not on: centre(at + Vector2(0, 30), "RWR OFF", 18, c(AMBER))
	if s.air["missile"] and s.held("mws") and fmod(s.t, 0.4) < 0.25: centre(at + Vector2(0, 74), "MISSILE", 24, c(RED))
	var rows := [["APR-39", "%d RADAR" % seen if on else "OFF", on], ["AAR-47", "ON" if s.held("mws") and s.cb("cb_aar47") else "OFF", s.held("mws")],
		["ALE-47", ["AUTO", "MANUAL", "OFF"][clampi(s.at("cm"), 0, 2)], s.at("cm") < 2], ["FLARES", str(s.air["flares"]), int(s.air["flares"]) > 0]]
	for n in rows.size():
		put(Vector2(236, 50 + n * 48), rows[n][0], 15, c(GREY))
		put(Vector2(236, 70 + n * 48), rows[n][1], 18, c(GREEN if rows[n][2] else AMBER))


func _wpn() -> void:
	var armed := s.is_at("arm", "ARM")
	centre(Vector2(168, 46), "ARMED" if armed else "SAFE", 24, c(RED if armed else GREEN))
	var left := heli.rockets.left if heli.rockets else 0
	var per: int = maxi(1, heli.def.rockets_per_pod)
	for side in 2:
		var at := Vector2(56 + side * 224, 112)
		draw_circle(at, 42, c(Color(0.10, 0.13, 0.15)))
		draw_arc(at, 42, 0, TAU, 32, c(WHITE), 2.0)
		var n := (left + 1 - side) / 2
		for k in per:
			var p := at + (Vector2.ZERO if k == 0 else Vector2(0, -26).rotated((k - 1) * TAU / maxf(per - 1, 1)))
			if k < n: draw_circle(p, 9.5, c(GREEN))
			else: draw_arc(p, 9.5, 0, TAU, 14, c(GREY), 1.5)
		centre(at + Vector2(0, 64), "%s  %d" % [["LEFT", "RIGHT"][side], n], 16, c(WHITE))
	centre(Vector2(168, 94), "ROCKETS", 16, c(GREY))
	centre(Vector2(168, 120), str(left), 26, c(GREEN if left > 0 else AMBER))
	centre(Vector2(168, 142), "%d PAIR%s A PRESS" % [s.salvo, "" if s.salvo == 1 else "S"], 14, c(WHITE))
	draw_line(Vector2(4, 190), Vector2(332, 190), c(GREY), 1.0)
	var y := 212.0
	for side: String in heli.guns.guns if heli.guns else {}:
		put(Vector2(10, y), "%s DOOR GUN" % side.to_upper(), 16, c(WHITE))
		right(Vector2(326, y), "%d" % heli.guns.guns[side].ammo, 17, c(GREEN if heli.guns.guns[side].ammo > 0 else AMBER))
		y += 24.0


func _com() -> void:
	var pick := s.at("com_sel")
	for n in 3:
		var r: Array = s.RADIOS[n]
		var on := s.cb("cb_comm1") if n == 0 else s.cb("cb_comm2")
		var y := 54.0 + n * 40.0
		if pick == n: draw_rect(Rect2(4, y - 22, 328, 32), c(GREEN), false, 2.0)
		put(Vector2(12, y), r[0], 19, c(WHITE)); put(Vector2(96, y), r[1], 16, c(GREY))
		right(Vector2(324, y), r[2] if on else "OFF", 22, c(GREEN if on else AMBER))
	put(Vector2(12, 178), "INTERCOM", 16, c(GREY)); right(Vector2(324, 178), "%d %%  %s MIC" % [roundi(s.knob("vol_ics") * 100.0), "HOT" if s.at("vox") == 0 else "VOICE"], 16, c(GREEN))
	put(Vector2(12, 202), "TRANSMIT ON", 16, c(GREY)); right(Vector2(324, 202), ["COM 1", "COM 2", "COM 3", "INTERCOM"][clampi(pick, 0, 3)], 16, c(GREEN))
	put(Vector2(12, 226), "LOCATOR", 16, c(GREY)); right(Vector2(324, 226), "SENDING" if s.at("elt") == 1 else "STANDS BY", 16, c(AMBER if s.at("elt") == 1 else GREEN))


# --- the small displays (252 x 252) -------------------------------------------------------------------------
func _engines() -> void:
	var tall := 176.0
	draw_rect(Rect2(14, 26, 96, tall), c(Color(0.30, 0.75, 0.78)), true)
	for e in 2:                                      # torque of both engines and the rotor between them
		var x := 24.0 + e * 58.0
		draw_rect(Rect2(x, 26, 18, tall), c(Color(0.04, 0.10, 0.12)))
		var h := tall * clampf(float(s.val["tq%d" % (e + 1)]) / 130.0, 0.0, 1.0)
		draw_rect(Rect2(x, 26 + tall - h, 18, h), c(GREEN if h < tall * 0.86 else RED))
	var nr := float(s.air["rpm"]) * 100.0
	draw_rect(Rect2(54, 26, 16, tall), c(Color(0.04, 0.10, 0.12)))
	var h2 := tall * clampf(nr / 120.0, 0.0, 1.0)
	draw_rect(Rect2(54, 26 + tall - h2, 16, h2), c(WHITE if nr > 95.0 else AMBER))
	centre(Vector2(62, 20), "TQ  NR  TQ", 15, c(CYAN))
	for q: float in [100.0 / 120.0]:
		draw_line(Vector2(50, 26 + tall * (1.0 - q)), Vector2(74, 26 + tall * (1.0 - q)), c(RED), 2.0)
	centre(Vector2(34, 220), "%d" % roundi(s.val["tq1"]), 18, c(WHITE)); centre(Vector2(92, 220), "%d" % roundi(s.val["tq2"]), 18, c(WHITE))
	centre(Vector2(62, 240), "%d %%" % roundi(nr), 18, c(WHITE if nr > 95.0 else AMBER))
	var rows := [["MGT", roundi(s.eng[0].tgt), roundi(s.eng[1].tgt)], ["NG", roundi(s.eng[0].ng), roundi(s.eng[1].ng)], ["OIL", roundi(s.eng[0].oil_psi), roundi(s.eng[1].oil_psi)]]
	for n in 3:
		put(Vector2(126, 34 + n * 54), rows[n][0], 15, c(CYAN))
		right(Vector2(186, 58 + n * 54), str(rows[n][1]), 23, c(WHITE)); right(Vector2(244, 58 + n * 54), str(rows[n][2]), 23, c(WHITE))
	put(Vector2(126, 196), "FUEL LB", 15, c(CYAN))
	right(Vector2(244, 222), "%d" % (roundi(float(s.air["fuel_kg"]) * s.LB / 10.0) * 10), 27, c(RED if s.warn.get("FUELLOW", false) else WHITE))


func _standby() -> void:
	_horizon(Vector2(126, 112), Vector2(62, 84), 3.2)
	_tape(Rect2(4, 28, 56, 168), float(s.air["ias"]), 10.0, 2.0, "%d", true)
	_tape(Rect2(192, 28, 56, 168), float(s.air["alt"]), 100.0, 0.2, "%d", false)
	put(Vector2(8, 20), "KTS", 14, c(CYAN)); right(Vector2(246, 20), "FT", 14, c(CYAN))
	centre(Vector2(126, 20), "%03d" % (roundi(float(s.air["hdg"])) % 360), 19, c(WHITE))
	centre(Vector2(126, 226), "STANDBY", 15, c(CYAN))
	put(Vector2(8, 226), "NR %d" % roundi(float(s.air["rpm"]) * 100.0), 17, c(WHITE))
	right(Vector2(246, 226), "%+d" % (roundi(float(s.air["fpm"]) / 50.0) * 50), 17, c(WHITE))
