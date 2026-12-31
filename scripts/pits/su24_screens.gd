class_name Su24Screens
extends JetScreens
## The Su-24M's two tubes at the navigator's place: the grey television picture of the Кайра-24 camera under the nose, and
## the yellow-green map the Орион-А radar paints of the ground ahead.

const TV := Rect2(0, 0, 368, 240)
const RADAR := Rect2(0, 240, 308, 240)
const YELLOW := Color(0.82, 1.0, 0.30)
const LOOK := 36.0                        # degrees the antenna sweeps to each side
const CELLS := 18

var _cam := Transform3D()
var _zoom := 400.0


static func sheet_size() -> Vector2i:
	return Vector2i(640, 480)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 480), Color(0.004, 0.007, 0.006))
	if s == null or heli == null:
		return
	if s.tv_t > 0.0 and s.knob("tv_brt") > 0.03: _camera()
	draw_rect(Rect2(0, 240, 368, 240), Color(0.004, 0.007, 0.006))      # what the camera drew over its lower edge goes
	if s.radar_t > 0.0 and s.knob("rdr_brt") > 0.03: _map()
	# what ran over the edge of a tube goes
	draw_rect(Rect2(368, 0, 272, 480), Color.BLACK)
	draw_rect(Rect2(308, 240, 332, 240), Color.BLACK)


func _grey(x: float) -> Color:
	x = clampf((x - 0.5) * (0.6 + 0.9 * s.knob("tv_con")) + 0.5, 0.03, 1.0)
	if s.held("tv_neg"): x = 1.03 - x
	x *= 0.25 + 0.75 * s.knob("tv_brt")
	return Color(x * 0.93, x, x * 0.97)


## A place on the ground as the camera sees it, or INF behind it.
func _see(p: Vector3) -> Vector2:
	var d := _cam.affine_inverse() * p
	return Vector2(TV.get_center().x + d.x / -d.z * _zoom, TV.get_center().y - d.y / -d.z * _zoom) if d.z < -20.0 else Vector2.INF


