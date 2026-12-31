class_name TornadoScreens
extends JetScreens
## The Tornado's three displays: the projected map on its round glass, the E-scope with the hills ahead, and the
## warner's scope. The map is a paper one lit from behind, so it has its colours; the other two are green.

const MAP := Rect2(0, 0, 320, 320)
const ES := Rect2(0, 320, 160, 160)
const RWR := Vector2(240, 400)
const INK := Color(0.10, 0.09, 0.08)
const FEET := 3.28084


static func sheet_size() -> Vector2i:
	return Vector2i(640, 480)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 480), Color(0.003, 0.008, 0.005))
	if s == null or heli == null:
		return
	if s.ac and s.at("map_mode") > 0 and s.knob("map_brt") > 0.03: _paper(0.25 + 0.75 * s.knob("map_brt"))
	if s.ac and s.at("es_mode") > 0 and s.knob("es_brt") > 0.03: _escope(GREEN * Color(1, 1, 1, 0.3 + 0.7 * s.knob("es_brt")))
	if s.rwr_t > 0.0: threats(RWR, 60.0, 24, GREEN, not s.rwr_on or s.held("rw_test"), s.held("rw_hdf"))


## The moving map. T turns it with the track, R and SL keep north up, PP too with our place in the middle.
func _paper(a: float) -> void:
	var own := MAP.get_center()
	var paper := Color(0.80, 0.77, 0.62) * a
	paper.a = 1.0
	draw_rect(MAP, paper)
	if s.is_at("map_pl", "PL TEST"):
		for k in 8: draw_rect(Rect2(own.x - 120 + 30 * k, own.y - 40, 30, 80), Color.from_hsv(k / 8.0, 0.7, 0.8 * a))
		return
	var fm := heli.fm
	var turn := deg_to_rad(fm.heading_deg()) if s.is_at("map_mode", "T") else 0.0
	var px: float = 150.0 / (s.map_km() * 1000.0)
	var me := Vector2(fm.pos.x, fm.pos.z)
	var clip := MAP.grow(-2.0)
	var to_px := func(p: Vector2) -> Vector2: return own + (p - me).rotated(-turn) * px
	# the grid of the sheet
	var step := 5000.0 if s.map_km() > 8.0 else 2000.0
	var far: float = 1.5 * s.map_km() * 1000.0
	var grid := Color(0.45, 0.50, 0.62) * a
	for k in range(ceili((me.x - far) / step), floori((me.x + far) / step) + 1): _ink(to_px.call(Vector2(k * step, me.y - far)), to_px.call(Vector2(k * step, me.y + far)), clip, grid, 1.0)
	for k in range(ceili((me.y - far) / step), floori((me.y + far) / step) + 1): _ink(to_px.call(Vector2(me.x - far, k * step)), to_px.call(Vector2(me.x + far, k * step)), clip, grid, 1.0)
	for road: Array in MapLayout.ROADS:
		for k in range(1, road.size()):
			_ink(to_px.call(road[k - 1]), to_px.call(road[k]), clip, Color(0.72, 0.22, 0.14) * a, 3.0)
	for v in MapLayout.VILLAGES:
		var p: Vector2 = to_px.call(v["center"])
		if not clip.has_point(p): continue
		var big := clampf(px * 260.0, 2.5, 12.0)
		for k in 5: draw_rect(Rect2(p + Vector2.from_angle(k * 2.4) * big * 0.8 - Vector2(big, big) * 0.4, Vector2(big, big) * 0.9), Color(Color(0.42, 0.30, 0.30) * a, 1.0))
		if s.map_km() < 6.0 and clip.has_point(p + Vector2(60, 0)): put(p + Vector2(10, 5), String(v["name"]).to_upper(), 14, INK)
	for k in MapLayout.LANDING_ZONES.size():
		var p: Vector2 = to_px.call(MapLayout.LANDING_ZONES[k]["center"])
		if clip.has_point(p): draw_arc(p, 7.0, 0, TAU, 18, Color(0.10, 0.18, 0.55) * a, 2.5)
	var home: Vector2 = to_px.call(MapLayout.FOB)
	if clip.has_point(home):
		draw_circle(home, 9.0, Color(0.12, 0.25, 0.60) * a)
		draw_line(home + Vector2(-14, 8).rotated(-turn), home + Vector2(14, -8).rotated(-turn), Color(0.12, 0.25, 0.60) * a, 4.0)
	var goal: Vector3 = s.goal()
	_ink(own, to_px.call(Vector2(goal.x, goal.z)), clip, INK, 2.5)
	# our place: a ring and the line of our track, engraved in the glass
	var ahead := Vector2(0, -1).rotated(deg_to_rad(fm.heading_deg()) - turn)
	draw_arc(own, 9.0, 0, TAU, 24, INK, 3.0)
	draw_line(own + ahead * 9.0, own + ahead * 140.0, INK, 2.5)


