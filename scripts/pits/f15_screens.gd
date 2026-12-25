class_name F15Screens
extends JetScreens
## The F-15C's displays: the radar's square picture behind the five-cornered glass, the armament display with twenty
## keys (weapons, engines, test), the round threat scope and the navigation panel's window. Green on black but for the
## armament display, which has colours. The words stand beside the keys that work.

const VSD := Rect2(0, 0, 320, 320)
const MPCD := Rect2(320, 0, 320, 320)
const TEWS := Vector2(80, 400)
const NAV := Rect2(160, 320, 320, 90)
const WHITE := Color(0.88, 0.95, 0.92)
const CYAN := Color(0.35, 0.85, 1.0)
const AMBER := Color(1.0, 0.72, 0.2)


static func sheet_size() -> Vector2i:
	return Vector2i(640, 480)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 480), Color(0.003, 0.008, 0.005))
	if s == null or heli == null:
		return
	if s.ac and s.at("rdr_pwr") > 0: _vsd(GREEN * Color(1, 1, 1, 0.3 + 0.7 * s.knob("vsd_brt")))
	if s.mpcd_on(): _mpcd()
	if s.rwr_t > 0.0 and s.knob("tews_int") > 0.03:
		threats(TEWS, 62.0, 24, GREEN * Color(1, 1, 1, 0.3 + 0.7 * s.knob("tews_int")), not s.rwr_on, s.is_at("rwr_mode", "COMBAT"))
	var words: Array[String] = s.nav_lines()
	for k in words.size():
		draw_string(font, NAV.position + Vector2(14, 36 + 40 * k), words[k], HORIZONTAL_ALIGNMENT_LEFT, NAV.size.x - 24.0, 32, GREEN)


## The radar's picture. Range, antenna and speed stand along its edges.
func _vsd(col: Color) -> void:
	var o := VSD.position
	var why := ""
	if not s.radar_on():
		why = "STBY" if s.radar_t >= F15Systems.RADAR_WARM and s.at("rdr_pwr") == 1 else ("SNIFF" if s.is_at("rdr_spl", "SNIFF") else "WARMING UP")
	var nm: int = F15Systems.RANGES[s.at("rdr_rng")]
	radar(VSD, nm, col, why, s.is_at("rdr_mode", "MAP") and why == "")
	put(o + Vector2(282, 40), str(nm), 22, col)
	put(o + Vector2(6, 312), "%d" % roundi(float(s.air["ias"])), 20, col)
	centre(o + Vector2(160, 312), "%s  %s" % [["LRS", "SRS", "PULSE", "MAP"][s.at("rdr_mode")], ["", "SNIFF", "FLOOD"][s.at("rdr_spl")]], 20, col)
	put(o + Vector2(248, 312), "%d K" % roundi(float(s.air["alt"]) / 1000.0), 20, col)


func _mpcd() -> void:
	var a := (1.0 if s.is_at("mpcd_pwr", "DAY") else 0.45)
	var o := MPCD.position
	match s.page:
		"ARMT": _arms(o, a)
		"ENG": _engines(o, a)
		"BIT": _tests(o, a)
	for k in 3:                                    # keys 13 to 15 under the picture, from the middle to the left
		var x := o.x + 160.0 - 52.0 * k
		var w: String = ["BIT", "ENG", "ARMT"][k]
		if w == s.page:
			draw_rect(Rect2(x - 25, o.y + 296, 50, 21), WHITE * Color(1, 1, 1, a))
			centre(Vector2(x, o.y + 313), w, 17, Color(0, 0.02, 0.02))
		else: centre(Vector2(x, o.y + 313), w, 17, WHITE * Color(1, 1, 1, a))


