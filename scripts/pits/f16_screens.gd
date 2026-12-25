class_name F16Screens
extends PitScreens.Painter
## The F-16C's displays: two square ones with twenty keys round each (radar, horizontal situation, stores), the round
## threat warning scope, the data entry display on the panel's right shoulder and the fault list by the right knee.
## All of them green on black, as in 1988. The keys' words stand beside the keys that work.

const MFD := [Rect2(0, 0, 320, 320), Rect2(320, 0, 320, 320)]
const RWR := Vector2(80, 400)
const DED := Rect2(160, 320, 320, 100)
const PFL := Rect2(160, 420, 320, 60)
const GREEN := Color(0.30, 1.0, 0.42)
const NM := 1852.0
const SWEEP := 60.0                       # degrees the antenna looks to each side

var s: F16Systems


static func sheet_size() -> Vector2i:
	return Vector2i(640, 480)


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 480), Color(0.003, 0.008, 0.005))
	if s == null or heli == null:
		return
	for d in 2:
		if s.mfd_on(): _mfd(MFD[d], s.pages[d], _nm(d), GREEN * Color(1, 1, 1, s.bright[d]))
		elif s.mfd_t > 0.0: centre(MFD[d].get_center(), "BIT", 26, GREEN * Color(1, 1, 1, 0.6))
	_rwr()
	_lines(DED, s.ded_lines(), 28)
	_lines(PFL, s.fault_lines(), 24)


func _nm(d: int) -> int:
	return F16Systems.RANGES[s.scale[d]]


func _lines(r: Rect2, all: Array[String], fs: int) -> void:
	for k in all.size():
		draw_string(font, r.position + Vector2(12, fs + k * (fs + 3)), all[k], HORIZONTAL_ALIGNMENT_LEFT, r.size.x - 20.0, fs, GREEN)


func _mfd(r: Rect2, page: String, nm: int, col: Color) -> void:
	var o := r.position
	match page:
		"FCR": _fcr(r, nm, col)
		"HSD": _hsd(r, nm, col)
		"SMS": _sms(r, col)
	for k in 3:                                    # keys 12 to 14 are under the picture, from the right
		var x: float = o.x + 215.0 - 55.0 * k
		var name_: String = ["SMS", "HSD", "FCR"][k]
		if name_ == page:
			draw_rect(Rect2(x - 23, o.y + 294, 46, 22), col)
			centre(Vector2(x, o.y + 312), name_, 19, Color(0, 0.02, 0))
		else: centre(Vector2(x, o.y + 312), name_, 19, col)
	centre(Vector2(o.x + 270, o.y + 312), "SWAP", 17, col)
	if page != "SMS":
		put(o + Vector2(6, 108), str(nm), 24, col)
		for up: float in [1.0, -1.0]:
			var p := o + Vector2(18, 98 - 34 * up)
			draw_polyline(PackedVector2Array([p + Vector2(-8, 7 * up), p + Vector2(0, -7 * up), p + Vector2(8, 7 * up), p + Vector2(-8, 7 * up)]), col, 2.0)