func _camera() -> void:
	var fm := heli.fm
	var white := _grey(1.0)
	if s.tv_t < Su24Systems.SPO_WARM:
		for k in 24: draw_rect(Rect2(0, k * 10, 368, 5), _grey(0.12 + 0.2 * fmod(k * 0.37 + s.t, 1.0)))
		return
	# it looks where a bomb would fall, else at the ground ahead
	var spot := Vector3.INF
	if heli.weapons.current() == "bomb" and heli.bombs.left > 0 and not s.air["on_ground"]: spot = heli.bombs.impact_point()
	var ahead := (-fm.basis.z * Vector3(1, 0, 1)).normalized()
	var up := maxf(fm.pos.y - float(fm.ground_height.call(fm.pos)), 2.0)
	if spot == Vector3.INF:
		spot = fm.pos + ahead * clampf(up * 5.0, 260.0, 6000.0)
		spot.y = fm.ground_height.call(spot)
	var eye := fm.pos + Vector3(0, 1.0 if s.air["on_ground"] else 0.0, 0)
	if eye.distance_to(spot) < 30.0: return
	_cam = Transform3D(Basis.looking_at(spot - eye), eye)
	var far := eye.distance_to(spot)
	_zoom = 184.0 / tan(deg_to_rad(4.0 if s.held("tv_zoom") else 11.0))
	draw_rect(TV, _grey(0.78))                                 # haze over the horizon
	# the ground in patches, farthest first
	var side := ahead.cross(Vector3.UP)
	var wide := 184.0 / _zoom * far
	var deep := minf(wide * 1.5 * far / maxf(up, far * 0.12), far * 0.85)
	var row := PackedVector2Array()
	var tones := PackedColorArray()
	for j in range(CELLS + 1):
		var f := 1.0 - 2.0 * j / CELLS                          # 1 far, -1 near
		var along := deep * (f * 2.2 if f > 0.0 else f)
		var next := PackedVector2Array()
		var lit := PackedColorArray()
		var half := wide * 1.35 * (far + along) / far
		for i in range(CELLS + 1):
			var p := spot + ahead * along + side * half * (2.0 * i / CELLS - 1.0)
			p.y = fm.ground_height.call(p)
			next.append(_see(p))
			var field := fposmod(sin(floorf(p.x / 110.0) * 12.9898 + floorf(p.z / 85.0) * 78.233) * 43758.5, 1.0)      # fields, each with its own grey
			var shade := 0.38 + 0.24 * (field - 0.5) + 0.012 * (p.y - spot.y) / maxf(wide * 0.1, 1.0)
			lit.append(_grey(lerpf(shade, 0.7, clampf(f, 0.0, 1.0) * 0.6)))
			if j > 0 and i > 0 and not (next[i] == Vector2.INF or next[i - 1] == Vector2.INF or row[i] == Vector2.INF or row[i - 1] == Vector2.INF):
				var quad := PackedVector2Array([row[i - 1], row[i], next[i], next[i - 1]])
				if absf((quad[2] - quad[0]).cross(quad[3] - quad[1])) > 3.0: draw_primitive(quad, PackedColorArray([tones[i - 1], tones[i], lit[i], lit[i - 1]]), PackedVector2Array())
		row = next
		tones = lit
	var reach := maxf(deep * 2.2, wide * 2.0) + 200.0
	for road: Array in MapLayout.ROADS:
		for k in range(1, road.size()):
			var a: Vector2 = road[k - 1]
			var b: Vector2 = road[k]
			var here := Geometry2D.get_closest_point_to_segment(Vector2(spot.x, spot.z), a, b)
			if here.distance_to(Vector2(spot.x, spot.z)) > reach: continue
			var way := (b - a).normalized()
			var last := Vector2.INF
			for n in range(-8, 9):
				var q := here + way * reach * n / 8.0
				if (q - a).dot(way) < 0.0 or (b - q).dot(way) < 0.0: q = Geometry2D.get_closest_point_to_segment(q, a, b)
				var px := _see(Vector3(q.x, float(fm.ground_height.call(Vector3(q.x, 0, q.y))), q.y))
				if last != Vector2.INF and px != Vector2.INF:
					var hit := clip_line(last, px, TV)
					if hit.size() == 2: draw_line(hit[0], hit[1], _grey(0.62), clampf(9.0 * _zoom / far, 1.0, 9.0))
				last = px
	for v in MapLayout.VILLAGES:
		var mid: Vector2 = v["center"]
		if mid.distance_to(Vector2(spot.x, spot.z)) > reach + 200.0: continue
		for k in 22:
			var q := mid + Vector2.from_angle(k * 2.4) * (18.0 + 32.0 * sqrt(float(k)))
			_house(Vector3(q.x, float(fm.ground_height.call(Vector3(q.x, 0, q.y))), q.y), 11.0)
	var those: Array = heli.weapons.vehicles.call() if heli.weapons.vehicles.is_valid() else []
	for one: Variant in those:
		if not JetWeapons._still_there(one): continue
		var px := _see(JetWeapons.place(one))
		if px == Vector2.INF or not TV.has_point(px): continue
		var big := clampf(6.0 * _zoom / eye.distance_to(JetWeapons.place(one)), 3.0, 26.0)
		draw_rect(Rect2(px - Vector2(big * 0.5, big * 0.6), Vector2(big, big * 0.6)), _grey(0.95))
		draw_rect(Rect2(px - Vector2(big * 0.5, 0.0), Vector2(big, big * 0.2)), _grey(0.05))
	# the marks in the picture
	var c := TV.get_center()
	for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]: draw_line(c + d * 12.0, c + d * 62.0, white, 2.0)
	draw_rect(Rect2(c - Vector2(12, 9), Vector2(24, 18)), white, false, 1.5)
	if s.is_at("lz_pwr", "ON"): put(Vector2(14, 230), "%.2f" % (far / 1000.0), 20, white)
	put(Vector2(300, 230), "%d" % roundi(rad_to_deg(asin(clampf((eye.y - spot.y) / far, -1.0, 1.0)))), 20, white)


func _house(at: Vector3, high: float) -> void:
	var foot := _see(at)
	var top := _see(at + Vector3(0, high, 0))
	if foot == Vector2.INF or top == Vector2.INF or not TV.grow(20).has_point(foot): return
	var w := clampf(foot.distance_to(top) * 1.5, 3.0, 60.0)
	draw_rect(Rect2(foot.x - w * 0.5, top.y, w, maxf(foot.y - top.y, 2.0)), _grey(0.68))
	draw_rect(Rect2(foot.x + w * 0.2, top.y, w * 0.3, maxf(foot.y - top.y, 2.0)), _grey(0.2))


