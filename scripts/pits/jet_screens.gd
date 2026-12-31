class_name JetScreens
extends PitScreens.Painter
## Display pages the jets' full cockpits share: the radar, the situation from above, the threat warning scope. Any
## PitSystems will do that has level(), goal(), and `stpt`.

const NM := 1852.0
const GREEN := Color(0.30, 1.0, 0.42)
const SWEEP := 60.0                       # degrees the antenna looks to each side

var s: PitSystems
var metric := false                     # heights beside the targets in kilometres, else thousands of feet


## The radar: straight up the picture is away from you, sideways is the angle off the nose. Aircraft of the other side
## are solid squares, the one your missile has picked is ringed. `ground`: it looks for vehicles instead.
## `not_yet`: why there is no picture. The words beside the keys are the cockpit's own business. The square is 320 px wide, with room for the keys' words round it.
func radar(r: Rect2, nm: float, col: Color, not_yet := "", ground := false) -> void:
	var o := r.position
	if not_yet != "":
		centre(r.get_center(), not_yet, 26, col)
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
				centre(p + Vector2(0, 27), "%.1f" % (JetWeapons.place(one).y / 1000.0) if metric else "%d" % roundi(JetWeapons.place(one).y * 3.281 / 1000.0), 16, col)
	draw_rect(box, faint, false, 1.0)


func _scope(at: Vector3, box: Rect2, nm: float) -> Vector2:
	var to: Array = s.to_place(at)
	var off := wrapf(float(to[0]) - float(s.air["hdg"]), -180.0, 180.0)
	var far := float(to[1]) / (nm * NM)
	return Vector2(box.get_center().x + off / SWEEP * box.size.x * 0.5, box.end.y - far * box.size.y) if absf(off) < SWEEP and far < 1.0 else Vector2.INF


## The situation from above, our nose up: rings, steerpoints with the way to the next one, bases, threat radars.
func situation(r: Rect2, nm: int, col: Color) -> void:
	var o := r.position
	var own := o + Vector2(160, 206)
	var px := 156.0 / (nm * NM)
	var hdg := deg_to_rad(heli.fm.heading_deg())
	var clip := Rect2(o + Vector2(38, 30), Vector2(244, 256))
	var faint := col * Color(1, 1, 1, 0.4)
	if not s.call("level"):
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
	var goal: Vector3 = s.call("goal")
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
	put(o + Vector2(196, 24), "STPT %d" % s.get("stpt"), 20, col)


## The round threat warning scope: our aircraft in the middle, the radars it hears where they are, our nose up.
func threats(c: Vector2, r: float, fs: int, col: Color, testing := false, only_deadly := false) -> void:
	for k in 12:
		var d := Vector2.from_angle(k * TAU / 12.0)
		draw_line(c + d * (r + 4.0), c + d * (r + 11.0), col * Color(1, 1, 1, 0.6), 2.0)
	draw_arc(c, r * 0.45, 0, TAU, 28, col * Color(1, 1, 1, 0.45), 1.5)
	for d: Vector2 in [Vector2(1, 0), Vector2(0, 1)]: draw_line(c - d * 7.0, c + d * 7.0, col, 2.0)
	if testing: centre(c + Vector2(0, r * 0.55), "TEST", fs - 2, col)
	else: radars(c, r, fs, col, only_deadly)
