class_name Ah64Screens
extends PitScreens.Painter
## The two pictures in the AH-64A's rear cockpit: the video display unit, which repeats the pilot's
## or the gunner's sensor with the flight symbols over it, and the round radar warning scope. Their
## places on the sheet are the regions in tools/pits/ah64_layout.py.

const GREEN := Color(0.35, 1.0, 0.45)
const VDU := Rect2(0, 0, 500, 486)
const RWR := Rect2(500, 0, 268, 268)
const RWR_KM := 8.0
const WIDE := 40.0                        # degrees the night sensor sees across
const NARROW := 6.0                       # and the gunner's telescope

var s: Ah64Systems
var _ink := GREEN
var _light := 1.0
var _black_hot := false


static func sheet_size() -> Vector2i:
	return Vector2i(768, 576)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 768, 576), Color(0.004, 0.010, 0.007))
	if s == null or heli == null:
		return
	_scope()
	if not s.ac or not s.cb("cb_vdu") or s.is_at("vdu", "OFF"):
		return
	_light = lerpf(0.12, 1.0, s.knob("vdu_brt"))
	_ink = GREEN * lerpf(0.4, 1.0, s.knob("sym_brt")) * _light
	_black_hot = s.black_hot
	match s.at("vdu"):
		1: _test()
		2: _pilot()
		3: _gunner()


func _grey(x: float) -> Color:                # the tube is green: a brightness becomes a colour
	var q := clampf((x - 0.5) * lerpf(0.5, 1.5, s.knob("vdu_ctrs")) + 0.5, 0.0, 1.0)
	if _black_hot: q = 1.0 - q
	return Color(0.16 * q, 0.62 * q + 0.02, 0.24 * q) * _light


func _test() -> void:
	for k in 8:
		draw_rect(Rect2(VDU.position + Vector2(k * 62.5, 0), Vector2(62.5, 330)), _grey(k / 7.0))
	for k in 24: draw_line(Vector2(20 + k * 20, 340), Vector2(20 + k * 20, 400), _ink, 1.0 + (k % 4))
	draw_arc(VDU.get_center(), 200, 0, TAU, 60, _ink, 2.0)
	centre(Vector2(250, 446), "VDU TEST", 34, _ink)


## Degrees from the nose (right, up) to a place on the picture, for a camera that rolls with the aircraft.
func _on_glass(right: float, up: float, fov: float) -> Vector2:
	var roll := deg_to_rad(float(s.air["bank"]) + (s.knob("vdu_roll") - 0.5) * 20.0)
	return VDU.get_center() + Vector2(right, -up).rotated(-roll) * VDU.size.x / fov


## The heat picture: a cool sky, warmer ground, and what is hot glows in it.
func _heat(fov: float, look: Vector2) -> void:
	var gain := lerpf(0.7, 1.3, s.knob("flir_gain"))
	var level := (s.knob("flir_lvl") - 0.5) * 0.4
	draw_rect(VDU, _grey(0.10 + level))
	var frame := PackedVector2Array([VDU.position, Vector2(VDU.end.x, VDU.position.y), VDU.end, Vector2(VDU.position.x, VDU.end.y)])
	var pitch := float(s.air["pitch"]) + look.y
	for k in 5:                                     # bands of ground, lighter as they come near
		var top: float = -pitch - float([0.0, 0.03, 0.08, 0.2, 0.42][k]) * fov
		var a := _on_glass(-fov * 2.0, top, fov); var b := _on_glass(fov * 2.0, top, fov); var c := _on_glass(fov * 2.0, top - fov * 4.0, fov); var d := _on_glass(-fov * 2.0, top - fov * 4.0, fov)
		for poly: PackedVector2Array in Geometry2D.intersect_polygons(frame, PackedVector2Array([a, b, c, d])):
			draw_colored_polygon(poly, _grey((0.30 + 0.055 * k) * gain + level))
	var src := heli._contact_source
	if not src.is_valid():
		return
	for ct: Dictionary in src.call(heli.fm.pos, 4000.0):
		var p := _angles(ct["pos"])
		var at := _on_glass(p.x - look.x, p.y - pitch, fov)
		var big := clampf(rad_to_deg(7.0 / maxf(p.z, 20.0)) * VDU.size.x / fov, 4.0, 150.0)
		if VDU.grow(-big * 0.6 - 2.0).has_point(at):
			draw_rect(Rect2(at - Vector2(big, big * 0.55) * 0.5, Vector2(big, big * 0.55)), _grey(0.95 * gain))
			draw_rect(Rect2(at - Vector2(big * 0.22, big * 0.55), Vector2(big * 0.44, big * 0.3)), _grey(0.75 * gain))


