class_name Su24Hud
## What the Su-24M writes on the glass (ППВ): the little aeroplane banks in the middle while the horizon stays level, speed
## in km/h at the left, metres at the right with a Р for the radar altimeter, headings along the top, and a ring to fly
## to. With МВ the ring leads over the hills. СЕТКА is the fixed sight for when the computer is out.

const PX := 512.0
const LINE := 4.5
const THIN := 3.0
const MIDDLE := Vector2(256, 256)
const PITCH := 6.0                    # px for a degree
const G := GlassHud.GREEN
## The outer corners of what it writes: headings, speed and height, climb scale, the lowest line.
const CORNERS: Array[Vector2] = [Vector2(172, 68), Vector2(340, 68), Vector2(62, 112), Vector2(62, 150), Vector2(446, 112), Vector2(446, 316), Vector2(62, 396), Vector2(458, 396)]


static func _txt(c: CanvasItem, font: Font, at: Vector2, t: String, fs: int) -> void:
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	c.draw_string(font, at + Vector2(-w * 0.5, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, G)


static func paint(c: CanvasItem, font: Font, heli: Helicopter, m: Dictionary) -> void:
	var fm := heli.fm
	if m["test"]:
		c.draw_rect(Rect2(MIDDLE - Vector2(120, 110), Vector2(240, 220)), G, false, LINE)
		for k in 3: c.draw_arc(MIDDLE, 26.0 + 34.0 * k, 0, TAU, 40, G, LINE)
		c.draw_line(MIDDLE - Vector2(120, 0), MIDDLE + Vector2(120, 0), G, LINE)
		c.draw_line(MIDDLE - Vector2(0, 110), MIDDLE + Vector2(0, 110), G, LINE)
		return
	if m["grid"]:
		var at := Vector2(256, 150)
		c.draw_line(at, at + Vector2(0, 220), G, THIN)
		for k in range(0, 6): c.draw_line(at + Vector2(-26 + 3 * k, 44 * k), at + Vector2(26 - 3 * k, 44 * k), G, THIN)
		c.draw_arc(at + Vector2(0, 88), 66.0, 0, TAU, 44, G, THIN)
		return
	var hdg := fm.heading_deg()
	_txt(c, font, Vector2(108, 132), str(roundi(fm.airspeed_kt() * 1.852)), 42)
	var agl := fm.radar_alt_ft() / 3.28084
	var low := agl < 1500.0
	_txt(c, font, Vector2(400, 132), str(roundi(agl) if low else roundi(fm.altitude_ft() / 32.8084) * 10), 42)
	if low: _txt(c, font, Vector2(400, 164), "Р", 26)
	if m["low"]: _txt(c, font, Vector2(400, 380), "МВ %d" % int(m["clear"]), 28)
	_headings(c, font, hdg, float(m["steer"]))
	# climb and descent beside the height: 60 m/s to each end
	for k in range(-2, 3): c.draw_line(Vector2(430, 260 - 28 * k), Vector2(440 if k != 0 else 446, 260 - 28 * k), G, THIN)
	var vs := 260.0 - clampf(fm.vertical_speed_fpm() * 0.00508 / 60.0, -1.0, 1.0) * 56.0
	c.draw_polyline(PackedVector2Array([Vector2(412, vs - 7), Vector2(425, vs), Vector2(412, vs + 7)]), G, THIN)
	if not m["level"]: return
	if m["hills"]: _hills(c, fm)
	var pitch := fm.pitch_deg()
	var y := MIDDLE.y + clampf(pitch * PITCH, -92.0, 92.0)
	for s: float in [-1.0, 1.0]: c.draw_line(Vector2(256 + s * 86, y), Vector2(256 + s * 124, y), G, LINE)
	_txt(c, font, Vector2(104, clampf(y, 176.0, 346.0)), "%d" % roundi(pitch), 28)
	var turn := Transform2D(deg_to_rad(fm.bank_deg()), MIDDLE)
	for s: float in [-1.0, 1.0]:
		c.draw_line(turn * Vector2(s * 18, 0), turn * Vector2(s * 70, 0), G, LINE)
		c.draw_line(turn * Vector2(s * 40, 0), turn * Vector2(s * 52, 9), G, LINE)
	c.draw_line(turn * Vector2(0, -15), turn * Vector2(0, -34), G, LINE)
	for deg: int in [-60, -30, 30, 60]:                       # bank marks under it
		var d := Vector2.from_angle(PI * 0.5 + deg_to_rad(deg))
		c.draw_line(MIDDLE + d * 84.0, MIDDLE + d * 94.0, G, THIN)
	# the ring to fly to
	var off := Vector2(float(m["steer"]) * 66.0, 0.0)
	if m["low"] or m["landing"]: off.y = -float(m["gs"]) * 58.0
	c.draw_arc(MIDDLE + off, 12.0, 0, TAU, 30, G, LINE)
	# below: how far it is, or the seconds until a bomb lands
	var t := float(m["time"])
	if String(heli.weapons.current()) == "bomb" and heli.bombs.left > 0 and m["armed"] and t > 0.0: _txt(c, font, Vector2(112, 380), "%d С" % roundi(t), 30)
	else: _txt(c, font, Vector2(112, 380), "%.1f" % float(m["km"]) if float(m["km"]) < 100.0 else str(roundi(m["km"])), 30)


static func _headings(c: CanvasItem, font: Font, hdg: float, steer: float) -> void:
	for k in range(-3, 4):
		var mark := roundf(hdg / 5.0) * 5.0 + k * 5.0
		var x := 256.0 + (mark - hdg) * 7.6
		if absf(x - 256.0) > 82.0: continue
		var big := int(roundf(mark)) % 10 == 0
		c.draw_line(Vector2(x, 106), Vector2(x, 97 if big else 101), G, THIN)
		if big: _txt(c, font, Vector2(x, 82), "%02d" % (int(fposmod(mark, 360.0)) / 10), 26)
	c.draw_polyline(PackedVector2Array([Vector2(249, 121), Vector2(256, 110), Vector2(263, 121)]), G, THIN)
	c.draw_line(Vector2(256 + steer * 80.0, 108), Vector2(256 + steer * 80.0, 122), G, LINE)


## РПО: the outline of the hills one to eight kilometres ahead, over the horizon line.
static func _hills(c: CanvasItem, fm: HeliFlightModel) -> void:
	var line := PackedVector2Array()
	var yaw := deg_to_rad(fm.heading_deg())
	for k in range(-6, 7):
		var a := yaw + deg_to_rad(k * 1.6)
		var top := -90.0
		for km: float in [1.0, 2.0, 3.5, 5.5, 8.0]:
			var p := fm.pos + Vector3(sin(a), 0, -cos(a)) * km * 1000.0
			top = maxf(top, rad_to_deg(atan2(float(fm.ground_height.call(p)) - fm.pos.y, km * 1000.0)))
		line.append(Vector2(256 + k * 14, clampf(MIDDLE.y + (fm.pitch_deg() - top) * PITCH, 150.0, 356.0)))
	c.draw_polyline(line, G, THIN)