## The aircraft from above with its eight missiles, the gun's shells and which weapon FIRE sends off.
func _arms(o: Vector2, a: float) -> void:
	var dim := Color(1, 1, 1, a)
	var line := WHITE * Color(1, 1, 1, a * 0.65)
	centre(o + Vector2(160, 24), "ARMAMENT", 20, WHITE * dim)
	var c := o + Vector2(132, 168)
	var half := PackedVector2Array([Vector2(0, -124), Vector2(9, -98), Vector2(13, -62), Vector2(25, -52), Vector2(29, -22), Vector2(100, 34), Vector2(100, 52), Vector2(30, 58), Vector2(32, 78), Vector2(62, 100), Vector2(62, 114), Vector2(24, 108), Vector2(0, 106)])
	for side: float in [-1.0, 1.0]:
		var pts := PackedVector2Array()
		for p in half: pts.append(c + p * Vector2(side, 1))
		draw_polyline(pts, line, 2.0)
	var w := String(s.air["weapon"])
	var sparrows: int = s.air["aim7_left"]
	var winders: int = s.air["aim9_left"]
	for k in 4:                                    # Sparrows along the fuselage's corners, Sidewinders under the wings
		var side := -1.0 if k % 2 == 0 else 1.0
		var back := floorf(k / 2.0)
		_missile(c + Vector2(side * 22.0, -14.0 + 58.0 * back), 34.0, k < sparrows, w == "aim7", a)
		_missile(c + Vector2(side * (56.0 + 15.0 * back), 14.0 + 11.0 * back), 25.0, k < winders, w == "aim9", a)
	var rows := [["aim7", "MRM", sparrows], ["aim9", "SRM", winders], ["gun", "GUN", int(s.air["gun"])]]
	for k in 3:                                    # beside the keys 6 to 8
		var y := o.y + 46.0 + 53.0 * k
		var id: String = rows[k][0]
		var text := "%d %s" % [rows[k][2], rows[k][1]]
		var wide := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var x := o.x + 312.0 - wide
		if id == w:
			draw_rect(Rect2(x - 5, y - 19, wide + 10, 26), GREEN * dim)
			put(Vector2(x, y + 1), text, 20, Color(0, 0.02, 0))
		else: put(Vector2(x, y + 1), text, 20, WHITE * dim)
	var armed: bool = s.no_guns == ""
	put(o + Vector2(8, 46), "ARM" if armed else "SAFE", 22, (GREEN if armed else AMBER) * dim)


func _missile(p: Vector2, long: float, there: bool, picked: bool, a: float) -> void:
	var col := (GREEN if picked else CYAN) * Color(1, 1, 1, a)
	if there:
		draw_line(p - Vector2(0, long * 0.5), p + Vector2(0, long * 0.5), col, 5.0)
		draw_line(p + Vector2(-6, long * 0.4), p + Vector2(6, long * 0.4), col, 3.0)
	else: draw_line(p - Vector2(0, 5), p + Vector2(0, 5), WHITE * Color(1, 1, 1, a * 0.4), 1.5)


func _engines(o: Vector2, a: float) -> void:
	var col := WHITE * Color(1, 1, 1, a)
	centre(o + Vector2(160, 24), "ENGINES", 20, col)
	centre(o + Vector2(86, 58), "L", 22, col)
	centre(o + Vector2(244, 58), "R", 22, col)
	var rows := [["RPM", "rpm", 1.0, "%d"], ["TEMP", "ftitc", 1.0, "%d"], ["FLOW", "ff", 1000.0, "%d"], ["NOZ", "noz", 1.0, "%d"], ["OIL", "oil", 1.0, "%d"]]
	for k in rows.size():
		var y := o.y + 96.0 + 38.0 * k
		centre(Vector2(o.x + 164, y), rows[k][0], 20, CYAN * Color(1, 1, 1, a))
		for e in 2:
			var x := float(s.val.get("%s%d" % [rows[k][1], e + 1], 0.0)) * float(rows[k][2])
			var hot: bool = k == 1 and x > 1000.0
			centre(Vector2(o.x + (86 if e == 0 else 244), y), String(rows[k][3]) % roundi(x), 26, (AMBER if hot else GREEN) * Color(1, 1, 1, a))


func _tests(o: Vector2, a: float) -> void:
	centre(o + Vector2(160, 24), "BUILT-IN TEST", 20, WHITE * Color(1, 1, 1, a))
	var k := 0
	for id: String in ["RDR", "INS", "HUD", "IFF", "TEWS", "CAS", "ADC", "AHRS"]:
		var bad: bool = s.lit.get("BIT_" + id, 0.0) > 0.0
		var y := o.y + 60.0 + 28.0 * k
		put(Vector2(o.x + 60, y), id, 22, CYAN * Color(1, 1, 1, a))
		put(Vector2(o.x + 170, y), "NOT READY" if bad else "GO", 22, (AMBER if bad else GREEN) * Color(1, 1, 1, a))
		k += 1
