class_name Rf4Screens
extends JetScreens
## The RF-4C's three glasses: the terrain radar's scope with the hills ahead, the round viewfinder that looks at the
## ground through the nose, and the small threat scope.

const SCOPE := Rect2(0, 0, 320, 164)
const VF := Vector2(480, 160)
const VF_R := 160.0
const RWR := Vector2(80, 400)
const AMBER := Color(1.0, 0.66, 0.20)
const FEET := 3.28084
const NEAR := 0.5                         # metres before the lens
const AHEAD := 32.0                       # degrees the viewfinder looks below the nose
const FIELDS := [Color(0.40, 0.45, 0.28), Color(0.34, 0.41, 0.25), Color(0.47, 0.47, 0.31), Color(0.30, 0.36, 0.22), Color(0.43, 0.42, 0.30)]

var _eye := Vector3.ZERO
var _look := Basis.IDENTITY
var _px := 1.0


static func sheet_size() -> Vector2i:
	return Vector2i(640, 480)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 480), Color(0.004, 0.006, 0.005))
	if s == null or heli == null:
		return
	if s.viewfinder() > 0.0: _finder(s.viewfinder())
	draw_rect(Rect2(0, 0, 320, 170), Color(0.012, 0.007, 0.003))
	draw_rect(Rect2(0, 320, 640, 160), Color(0.004, 0.006, 0.005))
	if s.ac and s.at("tfr_mode") > 0 and s.knob("tfr_brt") > 0.03: _terrain(AMBER * Color(1, 1, 1, 0.3 + 0.7 * s.knob("tfr_brt")))
	if s.tfr_on(): _follow_ground()
	if s.rwr_t > 0.0 and s.knob("rwr_int") > 0.03: threats(RWR, 60.0, 24, GREEN * Color(1, 1, 1, 0.3 + 0.7 * s.knob("rwr_int")), not s.rwr_on or s.held("rk_test"), s.is_at("rwr_mode", "PRIOR"))


## What terrain following wants of the nose, for the horizon's pointer and the PULL UP lamp.
func _follow_ground() -> void:
	var fm := heli.fm
	var run := Vector2(fm.vel.x, fm.vel.z).length()
	s.hill_near = false
	s.hills = 0.0
	if run < 30.0: return
	var way := Vector3(fm.vel.x, 0, fm.vel.z) / run
	var need := -10.0
	for k in range(1, 17):
		var m := run * 25.0 * (k / 16.0) * (k / 16.0) + 200.0       # as far as 25 seconds take us
		var g := float(fm.ground_height.call(fm.pos + way * m))
		need = maxf(need, rad_to_deg(atan2(g + s.clearance() / FEET - fm.pos.y, m)))
		if g > fm.pos.y and m < run * 15.0: s.hill_near = true
	s.hills = clampf((need - rad_to_deg(atan2(fm.vel.y, run))) / 10.0, -1.0, 1.0)


# --- the terrain radar --------------------------------------------------------------------------------------
## TF and TA: to the right is farther ahead, up is higher. MAP: straight up is away from us.
func _terrain(col: Color) -> void:
	var c := SCOPE.get_center()
	var faint := col * Color(1, 1, 1, 0.42)
	if s.tfr_t < Rf4Systems.WARM:
		centre(c + Vector2(0, 8), "WARM UP", 24, col)
		return
	match s.at("tfr_mode"):
		1: centre(c + Vector2(0, 8), "STBY", 24, col)
		2: for k in 9: draw_line(Vector2(40 + 30 * k, 26), Vector2(40 + 30 * k, 138), col, 2.0)
		3: _map(col, faint)
		_: _escope(col, faint)