func _ink(a: Vector2, b: Vector2, clip: Rect2, col: Color, wide: float) -> void:
	var hit := clip_line(a, b, clip)
	if hit.size() == 2: draw_line(hit[0], hit[1], Color(col, 1.0), wide)


## The E-scope: to the right is farther ahead, up is higher over the line of flight. The bright curve is the ground
## clearance set at the autopilot panel; hills that come through it want a climb.
func _escope(col: Color) -> void:
	var o := ES.position
	var faint := col * Color(1, 1, 1, 0.4)
	if s.is_at("es_mode", "TEST"):
		for k in 6: draw_line(o + Vector2(20 + 24 * k, 24), o + Vector2(20 + 24 * k, 136), col, 2.0)
		return
	if s.is_at("es_mode", "RPTR"):
		draw_set_transform(o + Vector2(0, 0), 0.0, Vector2.ONE * 0.5)
		radar(Rect2(0, 0, 320, 320), 20.0, col, "" if s.tf_t >= TornadoSystems.WARM else "WARM UP", true)
		draw_set_transform(Vector2.ZERO)
		return
	if not s.tf_on():
		centre(ES.get_center() + Vector2(0, 6), "STBY" if s.tf_t >= TornadoSystems.WARM else "WARM UP", 20, col)
		return
	var fm := heli.fm
	var x := func(km: float) -> float: return o.x + 14.0 + 132.0 * sqrt(km / 10.0)
	var y := func(deg: float) -> float: return clampf(o.y + 66.0 - deg * 5.4, o.y + 14.0, o.y + 146.0)
	for km: float in [1.0, 2.5, 5.0, 10.0]: draw_line(Vector2(x.call(km), o.y + 140), Vector2(x.call(km), o.y + 147), faint, 2.0)
	draw_line(Vector2(o.x + 10, y.call(0.0)), Vector2(o.x + 150, y.call(0.0)), faint, 1.0)
	var line := PackedVector2Array()
	var clear: float = s.clearance() / FEET
	for k in range(1, 19):
		var km := 10.0 * (k / 18.0) * (k / 18.0) + 0.15
		line.append(Vector2(x.call(km), y.call(-rad_to_deg(atan2(clear, km * 1000.0)))))
	draw_polyline(line, col, 2.5)
	# the ground straight ahead, as the beam finds it
	var way := Vector3(fm.vel.x, 0, fm.vel.z)
	if way.length() < 5.0: way = -fm.basis.z * Vector3(1, 0, 1)
	way = way.normalized()
	for k in range(1, 27):
		var km := 10.0 * (k / 26.0) * (k / 26.0) + 0.1
		var p := fm.pos + way * km * 1000.0
		var up := float(fm.ground_height.call(p)) - fm.pos.y
		var at := Vector2(x.call(km), y.call(rad_to_deg(atan2(up, km * 1000.0))))
		draw_line(at, at + Vector2(0, 7), col, 4.0)