## The radar: straight up the picture is away from you, sideways is the angle off the nose. Aircraft of the other side
## are solid squares, the one your missile has picked is ringed. With bombs picked it looks at the ground instead.
func _fcr(r: Rect2, nm: int, col: Color) -> void:
	var o := r.position
	var ground := String(s.air["weapon"]) == "bomb"
	put(o + Vector2(44, 24), "GMT" if ground else "RWS", 20, col)
	put(o + Vector2(104, 24), "NORM", 20, col)
	if not s.radar_on():
		centre(r.get_center(), "RF SILENT" if s.is_at("rf", "SILENT") else ("WARMING UP" if s.radar_t > 0.0 else "FCR OFF"), 26, col)
		return
	var box := Rect2(o + Vector2(40, 34), Vector2(240, 244))
	var faint := col * Color(1, 1, 1, 0.4)
	for k in range(1, 4):                          # range and angle ticks
		draw_line(box.position + Vector2(228, 61 * k), box.position + Vector2(240, 61 * k), faint, 2.0)
		draw_line(box.position + Vector2(60 * k, 232), box.position + Vector2(60 * k, 244), faint, 2.0)
	var beam := absf(fposmod(s.t / 2.2, 2.0) - 1.0) * 2.0 - 1.0
	var bx := box.get_center().x + beam * 116.0
	draw_line(Vector2(bx - 7, box.end.y + 5), Vector2(bx + 7, box.end.y + 5), col, 3.0)
	# the horizon: how the wings hang
	var mid := box.get_center()
	var lean := Vector2.from_angle(deg_to_rad(-heli.fm.bank_deg()))
	for side: float in [-1.0, 1.0]:
		draw_line(mid + lean * 22.0 * side, mid + lean * 66.0 * side, col, 2.0)
	if ground:
		for v in MapLayout.VILLAGES:
			var p: Vector2 = _scope(Vector3(v["center"].x, 0, v["center"].y), box, nm)
			if p != Vector2.INF:
				for k in 5: draw_circle(p + Vector2.from_angle(k * 2.4) * (2.0 + k), 2.0, faint)
	var source: Callable = heli.weapons.vehicles if ground else heli.weapons.prey
	if source.is_valid():
		for one: Variant in source.call():
			if not JetWeapons._still_there(one) or not ground and not FighterJet.radar_sees(one): continue
			var p := _scope(JetWeapons.place(one), box, nm)
			if p == Vector2.INF: continue
			draw_rect(Rect2(p - Vector2(4, 4), Vector2(8, 8)), col)
			if is_same(one, heli.weapons.target):
				draw_arc(p, 11.0, 0, TAU, 20, col, 2.0)
				centre(p + Vector2(0, 27), "%d" % roundi(JetWeapons.place(one).y * 3.281 / 1000.0), 16, col)
	draw_rect(box, faint, false, 1.0)


func _scope(at: Vector3, box: Rect2, nm: int) -> Vector2:
	var to: Array = s.to_place(at)
	var off := wrapf(float(to[0]) - float(s.air["hdg"]), -180.0, 180.0)
	var far := float(to[1]) / (nm * NM)
	return Vector2(box.get_center().x + off / SWEEP * box.size.x * 0.5, box.end.y - far * box.size.y) if absf(off) < SWEEP and far < 1.0 else Vector2.INF


## The situation from above, our nose up: rings, steerpoints with the way to the next one, bases, threat radars.
func _hsd(r: Rect2, nm: int, col: Color) -> void:
	var o := r.position
	var own := o + Vector2(160, 206)
	var px := 156.0 / (nm * NM)
	var hdg := deg_to_rad(heli.fm.heading_deg())
	var clip := Rect2(o + Vector2(38, 30), Vector2(244, 256))
	var faint := col * Color(1, 1, 1, 0.4)
	put(o + Vector2(44, 24), "DEP", 20, col)
	put(o + Vector2(104, 24), "NORM", 20, col)
	if not s.level():
		centre(r.get_center(), "NO INS DATA", 24, col)
		return
	draw_arc(own, 78.0, 0, TAU, 40, faint, 1.5)
	draw_arc(own, 156.0, PI * 1.18, PI * 1.82, 40, faint, 1.5)
	draw_line(own + Vector2(0, -78).rotated(-hdg), own + Vector2(0, -90).rotated(-hdg), col, 3.0)     # north
	var me := Vector2(heli.fm.pos.x, heli.fm.pos.z)
	var to_px := func(p: Vector2) -> Vector2: return own + (p - me).rotated(-hdg) * px
	for road: Array in MapLayout.ROADS:
		for k in range(1, road.size()):
			var hit := clip_line(to_px.call(road[k - 1]), to_px.call(road[k]), clip)
			if hit.size() == 2: draw_line(hit[0], hit[1], faint, 1.0)
	for k in MapLayout.LANDING_ZONES.size():
		var p: Vector2 = to_px.call(MapLayout.LANDING_ZONES[k]["center"])
		if clip.has_point(p): draw_arc(p, 5.0, 0, TAU, 14, col, 2.0)
	var fob: Vector2 = to_px.call(MapLayout.FOB)
	if clip.has_point(fob): draw_rect(Rect2(fob - Vector2(6, 6), Vector2(12, 12)), col, false, 2.0)
	var goal := s.goal()
	var g: Vector2 = to_px.call(Vector2(goal.x, goal.z))
	var leg := clip_line(own, g, clip)
	if leg.size() == 2: draw_line(leg[0], leg[1], col, 2.0)
	if clip.has_point(g): draw_circle(g, 5.0, col)
	if s.rwr_on:
		for ct: Dictionary in heli.radar.contacts():
			var p: Vector2 = to_px.call(Vector2(ct["pos"].x, ct["pos"].z))
			if clip.has_point(p): centre(p + Vector2(0, 6), ct["tag"], 18, col)
	draw_line(own + Vector2(0, -12), own + Vector2(0, 12), col, 3.0)
	draw_line(own + Vector2(-10, 0), own + Vector2(10, 0), col, 3.0)
	put(o + Vector2(196, 24), "STPT %d" % s.stpt, 20, col)