func _map(col: Color, faint: Color) -> void:
	var nm: float = s.range_nm()
	var fm := heli.fm
	var o := Vector2(160, 150)
	var px := 136.0 / (nm * NM)
	var hdg := deg_to_rad(fm.heading_deg())
	var me := Vector2(fm.pos.x, fm.pos.z)
	for r: float in [0.5, 1.0]: draw_arc(o, 136.0 * r, deg_to_rad(-150), deg_to_rad(-30), 26, faint, 1.5)
	for a: float in [-150.0, -90.0, -30.0]: draw_line(o, o + Vector2.from_angle(deg_to_rad(a)) * 136.0, faint * Color(1, 1, 1, 0.6), 1.0)
	# ground that stands higher sends more back
	var base := float(fm.ground_height.call(fm.pos))
	for i in 11:
		var a := deg_to_rad(-55.0 + 11.0 * i)
		for k in range(1, 10):
			var far := nm * NM * k / 9.5
			var d := Vector2(sin(a), -cos(a)).rotated(hdg) * far
			var up := float(fm.ground_height.call(fm.pos + Vector3(d.x, 0, d.y))) - base
			var p := o + Vector2(sin(a), -cos(a)) * far * px
			draw_circle(p, 5.0, col * Color(1, 1, 1, clampf(0.10 + up / 160.0, 0.04, 0.8)))
	for v in MapLayout.VILLAGES:
		var p: Vector2 = o + (v["center"] - me).rotated(-hdg) * px
		var d := p - o
		if d.y < 0.0 and d.length() < 134.0 and absf(d.x) < -d.y * 1.6:
			for k in 4: draw_circle(p + Vector2.from_angle(k * 2.4) * 3.0, 2.2, col)
	var sweep := deg_to_rad(-90.0 + 58.0 * sin(s.t * 1.6))
	draw_line(o, o + Vector2.from_angle(sweep) * 136.0, col * Color(1, 1, 1, 0.7), 2.0)


func _escope(col: Color, faint: Color) -> void:
	var fm := heli.fm
	var reach: float = s.range_nm() * NM
	var x := func(m: float) -> float: return 22.0 + 280.0 * sqrt(m / reach)
	var y := func(deg: float) -> float: return clampf(66.0 - deg * 5.0, 14.0, 150.0)
	for k in range(1, 5): draw_line(Vector2(x.call(reach * k / 4.0), 142), Vector2(x.call(reach * k / 4.0), 150), faint, 2.0)
	draw_line(Vector2(20, y.call(0.0)), Vector2(304, y.call(0.0)), faint, 1.0)
	var clear: float = s.clearance() / FEET
	var line := PackedVector2Array()
	for k in range(1, 23):
		var m := reach * (k / 22.0) * (k / 22.0) + 150.0
		line.append(Vector2(x.call(m), y.call(-rad_to_deg(atan2(clear, m)))))
	draw_polyline(line, col, 2.5)
	var way := Vector3(fm.vel.x, 0, fm.vel.z)
	if way.length() < 5.0: way = -fm.basis.z * Vector3(1, 0, 1)
	way = way.normalized()
	for k in range(1, 47):
		var m := reach * (k / 46.0) * (k / 46.0) + 100.0
		var at := Vector2(x.call(m), y.call(rad_to_deg(atan2(float(fm.ground_height.call(fm.pos + way * m)) - fm.pos.y, m))))
		draw_line(at, at + Vector2(0, 8), col, 5.0)


