class_name MiG29Hud
## What the MiG-29 writes on the glass (ИЛС-31), and once more on the head-down display (ИПВ). The Soviet way: a little
## aeroplane banks in the middle while the horizon stays level, speed in km/h upper left with a mark for speeding up,
## metres upper right, headings along the top, a ring to fly to. The pictures in the DCS manual were the pattern.

const PX := 512.0
const LINE := 4.5
const MIDDLE := Vector2(256, 262)
const PITCH := 5.0                    # px for a degree
const G := GlassHud.GREEN

static var _speed := 0.0              # km/h, smoothed, for the marks under the numbers
static var _trend := 0.0


static func _txt(c: CanvasItem, font: Font, at: Vector2, t: String, fs: int) -> void:
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	c.draw_string(font, at + Vector2(-w * 0.5, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, G)


static func paint(c: CanvasItem, font: Font, heli: Helicopter, m: Dictionary) -> void:
	var fm := heli.fm
	var ring := func(at: Vector2, r: float) -> void: c.draw_arc(at, r, 0, TAU, 40, G, LINE)
	if m["test"]:                                             # the test picture: a grid of rings
		for k in 4: ring.call(MIDDLE, 30.0 + 34.0 * k)
		c.draw_line(MIDDLE - Vector2(140, 0), MIDDLE + Vector2(140, 0), G, LINE)
		c.draw_line(MIDDLE - Vector2(0, 140), MIDDLE + Vector2(0, 140), G, LINE)
		return
	if m["grid"]:                                             # СЕТКА: the fixed sight, when the computer is out
		var at := Vector2(256, 128)
		ring.call(at + Vector2(0, 60), 60.0)
		for k in range(1, 6): c.draw_line(at + Vector2(-14, 40 * k), at + Vector2(14, 40 * k), G, 3.0)
		c.draw_line(at, at + Vector2(0, 220), G, 3.0)
		return
	var kmh := fm.airspeed_kt() * 1.852
	_trend = lerpf(_trend, clampf((kmh - _speed) * 1.2, -1.0, 1.0), 0.15)
	_speed = lerpf(_speed, kmh, 0.25)
	_txt(c, font, Vector2(106, 106), str(roundi(kmh)), 42)
	_trend_mark(c, 106.0, _trend)
	var up := fm.radar_alt_ft() / 3.28084
	var low := up < 1500.0
	var high := fm.altitude_ft() / 3.28084
	_txt(c, font, Vector2(404, 106), ("%d" % roundi(up) if low else "%d" % (roundi(high / 10.0) * 10)), 42)
	if low: _txt(c, font, Vector2(456, 134), "Р", 28)
	_trend_mark(c, 404.0, clampf(fm.vertical_speed_fpm() / 6000.0, -1.0, 1.0))
	_headings(c, font, fm.heading_deg())
	if not m["level"]: return
	# the horizon goes up and down, the aeroplane banks
	var pitch := fm.pitch_deg()
	var y := MIDDLE.y + clampf(pitch * PITCH, -118.0, 118.0)
	for s: float in [-1.0, 1.0]: c.draw_line(Vector2(256 + s * 88, y), Vector2(256 + s * 128, y), G, LINE)
	_txt(c, font, Vector2(414, clampf(y, 170.0, 356.0)), "%d" % roundi(pitch), 30)
	var turn := Transform2D(deg_to_rad(fm.bank_deg()), MIDDLE)
	for s: float in [-1.0, 1.0]:
		c.draw_line(turn * Vector2(s * 16, 0), turn * Vector2(s * 72, 0), G, LINE)
		c.draw_line(turn * Vector2(s * 72, 0), turn * Vector2(s * 72, 9), G, LINE)
		c.draw_line(Vector2(256 + s * 76, MIDDLE.y), Vector2(256 + s * 84, MIDDLE.y), G, 3.0)      # wings level is here
	c.draw_line(turn * Vector2(0, -16), turn * Vector2(0, -38), G, LINE)
	var w := heli.weapons
	var far := w.distance() / 1000.0
	var fights: bool = not String(m["mode"]) in ["НАВ", "ПОС"]
	# the ring to fly to
	var off := Vector2(float(m["steer"]) * 74.0, clampf(-float(m["gs"]) * 60.0, -60.0, 60.0) if m["landing"] else 0.0)
	if fights: c.draw_circle(MIDDLE, 4.0, G)
	else: ring.call(MIDDLE + off, 13.0)
	# below: the mode's word, how far it is, what hangs ready
	_txt(c, font, Vector2(104, 402), String(m["mode"]), 34)
	if fights:
		_range(c, font, far, {"r27": 50.0, "r60": 10.0}.get(w.current(), 2.0))
		_txt(c, font, Vector2(408, 402), "%d %s" % [w.left(), {"r27": "Р27", "r60": "Р60", "gun": "ПУ"}.get(w.current(), "")], 32)
		if m["armed"]: c.draw_line(Vector2(76, 424), Vector2(132, 424), G, LINE)       # ГЛАВН is on: a bar under the mode
	else: _txt(c, font, Vector2(256, 418), "%.1f" % minf(float(m["km"]), 999.0) if float(m["km"]) < 100.0 else "%d" % roundi(minf(float(m["km"]), 999.0)), 36)


## A bar with a pointer that moves off its middle: getting faster (to the right), or climbing.
static func _trend_mark(c: CanvasItem, x: float, to: float) -> void:
	c.draw_line(Vector2(x - 34, 136), Vector2(x + 34, 136), G, 3.0)
	var p := Vector2(x + 32.0 * to, 139)
	c.draw_polyline(PackedVector2Array([p, p + Vector2(-7, 11), p + Vector2(7, 11), p]), G, 3.0)


static func _headings(c: CanvasItem, font: Font, hdg: float) -> void:
	for k in range(-3, 4):
		var mark := roundf(hdg / 5.0) * 5.0 + k * 5.0
		var x := 256.0 + (mark - hdg) * 6.2
		if absf(x - 256.0) > 80.0: continue
		var big := is_zero_approx(fposmod(mark, 10.0))
		c.draw_line(Vector2(x, 78), Vector2(x, 90 if big else 84), G, 3.0)
		if big: _txt(c, font, Vector2(x, 62), "%02d" % (int(fposmod(mark, 360.0)) / 10), 28)
	c.draw_polyline(PackedVector2Array([Vector2(249, 105), Vector2(256, 94), Vector2(263, 105)]), G, LINE)


## The distance scale at the left with the target's arrow, and a tick where the weapon begins to reach.
static func _range(c: CanvasItem, font: Font, km: float, reach: float) -> void:
	var top := 176.0
	var foot := 366.0
	var x := 92.0
	var full := reach * 1.5
	c.draw_line(Vector2(x, top), Vector2(x, foot), G, 3.0)
	for k in 4: c.draw_line(Vector2(x - 10, lerpf(foot, top, k / 3.0)), Vector2(x, lerpf(foot, top, k / 3.0)), G, 3.0)
	c.draw_line(Vector2(x, lerpf(foot, top, 2.0 / 3.0)), Vector2(x + 16, lerpf(foot, top, 2.0 / 3.0)), G, LINE)
	if km <= 0.0: return
	var p := Vector2(x + 4, lerpf(foot, top, clampf(km / full, 0.0, 1.0)))
	c.draw_polyline(PackedVector2Array([p + Vector2(14, -8), p, p + Vector2(14, 8)]), G, LINE)
	_txt(c, font, p + Vector2(42, 0), "%.1f" % km if km < 10.0 else "%d" % roundi(km), 26)
