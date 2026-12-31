class_name TornadoHud
## What the Tornado writes on the glass: speed upper left, height upper right in a ring of ten dots whose pointer goes
## round once in 1,000 feet, angle of attack at the left edge, climb and descent at the right one, headings along the
## bottom, and in the middle a winged ring that lies where the aircraft goes. The pictures in the crew manual were the
## pattern.

const PX := 512.0
const LINE := 4.5
const THIN := 3.0
const G := GlassHud.GREEN
const SPEED := Vector2(118, 128)
const HEIGHT := Vector2(394, 128)
const DOTS := 42.0                    # the height ring's radius
const SIDE := 178.0                   # the edge scales, right and left of the middle
const HDG := 396.0


static func _txt(c: CanvasItem, font: Font, at: Vector2, t: String, fs: int) -> void:
	var w := font.get_string_size(t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	c.draw_string(font, at + Vector2(-w * 0.5, fs * 0.35), t, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, G)


static func _spot(right: float, up: float) -> Vector2:
	return Vector2(0.5 + right / GlassHud.FOV, 0.5 - (up - GlassHud.TILT) / GlassHud.FOV) * PX


## Where the aircraft goes: the winged ring's place.
static func marker(path: Vector2, m: Dictionary) -> Vector2:
	if m["locked"] or not m["level"]: return _spot(0.0, -10.0 * float(m["datum"]) - 1.0)
	return _spot(clampf(path.x, -5.0, 5.0), clampf(path.y, GlassHud.TILT - 6.0, GlassHud.TILT + 7.0))


static func paint(c: CanvasItem, font: Font, heli: Helicopter, m: Dictionary, path: Vector2) -> void:
	var fm := heli.fm
	if m["test"]:
		for k in 3: c.draw_arc(Vector2(256, 256), 40.0 + 45.0 * k, 0, TAU, 48, G, LINE)
		c.draw_line(Vector2(120, 256), Vector2(392, 256), G, LINE)
		c.draw_line(Vector2(256, 120), Vector2(256, 392), G, LINE)
		return
	var at := marker(path, m)
	# speed
	var kt := fm.airspeed_kt()
	_txt(c, font, SPEED, "%.2f" % (fm.vel.length() / 338.0) if m["mach"] else "%d" % roundi(kt), 42)
	# height in its ring
	var radio: bool = m["radio"] and fm.radar_alt_ft() < 5000.0
	var ft := fm.radar_alt_ft() if radio else maxf(fm.altitude_ft(), 0.0)
	var round_ := roundi(ft / 10.0) * 10
	_txt(c, font, HEIGHT, "%s%d,%03d" % ["R" if radio else "", round_ / 1000, round_ % 1000], 28)
	for k in 10: c.draw_circle(HEIGHT + Vector2.from_angle(k * TAU / 10.0 - PI * 0.5) * DOTS, 2.6, G)
	var hand := Vector2.from_angle(fmod(ft, 1000.0) / 1000.0 * TAU - PI * 0.5)
	c.draw_line(HEIGHT + hand * (DOTS - 16.0), HEIGHT + hand * (DOTS - 4.0), G, LINE)
	if m["tf"]: _txt(c, font, HEIGHT + Vector2(0, 62), "T %d" % int(m["clear"]), 27)
	# angle of attack: a thermometer of five dots from 0 to 25
	var alpha := clampf(4.0 - path.y if kt > 60.0 else 0.0, 0.0, 25.0)
	var x := 256.0 - SIDE
	for k in 6: c.draw_circle(Vector2(x, 330.0 - 24.0 * k), 2.6, G)
	c.draw_line(Vector2(x + 9, 330), Vector2(x + 9, 330.0 - alpha * 4.8), G, LINE)
	# climb: seven dots for 2,000 feet a minute up and down
	x = 256.0 + SIDE
	for k in range(-3, 4): c.draw_circle(Vector2(x, 270.0 - 20.0 * k), 4.0 if k == 0 else 2.6, G)
	var climb := 270.0 - clampf(fm.vertical_speed_fpm() / 2000.0, -1.0, 1.0) * 60.0
	c.draw_line(Vector2(x - 8, climb), Vector2(x - 22, climb), G, LINE)
	c.draw_line(Vector2(x - 8, climb), Vector2(x - 8, 270), G, THIN)
	_headings(c, font, fm.heading_deg(), m)
	if not m["level"]: return
	_ladder(c, font, fm, at.x, m["locked"])
	# the winged ring
	c.draw_arc(at, 9.0, 0, TAU, 24, G, LINE)
	for s: float in [-1.0, 1.0]: c.draw_line(at + Vector2(s * 9, 0), at + Vector2(s * 30, 0), G, LINE)
	if m["locked"]: c.draw_line(at + Vector2(0, -9), at + Vector2(0, -22), G, LINE)
	# the gun cross
	var bore := _spot(0, 0)
	for d: Vector2 in [Vector2(8, 0), Vector2(0, 8)]: c.draw_line(bore - d, bore + d, G, THIN)
	if m["fd"]: _director(c, fm, at, m)
	if m["sight"]:                                            # the standby sight: a plain lit ring, set down by hand
		var p := _spot(0, -rad_to_deg(0.26 * float(m["drop"])))
		c.draw_arc(p, 34.0, 0, TAU, 40, G, THIN)
		c.draw_circle(p, 3.5, G)


## Where to fly: a dot with two lines from the ring to it. With TF it leads over the hills at the height set.
static func _director(c: CanvasItem, fm: HeliFlightModel, at: Vector2, m: Dictionary) -> void:
	var off := wrapf(float(m["steer"]) - fm.heading_deg(), -180.0, 180.0)
	var up := 0.0
	if m["tf"]: up = clampf((float(m["clear"]) - fm.radar_alt_ft()) * 0.012 - fm.vertical_speed_fpm() * 0.0012, -3.0, 4.0)
	var to := at + Vector2(clampf(off * 6.0, -70.0, 70.0), -up * PX / GlassHud.FOV)
	c.draw_circle(to, 5.0, G)
	if to.distance_to(at) > 16.0:
		for s: float in [-1.0, 1.0]: c.draw_line(at + Vector2(s * 30, 0), to, G, THIN)


## Bars every five degrees within 7.5 of the ring: climbing ones solid, diving ones dashed with their minus sign.
static func _ladder(c: CanvasItem, font: Font, fm: HeliFlightModel, x: float, _locked: bool) -> void:
	var pitch := fm.pitch_deg()
	var turn := Transform2D(deg_to_rad(-fm.bank_deg()), Vector2(x, _spot(0, 0).y))
	for deg in range(-90, 95, 5):
		var y := (_spot(0, float(deg) - pitch) - _spot(0, 0)).y
		var mid := turn * Vector2(0, y)
		if mid.y < 150.0 or mid.y > 352.0: continue
		for s: float in [-1.0, 1.0]:
			var a := turn * Vector2(s * 40.0, y)
			var b := turn * Vector2(s * (112.0 if deg == 0 else 82.0), y)
			if deg < 0: c.draw_dashed_line(a, b, G, LINE, 9.0)
			else: c.draw_line(a, b, G, LINE)
			if deg != 0: c.draw_line(a, turn * Vector2(s * 40.0, y + (11.0 if deg > 0 else -11.0)), G, THIN)
		if deg != 0: _txt(c, font, turn * Vector2(100.0, y), str(deg), 23)


## Three numbers move past the line in the middle; the ring under them is the way to go.
static func _headings(c: CanvasItem, font: Font, hdg: float, m: Dictionary) -> void:
	for k in range(-2, 3):
		var mark := roundf(hdg / 10.0) * 10.0 + k * 10.0
		var x := 256.0 + (mark - hdg) * 5.6
		if absf(x - 256.0) > 86.0: continue
		c.draw_circle(Vector2(x, HDG), 2.6, G)
		_txt(c, font, Vector2(x, HDG + 19), "%02d" % (int(fposmod(mark, 360.0)) / 10), 25)
	c.draw_line(Vector2(256, HDG - 7), Vector2(256, HDG - 21), G, LINE)
	if m["mag"]: _txt(c, font, Vector2(148, HDG + 19), "M", 25)
	var off := clampf(wrapf(float(m["steer"]) - hdg, -180.0, 180.0) * 5.6, -84.0, 84.0)
	c.draw_arc(Vector2(256 + off, HDG - 12), 5.0, 0, TAU, 16, G, THIN)