## Degrees right of the nose, degrees above the horizon, metres away.
func _angles(p: Vector3) -> Vector3:
	var d := p - heli.fm.pos
	var flat := Vector2(d.x, d.z).length()
	return Vector3(wrapf(rad_to_deg(atan2(d.x, -d.z)) - float(s.air["hdg"]), -180.0, 180.0), rad_to_deg(atan2(d.y, maxf(flat, 1.0))), d.length())


func _right(at: Vector2, w: String, fs: int) -> void:
	put(at - Vector2(font.get_string_size(w, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x, 0), w, fs, _ink)


## The heading scale along the top, with the way to the base under it.
func _heading() -> void:
	var hdg := float(s.air["hdg"])
	for k in range(-9, 10):
		var deg := (roundf(hdg / 10.0) + k) * 10.0
		var x := 250.0 + (deg - hdg) * 1.8
		if absf(x - 250.0) > 160.0: continue
		var mark := posmod(int(deg), 360)
		draw_line(Vector2(x, 44), Vector2(x, 56 if mark % 30 == 0 else 51), _ink, 2.0)
		if mark % 30 == 0 and absf(x - 250.0) > 34.0: centre(Vector2(x, 38), {0: "N", 90: "E", 180: "S", 270: "W"}.get(mark, str(mark / 10)), 22, _ink)
	centre(Vector2(250, 36), "%03d" % (roundi(hdg) % 360), 28, _ink)
	draw_line(Vector2(250, 44), Vector2(250, 60), _ink, 3.0)
	var off := clampf(wrapf(float(s.to_place(s.air["base"])[0]) - hdg, -180.0, 180.0), -88.0, 88.0)
	var x := 250.0 + off * 1.8
	draw_polyline(PackedVector2Array([Vector2(x - 8, 74), Vector2(x, 62), Vector2(x + 8, 74)]), _ink, 2.0)


## The symbols the pilot also has in his helmet: figure 4-12 of the manual.
func _symbols() -> void:
	var a := s.air
	_heading()
	put(Vector2(26, 92), "%d%%" % roundi(maxf(s.val.get("tq1", 0.0), s.val.get("tq2", 0.0))), 32, _ink)
	put(Vector2(26, 254), str(roundi(float(a["ias"]))), 34, _ink)
	if s.at("lo_set") > 0 and float(a["agl"]) < 1500.0: _right(Vector2(424, 254), str(roundi(float(a["agl"]))), 34)
	# height above the ground as a column, the rate of climb as an arrow beside its scale
	draw_line(Vector2(474, 143), Vector2(474, 343), _ink, 1.5)
	for k in 5: draw_line(Vector2(464, 343 - k * 50), Vector2(474, 343 - k * 50), _ink, 2.0)
	if float(a["agl"]) < 200.0: draw_rect(Rect2(477, 343.0 - float(a["agl"]), 8, float(a["agl"])), _ink)
	var up := 243.0 - clampf(float(a["fpm"]) / 1000.0, -1.0, 1.0) * 100.0
	draw_colored_polygon(PackedVector2Array([Vector2(462, up), Vector2(448, up - 8), Vector2(448, up + 8)]), _ink)
	# line of sight, horizon
	var mid := VDU.get_center()
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]: draw_line(mid + d * 9, mid + d * 28, _ink, 2.5)
	var roll := -deg_to_rad(float(a["bank"]) + (s.knob("vdu_roll") - 0.5) * 20.0)
	var lift := clampf(float(a["pitch"]) + (s.knob("vdu_pitch") - 0.5) * 20.0, -14.0, 14.0) * 12.0
	for side: float in [-1.0, 1.0]:
		for k in 3:
			var p := Vector2(side * (62 + k * 30), lift).rotated(roll)
			draw_line(mid + p, mid + p + Vector2(side * 20, 0).rotated(roll), _ink, 2.5)
	# which way it drifts, and what the stick asks for
	var v := Vector2(heli.fm.vel.x, heli.fm.vel.z).rotated(-deg_to_rad(float(a["hdg"])))
	var tip := (v * (18.0 if v.length() < 7.0 else 2.2)).limit_length(150.0)
	draw_line(mid, mid + tip, _ink, 3.0)
	draw_arc(mid + tip + Vector2(sin(deg_to_rad(float(a["bank"]))), sin(deg_to_rad(float(a["pitch"])))) * 90.0, 8, 0, TAU, 16, _ink, 2.0)
	# slip
	draw_line(Vector2(232, 456), Vector2(232, 474), _ink, 2.0); draw_line(Vector2(268, 456), Vector2(268, 474), _ink, 2.0)
	draw_circle(Vector2(250.0 + clampf(float(a["slip"]), -1.0, 1.0) * 60.0, 465), 7.0, _ink)