# --- the viewfinder -----------------------------------------------------------------------------------------
## Optics, not television: what lies ahead below the nose, or straight down, drawn from the map the game knows.
func _finder(a: float) -> void:
	var fm := heli.fm
	var down: bool = s.is_at("vf_down", "DOWN")
	var wide: bool = s.is_at("vf_wide", "WIDE")
	_eye = Vector3(fm.pos.x, maxf(fm.pos.y, float(fm.ground_height.call(fm.pos)) + 2.0), fm.pos.z)
	_look = fm.basis.orthonormalized() * Basis(Vector3.RIGHT, deg_to_rad(-90.0 if down else -AHEAD))
	_px = VF_R / tan(deg_to_rad(42.0 if wide else 20.0))
	var night: bool = s.air["night"]
	var light := a * (0.10 if night else 1.0)
	draw_circle(VF, VF_R, Color(Color(0.62, 0.68, 0.72) * light, 1.0))
	var h := maxf(fm.pos.y - float(fm.ground_height.call(fm.pos)), 3.0)
	# fields: squares whose size goes with our height, so there are never many
	var cell := maxf(40.0, 40.0 * pow(2.0, ceilf(log(h / 90.0) / log(2.0))))
	var ahead := -fm.basis.z * Vector3(1, 0, 1)
	ahead = ahead.normalized() if ahead.length() > 0.1 else Vector3.FORWARD
	var mid := fm.pos + ahead * (0.0 if down else h * 2.2)
	var cx := floori(mid.x / cell)
	var cz := floori(mid.z / cell)
	_plate(mid, h * 60.0, Color(Color(0.42, 0.44, 0.29) * light, 1.0))
	for i in range(-7, 8):
		for j in range(-7, 8):
			var n := absi(hash(Vector2i(cx + i, cz + j)))
			var col: Color = FIELDS[n % FIELDS.size()]
			var p := Vector3((cx + i) * cell, 0, (cz + j) * cell)
			var g := float(fm.ground_height.call(p + Vector3(cell, 0, cell) * 0.5))
			_quad([Vector3(p.x, g, p.z), Vector3(p.x + cell, g, p.z), Vector3(p.x + cell, g, p.z + cell), Vector3(p.x, g, p.z + cell)], Color(col * light, 1.0))
	for f: Dictionary in GermanyLayout.AIRFIELDS.values(): _runway(f, light)
	var far := maxf(h * 14.0, 900.0)
	var me := Vector2(fm.pos.x, fm.pos.z)
	var tar := Color(Color(0.56, 0.54, 0.48) * light, 1.0)
	for road: Array in MapLayout.ROADS:
		for k in range(1, road.size()):
			var near := Geometry2D.get_closest_point_to_segment(me, road[k - 1], road[k])
			if near.distance_to(me) > far: continue
			_road(road[k - 1], road[k], tar)
	for v in MapLayout.VILLAGES:
		var c: Vector2 = v["center"]
		if c.distance_to(me) > far + float(v["radius"]): continue
		var n := clampi(roundi(float(v["radius"]) / 5.0), 12, 70)
		for k in n:
			var at := c + Vector2.from_angle(k * 2.4) * float(v["radius"]) * sqrt((k + 0.5) / n)
			_block(Vector3(at.x, 0, at.y), 7.0 + k % 4, Color(Color(0.55, 0.33, 0.26).lightened(0.06 * (k % 4)) * light, 1.0))
	var source: Callable = heli.weapons.vehicles
	if source.is_valid():
		for one: Variant in source.call():
			if JetWeapons._still_there(one) and JetWeapons.place(one).distance_to(fm.pos) < far: _block(JetWeapons.place(one), 3.0, Color(Color(0.13, 0.15, 0.10) * light, 1.0))
	# engraved in the glass: the cross, the centre line with its marks, and the drift line
	var ink := Color(0.02, 0.02, 0.02) if not night else Color(0.7, 0.35, 0.15) * a
	draw_line(VF - Vector2(150, 0), VF + Vector2(150, 0), ink, 1.5)
	draw_line(VF - Vector2(0, 150), VF + Vector2(0, 150), ink, 1.5)
	for k in range(-4, 5): draw_line(VF + Vector2(-7, 30 * k), VF + Vector2(7, 30 * k), ink, 1.5)
	draw_arc(VF, 60.0, 0, TAU, 40, ink, 1.5)
	if s.is_at("vf_drift", "TRK") and fm.vel.length() > 20.0:
		var d := wrapf(rad_to_deg(atan2(fm.vel.x, -fm.vel.z)) - fm.heading_deg(), -180.0, 180.0)
		var to := Vector2(0, -146).rotated(deg_to_rad(clampf(d, -40.0, 40.0)))
		draw_line(VF - to, VF + to, Color(0.75, 0.10, 0.05), 2.0)


