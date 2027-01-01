class_name F104Screens
extends JetScreens
## The F-104G's round radar scope (NASARR F15A). AA looks for aircraft: farther up is farther away, sideways is the angle
## off the nose. GM and CM draw the ground ahead as a fan, TA only what stands higher than the clearance allows.

const C := Vector2(160, 160)
const R := 152.0
const TUBE := Color(0.78, 1.0, 0.22)
const O := Vector2(160, 296)              # the fan's point
const FAN := 268.0
const FEET := 3.28084
const WIDE := 45.0                        # degrees the antenna looks to each side

var _round_ := PackedVector2Array()


static func sheet_size() -> Vector2i:
	return Vector2i(320, 320)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 320, 320), Color(0.010, 0.016, 0.004))
	if s == null or heli == null or not s.ac or s.at("rad_mode") == 0 or s.knob("rad_int") < 0.03: return
	var col := TUBE * Color(1, 1, 1, 0.25 + 0.75 * s.knob("rad_int"))
	var faint := col * Color(1, 1, 1, 0.32)
	draw_circle(C, R + 8.0, Color(TUBE * 0.10 * s.knob("rad_int"), 1.0))
	if s.radar_t < F104Systems.WARM:
		centre(C + Vector2(0, 8), "WARM UP", 24, col)
		return
	match s.at("rad_mode"):
		1: centre(C + Vector2(0, 8), "STBY", 24, col)
		2: _air(col, faint)
		_: _ground(col, faint)
	if s.at("rad_mode") == 5: _avoid()


func _in(p: Vector2, r := R) -> bool:
	return p.distance_squared_to(C) < r * r


## The horizon line: how the wings hang.
func _horizon(col: Color) -> void:
	var lean := Vector2.from_angle(deg_to_rad(-heli.fm.bank_deg()))
	var up := Vector2(0, clampf(heli.fm.pitch_deg() * 2.0, -70.0, 70.0))
	for side: float in [-1.0, 1.0]: draw_line(C + up + lean * 40.0 * side, C + up + lean * 96.0 * side, col, 2.5)


func _air(col: Color, faint: Color) -> void:
	var nm: float = s.range_nm()
	for k in range(1, 4):                          # a tick for every quarter of the distance
		draw_line(Vector2(154, 296 - 68 * k), Vector2(166, 296 - 68 * k), faint, 2.0)
	var beam := sin(s.t * 1.5)
	var x := C.x + beam * 118.0
	var half := sqrt(maxf(R * R - (x - C.x) * (x - C.x), 0.0))
	for k in 5:                                    # the sweep and its afterglow
		var b := x - signf(cos(s.t * 1.5)) * 5.0 * k
		if absf(b - C.x) < 120.0: draw_line(Vector2(b, C.y - half + 4.0), Vector2(b, C.y + half - 4.0), col * Color(1, 1, 1, 0.75 - 0.17 * k), 3.0)
	_horizon(faint * Color(1, 1, 1, 2.0))
	var w := heli.weapons
	if not w.prey.is_valid(): return
	for one: Variant in w.prey.call():
		if not JetWeapons._still_there(one) or not FighterJet.radar_sees(one): continue
		var to: Array = s.to_place(JetWeapons.place(one))
		var off := wrapf(float(to[0]) - float(s.air["hdg"]), -180.0, 180.0)
		var far := float(to[1]) / (nm * NM)
		if absf(off) > WIDE or far > 1.0: continue
		var p := Vector2(C.x + off / WIDE * 118.0, 296.0 - far * 272.0)
		if not _in(p): continue
		draw_line(p - Vector2(9, 0), p + Vector2(9, 0), col, 7.0)
		if is_same(one, w.target):
			# locked: the attack picture, a circle that shrinks with the distance and the dot to steer into it
			draw_arc(C, 24.0 + 84.0 * far, 0, TAU, 44, col, 2.5)
			var up := rad_to_deg(atan2(JetWeapons.place(one).y - heli.fm.pos.y, float(to[1]))) - heli.fm.pitch_deg()
			draw_circle(C + Vector2(off, -up).limit_length(30.0) * 3.4, 6.0, col)


func _ground(col: Color, faint: Color) -> void:
	var fm := heli.fm
	var nm: float = s.range_nm()
	var mode: int = s.at("rad_mode")
	var hdg := deg_to_rad(fm.heading_deg())
	var me := Vector2(fm.pos.x, fm.pos.z)
	for r: float in [0.25, 0.5, 0.75, 1.0]: draw_arc(O, FAN * r, deg_to_rad(-90.0 - WIDE), deg_to_rad(-90.0 + WIDE), 24, faint, 1.5)
	for a: float in [-WIDE, 0.0, WIDE]: draw_line(O, O + Vector2.from_angle(deg_to_rad(a - 90.0)) * (FAN if a == 0.0 else 176.0), faint * Color(1, 1, 1, 0.7), 1.5)
	# ground that stands higher sends more back; TA leaves out what is no danger
	var floor_: float = fm.pos.y - s.clearance() / FEET
	var base := float(fm.ground_height.call(fm.pos))
	var gain: float = 0.35 + 0.9 * s.knob("rad_gain")
	for i in 13:
		var a := deg_to_rad(-42.0 + 7.0 * i)
		for k in range(1, 12):
			var p := O + Vector2(sin(a), -cos(a)) * FAN * k / 11.5
			if not _in(p, R - 4.0): continue
			var d := Vector2(sin(a), -cos(a)).rotated(hdg) * nm * NM * k / 11.5
			var g := float(fm.ground_height.call(fm.pos + Vector3(d.x, 0, d.y)))
			var hit := 0.0
			match mode:
				3: hit = (0.10 + (g - base) / 160.0) * gain if s.is_at("cltr", "CLTR") else (g - base) / 130.0 * gain
				4: hit = 0.75 if absf(fposmod(g, 60.0) - 30.0) < 9.0 else 0.06      # contours
				5: hit = clampf((g - floor_) / 60.0 + 0.25, 0.0, 1.0) if g > floor_ else 0.0
			if hit > 0.03: draw_circle(p, 9.0, col * Color(1, 1, 1, clampf(hit, 0.0, 0.85)))
	if mode == 3:
		for v in MapLayout.VILLAGES:
			var p: Vector2 = O + (v["center"] - me).rotated(-hdg) * FAN / (nm * NM)
			if p.y < O.y and absf(p.x - O.x) < O.y - p.y and _in(p):
				for k in 4: draw_circle(p + Vector2.from_angle(k * 2.4) * 3.5, 2.6, col)
	var sweep := deg_to_rad(-90.0 + WIDE * sin(s.t * 1.5))
	var end := O + Vector2.from_angle(sweep) * FAN
	draw_line(O, end if _in(end) else O.lerp(end, 0.74), col * Color(1, 1, 1, 0.8), 2.5)


## What terrain avoidance wants of the nose, for the glide bar on the approach indicator.
func _avoid() -> void:
	var fm := heli.fm
	var run := Vector2(fm.vel.x, fm.vel.z).length()
	s.hills = 0.0
	if run < 30.0: return
	var way := Vector3(fm.vel.x, 0, fm.vel.z) / run
	var need := -10.0
	for k in range(1, 17):
		var m := run * 25.0 * (k / 16.0) * (k / 16.0) + 200.0       # as far as 25 seconds take us
		need = maxf(need, rad_to_deg(atan2(float(fm.ground_height.call(fm.pos + way * m)) + s.clearance() / FEET - fm.pos.y, m)))
	s.hills = clampf((need - rad_to_deg(atan2(fm.vel.y, run))) / 10.0, -1.0, 1.0)