## What hangs under the wings, and which of it FIRE lets go.
func _sms(r: Rect2, col: Color) -> void:
	var o := r.position
	if s.at("av_sms") != 0:
		centre(r.get_center(), "SMS OFF", 26, col)
		return
	var w := String(s.air["weapon"])
	put(o + Vector2(44, 24), {"aim9": "AAM", "bomb": "CCIP"}.get(w, "GUN"), 22, col)
	centre(o + Vector2(160, 24), "INV", 20, col)
	var arm: String = ["ARM", "SAFE", "SIM"][s.at("master_arm")]
	put(o + Vector2(226, 24), arm, 22, col)
	var left := {"gun": "%d GUN" % int(s.air["gun"]), "bomb": "%d MK82" % heli.bombs.left, "aim9": "%d AIM9L" % heli.weapons.left("aim9")}
	var k := 0
	for id: String in ["gun", "bomb", "aim9"]:         # beside the keys 6 to 8 on the right
		var at := o + Vector2(208, 76 + k * 53)
		var wide := font.get_string_size(left[id], HORIZONTAL_ALIGNMENT_LEFT, -1, 20).x
		var x := r.end.x - 10.0 - wide
		if id == w:
			draw_rect(Rect2(x - 4, at.y - 19, wide + 8, 26), col)
			put(Vector2(x, at.y + 1), left[id], 20, Color(0, 0.02, 0))
		else: put(Vector2(x, at.y + 1), left[id], 20, col)
		k += 1
	put(o + Vector2(6, 78), "RP %d" % (s.ripple * 2), 20, col)       # beside key 20
	# the aircraft from behind: a wing, and what is still on it
	var y := o.y + 218.0
	draw_line(Vector2(o.x + 28, y), Vector2(o.x + 292, y), col, 2.0)
	draw_arc(Vector2(o.x + 160, y), 15.0, 0, TAU, 20, col, 2.0)
	var all := heli.def.bomb_nodes.size()
	for n in all:
		var side := -1.0 if n % 2 == 0 else 1.0
		var p := Vector2(o.x + 160 + side * (42.0 + 17.0 * floorf(n / 2.0)), y + 16)
		if n >= all - heli.bombs.left: draw_circle(p, 6.0, col)
		else: draw_arc(p, 6.0, 0, TAU, 12, col * Color(1, 1, 1, 0.5), 1.0)
	for m in 4:
		var side := -1.0 if m % 2 == 0 else 1.0
		var p := Vector2(o.x + 160 + side * (110.0 + 22.0 * floorf(m / 2.0)), y + 16)
		if m < heli.weapons.left("aim9"): draw_line(p - Vector2(0, 9), p + Vector2(0, 9), col, 5.0)
	centre(o + Vector2(160, 272), "PRESS 6, 7 OR 8 TO PICK", 16, col * Color(1, 1, 1, 0.7))


func _rwr() -> void:
	var on := s.rwr_t > 0.0
	if not on:
		return
	for k in 12: draw_line(RWR + Vector2.from_angle(k * TAU / 12.0) * 66.0, RWR + Vector2.from_angle(k * TAU / 12.0) * 73.0, GREEN * Color(1, 1, 1, 0.6), 2.0)
	for d: Vector2 in [Vector2(1, 0), Vector2(0, 1)]: draw_line(RWR - d * 7.0, RWR + d * 7.0, GREEN, 2.0)
	if not s.rwr_on:
		centre(RWR + Vector2(0, 34), "TEST", 22, GREEN)
		return
	radars(RWR, 62.0, 24, GREEN, s.held("tw_mode") or not s.held("ta_search") and heli.radar.contacts().size() > 5)