## Where a point of the world stands on the glass, before the lens' division.
func _cam(p: Vector3) -> Vector3:
	return (p - _eye) * _look


func _on_glass(c: Vector3) -> Vector2:
	return VF + Vector2(c.x, -c.y) * _px / -c.z


## A flat face, cut off at the lens.
func _quad(pts: Array, col: Color) -> void:
	var out := PackedVector2Array()
	for k in pts.size():
		var a := _cam(pts[k])
		var b := _cam(pts[(k + 1) % pts.size()])
		if a.z < -NEAR: out.append(_on_glass(a))
		if (a.z < -NEAR) != (b.z < -NEAR): out.append(_on_glass(a.lerp(b, (-NEAR - a.z) / (b.z - a.z))))
	if out.size() < 3: return
	var box := Rect2(out[0], Vector2.ZERO)
	for p in out: box = box.expand(p)
	if not box.intersects(Rect2(VF - Vector2.ONE * VF_R, Vector2.ONE * VF_R * 2.0)) or box.size.x < 0.5 or box.size.y < 0.5: return
	# the sheet holds other pictures beside this one
	for piece in Geometry2D.intersect_polygons(out, _round()):
		# what is left has no dents: its hull drops doubled corners, which cannot be filled and left the face out for a picture
		var hull := Geometry2D.convex_hull(piece)
		hull.remove_at(hull.size() - 1)
		var area := 0.0
		for k in range(2, hull.size()): area += (hull[k - 1] - hull[0]).cross(hull[k] - hull[0])
		if absf(area) > 0.5: draw_colored_polygon(hull, col)


var _ring := PackedVector2Array()
func _round() -> PackedVector2Array:
	if _ring.is_empty():
		for k in 24: _ring.append(VF + Vector2.from_angle(k * TAU / 24.0) * (VF_R + 1.0))
	return _ring


func _plate(mid: Vector3, r: float, col: Color) -> void:
	var g := float(heli.fm.ground_height.call(mid))
	_quad([Vector3(mid.x - r, g, mid.z - r), Vector3(mid.x + r, g, mid.z - r), Vector3(mid.x + r, g, mid.z + r), Vector3(mid.x - r, g, mid.z + r)], col)


func _runway(f: Dictionary, light: float) -> void:
	var c: Vector2 = f["runway_centre"]
	var half: float = float(f["runway_length"]) * 0.5
	if c.distance_to(Vector2(_eye.x, _eye.z)) > half + 4000.0: return
	var d := Vector2(cos(f["runway_yaw"]), -sin(f["runway_yaw"]))
	_road(c - d * half, c + d * half, Color(Color(0.17, 0.17, 0.18) * light, 1.0), float(f["runway_width"]) * 0.5)
	for k in range(-9, 10): _road(c + d * (k * half / 10.0 - 15.0), c + d * (k * half / 10.0 + 15.0), Color(Color(0.85, 0.85, 0.83) * light, 1.0), 0.6)


func _road(a: Vector2, b: Vector2, col: Color, half := 5.0) -> void:
	var side := (b - a).normalized().orthogonal() * half
	var ga := float(heli.fm.ground_height.call(Vector3(a.x, 0, a.y)))
	var gb := float(heli.fm.ground_height.call(Vector3(b.x, 0, b.y)))
	_quad([Vector3(a.x - side.x, ga, a.y - side.y), Vector3(b.x - side.x, gb, b.y - side.y), Vector3(b.x + side.x, gb, b.y + side.y), Vector3(a.x + side.x, ga, a.y + side.y)], col)


func _block(at: Vector3, r: float, col: Color) -> void:
	var g := float(heli.fm.ground_height.call(at)) + 1.0
	_quad([Vector3(at.x - r, g, at.z - r), Vector3(at.x + r, g, at.z - r), Vector3(at.x + r, g, at.z + r), Vector3(at.x - r, g, at.z + r)], col)