func _pilot() -> void:
	if s.flir >= 8.0: _heat(WIDE, Vector2.ZERO)
	_symbols()
	var words := ""
	if s.flir > 0.0 and s.flir < 8.0: words = "PNVS COOLING"
	elif s.flir <= 0.0: words = "PNVS OFF"
	elif s.no_rockets == "" and s.on("msl"): words = "ARMED"
	put(Vector2(26, 440), words, 22, _ink)
	_right(Vector2(474, 440), "RKT %d" % int(s.air.get("rockets", 0)), 22)


## Over the gunner's shoulder: his telescope on the nearest thing ahead.
func _gunner() -> void:
	var best := Vector3(0, 0, INF)
	var src := heli._contact_source
	if src.is_valid():
		for ct: Dictionary in src.call(heli.fm.pos, 4000.0):
			var p := _angles(ct["pos"])
			if absf(p.x) < 60.0 and p.z < best.z: best = p
	var found := best.z != INF
	_heat(NARROW, Vector2(best.x, best.y - float(s.air["pitch"])) if found else Vector2(0, -4))
	var mid := VDU.get_center()
	for d: Vector2 in [Vector2.LEFT, Vector2.RIGHT, Vector2.UP, Vector2.DOWN]: draw_line(mid + d * 16, mid + d * 90, _ink, 2.0)
	for q: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		var c := mid + q * Vector2(170, 130)
		draw_line(c, c - Vector2(q.x * 34, 0), _ink, 2.5); draw_line(c, c - Vector2(0, q.y * 34), _ink, 2.5)
	_heading()
	put(Vector2(26, 440), "TADS FLIR", 22, _ink)
	_right(Vector2(474, 440), "%04d M" % (roundi(best.z / 10.0) * 10) if found else "---- M", 26)
	centre(Vector2(250, 470), "BRG %03d" % posmod(roundi(best.x + float(s.air["hdg"])), 360) if found else "SEARCHING", 22, _ink)


## What points a radar at you, and from where.
func _scope() -> void:
	if not (s.dc and s.on("rwr_pwr") and s.cb("cb_rdrwarn")):
		return
	var c := RWR.get_center()
	var g := GREEN * 0.9
	for k in 12:
		var d := Vector2.from_angle(k * TAU / 12.0)
		draw_line(c + d * 104, c + d * (120 if k % 3 == 0 else 112), g, 2.0)
	draw_line(c + Vector2(-8, 0), c + Vector2(8, 0), g, 2.0)
	draw_line(c + Vector2(0, -8), c + Vector2(0, 8), g, 2.0)
	if s.held("rwr_test"):
		for k in 4: centre(c + Vector2.from_angle(k * PI * 0.5 + PI * 0.25) * 62.0 + Vector2(0, 9), str(k + 1), 28, g)
		return
	var src := heli._contact_source
	if src.is_valid():
		for ct: Dictionary in src.call(heli.fm.pos, RWR_KM * 1000.0):
			var node: Object = ct["node"]
			var guns := node is VehicleBrain and (node as VehicleBrain).has_radar()
			if not guns and (not ct["air"] or s.on("rwr_dscrm")): continue
			var to := s.to_place(ct["pos"])
			var b := deg_to_rad(float(to[0]) - float(s.air["hdg"]))
			centre(c + Vector2(sin(b), -cos(b)) * (28.0 + 66.0 * clampf(float(to[1]) / (RWR_KM * 1000.0), 0.0, 1.0)) + Vector2(0, 9), "23" if guns else "H", 26, g)
	if s.air["missile"] and fmod(s.t, 0.4) < 0.25: centre(c + Vector2(0, 74), "MISSILE", 26, g)