## The radar's map: we are at the bottom, straight up is ahead. Slopes that face us shine, towns shine most.
func _map() -> void:
	var a := 0.25 + 0.75 * s.knob("rdr_brt")
	var col := YELLOW * Color(a, a, a)
	var own := Vector2(RADAR.get_center().x, RADAR.end.y - 14.0)
	var tall := 212.0
	if not s.radar_on():
		for k in 3: draw_arc(own, tall * (k + 1) / 3.0, -PI * 0.5 - deg_to_rad(LOOK), -PI * 0.5 + deg_to_rad(LOOK), 24, Color(col, 0.18), 1.5)
		return
	var fm := heli.fm
	var km := s.radar_km() as float
	var yaw := deg_to_rad(fm.heading_deg())
	var gain := 0.5 + s.knob("rdr_gain")
	var beam := absf(fposmod(s.t / 2.4, 2.0) - 1.0) * 2.0 - 1.0
	var heights := PackedFloat32Array()
	var inner := PackedColorArray()
	for j in range(0, 16):
		var outer := PackedColorArray()
		var r0 := tall * maxf(j - 1, 0) / 15.0
		var r1 := tall * j / 15.0
		for i in 19:
			var ang := deg_to_rad((i / 9.0 - 1.0) * LOOK)
			var p := fm.pos + Vector3(sin(yaw + ang), 0, -cos(yaw + ang)) * km * 1000.0 * j / 15.0
			var h := float(fm.ground_height.call(p))
			if j == 0: heights.append(h)
			var slope := (h - heights[i]) / (km * 1000.0 / 15.0)
			heights[i] = h
			var grain := fposmod(sin(floorf(p.x / 300.0) * 12.9898 + floorf(p.z / 300.0) * 78.233) * 43758.5, 1.0)
			var glow := clampf((0.08 + slope * 7.0 + 0.30 * grain * grain) * gain, 0.02, 0.7)
			outer.append(Color(col.r * glow, col.g * glow, col.b * glow))
			if j > 0 and i > 0:
				var a0 := Vector2.from_angle(ang - deg_to_rad(LOOK / 9.0) - PI * 0.5)
				var a1 := Vector2.from_angle(ang - PI * 0.5)
				draw_primitive(PackedVector2Array([own + a0 * r0, own + a0 * r1, own + a1 * r1, own + a1 * r0]), PackedColorArray([inner[i - 1], outer[i - 1], outer[i], inner[i]]), PackedVector2Array())
		inner = outer
	var bright := col * minf(0.5 + 0.5 * gain, 1.0)
	bright.a = 1.0
	for v in MapLayout.VILLAGES:
		var at := _echo(Vector3(v["center"].x, 0, v["center"].y), own, tall, km)
		if at == Vector2.INF: continue
		for k in 6: draw_circle(at + Vector2.from_angle(k * 2.4) * (1.5 + k * 0.7), 2.4, bright)
	if s.at("rdr_filt") == 0:
		var those: Array = heli.weapons.vehicles.call() if heli.weapons.vehicles.is_valid() else []
		for one: Variant in those:
			if not JetWeapons._still_there(one): continue
			var at := _echo(JetWeapons.place(one), own, tall, minf(km, 25.0) if km <= 25.0 else 0.001)
			if at != Vector2.INF: draw_circle(at, 2.2, bright)
	for k in 3: draw_arc(own, tall * (k + 1) / 3.0, -PI * 0.5 - deg_to_rad(LOOK), -PI * 0.5 + deg_to_rad(LOOK), 30, Color(col, 0.5), 1.5)
	draw_line(own, own + Vector2(0, -tall), Color(col, 0.35), 1.5)
	draw_line(own, own + Vector2.from_angle(deg_to_rad(beam * LOOK) - PI * 0.5) * tall, Color(col, 0.8), 2.0)
	var goal := _echo(s.goal(), own, tall, km)
	if goal != Vector2.INF:
		for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]: draw_line(goal + d * 6.0, goal + d * 18.0, col, 2.0)
	put(Vector2(12, 268), str(roundi(km)), 22, col)


func _echo(at: Vector3, own: Vector2, tall: float, km: float) -> Vector2:
	var to: Array = s.to_place(at)
	var off := wrapf(float(to[0]) - float(s.air["hdg"]), -180.0, 180.0)
	var far := float(to[1]) / (km * 1000.0)
	return own + Vector2.from_angle(deg_to_rad(off) - PI * 0.5) * tall * far if absf(off) < LOOK and far < 1.0 else Vector2.INF
