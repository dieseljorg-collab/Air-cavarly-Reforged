class_name MiG21Screens
extends PitScreens.Painter
## The MiG-21SM's round radar tube (РП-22): straight up is away from you, 30 km at the rim, sideways the angle off the
## nose. An aircraft is a short bright dash that fades until the beam comes by again, the one the missile has picked
## stands between two posts. A painted net lies over it, and the artificial horizon turns behind.

const SIDE := 480
const MID := Vector2(240, 240)
const R := 226.0
const KM := 30.0
const WIDE := 30.0                        # degrees the antenna looks to each side
const GLOW := Color(0.62, 1.0, 0.42)
const TURN := 1.8                         # seconds for one way of the beam

var s: PitSystems


static func sheet_size() -> Vector2i:
	return Vector2i(SIDE, SIDE)


func _draw() -> void:
	draw_rect(Rect2(0, 0, SIDE, SIDE), Color(0.006, 0.010, 0.007))
	if s == null or heli == null or s.radar_t <= 0.0: return
	var warm: bool = s.radar_t >= MiG29Systems.WARM
	var net := GLOW * Color(1, 1, 1, 0.22)
	for k in range(1, 6):                                  # 5 km from line to line
		var y := MID.y + R - 2.0 * R * k / 6.0
		var w := sqrt(R * R - (y - MID.y) * (y - MID.y))
		draw_line(Vector2(MID.x - w, y), Vector2(MID.x + w, y), net * Color(1, 1, 1, 1.5 if k % 2 == 0 else 0.7), 2.0)
	for k in range(-2, 3):                                 # 10 degrees from line to line
		var x := MID.x + R * k / 3.0
		var h := sqrt(R * R - (x - MID.x) * (x - MID.x))
		draw_line(Vector2(x, MID.y - h), Vector2(x, MID.y + h), net * Color(1, 1, 1, 1.5 if k == 0 else 0.7), 2.0)
	if s.held("pm_test"):
		for k in 3: draw_line(MID + Vector2(-90 + 90 * k - 26, -70 + 70 * k), MID + Vector2(-90 + 90 * k + 26, -70 + 70 * k), GLOW, 7.0)
		return
	if not warm:                                            # the tube glows before the radar is ready
		draw_circle(MID, 60.0, GLOW * Color(1, 1, 1, 0.10 * s.radar_t / MiG29Systems.WARM))
		return
	# the horizon behind it all
	var lean := Vector2.from_angle(deg_to_rad(-heli.fm.bank_deg()))
	for side: float in [-1.0, 1.0]: draw_line(MID + lean * 40.0 * side, MID + lean * 120.0 * side, GLOW * Color(1, 1, 1, 0.6), 4.0)
	if not s.radar_on(): return
	var fixed: bool = s.is_at("rdr_beam", "ЗАХВ")
	var round_ := fposmod(s.t / TURN, 2.0)
	var beam := 0.0 if fixed else (round_ * 2.0 - 1.0 if round_ < 1.0 else 3.0 - round_ * 2.0)
	if not fixed:
		var x := MID.x + beam * R
		var h := sqrt(maxf(R * R - (x - MID.x) * (x - MID.x), 0.0))
		draw_line(Vector2(x, MID.y - h), Vector2(x, MID.y + h), GLOW * Color(1, 1, 1, 0.28), 5.0)
	# the ground shines in from below when flying low and nothing keeps it out
	var high: float = float(s.air["agl"]) / 3.281
	if high < 1500.0 and not s.air["on_ground"] and s.is_at("rdr_low", "ВЫКЛ"):
		for k in 46:
			var p := Vector2(MID.x + R * 1.8 * (fmod(k * 0.618, 1.0) - 0.5), MID.y + R * (0.9 - 0.8 * fmod(k * 0.377 + floorf(s.t * 3.0) * 0.21, 1.0) * (1.0 - high / 1500.0)))
			if p.distance_to(MID) < R - 8.0: draw_line(p - Vector2(9, 0), p + Vector2(9, 0), GLOW * Color(1, 1, 1, 0.3), 3.0)
	if not heli.weapons.prey.is_valid(): return
	for one: Variant in heli.weapons.prey.call():
		if not JetWeapons._still_there(one) or not FighterJet.radar_sees(one): continue
		var to: Array = s.to_place(JetWeapons.place(one))
		var off := wrapf(float(to[0]) - float(s.air["hdg"]), -180.0, 180.0)
		var far := float(to[1]) / (KM * 1000.0)
		if absf(off) > (4.0 if fixed else WIDE) or far > 1.0: continue
		var p := Vector2(MID.x + off / WIDE * R, MID.y + R - 2.0 * R * far)
		if p.distance_to(MID) > R - 10.0: continue
		var mine: bool = is_same(one, heli.weapons.target)
		var since := fposmod(s.t / TURN - (off / WIDE + 1.0) * 0.5, 1.0)        # how long ago the beam went by
		draw_line(p - Vector2(15, 0), p + Vector2(15, 0), GLOW * Color(1, 1, 1, 1.0 if mine else 1.0 - 0.65 * since), 7.0)
		if mine:
			for side: float in [-1.0, 1.0]: draw_line(p + Vector2(26 * side, -16), p + Vector2(26 * side, 16), GLOW, 4.0)
